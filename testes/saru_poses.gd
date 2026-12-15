extends Node
## Poses do Saru: usa cada habilidade contra um alvo e salva quadros de uma câmera fixa (precisa de janela: xvfb).
##   godot --path . --resolution 800x600 res://testes/saru_poses.tscn -- --visual --saida=/tmp/saru [--so=0,2] [--alvo=pantera]
## Arquivo: <hab+1>_<n>_<fase>.png (0 = guarda/corrida).
var p: Partida


func _ready() -> void:
	var saida: String = Jogo.args.get("saida", "/tmp/saru")
	DirAccess.make_dir_recursive_absolute(saida)
	p = Partida.new()
	add_child(p)
	p.iniciar({"modo": "teste", "kits": ["saru", Jogo.args.get("alvo", "pantera")], "bots": [false, false]})
	if Jogo.args.has("rival"):
		p.local_idx = 1          # vista do oponente: avisos em vermelho tracejado
	var s: Lutador = p.lutadores[0]
	var r: Lutador = p.lutadores[1]
	s.global_position = Vector3(-2.0, 0.05, 0)
	s.yaw = -PI * 0.5
	r.global_position = Vector3(2.6, 0.05, 0)
	r.yaw = PI * 0.5
	r.kit = r.kit.duplicate()
	r.vida = 99999
	for l in [s, r]:
		l.entrada.yaw_camera = l.yaw
		l.entrada.yaw_mira = l.yaw
	await get_tree().physics_frame
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	cam.fov = 50
	var so: Array = str(Jogo.args.get("so", "")).split(",", false)
	var plano := [
		[-1, [0.0, 0.5]],                         # guarda
		[-2, [0.2, 0.35, 0.5]],                   # corrida
		[0, [0.1, 0.22, 0.3, 0.55]],              # combo 1
		[10, [0.12, 0.25, 0.32]],                 # combo 2 (logo depois)
		[20, [0.15, 0.3, 0.4, 0.6]],              # combo 3
		[2, [0.12, 0.25, 0.33, 0.45, 0.6]],       # Q
		[1, [0.1, 0.4, 0.8, 1.2]],                # defesa
		[3, [0.1, 0.25, 0.35, 0.45, 0.6]],        # salto
		[4, [0.2, 0.45, 0.65, 0.78, 0.86, 1.2]],  # ultimate
	]
	var n := 0
	for item in plano:
		var i: int = item[0]
		var base := i % 10 if i >= 0 else i
		if so.size() > 0 and not str(base) in so:
			continue
		if i < 10:
			await _esperar(s)
		s.global_position = Vector3(-2.0, 0.05, 0) if i != 2 and i != 4 else Vector3(-4.0, 0.05, 0)
		if i == 3:
			s.global_position = Vector3(-4.0, 0.05, 2.5)
		s.yaw = -PI * 0.5
		r.global_position = Vector3(2.6 if i != 4 else 3.0, 0.05, 0)
		if i >= 0:
			s.cd[base] = 0.0
			if i == 20:
				s.combo_prox = 3
				s.combo_janela = 0.5
			s.entrada.pressionado |= 1 << base
		if i == -2:
			s.entrada.mover = Vector2(0, 1)
		var f0 := Engine.get_physics_frames()
		for tt in item[1]:
			while (Engine.get_physics_frames() - f0) / 60.0 < tt:
				await get_tree().physics_frame
				if i == -2:
					s.global_position.x = -2.0
			var alvo := s.global_position + Vector3(1.2 if i in [2, 4] else 0.6, 0.9, 0)
			var c := alvo + Vector3(float(Jogo.args.get("cx", "1.2")), float(Jogo.args.get("cy", "1.6")), float(Jogo.args.get("cz", "5.2")))
			if i == 4:
				c = alvo + Vector3(1.5, 3.2, 8.5)
			cam.look_at_from_position(c, alvo)
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%d_%02d_%s.png" % [saida, base + 1, n, s.fase if s.fase != "" else "livre"])
			n += 1
		s.entrada.mover = Vector2.ZERO
	get_tree().quit()


func _esperar(t: Lutador) -> void:
	for k in 40:
		await get_tree().physics_frame
	while t.acao != "":
		await get_tree().physics_frame
