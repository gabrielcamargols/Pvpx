extends Node
## Close das mãos do Saru no bastão (guarda e Salto Acrobático), para validar a empunhadura.
##   xvfb-run godot --path . --resolution 960x540 --write-movie /tmp/x/f.png --fixed-fps 60 \
##       res://testes/saru_maos_close.tscn -- [--camera=maos|corpo|perfil] [--rotulo=DEPOIS] [--so_guarda]
## Roteiro: guarda parada (2 s) → guarda andando de lado (1,5 s) → Salto Acrobático → guarda. Sem efeitos.
var p: Partida
var t := 0.0
var cam: Camera3D
var info: Label
var _apertou := false
var _alvo_cam := Vector3.ZERO
var modo_cam := "maos"
var _log: FileAccess
var _quadro := 0

const ROTEIRO := [
	[0.0, 2.0, Vector2.ZERO, false, "guarda parada"],
	[2.0, 3.5, Vector2(1, 0), false, "guarda andando de lado"],
	[3.5, 3.6, Vector2(0, 1), true, "Salto Acrobático"],
	[3.6, 5.6, Vector2.ZERO, false, "Salto Acrobático → guarda"],
]


class Roteiro:
	var demo
	func pensar(_dt: float) -> void:
		demo._pilotar()


func _ready() -> void:
	modo_cam = Jogo.args.get("camera", "maos")
	Jogo.args["sem_efeitos"] = "1"
	p = Partida.new()
	add_child(p)
	p.iniciar({"modo": "local", "kits": ["saru", "pantera"], "local_idx": 0, "bots": [false, false]})
	var r := Roteiro.new()
	r.demo = self
	p.bots[0] = r
	var s := p.lutadores[0]
	var o := p.lutadores[1]
	s.reiniciar(Vector3(-6.0, 0.05, 0.0), -PI * 0.5)
	o.reiniciar(Vector3(9.0, 0.05, 6.0), PI * 0.5)
	o.kit = o.kit.duplicate()
	o.kit.vida = 9999.0
	o.vida = 9999.0
	p.cam_yaw = -PI * 0.5
	cam = Camera3D.new()
	cam.fov = 40
	cam.near = 0.02
	add_child(cam)
	cam.current = true
	_esconder_coberturas(p)
	var cl := CanvasLayer.new()
	add_child(cl)
	info = Label.new()
	info.position = Vector2(14, 8)
	info.add_theme_font_size_override("font_size", 22)
	info.add_theme_color_override("font_outline_color", Color.BLACK)
	info.add_theme_constant_override("outline_size", 6)
	cl.add_child(info)
	if Jogo.args.has("sem_contorno"):
		_tirar_contorno.call_deferred(s)
	if Jogo.args.has("log"):
		_log = FileAccess.open(Jogo.args["log"], FileAccess.WRITE)


func _pilotar() -> void:
	var s := p.lutadores[0]
	t += get_physics_process_delta_time()
	_quadro += 1
	var fim := 2.0 if Jogo.args.has("so_guarda") else 5.6
	var seg: Array = ROTEIRO[-1]
	for r in ROTEIRO:
		if t >= r[0] and t < r[1]:
			seg = r
			break
	s.entrada.mover = seg[2]
	s.entrada.yaw_camera = p.cam_yaw
	s.entrada.yaw_mira = p.cam_yaw
	if seg[3] and not _apertou:
		_apertou = true
		s.entrada.pressionado |= 1 << 3
	var fase := s.fase if s.acao != "" else "guarda"
	var rot: String = Jogo.args.get("rotulo", "")
	info.text = "%s%s\nfase: %s   t = %.2f s   quadro %d" % [(rot + " — ") if rot != "" else "", seg[4], fase, t, _quadro]
	if _log:
		_log.store_line("%d %s %s" % [_quadro, fase, _medir_pegada(s)])
	if t > fim:
		if _log:
			_log.close()
		get_tree().quit()


var _salto_k := 0.0


func _process(_dt: float) -> void:
	if p == null or p.lutadores.is_empty():
		return
	var s := p.lutadores[0]
	var v = s.visual
	var alvo: Vector3
	var off: Vector3
	match modo_cam:
		"corpo":
			alvo = s.global_position + Vector3.UP * 0.85
			off = Vector3(1.2, 0.35, 3.0)
		"perfil":
			alvo = s.global_position + Vector3.UP * 0.9
			off = Vector3(0.0, 0.2, 3.4)
		"palma", "dorso":
			# câmera na normal da palma (ou do dorso) de uma mão, olhando a pegada de perto
			var lado_m: String = Jogo.args.get("mao", "Right")
			var skm: Skeleton3D = v.esq
			var m: Transform3D = skm.global_transform * skm.get_bone_global_pose(v._ossos[lado_m + "Hand"])
			alvo = m * v.PEGA_CENTRO
			var n: Vector3 = m.basis.z.normalized() * (1.0 if modo_cam == "palma" else -1.0)
			var lat: Vector3 = (m.basis * (v.PEGA_EIXO[lado_m] as Vector3)).normalized()
			off = (n * 0.55 + lat * 0.12 + Vector3.UP * 0.08)
			if modo_cam == "dorso":
				# o dorso olha para o corpo na guarda: sai para fora do corpo e de cima, ainda do lado do dorso
				var fora: Vector3 = alvo - (s.global_position + Vector3.UP * alvo.y)
				fora.y = 0.0
				fora = fora.normalized() if fora.length() > 0.01 else Vector3.RIGHT
				off = n * 0.25 + fora * 0.45 + Vector3.UP * 0.42
		_:
			# entre as duas mãos, de frente e um pouco de lado (vê palma, dedos e polegar)
			var sk: Skeleton3D = v.esq
			var md: Vector3 = sk.global_transform * sk.get_bone_global_pose(v._ossos["RightHand"]).origin
			var me: Vector3 = sk.global_transform * sk.get_bone_global_pose(v._ossos["LeftHand"]).origin
			alvo = (md + me) * 0.5
			# direção do gameplay (não gira na pirueta), um pouco mais longe durante o salto
			var f := Vector3(-sin(s.yaw), 0.0, -cos(s.yaw))
			var lado := f.cross(Vector3.UP).normalized()
			var longe := 1.0 + 0.7 * _salto_k
			off = (f * 1.1 + lado * 0.45 + Vector3.UP * 0.25) * longe
			_salto_k = move_toward(_salto_k, 1.0 if s.acao == SaruCombate.SALTO else 0.0, _dt * 4.0)
	_alvo_cam = alvo if _alvo_cam == Vector3.ZERO else _alvo_cam.lerp(alvo, 0.35)
	cam.global_position = _alvo_cam + off
	cam.look_at(_alvo_cam)


func _esconder_coberturas(n: Node) -> void:
	for c in n.get_children():
		if c is GeometryInstance3D:
			var g: Vector3 = c.global_position
			for cb in Arena.COBERTURAS:
				if Vector2(g.x - cb.x, g.z - cb.z).length() < 1.8 and g.y < 2.5:
					c.visible = false
		_esconder_coberturas(c)


## Distância (mm, no jogo) do centro do canal da palma ao eixo da haste e ângulo (graus) entre o canal e a haste,
## para cada mão; "-" quando a mão está solta de propósito (troca de pegada no salto).
func _medir_pegada(s: Lutador) -> String:
	var v = s.visual
	if not ("PEGA_CENTRO" in v):
		return ""                  # rig antigo (sem dedos): não há canal da palma para medir
	var sk: Skeleton3D = v.esq
	var o: Vector3 = v.bastao.global_transform.origin
	var d: Vector3 = -v.bastao.global_transform.basis.z.normalized()
	var r := ""
	for lado in ["Right", "Left"]:
		if lado == "Left" and s.acao == SaruCombate.SALTO and v._s_esq_k > 0.0:
			r += "%s=- " % lado
			continue
		var m: Transform3D = sk.global_transform * sk.get_bone_global_pose(v._ossos[lado + "Hand"])
		var c: Vector3 = m * v.PEGA_CENTRO
		var dist := (c - o - d * (c - o).dot(d)).length()
		var eixo: Vector3 = (m.basis * (v.PEGA_EIXO[lado] as Vector3)).normalized()
		var ang := rad_to_deg(acos(clampf(absf(eixo.dot(d)), 0.0, 1.0)))
		var pulso := (m.origin - o - d * (m.origin - o).dot(d)).length()
		r += "%s=%.1fmm/%.1f°(pulso %.0fmm) " % [lado, dist * 1000.0, ang, pulso * 1000.0]
	return r


## Teste: desliga o contorno (casco invertido) do modelo do Saru, para separar defeito de contorno de defeito
## de geometria.
func _tirar_contorno(s: Lutador) -> void:
	for mi in s.visual.modelo.find_children("*", "MeshInstance3D", true, false):
		for k in (mi as MeshInstance3D).get_surface_override_material_count():
			var m := (mi as MeshInstance3D).get_surface_override_material(k)
			if m:
				var d := m.duplicate() as Material
				d.next_pass = null
				(mi as MeshInstance3D).set_surface_override_material(k, d)
