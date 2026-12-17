extends Node
## Autoload "Jogo": kits disponíveis, opções da linha de comando e a conexão de rede (lobby).

signal lobby_mudou
signal conexao_mudou(texto: String)
signal partida_rede_iniciada(kits: Array)
signal revanche_rede

const PORTA := 7777
const ORDEM := ["pantera", "golem", "arqueiro", "kabuto"]

const ELENCO_JOGAVEL := ORDEM + ["tanuki", "saru"]

var kits := {}
var args := {}
var em_rede := false
var sou_host := false
var online: SalaOnline = null      # sala por código (internet); null na sala por IP
var escolhas := ["", ""]       # kit escolhido por slot (0 = host, 1 = convidado)
var pronto_revanche := [false, false]

# configurações (engrenagem do menu), salvas no aparelho
var dificuldade := 0.6          # 0.35 fácil · 0.6 normal · 0.85 difícil (bot do treino)
var sensibilidade := 1.0        # multiplicador do arrasto da câmera (toque)
var modo_controle := "auto"     # "auto" (detecta o aparelho) · "pc" (teclado e mouse) · "toque"
var sens_h := 1.0               # mouse: multiplicador horizontal / vertical
var sens_v := 1.0
var inverter_y := false
var assistencia_mira := true    # o golpe vai no oponente visível perto do centro da tela
var fov := 68.0                 # campo de visão da câmera (graus, vertical)
var escala_hud := 1.0           # HUD do PC
var pixel_altura := 0           # filtro de pixel: pixels na altura da tela (0 = desligado)
var pixel_niveis := 0           # filtro de pixel: cores por canal (0 = todas)
var fps_max := 0                # 0 = sem limite
var vsync := true
var modo_janela := "janela"     # "janela" · "sem_bordas" · "tela_cheia" (só no app de PC)
var resolucao := Vector2i(1280, 720)
var _video_salvo := false       # a janela só muda se o jogador escolheu algo nas configurações
var _toque_detectado := false
const ARQ_CONFIG := "user://config.cfg"
const RESOLUCOES := [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160)]
const FPS_OPCOES := [30, 60, 120, 144, 240, 0]

signal modo_controle_mudou


func carregar_config() -> void:
	var c := ConfigFile.new()
	if c.load(ARQ_CONFIG) == OK:
		dificuldade = float(c.get_value("jogo", "dificuldade", dificuldade))
		sensibilidade = clampf(float(c.get_value("jogo", "sensibilidade", sensibilidade)), 0.5, 2.0)
		modo_controle = str(c.get_value("controles", "modo", modo_controle))
		sens_h = clampf(float(c.get_value("controles", "sens_h", sens_h)), 0.1, 4.0)
		sens_v = clampf(float(c.get_value("controles", "sens_v", sens_v)), 0.1, 4.0)
		inverter_y = bool(c.get_value("controles", "inverter_y", inverter_y))
		assistencia_mira = bool(c.get_value("controles", "assistencia_mira", assistencia_mira))
		fov = clampf(float(c.get_value("video", "fov", fov)), 55.0, 95.0)
		escala_hud = clampf(float(c.get_value("video", "escala_hud", escala_hud)), 0.7, 1.4)
		pixel_altura = int(c.get_value("video", "pixel_filtro", pixel_altura))
		pixel_niveis = int(c.get_value("video", "pixel_filtro_niveis", pixel_niveis))
		fps_max = int(c.get_value("video", "fps_max", fps_max))
		vsync = bool(c.get_value("video", "vsync", vsync))
		_video_salvo = c.has_section_key("video", "modo_janela")
		modo_janela = str(c.get_value("video", "modo_janela", modo_janela))
		resolucao = c.get_value("video", "resolucao", resolucao)
		Teclas.carregar(c)


func salvar_config() -> void:
	var c := ConfigFile.new()
	c.set_value("jogo", "dificuldade", dificuldade)
	c.set_value("jogo", "sensibilidade", sensibilidade)
	c.set_value("controles", "modo", modo_controle)
	c.set_value("controles", "sens_h", sens_h)
	c.set_value("controles", "sens_v", sens_v)
	c.set_value("controles", "inverter_y", inverter_y)
	c.set_value("controles", "assistencia_mira", assistencia_mira)
	c.set_value("video", "fov", fov)
	c.set_value("video", "escala_hud", escala_hud)
	c.set_value("video", "pixel_filtro", pixel_altura)
	c.set_value("video", "pixel_filtro_niveis", pixel_niveis)
	c.set_value("video", "fps_max", fps_max)
	c.set_value("video", "vsync", vsync)
	if _video_salvo:
		c.set_value("video", "modo_janela", modo_janela)
		c.set_value("video", "resolucao", resolucao)
	Teclas.salvar(c)
	if not args.has("sem_salvar"):
		c.save(ARQ_CONFIG)


# ------------------------------------------------------------------ plataforma e controles

## true = teclado e mouse; false = toque e joystick virtual.
func controle_pc() -> bool:
	var m: String = args.get("controle", modo_controle)
	if m == "pc":
		return true
	if m == "toque":
		return false
	return not _toque_detectado


## Celular/tablet: app Android/iOS, ou navegador de aparelho de toque (sistema móvel ou ponteiro
## principal grosso, sem mouse). Um notebook com tela de toque continua sendo PC (tem ponteiro fino).
func _detectar_toque() -> bool:
	if OS.has_feature("android") or OS.has_feature("ios"):
		return true
	if OS.has_feature("web"):
		if OS.has_feature("web_android") or OS.has_feature("web_ios"):
			return true
		var r = JavaScriptBridge.eval("""(function () {
			var mm = window.matchMedia ? function (q) { return window.matchMedia(q).matches; } : function () { return false; };
			var ua = navigator.userAgent || '';
			var movel = /Android|iPhone|iPad|iPod|Mobile/i.test(ua) || (navigator.maxTouchPoints > 1 && /Macintosh/.test(ua));
			var grosso = mm('(pointer: coarse)') && !mm('(any-pointer: fine)');
			return movel || grosso;
		})()""", true)
		return r == true
	return false


func definir_modo_controle(m: String) -> void:
	modo_controle = m
	salvar_config()
	aplicar_modo_entrada()
	modo_controle_mudou.emit()


## No PC o mouse é mouse (o toque não é emulado); no modo toque, o mouse vira dedo (testes no PC).
func aplicar_modo_entrada() -> void:
	Input.emulate_touch_from_mouse = not controle_pc()
	if not controle_pc():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func aplicar_video() -> void:
	Engine.max_fps = fps_max
	if OS.has_feature("web") or DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	if not _video_salvo:
		return
	var tela := DisplayServer.window_get_current_screen()
	match modo_janela:
		"tela_cheia":
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		"sem_bordas":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
			DisplayServer.window_set_position(DisplayServer.screen_get_position(tela))
			DisplayServer.window_set_size(DisplayServer.screen_get_size(tela))
		_:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			var t := Vector2i(mini(resolucao.x, DisplayServer.screen_get_size(tela).x), mini(resolucao.y, DisplayServer.screen_get_size(tela).y))
			DisplayServer.window_set_size(t)
			DisplayServer.window_set_position(DisplayServer.screen_get_position(tela) + (DisplayServer.screen_get_size(tela) - t) / 2)


func definir_video(janela: String, res: Vector2i) -> void:
	modo_janela = janela
	resolucao = res
	_video_salvo = true
	salvar_config()
	aplicar_video()


func _ready() -> void:
	carregar_config()
	for id in ELENCO_JOGAVEL:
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
	_toque_detectado = _detectar_toque()
	aplicar_modo_entrada()
	aplicar_video()
	multiplayer.peer_connected.connect(_peer_entrou)
	multiplayer.peer_disconnected.connect(_peer_saiu)
	multiplayer.connected_to_server.connect(func(): conexao_mudou.emit("Conectado! Escolha seu personagem."))
	multiplayer.connection_failed.connect(func(): sair(); conexao_mudou.emit("Não foi possível conectar."))
	multiplayer.server_disconnected.connect(func(): sair(); conexao_mudou.emit("O anfitrião saiu."))


func kit(id: String) -> Kit:
	return kits[id]


# ------------------------------------------------------------------ rede

func criar_sala(endereco_local: String = "*") -> Error:
	sair()
	var peer := ENetMultiplayerPeer.new()
	peer.set_bind_ip(endereco_local)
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


## Sala online: o anfitrião recebe um código de 4 letras para passar ao amigo.
func criar_sala_online() -> void:
	sair()
	online = SalaOnline.new()
	add_child(online)
	online.estado.connect(func(t): conexao_mudou.emit(t))
	online.falhou.connect(func(t): sair(); conexao_mudou.emit(t); lobby_mudou.emit())
	online.hospedar(String(args.get("codigo", "")))
	multiplayer.multiplayer_peer = online.rtc
	em_rede = true
	sou_host = true
	escolhas = ["", ""]


func entrar_online(cod: String) -> Error:
	cod = SalaOnline.limpar_codigo(cod)
	if cod.length() != SalaOnline.TAM_CODIGO:
		return ERR_INVALID_PARAMETER
	sair()
	online = SalaOnline.new()
	add_child(online)
	online.estado.connect(func(t): conexao_mudou.emit(t))
	online.falhou.connect(func(t): sair(); conexao_mudou.emit(t); lobby_mudou.emit())
	online.entrar(cod)
	multiplayer.multiplayer_peer = online.rtc
	em_rede = true
	sou_host = false
	escolhas = ["", ""]
	return OK


func codigo_sala() -> String:
	return online.codigo if online else ""


func sair() -> void:
	if online:
		online.encerrar()
		online.queue_free()
		online = null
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
	if sou_host and id in ELENCO_JOGAVEL:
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
