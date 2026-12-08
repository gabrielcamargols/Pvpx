class_name Estilo
extends RefCounted
## Estilo visual: low poly facetado, cores chapadas, cel shading e contorno.
## Usado pelos modelos provisórios e pela arena.

enum Contorno { NENHUM, NORMAL, RADIAL, CAIXA, CILINDRO }

const COR_CONTORNO := Color(0.09, 0.07, 0.12)
static var _mats := {}
static var _contornos := {}
static var _shader_contorno: Shader


static func material(cor: Color, contorno := Contorno.NENHUM, largura := 0.025, emissao := 0.0) -> StandardMaterial3D:
	var chave := "%s|%d|%.3f|%.2f" % [cor.to_html(), contorno, largura, emissao]
	if _mats.has(chave):
		return _mats[chave]
	var m := StandardMaterial3D.new()
	m.albedo_color = cor
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.roughness = 1.0
	if emissao > 0.0:
		m.emission_enabled = true
		m.emission = cor
		m.emission_energy_multiplier = emissao
	if contorno != Contorno.NENHUM:
		m.next_pass = material_contorno(contorno, largura)
	_mats[chave] = m
	return m


static func material_contorno(modo: int, largura: float) -> ShaderMaterial:
	var chave := "%d|%.3f" % [modo, largura]
	if _contornos.has(chave):
		return _contornos[chave]
	if _shader_contorno == null:
		_shader_contorno = Shader.new()
		_shader_contorno.code = """
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque, shadows_disabled;
uniform float largura = 0.025;
uniform int modo = 1;
uniform vec4 cor : source_color = vec4(0.09, 0.07, 0.12, 1.0);
void vertex() {
	vec3 d = NORMAL;
	if (modo == 2) { d = normalize(VERTEX + vec3(0.0001)); }
	else if (modo == 3) { d = sign(VERTEX); }
	else if (modo == 4) { d = vec3(normalize(VERTEX.xz + vec2(0.0001)).x, sign(VERTEX.y), normalize(VERTEX.xz + vec2(0.0001)).y); }
	VERTEX += d * largura;
}
void fragment() { ALBEDO = cor.rgb; }
"""
	var sm := ShaderMaterial.new()
	sm.shader = _shader_contorno
	sm.set_shader_parameter("largura", largura)
	sm.set_shader_parameter("modo", modo)
	sm.set_shader_parameter("cor", COR_CONTORNO)
	_contornos[chave] = sm
	return sm


## Converte uma malha (convexa, centrada) em triângulos com normais por face → facetas visíveis.
## jitter > 0 deforma os vértices (pedras, copas de árvore), de forma determinística.
static func facetar(m: Mesh, jitter := 0.0, semente := 0) -> ArrayMesh:
	var arr := m.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx := PackedInt32Array()
	if arr[Mesh.ARRAY_INDEX] != null:
		idx = arr[Mesh.ARRAY_INDEX]
	if idx.is_empty():
		idx.resize(v.size())
		for i in v.size():
			idx[i] = i
	if jitter > 0.0:
		for i in v.size():
			var p := v[i]
			var h := hash(Vector3i(roundi(p.x * 1000), roundi(p.y * 1000), roundi(p.z * 1000)) + Vector3i(semente, 0, 0))
			var r := Vector3(float(h & 255), float((h >> 8) & 255), float((h >> 16) & 255)) / 255.0 - Vector3(0.5, 0.5, 0.5)
			v[i] = p + r * jitter
	var centro := Vector3.ZERO
	for p in v:
		centro += p
	centro /= max(1, v.size())
	var nv := PackedVector3Array()
	var nn := PackedVector3Array()
	nv.resize(idx.size())
	nn.resize(idx.size())
	for i in range(0, idx.size(), 3):
		var a := v[idx[i]]
		var b := v[idx[i + 1]]
		var c := v[idx[i + 2]]
		var n := (c - a).cross(b - a)
		if n.length_squared() < 1e-12:
			n = Vector3.UP
		n = n.normalized()
		if n.dot((a + b + c) / 3.0 - centro) < 0.0:
			n = -n
		nv[i] = a; nv[i + 1] = b; nv[i + 2] = c
		nn[i] = n; nn[i + 1] = n; nn[i + 2] = n
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = nv
	out[Mesh.ARRAY_NORMAL] = nn
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	return am


## Cria uma peça facetada já com material. Retorna o MeshInstance3D.
static func peca(pai: Node3D, malha: PrimitiveMesh, cor: Color, pos := Vector3.ZERO, rot := Vector3.ZERO,
		contorno := Contorno.NENHUM, largura := 0.025, jitter := 0.0, nome := "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = facetar(malha, jitter, hash(pos))
	mi.material_override = material(cor, contorno, largura)
	mi.position = pos
	mi.rotation_degrees = rot
	if nome != "":
		mi.name = nome
	pai.add_child(mi)
	return mi


static func caixa(x: float, y: float, z: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(x, y, z)
	return b


static func cilindro(r_topo: float, r_base: float, h: float, lados := 6) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r_topo
	c.bottom_radius = r_base
	c.height = h
	c.radial_segments = lados
	c.rings = 1
	return c


static func esfera(r: float, lados := 7, aneis := 4, achatar := 1.0) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0 * achatar
	s.radial_segments = lados
	s.rings = aneis
	return s


static func prisma(x: float, y: float, z: float, desvio := 0.5) -> PrismMesh:
	var p := PrismMesh.new()
	p.size = Vector3(x, y, z)
	p.left_to_right = desvio
	return p
