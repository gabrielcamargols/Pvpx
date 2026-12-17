extends Node
## Guerreiro (Pantera) para análise: locomoção e cada golpe, contra um boneco parado.
##   xvfb-run godot --path . --write-movie /tmp/x/f.png --fixed-fps 60 res://testes/pantera_demo.tscn -- \
##       [--perfil] [--sem_efeitos] [--casos=1234567] [--log=/tmp/p.log]
## O log marca o primeiro quadro de cada caso ("caso N quadro Q") e, por quadro, a ação e a fase.
var p: Partida
var t := 0.0
var cam_perfil: Camera3D
var info: Label
var _log: FileAccess
var _quadro := 0
var _casos := "1234567"
var _idx := -1
var _t_caso := 0.0
var _feitos := {}
var _hit_ant := 0.0
var _marcas: Array = []        # [nó, tempo restante]
var _txt_acerto := ""
var _txt_t := 0.0
var _pendente := false

## Área de cada golpe (alcance a partir do centro do Guerreiro + raio do alvo, abertura em graus)
const AREAS := {"espada": ["basico", 0.0], "investida": ["h1", 1.1], "cabo": ["h2", 0.0], "ultimate": ["h4", 0.0]}

## caso: [legenda, duração (s), distância do alvo à frente (0 = longe)]
const CASOS := {
	1: ["Locomoção: parado, frente, direita, esquerda, trás, diagonal", 8.0, 0.0],
	2: ["Espada (ataque básico) — três golpes", 3.0, 1.8],
	3: ["Corrida entrando no corte de uma mão", 2.4, 7.4],
	4: ["Investida — acertando", 2.4, 4.0],
	5: ["Investida — errando (espada cravada)", 2.6, 0.0],
	6: ["Cabo", 2.0, 1.6],
	7: ["Esquiva para a direita e para a esquerda", 3.0, 0.0],
	8: ["Golpe Carregado (R)", 3.4, 2.4],
}


class Roteiro:
	var demo
	func pensar(_dt: float) -> void:
		demo._pilotar()


class Parado:
	func pensar(_dt: float) -> void:
		pass


func _ready() -> void:
	process_priority = 100        # depois dos visuais: mede a espada já na pose do quadro
	_casos = String(Jogo.args.get("casos", "12345678"))
	p = Partida.new()
	add_child(p)
	p.iniciar({"modo": "local", "kits": ["pantera", "golem"], "local_idx": 0, "bots": [false, false]})
	var r := Roteiro.new()
	r.demo = self
	p.bots[0] = r
	p.bots[1] = Parado.new()
	for l in p.lutadores:
		l.kit = l.kit.duplicate()
		l.kit.vida = 99999.0
		l.vida = 99999.0
	if Jogo.args.has("log"):
		_log = FileAccess.open(Jogo.args["log"], FileAccess.WRITE)
	if Jogo.args.has("perfil"):
		cam_perfil = Camera3D.new()
		cam_perfil.fov = 40
		add_child(cam_perfil)
		cam_perfil.current = true
		_esconder_coberturas(p)
	var cl := CanvasLayer.new()
	add_child(cl)
	info = Label.new()
	info.position = Vector2(16, 10)
	info.add_theme_font_size_override("font_size", 22)
	info.add_theme_color_override("font_outline_color", Color.BLACK)
	info.add_theme_constant_override("outline_size", 6)
	cl.add_child(info)


func _caso_inicio(c: int) -> void:
	var s := p.lutadores[0]
	var o := p.lutadores[1]
	var x0 := -6.0 if c == 1 else -3.0
	s.reiniciar(Vector3(x0, 0.05, -3.5 if c == 1 else 0.0), -PI * 0.5)
	s.vida = 99999.0
	var d: float = 0.0 if Jogo.args.has("sem_alvo") else float(CASOS[c][2])
	o.reiniciar(Vector3(x0 + d, 0.05, 0.0) if d > 0.0 else Vector3(10.0, 0.05, 9.0), PI * 0.5)
	if c == 1 and not Jogo.args.has("sem_alvo"):
		o.global_position = Vector3(3.0, 0.05, -8.0)     # rival ao lado do percurso: o tronco fica virado para ele
	o.vida = 99999.0
	p.cam_yaw = -PI * 0.5
	for i in s.cd.size():
		s.cd[i] = 0.0
	_t_caso = 0.0
	_feitos = {}
	if _log:
		_log.store_line("caso %d quadro %d" % [c, _quadro])


func _apertar(i: int, quando: float) -> void:
	var s := p.lutadores[0]
	if _t_caso >= quando and not _feitos.has(quando):
		_feitos[quando] = true
		s.cd[i] = 0.0
		s.entrada.pressionado |= 1 << i


func _pilotar() -> void:
	var s := p.lutadores[0]
	var o := p.lutadores[1]
	var dt := get_physics_process_delta_time()
	t += dt
	_t_caso += dt
	_quadro += 1
	# qual caso agora
	var acum := 0.0
	var idx := -1
	for k in _casos.length():
		acum += float(CASOS[int(_casos[k])][1])
		if t < acum:
			idx = k
			break
	if idx < 0:
		if _log:
			_log.close()
		get_tree().quit()
		return
	var c := int(_casos[idx])
	if idx != _idx:
		_idx = idx
		_caso_inicio(c)
	s.entrada.yaw_camera = p.cam_yaw
	s.entrada.yaw_mira = p.cam_yaw
	o.entrada.yaw_camera = PI * 0.5
	o.entrada.yaw_mira = PI * 0.5
	var tc := _t_caso
	var mover := Vector2.ZERO
	match c:
		1:
			if tc > 1.0 and tc < 2.5: mover = Vector2(0, 1)
			elif tc < 3.7 and tc >= 2.5: mover = Vector2(1, 0)
			elif tc < 4.9 and tc >= 3.7: mover = Vector2(-1, 0)
			elif tc < 6.1 and tc >= 4.9: mover = Vector2(0, -1)
			elif tc < 6.8 and tc >= 6.1: mover = Vector2(0.7, 0.7)
		2:
			_apertar(0, 0.5); _apertar(0, 1.3); _apertar(0, 2.1)
		3:
			if tc > 0.2 and tc < 1.25: mover = Vector2(0, 1)
			_apertar(0, 1.12)
		4, 5:
			_apertar(1, 0.5)
		6:
			_apertar(2, 0.5)
		7:
			if tc > 0.45 and tc < 0.55: mover = Vector2(1, 0)
			if tc > 1.75 and tc < 1.85: mover = Vector2(-1, 0)
			if tc >= 0.5: _apertar(3, 0.5)
			if tc >= 1.8: _apertar(3, 1.8)
		8:
			_apertar(4, 0.5)
	s.entrada.mover = mover
	if Jogo.args.has("ver_acerto"):
		_ver_acerto(s, o)
	var fase := s.fase if s.acao != "" else ""
	info.text = "%s\n%s%s" % [CASOS[c][0], (s.acao + " — " + fase) if s.acao != "" else
		("andando" if mover != Vector2.ZERO else "guarda"), ("   ACERTOU" if o.hit_t > 0.0 else "") + (("\n" + _txt_acerto) if _txt_t > 0.0 else "")]
	if _log:
		var m: Dictionary = s.visual.medir_maos() if s.visual.has_method("medir_maos") else {}
		_log.store_line("%d %d %s %s %.3f vel=%.2f erro_d=%.3f erro_e=%.3f peso=%.2f dedos=%.2f alvo_hit=%.2f" % [_quadro, c,
			s.acao if s.acao != "" else "-", fase if fase != "" else "-", s.acao_t, s.velocidade_vis,
			m.get("erro_d", -1.0), m.get("erro_e", -1.0), m.get("peso", 0.0), m.get("dedos", 0.0), o.hit_t])


## No instante do dano: desenha no chão a área do golpe e marca na espada o ponto que tocou o alvo.
func _ver_acerto(s: Lutador, o: Lutador) -> void:
	var dt := get_physics_process_delta_time()
	_txt_t -= dt
	for m in _marcas:
		m[1] -= dt
		if m[1] <= 0.0 and is_instance_valid(m[0]):
			m[0].queue_free()
	_marcas = _marcas.filter(func(m): return m[1] > 0.0)
	var novo := o.hit_t > _hit_ant + 0.05
	_hit_ant = o.hit_t
	if not novo or not AREAS.has(s.acao):
		return
	_pendente = true          # o ponto da espada é medido em _process, depois da pose deste quadro
	var h: Habilidade = s.kit.get(AREAS[s.acao][0])
	var alcance: float = AREAS[s.acao][1] if float(AREAS[s.acao][1]) > 0.0 else h.alcance
	var abertura := h.angulo
	_marcas.append([_setor(s.global_position, s.frente(), alcance + o.kit.raio, abertura, Color(1, 0.85, 0.2, 0.35)), 0.6])
	if s.acao == "cabo":
		_marcas.append([_setor(s.global_position, s.frente(), alcance + o.kit.raio, h.extra, Color(1, 0.3, 0.2, 0.45)), 0.6])


func _marcar_contato(s: Lutador, o: Lutador) -> void:
	# ponto da espada que tocou: o pomo no Cabo; nos outros, o ponto da lâmina mais perto do eixo do alvo
	var v = s.visual
	var p: Vector3
	var nome := ""
	if s.acao == "cabo":
		p = v.ponto_espada("pomo")
		nome = "pomo"
	else:
		var a: Vector3 = v.ponto_espada("guarda")
		var b: Vector3 = v.ponto_espada("ponta")
		var c := o.global_position
		var ab := b - a
		var melhor := INF
		var f := 0.0
		for i in 41:
			var q := a + ab * (i / 40.0)
			var dd := Vector2(q.x - c.x, q.z - c.z).length()
			if dd < melhor:
				melhor = dd
				f = i / 40.0
		p = a + ab * f
		nome = "ponta da lâmina" if f > 0.75 else ("meio da lâmina" if f > 0.35 else "base da lâmina")
		nome += " (%d%% do comprimento, %.2f m do eixo do alvo)" % [int(f * 100), melhor]
	var esf := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.07
	sm.height = 0.14
	esf.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1, 0.1, 0.6)
	mat.no_depth_test = true
	esf.material_override = mat
	add_child(esf)
	esf.global_position = p
	_marcas.append([esf, 0.6])
	_txt_acerto = "acertou com: " + nome
	_txt_t = 1.2
	if _log:
		_log.store_line("ACERTO %d %s %s" % [_quadro, s.acao, nome])


func _setor(c: Vector3, fr: Vector3, r: float, graus: float, cor: Color) -> MeshInstance3D:
	var im := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = cor
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, mat)
	var n := 24
	var base := c + Vector3.UP * 0.06
	for i in n:
		var a0 := deg_to_rad(-graus * 0.5 + graus * i / n)
		var a1 := deg_to_rad(-graus * 0.5 + graus * (i + 1) / n)
		im.surface_add_vertex(base)
		im.surface_add_vertex(base + fr.rotated(Vector3.UP, a0) * r)
		im.surface_add_vertex(base + fr.rotated(Vector3.UP, a1) * r)
	im.surface_end()
	var mi := MeshInstance3D.new()
	mi.mesh = im
	add_child(mi)
	return mi


func _process(_dt: float) -> void:
	if _pendente and p and p.lutadores.size() == 2:
		_pendente = false
		_marcar_contato(p.lutadores[0], p.lutadores[1])
	if cam_perfil and p and not p.lutadores.is_empty():
		var s := p.lutadores[0]
		var alvo := Vector3(s.global_position.x + 1.0, 1.0, s.global_position.z)
		if _idx >= 0 and int(_casos[_idx]) == 1:
			# locomoção: anda de lado na direção da câmera; a câmera fica num ponto fixo de lado
			alvo = Vector3(s.global_position.x, 0.95, s.global_position.z)
			cam_perfil.global_position = alvo + Vector3(2.6, 0.55, 3.6)
		else:
			var dist := float(Jogo.args.get("dist", "7.5"))
			var ang := deg_to_rad(float(Jogo.args.get("ang", "0")))     # gira a câmera em volta (0 = perfil)
			alvo = Vector3(s.global_position.x + 1.0 * dist / 7.5, 1.0 + 0.1 * (7.5 - dist) / 4.0, s.global_position.z)
			cam_perfil.global_position = alvo + Vector3(dist * sin(ang), 0.4 * dist / 7.5, dist * cos(ang))
		cam_perfil.look_at(alvo)


func _esconder_coberturas(n: Node) -> void:
	for c in n.get_children():
		if c is GeometryInstance3D:
			var g: Vector3 = c.global_position
			for cb in Arena.COBERTURAS:
				if Vector2(g.x - cb.x, g.z - cb.z).length() < 1.8 and g.y < 2.5:
					c.visible = false
		_esconder_coberturas(c)
