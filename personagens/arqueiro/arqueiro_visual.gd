extends VisualBase
## Arqueiro (Lebre) — MODELO E ANIMAÇÃO PROVISÓRIOS, gerados em código a partir de
## docs/referencias/arqueiro_lebre.png. Substitua arqueiro_visual.tscn pelo modelo final.

const PELO := Color("c98d55")
const PELO_CLARO := Color("f1dcc0")
const PRETO := Color("26232a")
const VERDE := Color("3f7a3a")
const VERDE_ESC := Color("2f5f2d")
const OURO := Color("d6a638")
const COURO := Color("6b4529")
const BOTA := Color("5a463a")

var corpo: Node3D
var cabeca: Node3D
var orelhas: Array[Node3D] = []
var braco_arco: Node3D
var braco_corda: Node3D
var pernas: Array[Node3D] = []
var arco: Node3D
var flecha_mao: Node3D
var adaga: Node3D
var capa: Node3D


func _ready() -> void:
	var C := Estilo.Contorno.CAIXA
	var w := 0.018
	# pernas
	for lado in [-1.0, 1.0]:
		var p := pivo(self, "Perna" + ("D" if lado > 0 else "E"), Vector3(0.11 * lado, 0.78, 0))
		Estilo.peca(p, Estilo.cilindro(0.065, 0.075, 0.6, 6), PRETO, Vector3(0, -0.3, 0), Vector3.ZERO, Estilo.Contorno.CILINDRO, w)
		Estilo.peca(p, Estilo.cilindro(0.1, 0.1, 0.26, 6), BOTA, Vector3(0, -0.62, 0), Vector3.ZERO, Estilo.Contorno.CILINDRO, w)
		Estilo.peca(p, Estilo.cilindro(0.11, 0.11, 0.05, 6), OURO, Vector3(0, -0.5, 0))
		Estilo.peca(p, Estilo.caixa(0.16, 0.08, 0.24), BOTA, Vector3(0, -0.74, -0.05), Vector3.ZERO, C, w)
		pernas.append(p)
	corpo = pivo(self, "Corpo", Vector3(0, 0.78, 0))
	# tronco: roupa preta + túnica verde com borda dourada
	Estilo.peca(corpo, Estilo.cilindro(0.17, 0.15, 0.5, 6), PRETO, Vector3(0, 0.32, 0), Vector3.ZERO, Estilo.Contorno.CILINDRO, w)
	Estilo.peca(corpo, Estilo.caixa(0.36, 0.42, 0.24), VERDE, Vector3(0, 0.27, -0.01), Vector3.ZERO, C, w)
	Estilo.peca(corpo, Estilo.caixa(0.38, 0.05, 0.26), OURO, Vector3(0, 0.07, -0.01))
	Estilo.peca(corpo, Estilo.caixa(0.38, 0.06, 0.26), COURO, Vector3(0, 0.12, -0.01))
	Estilo.peca(corpo, Estilo.cilindro(0.035, 0.035, 0.02, 8), OURO, Vector3(0, 0.12, -0.14), Vector3(90, 0, 0))
	Estilo.peca(corpo, Estilo.caixa(0.05, 0.55, 0.02), COURO, Vector3(0, 0.3, -0.135), Vector3(0, 0, 38))   # faixa cruzada
	Estilo.peca(corpo, Estilo.caixa(0.05, 0.55, 0.02), COURO, Vector3(0, 0.3, 0.125), Vector3(0, 0, -38))
	# capa curta nas costas
	capa = pivo(corpo, "Capa", Vector3(0, 0.5, 0.12))
	Estilo.peca(capa, Estilo.caixa(0.42, 0.38, 0.03), VERDE_ESC, Vector3(0, -0.18, 0.02), Vector3(8, 0, 0), C, w)
	Estilo.peca(capa, Estilo.caixa(0.43, 0.04, 0.035), OURO, Vector3(0, -0.37, 0.05), Vector3(8, 0, 0))
	# aljava
	var alj := pivo(corpo, "Aljava", Vector3(-0.08, 0.35, 0.18))
	alj.rotation_degrees = Vector3(0, 0, -25)
	Estilo.peca(alj, Estilo.cilindro(0.07, 0.06, 0.42, 6), COURO, Vector3.ZERO, Vector3.ZERO, Estilo.Contorno.CILINDRO, w)
	Estilo.peca(alj, Estilo.cilindro(0.075, 0.075, 0.04, 6), OURO, Vector3(0, 0.18, 0))
	for i in 3:
		Estilo.peca(alj, Estilo.prisma(0.06, 0.12, 0.02), Color(0.95, 0.93, 0.88), Vector3((i - 1) * 0.035, 0.29, 0))
	# adaga na cintura
	adaga = pivo(corpo, "Adaga", Vector3(0.16, 0.08, -0.06))
	Estilo.peca(adaga, Estilo.caixa(0.03, 0.1, 0.03), COURO, Vector3.ZERO)
	Estilo.peca(adaga, Estilo.prisma(0.05, 0.2, 0.015), Color("c9d0da"), Vector3(0, -0.15, 0), Vector3(180, 0, 0), C, 0.01)
	# cabeça de lebre
	cabeca = pivo(corpo, "Cabeca", Vector3(0, 0.62, 0))
	Estilo.peca(cabeca, Estilo.esfera(0.19, 6, 4, 1.05), PELO, Vector3(0, 0.13, 0), Vector3.ZERO, Estilo.Contorno.RADIAL, w, 0.03)
	Estilo.peca(cabeca, Estilo.esfera(0.1, 6, 3, 0.8), PELO_CLARO, Vector3(0, 0.07, -0.13))
	for x in [-0.075, 0.075]:
		Estilo.peca(cabeca, Estilo.esfera(0.05, 6, 3), Color(1, 1, 1), Vector3(x, 0.17, -0.155))
		Estilo.peca(cabeca, Estilo.esfera(0.028, 5, 3), PRETO, Vector3(x, 0.17, -0.2))
		Estilo.peca(cabeca, Estilo.caixa(0.08, 0.02, 0.02), PRETO, Vector3(x, 0.235, -0.18), Vector3(0, 0, -20 * signf(x)))
	Estilo.peca(cabeca, Estilo.esfera(0.02, 5, 3), PRETO, Vector3(0, 0.1, -0.22))
	for lado in [-1.0, 1.0]:
		var o := pivo(cabeca, "Orelha", Vector3(0.08 * lado, 0.28, 0.02))
		Estilo.peca(o, Estilo.esfera(0.06, 5, 3, 4.0), PELO, Vector3(0, 0.22, 0), Vector3.ZERO, Estilo.Contorno.RADIAL, w)
		Estilo.peca(o, Estilo.esfera(0.035, 5, 3, 5.0), PELO_CLARO, Vector3(0, 0.22, -0.035))
		o.rotation_degrees = Vector3(0, 0, -8 * lado)
		orelhas.append(o)
	orelhas[1].rotation_degrees = Vector3(0, 0, -55)   # orelha dobrada, como na referência
	# braços
	braco_arco = pivo(corpo, "BracoE", Vector3(-0.22, 0.5, 0))
	braco_corda = pivo(corpo, "BracoD", Vector3(0.22, 0.5, 0))
	for b in [braco_arco, braco_corda]:
		Estilo.peca(b, Estilo.cilindro(0.05, 0.05, 0.42, 6), PRETO, Vector3(0, -0.21, 0), Vector3.ZERO, Estilo.Contorno.CILINDRO, w)
		Estilo.peca(b, Estilo.cilindro(0.065, 0.065, 0.14, 6), VERDE, Vector3(0, -0.3, 0))
		Estilo.peca(b, Estilo.cilindro(0.07, 0.07, 0.03, 6), OURO, Vector3(0, -0.37, 0))
		Estilo.peca(b, Estilo.esfera(0.06, 5, 3), Color("6a4a35"), Vector3(0, -0.46, 0))
	# arco recurvo na mão esquerda
	arco = pivo(braco_arco, "Arco", Vector3(0, -0.46, 0))
	var pts := []
	for i in 7:
		var a := lerpf(-1.0, 1.0, float(i) / 6.0)
		pts.append(Vector3(0, a * 0.45, -0.18 + 0.18 * (1.0 - a * a) - (0.06 * a * a * a * a)))
	for i in 6:
		var a3: Vector3 = pts[i]
		var b3: Vector3 = pts[i + 1]
		var m := (a3 + b3) * 0.5
		var seg := Estilo.peca(arco, Estilo.caixa(0.04, a3.distance_to(b3) + 0.02, 0.05), VERDE if i in [0, 5] else COURO, m, Vector3.ZERO, C, 0.01)
		seg.look_at_from_position(m, b3, Vector3.FORWARD)
		seg.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	Estilo.peca(arco, Estilo.cilindro(0.035, 0.035, 0.06, 6), OURO, Vector3(0, 0.0, 0))
	var corda := Estilo.peca(arco, Estilo.caixa(0.008, 0.9, 0.008), Color(0.95, 0.9, 0.7), Vector3(0, 0, -0.02))
	corda.name = "Corda"
	flecha_mao = pivo(arco, "FlechaMao", Vector3(0, 0, 0))
	Estilo.peca(flecha_mao, Estilo.caixa(0.015, 0.015, 0.7), Color("a07850"), Vector3(0, 0, -0.25))
	Estilo.peca(flecha_mao, Estilo.prisma(0.05, 0.08, 0.02), Color("c9d0da"), Vector3(0, 0, -0.62), Vector3(-90, 0, 0))
	flecha_mao.visible = false


func animar(dt: float) -> void:
	var l := lutador
	var t := l.acao_t
	var mov := l.velocidade_vis
	var passo := sin(tempo * 11.0) * minf(1.0, mov)
	var corpo_rx := -6.0 * mov
	var corpo_y := 0.78 + absf(passo) * 0.04
	var corpo_ry := 0.0
	var b_arco := Vector3(-10 + passo * 20.0, 0, -10)
	var b_corda := Vector3(-10 - passo * 20.0, 0, 10)
	var pe := [Vector3(passo * 35.0, 0, 0), Vector3(-passo * 35.0, 0, 0)]
	var arco_rot := Vector3(0, 0, 0)
	flecha_mao.visible = false
	adaga.visible = true
	match l.acao:
		"tiro", "triplo":
			# arco à frente, braço direito puxa a corda
			var h := l.kit.hab(0 if l.acao == "tiro" else 1)
			var k := prog(t, 0.0, h.preparo)
			b_arco = Vector3(90, 0, 0)
			b_corda = Vector3(90, 0, 0).lerp(Vector3(85, 55, 0), k)
			arco_rot = Vector3(-90, 0, 0)
			corpo_ry = 20.0
			flecha_mao.visible = l.fase == "preparo"
			flecha_mao.position.z = 0.25 * k
		"adaga":
			adaga.visible = false
			var k := prog(t, 0, 0.07)
			var k2 := prog(t, 0.07, 0.2)
			b_corda = Vector3(30 + 60 * k + 10 * k2, -40 * k + 80 * k2, 0)
		"salto":
			corpo_y = 0.78 + sin(prog(t, 0, l.kit.h3.duracao) * PI) * 0.15
			corpo_rx = -25.0
			pe = [Vector3(-40, 0, 0), Vector3(30, 0, 0)]
			b_arco = Vector3(-30, 0, -30)
			b_corda = Vector3(-30, 0, 30)
		"chuva":
			# finca os pés e dispara para o alto
			b_arco = Vector3(160, 0, 0)
			b_corda = Vector3(150, 20, 0)
			arco_rot = Vector3(-90, 0, 0)
			corpo_rx = 15.0
			pe = [Vector3(-15, 0, -8), Vector3(15, 0, 8)]
	if l.atordoado_t > 0.0:
		corpo_rx = sin(tempo * 12.0) * 8.0
	if l.morto:
		corpo_rx = 80.0
		corpo_y = 0.4
	var v := minf(1.0, 18.0 * dt)
	corpo.rotation_degrees = corpo.rotation_degrees.lerp(Vector3(corpo_rx, corpo_ry, 0), v)
	corpo.position.y = lerpf(corpo.position.y, corpo_y, v)
	braco_arco.rotation_degrees = braco_arco.rotation_degrees.lerp(b_arco, minf(1.0, 24.0 * dt))
	braco_corda.rotation_degrees = braco_corda.rotation_degrees.lerp(b_corda, minf(1.0, 24.0 * dt))
	arco.rotation_degrees = arco.rotation_degrees.lerp(arco_rot, v)
	for i in 2:
		pernas[i].rotation_degrees = pernas[i].rotation_degrees.lerp(pe[i], v)
	capa.rotation_degrees.x = lerpf(capa.rotation_degrees.x, 25.0 * mov + sin(tempo * 6.0) * 4.0, v)
	orelhas[0].rotation_degrees.x = lerpf(orelhas[0].rotation_degrees.x, 20.0 * mov, v)
