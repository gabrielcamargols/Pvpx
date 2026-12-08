class_name ControlesToque
extends Control
## Controles por toque + HUD (vida, recargas, feedback).
## Esquerda: joystick dinâmico (mover). Direita: arrastar = câmera; botões = ataque e 4 ações.
## Golem: botão ELEMENTO → o próximo toque numa ação FORTIFICA aquele elemento (não usa a ação).
## Arqueiro: CHUVA → entra no modo mira (círculo segue a câmera) → toque de novo dispara.
## PC (só para testar): WASD, Espaço = ataque, 1-4 = ações, Q = elemento, arrastar com o mouse = câmera.

signal sair_pedido

const CORES_ELEM := [Color.WHITE, Color("f0a020"), Color("4aa0ff"), Color("30e0e0"), Color("ff3a20")]
const NOMES_ELEM := ["", "TERRA", "AR", "ÁGUA", "FOGO"]

var partida: Partida
var _dedos := {}                 # índice -> {tipo, inicio, pos}
var _joy_origem := Vector2.ZERO
var _joy_vetor := Vector2.ZERO
var _cam_delta := Vector2.ZERO
var _pendente := 0
var _flash := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var _negado := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var modo_elemento := false
var mirando_chuva := false
var _teclas_mov := Vector2.ZERO
var _fonte: Font
var _vida_vis := [1.0, 1.0]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fonte = ThemeDB.fallback_font


func _escala() -> float:
	return clampf(size.y / 720.0, 0.6, 2.0)


func _botoes() -> Array:
	## [id, centro, raio]  id: 0 ataque, 1..4 ações, 5 elemento/sair
	var s := _escala()
	var c := Vector2(size.x - 165 * s, size.y - 150 * s)
	var r := 155 * s
	var lista := [[0, c, 80 * s]]
	var angs := [180.0, 137.0, 96.0, 55.0]
	for i in 4:
		var a := deg_to_rad(angs[i])
		lista.append([i + 1, c + Vector2(cos(a), -sin(a)) * r, (60 if i == 3 else 52) * s])
	if partida and partida.lutador_local().kit.id == "golem":
		lista.append([5, Vector2(size.x - 72 * s, size.y - 360 * s), 46 * s])
	lista.append([6, Vector2(size.x * 0.5, 96 * s), 26 * s])
	return lista


func _botao_em(p: Vector2) -> int:
	for b in _botoes():
		if p.distance_to(b[1]) <= b[2] * 1.12:
			return b[0]
	return -1


func _input(ev: InputEvent) -> void:
	if partida == null or not is_visible_in_tree():
		return
	if ev is InputEventScreenTouch:
		var t := ev as InputEventScreenTouch
		if t.pressed and BotaoTelaCheia.area.has_point(t.position):
			return   # toque no botão de tela cheia: não é câmera nem joystick
		if t.pressed:
			var b := _botao_em(t.position)
			if b >= 0:
				_dedos[t.index] = {"tipo": "botao", "b": b}
				_apertar(b)
			elif t.position.x < size.x * 0.45:
				_dedos[t.index] = {"tipo": "joy"}
				_joy_origem = t.position
				_joy_vetor = Vector2.ZERO
			else:
				_dedos[t.index] = {"tipo": "cam", "pos": t.position}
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
			var raio := 90.0 * _escala()
			var v := (d.position - _joy_origem) / raio
			if v.length() > 1.0:
				_joy_origem += (d.position - _joy_origem) - v.normalized() * raio   # joystick acompanha o dedo
				v = v.normalized()
			_joy_vetor = v
		elif info["tipo"] == "cam":
			# deslocamento medido por dedo: no navegador, o `relative` de um arrasto com dois dedos
			# pode vir calculado a partir da posição do outro dedo (a câmera dava voltas ao andar)
			_cam_delta += d.position - (info["pos"] as Vector2)
			info["pos"] = d.position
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
		sair_pedido.emit()
		return
	if b == 5:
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
	e.yaw_mira = p.cam_yaw
	var l := p.lutador_local()
	var h := l.kit.h4
	if mirando_chuva or (_pendente & (1 << 4) and l.kit.id == "arqueiro"):
		e.mira = p.ponto_mira(h.alcance)
	e.pressionado |= _pendente
	_pendente = 0


func _process(dt: float) -> void:
	if partida == null:
		return
	visible = not partida.acabou   # na derrota/vitória, a tela fica limpa para o enquadramento final
	if not visible:
		_dedos.clear()
		_joy_vetor = Vector2.ZERO
		return
	if _cam_delta != Vector2.ZERO:
		partida.girar_camera(_cam_delta)
		_cam_delta = Vector2.ZERO
	for i in _flash.size():
		_flash[i] = maxf(0.0, _flash[i] - dt)
		_negado[i] = maxf(0.0, _negado[i] - dt)
	var l := partida.lutador_local()
	if mirando_chuva and (l.cd[4] > 0.0 or l.morto):
		mirando_chuva = false
	partida.mostrar_mira(mirando_chuva, partida.ponto_mira(l.kit.h4.alcance), l.kit.h4.raio)
	for i in 2:
		var lu := partida.lutadores[i]
		_vida_vis[i] = lerpf(_vida_vis[i], lu.vida / lu.kit.vida, minf(1.0, 6.0 * dt))
	queue_redraw()


# ------------------------------------------------------------------ desenho

func _texto(p: Vector2, txt: String, tam: int, cor := Color.WHITE, centro := true) -> void:
	var w := _fonte.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x
	var pos := p - Vector2(w * 0.5, -tam * 0.35) if centro else p
	draw_string_outline(_fonte, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, maxi(2, tam / 6), Color(0.05, 0.04, 0.08, 0.9))
	draw_string(_fonte, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, cor)


func _draw() -> void:
	if partida == null:
		return
	var s := _escala()
	var l := partida.lutador_local()
	_desenhar_vidas(s)
	# joystick
	var base := _joy_origem if _tem_joy() else Vector2(185 * s, size.y - 175 * s)
	draw_circle(base, 90 * s, Color(1, 1, 1, 0.14 if _tem_joy() else 0.08))
	draw_arc(base, 90 * s, 0, TAU, 48, Color(1, 1, 1, 0.45), 3 * s)
	draw_circle(base + _joy_vetor * 90 * s, 38 * s, Color(1, 1, 1, 0.55))
	# botões
	for b in _botoes():
		var id: int = b[0]
		var c: Vector2 = b[1]
		var r: float = b[2] * (1.0 + 0.12 * (_flash[id] / 0.2 if id < _flash.size() else 0.0))
		if _negado[id] > 0.0:
			c.x += sin(_negado[id] * 80.0) * 6.0 * s
		if id == 6:
			draw_circle(c, r, Color(0, 0, 0, 0.35))
			_texto(c, "II", int(20 * s))
			continue
		if id == 5:
			var cor5 := Color(0.95, 0.85, 0.3) if modo_elemento else Color(0.2, 0.18, 0.28, 0.75)
			draw_circle(c, r, cor5)
			draw_arc(c, r, 0, TAU, 32, CORES_ELEM[l.elemento] if l.elemento > 0 else Color(1, 1, 1, 0.6), 4 * s)
			_desenhar_recarga(c, r, l.cd_fortificar, l.kit.recarga_fortificar)
			_texto(c + Vector2(0, -6 * s), "ELEM.", int(17 * s))
			_texto(c + Vector2(0, 16 * s), NOMES_ELEM[l.elemento] if l.elemento > 0 else "—", int(14 * s), CORES_ELEM[l.elemento])
			continue
		var h := l.kit.hab(id)
		var cor := Color(0.18, 0.16, 0.26, 0.78)
		if id == 0:
			cor = Color(0.75, 0.22, 0.2, 0.85)
		elif id == 4:
			cor = Color(0.55, 0.3, 0.75, 0.85)
		if modo_elemento and id >= 1:
			cor = CORES_ELEM[id].darkened(0.2)
		if id == 4 and mirando_chuva:
			cor = Color(0.95, 0.75, 0.2, 0.95)
		if l.kit.id == "golem" and l.elemento == id:
			draw_circle(c, r + 7 * s, CORES_ELEM[id] * Color(1, 1, 1, 0.6))
		if _flash[id] > 0.0:
			cor = cor.lightened(0.5)
		draw_circle(c, r, cor)
		draw_arc(c, r, 0, TAU, 40, Color(1, 1, 1, 0.7), 3 * s)
		_desenhar_recarga(c, r, l.cd[id], h.recarga)
		var rotulo := h.icone
		if modo_elemento and id >= 1:
			rotulo = "+" + NOMES_ELEM[id]
		_texto(c + Vector2(0, -4 * s), rotulo, int((26 if id == 0 else 19) * s))
		if l.cd[id] > 0.0:
			_texto(c + Vector2(0, 20 * s), "%.1f" % l.cd[id], int(16 * s), Color(1, 0.9, 0.5))
		elif id != 0:
			_texto(c + Vector2(0, 20 * s), h.nome.substr(0, 11), int(11 * s), Color(1, 1, 1, 0.85))
	if modo_elemento:
		_texto(Vector2(size.x - 330 * s, size.y - 330 * s), "Toque numa ação para FORTIFICAR", int(18 * s), Color(1, 0.9, 0.4))
	if mirando_chuva:
		_texto(Vector2(size.x * 0.5, size.y - 60 * s), "Mire com a câmera e toque CHUVA de novo", int(22 * s), Color(1, 0.9, 0.4))
	# estado do jogador local
	var st := []
	if l.atordoado_t > 0.0: st.append("ATORDOADO")
	if l.lento_t > 0.0: st.append("LENTO")
	if l.bonus_t > 0.0: st.append("VELOZ")
	if l.kit.id == "golem" and l.elemento > 0: st.append("ELEMENTO: " + NOMES_ELEM[l.elemento])
	if not st.is_empty():
		_texto(Vector2(30 * s, 118 * s), "  ".join(st), int(20 * s), Color(1, 0.95, 0.6), false)


func _tem_joy() -> bool:
	for d in _dedos.values():
		if d["tipo"] == "joy":
			return true
	return false


func _desenhar_recarga(c: Vector2, r: float, cd: float, total: float) -> void:
	if cd <= 0.0 or total <= 0.0:
		return
	var f := clampf(cd / total, 0.0, 1.0)
	var pts := PackedVector2Array([c])
	var n := 32
	for i in n + 1:
		var a := -PI * 0.5 + TAU * f * float(i) / n
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	draw_colored_polygon(pts, Color(0, 0, 0, 0.55))


func _desenhar_vidas(s: float) -> void:
	var largura := size.x * 0.36
	var alt := 26 * s
	for i in 2:
		var lu := partida.lutadores[i]
		# à direita, a barra recua para deixar o canto livre para o botão de tela cheia
		var x := 30 * s if i == 0 else size.x - 84 * s - largura
		var y := 28 * s
		draw_rect(Rect2(x - 3 * s, y - 3 * s, largura + 6 * s, alt + 6 * s), Color(0.05, 0.04, 0.08, 0.85))
		var f := clampf(lu.vida / lu.kit.vida, 0.0, 1.0)
		var fv: float = clampf(_vida_vis[i], 0.0, 1.0)
		var cor := Color(0.35, 0.55, 1.0) if i == 0 else Color(1.0, 0.72, 0.2)
		if i == 0:
			draw_rect(Rect2(x, y, largura * fv, alt), Color(1, 1, 1, 0.8))
			draw_rect(Rect2(x, y, largura * f, alt), cor)
		else:
			draw_rect(Rect2(x + largura * (1.0 - fv), y, largura * fv, alt), Color(1, 1, 1, 0.8))
			draw_rect(Rect2(x + largura * (1.0 - f), y, largura * f, alt), cor)
		var nome := lu.kit.nome + (" (você)" if i == partida.local_idx else "")
		var tx := x if i == 0 else x + largura - _fonte.get_string_size(nome, HORIZONTAL_ALIGNMENT_LEFT, -1, int(22 * s)).x
		_texto(Vector2(tx, y + alt + 26 * s), nome, int(22 * s), Color.WHITE, false)
		var vt := "%d" % ceili(lu.vida)
		_texto(Vector2(x + largura * 0.5, y + alt * 0.5), vt, int(18 * s))
	_texto(Vector2(size.x * 0.5, 44 * s), "VS", int(30 * s), Color(1, 0.9, 0.4))
