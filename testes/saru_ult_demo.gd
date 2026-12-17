extends Node
## Bastão Colossal (R) do Saru para análise: no vazio e contra um alvo perto do fim da faixa.
##   xvfb-run godot --path . --write-movie /tmp/x/f.png --fixed-fps 60 res://testes/saru_ult_demo.tscn -- \
##       [--perfil] [--sem_efeitos] [--rotulo=DEPOIS] [--log=/tmp/u.log] [--andar_depois]
## O log traz, por quadro: caso, fase, ponta do combate, ponta visual (no mundo, na direção da mira),
## distâncias mão–haste e a vida do alvo (para marcar o quadro do acerto).
var p: Partida
var t := 0.0
var cam_perfil: Camera3D
var info: Label
var _caso := 0
var _t_caso := 0.0
var _log: FileAccess
var _quadro := 0
var _apertou := false

const CASOS := [["Bastão Colossal no vazio", false], ["contra um alvo perto do fim da faixa", true]]
const DURACAO := 2.6
const DIST_ALVO := 7.6           # centro do alvo à frente do Saru (faixa de 8 m)


class Roteiro:
	var demo
	func pensar(_dt: float) -> void:
		demo._pilotar()


class Parado:
	func pensar(_dt: float) -> void:
		pass


func _ready() -> void:
	p = Partida.new()
	add_child(p)
	p.iniciar({"modo": "local", "kits": ["saru", "pantera"], "local_idx": 0, "bots": [false, false]})
	var r := Roteiro.new()
	r.demo = self
	p.bots[0] = r
	p.bots[1] = Parado.new()
	var o := p.lutadores[1]
	o.kit = o.kit.duplicate()
	o.kit.vida = 99999.0
	o.vida = 99999.0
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
	s.reiniciar(Vector3(-4.0, 0.05, 0.0), -PI * 0.5)
	o.reiniciar(Vector3(-4.0 + DIST_ALVO, 0.05, 0.0) if CASOS[c][1] else Vector3(10.0, 0.05, 9.0), PI * 0.5)
	o.vida = 99999.0
	p.cam_yaw = -PI * 0.5
	for i in s.cd.size():
		s.cd[i] = 0.0
	_apertou = false
	_t_caso = 0.0


func _pilotar() -> void:
	var s := p.lutadores[0]
	var o := p.lutadores[1]
	var dt := get_physics_process_delta_time()
	t += dt
	_t_caso += dt
	_quadro += 1
	var c := int(t / DURACAO)
	if c >= CASOS.size():
		if _log:
			_log.close()
		get_tree().quit()
		return
	if c != _caso or _quadro == 1:
		_caso = c
		_caso_inicio(c)
	s.entrada.yaw_camera = p.cam_yaw
	s.entrada.yaw_mira = p.cam_yaw
	o.entrada.yaw_camera = PI * 0.5
	o.entrada.yaw_mira = PI * 0.5
	s.entrada.mover = Vector2(0, 1) if Jogo.args.has("andar_depois") and _t_caso > 2.2 else Vector2.ZERO
	if not _apertou and _t_caso > 0.4:
		s.entrada.pressionado |= 1 << 4
		_apertou = true
	var v = s.visual
	var fase := s.fase if s.acao != "" else "guarda"
	var rot: String = Jogo.args.get("rotulo", "")
	info.text = "%s%s\nfase: %s   t = %.2f s" % [(rot + " — ") if rot != "" else "", CASOS[c][0], fase,
		s.acao_t if s.acao != "" else 0.0]
	if _log and s.acao == SaruCombate.ULT:
		var dir: Vector3 = s.dados["dir"]
		var tp: Vector3 = v.ponta_mundo() - s.global_position
		var pc := []
		for lado in ["Left", "Right"]:
			var i: int = v.esq.find_bone("mixamorig_%sHand" % lado)
			var g: Vector3 = v.esq.global_transform * (v.esq.get_bone_global_pose(i) * v.PEGA_CENTRO)
			var bt: Transform3D = v.bastao.global_transform
			var loc := bt.affine_inverse() * g
			pc.append(Vector2(loc.x, loc.y).length() * bt.basis.get_scale().x)
		var lat := (tp - dir * tp.dot(dir))
		lat.y = 0.0
		_log.store_line("%d %d %s %.3f faixa=%.3f visual=%.3f lateral=%.3f altura=%.2f dE=%.3f dD=%.3f esp=%.2f corpo=%.2f vida_alvo=%.0f" % [
			_quadro, c, s.fase, s.acao_t, float(s.dados["alcance"]), tp.dot(dir), lat.length(), tp.y,
			pc[0], pc[1], v._be, v.corpo.position.y, o.vida])


func _process(_dt: float) -> void:
	if cam_perfil and p and not p.lutadores.is_empty():
		var s := p.lutadores[0]
		# enquadra o Saru, o bastão acima e atrás dele na subida e a faixa inteira (8 m à frente)
		var alvo := Vector3(s.global_position.x + 3.4, 2.6, s.global_position.z)
		cam_perfil.global_position = alvo + Vector3(0.0, 0.2, 17.0)
		cam_perfil.look_at(alvo)


func _esconder_coberturas(n: Node) -> void:
	for c in n.get_children():
		if c is GeometryInstance3D:
			var g: Vector3 = c.global_position
			for cb in Arena.COBERTURAS:
				if Vector2(g.x - cb.x, g.z - cb.z).length() < 1.8 and g.y < 2.5:
					c.visible = false
		_esconder_coberturas(c)
