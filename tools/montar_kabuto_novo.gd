extends SceneTree
## Monta assets/kabuto/kabuto_novo.res: a malha do Kabuto novo (personagens/kabuto/Kabuto_novo.fbx, sem rig) alinhada ao
## esqueleto do Kabuto antigo (assets/kabuto/kabuto.glb) e com pesos de pele copiados da malha antiga (vértice mais próximo,
## ver tools/kabuto_pesos.py). Lê os binários de /tmp/kb (vértices, normais, UVs, índices, ossos e pesos já alinhados).
##   godot --headless --path . --script res://tools/montar_kabuto_novo.gd

func _ler(nome: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes("/tmp/kb/" + nome)


func _initialize() -> void:
	var v := _ler("al_v.bin").to_vector3_array()
	var n := _ler("al_n.bin").to_vector3_array()
	var uv := _ler("new_uv.bin").to_vector2_array()
	var idx := _ler("new_i.bin").to_int32_array()
	var bones := _ler("al_b.bin").to_int32_array()
	var pesos := _ler("al_w.bin").to_float32_array()
	var m: Node = load("res://personagens/kabuto/Kabuto_novo.fbx").instantiate()
	var mi: MeshInstance3D = m.find_children("*", "MeshInstance3D", true, false)[0]
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://assets/kabuto/kabuto_novo.png")
	mat.roughness = 1.0
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = idx
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = pesos
	var malha := ArrayMesh.new()
	malha.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	malha.surface_set_material(0, mat)
	ResourceSaver.save(malha, "res://assets/kabuto/kabuto_novo.res")
	print("OK verts=", v.size(), " idx=", idx.size(), " mat=", mat)
	quit()
