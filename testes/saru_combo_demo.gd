extends Node
## Combo do Bastão do Saru para análise: 1º golpe isolado, combo parado no 2º, sequência completa e combo
## partindo da corrida.
##   xvfb-run godot --path . --resolution 960x540 --write-movie /tmp/x/f.png --fixed-fps 60 \
##       res://testes/saru_combo_demo.tscn -- [--perfil] [--alvo] [--sem_efeitos] [--rotulo=DEPOIS] [--log=/tmp/c.log]
## --alvo: um adversário parado à frente, dentro do alcance (sem ele, o alvo fica longe e nada é acertado).
var p: Partida
var t := 0.0
var cam_perfil: Camera3D
var info: Label
var _caso := 0
var _log: FileAccess
var _quadro := 0
var _alvo := false
var _feito := false

## [início, fim, caso, mover, etapas do combo (0 = não ataca), legenda]
const ROTEIRO := [
	[0.0, 0.6, 1, Vector2.ZERO, 0, "1º golpe isolado"],
	[0.6, 2.2, 1, Vector2.ZERO, 1, "1º golpe isolado"],
	[2.2, 2.8, 2, Vector2.ZERO, 0, "combo parado no 2º golpe"],
	[2.8, 4.8, 2, Vector2.ZERO, 2, "combo parado no 2º golpe"],
	[4.8, 5.4, 3, Vector2.ZERO, 0, "sequência completa"],
	[5.4, 8.2, 3, Vector2.ZERO, 3, "sequência completa"],
	[8.2, 9.2, 4, Vector2(0, 1), 0, "combo partindo da corrida"],
	[9.2, 12.6, 4, Vector2(0, 1), 3, "combo partindo da corrida"],
]


class Roteiro:
	var demo
	func pensar(_dt: float) -> void:
		demo._pilotar()


func _ready() -> void:
	_alvo = Jogo.args.has("alvo")
	p = Partida.new()
	add_child(p)
	p.iniciar({"modo": "local", "kits": ["saru", "pantera"], "local_idx": 0, "bots": [false, false]})
	var r := Roteiro.new()
	r.demo = self
	p.bots[0] = r
	var o := p.lutadores[1]
	o.kit = o.kit.duplicate()
	o.kit.vida = 99999.0
	o.vida = 99999.0
	if Jogo.args.has("log"):
		_log = FileAccess.open(Jogo.args["log"], FileAccess.WRITE)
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
	info.add_theme_font_size_override("font_size", 22)
	info.add_theme_color_override("font_outline_color", Color.BLACK)
	info.add_theme_constant_override("outline_size", 6)
	cl.add_child(info)


func _caso_inicio(c: int) -> void:
	var s := p.lutadores[0]
	var o := p.lutadores[1]
	var x0 := -9.0 if c == 4 else -2.0
	s.reiniciar(Vector3(x0, 0.05, 0.0), -PI * 0.5)
	SaruCombate.zerar_combo(s)
	# alvo: 2 m à frente do ponto do golpe (no caso 4 ele chega correndo); sem alvo, bem longe
	var xa := (x0 + 6.2) if c == 4 else (x0 + 2.0)
	o.reiniciar(Vector3(xa, 0.05, 0.0) if _alvo else Vector3(10.0, 0.05, 9.0), PI * 0.5)
	o.vida = 99999.0
	p.cam_yaw = -PI * 0.5
	for i in s.cd.size():
		s.cd[i] = 0.0


func _pilotar() -> void:
	var s := p.lutadores[0]
	var o := p.lutadores[1]
	t += get_physics_process_delta_time()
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
	# combo: aperta de novo enquanto a etapa atual ainda não chegou ao número pedido (o buffer guarda o toque)
	var n: int = seg[4]
	var etapa := int(s.dados.get("etapa", 0)) if s.acao == SaruCombate.COMBO else 0
	if n > 0:
		if s.acao == "" and not _feito:
			s.entrada.pressionado |= 1
			_feito = true
		elif s.acao == SaruCombate.COMBO and etapa < n:
			s.entrada.pressionado |= 1
	else:
		_feito = false
	var fase := s.fase if s.acao == SaruCombate.COMBO else ("guarda" if s.acao == "" else s.acao)
	var rot: String = Jogo.args.get("rotulo", "")
	info.text = "%s%s\ngolpe %s  fase: %s   t = %.2f s" % [(rot + " — ") if rot != "" else "", seg[5],
		str(etapa) if etapa > 0 else "-", fase, s.acao_t if s.acao != "" else 0.0]
	if _log:
		var extra := ""
		if Jogo.args.has("medir") and s.acao == SaruCombate.COMBO:
			var v = s.visual
			var tp: Vector3 = v.ponta_mundo() - s.global_position
			var fr: Vector3 = s.frente()
			var di := Vector3(-fr.z, 0, fr.x)
			var phi := rad_to_deg(atan2(tp.dot(di), tp.dot(fr)))
			var tt := SaruCombate.tempos_etapa(s)
			var sa := clampf((s.acao_t - tt[0]) / maxf(tt[1], 0.01), 0.0, 1.0)
			var esp := SaruCombate.angulo_varredura(s, etapa, sa)
			var dm := []
			for lado in ["Left", "Right"]:
				var i: int = v.esq.find_bone("mixamorig_%sHand" % lado)
				var pc: Vector3 = v.esq.global_transform * (v.esq.get_bone_global_pose(i) * v.PEGA_CENTRO)
				var bt: Transform3D = v.bastao.global_transform
				var loc := bt.affine_inverse() * pc
				dm.append(Vector2(loc.x, loc.y).length() * bt.basis.get_scale().x)
			extra = " phi=%.1f esp=%.1f r=%.2f dE=%.3f dD=%.3f solta=%.2f" % [phi, esp, Vector2(tp.x, tp.z).length(), dm[0], dm[1], v._s_esq_k]
		_log.store_line("%d %d %s %.3f%s" % [_quadro, etapa, fase, s.acao_t, extra])
	if t > 12.6:
		if _log:
			_log.close()
		get_tree().quit()


func _process(_dt: float) -> void:
	if cam_perfil and p and not p.lutadores.is_empty():
		var s := p.lutadores[0]
		var alvo := Vector3(s.global_position.x + 0.6, 1.0, s.global_position.z)
		cam_perfil.global_position = alvo + Vector3(0.0, 0.3, 7.0)
		cam_perfil.look_at(alvo)


func _esconder_coberturas(n: Node) -> void:
	for c in n.get_children():
		if c is GeometryInstance3D:
			var g: Vector3 = c.global_position
			for cb in Arena.COBERTURAS:
				if Vector2(g.x - cb.x, g.z - cb.z).length() < 1.8 and g.y < 2.5:
					c.visible = false
		_esconder_coberturas(c)
