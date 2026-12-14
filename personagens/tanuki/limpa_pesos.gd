class_name LimpaPesosTanuki
extends RefCounted
## O auto-rig do modelo novo deixa peso de ossos dos braços/dedos em vértices das coxas e panturrilhas (e vice-versa).
## Quando o braço mexe, esses vértices esticam e aparecem "hastes" na malha. Aqui um vértice só aceita influência de ossos a
## até MAX_SALTOS ligações do seu osso dominante; o resto é zerado e os pesos renormalizados.

const MAX_SALTOS := 2   # só ossos a até 2 ligações do osso dominante do vértice podem influenciá-lo
## Patas coladas na calça/quadril no modelo: triângulos que ligam mão/antebraço a quadril/coxa esticam quando o braço mexe e são removidos.
const GRUPO_BRACO := ["Bone_014", "Bone_013", "Bone_012", "Bone_018", "Bone_017", "Bone_016"]
const GRUPO_CORPO := ["Bone_000", "Bone_002", "Bone_003", "Bone_004", "Bone_005", "Bone_006", "Bone_007", "Bone_008", "Bone_009", "Bone_010", "Bone_011"]
static var _cache := {}

static func limpar(mi: MeshInstance3D, sk: Skeleton3D) -> void:
	var chave := mi.mesh
	if _cache.has(chave):
		mi.mesh = _cache[chave]
		return
	var novo := ArrayMesh.new()
	var rest_g: Array[Vector3] = []
	for i in sk.get_bone_count():
		var tr := sk.get_bone_rest(i)
		var p := sk.get_bone_parent(i)
		while p >= 0:
			tr = sk.get_bone_rest(p) * tr
			p = sk.get_bone_parent(p)
		rest_g.append(tr.origin)
	var n := sk.get_bone_count()
	var hops: Array = []
	for i in n:
		var linha: Array[int] = []
		linha.resize(n)
		linha.fill(99)
		linha[i] = 0
		var fila: Array[int] = [i]
		while not fila.is_empty():
			var u: int = fila.pop_front()
			var viz: Array[int] = []
			viz.append_array(sk.get_bone_children(u))
			if sk.get_bone_parent(u) >= 0:
				viz.append(sk.get_bone_parent(u))
			for w2 in viz:
				if linha[w2] == 99:
					linha[w2] = linha[u] + 1
					fila.append(w2)
		hops.append(linha)
	var nomes_skin: Array[int] = []
	for b in mi.skin.get_bind_count():
		nomes_skin.append(sk.find_bone(mi.skin.get_bind_name(b)))
	for s in mi.mesh.get_surface_count():
		var arr: Array = mi.mesh.surface_get_arrays(s)
		var V: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var B: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var W: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var por_vert := B.size() / maxi(V.size(), 1)
		for v in V.size():
			var dom := 0
			var wd := -1.0
			for k in por_vert:
				if W[v * por_vert + k] > wd:
					wd = W[v * por_vert + k]
					dom = nomes_skin[B[v * por_vert + k]]
			var soma := 0.0
			for k in por_vert:
				var w := W[v * por_vert + k]
				if w <= 0.0:
					continue
				if hops[dom][nomes_skin[B[v * por_vert + k]]] > MAX_SALTOS:
					W[v * por_vert + k] = 0.0
				else:
					soma += w
			for k in por_vert:
				W[v * por_vert + k] /= maxf(soma, 1e-9)
		arr[Mesh.ARRAY_WEIGHTS] = W
		var braco := PackedByteArray(); braco.resize(V.size())
		var corpo := PackedByteArray(); corpo.resize(V.size())
		for v in V.size():
			var dom2 := 0
			var wd2 := -1.0
			for k in por_vert:
				if W[v * por_vert + k] > wd2:
					wd2 = W[v * por_vert + k]
					dom2 = nomes_skin[B[v * por_vert + k]]
			var nome := sk.get_bone_name(dom2)
			var num := nome.substr(5).to_int()
			braco[v] = 1 if (nome in GRUPO_BRACO or (num >= 22 and num <= 45)) else 0
			corpo[v] = 1 if nome in GRUPO_CORPO else 0
		if arr[Mesh.ARRAY_INDEX] != null:
			var I: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			var J := PackedInt32Array()
			for t in range(0, I.size(), 3):
				var tb := braco[I[t]] + braco[I[t + 1]] + braco[I[t + 2]]
				var tc := corpo[I[t]] + corpo[I[t + 1]] + corpo[I[t + 2]]
				if tb > 0 and tc > 0:
					continue
				J.append(I[t]); J.append(I[t + 1]); J.append(I[t + 2])
			arr[Mesh.ARRAY_INDEX] = J
		var fmt: int = Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if por_vert == 8 else 0
		novo.add_surface_from_arrays(mi.mesh.surface_get_primitive_type(s), arr, [], {}, fmt)
		novo.surface_set_material(s, mi.mesh.surface_get_material(s))
	_cache[chave] = novo
	mi.mesh = novo

