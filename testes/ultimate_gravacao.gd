extends Node
## Gravação coreografada no Treino da ultimate (Bomba Invisível), vista do dono ou do rival.
##   godot --path . --write-movie dono.avi --fixed-fps 30 res://testes/ultimate_gravacao.tscn -- --pov=dono|rival
## Mesmo Lutador, colisões, câmera e regras da partida; só o roteiro de entradas é escrito aqui.
var p: Partida
var l: Lutador
var r: Lutador
var frame := 0
var pouso := Vector3.ZERO
var armada := false
var fim := -1
var titulo := Label.new()
var detalhe := Label.new()
var pov := "dono"
var detonacoes := 0


func _ready() -> void:
	pov = str(Jogo.args.get("pov", "dono"))
	p = Partida.new()
	add_child(p)
	p.iniciar({"modo": "local", "kits": ["tanuki", "pantera"], "bots": [false, false], "local_idx": 0 if pov == "dono" else 1})
	l = p.lutadores[0]
	r = p.lutadores[1]
	l.objeto_tanuki.connect(func(o):
		o.evento.connect(func(evento, pos):
			if evento == "armada":
				armada = true
				pouso = pos
				texto("DONO   ·   Bomba armada" if pov == "dono" else "RIVAL   ·   Tanuki plantou",
					"Peça e círculo dourado (raio 0,55 m) na tela do dono" if pov == "dono" else "Na tela do rival: nada no chão")
			if evento == "detonada":
				detonacoes += 1
				fim = frame
				texto("PISADA NA BORDA   ·   impacto ×%d" % detonacoes,
					"Pantera a %.2f m do centro   ·   %.0f → %.0f PV" % [Vector2(r.global_position.x - pouso.x, r.global_position.z - pouso.z).length(), r.kit.vida, r.vida])))
	var lay := CanvasLayer.new()
	add_child(lay)
	var panel := PanelContainer.new()
	lay.add_child(panel)
	panel.position = Vector2(14, 14)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("233638ec")
	style.set_corner_radius_all(6)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 5
	style.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", style)
	var v := VBoxContainer.new()
	panel.add_child(v)
	v.add_child(titulo)
	v.add_child(detalhe)
	titulo.add_theme_font_size_override("font_size", 20)
	detalhe.add_theme_font_size_override("font_size", 14)
	titulo.modulate = Color("f4c478")
	var yaw := 0.
	l.reiniciar(Vector3(-.65, .015, 1.1), yaw)
	r.reiniciar(Vector3(.58, .015, -2.6), PI)
	p.cam_yaw = (yaw + .29) if pov == "dono" else PI
	p.cam_pitch = -15
	p.cam.reiniciar()
	p.cam.atualizar(1)
	texto("TANUKI   ·   Ultimate", "visão do dono" if pov == "dono" else "visão do rival")


func texto(t: String, d: String) -> void:
	titulo.text = t
	detalhe.text = d


func mover(lut: Lutador, d: Vector3) -> void:
	lut.entrada.yaw_camera = 0
	lut.entrada.mover = Vector2(d.x, -d.z).limit_length(1.)


func _physics_process(_dt: float) -> void:
	frame += 1
	match frame:
		20: mover(l, Vector3.FORWARD)
		50:
			mover(l, Vector3.ZERO)
			l.entrada.pressionado |= 1 << 4
		100: mover(l, (pouso - l.global_position).slide(Vector3.UP).normalized())
		150: mover(l, Vector3(-.55, 0, .84))
		190: mover(l, Vector3.ZERO)
	if armada and frame >= 200 and fim < 0:
		# o rival se aproxima devagar e pisa na borda da área (0,55 m)
		mover(r, (pouso - r.global_position).slide(Vector3.UP).normalized() * .38)
	elif fim >= 0:
		r.entrada.mover = Vector2.ZERO
	if (fim >= 0 and frame > fim + 100) or frame > 700:
		print("FIM GRAVACAO ", pov, " detonacoes=", detonacoes, " vida=", r.vida)
		get_tree().quit()
