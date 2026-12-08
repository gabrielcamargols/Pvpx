class_name Arena
extends Node3D
## Clareira da floresta: piso octogonal nivelado, centro aberto, duas entradas opostas (±X)
## e quatro coberturas laterais que bloqueiam flechas. Tudo em cores chapadas (ver docs/criterios_visuais.md).

const R := 15.0                     # raio até os cantos do octógono
const APOTEMA := R * 0.92388        # cos(22.5°)
const ALTURA_MURO := 1.3
const COBERTURAS := [Vector3(-5.8, 0, -5.4), Vector3(5.8, 0, -5.4), Vector3(-5.8, 0, 5.4), Vector3(5.8, 0, 5.4)]
const TAM_COBERTURA := Vector3(2.6, 1.75, 2.2)

const C_PISO := Color("d9c2b6")
const C_PISO2 := Color("cdb3a8")
const C_ANEL := Color("9db3a4")
const C_MURO := Color("a698c8")
const C_MURO_CLARO := Color("c3b7e0")
const C_OURO := Color("e2a93a")
const C_TOPO := Color("2f9e86")
const C_GRAMA := Color("4fae4c")
const C_GRAMA2 := Color("3f9a45")
const C_FOLHA := Color("5cc24a")
const C_COPA := [Color("2e8f57"), Color("3aa564"), Color("4bb86c"), Color("267f55")]
const C_TRONCO := Color("7a5236")
const C_TERRA := Color("d9a86a")

var spawn := [Vector3(-7.5, 0.05, 0), Vector3(7.5, 0.05, 0)]   # câmera não nasce dentro do estandarte
var spawn_yaw := [-PI * 0.5, PI * 0.5]
var _rng := RandomNumberGenerator.new()
var _estatico: StaticBody3D
var _barreira: StaticBody3D   # camada 3: segura os lutadores, mas não a câmera nem as flechas
var _so_camera: StaticBody3D  # camada 4: peças decorativas que só a câmera evita (estandartes)


func _ready() -> void:
	_rng.seed = 7
	_estatico = StaticBody3D.new()
	_estatico.name = "Colisao"
	_estatico.collision_layer = 1
	_estatico.collision_mask = 0
	add_child(_estatico)
	_barreira = StaticBody3D.new()
	_barreira.name = "BarreiraInvisivel"
	_barreira.collision_layer = 4
	_barreira.collision_mask = 0
	add_child(_barreira)
	_so_camera = StaticBody3D.new()
	_so_camera.name = "SoCamera"
	_so_camera.collision_layer = 8
	_so_camera.collision_mask = 0
	add_child(_so_camera)
	_ambiente()
	_piso()
	_muros()
	_entradas()
	_coberturas()
	_entorno()


func _col_caixa(pos: Vector3, tam: Vector3, rot_y := 0.0, corpo: StaticBody3D = null) -> void:
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = tam
	c.shape = b
	c.position = pos
	c.rotation.y = rot_y
	(corpo if corpo else _estatico).add_child(c)


func _ambiente() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("1f7fe0")
	sm.sky_horizon_color = Color("a9dcf7")
	sm.ground_bottom_color = Color("3f8a45")
	sm.ground_horizon_color = Color("a9dcf7")
	sm.sun_angle_max = 20.0
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("bdb6cf")
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_AGX   # Linear estourava os brancos (Golem)
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.2                 # AgX dessatura um pouco; volta às cores do concept
	we.environment = env
	add_child(we)
	var sol := DirectionalLight3D.new()
	sol.name = "Sol"
	sol.rotation_degrees = Vector3(-52, -38, 0)
	sol.light_energy = 1.0
	sol.shadow_enabled = true
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		# navegador (Compatibility) clareia mais a cena: luz mais baixa para manter as cores
		sol.light_energy = 0.72
		env.ambient_light_energy = 0.32
		env.adjustment_saturation = 1.35
	sol.directional_shadow_max_distance = 60.0
	add_child(sol)


func _piso() -> void:
	# base do octógono (cantos em 22.5° → lados planos voltados para ±X e ±Z)
	var base := Estilo.peca(self, Estilo.cilindro(R + 0.2, R + 0.4, 0.5, 8), C_PISO, Vector3(0, -0.25, 0), Vector3(0, 22.5, 0))
	base.name = "Piso"
	_col_caixa(Vector3(0, -0.5, 0), Vector3(80, 1.0, 80))
	# lajotas irregulares (tons próximos, sem textura)
	for i in 90:
		var a := _rng.randf() * TAU
		var d := sqrt(_rng.randf()) * (APOTEMA - 1.0)
		var p := Vector3(cos(a) * d, 0.005 + _rng.randf() * 0.004, sin(a) * d)
		var r := _rng.randf_range(0.7, 1.4)
		var cor := C_PISO2 if _rng.randf() < 0.5 else C_PISO.lightened(0.05)
		Estilo.peca(self, Estilo.cilindro(r, r, 0.012, _rng.randi_range(5, 7)), cor, p, Vector3(0, _rng.randf() * 90, 0))
	# octógono central marcado no chão
	Estilo.peca(self, Estilo.cilindro(5.0, 5.0, 0.03, 8), C_ANEL, Vector3(0, 0.02, 0), Vector3(0, 22.5, 0))
	Estilo.peca(self, Estilo.cilindro(4.3, 4.3, 0.03, 8), C_PISO, Vector3(0, 0.03, 0), Vector3(0, 22.5, 0))


func _canto(k: int) -> Vector3:
	var a := deg_to_rad(22.5 + 45.0 * k)
	return Vector3(cos(a) * R, 0, sin(a) * R)


func _muros() -> void:
	for k in 8:
		var a := _canto(k)
		var b := _canto(k + 1)
		var meio := (a + b) * 0.5
		var dir := (b - a)
		var comp := dir.length()
		var ang := atan2(-dir.z, dir.x)
		var entrada := absf(meio.z) < 1.0   # lados ±X têm entrada
		var trechos := []
		if entrada:
			var vao := 5.0
			var lado := (comp - vao) * 0.5
			trechos.append([a + dir.normalized() * lado * 0.5, lado])
			trechos.append([b - dir.normalized() * lado * 0.5, lado])
		else:
			trechos.append([meio, comp])
		for t in trechos:
			var c: Vector3 = t[0]
			var l: float = t[1]
			Estilo.peca(self, Estilo.caixa(l, ALTURA_MURO, 0.8), C_MURO, c + Vector3(0, ALTURA_MURO * 0.5, 0), Vector3(0, rad_to_deg(ang), 0))
			Estilo.peca(self, Estilo.caixa(l, 0.18, 0.95), C_MURO_CLARO, c + Vector3(0, ALTURA_MURO + 0.09, 0), Vector3(0, rad_to_deg(ang), 0))
			# colisor com a altura do visual (muro + tampa): a câmera usa esta geometria para saber o que tapa a visão
			_col_caixa(c + Vector3(0, (ALTURA_MURO + 0.18) * 0.5, 0), Vector3(l, ALTURA_MURO + 0.18, 0.95), ang)
			# hera
			var n := int(l / 4.0)
			for j in n:
				var f := (float(j) + 0.5) / n - 0.5
				var p := c + dir.normalized() * f * l + Vector3(0, ALTURA_MURO + 0.15, 0)
				if _rng.randf() < 0.7:
					_folhagem(p, 0.45)
		# barreira invisível alta (inclui os vãos das entradas)
		_col_caixa(meio + Vector3(0, 3.0, 0) + (meio.normalized() * 0.6), Vector3(comp + 1.0, 6.0, 0.5), ang, _barreira)
		# pilar no canto
		Estilo.peca(self, Estilo.caixa(1.15, ALTURA_MURO + 0.5, 1.15), C_MURO_CLARO, a + Vector3(0, (ALTURA_MURO + 0.5) * 0.5, 0), Vector3(0, 22.5 + 45 * k, 0), Estilo.Contorno.NENHUM)
		Estilo.peca(self, Estilo.caixa(1.3, 0.2, 1.3), C_MURO_CLARO.lightened(0.1), a + Vector3(0, ALTURA_MURO + 0.55, 0), Vector3(0, 22.5 + 45 * k, 0))
		_col_caixa(a + Vector3(0, 1.0, 0), Vector3(1.15, 2.0, 1.15), deg_to_rad(22.5 + 45 * k))


func _entradas() -> void:
	for s in [-1.0, 1.0]:
		var x: float = s * APOTEMA
		var cor_bandeira := Color("2f5fd0") if s < 0.0 else Color("e8b83a")
		for zs in [-1.0, 1.0]:
			var z: float = zs * 2.6
			Estilo.peca(self, Estilo.caixa(1.0, 3.6, 1.0), C_MURO_CLARO, Vector3(x, 1.8, z))
			Estilo.peca(self, Estilo.caixa(1.12, 0.3, 1.12), C_OURO, Vector3(x, 0.9, z))
			Estilo.peca(self, Estilo.caixa(1.12, 0.3, 1.12), C_OURO, Vector3(x, 2.9, z))
			_col_caixa(Vector3(x, 1.8, z), Vector3(1.0, 3.6, 1.0))
		# arco (três blocos)
		Estilo.peca(self, Estilo.caixa(1.0, 0.9, 6.2), C_MURO_CLARO, Vector3(x, 4.0, 0))
		Estilo.peca(self, Estilo.prisma(1.0, 0.6, 2.2), C_MURO_CLARO, Vector3(x, 4.75, 0), Vector3(0, 90, 0))
		Estilo.peca(self, Estilo.caixa(0.15, 0.4, 0.4), C_OURO, Vector3(x - s * 0.52, 4.7, 0))
		# estandarte
		Estilo.peca(self, Estilo.cilindro(0.06, 0.06, 2.0, 6), C_OURO, Vector3(x - s * 0.2, 3.45, 0), Vector3(90, 0, 0))
		Estilo.peca(self, Estilo.caixa(0.06, 1.3, 1.4), cor_bandeira, Vector3(x - s * 0.2, 2.75, 0))
		Estilo.peca(self, Estilo.prisma(1.4, 0.6, 0.06), cor_bandeira, Vector3(x - s * 0.2, 1.8, 0), Vector3(180, 90, 0))
		Estilo.peca(self, Estilo.caixa(0.08, 0.12, 1.42), C_OURO, Vector3(x - s * 0.2, 3.3, 0))
		# a câmera não atravessa o estandarte nem o vão da entrada (lutadores e flechas passam)
		_col_caixa(Vector3(x, 2.6, 0), Vector3(1.0, 2.4, 4.2), 0.0, _so_camera)
		# caminho de terra saindo da entrada
		Estilo.peca(self, Estilo.caixa(14, 0.05, 4.2), C_TERRA, Vector3(s * (APOTEMA + 7.0), -0.02, 0))


func _coberturas() -> void:
	var t := TAM_COBERTURA
	for p in COBERTURAS:
		Estilo.peca(self, Estilo.caixa(t.x + 0.3, 0.35, t.z + 0.3), C_MURO, p + Vector3(0, 0.175, 0))
		Estilo.peca(self, Estilo.caixa(t.x, t.y - 0.5, t.z), C_MURO, p + Vector3(0, (t.y - 0.5) * 0.5 + 0.3, 0))
		Estilo.peca(self, Estilo.caixa(t.x + 0.12, 0.18, t.z + 0.12), C_OURO, p + Vector3(0, t.y - 0.25, 0))
		Estilo.peca(self, Estilo.caixa(t.x - 0.1, 0.22, t.z - 0.1), C_TOPO, p + Vector3(0, t.y - 0.05, 0))
		# linhas de bloco na lateral (pedra)
		Estilo.peca(self, Estilo.caixa(t.x + 0.02, 0.05, t.z + 0.02), C_MURO.darkened(0.12), p + Vector3(0, 0.85, 0))
		_col_caixa(p + Vector3(0, t.y * 0.5, 0), Vector3(t.x, t.y, t.z))


func _folhagem(p: Vector3, r: float) -> void:
	for i in 3:
		var o := Vector3(_rng.randf_range(-r, r), _rng.randf_range(-0.1, 0.15), _rng.randf_range(-r, r) * 0.5)
		Estilo.peca(self, Estilo.esfera(r * _rng.randf_range(0.6, 0.9), 6, 3, 0.7), C_FOLHA, p + o, Vector3.ZERO, Estilo.Contorno.NENHUM, 0.0, 0.12)


func _arvore(p: Vector3, esc: float) -> void:
	Estilo.peca(self, Estilo.cilindro(0.35 * esc, 0.55 * esc, 4.0 * esc, 6), C_TRONCO, p + Vector3(0, 2.0 * esc, 0))
	var n := _rng.randi_range(2, 4)
	for i in n:
		var o := Vector3(_rng.randf_range(-1.2, 1.2), _rng.randf_range(0, 1.4), _rng.randf_range(-1.2, 1.2)) * esc
		var cor: Color = C_COPA[_rng.randi() % C_COPA.size()]
		Estilo.peca(self, Estilo.esfera(_rng.randf_range(1.8, 2.5) * esc, 7, 4, 0.8), cor, p + Vector3(0, 4.6 * esc, 0) + o, Vector3.ZERO, Estilo.Contorno.NENHUM, 0.0, 0.6 * esc)


func _entorno() -> void:
	Estilo.peca(self, Estilo.caixa(160, 0.1, 160), C_GRAMA, Vector3(0, -0.12, 0))
	# tufos de grama mais escura
	for i in 40:
		var a := _rng.randf() * TAU
		var d := _rng.randf_range(R + 1.5, 40.0)
		Estilo.peca(self, Estilo.cilindro(_rng.randf_range(1.5, 3.0), 2.0, 0.04, 6), C_GRAMA2, Vector3(cos(a) * d, -0.05, sin(a) * d))
	# arbustos junto ao muro
	for i in 26:
		var a := _rng.randf() * TAU
		if absf(cos(a)) > 0.95:
			continue   # não tapa as entradas
		var d := R + _rng.randf_range(1.0, 3.0)
		_folhagem(Vector3(cos(a) * d, 0.3, sin(a) * d), 0.9)
	# pedras
	for i in 14:
		var a := _rng.randf() * TAU
		var d := R + _rng.randf_range(0.8, 6.0)
		var r := _rng.randf_range(0.4, 0.9)
		Estilo.peca(self, Estilo.esfera(r, 6, 3, 0.7), Color("b9b2c4"), Vector3(cos(a) * d, r * 0.2, sin(a) * d), Vector3(0, _rng.randf() * 180, 0), Estilo.Contorno.NENHUM, 0.0, r * 0.4)
	# árvores em volta da clareira
	for i in 46:
		var a := float(i) / 46.0 * TAU + _rng.randf_range(-0.05, 0.05)
		if absf(cos(a)) > 0.97:
			continue
		var d := _rng.randf_range(22.0, 34.0) + (8.0 if i % 2 == 0 else 0.0)
		_arvore(Vector3(cos(a) * d, 0, sin(a) * d), _rng.randf_range(1.0, 1.6))
	# nuvens facetadas
	for i in 9:
		var a := _rng.randf() * TAU
		var d := _rng.randf_range(70, 95)
		var c := Vector3(cos(a) * d, _rng.randf_range(30, 42), sin(a) * d)
		for j in 3:
			var m := Estilo.peca(self, Estilo.esfera(_rng.randf_range(5, 8), 7, 4, 0.55), Color(1, 1, 1), c + Vector3(j * 6.0 - 6.0, _rng.randf() * 2.0, 0).rotated(Vector3.UP, a + PI * 0.5), Vector3.ZERO, Estilo.Contorno.NENHUM, 0.0, 2.0)
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			(m.material_override as StandardMaterial3D)
	# sombra das nuvens não; material sem toon para ficar bem branco
	for n in get_children():
		if n is MeshInstance3D and (n as MeshInstance3D).position.y > 25.0:
			var mm := StandardMaterial3D.new()
			mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mm.albedo_color = Color(1, 1, 1)
			(n as MeshInstance3D).material_override = mm
