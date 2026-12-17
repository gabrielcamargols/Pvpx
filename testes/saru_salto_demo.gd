extends Node
## Salto Acrobático do Saru para análise: em espaço aberto e depois junto ao adversário, seguido de movimento.
##   xvfb-run godot --path . --resolution 960x540 --write-movie /tmp/x/f.png --fixed-fps 60 \
##       res://testes/saru_salto_demo.tscn -- [--perfil] [--sem_efeitos] [--rotulo=DEPOIS] [--log=/tmp/salto.log]
var p: Partida
var t := 0.0
var cam_perfil: Camera3D
var info: Label
var _caso := 0
var _apertou := {}
var _log: FileAccess
var _quadro := 0

## [início, fim, caso, mover, botão, legenda]
const ROTEIRO := [
	[0.0, 1.0, 1, Vector2.ZERO, -1, "espaço aberto"],
	[1.0, 1.1, 1, Vector2(0, 1), 3, "espaço aberto: salto"],
	[1.1, 2.7, 1, Vector2.ZERO, -1, "espaço aberto: volta à guarda"],
	[2.7, 3.6, 2, Vector2.ZERO, -1, "junto ao adversário"],
	[3.6, 3.7, 2, Vector2(0, 1), 3, "junto ao adversário: salto"],
	[3.7, 5.6, 2, Vector2.ZERO, -1, "junto ao adversário: volta à guarda"],
	[5.6, 6.4, 3, Vector2.ZERO, -1, "espaço aberto"],
	[6.4, 6.5, 3, Vector2(0, 1), 3, "salto emendando na corrida"],
	[6.5, 8.4, 3, Vector2(0, 1), -1, "salto emendando na corrida"],
]


class Roteiro:
	var demo
	func pensar(_dt: float) -> void:
		demo._pilotar()


func _ready() -> void:
	p = Partida.new()
	add_child(p)
	p.iniciar({"modo": "local", "kits": ["saru", "pantera"], "local_idx": 0, "bots": [false, false]})
	var r := Roteiro.new()
	r.demo = self
	p.bots[0] = r
	var o := p.lutadores[1]
	o.kit = o.kit.duplicate()
	o.kit.vida = 9999.0
	o.vida = 9999.0
	_log = FileAccess.open(Jogo.args.get("log", "/tmp/salto.log"), FileAccess.WRITE)
	if Jogo.args.has("perfil"):
		cam_perfil = Camera3D.new()
		cam_perfil.fov = 46
		add_child(cam_perfil)
		cam_perfil.current = true
		_esconder_coberturas(p)
	var cl := CanvasLayer.new()
	add_child(cl)
	info = Label.new()
	info.position = Vector2(16, 10)
	info.add_theme_font_size_override("font_size", 24)
	info.add_theme_color_override("font_outline_color", Color.BLACK)
	info.add_theme_constant_override("outline_size", 6)
	cl.add_child(info)


func _caso_inicio(c: int) -> void:
	var s := p.lutadores[0]
	var o := p.lutadores[1]
	if c == 1 or c == 3:
		s.reiniciar(Vector3(-11.0, 0.05, 0.0), -PI * 0.5)
		o.reiniciar(Vector3(9.0, 0.05, 6.0), PI * 0.5)
	else:
		s.reiniciar(Vector3(0.5, 0.05, 0.0), -PI * 0.5)
		o.reiniciar(Vector3(3.3, 0.05, 0.0), PI * 0.5)
	o.vida = 9999.0
	p.cam_yaw = -PI * 0.5
	for i in s.cd.size():
		s.cd[i] = 0.0


func _pilotar() -> void:
	var s := p.lutadores[0]
	var dt := get_physics_process_delta_time()
	t += dt
	_quadro += 1
	var seg: Array = ROTEIRO[-1]
	for r in ROTEIRO:
		if t >= r[0] and t < r[1]:
			seg = r
			break
	if int(seg[2]) != _caso:
		_caso = int(seg[2])
		_caso_inicio(_caso)
	s.entrada.mover = seg[3]
	s.entrada.yaw_camera = p.cam_yaw
	s.entrada.yaw_mira = p.cam_yaw
	var b: int = seg[4]
	if b >= 0 and not _apertou.has(seg[0]):
		_apertou[seg[0]] = true
		s.entrada.pressionado |= 1 << b
	var fase := s.fase if s.acao == SaruCombate.SALTO else ("guarda" if s.acao == "" else s.acao)
	var rot: String = Jogo.args.get("rotulo", "")
	info.text = "%s%s\nfase: %s   t = %.2f s" % [(rot + " — ") if rot != "" else "", seg[5], fase, s.acao_t if s.acao != "" else 0.0]
	if _log:
		_log.store_line("%d %s %.3f" % [_quadro, fase, s.acao_t])
	if t > 8.4:
		_log.close()
		get_tree().quit()


func _process(_dt: float) -> void:
	if cam_perfil and p and not p.lutadores.is_empty():
		var s := p.lutadores[0]
		var alvo := Vector3(s.global_position.x, 1.05, s.global_position.z)
		var dest := alvo + Vector3(0.0, 0.25, 6.4)
		if t < 0.05 or _salto_corte():
			cam_perfil.global_position = dest
		cam_perfil.global_position = dest          # acompanha exato: no salto ele anda 4,5 m em 0,38 s
		cam_perfil.look_at(alvo)


var _caso_cam := 0
func _salto_corte() -> bool:
	if _caso != _caso_cam:
		_caso_cam = _caso
		return true
	return false


func _esconder_coberturas(n: Node) -> void:
	for c in n.get_children():
		if c is GeometryInstance3D:
			var g: Vector3 = c.global_position
			for cb in Arena.COBERTURAS:
				if Vector2(g.x - cb.x, g.z - cb.z).length() < 1.8 and g.y < 2.5:
					c.visible = false
		_esconder_coberturas(c)
