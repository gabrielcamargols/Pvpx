extends SceneTree
## Monta a biblioteca de animações do Arqueiro (lebre Mixamo) a partir do Pro Longbow Pack.
## Uso (projeto temporário com os FBX do pack em res://anim/, nomes com "_" no lugar dos espaços):
##   godot --headless --path <temp> -s montar_anims_arqueiro.gd
## Saída: res://arqueiro_anims.res (copiar para assets/arqueiro/). O deslocamento horizontal do quadril
## (root motion) é removido: quem move o lutador é o jogo. Fica a altura do quadril.
const FONTES := {
	"Guarda": "standing_idle_01",
	"Corrida": "standing_run_forward",
	"Saque": "standing_draw_arrow",        # tira a flecha da aljava, encaixa e puxa a corda (Flecha, Chuva)
	"Segura": "standing_aim_overdraw",     # arco esticado e firme (mira)
	"Solta": "standing_aim_recoil",        # soltura e recuo do arco (Flecha, Disparo Triplo, Chuva)
	"Golpe": "standing_melee_punch",       # golpe curto (Adaga)
	"Mergulho": "standing_dive_forward",   # salto com rolamento (Esquiva Longa)
	"Dano": "standing_react_small_from_front",
	"Atordoado": "standing_react_small_from_headshot",
	"Morte": "standing_death_backward_01",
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
		print("%-10s %-38s %.2fs" % [nome, FONTES[nome], an.length])
		n.free()
	ResourceSaver.save(lib, "res://arqueiro_anims.res")
	quit()
