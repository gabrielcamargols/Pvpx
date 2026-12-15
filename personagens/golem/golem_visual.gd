extends VisualBase
## Golem Elemental (Tanque) — modelo Meshy riggado (Golem_rig.fbx, esqueleto estilo Mixamo) com a malha de pesos
## corrigidos (golem_malha_limpa.res, gerada por gera_malha_limpa.gd). Animado por código nos ossos.
## Gemas do peito = elementos: âmbar Terra, azul Ar, ciano Água, vermelho Fogo.

const MODELO := "res://personagens/golem/Golem_rig.fbx"
const MALHA_LIMPA := "res://personagens/golem/golem_malha_limpa.res"
const S := 1.3            # o modelo tem 1,9 m; no jogo ≈ 2,5 m
const CORES_ELEM := [Color(1, 1, 1), Color("f0a020"), Color("4aa0ff"), Color("30e0e0"), Color("ff3a20")]
## Posição das gemas no modelo (x, y, z em metros do FBX; frente = +Z), na ordem Terra, Ar, Água, Fogo.
const POS_GEMAS := [Vector3(-0.26, 1.412, 0.235), Vector3(0.0, 1.58, 0.255), Vector3(0.238, 1.412, 0.248), Vector3(0.0, 1.229, 0.322)]

var corpo: Node3D            # gira o corpo todo (queda ao morrer)
var modelo: Node3D
var esq: Skeleton3D
## alvos suavizados (graus), no mesmo formato da versão provisória: [0] = esquerda (-x), [1] = direita (+x)
var tronco: Node3D
var bracos: Array[Node3D] = []
var antebracos: Array[Node3D] = []
var pernas: Array[Node3D] = []
var gemas: Array[MeshInstance3D] = []
var aura: MeshInstance3D
var bola_agua: MeshInstance3D
var chamas: Node3D
var _mats_gema: Array[StandardMaterial3D] = []
var _ossos := {}
var _rep := {}
var _hip_y := 0.0


func _ready() -> void:
	corpo = pivo(self, "Corpo", Vector3.ZERO)
	modelo = (load(MODELO) as PackedScene).instantiate()
	modelo.name = "Modelo_Meshy"
	modelo.scale = Vector3.ONE * S
	modelo.rotation.y = PI            # o FBX olha para +Z; o jogo, para -Z
	corpo.add_child(modelo)
	esq = modelo.find_children("*", "Skeleton3D", true, false)[0]
	var mi: MeshInstance3D = modelo.find_children("*", "MeshInstance3D", true, false)[0]
	mi.mesh = load(MALHA_LIMPA) as Mesh
	for ap in modelo.find_children("*", "AnimationPlayer", true, false):
		(ap as AnimationPlayer).stop()
		ap.queue_free()
	for nome in ["Hips", "Spine", "Spine2", "Neck", "Head", "LeftArm", "RightArm", "LeftForeArm", "RightForeArm", "LeftUpLeg", "RightUpLeg", "LeftLeg", "RightLeg"]:
		var i := esq.find_bone("mixamorig_" + nome)
		_ossos[nome] = i
		_rep[nome] = esq.get_bone_rest(i).basis.get_rotation_quaternion()
	_hip_y = esq.get_bone_global_rest(_ossos["Hips"]).origin.y * S
	# pivô do corpo na cintura, para a queda
	corpo.position.y = _hip_y
	modelo.position.y = -_hip_y
	# alvos suavizados (nós vazios)
	tronco = pivo(self, "Tronco", Vector3.ZERO)
	for i in 2:
		bracos.append(pivo(self, "Braco%d" % i, Vector3.ZERO))
		antebracos.append(pivo(self, "Antebraco%d" % i, Vector3.ZERO))
		pernas.append(pivo(self, "Perna%d" % i, Vector3.ZERO))
	# gemas brilhantes (só aparecem quando o elemento está ativo), presas ao peito
	var anexo := BoneAttachment3D.new()
	anexo.bone_name = "mixamorig_Spine2"
	esq.add_child(anexo)
	var inv := esq.get_bone_global_rest(_ossos["Spine2"]).affine_inverse()
	for e in range(1, 5):
		var g := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.035
		sm.height = 0.05
		sm.radial_segments = 6
		sm.rings = 3
		g.mesh = sm
		var m := StandardMaterial3D.new()
		m.albedo_color = CORES_ELEM[e]
		m.emission_enabled = true
		m.emission = CORES_ELEM[e]
		m.emission_energy_multiplier = 0.3
		g.material_override = m
		g.visible = false
		anexo.add_child(g)
		g.position = inv * POS_GEMAS[e - 1]
		gemas.append(g)
		_mats_gema.append(m)
	# aura do elemento ativo (sinal ao adversário)
	aura = MeshInstance3D.new()
	var cil := Estilo.cilindro(1.25, 1.25, 0.06, 12)
	aura.mesh = cil
	var ma := StandardMaterial3D.new()
	ma.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ma.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ma.albedo_color = Color(1, 1, 1, 0)
	aura.material_override = ma
	aura.position.y = 0.04
	add_child(aura)
	# bola d'água entre as mãos
	bola_agua = MeshInstance3D.new()
	bola_agua.mesh = Estilo.facetar(Estilo.esfera(0.5, 8, 5))
	var mw := StandardMaterial3D.new()
	mw.albedo_color = Color(0.3, 0.85, 1.0, 0.65)
	mw.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mw.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	mw.emission_enabled = true
	mw.emission = Color(0.2, 0.6, 0.9)
	mw.emission_energy_multiplier = 0.5
	bola_agua.material_override = mw
	bola_agua.position = Vector3(0, 1.2, -1.3)
	bola_agua.visible = false
	add_child(bola_agua)
	# chamas do Berserk
	chamas = pivo(self, "Chamas", Vector3.ZERO)
	var mf := StandardMaterial3D.new()
	mf.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mf.albedo_color = Color(1.0, 0.45, 0.1)
	var mf2 := mf.duplicate() as StandardMaterial3D
	mf2.albedo_color = Color(1.0, 0.85, 0.2)
	for i in 14:
		var a := float(i) / 14.0 * TAU
		var r := 0.7 + (i % 3) * 0.2
		var ch := MeshInstance3D.new()
		ch.mesh = Estilo.facetar(Estilo.cilindro(0.0, 0.18, 0.7, 4))
		ch.material_override = mf if i % 2 == 0 else mf2
		ch.position = Vector3(cos(a) * r, 1.0 + (i % 4) * 0.35, sin(a) * r)
		chamas.add_child(ch)
	chamas.visible = false


func animar(dt: float) -> void:
	var l := lutador
	var t := l.acao_t
	var mov := l.velocidade_vis
	var passo := sin(tempo * 7.0) * mov
	var corpo_rx := -12.0 - 8.0 * mov
	var corpo_ry := 0.0
	var br := [Vector3(-passo * 28.0, 0, 0), Vector3(passo * 28.0, 0, 0)]   # anda apoiado nos punhos
	var ab := [Vector3.ZERO, Vector3.ZERO]
	var pe := [Vector3(passo * 25.0, 0, 0), Vector3(-passo * 25.0, 0, 0)]
	bola_agua.visible = false
	chamas.visible = l.acao == "fogo"
	match l.acao:
		"soco":
			var k := prog(t, 0.0, 0.26)
			var k2 := prog(t, 0.26, 0.4)
			br[1] = Vector3(-40 * k + 130 * k2, 0, 0)
			ab[1] = Vector3(-30 * k, 0, 0)
			corpo_ry = 15.0 * k - 25.0 * k2
		"terra":
			if l.fase == "preparo":
				br[1] = Vector3(70 * prog(t, 0, 0.2), 0, 0)
			elif l.fase == "erguer":
				br[1] = Vector3(70 + 90 * prog(t - float(l.dados.get("t0", 0.0)), 0, 0.45), 0, 0)
				ab[1] = Vector3(30, 0, 0)
			elif l.fase == "bater":
				br[1] = Vector3(160 - 130 * prog(t - float(l.dados.get("t0", 0.0)), 0, 0.15), 0, 0)
				corpo_rx = -35.0
			elif l.fase == "recolher":
				# errou: braço esticado à frente, recolhendo devagar
				var k := prog(t - float(l.dados.get("t0", 0.0)), 0, l.kit.h1.recuperacao)
				br[1] = Vector3(80 - 80 * k, 0, 0)
				corpo_rx = -25.0 * (1.0 - k)
		"ar":
			br = [Vector3(0, 0, -80), Vector3(0, 0, 80)]   # braços estendidos girando
			corpo_rx = 0.0
		"agua":
			bola_agua.visible = true
			var k := prog(t, 0, l.kit.h3.preparo)
			bola_agua.scale = Vector3.ONE * (0.3 + 0.7 * k)
			br = [Vector3(60, 0, 25), Vector3(60, 0, -25)]
			if l.fase == "onda":
				bola_agua.visible = false
				br = [Vector3(90, 0, 10), Vector3(90, 0, -10)]
		"fogo":
			corpo_rx = -30.0
			var r := sin(tempo * 14.0)
			br = [Vector3(-r * 50.0, 0, 0), Vector3(r * 50.0, 0, 0)]
			pe = [Vector3(r * 40.0, 0, 0), Vector3(-r * 40.0, 0, 0)]
			for c in chamas.get_children():
				(c as Node3D).scale = Vector3.ONE * (0.8 + 0.4 * absf(sin(tempo * 20.0 + c.position.x * 5.0)))
			chamas.rotation.y = tempo * 3.0
	if l.atordoado_t > 0.0:
		corpo_rx = -25.0 + sin(tempo * 10.0) * 5.0
	if l.morto:
		corpo_rx = -70.0
	var v := minf(1.0, 14.0 * dt)
	var queda := -70.0 if l.morto else 0.0
	if l.morto:
		corpo_rx = 0.0
	corpo.rotation_degrees.x = lerpf(corpo.rotation_degrees.x, queda, minf(1.0, 8.0 * dt))
	tronco.rotation_degrees = tronco.rotation_degrees.lerp(Vector3(corpo_rx, corpo_ry, 0), v)
	for i in 2:
		bracos[i].rotation_degrees = bracos[i].rotation_degrees.lerp(br[i], minf(1.0, 18.0 * dt))
		antebracos[i].rotation_degrees = antebracos[i].rotation_degrees.lerp(ab[i], v)
		pernas[i].rotation_degrees = pernas[i].rotation_degrees.lerp(pe[i], v)
	_aplicar_ossos()
	# elemento ativo: gema brilha + aura colorida no chão
	for e in range(1, 5):
		var ativo := l.elemento == e
		_mats_gema[e - 1].emission_energy_multiplier = (3.0 + sin(tempo * 8.0)) if ativo else 0.3
		gemas[e - 1].visible = ativo
		gemas[e - 1].scale = Vector3.ONE * (1.4 + 0.2 * sin(tempo * 8.0))
	var ma := aura.material_override as StandardMaterial3D
	if l.elemento > 0:
		ma.albedo_color = Color(CORES_ELEM[l.elemento], 0.35 + 0.15 * sin(tempo * 6.0))
		aura.scale = Vector3.ONE * (1.0 + 0.08 * sin(tempo * 4.0))
	else:
		ma.albedo_color.a = 0.0
	if l.acao == "ar":
		ma.albedo_color = Color(CORES_ELEM[2], 0.3)
		var r2: float = l.kit.h2.raio + (1.0 if l.elemento == 2 else 0.0)
		aura.scale = Vector3.ONE * r2 / 1.25


func _pose(nome: String, euler_graus: Vector3) -> void:
	esq.set_bone_pose_rotation(_ossos[nome], _rep[nome] * Quaternion.from_euler(euler_graus * (PI / 180.0)))


## Converte os alvos (convenção da versão provisória: x = balanço para a frente, z = abrir o braço) nos ossos.
## Eixos locais medidos no rig: braço/antebraço: Z = frente/trás (esquerdo +, direito -), X = abrir/fechar;
## coxa: X = frente; espinha: X = inclinar para a frente, Y = girar.
func _aplicar_ossos() -> void:
	var lean := -tronco.rotation_degrees.x
	var giro := tronco.rotation_degrees.y
	_pose("Spine", Vector3(lean * 0.5, giro * 0.5, 0))
	_pose("Spine2", Vector3(lean * 0.5, giro * 0.5, 0))
	for i in 2:
		var lado := "Left" if i == 0 else "Right"
		var sinal := 1.0 if i == 0 else -1.0
		var b := bracos[i].rotation_degrees
		var ab := antebracos[i].rotation_degrees
		var abrir := (-b.z if i == 0 else b.z)    # >0 = para fora
		_pose(lado + "Arm", Vector3(-abrir, 0, sinal * b.x))
		_pose(lado + "ForeArm", Vector3(0, 0, sinal * ab.x))
		_pose(lado + "UpLeg", Vector3(pernas[i].rotation_degrees.x, 0, 0))
