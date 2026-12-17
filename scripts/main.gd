extends Node
## Telas: menu → seleção (treino) ou sala (amigo) → partida → fim/revanche.
## Argumentos para testes (após "--"):
##   --auto=treino --p1=pantera --p2=golem [--bot1]       partida local direta
##   --auto=host --kit=golem [--bot]                       cria sala e inicia quando o amigo escolher
##   --auto=join --ip=127.0.0.1 --kit=arqueiro [--bot]     entra na sala
##   --sair-apos=SEG  --resultado=arquivo.json  --captura=arquivo.png --captura-em=SEG

const DESCRICOES := {
	"tanuki": "Estilingue, fumaça e uma armadilha que reage à pisada do rival.",
	"pantera": "Corpo a corpo equilibrado. Investida longa, cabo que atordoa, esquiva lateral e golpe carregado.",
	"golem": "Tanque pesado, sem esquiva. Agarra (Terra), gira (Ar), onda lenta (Água) e Berserk (Fogo). Fortifique um elemento.",
	"arqueiro": "Ágil, à distância. Flecha precisa, disparo triplo, adaga, salto longo e Chuva de Flechas.",
	"kabuto": "Besouro de sumô. Empurra com as palmas, investe de chifre, agarra até o muro e fecha a carapaça.",
	"saru": "Macaco acrobático com bastão telescópico. Combo de três golpes, estocada longa, defesa frontal, salto e o Bastão Colossal.",
}

var ui: Control
var tela: Control
var partida: Partida
var controles: HudCombate
var escolha := ["pantera", "golem"]
var _contexto := "treino"
var _status: Label
var _resultado_salvo := false
var partidas_terminadas := 0


func _ready() -> void:
	var ret := Retratos.new()
	ret.name = "Retratos"
	add_child(ret)
	process_mode = Node.PROCESS_MODE_ALWAYS   # menus funcionam com a luta pausada
	Jogo.modo_controle_mudou.connect(_trocar_hud)
	ui = Control.new()
	ui.name = "UI"
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var camada := CanvasLayer.new()
	camada.layer = 10
	add_child(camada)
	camada.add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# botão de tela cheia: camada própria, acima do HUD e dos menus
	filtro_pixel = FiltroPixel.new()
	add_child(filtro_pixel)
	var camada_tc := CanvasLayer.new()
	camada_tc.layer = 20
	add_child(camada_tc)
	camada_tc.add_child(BotaoTelaCheia.new())
	ui.theme = TemaUI.tema()
	Jogo.conexao_mudou.connect(func(t): if _status: _status.text = t)
	Jogo.lobby_mudou.connect(func(): if _contexto == "sala" and tela: _tela_sala())
	Jogo.partida_rede_iniciada.connect(_iniciar_rede)
	Jogo.revanche_rede.connect(func(): if partida: _limpar_tela(); partida.reiniciar())
	var a := Jogo.args
	if a.has("sair-apos"):
		get_tree().create_timer(float(a["sair-apos"])).timeout.connect(_sair_auto)
	if a.has("captura"):
		get_tree().create_timer(float(a.get("captura-em", "3"))).timeout.connect(_capturar)
	if a.has("telemetria"):
		_telemetria()
	match a.get("auto", ""):
		"treino":
			escolha = [a.get("p1", "pantera"), a.get("p2", "golem")]
			_iniciar_local()
		"host":
			_contexto = "sala"
			Jogo.criar_sala()
			Jogo.lobby_mudou.connect(_auto_host)
			Jogo.escolher(a.get("kit", "pantera"))
		"host_online":
			_contexto = "sala"
			Jogo.criar_sala_online()
			Jogo.lobby_mudou.connect(_auto_host)
			Jogo.escolher(a.get("kit", "pantera"))
			_tela_sala()
		"join_online":
			_contexto = "sala"
			Jogo.entrar_online(a.get("sala", ""))
			multiplayer.connected_to_server.connect(func(): Jogo.escolher(a.get("kit", "arqueiro")))
			_tela_sala()
		"join":
			_contexto = "sala"
			Jogo.entrar(a.get("ip", "127.0.0.1"))
			multiplayer.connected_to_server.connect(func(): Jogo.escolher(a.get("kit", "arqueiro")))
		"selecao":
			_tela_selecao()
		"config":
			_tela_menu()
			_abrir_config(int(a.get("aba", "0")))
		"vitrine":
			_vitrine(a.get("vista", "costas"))
		"camera":
			escolha = ["arqueiro", "golem"]
			_iniciar_local()
			var roteiro: Node = load("res://scripts/debug/cenario_camera.gd").new()
			partida.add_child(roteiro)
			roteiro.configurar(partida, a.get("cenario", "muro"))
		_:
			if a.has("sala"):
				# link de convite: ?sala=CODIGO entra direto na sala do amigo
				_tela_amigo()
				_entrar_online_ui(a["sala"])
			else:
				_tela_menu()


func _auto_host() -> void:
	if Jogo.pode_iniciar() and partida == null:
		Jogo.iniciar_rede()


# ------------------------------------------------------------------ tema e utilitários

# ------------------------------------------------------------------ utilitários de tela (todos com TemaUI)

var fundo: FundoMenu
var _sobreposicao: Control       # configurações por cima de outra tela


func _garantir_fundo() -> void:
	if fundo == null and partida == null:
		fundo = FundoMenu.new()
		fundo.name = "FundoMenu"
		add_child(fundo)
		move_child(fundo, 0)


func _remover_fundo() -> void:
	if fundo:
		fundo.queue_free()
		fundo = null


func _limpar_tela() -> void:
	_pausa_aberta = false
	if tela:
		tela.queue_free()
		tela = null
	_fechar_config()
	_status = null
	var bt := BotaoTelaCheia.instancia()
	if bt:
		bt.padrao()


func _margens() -> Vector4:
	var m := TemaUI.margens_seguras(get_viewport())
	return Vector4(maxf(24.0, m.x + 12.0), maxf(18.0, m.y + 10.0), maxf(24.0, m.z + 12.0), maxf(18.0, m.w + 10.0))


## Tela vazia que cobre tudo e bloqueia toques para o que está por baixo.
func _tela_base(escurecer := 0.0) -> Control:
	_limpar_tela()
	tela = Control.new()
	tela.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tela.mouse_filter = Control.MOUSE_FILTER_STOP
	ui.add_child(tela)
	if escurecer > 0.0:
		var bg := ColorRect.new()
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bg.color = Color(TemaUI.GRAFITE_ESCURO, escurecer)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tela.add_child(bg)
	return tela


## Painel centralizado com título; devolve o VBox de conteúdo.
func _nova_tela(_fundo := true, titulo := "", escurecer := 0.55) -> VBoxContainer:
	_garantir_fundo()
	var t := _tela_base(escurecer)
	var centro := CenterContainer.new()
	centro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.add_child(centro)
	var painel := PanelContainer.new()
	centro.add_child(painel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	painel.add_child(v)
	if titulo != "":
		_titulo(v, titulo, 44)
	return v


func _titulo(pai: Control, txt: String, tam := 64, cor := TemaUI.CREME) -> Label:
	var l := Label.new()
	l.text = txt
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", TemaUI.fonte_titulo())
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_color", cor)
	l.add_theme_constant_override("outline_size", maxi(6, tam / 7))
	pai.add_child(l)
	return l


func _rotulo(pai: Control, txt: String, tam := 22, cor := TemaUI.CREME) -> Label:
	var l := Label.new()
	l.text = txt
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_color", cor)
	pai.add_child(l)
	return l


## Botão do tema. primario = vermelho (ação principal); senão grafite.
func _botao(pai: Control, txt: String, f: Callable, min_w := 360, primario := false, tam := 26, alt := 70) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(min_w, alt)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", tam)
	if primario:
		b.theme_type_variation = "BotaoPrimario"
	b.pressed.connect(f)
	pai.add_child(b)
	return b


# ------------------------------------------------------------------ menu principal

func _tela_menu() -> void:
	_encerrar_partida()
	Jogo.sair()
	_contexto = "menu"
	_garantir_fundo()
	var t := _tela_base(0.0)
	var m := _margens()
	# faixa escura à esquerda, atrás do logo e dos botões (como na referência)
	var faixa := TextureRect.new()
	var grad := Gradient.new()
	grad.set_color(0, Color(TemaUI.GRAFITE_ESCURO, 0.92))
	grad.set_color(1, Color(TemaUI.GRAFITE_ESCURO, 0.0))
	grad.add_point(0.55, Color(TemaUI.GRAFITE_ESCURO, 0.7))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.width = 256
	gt.height = 4
	faixa.texture = gt
	faixa.stretch_mode = TextureRect.STRETCH_SCALE
	faixa.anchor_bottom = 1.0
	faixa.anchor_right = 0.58
	faixa.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.add_child(faixa)
	# coluna da esquerda: logo + Jogar (maior, vermelho) + Jogar com um amigo
	var col := VBoxContainer.new()
	col.anchor_top = 0.5
	col.anchor_bottom = 0.5
	col.offset_left = m.x + 30.0
	col.offset_top = -300
	col.offset_bottom = 300
	col.offset_right = m.x + 30.0 + 520.0
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 22)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.add_child(col)
	var logo := TextureRect.new()
	logo.texture = load("res://assets/ui/logo_pvpx.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(500, 167)
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(logo)
	var esp := Control.new()
	esp.custom_minimum_size = Vector2(0, 24)
	col.add_child(esp)
	# Jogar abre a escolha de personagens (seu e do oponente) antes da luta
	var jogar := _botao(col, "Jogar", func(): _contexto = "treino"; _tela_selecao(), 470, true, 50, 104)
	jogar.name = "Jogar"
	var amigo := _botao(col, "Jogar com um amigo", _tela_amigo, 330, false, 21, 54)
	amigo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	# engrenagem no canto superior direito; tela cheia ao lado dela
	var eng := BotaoIcone.criar("engrenagem", 70.0)
	eng.name = "Configuracoes"
	eng.anchor_left = 1.0
	eng.anchor_right = 1.0
	eng.offset_left = -m.z - 70.0
	eng.offset_right = -m.z
	eng.offset_top = m.y
	eng.offset_bottom = m.y + 70.0
	eng.pressed.connect(_abrir_config)
	t.add_child(eng)
	var bt := BotaoTelaCheia.instancia()
	if bt:
		var vp := get_viewport().get_visible_rect().size
		bt.colocar(Vector2(vp.x - m.z - 70.0 - 18.0 - 26.0, m.y + 35.0), 52.0)


# ------------------------------------------------------------------ configurações

var filtro_pixel: FiltroPixel
var _aba := 0                    # aba aberta nas configurações
var _capturando_tecla := ""      # ação esperando a nova tecla (aba Teclas)
var _botoes_tecla := {}          # ação -> Button
var _pausa_aberta := false


func _abrir_config(aba := -1) -> void:
	_fechar_config()
	if aba >= 0:
		_aba = aba
	var pc := Jogo.controle_pc()
	var abas := ["Jogo", "Controles", "Teclas", "Vídeo"] if pc else ["Jogo", "Controles", "Vídeo"]
	_aba = clampi(_aba, 0, abas.size() - 1)
	_sobreposicao = Control.new()
	_sobreposicao.name = "Configuracoes"
	_sobreposicao.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sobreposicao.mouse_filter = Control.MOUSE_FILTER_STOP
	ui.add_child(_sobreposicao)
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(TemaUI.GRAFITE_ESCURO, 0.6)
	_sobreposicao.add_child(bg)
	var centro := CenterContainer.new()
	centro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sobreposicao.add_child(centro)
	var painel := PanelContainer.new()
	painel.custom_minimum_size = Vector2(1040, 0)
	centro.add_child(painel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	painel.add_child(v)
	_titulo(v, "Configurações", 38)
	# abas
	var ha := HBoxContainer.new()
	ha.alignment = BoxContainer.ALIGNMENT_CENTER
	ha.add_theme_constant_override("separation", 10)
	v.add_child(ha)
	for k in abas.size():
		var b := _botao(ha, abas[k], func(): _abrir_config(k), 170, false, 22, 50)
		b.name = "Aba" + abas[k]
		b.theme_type_variation = "Cartao"
		b.toggle_mode = true
		b.button_pressed = k == _aba
	# conteúdo rolável (cabe em 720 de altura)
	var rolagem := ScrollContainer.new()
	rolagem.custom_minimum_size = Vector2(1000, 400)
	rolagem.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(rolagem)
	var c := VBoxContainer.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.add_theme_constant_override("separation", 14)
	rolagem.add_child(c)
	var vaga: Control = null
	match abas[_aba]:
		"Jogo":
			vaga = _config_jogo(c)
		"Controles":
			_config_controles(c, pc)
		"Teclas":
			_config_teclas(c)
		"Vídeo":
			_config_video(c, pc)
	_botao(v, "Pronto", _fechar_config, 560, true, 28, 64).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var bt := BotaoTelaCheia.instancia()
	if bt:
		if vaga:
			# posiciona o botão de tela cheia na linha dele depois que o layout assentar
			await get_tree().process_frame
			await get_tree().process_frame
			if is_instance_valid(vaga) and vaga.is_visible_in_tree():
				bt.colocar(vaga.get_global_rect().get_center(), 50.0)
		else:
			bt.esconder()


## Linha "rótulo .... controle" das configurações.
func _linha(pai: Control, txt: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.custom_minimum_size = Vector2(0, 50)
	pai.add_child(h)
	var l := _rotulo(h, txt, 23)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return h


## Escolha entre opções (botões-cartão). `ao_escolher` recebe o valor.
func _opcoes(pai: Control, txt: String, opcoes: Array, atual: Variant, ao_escolher: Callable, larg := 130) -> void:
	var h := _linha(pai, txt)
	var bs := []
	for o in opcoes:
		var b := _botao(h, str(o[0]), func(): pass, larg, false, 19, 46)
		b.theme_type_variation = "Cartao"
		b.toggle_mode = true
		b.button_pressed = o[1] == atual
		bs.append(b)
		var valor = o[1]
		b.pressed.connect(func():
			for x in bs:
				x.button_pressed = x == b
			ao_escolher.call(valor))


func _deslizante(pai: Control, txt: String, mn: float, mx: float, passo: float, valor: float, fmt: Callable, ao_mudar: Callable) -> HSlider:
	var h := _linha(pai, txt)
	var rv := _rotulo(h, fmt.call(valor), 23, TemaUI.AMBAR)
	rv.custom_minimum_size = Vector2(90, 0)
	rv.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var sl := HSlider.new()
	sl.min_value = mn
	sl.max_value = mx
	sl.step = passo
	sl.value = valor
	sl.custom_minimum_size = Vector2(300, 40)
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.focus_mode = Control.FOCUS_NONE
	sl.value_changed.connect(func(x):
		rv.text = fmt.call(x)
		ao_mudar.call(x))
	h.add_child(sl)
	return sl


func _pct(x: float) -> String:
	return "%d%%" % roundi(x * 100.0)


func _config_jogo(c: Control) -> Control:
	var h := _linha(c, "Tela cheia")
	var vaga := Control.new()
	vaga.custom_minimum_size = Vector2(56, 50)
	h.add_child(vaga)
	_opcoes(c, "Dificuldade do computador", [["Fácil", 0.35], ["Normal", 0.6], ["Difícil", 0.85]], snappedf(Jogo.dificuldade, 0.05), func(x):
		Jogo.dificuldade = x
		Jogo.salvar_config())
	var detectado := "teclado e mouse" if not Jogo._toque_detectado else "toque"
	_opcoes(c, "Controles (detectado: %s)" % detectado, [["Automático", "auto"], ["Teclado e mouse", "pc"], ["Toque", "toque"]], Jogo.modo_controle, func(x):
		Jogo.definir_modo_controle(x)
		_abrir_config.call_deferred(), 150)
	return vaga


func _config_controles(c: Control, pc: bool) -> void:
	if pc:
		_deslizante(c, "Sensibilidade horizontal do mouse", 0.2, 3.0, 0.05, Jogo.sens_h, _pct, func(x):
			Jogo.sens_h = x
			Jogo.salvar_config())
		_deslizante(c, "Sensibilidade vertical do mouse", 0.2, 3.0, 0.05, Jogo.sens_v, _pct, func(x):
			Jogo.sens_v = x
			Jogo.salvar_config())
		_opcoes(c, "Inverter eixo vertical", [["Não", false], ["Sim", true]], Jogo.inverter_y, func(x):
			Jogo.inverter_y = x
			Jogo.salvar_config())
	else:
		_deslizante(c, "Sensibilidade da câmera (toque)", 0.5, 2.0, 0.05, Jogo.sensibilidade, _pct, func(x):
			Jogo.sensibilidade = x
			Jogo.salvar_config())
	_opcoes(c, "Assistência de mira", [["Ligada", true], ["Desligada", false]], Jogo.assistencia_mira, func(x):
		Jogo.assistencia_mira = x
		Jogo.salvar_config())
	_deslizante(c, "Campo de visão da câmera", 55.0, 95.0, 1.0, Jogo.fov, func(x): return "%d°" % roundi(x), func(x):
		Jogo.fov = x
		if partida and partida.camera:
			partida.camera.fov = x
		Jogo.salvar_config())


func _config_teclas(c: Control) -> void:
	_botoes_tecla.clear()
	_capturando_tecla = ""
	var dica := _rotulo(c, "Clique numa tecla e aperte a nova (Esc cancela). O Golem usa a tecla de esquiva para a Água.", 18, TemaUI.CREME.darkened(0.15))
	dica.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dica.custom_minimum_size = Vector2(780, 0)
	for a in Teclas.ACOES:
		var acao: String = a[0]
		var h := _linha(c, a[1])
		h.custom_minimum_size = Vector2(0, 46)
		var b := _botao(h, Teclas.rotulo(acao), func(): _esperar_tecla(acao), 220, false, 20, 44)
		b.name = "Tecla_" + acao
		b.theme_type_variation = "Cartao"
		_botoes_tecla[acao] = b
	var r := _botao(c, "Restaurar padrão", func():
		Teclas.restaurar()
		Jogo.salvar_config()
		_abrir_config(), 320, false, 20, 50)
	r.size_flags_horizontal = Control.SIZE_SHRINK_CENTER


func _esperar_tecla(acao: String) -> void:
	if _capturando_tecla != "" and _botoes_tecla.has(_capturando_tecla):
		_botoes_tecla[_capturando_tecla].text = Teclas.rotulo(_capturando_tecla)
	_capturando_tecla = acao
	_botoes_tecla[acao].text = "Aperte a tecla…"


func _config_video(c: Control, pc: bool) -> void:
	var nativo := not OS.has_feature("web")
	if nativo:
		_opcoes(c, "Modo da janela", [["Janela", "janela"], ["Sem bordas", "sem_bordas"], ["Tela cheia", "tela_cheia"]], Jogo.modo_janela, func(x):
			Jogo.definir_video(x, Jogo.resolucao), 150)
		var res := []
		for r in Jogo.RESOLUCOES:
			res.append(["%d×%d" % [r.x, r.y], r])
		var hr := _linha(c, "Resolução (janela)")
		hr.get_child(0).size_flags_horizontal = Control.SIZE_FILL
		var fluxo := HFlowContainer.new()
		fluxo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fluxo.alignment = FlowContainer.ALIGNMENT_END
		hr.add_child(fluxo)
		var bs := []
		for o in res:
			var b := _botao(fluxo, o[0], func(): pass, 118, false, 17, 44)
			b.theme_type_variation = "Cartao"
			b.toggle_mode = true
			b.button_pressed = o[1] == Jogo.resolucao
			bs.append(b)
			var valor: Vector2i = o[1]
			b.pressed.connect(func():
				for x in bs:
					x.button_pressed = x == b
				Jogo.definir_video(Jogo.modo_janela, valor))
		_opcoes(c, "VSync", [["Ligado", true], ["Desligado", false]], Jogo.vsync, func(x):
			Jogo.vsync = x
			Jogo.salvar_config()
			Jogo.aplicar_video())
	else:
		var n := _rotulo(c, "No navegador, a janela e a resolução seguem o navegador: use o botão de tela cheia (aba Jogo).", 18, TemaUI.CREME.darkened(0.15))
		n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		n.custom_minimum_size = Vector2(780, 0)
	_opcoes(c, "Filtro de pixel", [["Desligado", 0], ["Leve", 360], ["Médio", 240], ["Forte", 160], ["Máximo", 110]], Jogo.pixel_altura, func(x):
		Jogo.pixel_altura = x
		Jogo.salvar_config()
		if filtro_pixel:
			filtro_pixel.atualizar(), 118)
	_opcoes(c, "Cores do filtro", [["Todas", 0], ["Retrô", 12], ["Poucas", 6]], Jogo.pixel_niveis, func(x):
		Jogo.pixel_niveis = x
		Jogo.salvar_config()
		if filtro_pixel:
			filtro_pixel.atualizar(), 118)
	var fps := []
	for f in Jogo.FPS_OPCOES:
		fps.append(["Sem limite" if f == 0 else str(f), f])
	_opcoes(c, "Limite de FPS", fps, Jogo.fps_max, func(x):
		Jogo.fps_max = x
		Jogo.salvar_config()
		Jogo.aplicar_video(), 92)
	if pc:
		_deslizante(c, "Escala da HUD", 0.7, 1.4, 0.05, Jogo.escala_hud, _pct, func(x):
			Jogo.escala_hud = x
			Jogo.salvar_config()
			if controles and is_instance_valid(controles):
				controles._tamanho_layout = Vector2.ZERO)


## Aba Teclas: a próxima tecla ou botão do mouse vira a tecla da ação escolhida.
func _input(ev: InputEvent) -> void:
	if _capturando_tecla == "":
		return
	var valido: bool = (ev is InputEventKey and ev.pressed and not ev.is_echo()) or (ev is InputEventMouseButton and ev.pressed)
	if not valido:
		return
	get_viewport().set_input_as_handled()
	var acao := _capturando_tecla
	_capturando_tecla = ""
	if not (ev is InputEventKey and (ev as InputEventKey).physical_keycode == KEY_ESCAPE):
		var novo: InputEvent
		if ev is InputEventKey:
			novo = InputEventKey.new()
			novo.physical_keycode = (ev as InputEventKey).physical_keycode
		else:
			novo = InputEventMouseButton.new()
			novo.button_index = (ev as InputEventMouseButton).button_index
		Teclas.definir(acao, novo)
		Jogo.salvar_config()
	for a in _botoes_tecla:
		if is_instance_valid(_botoes_tecla[a]):
			_botoes_tecla[a].text = Teclas.rotulo(a)


## PC: Esc fecha as configurações e volta da pausa para a luta.
func _unhandled_input(ev: InputEvent) -> void:
	if not Jogo.controle_pc() or not ev.is_action_pressed("pausa"):
		return
	if _sobreposicao:
		_fechar_config()
		get_viewport().set_input_as_handled()
	elif _pausa_aberta and partida and not partida.acabou:
		_limpar_tela()
		get_viewport().set_input_as_handled()


func _fechar_config() -> void:
	_capturando_tecla = ""
	if _sobreposicao:
		_sobreposicao.queue_free()
		_sobreposicao = null
		var bt := BotaoTelaCheia.instancia()
		if bt:
			if _contexto == "menu" and tela:
				var m := _margens()
				var vp := get_viewport().get_visible_rect().size
				bt.colocar(Vector2(vp.x - m.z - 70.0 - 18.0 - 26.0, m.y + 35.0), 52.0)
			elif partida and controles and controles.is_visible_in_tree():
				controles._tamanho_layout = Vector2.ZERO   # a HUD recoloca ao lado da pausa
			else:
				bt.padrao()


# ------------------------------------------------------------------ personagens (seleção)

func _cartao(pai: Control, id: String, selecionado: bool, ao_clicar: Callable, largura := 286) -> void:
	var k := Jogo.kit(id)
	var b := Button.new()
	b.theme_type_variation = "Cartao"
	b.custom_minimum_size = Vector2(largura, 340)
	b.toggle_mode = true
	b.button_pressed = selecionado
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(ao_clicar)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 14
	v.offset_right = -14
	v.offset_top = 12
	v.offset_bottom = -12
	v.add_theme_constant_override("separation", 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var ret := TextureRect.new()
	ret.texture = Retratos.textura(id)
	ret.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ret.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ret.custom_minimum_size = Vector2(0, 126)
	ret.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(ret)
	var estreito := largura < 260      # cinco ou mais personagens lado a lado
	var n := _rotulo(v, k.nome, 23 if estreito else 26, TemaUI.AMBAR if selecionado else TemaUI.CREME)
	n.add_theme_font_override("font", TemaUI.fonte_titulo())
	_rotulo(v, "%s · Vida %d" % [k.classe, k.vida], 16 if estreito else 18, TemaUI.CREME.darkened(0.15))
	var d := _rotulo(v, DESCRICOES[id], 14 if estreito else 16, TemaUI.CREME.darkened(0.1))
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.custom_minimum_size = Vector2(largura - 34, 0)
	d.add_theme_constant_override("outline_size", 0)
	pai.add_child(b)


func _tela_selecao() -> void:
	_encerrar_partida()
	var v := _nova_tela(true, "Personagens", 0.55)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(h)
	var larg_cartao := mini(286, int((1210.0 - 16.0 * (Jogo.ELENCO_JOGAVEL.size() - 1)) / Jogo.ELENCO_JOGAVEL.size()))
	for id in Jogo.ELENCO_JOGAVEL:
		_cartao(h, id, escolha[0] == id, func(): escolha[0] = id; _tela_selecao(), larg_cartao)
	var h2 := HBoxContainer.new()
	h2.alignment = BoxContainer.ALIGNMENT_CENTER
	h2.add_theme_constant_override("separation", 10)
	v.add_child(h2)
	_rotulo(h2, "Oponente:", 22)
	for id in Jogo.ELENCO_JOGAVEL:
		var b := _botao(h2, Jogo.kit(id).nome, func(): escolha[1] = id; _tela_selecao(), 0, false, 19, 50)
		b.theme_type_variation = "Cartao"
		b.toggle_mode = true
		b.button_pressed = escolha[1] == id
	var h3 := HBoxContainer.new()
	h3.alignment = BoxContainer.ALIGNMENT_CENTER
	h3.add_theme_constant_override("separation", 20)
	v.add_child(h3)
	_botao(h3, "Voltar", _tela_menu, 230)
	var lutar := _botao(h3, "Lutar", _iniciar_local, 330, true, 32)
	lutar.name = "Lutar"


# ------------------------------------------------------------------ jogar com amigo (rede)

func _tela_amigo() -> void:
	_encerrar_partida()
	Jogo.sair()
	_contexto = "amigo"
	var v := _nova_tela(true, "Jogar com um amigo")
	if SalaOnline.disponivel():
		# pela internet: um cria a sala e passa o código; o outro digita o código
		_rotulo(v, "Pela internet: crie uma sala e passe o código para o amigo.", 22)
		_botao(v, "Criar sala online", _criar_sala_online_ui, 460, true)
		var ho := HBoxContainer.new()
		ho.add_theme_constant_override("separation", 12)
		ho.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_child(ho)
		var cod := LineEdit.new()
		cod.placeholder_text = "Código da sala (ex.: K7PX)"
		cod.custom_minimum_size = Vector2(380, 64)
		cod.max_length = 8
		cod.alignment = HORIZONTAL_ALIGNMENT_CENTER
		cod.text = Jogo.args.get("sala", "")
		cod.text_submitted.connect(func(t): _entrar_online_ui(t))
		ho.add_child(cod)
		_botao(ho, "Entrar", func(): _entrar_online_ui(cod.text), 180)
	if OS.has_feature("web"):
		_status = _rotulo(v, "", 20)
		_botao(v, "Voltar", _tela_menu, 230)
		return
	_rotulo(v, "Na mesma rede Wi-Fi (pelo IP):", 22)
	_botao(v, "Criar sala", _criar_sala_ui, 460, not SalaOnline.disponivel())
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
	_status = _rotulo(v, "", 20)
	_botao(v, "Voltar", _tela_menu, 230)


func _criar_sala_online_ui() -> void:
	Jogo.criar_sala_online()
	_contexto = "sala"
	_tela_sala()


func _entrar_online_ui(cod: String) -> void:
	if Jogo.entrar_online(cod) != OK:
		if _status:
			_status.text = "O código tem %d letras ou números." % SalaOnline.TAM_CODIGO
		return
	_contexto = "sala"
	_tela_sala()


## Link que abre o jogo já entrando na sala (o amigo só toca no link).
func _link_convite() -> String:
	var base := "https://gabrielcamargols.github.io/Pvpx/"
	if OS.has_feature("web"):
		var r = JavaScriptBridge.eval("window.location.origin + window.location.pathname", true)
		if typeof(r) == TYPE_STRING and String(r).begins_with("http"):
			base = r
	return "%s?sala=%s" % [base, Jogo.codigo_sala()]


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
	var eu := Jogo.meu_slot()
	var v := _nova_tela(true, "Sala — " + ("você é o anfitrião" if Jogo.sou_host else "você é o convidado"))
	if not Jogo.em_rede:
		# a sala caiu (código errado, sem internet...): mostra o motivo e volta
		_status = _rotulo(v, texto_status, 22, TemaUI.AMBAR)
		_botao(v, "Voltar", _tela_amigo, 240)
		return
	if Jogo.online and Jogo.sou_host:
		var hc := HBoxContainer.new()
		hc.alignment = BoxContainer.ALIGNMENT_CENTER
		hc.add_theme_constant_override("separation", 16)
		v.add_child(hc)
		_rotulo(hc, "Código da sala: %s" % Jogo.codigo_sala(), 34, TemaUI.AMBAR)
		_botao(hc, "Copiar convite", func():
			DisplayServer.clipboard_set(_link_convite())
			if _status: _status.text = "Link copiado! Mande para o amigo.", 250)
	elif Jogo.online:
		_rotulo(v, "Sala %s" % Jogo.codigo_sala(), 28, TemaUI.AMBAR)
	elif Jogo.sou_host:
		_rotulo(v, "IP desta sala: %s" % Jogo.ip_local(), 28, TemaUI.AMBAR)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(h)
	for id in Jogo.ELENCO_JOGAVEL:
		_cartao(h, id, Jogo.escolhas[eu] == id, func(): Jogo.escolher(id), 210)
	var outro: String = Jogo.escolhas[1 - eu]
	var conectado := Jogo.tem_convidado() if Jogo.sou_host else Jogo.conectado()
	_rotulo(v, ("Amigo escolheu: " + Jogo.kit(outro).nome) if outro != "" else ("Aguardando o amigo escolher..." if conectado else "Aguardando conexão..."), 22)
	_status = _rotulo(v, texto_status, 20)
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 20)
	v.add_child(hb)
	_botao(hb, "Sair da sala", _tela_menu, 240)
	if Jogo.sou_host:
		var b := _botao(hb, "Começar", Jogo.iniciar_rede, 280, true)
		b.disabled = not Jogo.pode_iniciar()
	else:
		_rotulo(hb, "O anfitrião começa a partida.", 20)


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
	_remover_fundo()
	_resultado_salvo = false
	partida = Partida.new()
	partida.name = "Partida"
	add_child(partida)
	partida.iniciar(cfg)
	partida.terminou.connect(_tela_fim)
	partida.process_mode = Node.PROCESS_MODE_PAUSABLE   # a pausa do treino congela a luta
	if not cfg["bots"][cfg["local_idx"]] or Jogo.args.has("hud") or Jogo.args.has("captura"):
		_criar_hud(not cfg["bots"][cfg["local_idx"]])


## HUD do modo de controle atual: PC (teclado e mouse) ou toque. Só uma existe por vez.
func _criar_hud(controla: bool) -> void:
	if controles:
		controles.queue_free()
		controles = null
	controles = ControlesPC.new() if Jogo.controle_pc() else ControlesToque.new()
	controles.name = "HUD"
	controles.partida = partida
	ui.add_child(controles)
	ui.move_child(controles, 0)
	controles.sair_pedido.connect(_tela_pausa)
	if controla:
		partida.controles = controles
		# PC: prende o cursor já no clique de "Lutar"/"Revanche" (o navegador só deixa prender
		# a partir de um gesto do jogador), então a luta começa sem clicar na arena
		if controles is ControlesPC:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Trocou o modo nas configurações no meio da luta: troca a HUD na hora.
func _trocar_hud() -> void:
	if partida == null or controles == null:
		return
	var controla := partida.controles == controles
	_criar_hud(controla)


## A cada quadro: a HUD do PC sabe se há menu por cima (solta/prende o cursor), o treino pausa
## de verdade enquanto a pausa ou as configurações estão abertas, e o botão de tela cheia some
## durante a luta no PC.
func _process(_dt: float) -> void:
	var menu := tela != null or _sobreposicao != null
	var pc_hud := controles != null and is_instance_valid(controles) and controles is ControlesPC
	if pc_hud:
		(controles as ControlesPC).menu_aberto = menu
	var pausar := menu and partida != null and not partida.acabou and partida.modo == "local" and _contexto == "treino"
	if get_tree().paused != pausar:
		get_tree().paused = pausar
	if pc_hud and not menu and controles.visible:
		var bt := BotaoTelaCheia.instancia()
		if bt and bt.visible:
			bt.esconder()


func _iniciar_local() -> void:
	_contexto = "treino"
	var bot1 := Jogo.args.has("bot1")
	_criar_partida({"modo": "local", "kits": escolha.duplicate(), "local_idx": 0, "bots": [bot1, true],
		"dificuldade": float(Jogo.args.get("dificuldade", str(Jogo.dificuldade)))})
	# atalhos de teste: começar com pouca vida para chegar rápido ao resultado
	for i in 2:
		if Jogo.args.has("vida%d" % (i + 1)):
			partida.lutadores[i].vida = float(Jogo.args["vida%d" % (i + 1)])


func _iniciar_rede(kits: Array) -> void:
	_contexto = "rede"
	var eu := Jogo.meu_slot()
	var bot_local := Jogo.args.has("bot")
	var bots := [false, false]
	bots[eu] = bot_local
	_criar_partida({"modo": "host" if Jogo.sou_host else "cliente", "kits": kits, "local_idx": eu, "bots": bots})


func _tela_pausa() -> void:
	var v := _nova_tela(false, "Pausa", 0.55)
	_pausa_aberta = true
	_botao(v, "Continuar", _continuar, 420, true, 30)
	if _contexto == "treino":
		_botao(v, "Recomeçar", func(): _limpar_tela(); partida.reiniciar(), 420)
	_botao(v, "Configurações", _abrir_config, 420)
	_botao(v, "Sair para o menu", _tela_menu, 420)


## Volta da pausa para a luta. No PC o cursor já é preso aqui, dentro do clique (o navegador só
## prende o cursor a partir de um gesto do jogador).
func _continuar() -> void:
	_limpar_tela()
	if controles is ControlesPC and partida and not partida.acabou:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _revanche_local() -> void:
	_limpar_tela()
	partida.reiniciar()


## Resultado: HUD escondida (controles desligados), painel à esquerda e o vencedor enquadrado à direita.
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
				_revanche_local())
	var t := _tela_base(0.0)
	var m := _margens()
	# leve escurecimento só do lado do painel; o vencedor fica à direita, livre
	var faixa := TextureRect.new()
	var grad := Gradient.new()
	grad.set_color(0, Color(TemaUI.GRAFITE_ESCURO, 0.55))
	grad.set_color(1, Color(TemaUI.GRAFITE_ESCURO, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.width = 256
	gt.height = 4
	faixa.texture = gt
	faixa.stretch_mode = TextureRect.STRETCH_SCALE
	faixa.anchor_bottom = 1.0
	faixa.anchor_right = 0.6
	faixa.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.add_child(faixa)
	var eu := partida.local_idx
	var ganhou := vencedor == eu
	var painel := PanelContainer.new()
	painel.name = "PainelResultado"
	painel.anchor_top = 0.5
	painel.anchor_bottom = 0.5
	painel.offset_left = m.x + 70.0
	painel.offset_right = m.x + 70.0 + 520.0
	painel.offset_top = -250
	painel.offset_bottom = 250
	painel.mouse_filter = Control.MOUSE_FILTER_STOP
	t.add_child(painel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	painel.add_child(v)
	_titulo(v, "VITÓRIA" if ganhou else "DERROTA", 76, TemaUI.TURQUESA if ganhou else TemaUI.VERMELHO)
	_rotulo(v, "%s venceu" % partida.lutadores[vencedor].kit.nome, 30)
	var esp := Control.new()
	esp.custom_minimum_size = Vector2(0, 6)
	v.add_child(esp)
	if _contexto == "rede":
		var p := Jogo.pronto_revanche
		_rotulo(v, "Revanche: você %s · amigo %s" % ["pronto" if p[Jogo.meu_slot()] else "—", "pronto" if p[1 - Jogo.meu_slot()] else "—"], 20)
		var r := _botao(v, "Revanche", func(): Jogo.pedir_revanche(), 440, true, 32, 76)
		r.name = "Revanche"
		_botao(v, "Menu", _tela_menu, 440)
		Jogo.lobby_mudou.connect(func(): if partida and partida.acabou and tela: _tela_fim(vencedor, true), CONNECT_ONE_SHOT)
	else:
		var r2 := _botao(v, "Revanche", _revanche_local, 440, true, 32, 76)
		r2.name = "Revanche"
		_botao(v, "Trocar personagem", _tela_selecao, 440)
		_botao(v, "Menu", _tela_menu, 440)


# ------------------------------------------------------------------ automação (testes)

## Os três personagens lado a lado na arena, para revisão visual (frente, costas, 3/4).
func _vitrine(vista: String) -> void:
	partida = Partida.new()
	add_child(partida)
	partida.iniciar({"modo": "teste", "kits": ["pantera", "golem"], "local_idx": 0, "bots": [false, false]})
	# todos os personagens lado a lado (dois da partida + os demais como extras)
	var ls := [partida.lutadores[0], partida.lutadores[1]]
	for id in Jogo.ELENCO_JOGAVEL.slice(2):
		var extra := Lutador.new()
		extra.configurar(Jogo.kit(id), 1, partida)
		partida.add_child(extra)
		ls.append(extra)
	var xs := []
	for i in ls.size():
		xs.append((i - (ls.size() - 1) * 0.5) * 2.6 + 0.3)
	var y := 0.0 if vista == "frente" else PI
	if vista == "34":
		y = PI * 0.8
	for i in ls.size():
		ls[i].reiniciar(Vector3(xs[i], 0.05, 0), y)
		ls[i].set_physics_process(false)
	partida.set_physics_process(false)
	var cam := Camera3D.new()
	partida.add_child(cam)
	cam.fov = 40
	cam.position = Vector3(0.3, 1.5, -10.5)
	cam.look_at(Vector3(0.3, 1.0, 0), Vector3.UP)
	if Jogo.args.has("foco"):
		var f := int(Jogo.args["foco"])
		var alvo := Vector3(xs[f], ls[f].kit.altura * 0.55, 0)
		var ang := deg_to_rad(float(Jogo.args.get("ang", "0")))
		cam.position = alvo + Vector3(sin(ang), 0.15, -cos(ang)) * (2.6 + ls[f].kit.altura)
		cam.look_at(alvo, Vector3.UP)
	cam.current = true
	if Jogo.args.has("mov"):      # andando no lugar (para ver o ciclo de passos)
		ls[int(Jogo.args.get("quem", "0"))].velocidade_vis = float(Jogo.args["mov"])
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


## Diagnóstico para testes no navegador (?telemetria=1): uma linha por meio segundo no console.
func _telemetria() -> void:
	while is_inside_tree():
		await get_tree().create_timer(0.5).timeout
		var d := {"resultado": tela != null and tela.find_child("PainelResultado", true, false) != null, "partida": partida != null, "menu": tela != null or _sobreposicao != null, "pausado": get_tree().paused}
		if partida:
			var l := partida.lutador_local()
			var n := 0
			for v in (l.estatisticas["acoes"] as Dictionary).values():
				n += int(v)
			d.merge({"acabou": partida.acabou, "vencedor": partida.vencedor, "x": snappedf(l.global_position.x, 0.01),
				"z": snappedf(l.global_position.z, 0.01), "yaw": snappedf(partida.cam_yaw, 0.001), "acoes": n,
				"vida": l.vida, "cd": l.cd.map(func(c): return snappedf(c, 0.1)),
				"hud": controles != null and is_instance_valid(controles) and controles.visible,
				"dedos": controles._dedos.size() if controles is ControlesToque else -1,
				"pc": controles is ControlesPC, "cursor": Input.mouse_mode,
				"bloq": snappedf(controles._bloqueio, 0.01) if controles and is_instance_valid(controles) else -1.0,
				"acao": l.acao, "morto": l.morto})
		print("TEL ", JSON.stringify(d))


func _capturar() -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(Jogo.args["captura"])
	print("CAPTURA ", Jogo.args["captura"])
	if Jogo.args.has("sair-apos-captura"):
		get_tree().quit()
