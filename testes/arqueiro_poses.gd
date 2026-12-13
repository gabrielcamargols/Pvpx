extends Node
## Poses do Arqueiro: dispara cada habilidade e salva quadros de uma câmera lateral. Precisa de janela (xvfb).
##   godot --path . res://testes/arqueiro_poses.tscn -- --saida=/tmp/arq
var p: Partida
func _ready() -> void:
	var saida: String = Jogo.args.get("saida", "/tmp/arq")
	DirAccess.make_dir_recursive_absolute(saida)
	p = Partida.new()
	add_child(p)
	p.iniciar({"modo": "teste", "kits": ["arqueiro", "golem"], "bots": [false, false]})
	var t: Lutador = p.lutadores[0]
	var r: Lutador = p.lutadores[1]
	r.global_position = t.global_position + Vector3(0, 0, -30)
	r.vida = 99999
	await get_tree().physics_frame
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	var plano := [
		[4, [0.34]],
	] if Jogo.args.has("so_tiro") else [
		# [habilidade, [instantes em s depois do início]]
		[-1, [0.0]],
		[0, [0.1, 0.25, 0.4, 0.55, 0.65, 0.75]],
		[1, [0.08, 0.2, 0.3, 0.42]],
		[2, [0.04, 0.08, 0.14, 0.22]],
		[3, [0.1, 0.2, 0.3, 0.4, 0.5]],
		[4, [0.15, 0.3, 0.45, 0.7, 0.95]],
	]
	var n := 0
	for item in plano:
		await _esperar(t)
		var i: int = item[0]
		if i >= 0:
			t.cd[i] = 0.0
			t.entrada.pressionado |= 1 << i
			if i == 3:
				t.entrada.mover = Vector2(0, 1)
		var t0 := Time.get_ticks_msec()
		var f0 := Engine.get_physics_frames()
		for tt in item[1]:
			while (Engine.get_physics_frames() - f0) / 60.0 < tt:
				await get_tree().physics_frame
			var c := t.global_position + Vector3(1.0, 1.0, float(Jogo.args.get("dist", "2.3"))).rotated(Vector3.UP, t.yaw)
			cam.look_at_from_position(c, t.global_position + Vector3(0, 1.0, 0))
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%d_%02d.png" % [saida, i + 1, n])
			n += 1
		t.entrada.mover = Vector2.ZERO
	get_tree().quit()

func _esperar(t: Lutador) -> void:
	for k in 90:
		await get_tree().physics_frame
	while t.acao != "":
		await get_tree().physics_frame
