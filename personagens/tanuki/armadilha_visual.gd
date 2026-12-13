class_name ArmadilhaVisual
extends Node3D
## Peça e círculo dourado da armadilha armada. Existe apenas na tela do dono: o rival nunca recebe
## nem cria este nó. O círculo tem o raio real da área de pisada (h4.raio).

const ESCALA_NO_CHAO := 2.2         # a peça na mão continua em 0.70
const ALTURA_DO_CIRCULO := .07      # acima do piso decorativo (lajotas e anéis chegam a ~.045)
const OURO := Color(1.0, .78, .15)
var raio := .55


func montar(r: float) -> void:
	raio = r
	add_to_group("armadilha_visual")
	var arq := "res://personagens/tanuki/Bomba.glb"
	if ResourceLoader.exists(arq):
		var peca: Node3D = load(arq).instantiate()
		add_child(peca)
		peca.scale = Vector3.ONE * ESCALA_NO_CHAO
		preload("res://personagens/tanuki/visual.gd").estilizar(peca)
	var disco := MeshInstance3D.new()
	var cil := CylinderMesh.new()
	cil.top_radius = raio
	cil.bottom_radius = raio
	cil.height = .002
	cil.radial_segments = 64
	cil.rings = 1
	disco.mesh = cil
	disco.material_override = _material(Color(OURO, .20))
	disco.position.y = ALTURA_DO_CIRCULO
	disco.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(disco)
	var anel := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.outer_radius = raio
	tor.inner_radius = raio - .05
	tor.rings = 64
	tor.ring_segments = 8
	anel.mesh = tor
	anel.scale = Vector3(1, .12, 1)
	anel.material_override = _material(Color(OURO, .95))
	anel.position.y = ALTURA_DO_CIRCULO + .004
	anel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(anel)


func _material(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = c
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.render_priority = 1
	return m
