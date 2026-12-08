extends Node
## Roteiro de reprodução da câmera (ferramenta de teste, não faz parte do jogo normal).
##   app:  godot --path . -- --auto=camera --cenario=muro
##   web:  index.html?auto=camera&cenario=muro
## Cenários: muro, canto, pilar, esquiva, derrota.
## O Arqueiro anda por roteiro, o Golem se aproxima (bot) e a câmera gira como se fosse o polegar.
## Imprime "MARCO <nome>" nos momentos de captura e "METRICAS {json}" no fim.

const PONTOS_CORPO := [0.35, 0.85, 1.4]   # alturas no Arqueiro checadas a partir da câmera

var partida: Partida
var arq: Lutador
var golem: Lutador
var cenario := "muro"
var t := 0.0
var duracao := 8.0
var marcos := {}
var _marcos_feitos := {}
var yaw_base := 0.0
var pitch := -10.0
var amplitude := 0.9
var _dist_ant := -1.0
var _delta_ant := 0.0
var m := {"quadros": 0, "escondido": 0, "parcial": 0, "colada": 0, "fora_da_arena": 0, "saltos": 0, "tremores": 0,
	"vis_media": 0.0, "dist_min": 99.0, "dist_media": 0.0, "fora_do_quadro": 0, "inversoes": 0, "viradas_bruscas": 0}
var _morreu_em := -1.0
var _ultima_inversao := -9.0
var _rel_ant := Vector3.ZERO
var _v_ant := Vector3.ZERO
var _pitch_ant := -999.0
var _fim := false


func configurar(p: Partida, c: String) -> void:
	partida = p
	cenario = c
	arq = p.lutadores[0]
	golem = p.lutadores[1]
	partida.controles = null   # o roteiro dirige o Arqueiro; o HUD continua desenhado
	var A := Arena.APOTEMA
	match cenario:
		"muro":
			# rente ao muro norte, correndo ao longo dele; câmera do lado de fora do muro
			_por(arq, Vector3(-6.0, 0.05, -A + 1.2))
			_por(golem, Vector3(1.0, 0.05, -6.0))
			yaw_base = PI          # câmera atrás = -Z (além do muro)
			pitch = -8.0
			marcos = {"muro_1": 2.0, "muro_2": 4.5, "muro_3": 6.5}
		"canto":
			# no canto oeste-norte, junto ao pilar do vértice; câmera apontando para dentro do canto
			var v := Vector3(-A, 0, -A * 0.4142)
			_por(arq, v + Vector3(0.924, 0, 0.383) * 1.7)
			_por(golem, Vector3(-4.0, 0.05, -1.0))
			yaw_base = atan2(-0.924, -0.383)
			pitch = -10.0
			amplitude = 1.2
			marcos = {"canto_1": 2.0, "canto_2": 4.0, "canto_3": 6.0}
		"pilar":
			# passando colado à coluna da entrada oeste; câmera do lado de fora
			_por(arq, Vector3(-A + 1.25, 0.05, 6.0))
			_por(golem, Vector3(-5.0, 0.05, 0.0))
			yaw_base = -PI * 0.5
			pitch = -8.0
			amplitude = 0.8
			marcos = {"pilar_1": 1.6, "pilar_2": 3.0, "pilar_3": 5.0}
		"esquiva":
			# esquiva longa perto da borda sul
			_por(arq, Vector3(-3.0, 0.05, A - 1.3))
			_por(golem, Vector3(0.0, 0.05, 4.0))
			yaw_base = 0.0
			pitch = -10.0
			amplitude = 0.7
			marcos = {"esquiva_1": 2.25, "esquiva_2": 4.75, "esquiva_3": 6.2}
		"derrota":
			var v2 := Vector3(A, 0, A * 0.4142)
			_por(arq, v2 + Vector3(-0.924, 0, -0.383) * 1.6)
			_por(golem, v2 + Vector3(-0.924, 0, -0.383) * 4.2)
			yaw_base = atan2(0.924, 0.383)
			pitch = -8.0
			amplitude = 0.3
			duracao = 6.5
			marcos = {"derrota_luta": 0.8}
	partida.cam_yaw = yaw_base
	partida.cam_pitch = pitch
	print("CENARIO ", cenario)


func _por(l: Lutador, p: Vector3) -> void:
	l.global_position = Vector3(p.x, 0.05, p.z)
	l.velocity = Vector3.ZERO


func _physics_process(dt: float) -> void:
	if partida == null or _fim:
		return
	t += dt
	# câmera girando (como o polegar arrastando)
	partida.cam_yaw = yaw_base + sin(t * 0.9) * amplitude
	partida.cam_pitch = pitch
	var dir := Vector3.ZERO
	match cenario:
		"muro": dir = Vector3(1, 0, 0) if fmod(t, 6.0) < 3.0 else Vector3(-1, 0, 0)
		"canto": dir = Vector3(sin(t * 1.3), 0, cos(t * 1.3)) * 0.5
		"pilar": dir = Vector3(0, 0, -1) if t < 4.0 else Vector3(0, 0, 1)
		"esquiva": dir = Vector3(1, 0, 0) * 0.4
	var e := arq.entrada
	var v := dir.rotated(Vector3.UP, -partida.cam_yaw)
	e.mover = Vector2(v.x, -v.z)
	e.yaw_camera = partida.cam_yaw
	if cenario == "esquiva" and (absf(t - 2.0) < dt * 0.5 or absf(t - 4.5) < dt * 0.5):
		# esquiva longa: primeiro ao longo da borda, depois para trás (rumo ao muro)
		var d := Vector3(-1, 0, 0) if t < 3.0 else Vector3(0, 0, 1)
		var vd := d.rotated(Vector3.UP, -partida.cam_yaw)
		e.mover = Vector2(vd.x, -vd.z)
		e.pressionado |= 1 << 3
		arq.cd[3] = 0.0
	if cenario != "derrota":
		arq.vida = arq.kit.vida          # o Arqueiro não morre nos cenários de câmera
		for i in range(1, 5):
			golem.cd[i] = 99.0           # o Golem só se aproxima e soca
	else:
		arq.vida = minf(arq.vida, 1.0)
		if arq.morto and _morreu_em < 0.0:
			_morreu_em = t
			print("MARCO derrota_morte")
	for nome in marcos:
		if not _marcos_feitos.has(nome) and t >= marcos[nome]:
			_marcos_feitos[nome] = true
			print("MARCO ", nome)
	if _morreu_em > 0.0 and not _marcos_feitos.has("derrota_antes_menu") and t >= _morreu_em + 1.0:
		_marcos_feitos["derrota_antes_menu"] = true
		print("MARCO derrota_antes_menu")
	if _morreu_em > 0.0 and not _marcos_feitos.has("derrota_menu") and t >= _morreu_em + 2.8:
		_marcos_feitos["derrota_menu"] = true
		print("MARCO derrota_menu")
	if t >= duracao:
		_fim = true
		_finalizar()


func _process(dt_quadro: float) -> void:
	if partida == null or partida.camera == null or _fim or t < 0.3:
		return
	if cenario == "derrota" and _morreu_em > 0.0 and t > _morreu_em + 1.3:
		return   # depois disso o menu cobre a tela
	var cam := partida.camera.global_position
	var espaco := partida.get_world_3d().direct_space_state
	var livres := 0
	for h in PONTOS_CORPO:
		var q := PhysicsRayQueryParameters3D.create(cam, arq.global_position + Vector3.UP * h, 1)
		if espaco.intersect_ray(q).is_empty():
			livres += 1
	var vis := float(livres) / PONTOS_CORPO.size()
	m["quadros"] += 1
	m["vis_media"] += vis
	var cc: Variant = partida.get("cam")
	if Jogo.args.has("linha") and cc:
		print("T %.2f vis %.2f dist %.2f alt %.2f alvo_d %.2f alvo_h %.2f lim %.2f arq %s acao %s" % [t, vis, cc.dist, cc.alt, cc._alvo_dist, cc._alvo_alt, cc._limite, str(arq.global_position.snapped(Vector3.ONE * 0.1)), arq.acao])
	if vis < 0.34:
		m["escondido"] += 1
	elif vis < 0.99:
		m["parcial"] += 1
	# câmera colada / dentro da geometria: esfera de 0,2 m em volta da câmera
	var esf := SphereShape3D.new()
	esf.radius = 0.2
	var qs := PhysicsShapeQueryParameters3D.new()
	qs.shape = esf
	qs.transform = Transform3D(Basis.IDENTITY, cam)
	qs.collision_mask = 1
	if not espaco.intersect_shape(qs, 1).is_empty():
		m["colada"] += 1
	# o personagem está dentro do quadro da câmera (não só com visão livre)?
	if not partida.camera.is_position_in_frustum(arq.global_position + Vector3.UP * 0.8):
		m["fora_do_quadro"] += 1
		if Jogo.args.has("linha"):
			print("FQ %.2f cam %s arq %s yaw %.2f" % [t, str(cam.snapped(Vector3.ONE*0.1)), str(arq.global_position.snapped(Vector3.ONE*0.1)), partida.cam_yaw])
	if Vector2(cam.x, cam.z).length() > Arena.APOTEMA - 0.4:
		m["fora_da_arena"] += 1
	var alvo := arq.global_position + Vector3.UP * (arq.kit.altura * 0.85 + 0.35)
	var dist := cam.distance_to(alvo)
	m["dist_min"] = minf(m["dist_min"], dist)
	m["dist_media"] += dist
	# saltos: velocidade da câmera em relação ao personagem acima de 21 m/s
	# tremores: o movimento da câmera (em relação ao personagem) inverte de sentido e volta em < 0,4 s
	var rel := cam - alvo
	if _dist_ant >= 0.0 and dt_quadro > 0.0:
		var v3 := (rel - _rel_ant) / dt_quadro
		if v3.length() > 21.0:
			m["saltos"] += 1
			if Jogo.args.has("linha"):
				print("SALTO t=%.2f v=%.1f" % [t, v3.length()])
		if v3.length() > 1.8 and _v_ant.length() > 1.8 and v3.dot(_v_ant) < 0.0:
			m["inversoes"] += 1
			if t - _ultima_inversao < 0.4:
				m["tremores"] += 1
				if Jogo.args.has("linha"):
					print("TREMOR t=%.2f v=%s ant=%s" % [t, str(v3.snapped(Vector3.ONE*0.1)), str(_v_ant.snapped(Vector3.ONE*0.1))])
			_ultima_inversao = t
		if v3.length() > 0.2:
			_v_ant = v3
	_rel_ant = rel
	# viradas bruscas do olhar (só o ângulo vertical; o horizontal é do dedo do jogador)
	var fw := -partida.camera.global_transform.basis.z
	var pitch_olhar := rad_to_deg(asin(clampf(fw.y, -1.0, 1.0)))
	if _pitch_ant > -900.0 and dt_quadro > 0.0 and absf(pitch_olhar - _pitch_ant) / dt_quadro > 150.0:
		m["viradas_bruscas"] += 1
		if Jogo.args.has("linha"):
			var c4: Variant = partida.get("cam")
			print("VIRADA t=%.2f de %.0f° para %.0f° dist %.2f alt %.2f frente %.2f baixa %.2f lim %.2f" % [t, _pitch_ant, pitch_olhar, c4.dist, c4.alt, c4._olhar_frente, c4._olhar_baixa, c4._limite])
	_pitch_ant = pitch_olhar
	_dist_ant = dist


func _finalizar() -> void:
	var n := maxi(1, m["quadros"])
	var r := m.duplicate()
	r["cenario"] = cenario
	r["vis_media"] = snappedf(m["vis_media"] / n, 0.01)
	r["dist_media"] = snappedf(m["dist_media"] / n, 0.01)
	r["dist_min"] = snappedf(m["dist_min"], 0.01)
	r["pct_escondido"] = snappedf(100.0 * m["escondido"] / n, 0.1)
	r["pct_colada"] = snappedf(100.0 * m["colada"] / n, 0.1)
	r["pct_fora_da_arena"] = snappedf(100.0 * m["fora_da_arena"] / n, 0.1)
	print("METRICAS ", JSON.stringify(r))
	print("FIM_CENARIO")
	if Jogo.args.has("sair-apos-cenario"):
		get_tree().quit()
