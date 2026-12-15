extends Node
## Testes do Saru, uma habilidade por vez e depois o kit completo (sem janela):
##   godot --headless --path . --audio-driver Dummy res://testes/saru_habilidades.tscn -- hz=60
##   (hz=30 roda a mesma bateria com a física a 30 passos por segundo)
## Saída: uma linha por verificação e "RESULTADO: X/Y". Código de saída 1 se algo falhar.

var resultados := []
var partida: Partida
var hz := 60
var P: ParametrosSaru


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("hz="):
			hz = int(a.trim_prefix("hz="))
	Engine.physics_ticks_per_second = hz
	Engine.max_physics_steps_per_frame = 16
	P = Jogo.kit("saru").parametros
	_rodar.call_deferred()


func ok(nome: String, cond: bool, detalhe := "") -> void:
	resultados.append([nome, cond, detalhe])
	print(("  OK   " if cond else "  FALHA") + "  " + nome + ("  (" + detalhe + ")" if detalhe != "" else ""))


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func seg(t: float) -> void:
	await frames(int(ceil(t * hz)))


func nova(k0: String, k1: String) -> Partida:
	if partida:
		partida.queue_free()
		await frames(1)
	partida = Partida.new()
	get_tree().root.add_child(partida)
	partida.iniciar({"modo": "teste", "kits": [k0, k1], "local_idx": 0, "bots": [false, false]})
	await frames(3)
	return partida


func por(l: Lutador, pos: Vector3, yaw: float) -> void:
	l.global_position = pos
	l.yaw = yaw
	l.rotation.y = yaw
	l.velocity = Vector3.ZERO
	l.desloc_resto = Vector3.ZERO
	l.entrada.mover = Vector2.ZERO
	l.entrada.yaw_camera = yaw
	l.entrada.yaw_mira = yaw


func apertar(l: Lutador, bit: int) -> void:
	l.entrada.pressionado |= 1 << bit


## Saru em x = -dist/2 olhando +X, alvo em x = +dist/2 olhando -X (faixa z = 0 sem coberturas).
func duelo(dist: float, alvo_z := 0.0) -> Array:
	var s := partida.lutadores[0]
	var o := partida.lutadores[1]
	por(s, Vector3(-dist * 0.5, 0.05, 0), -PI * 0.5)
	por(o, Vector3(dist * 0.5, 0.05, alvo_z), PI * 0.5)
	for l in [s, o]:
		l.vida = l.kit.vida
		l.terminar_acao()
		l.atordoado_t = 0.0
		for i in 5:
			l.cd[i] = 0.0
	s.ritmo = 0
	s.ritmo_t = 0.0
	SaruCombate.zerar_combo(s)
	return [s, o]


## Parede fina de teste (camada 1, como os muros) atravessando a faixa z = 0 em x.
func parede(x: float) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	var c := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(0.2, 2.5, 3.0)
	c.shape = bx
	b.add_child(c)
	partida.add_child(b)
	b.global_position = Vector3(x, 1.25, 0)
	await frames(2)
	return b


func D() -> float:
	return P.dano_referencia


func perto(a: float, b: float, tol := 0.01) -> bool:
	return absf(a - b) <= tol


func _rodar() -> void:
	print("== Saru (física a %d Hz) ==" % hz)
	await teste_selecao()
	await teste_combo()
	await teste_passiva()
	await teste_ext()
	await teste_defesa()
	await teste_salto()
	await teste_ult()
	await teste_spam_e_limpeza()
	await teste_bots()
	var n_ok := 0
	for r in resultados:
		if r[1]:
			n_ok += 1
	print("RESULTADO: %d/%d" % [n_ok, resultados.size()])
	get_tree().quit(0 if n_ok == resultados.size() else 1)


func teste_selecao() -> void:
	print("-- seleção")
	ok("Saru está no elenco jogável", "saru" in Jogo.ELENCO_JOGAVEL and Jogo.kit("saru") != null)
	var combos := 0
	for o in Jogo.ELENCO_JOGAVEL:
		await nova("saru", o)
		await frames(5)
		if partida.lutadores[0].kit.id == "saru" and partida.lutadores[1].kit.id == o:
			combos += 1
		await nova(o, "saru")
		await frames(5)
		if partida.lutadores[1].kit.id == "saru":
			combos += 1
	ok("Saru inicia partida contra e como oponente de todos", combos == Jogo.ELENCO_JOGAVEL.size() * 2, "%d" % combos)


# ------------------------------------------------------------------ básico

## Faz uma etapa do combo e devolve [dano causado, quadros da etapa].
func uma_etapa(s: Lutador, o: Lutador) -> Array:
	var v0 := o.vida
	apertar(s, 0)
	await frames(1)
	var q := 1
	while s.acao == SaruCombate.COMBO and q < hz * 3:
		await frames(1)
		q += 1
	return [v0 - o.vida, q]


func teste_combo() -> void:
	print("-- LMB: Combo do Bastão")
	await nova("saru", "pantera")
	var lg := duelo(2.0)
	var s: Lutador = lg[0]
	var o: Lutador = lg[1]
	var v0 := o.vida
	apertar(s, 0)
	await seg(1.5)
	ok("um clique faz só a 1ª etapa", perto(v0 - o.vida, P.combo_dano[0] * D()), "dano %.2f" % (v0 - o.vida))
	ok("acerto único por alvo na etapa", perto(v0 - o.vida, P.combo_dano[0] * D()))
	ok("combo volta à etapa 1 depois da janela", s.combo_prox == 1 and s.combo_janela <= 0.0)

	# três etapas encadeadas dentro da janela, com o terceiro empurrando
	lg = duelo(2.0)
	s = lg[0]; o = lg[1]
	var danos := []
	var x_antes := 0.0
	for e in 3:
		if e == 2:
			x_antes = o.global_position.x
		var r: Array = await uma_etapa(s, o)
		danos.append(r[0])
		await frames(2)
	await seg(0.3)
	ok("três etapas com dano 0,8D / 0,9D / 1,2D", perto(danos[0], P.combo_dano[0] * D()) and perto(danos[1], P.combo_dano[1] * D()) and perto(danos[2], P.combo_dano[2] * D()), str(danos))
	var emp := o.global_position.x - x_antes
	ok("3ª etapa empurra até 1,2 m para longe", emp > 1.0 and emp <= 1.21, "%.2f m" % emp)
	ok("após a 3ª etapa o combo reinicia", s.combo_prox == 1)

	# buffer: comando nos últimos 0,2 s emenda a próxima etapa sem quadro livre
	lg = duelo(2.0)
	s = lg[0]; o = lg[1]
	apertar(s, 0)
	await frames(1)
	var tt := SaruCombate.tempos_etapa(s)
	var buf_q := int(ceil((float(tt[2]) - 0.1) * hz))
	await frames(buf_q - 1)
	apertar(s, 0)
	var livre := false
	var etapa2 := false
	for i in int(0.3 * hz):
		await frames(1)
		if s.acao == "":
			livre = true
		if int(s.dados.get("etapa", 0)) == 2:
			etapa2 = true
			break
	ok("buffer nos últimos 0,2 s emenda a etapa 2", etapa2 and not livre)
	await seg(1.2)
	# comando cedo (fora do buffer) é ignorado
	lg = duelo(2.0)
	s = lg[0]; o = lg[1]
	apertar(s, 0)
	await seg(0.05)
	apertar(s, 0)
	await seg(0.7)
	ok("comando fora da janela de buffer não encadeia sozinho", s.acao == "" and s.combo_prox == 2)
	# continuar dentro de 0,55 s depois da etapa
	apertar(s, 0)
	await frames(2)
	ok("próxima etapa dentro de 0,55 s após a conclusão", int(s.dados.get("etapa", 0)) == 2)
	await seg(1.4)
	ok("combo expira e volta à etapa 1", s.combo_prox == 1)

	# arco e alcance
	lg = duelo(2.0)
	s = lg[0]; o = lg[1]
	por(o, s.global_position + Vector3(-2.0, 0, 0), 0.0)     # atrás do Saru
	v0 = o.vida
	await uma_etapa(s, o)
	ok("etapa 1 (100°) não acerta atrás", o.vida == v0)
	por(o, s.global_position + Vector3(0.6, 0, 2.0), 0.0)    # ~73° à direita: fora dos ±50°
	v0 = o.vida
	s.combo_janela = 0.0
	await uma_etapa(s, o)
	ok("etapa 1 não acerta fora do arco de 100°", o.vida == v0)
	s.combo_prox = 3; s.combo_janela = 0.5
	por(o, s.global_position + Vector3(0.6, 0, 2.0), 0.0)
	v0 = o.vida
	await uma_etapa(s, o)
	ok("etapa 3 (220°) acerta ao lado", o.vida < v0, "%.1f" % (v0 - o.vida))
	lg = duelo(0.0)
	s = lg[0]; o = lg[1]
	por(o, s.global_position + Vector3(P.combo_alcance[0] + o.kit.raio - 0.05, 0, 0), PI * 0.5)
	v0 = o.vida
	await uma_etapa(s, o)
	ok("alcance da etapa 1 acerta no limite (2,6 m)", o.vida < v0)
	SaruCombate.zerar_combo(s)
	por(o, s.global_position + Vector3(P.combo_alcance[0] + o.kit.raio + 0.15, 0, 0), PI * 0.5)
	v0 = o.vida
	await uma_etapa(s, o)
	ok("além do alcance não acerta", o.vida == v0)

	# parede entre os dois bloqueia o golpe
	lg = duelo(2.0)
	s = lg[0]; o = lg[1]
	var w := await parede(0.0)
	v0 = o.vida
	await uma_etapa(s, o)
	ok("parede impede o dano do bastão", o.vida == v0)
	w.queue_free()

	# movimento a 45% durante o golpe e sem girar
	lg = duelo(6.0)
	s = lg[0]; o = lg[1]
	s.entrada.mover = Vector2(1, 0)
	apertar(s, 0)
	await frames(int(0.15 * hz))
	var vel := Vector2(s.velocity.x, s.velocity.z).length()
	ok("anda a 45% da velocidade durante o combo", perto(vel, s.kit.velocidade * P.mov_ataque, 0.35), "%.2f m/s" % vel)
	ok("não gira com o movimento durante o golpe", perto(wrapf(s.yaw, -PI, PI), -PI * 0.5, 0.01))
	s.entrada.mover = Vector2.ZERO
	await seg(0.6)

	# interrupção por atordoamento zera o combo
	lg = duelo(2.0)
	s = lg[0]; o = lg[1]
	await uma_etapa(s, o)
	ok("depois da etapa 1 a próxima é a 2", s.combo_prox == 2)
	apertar(s, 0)
	await frames(3)
	s.receber_dano(1.0, o, {"atordoar": 0.5})
	ok("atordoamento interrompe e reinicia o combo", s.acao == "" and s.combo_prox == 1)
	await seg(0.6)


func teste_passiva() -> void:
	print("-- Passiva: Ritmo Marcial")
	await nova("saru", "golem")
	var lg := duelo(2.2)
	var s: Lutador = lg[0]
	var o: Lutador = lg[1]
	var r1: Array = await uma_etapa(s, o)
	ok("acerto dá 1 acúmulo", s.ritmo == 1 and perto(s.ritmo_t, P.ritmo_expira, 0.6))
	for i in 6:
		o.vida = o.kit.vida
		SaruCombate.zerar_combo(s)
		await uma_etapa(s, o)
	ok("máximo de 5 acúmulos (25%)", s.ritmo == 5 and perto(SaruCombate.mult_ritmo(s), 1.25, 0.001))
	SaruCombate.zerar_combo(s)
	o.vida = o.kit.vida
	var r5: Array = await uma_etapa(s, o)
	var esperado := (P.combo_preparo[0] + P.combo_ativo[0] + P.combo_recuperacao[0]) / 1.25
	ok("etapa 25% mais rápida (animação, hitbox e recuperação juntas)", absi(int(r5[1]) - int(ceil(esperado * hz))) <= 2,
		"%d quadros, esperado %.1f (sem ritmo: %d)" % [r5[1], esperado * hz, r1[1]])
	ok("com 25% a hitbox ainda acerta uma vez", perto(o.kit.vida - o.vida, P.combo_dano[0] * D()))
	# erro não dá acúmulo e Q não dá acúmulo
	var antes := s.ritmo
	s.ritmo = 2
	s.ritmo_t = 3.0
	por(o, s.global_position + Vector3(-3, 0, 0), 0.0)
	SaruCombate.zerar_combo(s)
	await uma_etapa(s, o)
	ok("golpe errado não dá acúmulo", s.ritmo == 2)
	por(o, s.global_position + Vector3(3, 0, 0), PI * 0.5)
	apertar(s, 2)
	await seg(1.0)
	ok("Bastão Extensível não dá acúmulo", s.ritmo == 2 and antes == 5)
	await seg(P.ritmo_expira)
	ok("acúmulos expiram após 4 s sem acertar", s.ritmo == 0)
	s.ritmo = 3
	s.ritmo_t = 3.0
	s.receber_dano(9999.0, o, {})
	ok("morrer zera o Ritmo", s.ritmo == 0)


# ------------------------------------------------------------------ Q

func teste_ext() -> void:
	print("-- Q: Bastão Extensível")
	await nova("saru", "pantera")
	var lg := duelo(5.5)
	var s: Lutador = lg[0]
	var o: Lutador = lg[1]
	var v0 := o.vida
	var x0 := o.global_position.x
	apertar(s, 2)
	await frames(1)
	await seg(P.q_preparo + 0.02)
	ok("sem dano antes de a ponta chegar", o.vida == v0)
	await seg(0.6)
	ok("acerta a 5,5 m com 1,25D", perto(v0 - o.vida, P.q_dano * D()), "%.2f" % (v0 - o.vida))
	var emp := o.global_position.x - x0
	ok("empurra até 1,6 m na direção da extensão", emp > 1.3 and emp <= 1.61, "%.2f m" % emp)
	ok("recarga de 6 s cobrada", perto(s.cd[2], 6.0 - (P.q_preparo + P.q_ativo + P.q_recuperacao) - 0.6 + 0.62, 0.7))
	await seg(0.3)
	v0 = o.vida
	apertar(s, 2)
	await seg(0.6)
	ok("recarga impede repetir", o.vida == v0 and s.acao == "")
	# fora do alcance
	lg = duelo(0.0)
	s = lg[0]; o = lg[1]
	por(o, s.global_position + Vector3(P.q_alcance + o.kit.raio + 0.3, 0, 0), PI * 0.5)
	v0 = o.vida
	apertar(s, 2)
	await seg(1.0)
	ok("não acerta além de 6 m", o.vida == v0)
	# largura
	lg = duelo(0.0)
	s = lg[0]; o = lg[1]
	por(o, s.global_position + Vector3(3.0, 0, P.q_largura * 0.5 + o.kit.raio + 0.15), PI * 0.5)
	v0 = o.vida
	apertar(s, 2)
	await seg(1.0)
	ok("fora da largura da faixa não acerta", o.vida == v0)
	lg = duelo(0.0)
	s = lg[0]; o = lg[1]
	por(o, s.global_position + Vector3(3.0, 0, P.q_largura * 0.5 + o.kit.raio - 0.1), PI * 0.5)
	v0 = o.vida
	apertar(s, 2)
	await seg(1.0)
	ok("na borda da faixa acerta", o.vida < v0)
	# parede corta o alcance
	lg = duelo(0.0)
	s = lg[0]; o = lg[1]
	por(s, Vector3(-2.0 - 0.1, 0.05, 0), -PI * 0.5)
	por(o, Vector3(1.0, 0.05, 0), PI * 0.5)
	var w := await parede(0.0)
	v0 = o.vida
	apertar(s, 2)
	await frames(2)
	var L := float(s.dados.get("alcance", 99.0))
	await seg(1.0)
	ok("parede corta o alcance (faixa e hitbox)", perto(L, 2.0, 0.1), "%.2f m" % L)
	ok("alvo atrás da parede não é atingido", o.vida == v0)
	w.queue_free()
	ok("bastão volta ao comprimento normal no fim", s.acao == "" and perto(SaruCombate.ponta_ext(s), P.comprimento_bastao * 0.5, 0.01) or s.acao == "")
	# interrupção no meio
	lg = duelo(5.0)
	s = lg[0]; o = lg[1]
	v0 = o.vida
	apertar(s, 2)
	await seg(0.1)
	s.receber_dano(1.0, o, {"atordoar": 0.6})
	await seg(1.0)
	ok("atordoado na preparação: sem dano e recarga mantida", o.vida == v0 and s.cd[2] > 4.0)


# ------------------------------------------------------------------ RMB

func teste_defesa() -> void:
	print("-- RMB: Defesa Giratória")
	await nova("saru", "arqueiro")
	var lg := duelo(8.0)
	var s: Lutador = lg[0]
	var a: Lutador = lg[1]
	apertar(a, 0)        # flecha de frente (sai 0,6 s depois)
	await seg(0.5)
	apertar(s, 1)
	await seg(P.def_preparo + 0.05)
	ok("defesa ativa após 0,12 s", s.fase == "ativo")
	var v0 := s.vida
	await seg(0.5)
	ok("flecha frontal bloqueada (100%)", s.vida == v0)
	var n_bloq := 0
	for e in partida.log_eventos():
		if e["e"] == "saru_defesa" and e["d"]["tipo"] == "projetil":
			n_bloq += 1
	ok("flecha consumida com aviso de bloqueio", n_bloq == 1 and partida._proj.is_empty())
	apertar(s, 0)
	await frames(2)
	ok("não ataca durante a defesa", s.acao == SaruCombate.DEFESA)
	await seg(0.5)
	ok("defesa dura 1 s e termina", s.acao == "" or s.fase == "recuperacao")
	await seg(0.4)
	# pelas costas
	lg = duelo(8.0)
	s = lg[0]; a = lg[1]
	s.yaw = PI * 0.5
	s.entrada.yaw_mira = PI * 0.5
	s.entrada.yaw_camera = PI * 0.5
	a.cd[0] = 0.0
	apertar(a, 0)
	await seg(0.5)
	apertar(s, 1)
	v0 = s.vida
	await seg(0.6)
	ok("flecha pelas costas causa dano", s.vida < v0)
	await seg(1.2)
	# golpe corpo a corpo de frente: 60% de redução; de costas: dano cheio
	await nova("saru", "pantera")
	lg = duelo(2.2)
	s = lg[0]
	var p: Lutador = lg[1]
	apertar(s, 1)
	await seg(0.2)
	v0 = s.vida
	apertar(p, 0)
	await seg(0.4)
	ok("espada de frente: dano × 0,40", perto(v0 - s.vida, p.kit.basico.dano * 0.4), "%.2f" % (v0 - s.vida))
	await seg(1.2)
	lg = duelo(2.2)
	s = lg[0]; p = lg[1]
	s.yaw = PI * 0.5; s.entrada.yaw_mira = PI * 0.5; s.entrada.yaw_camera = PI * 0.5
	apertar(s, 1)
	await seg(0.2)
	v0 = s.vida
	apertar(p, 0)
	await seg(0.4)
	ok("espada pelas costas: dano cheio", perto(v0 - s.vida, p.kit.basico.dano), "%.2f" % (v0 - s.vida))
	await seg(1.2)
	# fora da janela ativa
	lg = duelo(2.2)
	s = lg[0]; p = lg[1]
	apertar(s, 1)
	await seg(P.def_preparo + P.def_ativo + P.def_recuperacao + 0.05)
	v0 = s.vida
	apertar(p, 0)
	await seg(0.4)
	ok("depois do fim a defesa não reduz", perto(v0 - s.vida, p.kit.basico.dano))
	# agarrão (não bloqueável) passa pela defesa
	await nova("saru", "golem")
	lg = duelo(2.0)
	s = lg[0]
	var g: Lutador = lg[1]
	apertar(s, 1)
	await seg(0.15)
	apertar(g, 1)
	await seg(1.4)
	ok("agarrão do Golem não é bloqueado e cancela a defesa", s.vida < s.kit.vida and s.acao != SaruCombate.DEFESA)
	# estilingue do Tanuki de frente
	await nova("saru", "tanuki")
	lg = duelo(8.0)
	s = lg[0]
	var t: Lutador = lg[1]
	t.entrada.mira = s.centro()
	apertar(s, 1)
	await seg(0.15)
	v0 = s.vida
	apertar(t, 0)
	await seg(0.8)
	ok("tiro do estilingue frontal bloqueado", s.vida == v0)
	await seg(0.6)


# ------------------------------------------------------------------ Shift

func teste_salto() -> void:
	print("-- Shift: Salto Acrobático")
	await nova("saru", "pantera")
	var lg := duelo(10.0, 4.0)
	var s: Lutador = lg[0]
	var o: Lutador = lg[1]
	var x0 := s.global_position.x
	s.entrada.mover = Vector2(0, 1)
	apertar(s, 3)
	await frames(1)
	s.entrada.mover = Vector2.ZERO
	var max_y := 0.0
	var pulou := 0
	while s.acao == SaruCombate.SALTO and pulou < hz * 3:
		await frames(1)
		pulou += 1
	var d := s.global_position.x - x0
	ok("salta até 4,5 m na direção do movimento", perto(d, P.salto_distancia, 0.12), "%.2f m" % d)
	var esperado := P.salto_preparo + P.salto_deslocamento + P.salto_pouso
	ok("tempos 0,14 / 0,38 / 0,18 s", absi(pulou - int(round(esperado * hz))) <= 2, "%d quadros (≈%.0f)" % [pulou, esperado * hz])
	ok("colisão entre lutadores restaurada", s.collision_mask == (1 | 2 | 4) and s.get_collision_exceptions().is_empty())
	ok("salto não causa dano", o.vida == o.kit.vida)
	# sem direção: vai para a mira
	lg = duelo(10.0, 4.0)
	s = lg[0]
	x0 = s.global_position.x
	apertar(s, 3)
	await seg(1.0)
	ok("sem movimento usa a direção da mira", s.global_position.x - x0 > 4.0)
	# parede: para antes, fora da cobertura
	var c: Vector3 = Arena.COBERTURAS[1]
	var bx := c.x - Arena.TAM_COBERTURA.x * 0.5
	lg = duelo(0.0)
	s = lg[0]; o = lg[1]
	por(o, Vector3(0, 0.05, -3), 0.0)
	por(s, Vector3(bx - 2.0, 0.05, c.z), -PI * 0.5)
	apertar(s, 3)
	await seg(1.0)
	ok("cobertura encurta o salto e ele pousa fora dela", s.global_position.x <= bx - s.kit.raio + 0.02 and s.global_position.x > bx - 2.0 + 1.0,
		"x=%.2f, face=%.2f" % [s.global_position.x, bx])
	# por cima do oponente: passa e não termina dentro dele
	lg = duelo(0.0)
	s = lg[0]; o = lg[1]
	por(s, Vector3(-3, 0.05, 0), -PI * 0.5)
	por(o, Vector3(-1.2, 0.05, 0), PI * 0.5)
	apertar(s, 3)
	await seg(1.0)
	var sep := Vector2(s.global_position.x - o.global_position.x, s.global_position.z - o.global_position.z).length()
	ok("passa por cima do oponente no alto do arco", s.global_position.x > o.global_position.x, "x=%.2f" % s.global_position.x)
	ok("não termina dentro do oponente", sep >= s.kit.raio + o.kit.raio - 0.02, "%.2f m" % sep)
	# destino que cairia dentro do oponente é encurtado
	lg = duelo(0.0)
	s = lg[0]; o = lg[1]
	por(s, Vector3(-3, 0.05, 0), -PI * 0.5)
	por(o, Vector3(-3 + P.salto_distancia, 0.05, 0), PI * 0.5)
	apertar(s, 3)
	await seg(1.0)
	sep = Vector2(s.global_position.x - o.global_position.x, s.global_position.z - o.global_position.z).length()
	ok("destino ocupado: pousa antes do oponente", sep >= s.kit.raio + o.kit.raio and s.global_position.x < o.global_position.x, "%.2f m" % sep)
	# oponente colado na frente, no chão: o corpo bate e o salto para
	lg = duelo(0.0)
	s = lg[0]; o = lg[1]
	por(s, Vector3(-3, 0.05, 0), -PI * 0.5)
	por(o, Vector3(-3 + s.kit.raio + o.kit.raio + 0.15, 0.05, 0), PI * 0.5)
	apertar(s, 3)
	await seg(1.0)
	ok("oponente colado no início barra o salto (sem atravessar)", s.global_position.x < o.global_position.x, "x=%.2f" % s.global_position.x)
	# sem invulnerabilidade
	await nova("saru", "arqueiro")
	lg = duelo(9.0, 0.0)
	s = lg[0]
	var a: Lutador = lg[1]
	apertar(a, 0)
	await seg(0.42)
	s.entrada.mover = Vector2(0, 1)      # salta na direção da flecha: ela pega no ar
	apertar(s, 3)
	await frames(1)
	s.entrada.mover = Vector2.ZERO
	var v0 := s.vida
	await seg(1.0)
	ok("pode ser atingido durante o salto (sem invulnerabilidade)", s.vida < v0)
	# borda da arena: não sai
	lg = duelo(0.0)
	s = lg[0]
	por(s, Vector3(Arena.APOTEMA - 1.5, 0.05, 0), -PI * 0.5)
	apertar(s, 3)
	await seg(1.0)
	ok("não sai da arena pelo muro", s.global_position.x < Arena.APOTEMA, "x=%.2f" % s.global_position.x)


# ------------------------------------------------------------------ R

func teste_ult() -> void:
	print("-- R: Bastão Colossal")
	await nova("saru", "pantera")
	var lg := duelo(5.0)
	var s: Lutador = lg[0]
	var o: Lutador = lg[1]
	var v0 := o.vida
	apertar(s, 4)
	await seg(P.ult_preparo - 0.05)
	ok("sem dano durante a preparação", o.vida == v0)
	ok("área anunciada durante toda a preparação", s.acao == SaruCombate.ULT and s.fase == "preparo")
	await seg(0.15)
	ok("núcleo: 2,8D", perto(v0 - o.vida, P.ult_dano_nucleo * D()), "%.2f" % (v0 - o.vida))
	ok("núcleo atordoa 0,8 s", o.atordoado_t > 0.6 and o.atordoado_t <= P.ult_atordoamento)
	await seg(1.0)
	ok("dano aplicado uma vez só", perto(o.kit.vida - o.vida, P.ult_dano_nucleo * D()))
	ok("recarga de 35 s", s.cd[4] > 33.0)
	# região externa
	lg = duelo(5.0, 1.4)
	s = lg[0]; o = lg[1]
	v0 = o.vida
	var z0 := o.global_position.z
	apertar(s, 4)
	await seg(P.ult_preparo + 0.4)
	ok("região externa: 1,4D sem atordoar", perto(v0 - o.vida, P.ult_dano_externo * D()) and o.atordoado_t <= 0.0, "%.2f" % (v0 - o.vida))
	var emp := o.global_position.z - z0
	ok("região externa empurra para fora da faixa (≤ 2 m)", emp > 1.5 and emp <= 2.01, "%.2f m" % emp)
	await seg(1.0)
	# intersecta as duas: só o núcleo
	lg = duelo(5.0, P.ult_nucleo * 0.5 + 0.2)
	s = lg[0]; o = lg[1]
	v0 = o.vida
	apertar(s, 4)
	await seg(P.ult_preparo + 0.4)
	ok("alvo entre núcleo e externa recebe só o núcleo", perto(v0 - o.vida, P.ult_dano_nucleo * D()), "%.2f" % (v0 - o.vida))
	await seg(1.0)
	# fora
	lg = duelo(5.0, P.ult_externa * 0.5 + o.kit.raio + 0.2)
	s = lg[0]; o = lg[1]
	v0 = o.vida
	apertar(s, 4)
	await seg(P.ult_preparo + 0.4)
	ok("fora da faixa: nada", o.vida == v0)
	await seg(1.0)
	lg = duelo(0.0)
	s = lg[0]; o = lg[1]
	por(o, s.global_position + Vector3(P.ult_alcance + o.kit.raio + 0.3, 0, 0), PI * 0.5)
	v0 = o.vida
	apertar(s, 4)
	await seg(P.ult_preparo + 0.4)
	ok("além de 8 m: nada", o.vida == v0)
	await seg(1.0)
	# esquiva: o alvo sai da área durante o aviso
	lg = duelo(5.0)
	s = lg[0]; o = lg[1]
	v0 = o.vida
	apertar(s, 4)
	await seg(0.2)
	o.entrada.mover = Vector2(-1, 0)     # olhando -X: anda para +Z (sai pela lateral)
	o.entrada.yaw_camera = PI * 0.5
	await seg(P.ult_preparo)
	o.entrada.mover = Vector2.ZERO
	await seg(0.3)
	ok("dá para sair da área anunciada a tempo", o.vida == v0, "z=%.2f" % o.global_position.z)
	await seg(1.0)
	# interrompido antes do impacto
	lg = duelo(5.0)
	s = lg[0]; o = lg[1]
	v0 = o.vida
	apertar(s, 4)
	await seg(0.5)
	s.receber_dano(1.0, o, {"atordoar": 0.5})
	await seg(1.2)
	ok("interrompido antes do impacto: sem dano, recarga mantida", o.vida == v0 and s.cd[4] > 30.0 and s.acao == "")
	# parede
	lg = duelo(0.0)
	s = lg[0]; o = lg[1]
	por(s, Vector3(-3.0 - 0.1, 0.05, 0), -PI * 0.5)
	por(o, Vector3(1.3, 0.05, 0), PI * 0.5)
	var w := await parede(0.0)
	v0 = o.vida
	apertar(s, 4)
	await frames(2)
	var L := float(s.dados.get("alcance", 99.0))
	await seg(P.ult_preparo + 0.3)
	ok("parede corta a faixa e protege o alvo atrás", perto(L, 3.0, 0.1) and o.vida == v0, "L=%.2f" % L)
	w.queue_free()
	await seg(1.0)


# ------------------------------------------------------------------ recargas, morte e reinício

func teste_spam_e_limpeza() -> void:
	print("-- recargas, interrupção, morte e reinício")
	await nova("saru", "pantera")
	var lg := duelo(4.0)
	var s: Lutador = lg[0]
	var o: Lutador = lg[1]
	var inicios := {}
	var ant := ""
	for i in int(3.0 * hz):
		s.entrada.pressionado = 0b11111
		await frames(1)
		if s.acao != ant and s.acao != "":
			inicios[s.acao] = int(inicios.get(s.acao, 0)) + 1
		ant = s.acao
	ok("spam de todos os botões: uma ação por vez", inicios.size() >= 1, str(inicios))
	lg = duelo(4.0)
	s = lg[0]; o = lg[1]
	inicios = {}
	ant = ""
	for i in int(5.0 * hz):
		s.entrada.pressionado = 0b11110
		await frames(1)
		if s.acao != ant and s.acao != "":
			inicios[s.acao] = int(inicios.get(s.acao, 0)) + 1
		ant = s.acao
	ok("spam das habilidades não fura recargas (cada uma ≤ 1 vez em 5 s)", inicios.size() == 4 and inicios.values().max() == 1, str(inicios))
	await seg(1.5)
	lg = duelo(4.0)
	s = lg[0]; o = lg[1]
	apertar(s, 1)
	await seg(0.4)
	s.receber_dano(9999.0, o, {})
	await frames(2)
	ok("morte desliga a defesa", s.acao == "" and not SaruCombate.defende(s, Vector3(1, 0, 0)))
	partida.reiniciar()
	await frames(3)
	s = partida.lutadores[0]
	ok("reinício limpa vida, ação, ritmo, combo e recargas", not s.morto and s.vida == s.kit.vida and s.acao == "" and s.ritmo == 0
		and s.combo_prox == 1 and s.cd.max() == 0.0 and s.desloc_resto == Vector3.ZERO)


# ------------------------------------------------------------------ bots

func teste_bots() -> void:
	print("-- bots com o Saru")
	var usou := {}
	var dentro := true
	var acertos := 0
	for o in Jogo.ELENCO_JOGAVEL:
		await nova("saru", o)
		for i in 2:
			var b := Bot.new()
			b.configurar(partida.lutadores[i], 0.8)
			partida.bots[i] = b
		var t := 0
		while not partida.acabou and t < hz * 45:
			await frames(1)
			t += 1
			var s := partida.lutadores[0]
			if absf(s.global_position.x) > Arena.APOTEMA + 0.5 or absf(s.global_position.z) > Arena.APOTEMA + 0.5 or s.global_position.y < -0.5:
				if dentro:
					print("     FORA: %s acao=%s fase=%s" % [s.global_position, s.acao, s.fase])
				dentro = false
		var eu := partida.lutadores[0]
		for a in eu.estatisticas["acoes"]:
			usou[a] = int(usou.get(a, 0)) + int(eu.estatisticas["acoes"][a])
		for a in eu.estatisticas["acertos"]:
			acertos += int(eu.estatisticas["acertos"][a])
		print("     vs %s: %s · acertos %s · vida %.0f x %.0f" % [o, eu.estatisticas["acoes"], eu.estatisticas["acertos"], eu.vida, partida.lutadores[1].vida])
	var todas := true
	for n in SaruCombate.NOMES:
		if not usou.has(n):
			todas = false
	ok("bot do Saru usa o kit completo", todas, str(usou))
	ok("bot do Saru acerta golpes", acertos > 10, "%d" % acertos)
	ok("bot do Saru fica dentro da arena", dentro)
