extends Node
## Ensaio ENet local com duas instâncias. O convidado envia os comandos pela entrada normal.
var p: Partida
var atirador: Lutador
var rival: Lutador
var anfitriao := false
var slot := 0
var inicio := Vector3(0, 8, 0)
var ponto := Vector3.ZERO
var falhas := 0
var observados := {}
var clipes := {}
var tipos := {}
var fumaca_vista := false
var pos_dash := Vector3.ZERO
var jogando := false
var relatado := false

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
	get_tree().create_timer(25).timeout.connect(func(): get_tree().quit(3))

func esperar(t: float) -> void:
	await get_tree().create_timer(t, true, true).timeout

func conferir(nome: String, ok: bool) -> void:
	print("OK " if ok else "FALHA ", nome)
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
	atirador = p.lutadores[slot]
	rival = p.lutadores[1-slot]
	conferir("seleção do lobby", atirador.kit.id == "tanuki")
	bloco(inicio + Vector3(0,-.2,-2), Vector3(18,.4,18))
	bloco(inicio + Vector3(1.3,1.2,-2), Vector3(.2,2.4,14))
	if anfitriao:
		atirador.reiniciar(inicio, 0)
		rival.reiniciar(inicio + Vector3(0,0,-3), PI)
		atirador.objeto_tanuki.connect(func(obj):
			obj.evento.connect(func(e, pos):
				observados[e] = observados.get(e,0) + 1
				if e == "armada": ponto = pos))
		ensaio.call_deferred()

func _process(_delta: float) -> void:
	if anfitriao or not p:return
	if atirador.visual.clipe != "": clipes[atirador.visual.clipe] = true
	for obj in p._tanuki_visuais.values():
		if obj.replica and obj.get_child_count() > 0: tipos[obj.tipo] = true
	if get_tree().get_node_count_in_group("fumaca_tanuki") > 0: fumaca_vista = true

@rpc("authority","reliable")
func comando(ator: int, habilidade: int, mira: Vector3, movimento: Vector2) -> void:
	var l := p.lutadores[ator]
	l.entrada.mover = movimento
	l.entrada.yaw_camera = 0.
	l.entrada.yaw_mira = 0.
	l.entrada.mira = mira
	if habilidade >= 0:l.entrada.pressionado |= 1 << habilidade

func entrada(ator: int, habilidade: int, mira := Vector3.ZERO, movimento := Vector2.ZERO) -> void:
	if ator == 0: comando(ator, habilidade, mira, movimento)
	else: comando.rpc(ator, habilidade, mira, movimento)

func ensaio() -> void:
	await esperar(.35)
	entrada(slot, -1, Vector3.ZERO, Vector2.UP)
	await esperar(.22)
	entrada(slot, -1)
	await esperar(.18)
	entrada(slot, 0, rival.centro())
	await esperar(.90)
	var refletido := Vector3(2.4-rival.global_position.x, rival.centro().y, rival.global_position.z)
	entrada(slot, 2, refletido)
	await esperar(1.45)
	entrada(slot, 1, atirador.global_position + Vector3.FORWARD)
	await esperar(1.4)
	var comeco_dash := atirador.global_position
	entrada(slot, 3, Vector3.ZERO, Vector2.RIGHT)   # Botas com Mola: a direção vem da mira (yaw 0 = frente)
	await esperar(.10)
	entrada(slot, -1)
	await esperar(1.1)
	pos_dash = atirador.global_position
	conferir("Botas com Mola percorre 4,5 m na mira", absf(Vector2(pos_dash.x - comeco_dash.x, pos_dash.z - comeco_dash.z).length() - 4.5) < .15)
	await esperar(.18)
	conferir("freada sem deslizar", atirador.global_position.distance_to(pos_dash)<.005)
	atirador.reiniciar(inicio, 0)
	await esperar(.18)
	entrada(slot, 4, inicio + Vector3(-.7,0,-1.7))
	await esperar(1.1)
	conferir("dois acertos e um rebote", observados.get("acerto")==2 and observados.get("rebote")==1)
	conferir("fumaça e pouso sem dano", observados.get("fumaca")==1 and observados.get("armada")==1 and rival.vida == 101)
	atirador.global_position = ponto
	await esperar(.25)
	conferir("dono não ativa", not observados.has("detonada"))
	atirador.global_position = inicio + Vector3(-2,0,1)
	rival.global_position = ponto + Vector3(0,.003,.55)
	entrada(1-slot, -1, Vector3.ZERO, Vector2(0,1))
	await esperar(.23)
	entrada(1-slot, -1)
	await esperar(.42)
	conferir("pisada única e empurrão", observados.get("detonada")==1 and rival.vida==85 and rival.global_position.z>ponto.z+.20)
	coletar.rpc()
	await esperar(.45)
	conferir("cliente enviou o relatório", relatado)
	encerrar.rpc()
	await esperar(.20)
	get_tree().quit(1 if falhas else 0)

@rpc("authority","reliable")
func coletar() -> void:
	var contagens := {}
	for item in p.log_eventos():
		var ev: String = item["e"]
		contagens[ev] = contagens.get(ev,0) + 1
	var completos := true
	for clipe in ["Guarda","Corrida","Dash_Curto","Tiro_Basico","Tiro_Ricochete","Bomba_Fumaca","Bomba_Invisivel_Colocar"]:
		completos = completos and clipes.has(clipe)
	var resultado := [completos, tipos.size()==3 and not tipos.has(4), fumaca_vista,
		p._tanuki_visuais.is_empty() and contagens.get("tanuki_voo")==3 and contagens.get("tanuki_fim_voo")==3,
		contagens.get("tanuki_trajeto")==1, contagens.get("dano")==3 and rival.vida==85]
	print("Observação cliente ", resultado, " eventos ", contagens, " clipes ", clipes)
	relatorio.rpc_id(1, resultado)

@rpc("any_peer","reliable")
func relatorio(itens: Array) -> void:
	if not anfitriao:return
	relatado = true
	var nomes := ["sete clipes no convidado","três projéteis visíveis, R sem voo","nuvem no convidado","três solturas e três remoções","uma trajetória refletida","três impactos e vida convergente"]
	for i in nomes.size():conferir(nomes[i], itens[i])

@rpc("authority","reliable")
func encerrar() -> void:
	get_tree().quit(0)
