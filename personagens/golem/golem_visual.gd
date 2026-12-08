extends VisualBase
## Golem Elemental (Tanque) — MODELO E ANIMAÇÃO PROVISÓRIOS, gerados em código a partir de
## docs/referencias/golem_elemental.png. Substitua golem_visual.tscn pelo modelo final.
## Gemas do peito = elementos: âmbar Terra, azul Ar, ciano Água, vermelho Fogo.

const PEDRA := Color("e4e1ec")
const PEDRA_SOMBRA := Color("c9c5d6")
const MUSGO := Color("7fb23a")
const CORDA := Color("7a4a2a")
const CORES_ELEM := [Color(1, 1, 1), Color("f0a020"), Color("4aa0ff"), Color("30e0e0"), Color("ff3a20")]

var corpo: Node3D
var cabeca: Node3D
var bracos: Array[Node3D] = []
var antebracos: Array[Node3D] = []
var pernas: Array[Node3D] = []
var gemas: Array[MeshInstance3D] = []
var aura: MeshInstance3D
var bola_agua: MeshInstance3D
var chamas: Node3D
var _mats_gema: Array[StandardMaterial3D] = []


func _ready() -> void:
	var C := Estilo.Contorno.RADIAL
	var w := 0.035
	corpo = pivo(self, "Corpo", Vector3(0, 1.45, 0))
	# tronco largo facetado
	Estilo.peca(corpo, Estilo.esfera(0.82, 7, 4, 0.85), PEDRA, Vector3(0, 0.15, 0), Vector3(0, 0, 0), C, w, 0.12)
	Estilo.peca(corpo, Estilo.caixa(0.8, 0.35, 0.6), PEDRA_SOMBRA, Vector3(0, -0.6, 0.02), Vector3.ZERO, Estilo.Contorno.CAIXA, w)
	Estilo.peca(corpo, Estilo.esfera(0.55, 6, 3, 0.5), MUSGO, Vector3(0, 0.62, 0.1), Vector3.ZERO, Estilo.Contorno.NENHUM, 0, 0.1)
	# gemas (frente = -Z)
	var pos_gema := [Vector3.ZERO, Vector3(0.42, 0.25, -0.62), Vector3(0, 0.55, -0.6), Vector3(-0.42, 0.25, -0.62), Vector3(0, -0.15, -0.72)]
	for e in range(1, 5):
		var g := Estilo.peca(corpo, Estilo.esfera(0.09, 4, 2, 1.4), CORES_ELEM[e], pos_gema[e], Vector3(90, 0, 0))
		var m := StandardMaterial3D.new()
		m.albedo_color = CORES_ELEM[e]
		m.emission_enabled = true
		m.emission = CORES_ELEM[e]
		m.emission_energy_multiplier = 0.3
		g.material_override = m
		gemas.append(g)
		_mats_gema.append(m)
	# cabeça em cunha (ponta para baixo)
	cabeca = pivo(corpo, "Cabeca", Vector3(0, 0.78, -0.05))
	Estilo.peca(cabeca, Estilo.prisma(0.75, 0.45, 0.5), PEDRA, Vector3(0, 0.18, 0), Vector3(0, 0, 180), Estilo.Contorno.CAIXA, w)
	Estilo.peca(cabeca, Estilo.caixa(0.72, 0.06, 0.46), MUSGO, Vector3(0, 0.42, 0))
	for x in [-0.09, 0.09]:
		var olho := Estilo.peca(cabeca, Estilo.esfera(0.035, 5, 3), Color(1, 1, 0.9), Vector3(x, 0.22, -0.2))
		olho.material_override = Estilo.material(Color(1, 1, 0.85), Estilo.Contorno.NENHUM, 0, 1.5)
	# braços: ombro esférico, braço fino, antebraço/punho gigante apoiado no chão
	for lado in [-1.0, 1.0]:
		var x: float = lado
		var b := pivo(corpo, "Braco" + ("D" if x > 0 else "E"), Vector3(0.95 * x, 0.38, 0))
		Estilo.peca(b, Estilo.esfera(0.33, 7, 4), PEDRA, Vector3.ZERO, Vector3.ZERO, C, w, 0.04)
		Estilo.peca(b, Estilo.cilindro(0.12, 0.12, 0.25, 6), CORDA, Vector3(0.0, -0.33, 0), Vector3.ZERO, Estilo.Contorno.CILINDRO, 0.02)
		Estilo.peca(b, Estilo.cilindro(0.1, 0.1, 0.55, 6), PEDRA, Vector3(0.1 * x, -0.5, 0), Vector3(0, 0, 10 * x), Estilo.Contorno.CILINDRO, w)
		var ab := pivo(b, "Antebraco", Vector3(0.15 * x, -0.78, 0))
		Estilo.peca(ab, Estilo.esfera(0.13, 6, 3), PEDRA, Vector3.ZERO)
		Estilo.peca(ab, Estilo.cilindro(0.33, 0.4, 0.85, 5), PEDRA, Vector3(0.08 * x, -0.45, 0), Vector3(0, 18, 0), Estilo.Contorno.CILINDRO, w, 0.06)
		Estilo.peca(ab, Estilo.caixa(0.3, 0.12, 0.2), MUSGO, Vector3(0.12 * x, -0.12, -0.18), Vector3(20, 0, 0))
		# punho com dedos
		Estilo.peca(ab, Estilo.caixa(0.7, 0.35, 0.62), PEDRA_SOMBRA, Vector3(0.08 * x, -0.98, -0.05), Vector3.ZERO, Estilo.Contorno.CAIXA, w, 0.04)
		for f in 3:
			Estilo.peca(ab, Estilo.caixa(0.2, 0.2, 0.22), PEDRA, Vector3(0.08 * x + (f - 1) * 0.22, -1.12, -0.32), Vector3.ZERO, Estilo.Contorno.CAIXA, 0.02, 0.02)
		bracos.append(b)
		antebracos.append(ab)
	# pernas curtas segmentadas
	for lado in [-1.0, 1.0]:
		var p := pivo(self, "Perna" + ("D" if lado > 0 else "E"), Vector3(0.36 * lado, 0.9, 0))
		for s in 3:
			Estilo.peca(p, Estilo.cilindro(0.2, 0.22, 0.24, 6), PEDRA if s % 2 == 0 else PEDRA_SOMBRA, Vector3(0, -0.12 - s * 0.26, 0), Vector3.ZERO, Estilo.Contorno.CILINDRO, w, 0.03)
		Estilo.peca(p, Estilo.caixa(0.36, 0.16, 0.45), PEDRA, Vector3(0, -0.82, -0.06), Vector3.ZERO, Estilo.Contorno.CAIXA, w)
		Estilo.peca(p, Estilo.cilindro(0.21, 0.21, 0.05, 6), MUSGO, Vector3(0, -0.25, 0))
		pernas.append(p)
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
	bola_agua.position = Vector3(0, 1.1, -1.2)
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
	var corpo_y := 1.45 + absf(passo) * 0.08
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
		corpo_y = 0.9
	var v := minf(1.0, 14.0 * dt)
	corpo.rotation_degrees = corpo.rotation_degrees.lerp(Vector3(corpo_rx, corpo_ry, 0), v)
	corpo.position.y = lerpf(corpo.position.y, corpo_y, v)
	for i in 2:
		bracos[i].rotation_degrees = bracos[i].rotation_degrees.lerp(br[i], minf(1.0, 18.0 * dt))
		antebracos[i].rotation_degrees = antebracos[i].rotation_degrees.lerp(ab[i], v)
		pernas[i].rotation_degrees = pernas[i].rotation_degrees.lerp(pe[i], v)
	# elemento ativo: gema brilha + aura colorida no chão
	for e in range(1, 5):
		var ativo := l.elemento == e
		_mats_gema[e - 1].emission_energy_multiplier = (3.0 + sin(tempo * 8.0)) if ativo else 0.3
		gemas[e - 1].scale = Vector3.ONE * (1.6 if ativo else 1.0)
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
