extends Node
## Defesa Giratória do Saru para análise: defesa sem golpe, bloqueio frontal na volta de uma mão e bloqueio
## frontal na volta de duas mãos (golpe real da Pantera, disparado para o impacto cair na volta escolhida).
##   xvfb-run godot --path . --write-movie /tmp/x/f.png --fixed-fps 60 res://testes/saru_defesa_demo.tscn -- \
##       [--tres_quartos] [--sem_efeitos] [--rotulo=DEPOIS] [--log=/tmp/d.log] [--casos=123] [--andando]
## O log traz, por quadro: caso, fase, voltas do giro, mão esquerda livre, distâncias mão–haste, ponta do bastão.
var p: Partida
var t := 0.0
var cam: Camera3D
var info: Label
var _caso := 0
var _t_caso := 0.0
var _log: FileAccess
var _quadro := 0
var _apertou := false
var _atacou := false
var _casos := "123"

## caso: [legenda, voltas do giro em que o golpe da Pantera deve chegar (0 = sem golpe)]
const CASOS := {
	1: ["defesa sem receber golpe", 0.0],
	2: ["bloqueio na volta de uma mão", 1.2],
	3: ["bloqueio na volta de duas mãos", 2.3],
}
const DURACAO := 2.4


class Roteiro:
	var demo
	func pensar(_dt: float) -> void:
		demo._pilotar()


class Parado:
	func pensar(_dt: float) -> void:
		pass


var _atraso := 0.2


func _ready() -> void:
	_casos = String(Jogo.args.get("casos", "123"))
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
	var s := p.lutadores[0]
	s.kit = s.kit.duplicate()
	s.kit.vida = 99999.0
	s.vida = 99999.0
	_atraso = float(Jogo.args.get("atraso", "0.2"))
	if Jogo.args.has("log"):
		_log = FileAccess.open(Jogo.args["log"], FileAccess.WRITE)
	if Jogo.args.has("tres_quartos"):
		cam = Camera3D.new()
		cam.fov = 40
		add_child(cam)
		cam.current = true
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
	s.reiniciar(Vector3(-2.0, 0.05, 0.0), -PI * 0.5)
	s.vida = 99999.0
	var golpe: float = CASOS[c][1]
	o.reiniciar(Vector3(-0.35, 0.05, 0.0) if golpe > 0.0 else Vector3(10.0, 0.05, 9.0), PI * 0.5)
	o.vida = 99999.0
	p.cam_yaw = -PI * 0.5
	for i in s.cd.size():
		s.cd[i] = 0.0
	_apertou = false
	_atacou = false
	_t_caso = 0.0


func _pilotar() -> void:
	var s := p.lutadores[0]
	var o := p.lutadores[1]
	var dt := get_physics_process_delta_time()
	t += dt
	_t_caso += dt
	_quadro += 1
	var idx := int(t / DURACAO)
	if idx >= _casos.length():
		if _log:
			_log.close()
		get_tree().quit()
		return
	var c := int(_casos[idx])
	if c != _caso:
		_caso = c
		_caso_inicio(c)
	s.entrada.mover = Vector2(0, 0.6) if Jogo.args.has("andando") and _t_caso > 0.2 else Vector2.ZERO
	s.entrada.yaw_camera = p.cam_yaw
	s.entrada.yaw_mira = p.cam_yaw
	o.entrada.yaw_camera = PI * 0.5
	o.entrada.yaw_mira = PI * 0.5
	if not _apertou and _t_caso > 0.35:
		s.entrada.pressionado |= 1 << 1
		_apertou = true
	# golpe da Pantera: aperta o ataque `_atraso` s antes de o giro chegar ao número de voltas pedido
	var v = s.visual
	var alvo_n: float = CASOS[c][1]
	if alvo_n > 0.0 and not _atacou and s.acao == SaruCombate.DEFESA:
		var falta: float = (alvo_n - float(v._def_voltas)) * TAU / v.DEF_OMEGA
		if falta <= _atraso:
			o.entrada.pressionado |= 1
			_atacou = true
	var fase := s.fase if s.acao != "" else "guarda"
	var rot: String = Jogo.args.get("rotulo", "")
	info.text = "%s%s\nfase: %s   voltas: %.2f   mão esquerda: %s" % [(rot + " — ") if rot != "" else "", CASOS[c][0],
		fase, float(v._def_voltas) if s.acao == SaruCombate.DEFESA else 0.0,
		"livre" if v._s_esq_k > 0.5 and s.acao == SaruCombate.DEFESA else "na haste"]
	if _log:
		var pc := []
		for lado in ["Left", "Right"]:
			var i: int = v.esq.find_bone("mixamorig_%sHand" % lado)
			var g: Vector3 = v.esq.global_transform * (v.esq.get_bone_global_pose(i) * v.PEGA_CENTRO)
			var bt: Transform3D = v.bastao.global_transform
			var loc := bt.affine_inverse() * g
			pc.append(Vector2(loc.x, loc.y).length() * bt.basis.get_scale().x)
		var tp: Vector3 = v.ponta_mundo()
		var tor := []
		for lado in ["Left", "Right"]:
			var hq: Quaternion = v.esq.get_bone_pose_rotation(v.esq.find_bone("mixamorig_%sHand" % lado))
			var rq: Quaternion = v.esq.get_bone_rest(v.esq.find_bone("mixamorig_%sHand" % lado)).basis.get_rotation_quaternion()
			var qq := (rq.inverse() * hq).normalized()
			tor.append(rad_to_deg(2.0 * acos(clampf(absf(qq.w), 0.0, 1.0))))
		pc.append_array(tor)
		_log.store_line("%d %d %s %.3f n=%.3f livre=%.2f dE=%.3f dD=%.3f tE=%.0f tD=%.0f imp=%.2f ponta=%.3f,%.3f,%.3f vida_o=%.0f o=%s:%s:%.2f" % [
			_quadro, c, fase, s.acao_t, float(v._def_voltas), float(v._s_esq_k), pc[0], pc[1], pc[2], pc[3], v._def_impulso(),
			tp.x, tp.y, tp.z, s.vida, o.acao, o.fase, o.acao_t])


func _process(_dt: float) -> void:
	if cam and p and not p.lutadores.is_empty():
		var s := p.lutadores[0]
		var alvo := s.global_position + Vector3(0.3, 1.05, 0.0)
		# três quartos pela frente-direita do Saru (ele olha para +X)
		cam.global_position = alvo + Vector3(3.3, 0.9, 3.0)
		cam.look_at(alvo)
