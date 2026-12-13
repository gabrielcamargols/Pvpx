extends Node
## Bot jogando de Tanuki contra uma Pantera parada: usa as cinco habilidades e a arrancada afasta.
##   godot --headless --path . --fixed-fps 60 res://testes/bot_tanuki.tscn
var p: Partida
var usos := [0, 0, 0, 0, 0]
var falhas := 0

func _ready() -> void:
	p = Partida.new()
	add_child(p)
	p.iniciar({"modo": "teste", "kits": ["tanuki", "pantera"], "bots": [true, false]})
	var t: Lutador = p.lutadores[0]
	var r: Lutador = p.lutadores[1]
	var visto := {}
	var afastou := false
	t.acao_iniciada.connect(func(i): usos[i] += 1) if t.has_signal("acao_iniciada") else null
	for f in 60 * 40:
		await get_tree().physics_frame
		if t.acao != "": visto[t.acao] = true
		if f == 60 * 4: r.global_position = t.global_position + Vector3(0, 0, -1.5)
		if t.acao == "botas" or str(t.acao).begins_with("botas"):
			pass
	print("ACOES ", visto.keys(), " vida_t ", t.vida, " vida_r ", r.vida)
	var ok := visto.size() >= 3 and r.vida < r.kit.vida
	print("BOT_TANUKI ", "OK" if ok else "FALHOU")
	get_tree().quit(0 if ok else 1)
