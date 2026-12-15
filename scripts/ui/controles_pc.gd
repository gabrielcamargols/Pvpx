class_name ControlesPC
extends HudCombate
## HUD e controles do PC: teclado e mouse pelo InputMap (ações em Teclas / project.godot).
##
## Mouse gira a câmera (cursor preso durante a luta, solto nos menus). WASD anda relativo à câmera.
## Padrão: Botão esq. = básico · Botão dir. = secundária · Q = especial · Shift = esquiva (ou a
## habilidade da classe: o Golem não esquiva, usa a Água) · R = ultimate · F = elemento (Golem) ·
## Esc = pausa. As ações são as mesmas da HUD de toque (HudCombate.apertar), só a origem muda.
##
## Layout: placas dos lutadores nos cantos de cima (menores que no celular), tempo da partida no
## centro de cima, barra de habilidades embaixo no centro com a tecla de cada uma, a recarga e o aro
## da ultimate. Nada de joystick, botões flutuantes ou áreas de toque: o mouse não é interceptado.

## Graus de câmera por pixel de movimento do mouse (sensibilidade 1,0). Por evento, não por quadro.
const GRAUS_POR_PIXEL := 0.1

## Ordem da barra (ações internas). O elemento do Golem fica à esquerda, separado.
const BARRA := [0, 1, 2, 3, 4]

var menu_aberto := false         # a tela principal avisa quando há pausa/configurações por cima
var _quer_captura := false
var _capturou := false           # o cursor chegou a ficar preso nesta luta (para detectar o Esc do navegador)
var _inicio := 0.0               # partida.tempo no início desta luta (relógio da HUD)
var forcar_captura := false      # testes sem janela: age como se o cursor estivesse preso
var _quadros_preso := 1          # eventos de movimento desde que o cursor foi preso
var _estava_preso := false
var _media_rel := 8.0            # tamanho típico de um movimento do mouse (px por evento)

## Um movimento maior que isto num único evento não é da mão: é o navegador (ao prender o cursor,
## ao voltar de outra aba ou num salto conhecido do Chrome com o cursor preso). Era o que jogava a
## câmera para uma direção qualquer.
const SALTO_MAX := 220.0


func _ready() -> void:
	super._ready()
	focus_mode = Control.FOCUS_NONE
	_inicio = partida.tempo if partida else 0.0


func resetar() -> void:
	super.resetar()
	_inicio = partida.tempo


func _limpar_fonte() -> void:
	pass   # teclado/mouse são lidos na hora pelo InputMap: nada guardado


func _exit_tree() -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _ativo() -> bool:
	return partida != null and is_visible_in_tree() and not partida.acabou and not menu_aberto


func _movimento() -> Vector2:
	if not _ativo():
		return Vector2.ZERO
	# get_vector limita o comprimento a 1: na diagonal o personagem não anda mais rápido
	return Input.get_vector("mover_esquerda", "mover_direita", "mover_tras", "mover_frente")


# ------------------------------------------------------------------ entrada

func _input(ev: InputEvent) -> void:
	if not _ativo():
		return
	if ev is InputEventMouseMotion:
		# só com o cursor preso: com ele solto, sair e voltar à janela gera um "pulo" de posição
		if _preso():
			var rel := (ev as InputEventMouseMotion).screen_relative
			if _filtrar_salto(rel):
				girar_mouse(rel)
		else:
			_quadros_preso = 0
		return
	if _bloqueio > 0.0:
		return
	# navegador que ainda não prendeu o cursor: o clique prende e também vale como golpe
	if ev is InputEventMouseButton and ev.pressed and not _preso():
		_prender_cursor()
	if ev.is_echo():
		return
	if ev.is_action_pressed("pausa"):
		if not cancelar_modo():
			apertar(PAUSA)
		get_viewport().set_input_as_handled()
		return
	for i in Teclas.DA_HAB.size():
		if ev.is_action_pressed(acao_do_kit(i)):
			comando(i)
			get_viewport().set_input_as_handled()
			return


## Comando do teclado/mouse para a ação interna `i`, com os modos do Arqueiro e do Golem no jeito
## do PC: mirando a Chuva, o botão esquerdo (ou R de novo) dispara e o direito cancela.
func comando(i: int) -> void:
	if mirando_chuva:
		if i == BASICO:
			apertar(ULTIMATE)      # confirma a Chuva
			return
		if i == 1:
			mirando_chuva = false  # cancela
			return
	apertar(i)


## false para descartar o evento: o primeiro depois de prender o cursor (traz o deslocamento até o
## centro) e saltos absurdos, muito maiores que o movimento recente.
func _filtrar_salto(rel: Vector2) -> bool:
	_quadros_preso += 1
	var n := rel.length()
	if _quadros_preso <= 1:
		return false
	if n > SALTO_MAX and n > _media_rel * 8.0:
		return false
	_media_rel = lerpf(_media_rel, maxf(n, 2.0), 0.2)
	return true


## Movimento do mouse (pixels da tela) → câmera. Independe da taxa de quadros: cada pixel vale
## o mesmo ângulo, venha em um evento ou em vários.
func girar_mouse(rel: Vector2) -> void:
	var y := -1.0 if Jogo.inverter_y else 1.0
	partida.girar_camera_graus(rel.x * GRAUS_POR_PIXEL * Jogo.sens_h, rel.y * GRAUS_POR_PIXEL * Jogo.sens_v * y)


func _preso() -> bool:
	return forcar_captura or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


func _prender_cursor() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# ------------------------------------------------------------------ cursor e estado

func _atualizar(_dt: float) -> void:
	var quer := _ativo() and (DisplayServer.window_is_focused() or forcar_captura)
	var preso := _preso()
	if preso and not _estava_preso:
		_quadros_preso = 0          # o próximo movimento é o "pulo" de quando o cursor foi preso
	_estava_preso = preso
	if quer:
		if preso:
			_capturou = true
		elif _capturou and OS.has_feature("web"):
			# o navegador soltou o cursor (Esc ou troca de aba): abre a pausa, como num jogo de PC
			_capturou = false
			apertar(PAUSA)
			return
		elif not OS.has_feature("web"):
			_prender_cursor()
	elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not quer:
		_capturou = false
	_quer_captura = quer and not preso
	# segurar o botão do ataque básico continua atacando quando a recarga acaba
	if quer and not mirando_chuva and not modo_elemento and Input.is_action_pressed("ataque_basico"):
		var l := partida.lutador_local()
		if l.cd[BASICO] <= 0.0 and l.acao == "" and not l.morto:
			_pendente |= 1 << BASICO


func _ao_esconder() -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## true quando o jogador precisa clicar para prender o cursor (navegador).
func aguardando_clique() -> bool:
	return _quer_captura


# ------------------------------------------------------------------ layout

func _calcular_layout() -> void:
	var W := size.x
	var H := size.y
	var s := clampf(H / 720.0, 0.5, 3.0) * Jogo.escala_hud
	var L := {"s": s}
	L["ml"] = 20.0 * s
	L["mr"] = 20.0 * s
	L["mt"] = 16.0 * s
	# placas de cima: mesmas do celular, em escala de monitor
	var sp := s * 0.74
	L["sp"] = sp
	L["retrato"] = 86.0 * sp
	L["barra_larg"] = clampf(W * 0.22, 230.0 * sp, 400.0 * sp)
	L["barra_alt"] = 22.0 * sp
	L["ml"] = 20.0 * s
	L["mt"] = 14.0 * s
	# barra de habilidades
	var r := 31.0 * s                       # raio dos octógonos
	var r_ult := 37.0 * s
	var passo := 84.0 * s
	var base_y := H - 26.0 * s - 22.0 * s - r_ult
	var n := BARRA.size()
	var largura := passo * (n - 1)
	var x0 := W * 0.5 - largura * 0.5
	var slots := []
	for k in n:
		var id: int = BARRA[k]
		slots.append([id, Vector2(x0 + passo * k, base_y), r_ult if id == ULTIMATE else r])
	if partida and partida.lutador_local().kit.id == "golem":
		slots.append([ELEMENTO, Vector2(x0 - passo * 1.05, base_y + 4.0 * s), r * 0.82])
	L["slots"] = slots
	var esq := x0 - passo * (1.6 if slots.size() > n else 0.62)
	L["barra"] = Rect2(Vector2(esq, base_y - r_ult - 12.0 * s), Vector2(x0 + largura + passo * 0.62 - esq, r_ult * 2.0 + 42.0 * s))
	L["vida"] = Rect2(Vector2(W * 0.5 - 170.0 * s, base_y - r_ult - 44.0 * s), Vector2(340.0 * s, 16.0 * s))
	_L = L
	_tamanho_layout = size


# ------------------------------------------------------------------ desenho

func _draw() -> void:
	if partida == null or _L.is_empty():
		return
	var s: float = _L["s"]
	var l := partida.lutador_local()
	_desenhar_mira(s, 0.72)
	_desenhar_lutadores(_L["sp"])
	_desenhar_info(s)
	# placa discreta atrás da barra (legível sobre chão claro, sem tapar a luta)
	var pb: Rect2 = _L["barra"]
	draw_colored_polygon(TemaUI.chanfrado(pb, 14.0 * s), Color(TemaUI.GRAFITE_ESCURO, 0.45))
	_desenhar_vida_local(s, l)
	for sl in _L["slots"]:
		_desenhar_slot(sl[0], sl[1], sl[2], s, l)
	var dica := ""
	if modo_elemento:
		dica = "Fortificar: %s · %s · %s · %s" % [Teclas.rotulo("habilidade_secundaria", true), Teclas.rotulo("habilidade_especial"), Teclas.rotulo("esquiva"), Teclas.rotulo("ultimate")]
	elif mirando_chuva:
		dica = "Mire e confirme com %s · %s cancela" % [Teclas.rotulo("ataque_basico"), Teclas.rotulo("habilidade_secundaria")]
	if dica != "":
		var tam := int(17.0 * s)
		var w := TemaUI.largura_texto(dica, tam) + 32.0 * s
		var vr: Rect2 = _L["vida"]
		var r := Rect2(Vector2(size.x * 0.5 - w * 0.5, vr.position.y - 44.0 * s), Vector2(w, 32.0 * s))
		TemaUI.painel(self, r, Color(TemaUI.GRAFITE, 0.88), TemaUI.AMBAR, 2.0 * s, 8.0 * s, false)
		TemaUI.texto(self, r.get_center(), dica, tam, TemaUI.CREME)


## Centro de cima: modo e relógio da luta, e a tecla da pausa.
func _desenhar_info(s: float) -> void:
	var seg := maxi(0, int(partida.tempo - _inicio))
	var rel := "%d:%02d" % [seg / 60, seg % 60]
	var modo := "TREINO" if partida.modo == "local" else "ONLINE"
	var r := Rect2(Vector2(size.x * 0.5 - 70.0 * s, 14.0 * s), Vector2(140.0 * s, 50.0 * s))
	TemaUI.painel(self, r, Color(TemaUI.GRAFITE, 0.9), TemaUI.CREME, 2.0 * s, 10.0 * s)
	TemaUI.texto(self, Vector2(r.get_center().x, r.position.y + 15.0 * s), modo, int(12.0 * s), TemaUI.AMBAR)
	TemaUI.texto(self, Vector2(r.get_center().x, r.position.y + 33.0 * s), rel, int(21.0 * s), TemaUI.CREME, true, TemaUI.fonte_titulo())
	var dica := "%s  Pausa" % Teclas.rotulo("pausa")
	TemaUI.texto(self, Vector2(r.get_center().x, r.end.y + 13.0 * s), dica, int(12.0 * s), Color(TemaUI.CREME, 0.75))


## Vida do jogador logo acima da barra de habilidades, com o número.
func _desenhar_vida_local(s: float, l: Lutador) -> void:
	var r: Rect2 = _L["vida"]
	var i := partida.local_idx
	_desenhar_barra_vida(r, l.vida / l.kit.vida, _vida_vis[i], TemaUI.TURQUESA, false, s * 0.7)
	var txt := "%d / %d" % [ceili(maxf(0.0, l.vida)), roundi(l.kit.vida)]
	TemaUI.texto(self, Vector2(r.end.x + 10.0 * s, r.get_center().y), txt, int(14.0 * s), TemaUI.CREME, false)


func acao_do_kit(i: int) -> String:
	return Teclas.DA_HAB[i]


func _desenhar_slot(id: int, c: Vector2, r: float, s: float, l: Lutador) -> void:
	var acao := acao_do_kit(id)
	if _negado[id] > 0.0:
		c.x += sin(_negado[id] * 80.0) * 4.0 * s
	var aperto: float = clampf(float(_flash[id]) / 0.18, 0.0, 1.0)
	var rr := r * (1.0 - 0.07 * aperto)
	if id == ELEMENTO:
		var ativo := modo_elemento
		var borda5: Color = CORES_ELEM[l.elemento] if l.elemento > 0 else TemaUI.CREME
		TemaUI.octogono_botao(self, c, rr, TemaUI.AMBAR.darkened(0.25) if ativo else TemaUI.GRAFITE, borda5, 2.5 * s)
		Icones.desenhar(self, "gema", c, rr, borda5 if not ativo else TemaUI.CREME)
		_recarga(c, rr, l.cd_fortificar, l.kit.recarga_fortificar, s, 18)
		_tecla(c + Vector2(0, rr + 10.0 * s), acao, s)
		return
	var h := l.kit.hab(id)
	var cd: float = l.cd[id]
	var fundo := TemaUI.VERMELHO if id == BASICO else TemaUI.GRAFITE
	var borda := TemaUI.CREME
	var cor_icone := TemaUI.CREME
	if modo_elemento and id >= 1:
		borda = CORES_ELEM[id]
		cor_icone = CORES_ELEM[id]
	if id == ULTIMATE and mirando_chuva:
		fundo = TemaUI.AMBAR.darkened(0.2)
	if aperto > 0.0:
		fundo = fundo.lightened(0.28 * aperto)
	if _negado[id] > 0.0:
		fundo = fundo.lerp(TemaUI.VERMELHO_ESCURO, 0.6)
	if id == ULTIMATE:
		# aro âmbar em gomos que se acendem com a recarga; pulsa quando está pronta
		var n := 16
		var pronto_f := 1.0 - clampf(cd / maxf(0.01, h.recarga), 0.0, 1.0)
		var pulso := 0.0 if cd > 0.0 else 0.5 + 0.5 * sin(_t * 5.0)
		for g in n:
			var a0 := -PI * 0.5 + TAU * g / n + 0.06
			var a1 := -PI * 0.5 + TAU * (g + 1) / n - 0.06
			var aceso := float(g) / n < pronto_f
			var cg := TemaUI.AMBAR if aceso else Color(TemaUI.AMBAR, 0.22)
			if aceso and cd <= 0.0:
				cg = TemaUI.AMBAR.lightened(0.25 * pulso)
			draw_arc(c, rr + 8.0 * s, a0, a1, 4, cg, 4.0 * s, true)
	if l.kit.id == "golem" and id >= 1 and l.elemento == id:
		draw_polyline(TemaUI.fechar(TemaUI.octogono(c, rr + 6.0 * s)), CORES_ELEM[id], 4.0 * s, true)
	var arte := Icones.arte_do_kit(l.kit.id, id)
	var icone := Icones.do_kit(l.kit.id, id)
	if arte != null:
		var tint := Color.WHITE.lightened(0.35 * aperto).lerp(Color(1, 0.5, 0.5), 0.6 if _negado[id] > 0.0 else 0.0)
		var lado := rr * 1.82
		draw_texture_rect(arte, Rect2(c - Vector2(lado, lado) * 0.5, Vector2(lado, lado)), false, tint)
		if cd > 0.0:
			draw_colored_polygon(TemaUI.octogono(c, rr - 2.5 * s), Color(TemaUI.GRAFITE_ESCURO, 0.62))
			var txt0 := ("%d" % ceili(cd)) if cd >= 1.0 else ("%.1f" % cd)
			TemaUI.texto(self, c, txt0, int(24.0 * s), TemaUI.CREME, true, TemaUI.fonte_titulo())
	else:
		TemaUI.octogono_botao(self, c, rr, fundo, borda, 2.5 * s)
	if arte != null:
		pass
	elif cd > 0.0:
		draw_colored_polygon(TemaUI.octogono(c, rr - 2.5 * s), Color(TemaUI.GRAFITE_ESCURO, 0.62))
		Icones.desenhar(self, icone, c, rr * 0.95, Color(cor_icone, 0.28))
		var txt := ("%d" % ceili(cd)) if cd >= 1.0 else ("%.1f" % cd)
		TemaUI.texto(self, c, txt, int(24.0 * s), TemaUI.CREME, true, TemaUI.fonte_titulo())
	else:
		Icones.desenhar(self, icone, c, rr * 0.95, cor_icone)
	if id == BASICO and l.kit.id == "saru":
		_desenhar_ritmo(c, rr, s, l, true)
	if _pronto[id] > 0.0:
		var k2: float = 1.0 - float(_pronto[id]) / 0.45
		draw_polyline(TemaUI.fechar(TemaUI.octogono(c, rr + (3.0 + 11.0 * k2) * s)), Color(TemaUI.CREME, 1.0 - k2), 3.0 * s, true)
	_tecla(c + Vector2(0, rr + (14.0 if id == ULTIMATE else 10.0) * s), acao, s)


func _recarga(c: Vector2, r: float, cd: float, total: float, s: float, tam: int) -> void:
	if cd <= 0.0 or total <= 0.0:
		return
	draw_colored_polygon(TemaUI.octogono(c, r - 2.5 * s), Color(TemaUI.GRAFITE_ESCURO, 0.62))
	TemaUI.texto(self, c, "%d" % ceili(cd), int(tam * s), TemaUI.CREME, true, TemaUI.fonte_titulo())


## Etiqueta da tecla embaixo de cada habilidade. Botões do mouse viram um mousezinho com o lado aceso.
func _tecla(c: Vector2, acao: String, s: float) -> void:
	var mb := Teclas.botao_mouse(acao)
	if mb == MOUSE_BUTTON_LEFT or mb == MOUSE_BUTTON_RIGHT:
		var w := 17.0 * s
		var h := 24.0 * s
		var r := Rect2(c - Vector2(w * 0.5, h * 0.5), Vector2(w, h))
		var corpo := PackedVector2Array()
		for k in 21:
			var a := PI + TAU * k / 20.0
			corpo.append(r.get_center() + Vector2(cos(a) * w * 0.5, sin(a) * h * 0.5))
		draw_colored_polygon(corpo, TemaUI.GRAFITE_ESCURO)
		var metade := PackedVector2Array([r.get_center()])
		var a0 := PI if mb == MOUSE_BUTTON_LEFT else PI * 1.5
		for k in 11:
			var a := a0 + PI * 0.5 * k / 10.0
			metade.append(r.get_center() + Vector2(cos(a) * w * 0.5, sin(a) * h * 0.5))
		draw_colored_polygon(metade, TemaUI.AMBAR)
		draw_polyline(corpo, TemaUI.CREME, 1.5 * s, true)
		draw_line(r.get_center() + Vector2(0, -h * 0.5), r.get_center(), TemaUI.CREME, 1.2 * s)
		return
	var txt := Teclas.rotulo(acao, true)
	var tam := int(13.0 * s)
	var w2 := maxf(22.0 * s, TemaUI.largura_texto(txt, tam) + 12.0 * s)
	var ch := Rect2(c - Vector2(w2 * 0.5, 11.0 * s), Vector2(w2, 22.0 * s))
	TemaUI.painel(self, ch, TemaUI.GRAFITE_ESCURO, Color(TemaUI.CREME, 0.8), 1.5 * s, 5.0 * s, false)
	TemaUI.texto(self, ch.get_center(), txt, tam, TemaUI.CREME)


## Para testes: centro e raio de uma habilidade na barra.
func slot_layout(id: int) -> Array:
	for sl in _L.get("slots", []):
		if sl[0] == id:
			return [sl[1], sl[2]]
	return []
