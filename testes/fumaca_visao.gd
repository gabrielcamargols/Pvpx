extends Node
## Visão e fumaça (sem janela):
##   godot --headless --path . --fixed-fps 60 res://testes/fumaca_visao.tscn
## Saída: uma linha por teste e "RESULTADO: X/Y". Código de saída 1 se algo falhar.

var resultados := []
var partida: Partida


func _ready() -> void:
	_rodar.call_deferred()


func ok(nome: String, cond: bool, detalhe := "") -> void:
	resultados.append([nome, cond, detalhe])
	print(("  OK   " if cond else "  FALHA") + "  " + nome + ("  (" + detalhe + ")" if detalhe != "" else ""))


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func nuvem(pos: Vector3, raio: float) -> Node3D:
	var c := Node3D.new()
	c.set_meta("raio", raio)
	c.add_to_group("fumaca_tanuki")
	get_tree().root.add_child(c)
	c.global_position = pos - Vector3.UP * ObjetoTanuki.FUMACA_ALTURA
	return c


func _rodar() -> void:
	partida = Partida.new()
	get_tree().root.add_child(partida)
	partida.iniciar({"modo": "teste", "kits": ["pantera", "tanuki"], "local_idx": 0, "bots": [true, false]})
	await frames(3)
	var eu: Lutador = partida.lutadores[0]
	var tan: Lutador = partida.lutadores[1]
	var bot := partida.bots[0] as Bot
	eu.global_position = Vector3(0, eu.global_position.y, 0)
	tan.global_position = Vector3(0, tan.global_position.y, -8)
	await frames(2)

	# 1. Geometria: nuvem no meio da linha bloqueia; fora da linha não.
	var a := Vector3(0, 1, 0)
	var b := Vector3(0, 1, -8)
	var no_meio := nuvem(Vector3(0, 1, -4), 1.5)
	ok("nuvem no meio bloqueia", ObjetoTanuki.bloqueia(a, b))
	no_meio.global_position = Vector3(6, 0, -4) - Vector3.UP * ObjetoTanuki.FUMACA_ALTURA
	ok("nuvem fora da linha não bloqueia", not ObjetoTanuki.bloqueia(a, b))
	no_meio.queue_free()
	await frames(1)

	# 2. Bot com visão: mira a posição real.
	var sem := await _pensar_varias(bot, eu, tan, 10)
	ok("sem fumaça, bot vê o alvo", bot._tem_visto and eu.entrada.mira.distance_to(tan.global_position) < 2.0,
		"mira=%s" % eu.entrada.mira)

	# 3. Alvo entra na fumaça: bot perde rastreamento e mantém o último ponto visto.
	var nuv := nuvem(Vector3(0, eu.centro().y, -4), 2.5)
	tan.global_position = Vector3(0, tan.global_position.y, -6)
	await frames(1)
	var ultimo := bot._alvo_visto
	bot.pensar(0.05)
	bot.pensar(0.05)
	ok("dentro da fumaça o bot perde o rastreamento", bot._sem_ver > 0.0)
	ok("mira fica no último ponto visto", eu.entrada.mira.distance_to(ultimo) < 0.01,
		"mira=%s ultimo=%s" % [eu.entrada.mira, ultimo])
	ok("mira não acompanha o alvo real", eu.entrada.mira.distance_to(tan.global_position) > 0.5)
	ok("sem visão o bot investiga o último ponto", eu.entrada.mover.y > 0.0 or eu.global_position.distance_to(ultimo) < 1.5,
		"mover=%s" % eu.entrada.mover)

	# 4. Alvo muda de direção dentro da fumaça e sai pelo lado oposto: continua sem ver.
	tan.global_position = Vector3(4, tan.global_position.y, -6)
	bot.pensar(0.05)
	ok("alvo dentro da fumaça continua invisível", bot._sem_ver > 0.1)

	# 5. Sai da fumaça: volta a rastrear pela posição real.
	nuv.queue_free()
	await frames(1)
	bot.pensar(0.05)
	ok("ao recuperar a linha de visão volta a rastrear", bot._sem_ver == 0.0)
	ok("mira volta à posição real", eu.entrada.mira.distance_to(tan.global_position) < 2.0,
		"mira=%s real=%s" % [eu.entrada.mira, tan.global_position])

	# 6. Projéteis e áreas não consultam a visão: a regra só existe em bot.gd e na mira da partida.
	var usa := FileAccess.get_file_as_string("res://scripts/lutador.gd") + FileAccess.get_file_as_string("res://scripts/projetil.gd")
	ok("colisão de projéteis não consulta a fumaça", not usa.contains("bloqueia("))

	var total := resultados.size()
	var passou := 0
	for r in resultados:
		if r[1]:
			passou += 1
	print("RESULTADO: %d/%d" % [passou, total])
	get_tree().quit(0 if passou == total else 1)


func _pensar_varias(bot: Bot, eu: Lutador, tan: Lutador, n: int) -> int:
	for i in n:
		bot.pensar(0.05)
		await frames(1)
	return n
