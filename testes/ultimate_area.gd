extends Node
## Ultimate do Tanuki (Bomba Invisível): área de 0,55 m, visão só do dono, parede, borda e limpeza.
##   godot --headless --path . res://testes/ultimate_area.tscn -- hz=60
var erros := 0
var testes := 0
var p: Partida
var l: Lutador
var r: Lutador
var inicio := Vector3(0, 8, 0)
var eventos := {}
var arm: Node


func _ready() -> void:
	_executar.call_deferred()


func verificar(rotulo: String, ok: bool, detalhe := "") -> void:
	testes += 1
	print(("OK " if ok else "FALHOU ") + rotulo + ("  (" + detalhe + ")" if detalhe != "" else ""))
	if not ok: erros += 1


func esperar(t: float) -> void:
	for i in ceili(t * Engine.physics_ticks_per_second):
		await get_tree().physics_frame


func bloco(pos: Vector3, tam: Vector3) -> StaticBody3D:
	var c := StaticBody3D.new()
	var f := BoxShape3D.new()
	f.size = tam
	var cs := CollisionShape3D.new()
	cs.shape = f
	c.add_child(cs)
	p.add_child(c)
	c.global_position = pos
	return c


func nova(local_idx := 0) -> void:
	if p: p.queue_free()
	await get_tree().physics_frame
	p = Partida.new()
	add_child(p)
	p.iniciar({"modo": "teste", "kits": ["tanuki", "pantera"], "bots": [false, false], "local_idx": local_idx})
	l = p.lutadores[0]
	r = p.lutadores[1]
	bloco(inicio + Vector3(0, -.2, -2), Vector3(40, .4, 40))
	l.reiniciar(inicio + Vector3(-3, 0, 3), 0)
	r.reiniciar(inicio + Vector3(-6, 0, -6), 0)
	await esperar(.15)


## Arma direto num ponto, com o rival longe, e devolve a armadilha.
func armar(ponto: Vector3) -> Node:
	eventos.clear()
	var a = preload("res://personagens/tanuki/armadilha.gd").new()
	p.add_child(a)
	a.add_to_group("objetos_tanuki")
	a.evento.connect(func(t: String, _pos: Vector3): eventos[t] = eventos.get(t, 0) + 1)
	a.armar(l, ponto)
	await esperar(.1)
	return a


func tp(rival: Lutador, pos: Vector3) -> void:
	rival.global_position = pos
	rival.velocity = Vector3.ZERO
	rival.pes_inicio_passo = pos
	await esperar(.1)


func anel_do(v: Node) -> float:
	for c in v.get_children():
		if c is MeshInstance3D and c.mesh is TorusMesh:
			return (c.mesh as TorusMesh).outer_radius
	return -1.


func _executar() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("hz="): Engine.physics_ticks_per_second = int(a.trim_prefix("hz="))
	var alvo := inicio + Vector3(0, 0, 0)

	# 1. Raio e diâmetro
	await nova()
	var h := l.kit.h4
	verificar("raio de ativação 0,55 m (diâmetro 1,10 m)", is_equal_approx(h.raio, .55) and is_equal_approx(h.raio * 2., 1.10))

	# 2. Visual do dono: peça maior e círculo do tamanho da área
	arm = await armar(alvo)
	var vis := get_tree().get_nodes_in_group("armadilha_visual")
	verificar("dono vê um objeto de visão da armadilha", vis.size() == 1)
	if vis.size() == 1:
		verificar("círculo dourado com o raio real da área", is_equal_approx(anel_do(vis[0]), h.raio), "anel=%.3f" % anel_do(vis[0]))
		verificar("círculo acima do piso decorativo (≥ 0,05 m)", vis[0].get_child_count() >= 3 and vis[0].get_child(1).position.y >= .05)
		verificar("peça no chão em 2,2× (na mão segue 0,70)", is_equal_approx(ArmadilhaVisual.ESCALA_NO_CHAO, 2.2) and vis[0].get_child(0).scale.is_equal_approx(Vector3.ONE * 2.2))
	verificar("a armadilha autoritativa segue invisível", not arm.visible)

	# 3. Dono passa livre
	await tp(l, alvo + Vector3(-.30, 0, 0))
	l.entrada.mover = Vector2.ZERO
	await tp(l, alvo)
	verificar("dono passa livre (sem detonar)", not eventos.has("detonada"))

	# 4. Pisada perto da borda: um único impacto, mesmo com várias passadas dentro da borda
	await tp(r, alvo + Vector3(.80, 0, 0))
	r.velocity = Vector3.LEFT * 1.0
	await tp(r, alvo + Vector3(.54, 0, 0))
	verificar("borda (0,54 m) detona", eventos.get("detonada", 0) == 1, "eventos=%s" % eventos)
	await esperar(.3)
	verificar("detonou uma única vez", eventos.get("detonada", 0) == 1)
	verificar("dano de 16 PV", is_equal_approx(r.vida, r.kit.vida - 16.0), "vida=%.1f" % r.vida)
	await esperar(.1)
	verificar("peça e círculo removidos na detonação", get_tree().get_nodes_in_group("armadilha_visual").is_empty() or get_tree().get_nodes_in_group("armadilha_visual").all(func(n): return n.is_queued_for_deletion()))
	verificar("armadilha removida na detonação", not is_instance_valid(arm))

	# 5. Fora da área (0,60 m) não detona
	await nova()
	arm = await armar(alvo)
	await tp(r, alvo + Vector3(.60, 0, 0))
	await esperar(.2)
	verificar("0,60 m fora da área não detona", not eventos.has("detonada"))
	# 6. Travessia rápida entre quadros: de fora a fora, atravessando o círculo
	await tp(r, alvo + Vector3(-.90, 0, .20))
	r.velocity = Vector3.RIGHT * (1.8 * Engine.physics_ticks_per_second)
	await esperar(.12)
	verificar("travessia rápida entre quadros detona uma vez", eventos.get("detonada", 0) == 1, "eventos=%s" % eventos)

	# 7. Parede entre a peça e o rival
	await nova()
	arm = await armar(alvo)
	var parede := bloco(alvo + Vector3(.30, 1.0, 0), Vector3(.08, 2.0, 3.0))
	await esperar(.1)   # a parede entra no espaço físico antes do rival chegar
	await tp(r, alvo + Vector3(.50, 0, 0))
	await esperar(.2)
	verificar("rival separado por parede não detona (0,50 m)", not eventos.has("detonada"), "eventos=%s" % eventos)
	parede.queue_free()
	await esperar(.1)
	await tp(r, alvo + Vector3(.80, 0, 0))
	await tp(r, alvo + Vector3(.50, 0, 0))
	verificar("sem a parede, o mesmo ponto detona", eventos.get("detonada", 0) == 1)

	# 8. Passagem aérea
	await nova()
	arm = await armar(alvo)
	await tp(r, alvo + Vector3(0, .40, 0))
	await esperar(.05)
	verificar("rival no ar sobre a área não detona", not eventos.has("detonada"))

	# 9. Reinicialização limpa peça e círculo
	await nova()
	arm = await armar(alvo)
	verificar("há peça antes do reinício", get_tree().get_nodes_in_group("armadilha_visual").size() == 1)
	p.reiniciar()
	await esperar(.1)
	verificar("reinício remove bomba e círculo", not is_instance_valid(arm) and get_tree().get_nodes_in_group("armadilha_visual").is_empty())

	# 10. Rival (jogador local é o outro lado): sem círculo nem peça
	await nova(1)
	arm = await armar(alvo)
	verificar("na tela do rival não existe peça nem círculo", get_tree().get_nodes_in_group("armadilha_visual").is_empty())

	print("ULTIMATE %d/%d" % [testes - erros, testes])
	get_tree().quit(1 if erros else 0)
