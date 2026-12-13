extends Node
## Bot de Tanuki contra o bot de cada outro personagem (45 s cada): mostra quem ganha e quanto de vida sobra.
##   godot --headless --audio-driver Dummy --fixed-fps 60 res://testes/bot_tanuki_duelos.tscn
func _ready() -> void:
	var vit := 0
	var total := 0
	for k in (Jogo.args.get("so", "pantera,golem,arqueiro,kabuto") as String).split(","):
		for lado in 2:
			var p := Partida.new()
			add_child(p)
			var kits := ["tanuki", k] if lado == 0 else [k, "tanuki"]
			p.iniciar({"modo": "teste", "kits": kits, "bots": [true, true], "dificuldade": 0.6})
			var t: Lutador = p.lutadores[lado]
			var r: Lutador = p.lutadores[1 - lado]
			var f := 0
			while f < 60 * 45:
				f += 1
				await get_tree().physics_frame
				if t.morto or r.morto:
					break
			var ganhou := r.morto or (not t.morto and t.vida / t.kit.vida >= r.vida / r.kit.vida)
			vit += 1 if ganhou else 0
			total += 1
			print("  acoes tanuki ", t.estatisticas["acoes"], " rival ", r.estatisticas["acoes"], " fim em ", f / 60.0, "s")
			print("DUELO tanuki x %s: %s  tanuki %.0f/%.0f  rival %.0f/%.0f" % [k, "GANHOU" if ganhou else "perdeu", t.vida, t.kit.vida, r.vida, r.kit.vida])
			p.queue_free()
			await get_tree().physics_frame
	print("TANUKI_DUELOS %d/%d" % [vit, total])
	get_tree().quit()
