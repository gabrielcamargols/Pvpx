class_name FundoMenu
extends Node3D
## Fundo 3D do menu: a arena e os três personagens (modelos do jogo), enquadrados à direita.
## A metade esquerda fica para o logo e os botões. O enquadramento se ajusta à proporção da tela.

var camera: Camera3D
var _lutadores: Array[Lutador] = []
var _t := 0.0

# posições na arena, de frente para a câmera (que olha para +X a partir do centro-oeste)
# centro aberto da arena; ao fundo, a entrada leste (estandarte amarelo), o muro e as árvores
const POSES := {
	"pantera": [Vector3(-0.2, 0.05, -0.2), 0.0],
	"golem": [Vector3(3.0, 0.05, 1.0), 0.0],
	"arqueiro": [Vector3(0.9, 0.05, 2.3), 0.0],
}


func _ready() -> void:
	var arena := Arena.new()
	add_child(arena)
	for id in ["golem", "pantera", "arqueiro"]:
		var l := Lutador.new()
		l.configurar(Jogo.kit(id), 0, null)
		add_child(l)
		var pose: Array = POSES[id]
		l.global_position = pose[0]
		_lutadores.append(l)
	camera = Camera3D.new()
	camera.fov = 42.0
	add_child(camera)
	camera.current = true
	get_viewport().size_changed.connect(_enquadrar)
	_enquadrar()


func _enquadrar() -> void:
	# câmera baixa, olhando o grupo; h_offset empurra o grupo para a direita da tela
	var alvo := Vector3(1.2, 1.35, 1.0)
	camera.position = Vector3(-6.4, 1.55, 1.6)
	camera.look_at(alvo, Vector3.UP)
	for l in _lutadores:
		var d := camera.global_position - l.global_position
		l.yaw = atan2(-d.x, -d.z)            # todos olham para a câmera
		l.rotation.y = l.yaw
	var tam := get_viewport().get_visible_rect().size
	var aspecto := tam.x / maxf(1.0, tam.y)
	# telas mais estreitas: menos deslocamento e um pouco mais de campo, para caber o grupo
	camera.h_offset = -clampf((aspecto - 1.0) * 2.3, 0.6, 2.1)
	camera.fov = clampf(42.0 + (1.78 - aspecto) * 14.0, 40.0, 56.0)


func _process(dt: float) -> void:
	_t += dt
	# respiração leve: os modelos usam a animação de guarda parada
	for i in _lutadores.size():
		_lutadores[i].velocidade_vis = 0.0
