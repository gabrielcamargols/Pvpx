extends VisualBase
## Pantera Cinza (Guerreiro).
## FINAL (Blender): corpo, rosto e peitoral → assets/pantera/pantera_cinza.glb
## PROVISÓRIO (código): ombreiras, braçadeiras, cinto, placa das costas, placas do saiote, joelheiras,
##   botas, espada e as duas abas vermelhas. Animação provisória (o modelo ainda não tem rig).
## Abas vermelhas: malhas independentes (AbaFrente, AbaTras), cada uma com sua própria cadeia de
##   3 ossos ligada ao osso "Quadril" do Skeleton3D "EsqueletoAbas". Ao trocar pelo rig final,
##   mantenha os nomes das cadeias: Quadril → AbaFrente_1..3 e Quadril → AbaTras_1..3.

const S := 1.7   # o GLB tem 1 m de altura
const ACO := Color("5b6576")
const ACO_CLARO := Color("6e7a8c")
const ACO_ESCURO := Color("3c4350")
const VERMELHO := Color("c8202a")
const COURO := Color("5a4034")
const LAMINA := Color("b9c4d2")
const PUNHO := Color("4a3328")

var corpo: Node3D
var modelo: Node3D
var braco_espada: Node3D
var espada: Node3D
var brilho: MeshInstance3D
var esqueleto: Skeleton3D
var _ossos := {}


func _ready() -> void:
	corpo = pivo(self, "Corpo", Vector3.ZERO)
	modelo = load("res://assets/pantera/pantera_cinza.glb").instantiate()
	modelo.name = "Modelo_Blender"
	modelo.scale = Vector3.ONE * S
	modelo.position = Vector3(0, 0.5 * S, 0)
	modelo.rotation_degrees.y = 90.0
	corpo.add_child(modelo)
	_aplicar_estilo_glb(modelo)
	var arm := pivo(corpo, "Armadura_PROVISORIA", Vector3.ZERO)
	_armadura(arm)
	_abas(corpo)
	braco_espada = pivo(corpo, "BracoEspada", Vector3(0.46, 1.08, 0.0))
	espada = pivo(braco_espada, "Espada_PROVISORIA", Vector3(0.06, -0.62, -0.08))
	_espada(espada)


## Materiais estilizados, compartilhados por todas as Panteras. Uma cópia por instância fazia o
## Godot acusar "material is null" ao liberar uma partida com duas Panteras (mesma malha do GLB).
static var _mats_estilizados := {}


func _aplicar_estilo_glb(n: Node) -> void:
	# cel shading + contorno nos materiais vindos do Blender, mantendo as cores
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			if m is BaseMaterial3D and _mats_estilizados.has(m):
				mi.set_surface_override_material(s, _mats_estilizados[m])
			elif m is BaseMaterial3D:
				var nm := (m as BaseMaterial3D).duplicate() as BaseMaterial3D
				nm.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
				nm.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
				nm.roughness = 1.0
				nm.metallic = 0.0
				nm.normal_enabled = false
				var nome := m.resource_name
				if nome.begins_with("tripo"):
					# peitoral: aço cinza-azulado chapado (sem a textura da Tripo, para manter cores chapadas)
					nm.albedo_texture = null
					nm.albedo_color = ACO_CLARO
				if not nome.begins_with("Olho") and not nome.begins_with("Sobrancelha") and not nome.begins_with("Nariz"):
					nm.next_pass = Estilo.material_contorno(Estilo.Contorno.NORMAL, 0.012 / S)
				_mats_estilizados[m] = nm
				mi.set_surface_override_material(s, nm)
	for c in n.get_children():
		_aplicar_estilo_glb(c)


func _armadura(a: Node3D) -> void:
	var C := Estilo.Contorno.CAIXA
	for lado in [-1.0, 1.0]:
		var x: float = lado
		# ombreiras em camadas
		Estilo.peca(a, Estilo.caixa(0.36, 0.13, 0.36), ACO_CLARO, Vector3(0.42 * x, 1.17, 0.0), Vector3(0, 0, -22 * x), C, 0.02)
		Estilo.peca(a, Estilo.caixa(0.34, 0.12, 0.34), ACO, Vector3(0.49 * x, 1.07, 0.0), Vector3(0, 0, -34 * x), C, 0.02)
		Estilo.peca(a, Estilo.caixa(0.3, 0.11, 0.3), ACO_ESCURO, Vector3(0.54 * x, 0.97, 0.0), Vector3(0, 0, -44 * x), C, 0.02)
		Estilo.peca(a, Estilo.caixa(0.2, 0.05, 0.1), VERMELHO, Vector3(0.43 * x, 1.245, 0.0), Vector3(0, 0, -22 * x), C, 0.012)
		# braçadeiras vermelhas e manoplas
		Estilo.peca(a, Estilo.cilindro(0.1, 0.1, 0.08, 6), VERMELHO, Vector3(0.5 * x, 0.72, 0.0), Vector3(0, 0, 8 * x), Estilo.Contorno.CILINDRO, 0.015)
		Estilo.peca(a, Estilo.cilindro(0.095, 0.105, 0.18, 6), ACO, Vector3(0.505 * x, 0.6, 0.0), Vector3(0, 0, 8 * x), Estilo.Contorno.CILINDRO, 0.015)
		# placas do saiote (laterais)
		Estilo.peca(a, Estilo.caixa(0.17, 0.3, 0.26), ACO, Vector3(0.2 * x, 0.5, 0.0), Vector3(0, 0, 10 * x), C, 0.015)
		Estilo.peca(a, Estilo.esfera(0.018, 5, 3), VERMELHO, Vector3(0.24 * x, 0.52, -0.13))
		# joelheiras e botas
		Estilo.peca(a, Estilo.caixa(0.17, 0.14, 0.12), ACO_CLARO, Vector3(0.12 * x, 0.3, -0.09), Vector3(-10, 0, 0), C, 0.015)
		Estilo.peca(a, Estilo.caixa(0.17, 0.16, 0.25), ACO, Vector3(0.12 * x, 0.08, -0.03), Vector3.ZERO, C, 0.015)
	# cinto
	Estilo.peca(a, Estilo.caixa(0.44, 0.09, 0.34), COURO, Vector3(0, 0.66, -0.01), Vector3.ZERO, C, 0.012)
	Estilo.peca(a, Estilo.caixa(0.1, 0.07, 0.02), Color("8a6a40"), Vector3(0, 0.66, -0.185))
	# placa das costas (vista traseira é a principal no jogo)
	Estilo.peca(a, Estilo.caixa(0.36, 0.42, 0.06), ACO, Vector3(0, 0.98, 0.15), Vector3(-6, 0, 0), C, 0.015)
	Estilo.peca(a, Estilo.caixa(0.04, 0.36, 0.03), ACO_ESCURO, Vector3(0, 1.0, 0.185), Vector3(-6, 0, 0))
	for i in 2:
		Estilo.peca(a, Estilo.caixa(0.16, 0.035, 0.02), COURO, Vector3(0, 0.9 - i * 0.08, 0.19))
		for xx in [-0.05, 0.05]:
			Estilo.peca(a, Estilo.esfera(0.014, 5, 3), VERMELHO, Vector3(xx, 0.9 - i * 0.08, 0.2))


# ---------------------------------------------------------------- abas com ossos

func _abas(pai: Node3D) -> void:
	esqueleto = Skeleton3D.new()
	esqueleto.name = "EsqueletoAbas"
	esqueleto.position = Vector3(0, 0.64, 0)   # quadril
	pai.add_child(esqueleto)
	var raiz := esqueleto.add_bone("Quadril")
	esqueleto.set_bone_rest(raiz, Transform3D.IDENTITY)
	var seg := 0.16
	for cadeia in [["AbaFrente", -0.175], ["AbaTras", 0.17]]:
		var nome: String = cadeia[0]
		var z: float = cadeia[1]
		var ant := raiz
		var ids: Array[int] = []
		for k in 3:
			var b := esqueleto.add_bone("%s_%d" % [nome, k + 1])
			esqueleto.set_bone_parent(b, ant)
			var off := Vector3(0, 0, z) if k == 0 else Vector3(0, -seg, 0)
			esqueleto.set_bone_rest(b, Transform3D(Basis.IDENTITY, off))
			ids.append(b)
			ant = b
		_ossos[nome] = ids
	esqueleto.reset_bone_poses()
	for cadeia in [["AbaFrente", -0.175, 0.24], ["AbaTras", 0.17, 0.3]]:
		var mi := MeshInstance3D.new()
		mi.name = cadeia[0]
		mi.mesh = _malha_aba(cadeia[1], cadeia[2], seg, _ossos[cadeia[0]])
		var m := Estilo.material(VERMELHO).duplicate() as StandardMaterial3D
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.next_pass = null
		mi.material_override = m
		esqueleto.add_child(mi)
		mi.skeleton = NodePath("..")
		mi.skin = esqueleto.create_skin_from_rest_transforms()


## Placa fina dividida em 3 segmentos, com pesos nos ossos da cadeia (malha independente).
func _malha_aba(z: float, largura: float, seg: float, ossos: Array) -> ArrayMesh:
	var esp := 0.03
	var linhas := 4
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var bo := PackedInt32Array()
	var pe := PackedFloat32Array()
	var sinal := -1.0 if z < 0.0 else 1.0
	var func_peso := func(r: int) -> Array:
		match r:
			0: return [[ossos[0], 1.0]]
			1: return [[ossos[0], 0.5], [ossos[1], 0.5]]
			2: return [[ossos[1], 0.5], [ossos[2], 0.5]]
		return [[ossos[2], 1.0]]
	var add := func(p: Vector3, nn: Vector3, r: int) -> void:
		v.append(p)
		n.append(nn)
		var w: Array = func_peso.call(r)
		for k in 4:
			if k < w.size():
				bo.append(w[k][0]); pe.append(w[k][1])
			else:
				bo.append(0); pe.append(0.0)
	for r in linhas - 1:
		var y0 := -seg * r
		var y1 := -seg * (r + 1)
		var w0 := largura * (1.0 - 0.06 * r)
		var w1 := largura * (1.0 - 0.06 * (r + 1))
		for face in [-1.0, 1.0]:
			var zz: float = z + face * esp * 0.5
			var nn := Vector3(0, 0, face)
			var a := Vector3(-w0 * 0.5, y0, zz); var b := Vector3(w0 * 0.5, y0, zz)
			var c := Vector3(w1 * 0.5, y1, zz); var d := Vector3(-w1 * 0.5, y1, zz)
			if face * sinal > 0.0:
				for t in [[a, r], [b, r], [c, r + 1], [a, r], [c, r + 1], [d, r + 1]]:
					add.call(t[0], nn, t[1])
			else:
				for t in [[a, r], [c, r + 1], [b, r], [a, r], [d, r + 1], [c, r + 1]]:
					add.call(t[0], nn, t[1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_BONES] = bo
	arr[Mesh.ARRAY_WEIGHTS] = pe
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am


# ---------------------------------------------------------------- espada folha

func _espada(e: Node3D) -> void:
	# empunhadura no pivô; lâmina larga em forma de folha apontando para +Y local
	Estilo.peca(e, Estilo.cilindro(0.028, 0.028, 0.24, 6), PUNHO, Vector3(0, 0.0, 0), Vector3.ZERO, Estilo.Contorno.CILINDRO, 0.01)
	Estilo.peca(e, Estilo.esfera(0.045, 6, 3), ACO_ESCURO, Vector3(0, -0.14, 0))
	Estilo.peca(e, Estilo.caixa(0.3, 0.05, 0.07), ACO_ESCURO, Vector3(0, 0.14, 0), Vector3.ZERO, Estilo.Contorno.CAIXA, 0.012)
	var lam := MeshInstance3D.new()
	lam.name = "Lamina"
	lam.mesh = Estilo.facetar(_malha_folha(1.0, 0.3, 0.04))
	lam.material_override = Estilo.material(LAMINA, Estilo.Contorno.RADIAL, 0.015)
	lam.position = Vector3(0, 0.165 + 0.475, 0)
	e.add_child(lam)
	brilho = Estilo.peca(e, Estilo.esfera(0.16, 6, 3), Color(1.0, 0.35, 0.2), Vector3(0, 0.6, 0))
	var mb := StandardMaterial3D.new()
	mb.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mb.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mb.albedo_color = Color(1.0, 0.4, 0.2, 0.0)
	brilho.material_override = mb
	brilho.scale = Vector3(1.2, 5.0, 1.2)


## Lâmina em folha: seção em losango, largura máxima a ~40% do comprimento. Centrada na origem.
func _malha_folha(comp: float, larg: float, esp: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 8
	var anel := []
	for i in n + 1:
		var t := float(i) / n
		var w := larg * 0.5 * pow(sin(PI * clampf(t * 0.85 + 0.1, 0.0, 1.0)), 0.8)
		if i == n:
			w = 0.0
		var y := -comp * 0.5 + comp * t
		anel.append([Vector3(-w, y, 0), Vector3(0, y, -esp * (w / (larg * 0.5) if larg > 0 else 0.0)), Vector3(w, y, 0), Vector3(0, y, esp * (w / (larg * 0.5)))])
	for i in n:
		var a: Array = anel[i]
		var b: Array = anel[i + 1]
		for k in 4:
			var k2 := (k + 1) % 4
			st.add_vertex(a[k]); st.add_vertex(b[k2]); st.add_vertex(b[k])
			st.add_vertex(a[k]); st.add_vertex(a[k2]); st.add_vertex(b[k2])
	# base fechada
	var a0: Array = anel[0]
	st.add_vertex(a0[0]); st.add_vertex(a0[1]); st.add_vertex(a0[2])
	st.add_vertex(a0[0]); st.add_vertex(a0[2]); st.add_vertex(a0[3])
	return st.commit()


# ---------------------------------------------------------------- animação provisória

func animar(dt: float) -> void:
	var l := lutador
	var t := l.acao_t
	var corpo_rx := 0.0
	var corpo_y := 0.0
	var corpo_rz := 0.0
	# pose de guarda: espada à frente, inclinada
	# convenção: braço 0 = para baixo, +90 = à frente; lâmina (braço+espada) 0 = para cima, -90 = à frente
	var b_rot := Vector3(15, 0, 0)
	var esp_rot := Vector3(-65, 0, 0)
	var g := 0.0
	var mov := l.velocidade_vis
	corpo_y = absf(sin(tempo * 9.0)) * 0.05 * mov
	corpo_rx = -8.0 * mov
	match l.acao:
		"espada":
			var k := prog(t, 0.0, 0.14)
			var k2 := prog(t, 0.14, 0.3)
			b_rot = Vector3(15 + 135 * k - 110 * k2, -25 * k + 50 * k2, 0)
			esp_rot = Vector3(-65 - 55 * k - 50 * k2, 0, 0)
			corpo_rz = 0.0
		"investida":
			b_rot = Vector3(80, 0, 0)         # espada apontada à frente
			esp_rot = Vector3(-175, 0, 0)
			corpo_rx = -18.0
			if l.fase == "recuperando":
				var h := l.kit.h1
				var k := prog(t - float(l.dados.get("t0", 0.0)), 0.0, h.recuperacao)
				b_rot = Vector3(50 - 35 * k, 0, 0)     # espada cravada no chão à frente, recolhendo
				esp_rot = Vector3(-200 + 135 * k, 0, 0)
				corpo_rx = -25.0 * (1.0 - k)
		"cabo":
			var k := prog(t, 0.0, 0.1)
			var k2 := prog(t, 0.1, 0.25)
			b_rot = Vector3(40 + 45 * k2, 0, 0)
			esp_rot = Vector3(-65 + 75 * k, 0, 0)  # gira a espada: cabo à frente
		"esquiva":
			var dd: Vector3 = l.dados.get("dir", l.direita())
			corpo_rz = -18.0 * signf(dd.dot(l.direita()))
			corpo_y = sin(prog(t, 0.0, 0.28) * PI) * 0.4
		"ultimate":
			var h := l.kit.h4
			if l.fase == "preparo":
				g = prog(t, 0.0, h.preparo)
				b_rot = Vector3(15 + 155 * g, -20 * g, 0)   # espada erguida atrás da cabeça
				esp_rot = Vector3(-65 - 45 * g, 0, 0)
				corpo_rx = 10.0 * g
			else:
				var k := prog(t - float(l.dados.get("t0", 0.0)), 0.0, 0.15)
				b_rot = Vector3(170 - 140 * k, -20 + 20 * k, 0)
				esp_rot = Vector3(-110 - 70 * k, 0, 0)
				g = 1.0 - k
				corpo_rx = -15.0 * k
	if l.atordoado_t > 0.0:
		corpo_rz = sin(tempo * 12.0) * 6.0
		b_rot = Vector3(5, 0, 0)
		esp_rot = Vector3(-145, 0, 0)
	if l.morto:
		corpo_rx = suave(corpo.rotation_degrees.x, 80.0, 1.0)
	var vel := 18.0 * dt
	corpo.rotation_degrees = corpo.rotation_degrees.lerp(Vector3(corpo_rx, 0, corpo_rz), minf(1.0, vel))
	corpo.position.y = lerpf(corpo.position.y, corpo_y, minf(1.0, vel))
	braco_espada.rotation_degrees = braco_espada.rotation_degrees.lerp(b_rot, minf(1.0, 22.0 * dt))
	espada.rotation_degrees = espada.rotation_degrees.lerp(esp_rot, minf(1.0, 22.0 * dt))
	(brilho.material_override as StandardMaterial3D).albedo_color.a = 0.55 * g * (0.8 + 0.2 * sin(tempo * 30.0))
	# abas: balançam com o movimento (cadeia de ossos)
	var balanco := -mov * 0.5 + sin(tempo * 7.0) * 0.08 * (0.3 + mov)
	for nome in _ossos:
		var ids: Array = _ossos[nome]
		var f := 0.7 if nome == "AbaFrente" else 1.0
		for k in ids.size():
			var ang := balanco * f * (0.6 + 0.4 * k)
			esqueleto.set_bone_pose_rotation(ids[k], Quaternion(Vector3.RIGHT, ang * 0.6))
