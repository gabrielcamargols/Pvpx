extends SceneTree
## Grava em /tmp/kb: skin_names.txt (nomes do Skin da malha antiga, na ordem dos índices de osso) e skel.txt
## (osso, pai, posição global de repouso) para tools/kabuto_pesos.py.
func _initialize() -> void:
	var o = load("res://assets/kabuto/kabuto.glb").instantiate()
	root.add_child(o)
	var mi: MeshInstance3D = o.find_children("Corpo e quitina", "MeshInstance3D", true, false)[0]
	var out := []
	for i in mi.skin.get_bind_count():
		out.append(str(mi.skin.get_bind_name(i)))
	var f := FileAccess.open("/tmp/kb/skin_names.txt", FileAccess.WRITE)
	f.store_string("\n".join(out))
	f.close()
	var e: Skeleton3D = o.find_children("*", "Skeleton3D", true, false)[0]
	var linhas := []
	for b in e.get_bone_count():
		var t := e.get_bone_rest(b)
		var p := e.get_bone_parent(b)
		while p >= 0:
			t = e.get_bone_rest(p) * t
			p = e.get_bone_parent(p)
		linhas.append("%s %s %f %f %f" % [e.get_bone_name(b), e.get_bone_name(e.get_bone_parent(b)) if e.get_bone_parent(b) >= 0 else "-", t.origin.x, t.origin.y, t.origin.z])
	f = FileAccess.open("/tmp/kb/skel.txt", FileAccess.WRITE)
	f.store_string("\n".join(linhas))
	f.close()
	quit()
