extends SceneTree
## Monta a biblioteca de animações da Pantera (guerreiro Mixamo) a partir do Great Sword Pack.
## Uso (num projeto temporário com os FBX do pack em res://anim/ e o personagem importado):
##   godot --headless --path <temp> -s montar_anims_pantera.gd
## Saída: res://guerreiro_anims.res (copiar para assets/pantera/).
## Cada clipe do jogo vem de um FBX do pack; o deslocamento horizontal do quadril (root motion) é
## removido, porque o jogo move o lutador. Fica só a altura do quadril.
const FONTES := {
	"Guarda": "great sword idle",
	"Corrida": "great sword run",
	"Espada": "great sword slash",
	"Cabo": "great sword kick",
	"Investida": "great sword slide attack",
	"Esquiva_Esq": "great sword strafe (3)",
	"Esquiva_Dir": "great sword strafe (4)",
	"Carga": "great sword power up",
	"Giro": "great sword high spin attack",
	"Dano": "great sword impact",
	"Atordoado": "great sword impact (3)",
	"Morte": "two handed sword death",
}

func _init() -> void:
	var lib := AnimationLibrary.new()
	for nome in FONTES:
		var n: Node = load("res://anim/%s.fbx" % FONTES[nome]).instantiate()
		var ap: AnimationPlayer = n.find_children("*", "AnimationPlayer", true, false)[0]
		var an: Animation = ap.get_animation(ap.get_animation_list()[0]).duplicate()
		var hip := an.find_track(NodePath("SmartRigArmature/Skeleton3D:mixamorig_Hips"), Animation.TYPE_POSITION_3D)
		if hip >= 0:
			var p0: Vector3 = an.track_get_key_value(hip, 0)
			for k in an.track_get_key_count(hip):
				var v: Vector3 = an.track_get_key_value(hip, k)
				an.track_set_key_value(hip, k, Vector3(p0.x, v.y, p0.z))
		an.loop_mode = Animation.LOOP_NONE
		lib.add_animation(nome, an)
		print("%-12s %-32s %.2fs" % [nome, FONTES[nome], an.length])
		n.free()
	ResourceSaver.save(lib, "res://guerreiro_anims.res")
	quit()
