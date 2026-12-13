extends Node
## Ultimate do Tanuki com duas instâncias ENet: quem vê a peça e o círculo, pisada única e limpeza.
##   servidor: godot --headless --path . res://testes/ultimate_rede.tscn -- --servidor --slot=0|1
##   convidado: godot --headless --path . res://testes/ultimate_rede.tscn -- --slot=0|1
## slot = quem joga de Tanuki (0 = anfitrião, 1 = convidado).
var p: Partida
var dono: Lutador
var rival: Lutador
var anfitriao := false
var slot := 0
var inicio := Vector3(0, 8, 0)
var ponto := Vector3.ZERO
var falhas := 0
var jogando := false
var observados := {}
var respostas := {}


func _ready() -> void:
	anfitriao = Jogo.args.has("servidor")
	slot = int(Jogo.args.get("slot", 0))
	Jogo.partida_rede_iniciada.connect(iniciar)
	if anfitriao:
		if Jogo.criar_sala("127.0.0.1") != OK:
			get_tree().quit(2)
			return
		Jogo.escolher("tanuki" if slot == 0 else "pantera")
		Jogo.lobby_mudou.connect(func():
			if not jogando and Jogo.pode_iniciar(): Jogo.iniciar_rede())
	else:
		multiplayer.connected_to_server.connect(func(): Jogo.escolher("tanuki" if slot == 1 else "pantera"))
		if Jogo.entrar("127.0.0.1") != OK: get_tree().quit(2)
	get_tree().create_timer(40).timeout.connect(func(): get_tree().quit(3))


func esperar(t: float) -> void:
	await get_tree().create_timer(t, true, true).timeout


func conferir(nome: String, ok: bool) -> void:
	print(("OK " if ok else "FALHA ") + nome)
	if not ok: falhas += 1


func bloco(pos: Vector3, tamanho: Vector3) -> void:
	var corpo := StaticBody3D.new()
	var caixa := BoxShape3D.new()
	caixa.size = tamanho
	var col := CollisionShape3D.new()
	col.shape = caixa
	corpo.add_child(col)
	p.add_child(corpo)
	corpo.position = pos


func iniciar(kits: Array) -> void:
	jogando = true
	p = Partida.new()
	p.name = "Partida"
	add_child(p)
	p.iniciar({"modo": "host" if anfitriao else "cliente", "kits": kits, "local_idx": 0 if anfitriao else 1})
	dono = p.lutadores[slot]
	rival = p.lutadores[1 - slot]
	bloco(inicio + Vector3(0, -.2, -2), Vector3(18, .4, 18))
	if anfitriao:
		dono.reiniciar(inicio, 0)
		rival.reiniciar(inicio + Vector3(-4, 0, -4), 0)
		dono.objeto_tanuki.connect(func(obj):
			obj.evento.connect(func(e, pos):
				observados[e] = observados.get(e, 0) + 1
				if e == "armada": ponto = pos))
		ensaio.call_deferred()


@rpc("authority", "reliable")
func comando(ator: int, habilidade: int, mira: Vector3, movimento: Vector2) -> void:
	var l := p.lutadores[ator]
	l.entrada.mover = movimento
	l.entrada.yaw_camera = 0.
	l.entrada.yaw_mira = 0.
	l.entrada.mira = mira
	if habilidade >= 0: l.entrada.pressionado |= 1 << habilidade


func entrada(ator: int, habilidade: int, mira := Vector3.ZERO, movimento := Vector2.ZERO) -> void:
	if ator == 0: comando(ator, habilidade, mira, movimento)
	else: comando.rpc(ator, habilidade, mira, movimento)


func visuais() -> int:
	var n := 0
	for v in get_tree().get_nodes_in_group("armadilha_visual"):
		if not v.is_queued_for_deletion(): n += 1
	return n


@rpc("authority", "reliable")
func consultar(rotulo: String) -> void:
	var raio := -1.
	for v in get_tree().get_nodes_in_group("armadilha_visual"):
		if not v.is_queued_for_deletion():
			for c in v.get_children():
				if c is MeshInstance3D and c.mesh is TorusMesh: raio = (c.mesh as TorusMesh).outer_radius
	resposta.rpc_id(1, rotulo, visuais(), raio)


@rpc("any_peer", "reliable")
func resposta(rotulo: String, n: int, raio: float) -> void:
	respostas[rotulo] = [n, raio]


@rpc("authority", "reliable")
func reinicio_todos() -> void:
	p.reiniciar()


@rpc("authority", "reliable")
func encerrar() -> void:
	get_tree().quit(0)


func perguntar(rotulo: String) -> Array:
	consultar.rpc(rotulo)
	await esperar(.35)
	return respostas.get(rotulo, [-99, -1.])


func ensaio() -> void:
	await esperar(.6)
	entrada(slot, 4, inicio + Vector3(8, 0, -12))
	await esperar(.8)
	conferir("armada uma vez", observados.get("armada", 0) == 1)
	var local := visuais()
	var remoto: Array = await perguntar("plantada")
	var dono_tem: int = local if slot == 0 else remoto[0]
	var rival_tem: int = remoto[0] if slot == 0 else local
	conferir("dono vê peça e círculo (1 objeto)", dono_tem == 1)
	conferir("rival não recebe peça nem círculo (0 objetos)", rival_tem == 0)
	var raio_visto: float = (remoto[1] if slot == 1 else -1.)
	if slot == 1: conferir("círculo do convidado com raio 0,55", is_equal_approx(raio_visto, .55))
	# dono passa livre
	dono.global_position = ponto
	await esperar(.3)
	conferir("dono passa livre", not observados.has("detonada"))
	dono.global_position = inicio + Vector3(-2, 0, 2)
	# rival pisa na borda e é atingido uma vez
	rival.global_position = ponto + Vector3(0, .003, .62)
	rival.pes_inicio_passo = rival.global_position
	await esperar(.15)
	entrada(1 - slot, -1, Vector3.ZERO, Vector2(0, 1))
	await esperar(.05)
	entrada(1 - slot, -1)
	await esperar(.6)
	conferir("pisada na borda causa um único impacto", observados.get("detonada", 0) == 1 and is_equal_approx(rival.vida, rival.kit.vida - 16.0))
	var depois: Array = await perguntar("detonada")
	var dono_depois: int = visuais() if slot == 0 else depois[0]
	conferir("peça e círculo somem na detonação (nas duas telas)", visuais() == 0 and depois[0] == 0)
	# replanta e reinicia a rodada
	dono.reiniciar(inicio, 0)
	rival.reiniciar(inicio + Vector3(-4, 0, -4), 0)
	await esperar(.3)
	observados.clear()
	entrada(slot, 4, inicio + Vector3(8, 0, -12))
	await esperar(.8)
	var antes: Array = await perguntar("replantada")
	conferir("replantio volta a mostrar ao dono", (visuais() if slot == 0 else antes[0]) == 1)
	reinicio_todos.rpc()
	p.reiniciar()
	await esperar(.5)
	var fim: Array = await perguntar("reinicio")
	conferir("reinício da rodada remove peça e círculo", visuais() == 0 and fim[0] == 0)
	print("REDE slot=%d falhas=%d" % [slot, falhas])
	encerrar.rpc()
	await esperar(.3)
	get_tree().quit(1 if falhas else 0)
