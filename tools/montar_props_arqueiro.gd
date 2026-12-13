## Converte os FBX dos adereços do arqueiro (Meshy) em malhas compactas (.res) já na escala real em metros.
## Uso: projeto temporário com flecha.fbx, aljava.fbx, arco.fbx e adaga.fbx → godot --headless -s montar_props_arqueiro.gd
extends SceneTree
func _init():
	for nome in ["flecha","aljava","arco","adaga"]:
		var n: Node = load("res://%s.fbx" % nome).instantiate()
		root.add_child(n)
		await process_frame
		var mis := n.find_children("*","MeshInstance3D",true,false)
		var mi: MeshInstance3D = mis[0]
		var xf: Transform3D = mi.global_transform
		var arr := mi.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nor: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var mn := Vector3(1e9,1e9,1e9); var mx := -mn
		for i in v.size():
			v[i] = xf * v[i]
			nor[i] = (xf.basis * nor[i]).normalized()
			mn = mn.min(v[i]); mx = mx.max(v[i])
		arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_NORMAL] = nor
		for k in [Mesh.ARRAY_TANGENT, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]: arr[k] = null
		var out := ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		ResourceSaver.save(out, "res://%s_malha.res" % nome)
		print("%s meshes=%d xf_scale=%s min=%s max=%s size=%s verts=%d" % [nome, mis.size(), xf.basis.get_scale(), mn, mx, mx-mn, v.size()])
		# perfil de largura ao longo do eixo mais longo
		var sz := mx-mn; var ax := 0
		if sz.y>sz[ax]: ax=1
		if sz.z>sz[ax]: ax=2
		var nb := 10; var w := []
		for b in nb: w.append(0.0)
		for p in v:
			var t := clampf((p[ax]-mn[ax])/sz[ax]*nb, 0, nb-0.001)
			var perp := Vector2(p[(ax+1)%3]-(mn[(ax+1)%3]+mx[(ax+1)%3])*0.5, p[(ax+2)%3]-(mn[(ax+2)%3]+mx[(ax+2)%3])*0.5).length()
			w[int(t)] = maxf(w[int(t)], perp)
		var s := ""
		for b in nb: s += "%.3f " % w[b]
		print("   eixo longo=", "XYZ"[ax], " raio por décimo: ", s)
		n.queue_free()
	quit()
