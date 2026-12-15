class_name Retratos
extends Node
## Retratos dos lutadores (HUD, seleção) renderizados a partir dos próprios modelos do jogo,
## num SubViewport com mundo próprio. Renderiza uma vez e guarda a textura.
## Trocou o modelo de um personagem? O retrato acompanha sozinho.

const ENQUADRE := {
	"tanuki": [.98, 1.22, 33.0],
	# [altura do ponto de foco, distância da câmera, campo de visão]
	"pantera": [1.42, 1.25, 30.0],
	"golem": [1.95, 3.3, 34.0],
	"arqueiro": [1.42, 1.45, 34.0],
	"kabuto": [1.78, 2.9, 34.0],
	"saru": [1.36, 1.35, 32.0],
}

static var _inst: Retratos
var _texturas := {}


static func instancia() -> Retratos:
	return _inst


func _enter_tree() -> void:
	_inst = self


static func textura(kit_id: String) -> Texture2D:
	if _inst == null:
		return null
	return _inst._obter(kit_id)


func _obter(kit_id: String) -> Texture2D:
	if _texturas.has(kit_id):
		return _texturas[kit_id]
	var vp := SubViewport.new()
	vp.size = Vector2i(256, 256)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = Viewport.MSAA_2X
	add_child(vp)
	var raiz := Node3D.new()
	vp.add_child(raiz)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("d8d2e6")
	e.ambient_light_energy = 0.6
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.environment = e
	raiz.add_child(env)
	var luz := DirectionalLight3D.new()
	luz.rotation_degrees = Vector3(-35, 25, 0)
	luz.light_energy = 1.1
	raiz.add_child(luz)
	var kit: Kit = Jogo.kit(kit_id)
	if kit and kit.visual:
		var v: Node3D = kit.visual.instantiate()
		raiz.add_child(v)
		v.rotation_degrees.y = 180.0 - 18.0      # de frente, levemente de lado
	var cam := Camera3D.new()
	var enq: Array = ENQUADRE.get(kit_id, [1.4, 1.4, 32.0])
	cam.fov = enq[2]
	raiz.add_child(cam)
	cam.position = Vector3(0, enq[0] + 0.05, enq[1])
	cam.look_at(Vector3(0, enq[0], 0), Vector3.UP)
	cam.current = true
	var tex := vp.get_texture()
	_texturas[kit_id] = tex
	# depois de alguns quadros o retrato está pronto: congela para não gastar GPU
	get_tree().create_timer(0.6).timeout.connect(func(): vp.render_target_update_mode = SubViewport.UPDATE_DISABLED)
	return tex
