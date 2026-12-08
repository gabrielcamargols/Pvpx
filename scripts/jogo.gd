extends Node
## Autoload "Jogo": kits disponíveis, opções da linha de comando e a conexão de rede (lobby).

signal lobby_mudou
signal conexao_mudou(texto: String)
signal partida_rede_iniciada(kits: Array)
signal revanche_rede

const PORTA := 7777
const ORDEM := ["pantera", "golem", "arqueiro"]

var kits := {}
var args := {}
var em_rede := false
var sou_host := false
var escolhas := ["", ""]       # kit escolhido por slot (0 = host, 1 = convidado)
var pronto_revanche := [false, false]

# configurações (engrenagem do menu), salvas no aparelho
var dificuldade := 0.6          # 0.35 fácil · 0.6 normal · 0.85 difícil (bot do treino)
var sensibilidade := 1.0        # multiplicador do arrasto da câmera
const ARQ_CONFIG := "user://config.cfg"


func carregar_config() -> void:
	var c := ConfigFile.new()
	if c.load(ARQ_CONFIG) == OK:
		dificuldade = float(c.get_value("jogo", "dificuldade", dificuldade))
		sensibilidade = clampf(float(c.get_value("jogo", "sensibilidade", sensibilidade)), 0.5, 2.0)


func salvar_config() -> void:
	var c := ConfigFile.new()
	c.set_value("jogo", "dificuldade", dificuldade)
	c.set_value("jogo", "sensibilidade", sensibilidade)
	c.save(ARQ_CONFIG)


func _ready() -> void:
	carregar_config()
	for id in ORDEM:
		kits[id] = load("res://dados/%s.tres" % id)
	for a in OS.get_cmdline_user_args():
		var p := a.trim_prefix("--").split("=", true, 1)
		args[p[0]] = p[1] if p.size() > 1 else "1"
	if OS.has_feature("web"):
		# na web, os mesmos parâmetros vêm da URL: index.html?auto=camera&cenario=muro
		var busca = JavaScriptBridge.eval("window.location.search", true)
		if typeof(busca) == TYPE_STRING:
			for par in String(busca).trim_prefix("?").split("&", false):
				var kv := par.split("=", true, 1)
				args[kv[0].uri_decode()] = kv[1].uri_decode() if kv.size() > 1 else "1"
	multiplayer.peer_connected.connect(_peer_entrou)
	multiplayer.peer_disconnected.connect(_peer_saiu)
	multiplayer.connected_to_server.connect(func(): conexao_mudou.emit("Conectado! Escolha seu personagem."))
	multiplayer.connection_failed.connect(func(): sair(); conexao_mudou.emit("Não foi possível conectar."))
	multiplayer.server_disconnected.connect(func(): sair(); conexao_mudou.emit("O anfitrião saiu."))


func kit(id: String) -> Kit:
	return kits[id]


# ------------------------------------------------------------------ rede

func criar_sala() -> Error:
	sair()
	var peer := ENetMultiplayerPeer.new()
	var e := peer.create_server(int(args.get("porta", PORTA)), 1)
	if e != OK:
		return e
	multiplayer.multiplayer_peer = peer
	em_rede = true
	sou_host = true
	escolhas = ["", ""]
	conexao_mudou.emit("Sala criada. Peça ao amigo para entrar em: %s" % ip_local())
	return OK


func entrar(ip: String) -> Error:
	sair()
	var peer := ENetMultiplayerPeer.new()
	var e := peer.create_client(ip, int(args.get("porta", PORTA)))
	if e != OK:
		return e
	multiplayer.multiplayer_peer = peer
	em_rede = true
	sou_host = false
	escolhas = ["", ""]
	conexao_mudou.emit("Conectando a %s..." % ip)
	return OK


func sair() -> void:
	if multiplayer.multiplayer_peer and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	em_rede = false
	sou_host = false


func conectado() -> bool:
	return em_rede and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func tem_convidado() -> bool:
	return em_rede and sou_host and multiplayer.get_peers().size() > 0


func meu_slot() -> int:
	return 0 if (sou_host or not em_rede) else 1


func ip_local() -> String:
	var ips := []
	for ip in IP.get_local_addresses():
		if ip.count(".") == 3 and not ip.begins_with("127.") and not ip.begins_with("169.254"):
			ips.append(ip)
	ips.sort_custom(func(a, b): return a.begins_with("192.168") and not b.begins_with("192.168"))
	return ips[0] if ips.size() > 0 else "127.0.0.1"


func _peer_entrou(_id: int) -> void:
	if sou_host:
		conexao_mudou.emit("Amigo conectado! Escolham os personagens.")
		_lobby.rpc(escolhas)


func _peer_saiu(_id: int) -> void:
	if sou_host:
		escolhas[1] = ""
		conexao_mudou.emit("O amigo saiu da sala.")
		lobby_mudou.emit()


func escolher(id: String) -> void:
	if not em_rede:
		return
	if sou_host:
		escolhas[0] = id
		_lobby.rpc(escolhas)
		lobby_mudou.emit()
	else:
		_escolher_remoto.rpc_id(1, id)


@rpc("any_peer", "reliable")
func _escolher_remoto(id: String) -> void:
	if sou_host and id in ORDEM:
		escolhas[1] = id
		_lobby.rpc(escolhas)
		lobby_mudou.emit()


@rpc("authority", "reliable")
func _lobby(e: Array) -> void:
	escolhas = e
	lobby_mudou.emit()


func pode_iniciar() -> bool:
	return sou_host and tem_convidado() and escolhas[0] != "" and escolhas[1] != ""


func iniciar_rede() -> void:
	if pode_iniciar():
		_iniciar.rpc(escolhas)


@rpc("authority", "call_local", "reliable")
func _iniciar(e: Array) -> void:
	pronto_revanche = [false, false]
	partida_rede_iniciada.emit(e)


func pedir_revanche() -> void:
	if sou_host:
		_marcar_revanche(0)
	else:
		_pedir_revanche_remoto.rpc_id(1)


@rpc("any_peer", "reliable")
func _pedir_revanche_remoto() -> void:
	_marcar_revanche(1)


func _marcar_revanche(slot: int) -> void:
	if not sou_host:
		return
	pronto_revanche[slot] = true
	_estado_revanche.rpc(pronto_revanche)
	if pronto_revanche[0] and pronto_revanche[1]:
		pronto_revanche = [false, false]
		_revanche.rpc()


@rpc("authority", "call_local", "reliable")
func _estado_revanche(p: Array) -> void:
	pronto_revanche = p
	lobby_mudou.emit()


@rpc("authority", "call_local", "reliable")
func _revanche() -> void:
	pronto_revanche = [false, false]
	revanche_rede.emit()
