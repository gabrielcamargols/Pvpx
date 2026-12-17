@tool
extends SceneTree
## Ferramenta: gera res://personagens/saru/saru_malha_limpa.res — a malha do Saru_rig.fbx (Meshy) com os pesos de pele
## corrigidos. O auto-rig espalha peso de ossos distantes (35% dos vértices); a mão direita esticava até 4,3x.
## Aqui cada vértice só mantém ossos a até MAX_SALTOS ligações do osso dominante (pior esticamento medido: 1,8x).
## Rodar: godot --headless --path . --script res://personagens/saru/gera_malha_limpa.gd
## O Saru_rig.fbx tem 52 ossos: os 22 do Meshy mais 30 dos dedos, gerados no Blender por
## personagens/saru/blender/reconstroi_maos.py, que também refaz as mãos (rodar de novo este script
## depois de reexportar o FBX).

const MAX_SALTOS := 3

func _initialize() -> void:
	var n: Node = load("res://personagens/saru/Saru_rig.fbx").instantiate()
	root.add_child(n)
	var sk: Skeleton3D = n.find_children("*", "Skeleton3D", true, false)[0]
	var mi: MeshInstance3D = n.find_children("*", "MeshInstance3D", true, false)[0]
	var hops := LimpaPesosGolem.saltos(sk)
	var mapa: Array[int] = []
	for b in mi.skin.get_bind_count():
		mapa.append(sk.find_bone(mi.skin.get_bind_name(b)))
	var novo := ArrayMesh.new()
	for s in mi.mesh.get_surface_count():
		var arr: Array = mi.mesh.surface_get_arrays(s)
		var V: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		arr[Mesh.ARRAY_WEIGHTS] = LimpaPesosGolem.pesos_limpos(V.size(), arr[Mesh.ARRAY_BONES], arr[Mesh.ARRAY_WEIGHTS], mapa, hops, MAX_SALTOS)
		arr[Mesh.ARRAY_COLOR] = fator_contorno(sk, mi.skin, V.size(), arr[Mesh.ARRAY_BONES], arr[Mesh.ARRAY_WEIGHTS])
		novo.add_surface_from_arrays(mi.mesh.surface_get_primitive_type(s), arr)
		novo.surface_set_material(s, mi.mesh.surface_get_material(s))
	ResourceSaver.save(novo, "res://personagens/saru/saru_malha_limpa.res")
	print("salvo saru_malha_limpa.res")
	quit()


## Cor do vértice (alfa) = fator da largura do contorno: o casco invertido de 2 cm atravessava os dedos vizinhos
## (marcas pretas entre os dedos); nos dedos ele fica fino e na palma, médio. O resto do corpo fica igual (1).
static func fator_contorno(sk: Skeleton3D, skin: Skin, n: int, ossos: PackedInt32Array, pesos: PackedFloat32Array) -> PackedColorArray:
	var cores := PackedColorArray()
	cores.resize(n)
	var k := ossos.size() / n
	for v in n:
		var f := 0.0
		for j in k:
			var w := pesos[v * k + j]
			if w <= 0.0:
				continue
			var nome := skin.get_bind_name(ossos[v * k + j])
			var fo := 1.0
			if nome.ends_with("Hand"):
				fo = 0.55
			elif nome.contains("Hand"):
				fo = 0.22                 # falanges e polegar
			f += w * fo
		cores[v] = Color(1, 1, 1, clampf(f, 0.0, 1.0))
	return cores
