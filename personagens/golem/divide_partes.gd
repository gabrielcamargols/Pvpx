@tool
extends SceneTree
## Ferramenta: divide a malha única do Golem (Golem.fbx) em peças rígidas (uma por segmento do corpo),
## já viradas para -Z, na escala do jogo e com a origem no pivô de cada articulação.
## Rodar: godot --headless --path . --script res://personagens/golem/divide_partes.gd

const ESCALA := 2.5
const PES_Y := -0.535            # y do solo no espaço do modelo
# pivôs no espaço do modelo (x frente, y cima, z lateral)
const PIVOS := {
	"corpo": Vector3(0, -0.03, 0),
	"cabeca": Vector3(0, 0.40, 0),
	"braco_p": Vector3(-0.02, 0.30, 0.27), "braco_n": Vector3(-0.02, 0.30, -0.27),
	"antebraco_p": Vector3(-0.02, 0.14, 0.29), "antebraco_n": Vector3(-0.02, 0.14, -0.29),
	"perna_p": Vector3(0, -0.04, 0.12), "perna_n": Vector3(0, -0.04, -0.12),
}

func _initialize() -> void:
	var n: Node = load("res://personagens/golem/Golem.fbx").instantiate()
	var mi: MeshInstance3D = n.get_child(0)
	var mat: Material = mi.mesh.surface_get_material(0)
	var a := mi.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var nor: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var T: Basis = mi.transform.basis
	# componentes conexas (solda por posição)
	var key := {}
	var map := PackedInt32Array(); map.resize(v.size())
	for i in v.size():
		var k := Vector3i((v[i] * 2000.0).round())
		if not key.has(k): key[k] = key.size()
		map[i] = key[k]
	var par := PackedInt32Array(); par.resize(key.size())
	for i in par.size(): par[i] = i
	var find := func(x: int) -> int:
		while par[x] != x:
			par[x] = par[par[x]]; x = par[x]
		return x
	for t in idx.size() / 3:
		for e in 3:
			var ra: int = find.call(map[idx[t * 3 + e]]); var rb: int = find.call(map[idx[t * 3 + (e + 1) % 3]])
			if ra != rb: par[ra] = rb
	var soma := {}; var cont := {}
	for i in v.size():
		var r: int = find.call(map[i])
		soma[r] = soma.get(r, Vector3.ZERO) + T * v[i]
		cont[r] = cont.get(r, 0) + 1
	var parte_de := {}
	for r in soma:
		parte_de[r] = _classe(soma[r] / cont[r])
	# monta as peças
	var R := Basis(Vector3.UP, deg_to_rad(90.0))   # +X (frente do modelo) -> -Z
	var parts := {}
	for p in PIVOS: parts[p] = {"v": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array(), "i": PackedInt32Array(), "m": {}}
	for t in idx.size() / 3:
		var r: int = find.call(map[idx[t * 3]])
		var pn: String = parte_de[r]
		var P = parts[pn]
		var piv: Vector3 = PIVOS[pn]
		for e in 3:
			var vi := idx[t * 3 + e]
			if not P.m.has(vi):
				P.m[vi] = P.v.size()
				var mp := T * v[vi]
				var w := R * ((mp - piv) * ESCALA)
				P.v.append(w)
				P.n.append(R * (T * nor[vi]))
				P.uv.append(uv[vi])
			P.i.append(P.m[vi])
	DirAccess.make_dir_recursive_absolute("res://personagens/golem/partes")
	for pn in parts:
		var P = parts[pn]
		var arr := []; arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = P.v; arr[Mesh.ARRAY_NORMAL] = P.n; arr[Mesh.ARRAY_TEX_UV] = P.uv; arr[Mesh.ARRAY_INDEX] = P.i
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		am.surface_set_material(0, mat)
		ResourceSaver.save(am, "res://personagens/golem/partes/%s.res" % pn)
		print("%s: %d verts, %d tris" % [pn, P.v.size(), P.i.size() / 3])
	var info := {"pes_y": PES_Y, "escala": ESCALA}
	for pn in PIVOS:
		var pv: Vector3 = PIVOS[pn]
		var w := R * ((pv - Vector3(0, PES_Y, 0)) * ESCALA)
		info[pn] = [w.x, w.y, w.z]
		print("pivo %s mundo=%s" % [pn, w])
	var f := FileAccess.open("res://personagens/golem/partes/pivos.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(info, "\t")); f.close()
	quit()

func _classe(c: Vector3) -> String:
	if c.y >= 0.42: return "cabeca"
	var lado := "p" if c.z > 0 else "n"
	if absf(c.z) > 0.17:
		return ("braco_" if c.y > 0.19 else "antebraco_") + lado
	if c.y < -0.045 and absf(c.z) > 0.075:
		return "perna_" + lado
	return "corpo"
