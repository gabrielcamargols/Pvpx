class_name ControlesToque
extends Control
## HUD de combate + controles por toque (identidade visual em TemaUI/Icones).
##
## Topo: retrato, nome e vida de cada lutador nos cantos; pausa no centro.
## Embaixo à esquerda: joystick dinâmico. Embaixo à direita: ações em arco (básico maior,
## ultimate com aro âmbar). O centro da tela e a faixa acima das ações ficam livres para a câmera.
##
## Toques: cada dedo é classificado no instante em que encosta (joystick, botão ou câmera) e mantém
## esse papel até soltar. Um gesto de câmera que passa por cima de um botão continua sendo câmera.
## Golem: ELEMENTO → o próximo toque numa ação FORTIFICA aquele elemento (não usa a ação).
## Arqueiro: CHUVA → modo mira (círculo segue a câmera) → toque de novo dispara.
## PC (só para testar): WASD, Espaço = ataque, 1-4 = ações, Q = elemento, arrastar com o mouse = câmera.

signal sair_pedido

const CORES_ELEM := [Color.WHITE, Color("f0a020"), Color("4aa0ff"), Color("30e0e0"), Color("ff3a20")]
const NOMES_ELEM := ["", "TERRA", "AR", "ÁGUA", "FOGO"]
const BLOQUEIO_AO_APARECER := 0.3   # s ignorando toques logo após a HUD voltar (ex.: toque da revanche)

var partida: Partida
var _dedos := {}                 # índice -> {tipo: "joy"|"botao"|"cam", ...}
var _joy_origem := Vector2.ZERO
var _joy_vetor := Vector2.ZERO
var _cam_delta := Vector2.ZERO
var _pendente := 0
var _flash := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var _negado := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var _pronto := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]      # brilho "ficou pronta"
var _cd_ant := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var modo_elemento := false
var mirando_chuva := false
var _teclas_mov := Vector2.ZERO
var _vida_vis := [1.0, 1.0]
var _bloqueio := 0.0
var _visivel_ant := false
var _margens := Vector4.ZERO
var _margens_t := 0.0
var _L := {}                     # layout calculado
var _tamanho_layout := Vector2.ZERO
var _t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Volta ao estado inicial (revanche): recargas, modos e barras.
func resetar() -> void:
	_dedos.clear()
	_joy_vetor = Vector2.ZERO
	_cam_delta = Vector2.ZERO
	_pendente = 0
	modo_elemento = false
	mirando_chuva = false
	_vida_vis = [1.0, 1.0]
	for i in _pronto.size():
		_pronto[i] = 0.0
		_cd_ant[i] = 0.0
	_bloqueio = BLOQUEIO_AO_APARECER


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
				_apertar(b)
			elif t.position.x < float(_L.get("joy_lim_x", size.x * 0.42)) and t.position.y > size.y * 0.3:
				_dedos[t.index] = {"tipo": "joy"}
				_joy_origem = t.position
				_joy_vetor = Vector2.ZERO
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
			var raio: float = _L.get("joy_r", 90.0)
			var v := (d.position - _joy_origem) / raio
			if v.length() > 1.0:
				_joy_origem += (d.position - _joy_origem) - v.normalized() * raio   # base acompanha o dedo
				v = v.normalized()
			_joy_vetor = v
		elif info["tipo"] == "cam":
			# continua câmera mesmo passando por cima de botões. O deslocamento é medido por dedo:
			# no navegador, `relative` de um arrasto com dois dedos pode vir calculado a partir
			# da posição do outro dedo, o que fazia a câmera dar voltas ao andar e girar juntos.
			_cam_delta += d.position - (info["ult"] as Vector2)
			info["ult"] = d.position
	elif ev is InputEventKey and not ev.is_echo():
		var k := ev as InputEventKey
		var sinal := 1.0 if k.pressed else 0.0
		match k.physical_keycode:
			KEY_W: _teclas_mov.y = sinal
			KEY_S: _teclas_mov.y = -sinal
			KEY_A: _teclas_mov.x = -sinal
			KEY_D: _teclas_mov.x = sinal
		if k.pressed:
			match k.physical_keycode:
				KEY_SPACE: _apertar(0)
				KEY_1: _apertar(1)
				KEY_2: _apertar(2)
				KEY_3: _apertar(3)
				KEY_4: _apertar(4)
				KEY_Q: _apertar(5)
				KEY_LEFT: _cam_delta.x -= 40
				KEY_RIGHT: _cam_delta.x += 40


func _apertar(b: int) -> void:
	var l := partida.lutador_local()
	if b == 6:
		_flash[6] = 0.15
		sair_pedido.emit()
		return
	if b == 5:
		if l.kit.id != "golem":
			return
		if l.cd_fortificar > 0.0:
			_negado[5] = 0.25
		else:
			modo_elemento = not modo_elemento
			_flash[5] = 0.15
		return
	if modo_elemento and b >= 1:
		# fortificar ≠ usar: este toque só ativa o elemento
		_pendente |= 1 << (Lutador.BIT_FORTIFICAR + b - 1)
		modo_elemento = false
		_flash[b] = 0.2
		return
	modo_elemento = false
	if l.kit.id == "arqueiro" and b == 4:
		if l.cd[4] > 0.0 or l.acao != "":
			_negado[4] = 0.25
			return
		if not mirando_chuva:
			mirando_chuva = true
			_flash[4] = 0.15
			return
		mirando_chuva = false
	elif b == 0 and mirando_chuva:
		mirando_chuva = false
		return
	if l.cd[b] > 0.0 or l.morto:
		_negado[b] = 0.25
	else:
		_flash[b] = 0.18
	_pendente |= 1 << b


## Chamado pela partida a cada frame de física para o lutador local.
func preencher(e: Lutador.Entrada, p: Partida) -> void:
	var m := _joy_vetor
	if _teclas_mov != Vector2.ZERO:
		m = _teclas_mov.normalized()
	else:
		m = Vector2(m.x, -m.y)   # tela: y para baixo
	e.mover = m
	e.yaw_camera = p.cam_yaw
	e.yaw_mira = p.yaw_da_mira()     # mira fixa no centro da tela
	var l := p.lutador_local()
	if mirando_chuva or (_pendente & (1 << 4) and l.kit.id == "arqueiro"):
		e.mira = p.ponto_mira(l.kit.h4.alcance)
	e.pressionado |= _pendente
	_pendente = 0


func _process(dt: float) -> void:
	if partida == null:
		return
	_t += dt
	# fim de partida: HUD escondida e controles desligados (o painel de resultado fica sozinho)
	visible = not partida.acabou
	if not visible:
		_dedos.clear()
		_joy_vetor = Vector2.ZERO
		_cam_delta = Vector2.ZERO
		_pendente = 0
		mirando_chuva = false
		modo_elemento = false
		partida.mostrar_mira(false, Vector3.ZERO, 1.0)
		if _visivel_ant:
			var bt := BotaoTelaCheia.instancia()
			if bt:
				bt.padrao()   # volta ao canto superior direito
		_visivel_ant = false
		return
	if not _visivel_ant:
		_visivel_ant = true
		_bloqueio = BLOQUEIO_AO_APARECER
		_tamanho_layout = Vector2.ZERO
	_bloqueio = maxf(0.0, _bloqueio - dt)
	_margens_t -= dt
	if _margens_t <= 0.0:
		_margens_t = 1.0
		var novas := TemaUI.margens_seguras(get_viewport())
		if novas != _margens:
			_margens = novas
			_tamanho_layout = Vector2.ZERO
	if size != _tamanho_layout:
		_calcular_layout()
	if _cam_delta != Vector2.ZERO:
		partida.girar_camera(_cam_delta)
		_cam_delta = Vector2.ZERO
	for i in _flash.size():
		_flash[i] = maxf(0.0, _flash[i] - dt)
		_negado[i] = maxf(0.0, _negado[i] - dt)
	var l := partida.lutador_local()
	for i in 5:
		if _cd_ant[i] > 0.0 and l.cd[i] <= 0.0:
			_pronto[i] = 0.45          # acabou de ficar pronta
		_cd_ant[i] = l.cd[i]
		_pronto[i] = maxf(0.0, _pronto[i] - dt)
	if mirando_chuva and (l.cd[4] > 0.0 or l.morto):
		mirando_chuva = false
	partida.mostrar_mira(mirando_chuva, partida.ponto_mira(l.kit.h4.alcance), l.kit.h4.raio)
	for i in 2:
		var lu := partida.lutadores[i]
		_vida_vis[i] = lerpf(_vida_vis[i], lu.vida / lu.kit.vida, minf(1.0, 5.0 * dt))
	queue_redraw()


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


## Mira fixa no centro da área jogável (o centro da câmera): quatro traços grossos com contorno
## escuro, legível sobre céu claro e chão. Vermelha sobre o oponente; âmbar mirando a Chuva.
func _desenhar_mira(s: float) -> void:
	var c := size * 0.5
	var cor := TemaUI.CREME
	if mirando_chuva:
		cor = TemaUI.AMBAR
	elif partida.mira_no_oponente:
		cor = TemaUI.VERMELHO
	var vao := 9.0 * s
	var comp := 15.0 * s
	var esp := 4.0 * s
	for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		var a: Vector2 = c + d * vao
		var b: Vector2 = c + d * (vao + comp)
		draw_line(a - d * 1.5 * s, b + d * 1.5 * s, Color(TemaUI.GRAFITE_ESCURO, 0.85), esp + 3.0 * s)
		draw_line(a, b, cor, esp)
	draw_circle(c, 4.0 * s, Color(TemaUI.GRAFITE_ESCURO, 0.85))
	draw_circle(c, 2.4 * s, cor)


func _desenhar_lutadores(s: float) -> void:
	for i in 2:
		var lu := partida.lutadores[i]
		var meu := i == partida.local_idx
		var direita := i == 1
		var cor := TemaUI.TURQUESA if meu else TemaUI.AMBAR
		var rt: float = _L["retrato"]
		var bl: float = _L["barra_larg"]
		var ba: float = _L["barra_alt"]
		var mx: float = _L["ml"] if not direita else size.x - float(_L["mr"]) - rt
		var my: float = _L["mt"]
		# placa atrás de nome + barra
		var placa_x := mx + rt - 10.0 * s if not direita else mx - bl - 26.0 * s
		var placa := Rect2(Vector2(placa_x, my + 10.0 * s), Vector2(bl + 36.0 * s, rt - 22.0 * s))
		TemaUI.painel(self, placa, Color(TemaUI.GRAFITE, 0.92), TemaUI.CREME, 2.5 * s, 12.0 * s)
		# retrato
		var rr := Rect2(Vector2(mx, my), Vector2(rt, rt))
		TemaUI.painel(self, rr, TemaUI.GRAFITE_CLARO, TemaUI.CREME, 3.0 * s, 16.0 * s)
		var tex := Retratos.textura(lu.kit.id)
		if tex:
			draw_texture_rect(tex, rr.grow(-6.0 * s), false)
		if lu.morto:
			draw_colored_polygon(TemaUI.chanfrado(rr.grow(-3.0 * s), 14.0 * s), Color(0, 0, 0, 0.55))
		# nome
		var nome := lu.kit.nome
		var tn := int(22.0 * s)
		var ny := my + 26.0 * s
		if not direita:
			TemaUI.texto(self, Vector2(placa.position.x + 26.0 * s, ny + tn * 0.36), nome, tn, TemaUI.CREME, false)
		else:
			TemaUI.texto(self, Vector2(placa.end.x - 26.0 * s - TemaUI.largura_texto(nome, tn), ny + tn * 0.36), nome, tn, TemaUI.CREME, false)
		# barra de vida (acompanha a vida real; branco = dano recente)
		var bx := placa.position.x + 22.0 * s
		var by := my + 46.0 * s
		var fundo := Rect2(Vector2(bx, by), Vector2(bl, ba))
		draw_colored_polygon(TemaUI.chanfrado(fundo, 6.0 * s), TemaUI.GRAFITE_ESCURO)
		var f := clampf(lu.vida / lu.kit.vida, 0.0, 1.0)
		var fv: float = clampf(_vida_vis[i], 0.0, 1.0)
		var interno := fundo.grow(-3.0 * s)
		if fv > f and interno.size.x * fv >= 2.0:
			draw_colored_polygon(TemaUI.chanfrado(_parte(interno, fv, direita), 4.0 * s), TemaUI.CREME)
		if interno.size.x * f >= 2.0:
			draw_colored_polygon(TemaUI.chanfrado(_parte(interno, f, direita), 4.0 * s), cor)
		draw_polyline(TemaUI.fechar(TemaUI.chanfrado(fundo, 6.0 * s)), TemaUI.CREME, 2.0 * s, true)
		# estados embaixo da placa
		var est := []
		if lu.atordoado_t > 0.0: est.append(["ATORDOADO", TemaUI.AMBAR])
		if lu.lento_t > 0.0: est.append(["LENTO", Color("7fb6ff")])
		if lu.bonus_t > 0.0: est.append(["VELOZ", TemaUI.TURQUESA])
		if lu.kit.id == "golem" and lu.elemento > 0: est.append([NOMES_ELEM[lu.elemento], CORES_ELEM[lu.elemento]])
		var cx := placa.position.x + 22.0 * s if not direita else placa.end.x - 22.0 * s
		for e in est:
			var te := int(15.0 * s)
			var w := TemaUI.largura_texto(e[0], te) + 20.0 * s
			var x0 := cx if not direita else cx - w
			var ch := Rect2(Vector2(x0, placa.end.y + 6.0 * s), Vector2(w, 26.0 * s))
			TemaUI.painel(self, ch, Color(TemaUI.GRAFITE, 0.9), e[1], 2.0 * s, 7.0 * s, false)
			TemaUI.texto(self, ch.get_center(), e[0], te, e[1])
			cx += (w + 8.0 * s) * (1.0 if not direita else -1.0)


func _parte(r: Rect2, f: float, da_direita: bool) -> Rect2:
	var w := r.size.x * f
	if da_direita:
		return Rect2(Vector2(r.end.x - w, r.position.y), Vector2(w, r.size.y))
	return Rect2(r.position, Vector2(w, r.size.y))


func _desenhar_joystick(s: float) -> void:
	var ativo := _tem_joy()
	var base: Vector2 = _joy_origem if ativo else _L["joy_base"]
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
	TemaUI.octogono_botao(self, c, rr, fundo, borda, 3.0 * s)
	var tam_icone := rr * (0.95 if id == 0 else 1.0)
	if em_recarga:
		# recarga: ícone escurecido + tempo restante grande e legível
		draw_colored_polygon(TemaUI.octogono(c, rr - 3.0 * s), Color(TemaUI.GRAFITE_ESCURO, 0.62))
		Icones.desenhar(self, Icones.do_kit(l.kit.id, id), c, tam_icone, Color(cor_icone, 0.28))
		var txt := ("%d" % ceili(cd)) if cd >= 1.0 else ("%.1f" % cd)
		var tam := int((40.0 if id == 0 else 30.0) * s)
		TemaUI.texto(self, c, txt, tam, TemaUI.CREME, true, TemaUI.fonte_titulo())
	else:
		Icones.desenhar(self, Icones.do_kit(l.kit.id, id), c, tam_icone, cor_icone)
	# ficou pronta: anel creme que se expande e some
	if _pronto[id] > 0.0:
		var k2: float = 1.0 - float(_pronto[id]) / 0.45
		draw_polyline(TemaUI.fechar(TemaUI.octogono(c, rr + (4.0 + 14.0 * k2) * s)), Color(TemaUI.CREME, 1.0 - k2), 4.0 * s, true)


func _desenhar_recarga(c: Vector2, r: float, cd: float, total: float, s: float, tam_base: int) -> void:
	if cd <= 0.0 or total <= 0.0:
		return
	draw_colored_polygon(TemaUI.octogono(c, r - 3.0 * s), Color(TemaUI.GRAFITE_ESCURO, 0.62))
	TemaUI.texto(self, c, "%d" % ceili(cd), int(tam_base * s), TemaUI.CREME, true, TemaUI.fonte_titulo())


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
