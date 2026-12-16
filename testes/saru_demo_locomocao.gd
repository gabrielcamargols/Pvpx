extends Node
## Demonstração da locomoção do Saru, dirigida como um jogador (câmera do jogo + joystick + botões):
## parado → caminhada → corrida → frenagem → lateral em guarda (os dois lados) → recuo → corrida para o ataque → salto.
##   godot --path . --resolution 1280x720 --write-movie /tmp/x/f.png --fixed-fps 30 res://testes/saru_demo_locomocao.tscn
##   -- --perfil   (câmera lateral fixa acompanhando, em vez da câmera do jogo)
var p: Partida
var t := 0.0
var perfil := false
var cam_perfil: Camera3D

## [início, fim, mover (relativo à câmera), velocidade da câmera (graus/s), botão, legenda]
const ROTEIRO := [
	[0.0, 1.2, Vector2.ZERO, 0.0, -1, "parado em guarda"],
	[1.2, 3.2, Vector2(0, 0.4), 0.0, -1, "caminhada"],
	[3.2, 4.8, Vector2(0, 1), 0.0, -1, "corrida"],
	[4.8, 5.8, Vector2.ZERO, 0.0, -1, "frenagem"],
	[5.8, 6.6, Vector2.ZERO, -1.0, -1, "vira para o oponente"],
	[6.6, 8.6, Vector2(1, 0), 0.0, -1, "lateral em guarda (direita)"],
	[8.6, 10.4, Vector2(-1, 0), 0.0, -1, "lateral em guarda (esquerda)"],
	[10.4, 11.6, Vector2(0, -0.6), 0.0, -1, "recuo em guarda"],
	[11.6, 12.4, Vector2(0, 1), 0.0, -1, "corrida para o ataque"],
	[12.4, 13.6, Vector2(0, 0.6), 0.0, 0, "combo correndo"],
	[13.6, 15.0, Vector2.ZERO, 0.0, -1, "volta à guarda"],
	[15.0, 15.2, Vector2(1, 0), 0.0, 3, "salto com bastão"],
	[15.2, 17.0, Vector2.ZERO, 0.0, -1, "retorno suave"],
]


class Roteiro:
	var demo
	func pensar(_dt: float) -> void:
		demo._pilotar()


func _ready() -> void:
	perfil = Jogo.args.has("perfil")
	p = Partida.new()
	add_child(p)
	p.iniciar({"modo": "local", "kits": ["saru", "pantera"], "local_idx": 0, "bots": [false, false]})
	var r := Roteiro.new()
	r.demo = self
	p.bots[0] = r
	var s := p.lutadores[0]
	var o := p.lutadores[1]
	s.reiniciar(Vector3(-12, 0.05, 0), -PI * 0.5)
	o.reiniciar(Vector3(10.5, 0.05, 0.0), PI * 0.5)
	o.kit = o.kit.duplicate()
	o.kit.vida = 9999.0
	o.vida = 9999.0
	p.cam_yaw = -PI * 0.5
	p.cam_pitch = -12.0
	if perfil:
		cam_perfil = Camera3D.new()
		cam_perfil.fov = 46
		add_child(cam_perfil)
		cam_perfil.current = true
		# tomada de perfil: as coberturas da arena ficariam entre a câmera e o Saru
		_esconder_coberturas(p)


var _apertou := {}

func _pilotar() -> void:
	var s := p.lutadores[0]
	var dt := get_physics_process_delta_time()
	t += dt
	var seg: Array = ROTEIRO[-1]
	for r in ROTEIRO:
		if t >= r[0] and t < r[1]:
			seg = r
			break
	if float(seg[3]) != 0.0:
		# gira a câmera até olhar para o oponente
		var d := p.lutadores[1].global_position - s.global_position
		var alvo := atan2(-d.x, -d.z)
		p.cam_yaw = rotate_toward(p.cam_yaw, alvo, deg_to_rad(180.0) * dt)
	s.entrada.mover = seg[2]
	s.entrada.yaw_camera = p.cam_yaw
	s.entrada.yaw_mira = p.cam_yaw
	var b: int = seg[4]
	if b >= 0:
		# combo: um toque a cada 0,35 s (o jogador apertando de novo); salto: um toque
		var chave := "%d_%d" % [b, int((t - float(seg[0])) / 0.35)]
		if not _apertou.has(chave):
			_apertou[chave] = true
			s.entrada.pressionado |= 1 << b
	if t > 17.2:
		get_tree().quit()


func _process(_dt: float) -> void:
	if cam_perfil and p and not p.lutadores.is_empty():
		var s := p.lutadores[0]
		var alvo := s.global_position + Vector3.UP * 0.8
		cam_perfil.global_position = cam_perfil.global_position.lerp(alvo + Vector3(0.0, 0.35, 4.0), 0.2) if cam_perfil.global_position != Vector3.ZERO else alvo + Vector3(0.0, 0.35, 4.0)
		cam_perfil.look_at(alvo)


func _esconder_coberturas(n: Node) -> void:
	for c in n.get_children():
		if c is GeometryInstance3D:
			var g: Vector3 = c.global_position
			for cb in Arena.COBERTURAS:
				if Vector2(g.x - cb.x, g.z - cb.z).length() < 1.8 and g.y < 2.5:
					c.visible = false
		_esconder_coberturas(c)
