@tool
extends SceneTree
## Ferramenta: gera res://personagens/golem/golem_malha_limpa.res (a malha do Golem_rig.fbx com os pesos de pele
## corrigidos por LimpaPesosGolem). Rodar: godot --headless --path . --script res://personagens/golem/gera_malha_limpa.gd

func _initialize() -> void:
	var n: Node = load("res://personagens/golem/Golem_rig.fbx").instantiate()
	root.add_child(n)
	var sk: Skeleton3D = n.find_children("*", "Skeleton3D", true, false)[0]
	var mi: MeshInstance3D = n.find_children("*", "MeshInstance3D", true, false)[0]
	LimpaPesosGolem.limpar(mi, sk)
	ResourceSaver.save(mi.mesh, "res://personagens/golem/golem_malha_limpa.res")
	print("salvo: ", mi.mesh.get_surface_count(), " superfície(s)")
	quit()
