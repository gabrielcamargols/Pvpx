extends Node
## Assistência de mira do jogador e mira "humana" do bot.
##   godot --headless --path . --audio-driver Dummy res://testes/mira_justa.tscn
var res := []
var p: Partida


func ok(n: String, c: bool, d := "") -> void:
	res.append(c)
	print(("  OK   " if c else "  FALHA") + "  " + n + ("  (" + d + ")" if d != "" else ""))


func quadros(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	_rodar.call_deferred()


func _rodar() -> void:
	p = Partida.new()
	add_child(p)
	p.iniciar({"modo": "teste", "kits": ["pantera", "arqueiro"], "bots": [false, false]})
	await quadros(3)
	var eu := p.lutadores[0]
	var o := p.lutadores[1]
	eu.global_position = Vector3(0, 0.05, 0)
	o.global_position = Vector3(0, 0.05, -6)        # à frente (yaw 0 olha para -Z)
	await quadros(2)
	var e := Lutador.Entrada.new()
	Jogo.assistencia_mira = true
	for caso in [[deg_to_rad(12.0), true, "12° de desvio a 6 m: vai no oponente"],
			[deg_to_rad(35.0), false, "35° de desvio a 6 m: fica onde você mirou"]]:
		e.yaw_mira = caso[0]
		HudCombate.assistir_mira(e, p, eu)
		ok(caso[2], (absf(e.yaw_mira) < 0.001) == caso[1], "yaw %.1f°" % rad_to_deg(e.yaw_mira))
	o.global_position = Vector3(0, 0.05, -1.8)
	await quadros(2)
	e.yaw_mira = deg_to_rad(35.0)
	HudCombate.assistir_mira(e, p, eu)
	ok("colado (1,8 m) o cone abre até 40°", absf(e.yaw_mira) < 0.001)
	Jogo.assistencia_mira = false
	e.yaw_mira = deg_to_rad(12.0)
	HudCombate.assistir_mira(e, p, eu)
	ok("desligada nas configurações: não mexe", absf(e.yaw_mira - deg_to_rad(12.0)) < 0.001)
	Jogo.assistencia_mira = true
	# parede no meio
	var b := StaticBody3D.new()
	var c := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(3, 3, 0.2)
	c.shape = bx
	b.add_child(c)
	p.add_child(b)
	b.global_position = Vector3(0, 1.5, -3)
	o.global_position = Vector3(0, 0.05, -6)
	await quadros(3)
	e.yaw_mira = deg_to_rad(10.0)
	HudCombate.assistir_mira(e, p, eu)
	ok("com parede no meio não ajuda", absf(e.yaw_mira - deg_to_rad(10.0)) < 0.001)
	b.queue_free()
	await quadros(2)

	# bot: não vira a câmera instantaneamente
	var bot := Bot.new()
	bot.configurar(eu, 0.85)
	p.bots[0] = bot
	o.global_position = Vector3(0, 0.05, -6)
	await quadros(30)
	o.global_position = Vector3(0, 0.05, 6)          # passa para as costas do bot
	await quadros(3)
	var falta := absf(angle_difference(eu.entrada.yaw_camera, PI))
	ok("bot leva tempo para virar 180°", falta > deg_to_rad(90.0), "faltam %.0f°" % rad_to_deg(falta))
	await quadros(90)
	falta = absf(angle_difference(eu.entrada.yaw_camera, PI))
	ok("bot acaba virando (erro ≤ 10°)", falta < deg_to_rad(10.0), "faltam %.1f°" % rad_to_deg(falta))
	var n := 0
	for r in res:
		if r: n += 1
	print("RESULTADO: %d/%d" % [n, res.size()])
	get_tree().quit(0 if n == res.size() else 1)
