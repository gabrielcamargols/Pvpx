class_name ControlesToque
extends HudCombate
## HUD de combate do celular: joystick virtual e botões de ação por toque (identidade visual em
## TemaUI/Icones). Ações, recargas, mira e placas dos lutadores vêm de HudCombate (comuns ao PC).
##
## Topo: retrato, nome e vida de cada lutador nos cantos; pausa no centro.
## Embaixo à esquerda: joystick fixo. Embaixo à direita: ações em arco (básico maior,
## ultimate com aro âmbar). O centro da tela e a faixa acima das ações ficam livres para a câmera.
##
## Toques: cada dedo é classificado no instante em que encosta (joystick, botão ou câmera) e mantém
## esse papel até soltar. Um gesto de câmera que passa por cima de um botão continua sendo câmera.
## Golem: ELEMENTO → o próximo toque numa ação FORTIFICA aquele elemento (não usa a ação).
## Arqueiro: CHUVA → modo mira (círculo segue a câmera) → toque de novo dispara.
## Só existe no modo toque: no PC quem joga é ControlesPC (teclado e mouse), nunca os dois juntos.

var _dedos := {}                 # índice -> {tipo: "joy"|"botao"|"cam", ...}
var _joy_origem := Vector2.ZERO
var _joy_vetor := Vector2.ZERO
var _margens := Vector4.ZERO
var _margens_t := 0.0


func _limpar_fonte() -> void:
	_dedos.clear()
	_joy_vetor = Vector2.ZERO


func _movimento() -> Vector2:
	return Vector2(_joy_vetor.x, -_joy_vetor.y)   # tela: y para baixo


# ------------------------------------------------------------------ layout

func _calcular_layout() -> void:
	var W := size.x
	var H := size.y
	var s := clampf(H / 720.0, 0.55, 2.0)
	# telas estreitas (4:3, 3:2...): encolhe um pouco para nada se sobrepor
	s *= clampf(W / H / 1.78, 0.82, 1.0)
	var m := _margens
	var ml := maxf(18.0 * s, m.x + 8.0 * s)
	var mr := maxf(18.0 * s, m.z + 8.0 * s)
	var mt := maxf(14.0 * s, m.y + 6.0 * s)
	var mb := maxf(16.0 * s, m.w + 8.0 * s)
	var L := {"s": s, "ml": ml, "mr": mr, "mt": mt, "mb": mb}
	# topo
	L["retrato"] = 86.0 * s
	L["barra_larg"] = clampf(W * 0.29, 230.0 * s, 470.0 * s)
	L["barra_alt"] = 22.0 * s
	L["pausa"] = Vector2(W * 0.5, mt + 32.0 * s)
	L["pausa_r"] = 30.0 * s
	# joystick
	L["joy_r"] = 92.0 * s
	L["joy_base"] = Vector2(ml + 150.0 * s, H - mb - 140.0 * s)
	# ações: arco em volta do básico
	var rb := 76.0 * s
	var c := Vector2(W - mr - 128.0 * s, H - mb - 118.0 * s)
	var R := 162.0 * s
	var angs := {2: 196.0, 1: 152.0, 3: 110.0, 4: 68.0}   # adaga/cabo/ar embaixo-esq ... ultimate em cima-dir
	var botoes := [[0, c, rb]]
	for i in [1, 2, 3, 4]:
		var a := deg_to_rad(angs[i])
		var r := (56.0 if i == 4 else 50.0) * s
		botoes.append([i, c + Vector2(cos(a), -sin(a)) * R, r])
	if partida and partida.lutador_local().kit.id == "golem":
		var p2: Vector2 = botoes[2][1]
		botoes.append([5, p2 + Vector2(-118.0 * s, 8.0 * s), 38.0 * s])
	botoes.append([6, L["pausa"], L["pausa_r"]])
	L["botoes"] = botoes
	L["acoes_esq"] = (botoes[2][1] as Vector2).x - 60.0 * s
	# limite do joystick: nunca invade o conjunto de ações
	L["joy_lim_x"] = minf(W * 0.42, float(L["acoes_esq"]) - (40.0 if botoes.size() <= 6 else 130.0) * s)
	_L = L
	_tamanho_layout = size
	# botão de tela cheia ao lado da pausa
	var bt := BotaoTelaCheia.instancia()
	if bt and is_visible_in_tree():
		bt.colocar(L["pausa"] + Vector2(L["pausa_r"] + 34.0 * s, 0.0), 40.0 * s)


func _botao_em(p: Vector2) -> int:
	for b in _L.get("botoes", []):
		if p.distance_to(b[1]) <= b[2] * 1.1:
			return b[0]
	return -1


# ------------------------------------------------------------------ toques

func _input(ev: InputEvent) -> void:
	if partida == null or not is_visible_in_tree() or partida.acabou:
		return
	if ev is InputEventScreenTouch:
		var t := ev as InputEventScreenTouch
		if t.pressed:
			if _bloqueio > 0.0 or BotaoTelaCheia.area.has_point(t.position):
				return   # toque da tela anterior ou do botão de tela cheia
			var b := _botao_em(t.position)
			if b >= 0:
				_dedos[t.index] = {"tipo": "botao", "b": b}
				apertar(b)
			elif _no_joystick(t.position):
				# joystick fixo: a base não se move; o vetor é a distância do dedo ao centro dela
				_dedos[t.index] = {"tipo": "joy"}
				_joy_origem = _L["joy_base"]
				_joy_vetor = _vetor_joy(t.position)
			else:
				_dedos[t.index] = {"tipo": "cam", "ult": t.position}
		else:
			if _dedos.has(t.index) and _dedos[t.index]["tipo"] == "joy":
				_joy_vetor = Vector2.ZERO
			_dedos.erase(t.index)
	elif ev is InputEventScreenDrag:
		var d := ev as InputEventScreenDrag
		if not _dedos.has(d.index):
			return
		var info: Dictionary = _dedos[d.index]
		if info["tipo"] == "joy":
			_joy_vetor = _vetor_joy(d.position)
		elif info["tipo"] == "cam":
			# continua câmera mesmo passando por cima de botões. O deslocamento é medido por dedo:
			# no navegador, `relative` de um arrasto com dois dedos pode vir calculado a partir
			# da posição do outro dedo, o que fazia a câmera dar voltas ao andar e girar juntos.
			_cam_delta += d.position - (info["ult"] as Vector2)
			info["ult"] = d.position

func _atualizar(dt: float) -> void:
	_margens_t -= dt
	if _margens_t <= 0.0:
		_margens_t = 1.0
		var novas := TemaUI.margens_seguras(get_viewport())
		if novas != _margens:
			_margens = novas
			_tamanho_layout = Vector2.ZERO


func _ao_esconder() -> void:
	var bt := BotaoTelaCheia.instancia()
	if bt:
		bt.padrao()   # volta ao canto superior direito


# ------------------------------------------------------------------ desenho

func _draw() -> void:
	if partida == null or _L.is_empty():
		return
	var s: float = _L["s"]
	var l := partida.lutador_local()
	_desenhar_mira(s)
	_desenhar_lutadores(s)
	_desenhar_joystick(s)
	for b in _L["botoes"]:
		_desenhar_botao(b[0], b[1], b[2], s, l)
	# dicas de modo (no alto, longe dos polegares)
	var dica := ""
	if modo_elemento:
		dica = "Toque numa ação para fortificar o elemento"
	elif mirando_chuva:
		dica = "Mire com a câmera e toque na chuva de novo"
	if dica != "":
		var tam := int(21.0 * s)
		var w := TemaUI.largura_texto(dica, tam) + 40.0 * s
		var r := Rect2(Vector2(size.x * 0.5 - w * 0.5, float(_L["mt"]) + 74.0 * s), Vector2(w, 40.0 * s))
		TemaUI.painel(self, r, Color(TemaUI.GRAFITE, 0.88), TemaUI.AMBAR, 2.0 * s, 10.0 * s, false)
		TemaUI.texto(self, r.get_center(), dica, tam, TemaUI.CREME)


func _desenhar_joystick(s: float) -> void:
	var ativo := _tem_joy()
	var base: Vector2 = _L["joy_base"]
	var r: float = _L["joy_r"]
	draw_circle(base, r, Color(TemaUI.CREME, 0.13 if ativo else 0.08))
	draw_arc(base, r, 0, TAU, 56, Color(TemaUI.CREME, 0.55), 3.0 * s, true)
	var p := base + _joy_vetor * r
	draw_circle(p + Vector2(0, 3.0 * s), r * 0.42, TemaUI.SOMBRA)
	draw_circle(p, r * 0.42, Color(TemaUI.CREME, 0.9 if ativo else 0.7))


func _desenhar_botao(id: int, c: Vector2, r: float, s: float, l: Lutador) -> void:
	if id == 6:
		var k6: float = 1.0 - 0.08 * (float(_flash[6]) / 0.15)
		TemaUI.octogono_botao(self, c, r * k6, TemaUI.GRAFITE, TemaUI.CREME, 2.5 * s)
		Icones.desenhar(self, "pausa", c, r * 1.0, TemaUI.CREME)
		return
	if _negado[id] > 0.0:
		c.x += sin(_negado[id] * 80.0) * 6.0 * s
	var aperto: float = (float(_flash[id]) / 0.18) if id < _flash.size() else 0.0
	var k := 1.0 - 0.08 * clampf(aperto, 0.0, 1.0)
	var rr := r * k
	if id == 5:
		# botão de elemento (Golem): gema na cor do elemento ativo
		var ativo := modo_elemento
		var fundo5 := TemaUI.AMBAR.darkened(0.25) if ativo else TemaUI.GRAFITE
		var borda5: Color = CORES_ELEM[l.elemento] if l.elemento > 0 else TemaUI.CREME
		TemaUI.octogono_botao(self, c, rr, fundo5, borda5, 3.0 * s)
		Icones.desenhar(self, "gema", c, rr * 1.0, borda5 if not ativo else TemaUI.CREME)
		_desenhar_recarga(c, rr, l.cd_fortificar, l.kit.recarga_fortificar, s, 20)
		return
	var h := l.kit.hab(id)
	var cd := l.cd[id]
	var em_recarga := cd > 0.0
	var fundo := TemaUI.VERMELHO if id == 0 else TemaUI.GRAFITE
	var borda := TemaUI.CREME
	var cor_icone := TemaUI.CREME
	if modo_elemento and id >= 1:
		borda = CORES_ELEM[id]
		cor_icone = CORES_ELEM[id]
	if id == 4 and mirando_chuva:
		fundo = TemaUI.AMBAR.darkened(0.2)
	if aperto > 0.0:
		fundo = fundo.lightened(0.28 * aperto)
	if _negado[id] > 0.0:
		fundo = fundo.lerp(TemaUI.VERMELHO_ESCURO, 0.6)
	# ultimate: aro âmbar próprio, em gomos que se acendem conforme a recarga
	if id == 4:
		var n := 16
		var pronto_f := 1.0 - clampf(cd / maxf(0.01, h.recarga), 0.0, 1.0)
		var r_aro := rr + 11.0 * s
		var pulso := 0.0 if em_recarga else 0.5 + 0.5 * sin(_t * 5.0)
		for g in n:
			var a0 := -PI * 0.5 + TAU * g / n + 0.06
			var a1 := -PI * 0.5 + TAU * (g + 1) / n - 0.06
			var aceso := float(g) / n < pronto_f
			var cg := TemaUI.AMBAR if aceso else Color(TemaUI.AMBAR, 0.22)
			if aceso and not em_recarga:
				cg = TemaUI.AMBAR.lightened(0.25 * pulso)
			draw_arc(c, r_aro, a0, a1, 4, cg, 5.0 * s, true)
	# elemento ativo do Golem: contorno grosso na cor do elemento
	if l.kit.id == "golem" and id >= 1 and l.elemento == id:
		draw_polyline(TemaUI.fechar(TemaUI.octogono(c, rr + 7.0 * s)), CORES_ELEM[id], 5.0 * s, true)
	var arte := Icones.arte_do_kit(l.kit.id, id)
	var tam_icone := rr * (0.95 if id == 0 else 1.0)
	if arte != null:
		var tint := Color.WHITE.lightened(0.35 * aperto).lerp(Color(1, 0.5, 0.5), 0.6 if _negado[id] > 0.0 else 0.0)
		var lado := rr * 1.82
		draw_texture_rect(arte, Rect2(c - Vector2(lado, lado) * 0.5, Vector2(lado, lado)), false, tint)
		if em_recarga:
			draw_colored_polygon(TemaUI.octogono(c, rr - 3.0 * s), Color(TemaUI.GRAFITE_ESCURO, 0.62))
			var txt0 := ("%d" % ceili(cd)) if cd >= 1.0 else ("%.1f" % cd)
			TemaUI.texto(self, c, txt0, int((40.0 if id == 0 else 30.0) * s), TemaUI.CREME, true, TemaUI.fonte_titulo())
	else:
		TemaUI.octogono_botao(self, c, rr, fundo, borda, 3.0 * s)
	if arte != null:
		pass
	elif em_recarga:
		# recarga: ícone escurecido + tempo restante grande e legível
		draw_colored_polygon(TemaUI.octogono(c, rr - 3.0 * s), Color(TemaUI.GRAFITE_ESCURO, 0.62))
		Icones.desenhar(self, Icones.do_kit(l.kit.id, id), c, tam_icone, Color(cor_icone, 0.28))
		var txt := ("%d" % ceili(cd)) if cd >= 1.0 else ("%.1f" % cd)
		var tam := int((40.0 if id == 0 else 30.0) * s)
		TemaUI.texto(self, c, txt, tam, TemaUI.CREME, true, TemaUI.fonte_titulo())
	else:
		Icones.desenhar(self, Icones.do_kit(l.kit.id, id), c, tam_icone, cor_icone)
	# ficou pronta: anel creme que se expande e some
	if id == BASICO and l.kit.id == "saru":
		_desenhar_ritmo(c, rr, s, l)
	if _pronto[id] > 0.0:
		var k2: float = 1.0 - float(_pronto[id]) / 0.45
		draw_polyline(TemaUI.fechar(TemaUI.octogono(c, rr + (4.0 + 14.0 * k2) * s)), Color(TemaUI.CREME, 1.0 - k2), 4.0 * s, true)


func _desenhar_recarga(c: Vector2, r: float, cd: float, total: float, s: float, tam_base: int) -> void:
	if cd <= 0.0 or total <= 0.0:
		return
	draw_colored_polygon(TemaUI.octogono(c, r - 3.0 * s), Color(TemaUI.GRAFITE_ESCURO, 0.62))
	TemaUI.texto(self, c, "%d" % ceili(cd), int(tam_base * s), TemaUI.CREME, true, TemaUI.fonte_titulo())


## Joystick fixo: o dedo agarra o manche numa área generosa em volta da base (1,7× o raio), que nunca
## invade os botões de ação, e o vetor é medido a partir do centro fixo da base.
func _no_joystick(p: Vector2) -> bool:
	var base: Vector2 = _L.get("joy_base", Vector2.ZERO)
	var r: float = _L.get("joy_r", 90.0)
	return p.distance_to(base) <= r * 1.7 and p.x < float(_L.get("joy_lim_x", size.x * 0.42))


func _vetor_joy(p: Vector2) -> Vector2:
	var base: Vector2 = _L["joy_base"]
	var v := (p - base) / float(_L["joy_r"])
	return v.normalized() if v.length() > 1.0 else v


func _tem_joy() -> bool:
	for d in _dedos.values():
		if d["tipo"] == "joy":
			return true
	return false


## Para testes: centro e raio de um botão no layout atual.
func botao_layout(id: int) -> Array:
	for b in _L.get("botoes", []):
		if b[0] == id:
			return [b[1], b[2]]
	return []
