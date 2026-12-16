extends Node
## Vídeo de cada ataque do Saru, um por vez, com nome, fase e tempo na tela (para analisar as animações).
##   xvfb-run godot --path . --resolution 960x540 --write-movie /tmp/x/f.png --fixed-fps 60 \
##       res://testes/saru_ataques_video.tscn -- --visual [--angulo=lado|frente|costas]
## Grava em --log=<arquivo> (padrão /tmp/saru_ataques.log) o quadro inicial e final de cada ataque e a fase de cada quadro.

const ATAQUES := [
	# [slot, nome, toques extras do básico (combo), mover durante]
	[0, "Combo do Bastão (clique esquerdo, 3 etapas)", 2, Vector2.ZERO],
	[1, "Defesa Giratória (botão direito)", 0, Vector2.ZERO],
	[2, "Bastão Extensível (Q)", 0, Vector2.ZERO],
	[3, "Salto Acrobático (Shift)", 0, Vector2(0, 1)],
	[4, "Bastão Colossal (R)", 0, Vector2.ZERO],
]

var p: Partida
var cam: Camera3D
var titulo: Label
var info: Label
var angulo := "lado"
var _cam_pos := Vector3.ZERO
var _log: FileAccess
var _quadro := 0
var _atual := ""
var _t0 := 0
var _largo := false


func _ready() -> void:
	angulo = Jogo.args.get("angulo", "lado")
	_log = FileAccess.open(Jogo.args.get("log", "/tmp/saru_ataques.log"), FileAccess.WRITE)
	p = Partida.new()
	add_child(p)
	p.iniciar({"modo": "teste", "kits": ["saru", "pantera"], "bots": [false, false]})
	var r: Lutador = p.lutadores[1]
	r.kit = r.kit.duplicate()
	r.vida = 99999
	cam = Camera3D.new()
	cam.fov = 45
	add_child(cam)
	cam.current = true
	var cl := CanvasLayer.new()
	add_child(cl)
	titulo = _rotulo(cl, 26, Vector2(18, 12))
	info = _rotulo(cl, 20, Vector2(18, 50))
	_rodar()


func _rotulo(pai: Node, tam: int, pos: Vector2) -> Label:
	var l := Label.new()
	l.position = pos
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	pai.add_child(l)
	return l


func _posicionar() -> void:
	var s: Lutador = p.lutadores[0]
	var r: Lutador = p.lutadores[1]
	s.reiniciar(Vector3(-3.0, 0.05, 0.0), -PI * 0.5)
	r.reiniciar(Vector3(1.6, 0.05, 0.0), PI * 0.5)
	r.vida = 99999
	for l in [s, r]:
		l.entrada.yaw_camera = l.yaw
		l.entrada.yaw_mira = l.yaw
	p.cam_yaw = s.yaw


func _rodar() -> void:
	await get_tree().physics_frame
	var s: Lutador = p.lutadores[0]
	for k in ATAQUES.size():
		var a: Array = ATAQUES[k]
		var slot: int = a[0]
		_largo = slot == 4
		_posicionar()
		if slot == 4:
			p.lutadores[1].reiniciar(Vector3(3.5, 0.05, 0.0), PI * 0.5)
		_cam_pos = Vector3.ZERO
		_atual = ""
		titulo.text = "%d/%d  %s" % [k + 1, ATAQUES.size(), a[1]]
		for i in s.cd.size():
			s.cd[i] = 0.0
		await _esperar_quadros(45)        # guarda parada antes do golpe
		_atual = str(a[1])
		_t0 = _quadro
		_log.store_line("INICIO %d %d %s" % [k + 1, _quadro, a[1]])
		s.entrada.mover = a[3]
		s.entrada.pressionado |= 1 << slot
		var extras: int = a[2]
		var espera := 0
		var ultima_etapa := 0
		while true:
			await get_tree().physics_frame
			espera += 1
			# combo: aperta de novo no meio de cada etapa (buffer), como o jogador faria
			var et := int(s.dados.get("etapa", 0)) if s.acao == SaruCombate.COMBO else 0
			# o buffer só aceita o toque no fim da etapa: segura o clique durante a recuperação
			ultima_etapa = maxi(ultima_etapa, et)
			if extras > 0 and et > 0 and et <= extras and s.fase == "recuperacao":
				s.entrada.pressionado |= 1
			if s.acao == "" and espera > 2 and (slot != 0 or ultima_etapa > extras):
				break
			if _quadro - _t0 > 600:
				break
		s.entrada.mover = Vector2.ZERO
		_log.store_line("FIM %d %d" % [k + 1, _quadro])
		_atual = ""
		await _esperar_quadros(40)        # retorno à guarda
	_log.close()
	get_tree().quit()


func _esperar_quadros(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _physics_process(_dt: float) -> void:
	if p == null or p.lutadores.is_empty():
		return
	_quadro += 1
	var s: Lutador = p.lutadores[0]
	var fase := s.fase if s.acao != "" else "guarda"
	var etapa := ""
	if s.acao == SaruCombate.COMBO:
		etapa = "  etapa %d" % int(s.dados.get("etapa", 1))
	if _atual != "":
		info.text = "fase: %s%s     t = %.2f s     quadro %d" % [fase, etapa, (_quadro - _t0) / 60.0, _quadro - _t0]
		if _log:
			_log.store_line("Q %d %s%s" % [_quadro, fase, etapa])
	else:
		info.text = "guarda"


func _process(_dt: float) -> void:
	if p == null or p.lutadores.is_empty():
		return
	var s: Lutador = p.lutadores[0]
	var alvo := s.global_position + Vector3(0.6, 0.85, 0.0)
	var d := 6.5 if _largo else 4.6
	var off := Vector3(0.0, 0.5, d)                       # de lado (vê os joelhos e cotovelos)
	match angulo:
		"frente":
			off = Vector3(d * 0.75, 0.6, d * 0.65)       # 3/4 pela frente
		"costas":
			off = Vector3(-d * 0.8, 1.2, d * 0.55)       # 3/4 por trás (perto da câmera do jogo)
	var dest := alvo + off
	_cam_pos = dest if _cam_pos == Vector3.ZERO else _cam_pos.lerp(dest, 0.12)
	cam.look_at_from_position(_cam_pos, alvo)
