extends Node
## Telas: menu → seleção (treino) ou sala (amigo) → partida → fim/revanche.
## Argumentos para testes (após "--"):
##   --auto=treino --p1=pantera --p2=golem [--bot1]       partida local direta
##   --auto=host --kit=golem [--bot]                       cria sala e inicia quando o amigo escolher
##   --auto=join --ip=127.0.0.1 --kit=arqueiro [--bot]     entra na sala
##   --sair-apos=SEG  --resultado=arquivo.json  --captura=arquivo.png --captura-em=SEG

const DESCRICOES := {
	"pantera": "Corpo a corpo equilibrado. Investida longa, cabo que atordoa, esquiva lateral e golpe carregado.",
	"golem": "Tanque pesado, sem esquiva. Agarra (Terra), gira (Ar), onda lenta (Água) e Berserk (Fogo). Fortifique um elemento.",
	"arqueiro": "Ágil, à distância. Flecha precisa, disparo triplo, adaga, salto longo e Chuva de Flechas.",
}

var ui: Control
var tela: Control
var partida: Partida
var controles: ControlesToque
var escolha := ["pantera", "golem"]
var _contexto := "treino"
var _status: Label
var _resultado_salvo := false
var partidas_terminadas := 0


func _ready() -> void:
	ui = Control.new()
	ui.name = "UI"
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var camada := CanvasLayer.new()
	camada.layer = 10
	add_child(camada)
	camada.add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# botão de tela cheia: camada própria, acima do HUD e dos menus
	var camada_tc := CanvasLayer.new()
	camada_tc.layer = 20
	add_child(camada_tc)
	camada_tc.add_child(BotaoTelaCheia.new())
	ui.theme = _tema()
	Jogo.conexao_mudou.connect(func(t): if _status: _status.text = t)
	Jogo.lobby_mudou.connect(func(): if _contexto == "sala" and tela: _tela_sala())
	Jogo.partida_rede_iniciada.connect(_iniciar_rede)
	Jogo.revanche_rede.connect(func(): if partida: _limpar_tela(); partida.reiniciar())
	var a := Jogo.args
	if a.has("sair-apos"):
		get_tree().create_timer(float(a["sair-apos"])).timeout.connect(_sair_auto)
	if a.has("captura"):
		get_tree().create_timer(float(a.get("captura-em", "3"))).timeout.connect(_capturar)
	match a.get("auto", ""):
		"treino":
			escolha = [a.get("p1", "pantera"), a.get("p2", "golem")]
			_iniciar_local()
		"host":
			_contexto = "sala"
			Jogo.criar_sala()
			Jogo.lobby_mudou.connect(_auto_host)
			Jogo.escolher(a.get("kit", "pantera"))
		"join":
			_contexto = "sala"
			Jogo.entrar(a.get("ip", "127.0.0.1"))
			multiplayer.connected_to_server.connect(func(): Jogo.escolher(a.get("kit", "arqueiro")))
		"selecao":
			_tela_selecao()
		"vitrine":
			_vitrine(a.get("vista", "costas"))
		"camera":
			escolha = ["arqueiro", "golem"]
			_iniciar_local()
			var roteiro: Node = load("res://scripts/debug/cenario_camera.gd").new()
			partida.add_child(roteiro)
			roteiro.configurar(partida, a.get("cenario", "muro"))
		_:
			_tela_menu()


func _auto_host() -> void:
	if Jogo.pode_iniciar() and partida == null:
		Jogo.iniciar_rede()


# ------------------------------------------------------------------ tema e utilitários

func _tema() -> Theme:
	var t := Theme.new()
	t.default_font_size = 26
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("a698c8")
	normal.border_color = Color("e2a93a")
	normal.set_border_width_all(4)
	normal.set_corner_radius_all(14)
	normal.content_margin_left = 24; normal.content_margin_right = 24
	normal.content_margin_top = 12; normal.content_margin_bottom = 12
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color("c3b7e0")
	var press := normal.duplicate() as StyleBoxFlat
	press.bg_color = Color("2f9e86")
	var dis := normal.duplicate() as StyleBoxFlat
	dis.bg_color = Color("6a6380")
	dis.border_color = Color("8a8070")
	t.set_stylebox("normal", "Button", normal)
	t.set_stylebox("hover", "Button", hover)
	t.set_stylebox("pressed", "Button", press)
	t.set_stylebox("disabled", "Button", dis)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", Color("1d1830"))
	t.set_color("font_hover_color", "Button", Color("1d1830"))
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_color", "Label", Color.WHITE)
	t.set_color("font_outline_color", "Label", Color("1d1830"))
	t.set_constant("outline_size", "Label", 6)
	var painel := StyleBoxFlat.new()
	painel.bg_color = Color(0.12, 0.1, 0.2, 0.86)
	painel.set_corner_radius_all(18)
	painel.border_color = Color("e2a93a")
	painel.set_border_width_all(3)
	painel.content_margin_left = 18; painel.content_margin_right = 18
	painel.content_margin_top = 14; painel.content_margin_bottom = 14
	t.set_stylebox("panel", "PanelContainer", painel)
	var campo := StyleBoxFlat.new()
	campo.bg_color = Color(1, 1, 1, 0.9)
	campo.set_corner_radius_all(10)
	campo.content_margin_left = 14
	t.set_stylebox("normal", "LineEdit", campo)
	t.set_color("font_color", "LineEdit", Color("1d1830"))
	return t


func _limpar_tela() -> void:
	if tela:
		tela.queue_free()
		tela = null
	_status = null


func _nova_tela(fundo := true) -> VBoxContainer:
	_limpar_tela()
	tela = Control.new()
	tela.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(tela)
	if fundo:
		var bg := ColorRect.new()
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg.color = Color(0.1, 0.25, 0.2, 1.0) if partida == null else Color(0, 0, 0, 0.55)
		tela.add_child(bg)
	var centro := CenterContainer.new()
	centro.set_anchors_preset(Control.PRESET_FULL_RECT)
	tela.add_child(centro)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	centro.add_child(v)
	return v


func _titulo(pai: Control, txt: String, tam := 64, cor := Color("ffd45a")) -> Label:
	var l := Label.new()
	l.text = txt
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_color", cor)
	l.add_theme_constant_override("outline_size", maxi(6, tam / 6))
	pai.add_child(l)
	return l


func _botao(pai: Control, txt: String, f: Callable, min_w := 360) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(min_w, 72)
	b.pressed.connect(f)
	pai.add_child(b)
	return b


# ------------------------------------------------------------------ menu

func _tela_menu() -> void:
	_encerrar_partida()
	Jogo.sair()
	_contexto = "menu"
	var v := _nova_tela()
	_titulo(v, "PvPx", 110)
	_titulo(v, "Arena da Clareira — protótipo", 26, Color.WHITE)
	v.add_child(Control.new())
	_botao(v, "Treino (contra o computador)", func(): _contexto = "treino"; _tela_selecao(), 460)
	var amigo := _botao(v, "Jogar com um amigo", _tela_amigo, 460)
	if OS.has_feature("web"):
		# navegador não abre conexões UDP (ENet): no site, só o treino
		amigo.disabled = true
		amigo.text = "Jogar com um amigo (só no app)"


func _cartao(pai: Control, id: String, selecionado: bool, ao_clicar: Callable) -> void:
	var k := Jogo.kit(id)
	var b := Button.new()
	b.custom_minimum_size = Vector2(300, 250)
	b.toggle_mode = true
	b.button_pressed = selecionado
	b.pressed.connect(ao_clicar)
	b.clip_text = false
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 14; v.offset_right = -14; v.offset_top = 12; v.offset_bottom = -12
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var n := Label.new()
	n.text = k.nome
	n.add_theme_font_size_override("font_size", 28)
	n.add_theme_color_override("font_color", Color("ffd45a") if selecionado else Color.WHITE)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(n)
	var c := Label.new()
	c.text = "%s · Vida %d" % [k.classe, k.vida]
	c.add_theme_font_size_override("font_size", 19)
	c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(c)
	var d := Label.new()
	d.text = DESCRICOES[id]
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.add_theme_font_size_override("font_size", 17)
	d.custom_minimum_size = Vector2(260, 0)
	d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(d)
	pai.add_child(b)


func _tela_selecao() -> void:
	_encerrar_partida()
	var v := _nova_tela()
	_titulo(v, "Escolha seu personagem", 44)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(h)
	for id in Jogo.ORDEM:
		_cartao(h, id, escolha[0] == id, func(): escolha[0] = id; _tela_selecao())
	var h2 := HBoxContainer.new()
	h2.alignment = BoxContainer.ALIGNMENT_CENTER
	h2.add_theme_constant_override("separation", 12)
	v.add_child(h2)
	var l := Label.new()
	l.text = "Oponente:"
	h2.add_child(l)
	for id in Jogo.ORDEM:
		var b := Button.new()
		b.text = Jogo.kit(id).nome
		b.toggle_mode = true
		b.button_pressed = escolha[1] == id
		b.add_theme_font_size_override("font_size", 20)
		b.pressed.connect(func(): escolha[1] = id; _tela_selecao())
		h2.add_child(b)
	var h3 := HBoxContainer.new()
	h3.alignment = BoxContainer.ALIGNMENT_CENTER
	h3.add_theme_constant_override("separation", 24)
	v.add_child(h3)
	_botao(h3, "Voltar", _tela_menu, 220)
	_botao(h3, "LUTAR!", _iniciar_local, 300)


func _tela_amigo() -> void:
	_encerrar_partida()
	_contexto = "amigo"
	var v := _nova_tela()
	_titulo(v, "Jogar com um amigo", 48)
	var info := Label.new()
	info.text = "Os dois aparelhos precisam estar na mesma rede Wi-Fi."
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(info)
	_botao(v, "Criar sala", _criar_sala_ui, 420)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(h)
	var ip := LineEdit.new()
	ip.placeholder_text = "IP do amigo (ex.: 192.168.0.10)"
	ip.custom_minimum_size = Vector2(380, 64)
	ip.text = Jogo.args.get("ip", "")
	h.add_child(ip)
	_botao(h, "Entrar", func(): _entrar_ui(ip.text), 180)
	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_status)
	_botao(v, "Voltar", _tela_menu, 220)


func _criar_sala_ui() -> void:
	if Jogo.criar_sala() == OK:
		_contexto = "sala"
		_tela_sala()
	elif _status:
		_status.text = "Não foi possível criar a sala."


func _entrar_ui(ip: String) -> void:
	ip = ip.strip_edges()
	if ip == "":
		_status.text = "Digite o IP mostrado no aparelho do amigo."
		return
	if Jogo.entrar(ip) == OK:
		_contexto = "sala"
		_tela_sala()


func _tela_sala() -> void:
	var texto_status := _status.text if _status else ""
	var v := _nova_tela()
	var eu := Jogo.meu_slot()
	_titulo(v, "Sala — " + ("você é o anfitrião" if Jogo.sou_host else "você é o convidado"), 36)
	if Jogo.sou_host:
		var ipl := Label.new()
		ipl.text = "IP desta sala: %s" % Jogo.ip_local()
		ipl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ipl.add_theme_font_size_override("font_size", 30)
		ipl.add_theme_color_override("font_color", Color("ffd45a"))
		v.add_child(ipl)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(h)
	for id in Jogo.ORDEM:
		_cartao(h, id, Jogo.escolhas[eu] == id, func(): Jogo.escolher(id))
	var amigo := Label.new()
	var outro: String = Jogo.escolhas[1 - eu]
	var conectado := Jogo.tem_convidado() if Jogo.sou_host else Jogo.conectado()
	amigo.text = ("Amigo escolheu: " + Jogo.kit(outro).nome) if outro != "" else ("Aguardando o amigo escolher..." if conectado else "Aguardando conexão...")
	amigo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(amigo)
	_status = Label.new()
	_status.text = texto_status
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.add_theme_font_size_override("font_size", 20)
	v.add_child(_status)
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 24)
	v.add_child(hb)
	_botao(hb, "Sair da sala", _tela_menu, 240)
	if Jogo.sou_host:
		var b := _botao(hb, "COMEÇAR", Jogo.iniciar_rede, 280)
		b.disabled = not Jogo.pode_iniciar()
	else:
		var l := Label.new()
		l.text = "O anfitrião começa a partida."
		hb.add_child(l)


# ------------------------------------------------------------------ partida

func _encerrar_partida() -> void:
	if partida:
		partida.queue_free()
		partida = null
	if controles:
		controles.queue_free()
		controles = null


func _criar_partida(cfg: Dictionary) -> void:
	_encerrar_partida()
	_limpar_tela()
	_resultado_salvo = false
	partida = Partida.new()
	partida.name = "Partida"
	add_child(partida)
	partida.iniciar(cfg)
	partida.terminou.connect(_tela_fim)
	if not cfg["bots"][cfg["local_idx"]] or Jogo.args.has("hud"):
		controles = ControlesToque.new()
		controles.partida = partida
		ui.add_child(controles)
		ui.move_child(controles, 0)
		controles.sair_pedido.connect(_tela_pausa)
		partida.controles = controles
	elif Jogo.args.has("captura"):
		controles = ControlesToque.new()
		controles.partida = partida
		ui.add_child(controles)


func _iniciar_local() -> void:
	_contexto = "treino"
	var bot1 := Jogo.args.has("bot1")
	_criar_partida({"modo": "local", "kits": escolha.duplicate(), "local_idx": 0, "bots": [bot1, true],
		"dificuldade": float(Jogo.args.get("dificuldade", "0.6"))})


func _iniciar_rede(kits: Array) -> void:
	_contexto = "rede"
	var eu := Jogo.meu_slot()
	var bot_local := Jogo.args.has("bot")
	var bots := [false, false]
	bots[eu] = bot_local
	_criar_partida({"modo": "host" if Jogo.sou_host else "cliente", "kits": kits, "local_idx": eu, "bots": bots})


func _tela_pausa() -> void:
	var v := _nova_tela()
	_titulo(v, "Pausa", 56)
	_botao(v, "Continuar", _limpar_tela)
	if _contexto == "treino":
		_botao(v, "Recomeçar", func(): _limpar_tela(); partida.reiniciar())
	_botao(v, "Sair para o menu", _tela_menu)


func _tela_fim(vencedor: int, atualizar := false) -> void:
	if partida == null:
		return
	if not atualizar:
		partidas_terminadas += 1
		_resultado_salvo = false
		_salvar_resultado()
	if not atualizar and Jogo.args.has("revanche") and partidas_terminadas < int(Jogo.args["revanche"]) + 1:
		get_tree().create_timer(0.5).timeout.connect(func():
			if _contexto == "rede":
				Jogo.pedir_revanche()
			else:
				_limpar_tela()
				partida.reiniciar())
	var v := _nova_tela()
	var eu := partida.local_idx
	var ganhou := vencedor == eu
	_titulo(v, "VITÓRIA!" if ganhou else "DERROTA", 84, Color("ffd45a") if ganhou else Color("ff6a5a"))
	_titulo(v, "%s venceu" % partida.lutadores[vencedor].kit.nome, 34, Color.WHITE)
	if _contexto == "rede":
		var p := Jogo.pronto_revanche
		var st := Label.new()
		st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		st.text = "Revanche: você %s · amigo %s" % ["✓" if p[Jogo.meu_slot()] else "…", "✓" if p[1 - Jogo.meu_slot()] else "…"]
		v.add_child(st)
		_botao(v, "Revanche", func(): Jogo.pedir_revanche())
		_botao(v, "Sair para o menu", _tela_menu)
		Jogo.lobby_mudou.connect(func(): if partida and partida.acabou and tela: _tela_fim(vencedor, true), CONNECT_ONE_SHOT)
	else:
		_botao(v, "Revanche", func(): _limpar_tela(); partida.reiniciar())
		_botao(v, "Trocar personagem", _tela_selecao)
		_botao(v, "Menu", _tela_menu)


# ------------------------------------------------------------------ automação (testes)

## Os três personagens lado a lado na arena, para revisão visual (frente, costas, 3/4).
func _vitrine(vista: String) -> void:
	partida = Partida.new()
	add_child(partida)
	partida.iniciar({"modo": "teste", "kits": ["pantera", "golem"], "local_idx": 0, "bots": [false, false]})
	var extra := Lutador.new()
	extra.configurar(Jogo.kit("arqueiro"), 1, partida)
	partida.add_child(extra)
	var ls := [partida.lutadores[0], partida.lutadores[1], extra]
	var xs := [-2.2, 0.4, 2.8]
	var y := 0.0 if vista == "frente" else PI
	if vista == "34":
		y = PI * 0.8
	for i in 3:
		ls[i].reiniciar(Vector3(xs[i], 0.05, 0), y)
		ls[i].set_physics_process(false)
	partida.set_physics_process(false)
	var cam := Camera3D.new()
	partida.add_child(cam)
	cam.fov = 40
	cam.position = Vector3(0.3, 1.5, -8.5)
	cam.look_at(Vector3(0.3, 1.0, 0), Vector3.UP)
	if Jogo.args.has("foco"):
		var f := int(Jogo.args["foco"])
		var alvo := Vector3(xs[f], ls[f].kit.altura * 0.55, 0)
		var ang := deg_to_rad(float(Jogo.args.get("ang", "0")))
		cam.position = alvo + Vector3(sin(ang), 0.15, -cos(ang)) * (2.6 + ls[f].kit.altura)
		cam.look_at(alvo, Vector3.UP)
	cam.current = true
	var acao: String = Jogo.args.get("acao", "")
	if acao != "":
		for l in ls:
			l.acao = ""
		var idx := int(Jogo.args.get("quem", "0"))
		ls[idx].acao = acao
		ls[idx].fase = Jogo.args.get("fase", "preparo")
		ls[idx].acao_t = float(Jogo.args.get("t", "0.3"))




func _salvar_resultado() -> void:
	if _resultado_salvo or not Jogo.args.has("resultado") or partida == null:
		return
	_resultado_salvo = true
	var r := {
		"modo": partida.modo, "vencedor": partida.vencedor, "partidas_terminadas": partidas_terminadas, "acabou": partida.acabou,
		"tempo": partida.tempo,
		"lutadores": [],
		"eventos": partida.log_eventos(),
	}
	for l in partida.lutadores:
		r["lutadores"].append({"kit": l.kit.id, "vida": l.vida, "morto": l.morto, "acoes": l.estatisticas["acoes"], "acertos": l.estatisticas["acertos"]})
	var f := FileAccess.open(Jogo.args["resultado"], FileAccess.WRITE)
	f.store_string(JSON.stringify(r, "  "))
	f.close()


func _sair_auto() -> void:
	_salvar_resultado()
	Jogo.sair()
	get_tree().quit()


func _capturar() -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(Jogo.args["captura"])
	print("CAPTURA ", Jogo.args["captura"])
	if Jogo.args.has("sair-apos-captura"):
		get_tree().quit()
