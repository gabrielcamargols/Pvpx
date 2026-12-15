extends Node
## Torneio de balanceamento: todos contra todos, bots dos dois lados com a mesma dificuldade, trocando de lado.
##   godot --headless --path . --audio-driver Dummy --fixed-fps 60 res://testes/balanceamento.tscn -- n=6 dif=0.8 limite=90
## Escreve uma linha por luta e o resumo em /tmp/balanceamento.csv e na saída.
## Atenção: mede o kit JUNTO com a IA do bot de cada personagem (um bot mais esperto puxa o resultado).

var n := 6
var dif := 0.8
var limite := 90.0
var linhas := ["a,b,lado_a,vencedor,tempo,vida_a,vida_b,dano_a,dano_b"]
var stats := {}       # kit -> {"acoes": {}, "acertos": {}}
var so := []          # só confrontos com estes kits (vazio = todos)


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("n="): n = int(a.trim_prefix("n="))
		if a.begins_with("dif="): dif = float(a.trim_prefix("dif="))
		if a.begins_with("limite="): limite = float(a.trim_prefix("limite="))
		if a.begins_with("so="): so = a.trim_prefix("so=").split(",")
	_rodar.call_deferred()


func _rodar() -> void:
	var elenco: Array = Jogo.ELENCO_JOGAVEL
	var semente := 1
	for i in elenco.size():
		for j in range(i + 1, elenco.size()):
			for k in n:
				var a: String = elenco[i]
				var b: String = elenco[j]
				if so.size() > 0 and not (a in so or b in so):
					continue
				var lado := k % 2          # alterna quem fica no lugar 0
				await _luta(a, b, lado, semente)
				semente += 1
	var f := FileAccess.open("/tmp/balanceamento.csv", FileAccess.WRITE)
	f.store_string("\n".join(linhas))
	f.close()
	for id in stats:
		var st: Dictionary = stats[id]
		var txt := ""
		for ac in st["acoes"]:
			txt += "%s %d/%d  " % [ac, int(st["acertos"].get(ac, 0)), int(st["acoes"][ac])]
		print("STATS %s: %s | acertos %s" % [id, txt, st["acertos"]])
	print("FIM")
	get_tree().quit()


func _luta(a: String, b: String, lado: int, semente: int) -> void:
	var p := Partida.new()
	add_child(p)
	var kits := [a, b] if lado == 0 else [b, a]
	p.iniciar({"modo": "teste", "kits": kits, "local_idx": 0, "bots": [false, false]})
	for i in 2:
		var bot := Bot.new()
		bot.configurar(p.lutadores[i], dif)
		bot.rng.seed = semente * 7919 + i * 104729
		p.bots[i] = bot
	var dano := [0.0, 0.0]
	var t := 0
	var max_t := int(limite * Engine.physics_ticks_per_second)
	var ant := [p.lutadores[0].vida, p.lutadores[1].vida]
	while not p.acabou and t < max_t:
		await get_tree().physics_frame
		t += 1
		for i in 2:
			var v: float = p.lutadores[i].vida
			if v < ant[i]:
				dano[1 - i] += ant[i] - v
			ant[i] = v
	var ia := 0 if lado == 0 else 1          # índice do personagem "a" na partida
	var ib := 1 - ia
	var venc := "empate"
	if p.acabou:
		venc = a if p.vencedor == ia else b
	else:
		# tempo esgotado: vence quem tem mais vida proporcional
		var pa := p.lutadores[ia].vida / p.lutadores[ia].kit.vida
		var pb := p.lutadores[ib].vida / p.lutadores[ib].kit.vida
		if absf(pa - pb) > 0.05:
			venc = (a if pa > pb else b) + "*"
	var seg := float(t) / Engine.physics_ticks_per_second
	var lin := "%s,%s,%d,%s,%.1f,%.0f,%.0f,%.0f,%.0f" % [a, b, ia, venc, seg, p.lutadores[ia].vida, p.lutadores[ib].vida, dano[ia], dano[ib]]
	linhas.append(lin)
	print(lin)
	for l in p.lutadores:
		var st: Dictionary = stats.get(l.kit.id, {"acoes": {}, "acertos": {}})
		for k in ["acoes", "acertos"]:
			for ac in l.estatisticas[k]:
				st[k][ac] = int(st[k].get(ac, 0)) + int(l.estatisticas[k][ac])
		stats[l.kit.id] = st
	p.queue_free()
	await get_tree().physics_frame
