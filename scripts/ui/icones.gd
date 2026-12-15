class_name Icones
extends RefCounted
## Ícones de traço grosso, desenhados em código (nítidos em qualquer resolução, sem imagens).
## Coordenadas em -1..1, escaladas para o tamanho pedido. Pontas e junções arredondadas.

const KIT := {
	"tanuki": ["estilingue", "fumaca", "ricochete", "dash", "bomba"],
	"pantera": ["espada", "investida", "cabo", "esquiva", "golpe_carregado"],
	"golem": ["soco", "terra", "ar", "agua", "fogo"],
	"arqueiro": ["arco", "tres_flechas", "adaga", "salto", "chuva"],
	"kabuto": ["palmas", "tachiai", "agarrao", "quitina", "yokozuna"],
	"saru": ["bastao_combo", "defesa_giratoria", "bastao_extensivel", "salto_bastao", "bastao_colossal"],
}


## Arte pronta dos botões de habilidade (já traz moldura). Só o guerreiro (Pantera) tem por enquanto.
const ARTE := {"pantera": ["espada", "investida", "cabo", "esquiva", "ultimate"]}
static var _arte_cache := {}


static func arte_do_kit(kit_id: String, i: int) -> Texture2D:
	if not ARTE.has(kit_id):
		return null
	var nome: String = ARTE[kit_id][i]
	if not _arte_cache.has(nome):
		_arte_cache[nome] = load("res://assets/ui/guerreiro/%s.png" % nome)
	return _arte_cache[nome]


static func do_kit(kit_id: String, i: int) -> String:
	return KIT.get(kit_id, KIT["pantera"])[i]


static func _l(ci: CanvasItem, c: Vector2, s: float, pts: Array, cor: Color, w: float, fechar := false) -> void:
	var p := PackedVector2Array()
	for q in pts:
		p.append(c + Vector2(q[0], q[1]) * s)
	if fechar:
		p.append(p[0])
	ci.draw_polyline(p, cor, w, true)
	for q in p:
		ci.draw_circle(q, w * 0.5, cor)


static func _arco(ci: CanvasItem, c: Vector2, s: float, centro: Vector2, r: float, a0: float, a1: float, cor: Color, w: float) -> void:
	ci.draw_arc(c + centro * s, r * s, deg_to_rad(a0), deg_to_rad(a1), 24, cor, w, true)
	for a in [a0, a1]:
		ci.draw_circle(c + centro * s + Vector2(cos(deg_to_rad(a)), sin(deg_to_rad(a))) * r * s, w * 0.5, cor)


static func _ponta(ci: CanvasItem, c: Vector2, s: float, de: Vector2, para: Vector2, cor: Color, w: float, tam := 0.32) -> void:
	_l(ci, c, s, [[de.x, de.y], [para.x, para.y]], cor, w)
	var d := (para - de).normalized()
	var n := Vector2(-d.y, d.x)
	var a := para - d * tam + n * tam * 0.8
	var b := para - d * tam - n * tam * 0.8
	_l(ci, c, s, [[a.x, a.y], [para.x, para.y], [b.x, b.y]], cor, w)


## Desenha o ícone `nome` centrado em `c`, ocupando ~`tam` pixels.
static func desenhar(ci: CanvasItem, nome: String, c: Vector2, tam: float, cor: Color, w := -1.0) -> void:
	var s := tam * 0.5
	if w < 0.0:
		w = maxf(2.5, tam * 0.11)
	match nome:
		"arco":
			_arco(ci, c, s, Vector2(-0.55, 0.0), 0.95, -62, 62, cor, w)
			_l(ci, c, s, [[-0.1, -0.84], [-0.1, 0.84]], cor, w * 0.55)
			_ponta(ci, c, s, Vector2(-0.75, 0.55), Vector2(0.85, -0.55), cor, w * 0.85)
		"adaga":
			_l(ci, c, s, [[-0.18, 0.18], [0.62, -0.62], [0.08, 0.28]], cor, w, true)
			_l(ci, c, s, [[-0.42, -0.02], [0.02, 0.42]], cor, w)
			_l(ci, c, s, [[-0.2, 0.2], [-0.66, 0.66]], cor, w)
		"espada":
			_l(ci, c, s, [[-0.25, 0.25], [0.7, -0.7], [0.0, 0.35]], cor, w, true)
			_l(ci, c, s, [[-0.55, -0.05], [0.05, 0.55]], cor, w)
			_l(ci, c, s, [[-0.27, 0.27], [-0.72, 0.72]], cor, w)
		"tres_flechas":
			for k in [-0.42, 0.0, 0.42]:
				_ponta(ci, c, s, Vector2(-0.78, 0.38 + k), Vector2(0.78, -0.12 + k * 0.4), cor, w * 0.8, 0.26)
		"salto":
			ci.draw_circle(c + Vector2(0.32, -0.66) * s, 0.17 * s, cor)
			_l(ci, c, s, [[0.2, -0.42], [-0.05, 0.1]], cor, w)
			_l(ci, c, s, [[-0.3, -0.2], [0.08, -0.32], [0.42, -0.1]], cor, w * 0.85)
			_l(ci, c, s, [[-0.05, 0.1], [0.32, 0.32], [0.18, 0.74]], cor, w * 0.85)
			_l(ci, c, s, [[-0.05, 0.1], [-0.38, 0.36], [-0.7, 0.26]], cor, w * 0.85)
			_l(ci, c, s, [[-0.92, -0.18], [-0.6, -0.18]], cor, w * 0.6)
			_l(ci, c, s, [[-0.96, 0.08], [-0.7, 0.08]], cor, w * 0.6)
		"chuva":
			for k in [[-0.48, -0.55, 0.45], [0.0, -0.8, 0.75], [0.48, -0.55, 0.45]]:
				_ponta(ci, c, s, Vector2(k[0], k[1]), Vector2(k[0], k[2]), cor, w * 0.85, 0.24)
			_l(ci, c, s, [[-0.7, 0.88], [0.7, 0.88]], cor, w * 0.6)
		"investida":
			_ponta(ci, c, s, Vector2(-0.35, 0.0), Vector2(0.85, 0.0), cor, w, 0.34)
			_l(ci, c, s, [[-0.9, -0.38], [-0.45, -0.38]], cor, w * 0.65)
			_l(ci, c, s, [[-0.95, 0.0], [-0.6, 0.0]], cor, w * 0.65)
			_l(ci, c, s, [[-0.9, 0.38], [-0.45, 0.38]], cor, w * 0.65)
		"cabo":
			ci.draw_arc(c + Vector2(0.38, 0.0) * s, 0.26 * s, 0, TAU, 20, cor, w, true)
			_l(ci, c, s, [[0.12, 0.0], [-0.55, 0.0]], cor, w * 1.15)
			_l(ci, c, s, [[-0.55, -0.4], [-0.55, 0.4]], cor, w)
			_l(ci, c, s, [[0.78, -0.52], [0.92, -0.72]], cor, w * 0.6)
			_l(ci, c, s, [[0.8, 0.52], [0.94, 0.72]], cor, w * 0.6)
			_l(ci, c, s, [[0.86, 0.0], [1.0, 0.0]], cor, w * 0.6)
		"esquiva":
			_ponta(ci, c, s, Vector2(0.0, 0.2), Vector2(0.88, 0.2), cor, w * 0.85, 0.28)
			_ponta(ci, c, s, Vector2(0.0, 0.2), Vector2(-0.88, 0.2), cor, w * 0.85, 0.28)
			ci.draw_circle(c + Vector2(0.0, -0.55) * s, 0.17 * s, cor)
			_l(ci, c, s, [[0.0, -0.35], [0.0, 0.05]], cor, w * 0.85)
		"golpe_carregado":
			_l(ci, c, s, [[0.0, 0.5], [0.0, -0.78]], cor, w * 1.1)
			_l(ci, c, s, [[-0.32, 0.38], [0.32, 0.38]], cor, w)
			_l(ci, c, s, [[0.0, 0.5], [0.0, 0.82]], cor, w)
			for a in [-150.0, -30.0, -90.0, 200.0, -20.0]:
				var d := Vector2(cos(deg_to_rad(a)), sin(deg_to_rad(a)))
				_l(ci, c, s, [[d.x * 0.62, d.y * 0.62 - 0.1], [d.x * 0.9, d.y * 0.9 - 0.1]], cor, w * 0.55)
		"soco":
			_l(ci, c, s, [[-0.6, -0.3], [0.5, -0.3], [0.62, -0.1], [0.62, 0.45], [0.35, 0.72], [-0.45, 0.72], [-0.6, 0.5]], cor, w, true)
			for x in [-0.28, 0.06, 0.38]:
				_l(ci, c, s, [[x, -0.3], [x, 0.08]], cor, w * 0.7)
			_l(ci, c, s, [[-0.6, 0.12], [-0.15, 0.12]], cor, w * 0.7)
		"terra":
			_l(ci, c, s, [[-0.9, 0.62], [-0.32, -0.28], [-0.05, 0.1], [0.36, -0.62], [0.9, 0.62]], cor, w, true)
			_l(ci, c, s, [[0.36, -0.62], [0.2, -0.2], [0.42, -0.08]], cor, w * 0.6)
		"ar":
			_arco(ci, c, s, Vector2.ZERO, 0.72, 200, 470, cor, w)
			_arco(ci, c, s, Vector2.ZERO, 0.42, 30, 300, cor, w * 0.85)
			ci.draw_circle(c, w * 0.7, cor)
		"agua":
			for y in [-0.32, 0.18]:
				var pts := []
				for i in 9:
					var x := -0.85 + i * 0.2125
					pts.append([x, y + sin(i * 0.9) * 0.18])
				_l(ci, c, s, pts, cor, w)
			_l(ci, c, s, [[-0.5, 0.62], [0.5, 0.62]], cor, w * 0.6)
		"fogo":
			_l(ci, c, s, [[0.0, 0.85], [-0.48, 0.6], [-0.62, 0.15], [-0.38, -0.3], [-0.2, 0.0], [-0.05, -0.55], [0.12, -0.9],
				[0.28, -0.4], [0.45, -0.55], [0.62, 0.05], [0.5, 0.6]], cor, w, true)
			_l(ci, c, s, [[0.0, 0.62], [-0.18, 0.35], [0.0, 0.02], [0.18, 0.35]], cor, w * 0.65, true)
		"palmas":
			# duas palmas abertas empurrando para a frente
			for dx in [-0.42, 0.42]:
				_l(ci, c, s, [[dx - 0.28, 0.75], [dx - 0.28, -0.25], [dx - 0.16, -0.62], [dx + 0.16, -0.62], [dx + 0.28, -0.3], [dx + 0.28, 0.75]], cor, w, false)
				_l(ci, c, s, [[dx - 0.28, -0.05], [dx - 0.45, -0.25]], cor, w * 0.7)
			_l(ci, c, s, [[-0.95, -0.85], [-0.75, -0.85]], cor, w * 0.6)
			_l(ci, c, s, [[0.75, -0.85], [0.95, -0.85]], cor, w * 0.6)
		"tachiai":
			# chifre de besouro avançando
			_l(ci, c, s, [[-0.25, 0.55], [0.35, 0.55], [0.55, 0.2], [0.55, -0.15]], cor, w)
			_l(ci, c, s, [[0.55, -0.15], [0.85, -0.55]], cor, w)
			_l(ci, c, s, [[0.55, -0.15], [0.3, -0.55]], cor, w * 0.85)
			_l(ci, c, s, [[-0.25, 0.55], [-0.25, 0.1], [0.2, -0.1], [0.55, -0.15]], cor, w * 0.85)
			_l(ci, c, s, [[-0.95, -0.2], [-0.55, -0.2]], cor, w * 0.6)
			_l(ci, c, s, [[-0.98, 0.15], [-0.6, 0.15]], cor, w * 0.6)
			_l(ci, c, s, [[-0.95, 0.5], [-0.55, 0.5]], cor, w * 0.6)
		"agarrao":
			# dois braços fechando em volta (abraço do yorikiri)
			_arco(ci, c, s, Vector2(0.0, 0.05), 0.62, 200, 340, cor, w)
			_arco(ci, c, s, Vector2(0.0, 0.25), 0.5, 20, 160, cor, w)
			_l(ci, c, s, [[-0.58, -0.17], [-0.2, 0.05]], cor, w * 0.85)
			_l(ci, c, s, [[0.58, -0.17], [0.2, 0.05]], cor, w * 0.85)
			ci.draw_circle(c + Vector2(0.0, -0.05) * s, 0.16 * s, cor)
		"quitina":
			# carapaça fechada: élitros com a linha do meio
			_l(ci, c, s, [[0.0, -0.8], [0.55, -0.55], [0.75, 0.05], [0.5, 0.65], [0.0, 0.85], [-0.5, 0.65], [-0.75, 0.05], [-0.55, -0.55]], cor, w, true)
			_l(ci, c, s, [[0.0, -0.8], [0.0, 0.85]], cor, w * 0.75)
			_l(ci, c, s, [[-0.35, -0.2], [-0.45, 0.3]], cor, w * 0.5)
			_l(ci, c, s, [[0.35, -0.2], [0.45, 0.3]], cor, w * 0.5)
		"yokozuna":
			# chifre grande do kabuto (forquilha) sobre a faixa do mawashi
			_l(ci, c, s, [[0.0, 0.25], [0.0, -0.45]], cor, w * 1.3)
			_l(ci, c, s, [[0.0, -0.45], [-0.45, -0.8], [-0.62, -0.6]], cor, w)
			_l(ci, c, s, [[0.0, -0.45], [0.45, -0.8], [0.62, -0.6]], cor, w)
			_l(ci, c, s, [[-0.8, 0.45], [0.8, 0.45]], cor, w * 1.2)
			_l(ci, c, s, [[-0.2, 0.45], [-0.3, 0.88]], cor, w * 0.8)
			_l(ci, c, s, [[0.2, 0.45], [0.3, 0.88]], cor, w * 0.8)
		"estilingue":
			# forquilha do estilingue com o elástico puxado e a pedra
			_l(ci, c, s, [[0.0, 0.85], [0.0, 0.05]], cor, w * 1.2)
			_l(ci, c, s, [[0.0, 0.05], [-0.42, -0.7]], cor, w * 1.1)
			_l(ci, c, s, [[0.0, 0.05], [0.42, -0.7]], cor, w * 1.1)
			_l(ci, c, s, [[-0.42, -0.62], [0.0, 0.55], [0.42, -0.62]], cor, w * 0.55)
			ci.draw_circle(c + Vector2(0.0, 0.55) * s, 0.14 * s, cor)
		"fumaca":
			# nuvem de fumaça: três bolhas sobre a cápsula
			_arco(ci, c, s, Vector2(-0.35, -0.05), 0.33, 120, 300, cor, w)
			_arco(ci, c, s, Vector2(0.05, -0.32), 0.38, 190, 350, cor, w)
			_arco(ci, c, s, Vector2(0.42, -0.02), 0.32, 240, 420, cor, w)
			_l(ci, c, s, [[-0.62, 0.22], [0.68, 0.22]], cor, w)
			_l(ci, c, s, [[-0.2, 0.55], [0.2, 0.55], [0.2, 0.85], [-0.2, 0.85]], cor, w * 0.8, true)
		"ricochete":
			# trajeto que bate na parede e volta
			_l(ci, c, s, [[-0.85, 0.7], [0.55, -0.15], [-0.35, -0.75]], cor, w)
			_l(ci, c, s, [[0.75, -0.9], [0.75, 0.9]], cor, w * 1.2)
			_l(ci, c, s, [[-0.35, -0.75], [-0.05, -0.75]], cor, w * 0.8)
			_l(ci, c, s, [[-0.35, -0.75], [-0.22, -0.48]], cor, w * 0.8)
			ci.draw_circle(c + Vector2(-0.85, 0.7) * s, 0.13 * s, cor)
		"dash":
			# passo rápido: seta curta com rastros
			_l(ci, c, s, [[-0.1, -0.55], [0.45, 0.0], [-0.1, 0.55]], cor, w * 1.2)
			_l(ci, c, s, [[-0.85, 0.0], [0.4, 0.0]], cor, w * 1.2)
			_l(ci, c, s, [[-0.85, -0.35], [-0.4, -0.35]], cor, w * 0.6)
			_l(ci, c, s, [[-0.85, 0.35], [-0.4, 0.35]], cor, w * 0.6)
		"bomba":
			# disco da bomba no chão, com a mão por cima e o aviso tracejado
			_l(ci, c, s, [[-0.62, 0.45], [0.62, 0.45], [0.48, 0.72], [-0.48, 0.72]], cor, w, true)
			_l(ci, c, s, [[-0.25, 0.45], [-0.18, 0.25], [0.18, 0.25], [0.25, 0.45]], cor, w * 0.8)
			_l(ci, c, s, [[-0.45, -0.1], [-0.45, -0.55], [-0.15, -0.75], [0.15, -0.75], [0.35, -0.55], [0.35, -0.1]], cor, w * 0.9)
			_l(ci, c, s, [[-0.45, -0.1], [-0.05, 0.08], [0.35, -0.1]], cor, w * 0.9)
			for dx in [-0.85, 0.85]:
				_l(ci, c, s, [[dx, 0.2], [dx, 0.4]], cor, w * 0.6)
		# ---- Saru (bastão telescópico)
		"bastao_combo":
			# bastão em diagonal com três arcos de varredura
			_l(ci, c, s, [[-0.75, 0.75], [0.75, -0.75]], cor, w)
			_arco(ci, c, s, Vector2(-0.2, 0.2), 0.62, -150, -60, cor, w * 0.55)
			_arco(ci, c, s, Vector2(-0.2, 0.2), 0.9, -150, -60, cor, w * 0.45)
		"defesa_giratoria":
			# bastão girando: dois traços cruzados num círculo aberto à frente
			_l(ci, c, s, [[-0.62, -0.36], [0.62, 0.36]], cor, w)
			_l(ci, c, s, [[-0.36, 0.62], [0.36, -0.62]], cor, w * 0.6)
			_arco(ci, c, s, Vector2.ZERO, 0.88, -150, -30, cor, w * 0.55)
			_arco(ci, c, s, Vector2.ZERO, 0.88, 30, 150, cor, w * 0.55)
		"bastao_extensivel":
			# bastão em segmentos que ficam mais finos, com seta de avanço
			_l(ci, c, s, [[-0.85, 0.0], [-0.25, 0.0]], cor, w * 1.15)
			_l(ci, c, s, [[-0.25, 0.0], [0.25, 0.0]], cor, w * 0.8)
			_ponta(ci, c, s, Vector2(0.25, 0.0), Vector2(0.88, 0.0), cor, w * 0.55, 0.26)
			_l(ci, c, s, [[-0.55, -0.42], [0.1, -0.42]], cor, w * 0.4)
			_l(ci, c, s, [[-0.55, 0.42], [0.1, 0.42]], cor, w * 0.4)
		"salto_bastao":
			# bastão fincado e o arco do salto por cima
			_l(ci, c, s, [[-0.2, 0.85], [-0.45, -0.1]], cor, w)
			_ponta(ci, c, s, Vector2(0.55, -0.05), Vector2(0.75, 0.55), cor, w * 0.7, 0.24)
			_arco(ci, c, s, Vector2(0.15, 0.05), 0.6, -180, -10, cor, w * 0.7)
			_l(ci, c, s, [[-0.85, 0.85], [0.85, 0.85]], cor, w * 0.5)
		"bastao_colossal":
			# bastão gigante descendo sobre a faixa no chão
			_l(ci, c, s, [[-0.75, -0.8], [0.45, 0.45]], cor, w * 1.5)
			_l(ci, c, s, [[-0.9, 0.78], [0.9, 0.78]], cor, w * 0.6)
			_l(ci, c, s, [[0.55, 0.3], [0.85, 0.05]], cor, w * 0.45)
			_l(ci, c, s, [[0.62, 0.6], [0.95, 0.5]], cor, w * 0.45)
		"gema":
			_l(ci, c, s, [[-0.75, -0.25], [-0.4, -0.7], [0.4, -0.7], [0.75, -0.25], [0.0, 0.8]], cor, w, true)
			_l(ci, c, s, [[-0.75, -0.25], [0.75, -0.25]], cor, w * 0.6)
			_l(ci, c, s, [[-0.25, -0.7], [0.0, -0.25], [0.25, -0.7]], cor, w * 0.6)
			_l(ci, c, s, [[0.0, -0.25], [0.0, 0.8]], cor, w * 0.6)
		"engrenagem":
			for i in 8:
				var a := TAU * i / 8.0
				var d := Vector2(cos(a), sin(a))
				_l(ci, c, s, [[d.x * 0.58, d.y * 0.58], [d.x * 0.86, d.y * 0.86]], cor, w * 1.5)
			ci.draw_arc(c, 0.6 * s, 0, TAU, 32, cor, w * 1.2, true)
			ci.draw_arc(c, 0.24 * s, 0, TAU, 20, cor, w, true)
		"pausa":
			_l(ci, c, s, [[-0.3, -0.6], [-0.3, 0.6]], cor, w * 1.5)
			_l(ci, c, s, [[0.3, -0.6], [0.3, 0.6]], cor, w * 1.5)
		"tela_cheia":
			_l(ci, c, s, [[-0.62, -0.62], [0.62, -0.62], [0.62, 0.62], [-0.62, 0.62]], cor, w, true)
		"tela_cheia_ativa":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-0.48, -0.48) * s, c + Vector2(0.48, -0.48) * s,
				c + Vector2(0.48, 0.48) * s, c + Vector2(-0.48, 0.48) * s]), cor)
		"voltar":
			_ponta(ci, c, s, Vector2(0.7, 0.0), Vector2(-0.7, 0.0), cor, w, 0.4)
		"fechar":
			_l(ci, c, s, [[-0.55, -0.55], [0.55, 0.55]], cor, w)
			_l(ci, c, s, [[0.55, -0.55], [-0.55, 0.55]], cor, w)
		_:
			ci.draw_arc(c, 0.6 * s, 0, TAU, 24, cor, w, true)
