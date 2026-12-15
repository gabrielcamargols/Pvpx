class_name LimpaPesosGolem
extends RefCounted
## O auto-rig do Golem (Meshy) espalha peso de ossos distantes em vértices (ex.: polegar na perna, espinha no braço):
## quando o braço mexe, esses vértices esticam e saem "hastes" da malha. Como o golem é de pedra, um vértice só aceita
## influência de ossos a até MAX_SALTOS ligações do seu osso dominante; o resto é zerado e os pesos renormalizados.

const MAX_SALTOS := 2
static var _cache := {}


static func saltos(sk: Skeleton3D) -> Array:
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
	return hops


## Devolve os pesos limpos (mesmo formato de ARRAY_WEIGHTS).
static func pesos_limpos(nverts: int, B: PackedInt32Array, W: PackedFloat32Array, osso_do_bind: Array[int], hops: Array, max_saltos: int) -> PackedFloat32Array:
	var out := W.duplicate()
	var por := B.size() / maxi(nverts, 1)
	for v in nverts:
		var dom := 0
		var wd := -1.0
		for k in por:
			if out[v * por + k] > wd:
				wd = out[v * por + k]
				dom = osso_do_bind[B[v * por + k]]
		var soma := 0.0
		for k in por:
			var w := out[v * por + k]
			if w <= 0.0:
				continue
			if hops[dom][osso_do_bind[B[v * por + k]]] > max_saltos:
				out[v * por + k] = 0.0
			else:
				soma += w
		for k in por:
			out[v * por + k] /= maxf(soma, 1e-9)
	return out


## Recalcula os pesos pela geometria: cada vértice segue o osso cujo segmento (osso -> filho) está mais perto no
## pose de repouso; só ossos vizinhos (a 1 ligação) e quase tão perto quanto o dominante entram, com mistura suave.
static func pesos_por_distancia(V: PackedVector3Array, binds: Array[Transform3D], osso_do_bind: Array[int], sk: Skeleton3D, hops: Array, tau: float, margem: float) -> Array:
	var nb := binds.size()
	var ini: Array[Vector3] = []
	var fim: Array[Vector3] = []
	for b in nb:
		var o := (binds[b].inverse() as Transform3D).origin
		ini.append(o)
	var segs: Array = []
	for b in nb:
		var lista: Array = []
		var oss := osso_do_bind[b]
		for c in sk.get_bone_children(oss):
			var cb := osso_do_bind.find(c)
			if cb >= 0:
				lista.append([ini[b], ini[cb]])
		if lista.is_empty():
			var pb := osso_do_bind.find(sk.get_bone_parent(oss))
			var dir := Vector3.UP * 0.05
			if pb >= 0:
				dir = (ini[b] - ini[pb]).normalized() * 0.06
			lista.append([ini[b], ini[b] + dir])
		segs.append(lista)
	var B := PackedInt32Array(); B.resize(V.size() * 4)
	var W := PackedFloat32Array(); W.resize(V.size() * 4)
	for v in V.size():
		var d: Array[float] = []
		var dm := 1e9
		var dom := 0
		for b in nb:
			var best := 1e9
			for sg in segs[b]:
				var a: Vector3 = sg[0]
				var ab: Vector3 = sg[1] - a
				var t := clampf((V[v] - a).dot(ab) / maxf(ab.length_squared(), 1e-9), 0.0, 1.0)
				best = minf(best, V[v].distance_to(a + ab * t))
			d.append(best)
			if best < dm:
				dm = best
				dom = b
		var cand: Array = []
		for b in nb:
			if hops[osso_do_bind[dom]][osso_do_bind[b]] <= 1 and d[b] - dm < margem:
				cand.append([exp(-(d[b] - dm) / tau), b])
		cand.sort_custom(func(x, y): return x[0] > y[0])
		cand = cand.slice(0, 4)
		var soma := 0.0
		for c in cand: soma += c[0]
		for k in 4:
			if k < cand.size():
				B[v * 4 + k] = cand[k][1]
				W[v * 4 + k] = cand[k][0] / soma
			else:
				B[v * 4 + k] = 0
				W[v * 4 + k] = 0.0
	return [B, W]


## Mantém os pesos originais, mas zera a influência de ossos que estão bem mais longe do vértice (no repouso) do que
## o osso mais próximo (margem em metros), e renormaliza.
static func pesos_filtrados(V: PackedVector3Array, B: PackedInt32Array, W: PackedFloat32Array, binds: Array[Transform3D], osso_do_bind: Array[int], sk: Skeleton3D, margem: float) -> PackedFloat32Array:
	var nb := binds.size()
	var ini: Array[Vector3] = []
	for b in nb:
		ini.append((binds[b].inverse() as Transform3D).origin)
	var segs: Array = []
	for b in nb:
		var lista: Array = []
		var oss := osso_do_bind[b]
		for c in sk.get_bone_children(oss):
			var cb := osso_do_bind.find(c)
			if cb >= 0:
				lista.append([ini[b], ini[cb]])
		if lista.is_empty():
			var pb := osso_do_bind.find(sk.get_bone_parent(oss))
			var dir := Vector3.UP * 0.05
			if pb >= 0:
				dir = (ini[b] - ini[pb]).normalized() * 0.06
			lista.append([ini[b], ini[b] + dir])
		segs.append(lista)
	var por := B.size() / maxi(V.size(), 1)
	var out := W.duplicate()
	for v in V.size():
		var d := {}
		var dm := 1e9
		for k in por:
			var b := B[v * por + k]
			if W[v * por + k] <= 0.0 or d.has(b):
				continue
			var best := 1e9
			for sg in segs[b]:
				var a: Vector3 = sg[0]
				var ab: Vector3 = sg[1] - a
				var t := clampf((V[v] - a).dot(ab) / maxf(ab.length_squared(), 1e-9), 0.0, 1.0)
				best = minf(best, V[v].distance_to(a + ab * t))
			d[b] = best
			dm = minf(dm, best)
		var soma := 0.0
		for k in por:
			var w := out[v * por + k]
			if w > 0.0 and d[B[v * por + k]] - dm > margem:
				out[v * por + k] = 0.0
			else:
				soma += w
		for k in por:
			out[v * por + k] /= maxf(soma, 1e-9)
	return out


## Vértices cujo osso dominante está longe (em ligações do esqueleto) do osso dominante da maioria dos vizinhos
## na malha (ex.: vértice da coxa ligado ao polegar) passam a seguir o osso dominante dos vizinhos.
static func corrigir_isolados(nverts: int, I: PackedInt32Array, B: PackedInt32Array, W: PackedFloat32Array, osso_do_bind: Array[int], hops: Array, max_saltos: int, passes: int) -> Array:
	var por := B.size() / maxi(nverts, 1)
	var B2 := B.duplicate()
	var W2 := W.duplicate()
	# vizinhos por posição soldada (as costuras de UV duplicam vértices)
	var viz: Array = []
	viz.resize(nverts)
	for i in nverts:
		viz[i] = []
	for t in I.size() / 3:
		for e in 3:
			var a := I[t * 3 + e]
			var c := I[t * 3 + (e + 1) % 3]
			viz[a].append(c)
			viz[c].append(a)
	for _p in passes:
		var dom: Array[int] = []
		dom.resize(nverts)
		for v in nverts:
			var wd := -1.0
			for k in por:
				if W2[v * por + k] > wd:
					wd = W2[v * por + k]
					dom[v] = osso_do_bind[B2[v * por + k]]
		var mudou := 0
		for v in nverts:
			var longe := 0
			var cont := {}
			for u in viz[v]:
				if hops[dom[v]][dom[u]] > max_saltos:
					longe += 1
				cont[dom[u]] = cont.get(dom[u], 0) + 1
			if viz[v].size() > 0 and longe * 2 > viz[v].size():
				var melhor := dom[v]
				var nm := -1
				for o in cont:
					if hops[dom[v]][o] > max_saltos and cont[o] > nm:
						nm = cont[o]
						melhor = o
				var bi := osso_do_bind.find(melhor)
				for k in por:
					B2[v * por + k] = bi if k == 0 else 0
					W2[v * por + k] = 1.0 if k == 0 else 0.0
				mudou += 1
		if mudou == 0:
			break
	return [B2, W2]


static func limpar(mi: MeshInstance3D, sk: Skeleton3D) -> void:
	var chave := mi.mesh
	if _cache.has(chave):
		mi.mesh = _cache[chave]
		return
	var novo := ArrayMesh.new()
	var hops := saltos(sk)
	var nomes_skin: Array[int] = []
	for b in mi.skin.get_bind_count():
		nomes_skin.append(sk.find_bone(mi.skin.get_bind_name(b)))
	for s in mi.mesh.get_surface_count():
		var arr: Array = mi.mesh.surface_get_arrays(s)
		var V: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var por := (arr[Mesh.ARRAY_BONES] as PackedInt32Array).size() / maxi(V.size(), 1)
		var r := corrigir_isolados(V.size(), arr[Mesh.ARRAY_INDEX], arr[Mesh.ARRAY_BONES], arr[Mesh.ARRAY_WEIGHTS], nomes_skin, hops, MAX_SALTOS, 6)
		arr[Mesh.ARRAY_BONES] = r[0]
		arr[Mesh.ARRAY_WEIGHTS] = pesos_limpos(V.size(), r[0], r[1], nomes_skin, hops, MAX_SALTOS)
		var fmt: int = Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if por == 8 else 0
		novo.add_surface_from_arrays(mi.mesh.surface_get_primitive_type(s), arr, [], {}, fmt)
		novo.surface_set_material(s, mi.mesh.surface_get_material(s))
	_cache[chave] = novo
	mi.mesh = novo
