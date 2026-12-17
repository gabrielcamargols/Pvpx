class_name SalaOnline
extends Node
## Sala online por código (pela internet, inclusive no navegador do celular).
## A conexão entre os dois aparelhos é WebRTC (direta, sem servidor de jogo); para os dois se encontrarem,
## o jogo troca a oferta, a resposta e os candidatos ICE pelo servidor público de sinalização do PeerJS
## (protocolo dele em WebSocket). O anfitrião registra o id "pvpx-<CÓDIGO>"; o convidado manda a oferta
## para esse id. Depois de conectados, o WebSocket fecha e só a conexão WebRTC fica.

signal estado(texto: String)
signal falhou(texto: String)

const SINAL_URL := "wss://0.peerjs.com/peerjs?key=peerjs&id=%s&token=%s"
const PREFIXO := "pvpx2-"
const LETRAS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"   # sem O/0 e I/1, fáceis de confundir
const TAM_CODIGO := 4
const ICE := {"iceServers": [
	{"urls": ["stun:stun.l.google.com:19302", "stun:stun1.l.google.com:19302"]},
	{"urls": ["turn:openrelay.metered.ca:80", "turn:openrelay.metered.ca:443", "turn:openrelay.metered.ca:443?transport=tcp"],
		"username": "openrelayproject", "credential": "openrelayproject"},
]}
const TEMPO_LIMITE := 25.0

var codigo := ""
var rtc: WebRTCMultiplayerPeer
var _ws: WebSocketPeer
var _anfitriao := false
var _meu_id := ""
var _par_id := ""                 # id PeerJS do outro lado
var _con: WebRTCPeerConnection
var _aberto := false
var _bate := 0.0
var _espera := 0.0
var _ativo := false
var _tentativas := 0


static func disponivel() -> bool:
	if OS.has_feature("web"):
		return true
	return WebRTCPeerConnection.new().initialize() == OK     # app nativo: só com a extensão webrtc-native


static func novo_codigo() -> String:
	var c := ""
	for i in TAM_CODIGO:
		c += LETRAS[randi() % LETRAS.length()]
	return c


static func limpar_codigo(t: String) -> String:
	var c := ""
	for ch in t.strip_edges().to_upper():
		if ch in LETRAS:
			c += ch
	return c


## Anfitrião: cria o peer WebRTC e registra o código na sinalização.
func hospedar(cod := "") -> void:
	_anfitriao = true
	codigo = cod if cod != "" else novo_codigo()
	rtc = WebRTCMultiplayerPeer.new()
	rtc.create_server()
	_conectar_sinal(PREFIXO + codigo)
	estado.emit("Criando a sala...")


## Convidado: cria o peer WebRTC (id 2) e manda a oferta para o anfitrião do código.
func entrar(cod: String) -> void:
	_anfitriao = false
	codigo = limpar_codigo(cod)
	rtc = WebRTCMultiplayerPeer.new()
	rtc.create_client(2)
	_par_id = PREFIXO + codigo
	_conectar_sinal("%sc%d" % [_par_id + "-", randi() % 1000000])
	estado.emit("Procurando a sala %s..." % codigo)


func encerrar() -> void:
	_ativo = false
	if _ws:
		_ws.close()
		_ws = null
	_con = null


func _conectar_sinal(id: String) -> void:
	_meu_id = id
	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = 1 << 20
	_ws.outbound_buffer_size = 1 << 20
	var e := _ws.connect_to_url(SINAL_URL % [id, str(randi())])
	_ativo = true
	_aberto = false
	_espera = 0.0
	if e != OK:
		_falhar("Sem acesso à internet.")


func _process(dt: float) -> void:
	if not _ativo or _ws == null:
		return
	_ws.poll()
	var st := _ws.get_ready_state()
	if st == WebSocketPeer.STATE_CLOSED:
		if _ativo and not _rtc_conectado():
			_falhar("A conexão com o servidor de salas caiu.")
		_ativo = false
		return
	while _ws.get_available_packet_count() > 0:
		var m = JSON.parse_string(_ws.get_packet().get_string_from_utf8())
		if typeof(m) == TYPE_DICTIONARY:
			_mensagem(m)
	if _aberto:
		_bate += dt
		if _bate > 5.0:
			_bate = 0.0
			_enviar({"type": "HEARTBEAT"})
	# o convidado desiste se o anfitrião não responder; o anfitrião espera o tempo que for
	if not _anfitriao:
		_espera += dt
		if _espera > TEMPO_LIMITE and not _rtc_conectado():
			_falhar("Não foi possível conectar à sala %s. Confira o código." % codigo)
	if _rtc_conectado() and not _anfitriao:
		encerrar()      # conectados: o convidado não precisa mais da sinalização


func _rtc_conectado() -> bool:
	return rtc != null and _con != null and _con.get_connection_state() == WebRTCPeerConnection.STATE_CONNECTED


func _mensagem(m: Dictionary) -> void:
	var tipo: String = m.get("type", "")
	if tipo != "HEARTBEAT":
		print("[sala] ", tipo)
	match tipo:
		"OPEN":
			_aberto = true
			if _anfitriao:
				estado.emit("Sala criada! Código: %s" % codigo)
			else:
				_nova_conexao(1)
				_con.create_offer()
		"ID-TAKEN":
			if _anfitriao and _tentativas < 5:
				_tentativas += 1
				_ws.close()
				hospedar()
			else:
				_falhar("Não foi possível criar a sala. Tente de novo.")
		"ERROR":
			_falhar("Servidor de salas indisponível: %s" % str(m.get("payload", {}).get("msg", "")))
		"EXPIRE":
			if not _anfitriao:
				_falhar("Sala %s não encontrada. Confira o código." % codigo)
		"OFFER":
			if not _anfitriao:
				return
			# um convidado novo substitui o anterior que não conectou
			if _con != null and rtc.has_peer(2):
				if _rtc_conectado():
					_enviar({"type": "EXPIRE", "dst": m.get("src", "")})
					return
				rtc.remove_peer(2)
			_par_id = m.get("src", "")
			_nova_conexao(2)
			var p: Dictionary = m.get("payload", {})
			_con.set_remote_description("offer", _sdp(p))
			estado.emit("Amigo encontrado, conectando...")
		"ANSWER":
			if _con and not _anfitriao:
				_con.set_remote_description("answer", _sdp(m.get("payload", {})))
				estado.emit("Conectando...")
		"CANDIDATE":
			if _con and m.get("src", "") == _par_id:
				var c: Dictionary = m.get("payload", {}).get("candidate", {})
				_con.add_ice_candidate(str(c.get("sdpMid", "0")), int(c.get("sdpMLineIndex", 0)), str(c.get("candidate", "")))


func _nova_conexao(id_par: int) -> void:
	_con = WebRTCPeerConnection.new()
	if _con.initialize(ICE) != OK:
		_falhar("Este aparelho não suporta jogo online.")
		return
	_con.session_description_created.connect(func(tipo: String, sdp: String):
		_con.set_local_description(tipo, sdp)
		_enviar({"type": tipo.to_upper(), "dst": _par_id, "payload": {"sdp": {"sdp": sdp, "type": tipo},
			"type": "data", "connectionId": "dc_pvpx", "label": "dc_pvpx", "reliable": true, "serialization": "binary"}}))
	_con.ice_candidate_created.connect(func(mid: String, index: int, cand: String):
		_enviar({"type": "CANDIDATE", "dst": _par_id, "payload": {"candidate": {"candidate": cand, "sdpMid": mid,
			"sdpMLineIndex": index}, "type": "data", "connectionId": "dc_pvpx"}}))
	rtc.add_peer(_con, id_par)


## Formato do PeerJS: payload.sdp = {sdp, type}.
func _sdp(p: Dictionary) -> String:
	var v = p.get("sdp", "")
	return str(v.get("sdp", "")) if v is Dictionary else str(v)


func _enviar(m: Dictionary) -> void:
	if _ws and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws.send_text(JSON.stringify(m))


func _falhar(t: String) -> void:
	encerrar()
	falhou.emit(t)
