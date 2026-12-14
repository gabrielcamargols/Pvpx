extends SceneTree
func _initialize():
	var m = load("res://personagens/kabuto/Kabuto_novo.fbx").instantiate(); root.add_child(m)
	var mi: MeshInstance3D = m.find_children("*", "MeshInstance3D", true, false)[0]
	var gt := Transform3D.IDENTITY
	var nd: Node = mi
	while nd != m:
		gt = (nd as Node3D).transform * gt
		nd = nd.get_parent()
	gt = m.transform * gt
	print("new T ", gt)
	var arr: Array = mi.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nv := PackedVector3Array(); nv.resize(v.size())
	var nn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var nrm := PackedVector3Array(); nrm.resize(v.size())
	var mn := Vector3(1e9,1e9,1e9); var mx := -mn
	for i in v.size():
		nv[i] = gt * v[i]; nrm[i] = (gt.basis * nn[i]).normalized()
		mn = mn.min(nv[i]); mx = mx.max(nv[i])
	print("new bbox ", mn, mx)
	var f := FileAccess.open("/tmp/kb/new_v.bin", FileAccess.WRITE); f.store_buffer(nv.to_byte_array()); f.close()
	f = FileAccess.open("/tmp/kb/new_n.bin", FileAccess.WRITE); f.store_buffer(nrm.to_byte_array()); f.close()
	f = FileAccess.open("/tmp/kb/new_uv.bin", FileAccess.WRITE); f.store_buffer((arr[Mesh.ARRAY_TEX_UV] as PackedVector2Array).to_byte_array()); f.close()
	f = FileAccess.open("/tmp/kb/new_i.bin", FileAccess.WRITE); f.store_buffer((arr[Mesh.ARRAY_INDEX] as PackedInt32Array).to_byte_array()); f.close()
	var o = load("res://assets/kabuto/kabuto.glb").instantiate(); root.add_child(o)
	var k := 0
	for mo in o.find_children("*", "MeshInstance3D", true, false):
		var a2: Array = mo.mesh.surface_get_arrays(0)
		var f1 := FileAccess.open("/tmp/kb/old%d_v.bin" % k, FileAccess.WRITE); f1.store_buffer((a2[Mesh.ARRAY_VERTEX] as PackedVector3Array).to_byte_array()); f1.close()
		f1 = FileAccess.open("/tmp/kb/old%d_b.bin" % k, FileAccess.WRITE); f1.store_buffer((a2[Mesh.ARRAY_BONES] as PackedInt32Array).to_byte_array() if a2[Mesh.ARRAY_BONES] is PackedInt32Array else (a2[Mesh.ARRAY_BONES] as PackedFloat32Array).to_byte_array()); f1.close()
		f1 = FileAccess.open("/tmp/kb/old%d_w.bin" % k, FileAccess.WRITE); f1.store_buffer((a2[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array).to_byte_array()); f1.close()
		print("old ", k, mo.name, " bones type ", typeof(a2[Mesh.ARRAY_BONES]), " n=", (a2[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
		k += 1
	var ap: AnimationPlayer = o.find_children("*","AnimationPlayer",true,false)[0]
	for n in ap.get_animation_list():
		var a = ap.get_animation(n); var cnt := {}
		for i in a.get_track_count(): cnt[a.track_get_type(i)] = cnt.get(a.track_get_type(i), 0) + 1
		print(n, " len=", a.length, " tracks=", cnt)
	quit()
