extends Node
## Ensaio ENet local do Saru com duas instâncias (bots dos dois lados, simulados no anfitrião):
##   godot --headless --path . res://testes/saru_rede.tscn -- --servidor &
##   godot --headless --path . res://testes/saru_rede.tscn
## O convidado confere que recebe as ações, etapas, Ritmo e eventos do Saru e que o dano bate com o anfitrião.
var p: Partida
var anfitriao := false
var jogando := false
var acoes := {}
var etapas := {}
var ritmo_max := 0
var eventos := {}
var indicador_visto := false
var vida_final := -1.0


func _ready() -> void:
	anfitriao = Jogo.args.has("servidor")
	Jogo.partida_rede_iniciada.connect(iniciar)
	if anfitriao:
		if Jogo.criar_sala("127.0.0.1") != OK:
			get_tree().quit(2)
			return
		Jogo.escolher("saru")
		Jogo.lobby_mudou.connect(func():
			if not jogando and Jogo.pode_iniciar(): Jogo.iniciar_rede())
	else:
		multiplayer.connected_to_server.connect(func(): Jogo.escolher("pantera"))
		if Jogo.entrar("127.0.0.1") != OK:
			get_tree().quit(2)
	get_tree().create_timer(40).timeout.connect(func(): get_tree().quit(3))


func iniciar(kits: Array) -> void:
	jogando = true
	p = Partida.new()
	p.name = "Partida"
	add_child(p)
	p.iniciar({"modo": "host" if anfitriao else "cliente", "kits": kits, "local_idx": 0 if anfitriao else 1,
		"bots": [true, true] if anfitriao else [false, false], "dificuldade": 0.85})
	if anfitriao:
		_ensaio.call_deferred()


func _process(_dt: float) -> void:
	if anfitriao or p == null or p.lutadores.is_empty():
		return
	var s := p.lutadores[0]
	if s.acao != "":
		acoes[s.acao] = true
	if s.acao == SaruCombate.COMBO:
		etapas[int(s.dados.get("etapa", 0))] = true
	ritmo_max = maxi(ritmo_max, s.ritmo)
	for n in s.visual.find_children("*", "Node3D", true, false):
		if n.top_level and n.visible and n.get_parent() is SaruIndicadores:
			indicador_visto = true


func _ensaio() -> void:
	await get_tree().create_timer(16.0).timeout
	_relatorio.rpc(p.lutadores[1].vida, p.lutadores[0].vida)
	await get_tree().create_timer(0.6).timeout
	get_tree().quit(0)


@rpc("authority", "reliable")
func _relatorio(vida_rival_host: float, vida_saru_host: float) -> void:
	for e in p.log_eventos():
		eventos[e["e"]] = int(eventos.get(e["e"], 0)) + 1
	var falhas := 0
	var conferir := func(nome: String, ok: bool, det := "") -> void:
		print(("OK    " if ok else "FALHA ") + nome + ("  (" + det + ")" if det != "" else ""))
		if not ok:
			falhas += 1
	conferir.call("convidado recebe ações do Saru", acoes.size() >= 3, str(acoes.keys()))
	conferir.call("convidado recebe as etapas do combo", etapas.size() >= 2, str(etapas.keys()))
	conferir.call("convidado recebe o Ritmo Marcial", ritmo_max >= 1, "máx %d" % ritmo_max)
	conferir.call("convidado recebe eventos de impacto do Saru", eventos.get("saru_impacto", 0) > 0, str(eventos))
	conferir.call("indicadores de alcance aparecem no convidado", indicador_visto)
	var vr := p.lutadores[1].vida
	var vs := p.lutadores[0].vida
	conferir.call("vida igual nos dois lados (sem dano duplicado)", absf(vr - vida_rival_host) < 0.01 and absf(vs - vida_saru_host) < 0.01,
		"rival %.1f/%.1f, saru %.1f/%.1f" % [vr, vida_rival_host, vs, vida_saru_host])
	print("REDE: %d falha(s)" % falhas)
	get_tree().create_timer(0.3).timeout.connect(func(): get_tree().quit(1 if falhas else 0))
