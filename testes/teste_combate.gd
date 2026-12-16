extends Node
## Testes automáticos do combate (sem janela):
##   godot --headless --path . --fixed-fps 60 res://testes/teste_combate.tscn
## Saída: uma linha por teste e o resumo "RESULTADO: X/Y". Código de saída 1 se algo falhar.

var resultados := []
var partida: Partida


func _ready() -> void:
	_rodar.call_deferred()


func ok(nome: String, cond: bool, detalhe := "") -> void:
	resultados.append([nome, cond, detalhe])
	print(("  OK   " if cond else "  FALHA") + "  " + nome + ("  (" + detalhe + ")" if detalhe != "" else ""))


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func nova(k0: String, k1: String) -> Partida:
	if partida:
		partida.queue_free()
		await frames(1)
	partida = Partida.new()
	get_tree().root.add_child(partida)
	partida.iniciar({"modo": "teste", "kits": [k0, k1], "local_idx": 0, "bots": [false, false]})
	await frames(3)
	return partida


func por(l: Lutador, pos: Vector3, yaw: float) -> void:
	l.global_position = pos
	l.yaw = yaw
	l.rotation.y = yaw
	l.velocity = Vector3.ZERO
	l.entrada.mover = Vector2.ZERO
	l.entrada.yaw_camera = yaw
	l.entrada.yaw_mira = yaw


## Partida local com a HUD de toque de verdade (preencher → yaw_mira pela mira do centro).
func partida_com_hud(k0: String, k1: String) -> ControlesToque:
	if partida:
		partida.queue_free()
		await frames(1)
	partida = Partida.new()
	get_tree().root.add_child(partida)
	partida.iniciar({"modo": "local", "kits": [k0, k1], "local_idx": 0, "bots": [false, false]})
	await frames(3)
	var camada := CanvasLayer.new()
	partida.add_child(camada)
	var hud := ControlesToque.new()
	hud.partida = partida
	camada.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	partida.controles = hud
	return hud


## Espera até haver `n` projéteis do tipo (captura logo após o disparo, antes de baterem em algo).
func esperar_proj(tipo: String, n: int) -> Array:
	var vistos := {}
	for k in 90:
		for p in partida._proj:
			if p["tipo"] == tipo and not vistos.has(p["id"]):
				vistos[p["id"]] = {"vel": p.get("vel", Vector3.ZERO), "pos": p["pos"], "dir": p.get("dir", Vector3.ZERO), "tipo": tipo}
		if vistos.size() >= n:
			break
		await frames(1)
	return vistos.values()


func _yaw_de(v: Vector3) -> float:
	return atan2(-v.x, -v.z)


func _graus(a: float, b: float) -> float:
	return absf(rad_to_deg(angle_difference(a, b)))


## Anda de lado (joystick para a direita) com a câmera num ângulo, aperta a ação e devolve
## {mira, mov, l, hud}: o yaw da mira no disparo e o yaw do movimento.
func andar_de_lado_e_usar(hud: ControlesToque, l: Lutador, pos: Vector3, yaw_cam: float, acao: int, quadros_antes := 20) -> Dictionary:
	l.terminar_acao()
	por(l, pos, yaw_cam + 1.4)
	por(l.oponente, Vector3(-9.0, 0.05, -9.0), 0.0)   # longe e fora da linha da mira
	partida.cam_yaw = yaw_cam
	partida.cam_pitch = -10.0
	partida.cam.reiniciar()
	for i in 5:
		l.cd[i] = 0.0
	hud._joy_vetor = Vector2(1, 0)   # polegar para a direita: anda de lado
	await frames(quadros_antes)
	var mov := _yaw_de(Vector3(l.velocity.x, 0, l.velocity.z))
	var mira: float = partida.yaw_da_mira()
	hud._pendente |= 1 << acao
	await frames(2)
	return {"mira": mira, "mov": mov}


func teste_mira() -> void:
	var r: Dictionary
	# --- Arqueiro
	var hud := await partida_com_hud("arqueiro", "golem")
	var ar := partida.lutadores[0]
	await frames(10)
	var tela := partida.get_viewport().get_visible_rect().size
	var c_px := partida.camera.unproject_position(partida.ponto_da_mira())
	ok("mira: o ponto mirado fica exatamente no centro da tela", c_px.distance_to(tela * 0.5) < 2.0, "%.1f px do centro" % c_px.distance_to(tela * 0.5))
	r = await andar_de_lado_e_usar(hud, ar, Vector3(2.0, 0.05, 6.0), 0.7, 0)
	var fl: Array = await esperar_proj("flecha", 1)
	var yf := _yaw_de(fl[0]["vel"]) if fl.size() > 0 else 99.0
	ok("Arqueiro: tiro andando de lado segue a mira, não o movimento", fl.size() == 1 and _graus(yf, r["mira"]) < 2.0 and _graus(r["mov"], r["mira"]) > 45.0, "flecha %.1f° da mira; movimento a %.0f° dela" % [_graus(yf, r["mira"]), _graus(r["mov"], r["mira"])])
	# a flecha passa pelo ponto mirado (as linhas convergem no centro da tela)
	if fl.size() > 0:
		var alvo_m: Vector3 = partida.ponto_da_mira()
		var o: Vector3 = fl[0]["pos"]
		var dv: Vector3 = (fl[0]["vel"] as Vector3).normalized()
		var rel := Vector3(alvo_m.x - o.x, 0, alvo_m.z - o.z)
		var lat := (rel - Vector3(dv.x, 0, dv.z).normalized() * rel.dot(Vector3(dv.x, 0, dv.z).normalized())).length()
		ok("Arqueiro: a flecha passa pelo ponto sob a mira", lat < 0.35, "%.2f m de lado" % lat)
	await frames(60)
	r = await andar_de_lado_e_usar(hud, ar, Vector3(-3.0, 0.05, 1.0), -0.4, 1)
	var tri: Array = await esperar_proj("flecha", 3)
	var desv := 0.0
	for p in tri:
		desv = maxf(desv, _graus(_yaw_de(p["vel"]), r["mira"]))
	ok("Arqueiro: Disparo Triplo andando de lado sai na direção da mira", tri.size() >= 3 and desv <= ar.kit.h1.extra + 1.0, "%d flechas, desvio máx %.1f° (dispersão %.0f°)" % [tri.size(), desv, ar.kit.h1.extra])
	r = await andar_de_lado_e_usar(hud, ar, Vector3(2.0, 0.05, 6.0), 2.2, 2)
	await frames(4)
	ok("Arqueiro: golpe de adaga vira para a mira", ar.acao == "adaga" and _graus(ar.yaw, r["mira"]) < 3.0 and _graus(r["mov"], r["mira"]) > 45.0, "%.1f° da mira" % _graus(ar.yaw, r["mira"]))
	await frames(40)
	# Chuva: o círculo no chão é a área exata, e a chuva cai nele
	por(ar, Vector3(0, 0.05, 4.0), 0.0)
	partida.cam_yaw = 0.3
	partida.cam_pitch = -24.0
	ar.cd[4] = 0.0
	hud._joy_vetor = Vector2.ZERO
	await frames(10)
	hud.mirando_chuva = true
	await frames(6)
	var prev: Vector3 = partida._mira_preview.global_position
	var raio_prev: float = partida._mira_preview.scale.x
	hud.mirando_chuva = false
	hud._pendente |= 1 << 4
	await frames(2)
	await frames(ar.kit.h4.preparo * 60.0 + 4)
	var ch: Array = partida._proj.filter(func(p): return p["tipo"] == "chuva")
	var cc: Vector3 = ch[0]["pos"] if ch.size() > 0 else Vector3(99, 0, 99)
	ok("Arqueiro: Chuva cai exatamente no círculo mostrado antes de confirmar", ch.size() == 1 and Vector2(cc.x, cc.z).distance_to(Vector2(prev.x, prev.z)) < 0.05 and absf(raio_prev - float(ch[0]["raio"])) < 0.01, "centro a %.2f m, raio %.1f/%.1f" % [Vector2(cc.x, cc.z).distance_to(Vector2(prev.x, prev.z)), raio_prev, float(ch[0]["raio"]) if ch.size() > 0 else -1.0])
	# perto de um muro (câmera aproximada): mira continua no centro
	por(ar, Vector3(-3.0, 0.05, -Arena.APOTEMA + 1.6), 0.0)
	partida.cam_yaw = PI   # câmera do lado do muro: ela se aproxima
	partida.cam_pitch = -8.0
	partida.cam.reiniciar()
	await frames(40)
	c_px = partida.camera.unproject_position(partida.ponto_da_mira())
	ok("mira: alinhada ao centro com a câmera aproximada perto do muro", partida.cam.dist < 4.0 and c_px.distance_to(tela * 0.5) < 2.0 and _graus(partida.yaw_da_mira(), partida.cam_yaw) < 12.0, "câmera a %.1f m, %.1f px do centro" % [partida.cam.dist, c_px.distance_to(tela * 0.5)])
	# --- Pantera
	hud = await partida_com_hud("pantera", "golem")
	var pt := partida.lutadores[0]
	await frames(10)
	r = await andar_de_lado_e_usar(hud, pt, Vector3(0, 0.05, 6.0), 0.9, 1)
	var yaw_ativ: float = r["mira"]
	partida.cam_yaw = 2.5   # girar a câmera durante a investida não muda o rumo
	await frames(int(pt.kit.h1.preparo * 60.0) + 6)
	var vinv := _yaw_de(Vector3(pt.velocity.x, 0, pt.velocity.z))
	ok("Pantera: investida na direção horizontal da mira na ativação", pt.acao == "investida" and _graus(vinv, yaw_ativ) < 2.0 and _graus(r["mov"], yaw_ativ) > 45.0, "%.1f° da mira; movimento a %.0f°" % [_graus(vinv, yaw_ativ), _graus(r["mov"], yaw_ativ)])
	await frames(60)
	for i in [0, 2]:
		r = await andar_de_lado_e_usar(hud, pt, Vector3(0, 0.05, 6.0), -0.6 + i, i)
		ok("Pantera: %s andando de lado vira para a mira" % ["espada", "", "golpe com o cabo"][i], _graus(pt.yaw, r["mira"]) < 3.0 and _graus(r["mov"], r["mira"]) > 45.0, "%.1f° da mira" % _graus(pt.yaw, r["mira"]))
		await frames(50)
	r = await andar_de_lado_e_usar(hud, pt, Vector3(0, 0.05, 6.0), 1.2, 4)
	var mira_fim := partida.yaw_da_mira()
	await frames(int(pt.kit.h4.preparo * 60.0) + 2)
	ok("Pantera: golpe carregado sai na direção da mira", pt.acao == "ultimate" and _graus(pt.yaw, mira_fim) < 4.0, "%.1f° da mira" % _graus(pt.yaw, mira_fim))
	await frames(60)
	r = await andar_de_lado_e_usar(hud, pt, Vector3(0, 0.05, 6.0), 0.4, 3)
	var dir_esq: Vector3 = pt.dados.get("dir", Vector3.ZERO)
	ok("Pantera: esquiva lateral segue o comando de movimento", pt.acao == "esquiva" and _graus(_yaw_de(dir_esq), r["mov"]) < 20.0, "%.0f° do movimento" % _graus(_yaw_de(dir_esq), r["mov"]))
	await frames(40)
	# --- Golem
	hud = await partida_com_hud("golem", "pantera")
	var gl := partida.lutadores[0]
	await frames(10)
	r = await andar_de_lado_e_usar(hud, gl, Vector3(0, 0.05, 6.0), 0.8, 3)
	var on: Array = await esperar_proj("onda", 1)
	var yo := _yaw_de(on[0]["dir"]) if on.size() > 0 else 99.0
	ok("Golem: onda de água sai na direção da mira", on.size() == 1 and _graus(yo, r["mira"]) < 2.0 and _graus(r["mov"], r["mira"]) > 45.0, "%.1f° da mira" % _graus(yo, r["mira"]))
	await frames(70)
	r = await andar_de_lado_e_usar(hud, gl, Vector3(0, 0.05, 6.0), -0.9, 1)
	ok("Golem: agarrão vira para a mira", gl.acao == "terra" and _graus(gl.yaw, r["mira"]) < 3.0, "%.1f° da mira" % _graus(gl.yaw, r["mira"]))
	await frames(90)
	r = await andar_de_lado_e_usar(hud, gl, Vector3(0, 0.05, 6.0), 2.0, 4)
	var yb := _yaw_de(Vector3(gl.velocity.x, 0, gl.velocity.z))
	ok("Golem: Berserk começa na direção da mira", gl.acao == "fogo" and _graus(gl.yaw, r["mira"]) < 6.0, "%.1f° da mira" % _graus(gl.yaw, r["mira"]))
	hud._joy_vetor = Vector2(0, -1)   # polegar para a frente: o jogador conduz o avanço
	partida.cam_yaw = 2.0 + 1.2
	await frames(60)
	ok("Golem: no Berserk o jogador continua conduzindo a direção", _graus(gl.yaw, 2.0 + 1.2) < _graus(r["mira"], 2.0 + 1.2) - 20.0, "virou %.0f° em 1 s" % _graus(gl.yaw, r["mira"]))
	hud._joy_vetor = Vector2.ZERO
	partida.controles = null
	partida.queue_free()
	partida = null
	await frames(2)


func n_acoes(l: Lutador) -> int:
	var n := 0
	for v in (l.estatisticas["acoes"] as Dictionary).values():
		n += int(v)
	return n


func toque(i: int, pos: Vector2, apertado: bool) -> void:
	var t := InputEventScreenTouch.new()
	t.index = i
	t.position = pos
	t.pressed = apertado
	get_viewport().push_input(t, true)


func arrastar(i: int, pos: Vector2, rel: Vector2) -> void:
	var d := InputEventScreenDrag.new()
	d.index = i
	d.position = pos
	d.relative = rel
	get_viewport().push_input(d, true)


func olhar(de: Vector3, para: Vector3) -> float:
	var d := para - de
	return atan2(-d.x, -d.z)


func _dist_normal_teste() -> float:
	return CameraCombate.DIST_NORMAL


## Anda com o Arqueiro em `dir` (relativo ao mundo) por `quadros`, com a câmera em `yaw`
## (+ oscilação de `amp` rad, como o polegar arrastando). Mede, a cada quadro, o desvio entre a
## orientação da câmera e o toque, a distância, as inversões de sentido da distância, a câmera
## dentro do cenário e o personagem fora do quadro.
func trilha_camera(inicio: Vector3, dir: Vector3, yaw: float, amp: float, quadros: int, esquivar: bool) -> Dictionary:
	if partida:
		partida.queue_free()
		await frames(1)
	partida = Partida.new()
	get_tree().root.add_child(partida)
	partida.iniciar({"modo": "local", "kits": ["arqueiro", "golem"], "local_idx": 0, "bots": [false, false]})
	var ar := partida.lutadores[0]
	por(ar, inicio, yaw)
	por(partida.lutadores[1], Vector3(0, 0.05, 0), 0)
	partida.cam_yaw = yaw
	partida.cam_pitch = -8.0
	await frames(30)
	var esp := partida.get_world_3d().direct_space_state
	var esf := SphereShape3D.new()
	esf.radius = 0.15
	var r := {"desvio": 0.0, "dist_min": 99.0, "dist_max": 0.0, "inversoes": 0, "colada": 0, "fora": 0, "mira": 0.0}
	var d_ant := partida.cam.dist
	var sentido := 0
	for k in quadros + 150:
		var andando := k < quadros
		partida.cam_yaw = yaw + sin(k / 60.0 * 2.2) * amp
		var v := (dir if andando else Vector3.ZERO).rotated(Vector3.UP, -partida.cam_yaw)
		ar.entrada.mover = Vector2(v.x, -v.z)
		ar.entrada.yaw_camera = partida.cam_yaw
		ar.entrada.yaw_mira = partida.cam_yaw
		if esquivar and k == 10:
			ar.cd[3] = 0.0
			apertar(ar, 3)
		await frames(1)
		var cam := partida.camera
		var esperado := Basis(Vector3.UP, partida.cam_yaw) * Basis(Vector3.RIGHT, deg_to_rad(partida.cam_pitch))
		var bz := cam.global_transform.basis.z.normalized()
		r["desvio"] = maxf(r["desvio"], bz.angle_to(esperado.z))
		if OS.has_environment("DEBUG_CAM") and bz.angle_to(esperado.z) > 0.005:
			print("DESVIO k=%d %.4f" % [k, bz.angle_to(esperado.z)])
		var d := partida.cam.dist
		r["dist_min"] = minf(r["dist_min"], d)
		r["dist_max"] = maxf(r["dist_max"], d)
		var s := 0 if absf(d - d_ant) < 0.002 else (1 if d > d_ant else -1)
		if s != 0:
			if sentido != 0 and s != sentido:
				r["inversoes"] += 1
			sentido = s
		d_ant = d
		var qs := PhysicsShapeQueryParameters3D.new()
		qs.shape = esf
		qs.transform = Transform3D(Basis.IDENTITY, cam.global_position)
		qs.collision_mask = 1
		if not esp.intersect_shape(qs, 1).is_empty():
			r["colada"] += 1
		if not cam.is_position_in_frustum(ar.global_position + Vector3.UP * ar.kit.altura * 0.85):
			r["fora"] += 1
			if OS.has_environment("DEBUG_CAM"):
				print("FORA k=%d pos %s dist %.2f lim %.2f limcol %.2f ombro %.2f acao %s" % [k, ar.global_position.snapped(Vector3.ONE*0.1), partida.cam.dist, partida.cam._limite, partida.cam._limite_colisao, partida.cam._ombro, ar.acao])
		if amp == 0.0:
			# a linha do centro da tela, relativa ao personagem, não pode mudar com a distância
			var base: Vector3 = partida.cam._pivo_alvo()
			var rel := cam.global_position - base
			var fora_do_eixo := rel - esperado.z * rel.dot(esperado.z)
			r["mira"] = maxf(r["mira"], absf(fora_do_eixo.length() - CameraCombate.OMBRO))
	r["dist_final"] = partida.cam.dist
	return r


func apertar(l: Lutador, bit: int) -> void:
	l.entrada.pressionado |= 1 << bit


## Coloca A e B frente a frente a uma distância (entre centros), no eixo X, longe das coberturas.
func duelo(dist: float) -> Array:
	var a := partida.lutadores[0]
	var b := partida.lutadores[1]
	por(a, Vector3(-dist * 0.5, 0.05, 0), -PI * 0.5)
	por(b, Vector3(dist * 0.5, 0.05, 0), PI * 0.5)
	return [a, b]


func _rodar() -> void:
	if OS.has_environment("SO_KABUTO"):
		await teste_kabuto()
		get_tree().quit()
		return
	if OS.has_environment("SO_BAL"):   # balanceamento: várias partidas bot x bot de um personagem
		await balanco(OS.get_environment("SO_BAL"), int(OS.get_environment("N_BAL")) if OS.has_environment("N_BAL") else 6)
		get_tree().quit()
		return
	if OS.has_environment("SO_PC"):   # atalho para depurar só o PC
		await teste_pc(OS.get_environment("SO_PC"))
		get_tree().quit()
		return
	if OS.has_environment("SO_MIRA"):   # atalho para depurar só a mira
		await teste_mira()
		get_tree().quit()
		return
	print("== Seleção e início ==")
	var carregados := Jogo.kits.size() == Jogo.ELENCO_JOGAVEL.size()
	for id in Jogo.ELENCO_JOGAVEL:
		carregados = carregados and Jogo.kit(id) != null
	ok("os %d kits locais carregados" % Jogo.ELENCO_JOGAVEL.size(), carregados)
	var combos := 0
	var elenco_local: Array = Jogo.ELENCO_JOGAVEL
	for a in elenco_local:
		for b in elenco_local:
			await nova(a, b)
			await frames(10)
			if partida.lutadores.size() == 2 and partida.lutadores[0].kit.id == a and partida.lutadores[1].kit.id == b and not partida.acabou:
				combos += 1
	var n_comb := elenco_local.size() * elenco_local.size()
	ok("as %d combinações iniciam a partida" % n_comb, combos == n_comb, "%d/%d" % [combos, n_comb])

	print("== Colisões ==")
	await nova("pantera", "golem")
	var p := partida.lutadores[0]
	var c0: Vector3 = Arena.COBERTURAS[0]
	por(p, Vector3(c0.x - 3.0, 0.05, c0.z), -PI * 0.5)
	p.entrada.mover = Vector2(0, 1)
	await frames(120)
	ok("cobertura bloqueia o corpo", p.global_position.x < c0.x - Arena.TAM_COBERTURA.x * 0.5 - p.kit.raio + 0.15, "x=%.2f" % p.global_position.x)
	por(p, Vector3(-8, 0.05, 0), -PI * 0.5)
	p.entrada.mover = Vector2(0, -1)   # para trás = rumo à entrada oeste
	await frames(240)
	ok("entrada/muro seguram o lutador na arena", absf(p.global_position.x) < Arena.APOTEMA + 0.5, "x=%.2f" % p.global_position.x)
	por(p, Vector3(0, 0.05, -6), PI)
	p.entrada.mover = Vector2(0, 1)
	await frames(200)
	ok("muro norte segura o lutador", p.global_position.z > -Arena.APOTEMA, "z=%.2f" % p.global_position.z)
	var g := partida.lutadores[1]
	duelo(3.0)
	p.entrada.mover = Vector2(0, 1)
	await frames(90)
	ok("lutadores não se atravessam", p.global_position.x < g.global_position.x, "p=%.2f g=%.2f" % [p.global_position.x, g.global_position.x])
	ok("chão: ninguém cai", p.global_position.y > -0.5 and g.global_position.y > -0.5)

	print("== Pantera ==")
	await nova("pantera", "golem")
	var lg := duelo(2.6)
	p = lg[0]; g = lg[1]
	var v0 := g.vida
	apertar(p, 0)
	await frames(40)
	ok("espada acerta de perto", g.vida < v0, "%.0f → %.0f" % [v0, g.vida])
	ok("espada não gasta mais que o dano", is_equal_approx(v0 - g.vida, p.kit.basico.dano))
	await frames(30)
	# investida errada: alvo fora do caminho
	por(p, Vector3(-10, 0.05, 3.0), -PI * 0.5)
	por(g, Vector3(5, 0.05, -4.5), PI * 0.5)
	v0 = g.vida
	var x0 := p.global_position.x
	apertar(p, 1)
	var viu_recup := false
	var t_recup := 0
	for i in 150:
		await frames(1)
		if p.fase == "recuperando":
			viu_recup = true
			t_recup += 1
	ok("investida percorre distância longa", p.global_position.x - x0 > 7.0, "%.1f m" % (p.global_position.x - x0))
	ok("investida errada deixa a Pantera exposta", viu_recup and t_recup >= int(p.kit.h1.recuperacao * 60) - 3, "%d frames recuperando" % t_recup)
	ok("investida errada não causa dano", g.vida == v0)
	# investida certeira
	lg = duelo(7.0)
	p = lg[0]; g = lg[1]
	p.cd[1] = 0
	v0 = g.vida
	var gx := g.global_position.x
	apertar(p, 1)
	await frames(60)
	ok("investida acerta e empurra", g.vida < v0 and g.global_position.x > gx, "dano %.0f, empurrão %.2f" % [v0 - g.vida, g.global_position.x - gx])
	await frames(60)
	# cabo preciso
	lg = duelo(p.kit.raio + g.kit.raio + 0.6)
	p = lg[0]; g = lg[1]
	v0 = g.vida
	apertar(p, 2)
	await frames(12)
	ok("golpe com o cabo preciso atordoa", g.atordoado_t > 0.5 and g.vida < v0, "atordoado %.2fs" % g.atordoado_t)
	await frames(80)
	# cabo impreciso: alvo fora do centro (ângulo > precisão, < abertura)
	lg = duelo(p.kit.raio + g.kit.raio + 0.6)
	p = lg[0]; g = lg[1]
	p.cd[2] = 0
	por(p, p.global_position, -PI * 0.5 + deg_to_rad(32))
	g.atordoado_t = 0
	v0 = g.vida
	apertar(p, 2)
	await frames(12)
	ok("cabo fora do ponto válido não atordoa", g.atordoado_t <= 0.3 and g.vida < v0, "dano %.0f, atord %.2f" % [v0 - g.vida, g.atordoado_t])
	await frames(30)
	# esquiva lateral
	lg = duelo(6.0)
	p = lg[0]
	var pos0 := p.global_position
	var yaw0 := p.yaw
	p.entrada.mover = Vector2(1, 0)
	apertar(p, 3)
	var yaw_durante := yaw0
	for i in 20:
		await frames(1)
		if p.acao == "esquiva":
			yaw_durante = p.yaw
	p.entrada.mover = Vector2.ZERO
	await frames(10)
	var desl := p.global_position - pos0
	ok("esquiva média é lateral", absf(desl.dot(Vector3(0, 0, 1))) > 2.8 and absf(desl.x) < 0.8, "desloc %s" % str(desl.snapped(Vector3.ONE * 0.1)))
	ok("esquiva mantém a postura voltada ao combate", absf(angle_difference(yaw_durante, yaw0)) < 0.05)
	# ultimate com preparação visível
	lg = duelo(2.8)
	p = lg[0]; g = lg[1]
	v0 = g.vida
	apertar(p, 4)
	await frames(30)
	var carga_meio := p.carga()
	var vida_meio := g.vida
	await frames(40)
	ok("ultimate tem preparação (sem dano antes)", carga_meio > 0.3 and carga_meio < 1.0 and vida_meio == v0, "carga %.2f" % carga_meio)
	ok("ultimate causa dano alto", v0 - g.vida >= p.kit.h4.dano - 0.01, "dano %.0f" % (v0 - g.vida))

	# cobertura entre os dois: golpe corpo a corpo não atravessa
	var cc := Arena.COBERTURAS[0] as Vector3
	await nova("pantera", "arqueiro")
	p = partida.lutadores[0]
	var arq := partida.lutadores[1]
	por(p, Vector3(cc.x, 0.05, cc.z - Arena.TAM_COBERTURA.z * 0.5 - 0.5), PI)
	por(arq, Vector3(cc.x, 0.05, cc.z + Arena.TAM_COBERTURA.z * 0.5 + 0.42), 0)
	v0 = arq.vida
	apertar(p, 4)
	await frames(80)
	ok("cobertura bloqueia golpe corpo a corpo (ultimate a 3 m)", arq.vida == v0, "dist %.2f m" % p.global_position.distance_to(arq.global_position))

	print("== Golem ==")
	await nova("golem", "pantera")
	lg = duelo(0.85 + 0.45 + 1.0)
	g = lg[0]; p = lg[1]
	v0 = p.vida
	apertar(g, 1)
	var max_y := 0.0
	var agarrou := false
	for i in 60:
		await frames(1)
		max_y = maxf(max_y, p.global_position.y)
		agarrou = agarrou or p.agarrado_por == g
	ok("Terra agarra e ergue o alvo", agarrou and max_y > 1.5, "altura máx %.2f" % max_y)
	ok("Terra bate no chão: dano + atordoamento", p.vida < v0 and p.atordoado_t > 0.0, "dano %.0f" % (v0 - p.vida))
	await frames(60)
	ok("alvo solto depois da batida", p.agarrado_por == null and p.global_position.y < 0.5)
	# Terra errando
	lg = duelo(6.0)
	g = lg[0]
	g.cd[1] = 0
	apertar(g, 1)
	var recolhe := 0
	for i in 90:
		await frames(1)
		if g.fase == "recolher":
			recolhe += 1
	ok("Terra errada: precisa recolher o braço", recolhe >= int(g.kit.h1.recuperacao * 60) - 3, "%d frames" % recolhe)
	# Ar
	lg = duelo(0.85 + 0.45 + 1.5)
	g = lg[0]; p = lg[1]
	v0 = p.vida
	apertar(g, 2)
	await frames(90)
	var dano_ar := v0 - p.vida
	ok("Ar causa dano em área ao redor", dano_ar >= g.kit.h2.dano * 2, "dano %.0f" % dano_ar)
	lg = duelo(8.0)
	g = lg[0]; p = lg[1]
	g.cd[2] = 0
	v0 = p.vida
	apertar(g, 2)
	await frames(90)
	ok("Ar não acerta quem está longe", p.vida == v0)
	# Água
	lg = duelo(8.0)
	g = lg[0]; p = lg[1]
	v0 = p.vida
	var gpos := g.global_position
	g.entrada.mover = Vector2(0, 1)   # tenta andar: deve ficar no lugar
	apertar(g, 3)
	await frames(30)
	ok("Golem fica no lugar ao lançar a Água", g.global_position.distance_to(gpos) < 0.3)
	g.entrada.mover = Vector2.ZERO
	await frames(60)
	ok("onda acerta e desacelera", p.vida < v0 and p.lento_t > 0.0, "lento %.1fs" % p.lento_t)
	var pp := p.global_position
	p.entrada.yaw_camera = 0.0
	p.entrada.mover = Vector2(0, 1)
	await frames(30)
	var vel_lenta := (p.global_position - pp).length() / 0.5
	p.lento_t = 0.0
	pp = p.global_position
	await frames(30)
	var vel_normal := (p.global_position - pp).length() / 0.5
	p.entrada.mover = Vector2.ZERO
	ok("lentidão reduz a fuga", vel_lenta < vel_normal * 0.75, "%.1f vs %.1f m/s" % [vel_lenta, vel_normal])
	# Água bloqueada pela cobertura
	var c := Arena.COBERTURAS[0] as Vector3
	por(g, Vector3(c.x, 0.05, c.z - 5.0), PI)   # olhando +Z, cobertura no meio
	por(p, Vector3(c.x, 0.05, c.z + 3.0), 0)
	g.cd[3] = 0
	g.entrada.yaw_camera = PI
	v0 = p.vida
	apertar(g, 3)
	await frames(120)
	ok("cobertura bloqueia a onda", p.vida == v0)
	# Fogo / Berserk
	lg = duelo(9.0)
	g = lg[0]; p = lg[1]
	por(p, Vector3(4.0, 0.05, 0), PI * 0.5)
	v0 = p.vida
	var x_ini := g.global_position.x
	apertar(g, 4)
	await frames(60)
	ok("Berserk avança sozinho", g.global_position.x - x_ini > 5.0, "%.1f m em 1 s" % (g.global_position.x - x_ini))
	ok("Berserk causa dano no caminho", p.vida < v0, "dano %.0f" % (v0 - p.vida))
	var yaw_antes := g.yaw
	g.entrada.yaw_camera = -PI * 0.5
	g.entrada.mover = Vector2(-1, 0)   # pede para virar à esquerda
	await frames(30)
	ok("jogador controla só a direção do Berserk", absf(angle_difference(g.yaw, yaw_antes)) > 0.5 and g.acao == "fogo", "virou %.0f°" % rad_to_deg(absf(angle_difference(g.yaw, yaw_antes))))
	g.entrada.mover = Vector2.ZERO
	await frames(200)
	ok("Berserk termina sozinho", g.acao == "")
	# centro comporta investida e berserk
	ok("centro comporta a investida (9 m) e o Berserk", _faixa_livre(), "faixa central de %.1f m sem obstáculo" % (2 * (Arena.COBERTURAS[1].x - Arena.TAM_COBERTURA.x * 0.5)))
	# Fortificação
	await nova("golem", "pantera")
	lg = duelo(0.85 + 0.45 + 1.0)
	g = lg[0]; p = lg[1]
	apertar(g, Lutador.BIT_FORTIFICAR + 0)   # fortificar Terra
	await frames(3)
	ok("fortificar ativa o elemento sem usar a habilidade", g.elemento == 1 and g.cd[1] == 0.0 and g.acao == "")
	v0 = p.vida
	apertar(g, 1)
	await frames(60)
	ok("Terra fortificada dá mais dano", is_equal_approx(v0 - p.vida, g.kit.h1.dano * g.kit.mult_fortificado), "dano %.1f" % (v0 - p.vida))
	await frames(80)
	lg = duelo(0.85 + 0.45 + 1.5)
	g = lg[0]; p = lg[1]
	p.atordoado_t = 0
	v0 = p.vida
	apertar(g, 2)   # Ar com Terra ativa
	await frames(90)
	ok("outras habilidades ficam com dano menor", absf((v0 - p.vida) - g.kit.h2.dano * g.kit.mult_enfraquecido * round((v0 - p.vida) / (g.kit.h2.dano * g.kit.mult_enfraquecido))) < 0.01 and v0 - p.vida > 0, "dano %.2f" % (v0 - p.vida))
	ok("sinal ao adversário: elemento visível no estado", g.estado()[8] == 1)

	print("== Arqueiro ==")
	await nova("arqueiro", "pantera")
	lg = duelo(10.0)
	var a := lg[0] as Lutador
	p = lg[1]
	v0 = p.vida
	apertar(a, 0)
	await frames(int(a.kit.basico.preparo * 60) - 4)
	var antes_soltar := p.vida
	await frames(40)
	ok("tiro básico tem preparo antes de soltar", antes_soltar == v0)
	ok("flecha precisa acerta a 10 m", is_equal_approx(v0 - p.vida, a.kit.basico.dano), "dano %.0f" % (v0 - p.vida))
	ok("preparo do tiro > preparo do Disparo Triplo", a.kit.basico.preparo > a.kit.h1.preparo)
	# cobertura bloqueia flechas
	c = Arena.COBERTURAS[1]
	por(a, Vector3(c.x, 0.05, c.z - 6.0), PI)
	por(p, Vector3(c.x, 0.05, c.z + 2.5), 0)
	a.cd[0] = 0
	a.entrada.yaw_camera = PI
	v0 = p.vida
	apertar(a, 0)
	await frames(80)
	ok("cobertura bloqueia flechas", p.vida == v0)
	# triplo
	lg = duelo(6.0)
	a = lg[0]; p = lg[1]
	a.estatisticas["acertos"] = {}
	v0 = p.vida
	apertar(a, 1)
	await frames(60)
	var n_hits := int(a.estatisticas["acertos"].get("flecha", 0))
	ok("Disparo Triplo: cada flecha acerta separadamente", n_hits >= 2 and absf((v0 - p.vida) - n_hits * a.kit.h1.dano) < 0.01, "%d acertos" % n_hits)
	# adaga
	lg = duelo(a.kit.raio + p.kit.raio + 0.8)
	a = lg[0]; p = lg[1]
	v0 = p.vida
	apertar(a, 2)
	await frames(20)
	ok("adaga: corte rápido corpo a corpo", is_equal_approx(v0 - p.vida, a.kit.h2.dano))
	# esquiva longa
	lg = duelo(10.0)
	a = lg[0]
	pos0 = a.global_position
	a.entrada.yaw_camera = -PI * 0.5
	a.entrada.mover = Vector2(0, -1)   # para trás
	apertar(a, 3)
	var bonus_no_ar := false
	for i in 20:
		await frames(1)
		if a.no_ar and a.bonus_t > 0.0:
			bonus_no_ar = true
	await frames(30)
	a.entrada.mover = Vector2.ZERO
	ok("esquiva longa vai na direção escolhida", (pos0 - a.global_position).x > 5.0, "%.1f m" % (pos0 - a.global_position).x)
	ok("bônus de velocidade começa ao pousar", not bonus_no_ar and a.bonus_t > 0.0, "bônus %.1fs" % a.bonus_t)
	# chuva
	lg = duelo(10.0)
	a = lg[0]; p = lg[1]
	v0 = p.vida
	a.entrada.mira = p.global_position
	apertar(a, 4)
	await frames(int((a.kit.h4.preparo + a.kit.h4.extra) * 60) - 5)
	var tem_area := false
	for q in partida._proj:
		if q["tipo"] == "chuva":
			tem_area = true
	ok("Chuva: círculo de aviso aparece antes do dano", tem_area and p.vida == v0)
	ok("Arqueiro finca os pés na Chuva", a.velocity.length() < 0.5)
	await frames(100)
	ok("Chuva causa dano na área", v0 - p.vida >= a.kit.h4.dano * 3, "dano %.0f" % (v0 - p.vida))
	lg = duelo(10.0)
	a = lg[0]; p = lg[1]
	a.cd[4] = 0
	v0 = p.vida
	a.entrada.mira = p.global_position + Vector3(0, 0, 6.0)
	apertar(a, 4)
	await frames(180)
	ok("Chuva não acerta fora do círculo", p.vida == v0)

	print("== Kabuto ==")
	await teste_kabuto()

	print("== Cena 3D (checagens da skill godot-3d-essentials) ==")
	if partida:
		partida.queue_free()
		await frames(1)
	partida = Partida.new()
	get_tree().root.add_child(partida)
	partida.iniciar({"modo": "local", "kits": ["pantera", "golem"], "local_idx": 0, "bots": [true, true]})
	await frames(5)
	var cam := get_viewport().get_camera_3d()
	ok("uma câmera atual, a da partida", cam != null and cam == partida.camera)
	var sois := partida.find_children("*", "DirectionalLight3D", true, false)
	ok("sol na própria cena, com sombra", sois.size() == 1 and (sois[0] as DirectionalLight3D).shadow_enabled)
	var envs := partida.find_children("*", "WorldEnvironment", true, false)
	var env: Environment = envs[0].environment if envs.size() > 0 else null
	ok("um WorldEnvironment com céu e tonemapper AgX", envs.size() == 1 and env.background_mode == Environment.BG_SKY and env.sky != null and env.sky.sky_material != null and env.tonemap_mode == Environment.TONE_MAPPER_AGX)
	ok("luz ambiente ligada", env.ambient_light_source != Environment.AMBIENT_SOURCE_DISABLED and env.ambient_light_energy > 0.0)
	var malhas := partida.find_children("*", "MeshInstance3D", true, false)
	var fora := 0
	var sem_malha := 0
	for m in malhas:
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			sem_malha += 1
		if (mi.layers & cam.cull_mask) == 0 or cam.global_position.distance_to(mi.global_position) > cam.far:
			fora += 1
	ok("todas as malhas visíveis pela câmera (layers/cull_mask/far)", fora == 0 and sem_malha == 0, "%d malhas" % malhas.size())
	var fr := Engine.get_frames_per_second()
	partida.queue_free()
	partida = null
	await frames(2)

	print("== Câmera de combate ==")
	for caso in [["muro norte, câmera do lado de fora", Vector3(-3, 0.05, -Arena.APOTEMA + 1.2), PI],
			["canto com pilar, câmera apontada para o canto", Vector3(-Arena.APOTEMA, 0, -Arena.APOTEMA * 0.4142) + Vector3(0.924, 0, 0.383) * 1.7, atan2(-0.924, -0.383)],
			["coluna da entrada, câmera do lado de fora", Vector3(-Arena.APOTEMA + 1.25, 0.05, 3.6), -PI * 0.5]]:
		if partida:
			partida.queue_free()
			await frames(1)
		partida = Partida.new()
		get_tree().root.add_child(partida)
		partida.iniciar({"modo": "local", "kits": ["arqueiro", "golem"], "local_idx": 0, "bots": [false, false]})
		var ar := partida.lutadores[0]
		por(ar, Vector3(caso[1].x, 0.05, caso[1].z), caso[2])
		por(partida.lutadores[1], Vector3(0, 0.05, 0), 0)
		partida.cam_yaw = caso[2]
		partida.cam_pitch = -8.0
		await frames(90)
		var c3 := partida.camera.global_position
		var esp := partida.get_world_3d().direct_space_state
		var esf := SphereShape3D.new()
		esf.radius = 0.15
		var qs := PhysicsShapeQueryParameters3D.new()
		qs.shape = esf
		qs.transform = Transform3D(Basis.IDENTITY, c3)
		qs.collision_mask = 1
		var dentro := not esp.intersect_shape(qs, 1).is_empty()
		# cabeça e ombros no quadro (rente a cantos a câmera chega perto e o ângulo não muda,
		# então as pernas podem ficar abaixo do quadro)
		var no_quadro := partida.camera.is_position_in_frustum(ar.global_position + Vector3.UP * ar.kit.altura * 0.85)
		ok("câmera mostra o Arqueiro: " + caso[0], partida.cam.vis_atual >= 0.66 and no_quadro and not dentro,
			"visível %.0f%%, dist %.1f, alt %.1f" % [partida.cam.vis_atual * 100, partida.cam.dist, partida.cam.alt])
		ok("mira continua alinhada ao toque: " + caso[0], absf(angle_difference(atan2(-(-partida.camera.global_transform.basis.z).x, -(-partida.camera.global_transform.basis.z).z), partida.cam_yaw)) < 0.02)
	# trajetos: obstrução entra e sai; o ângulo tem que ser exatamente o do toque
	var cob := Arena.COBERTURAS[3] as Vector3      # (5.8, 5.4): bloco alto entre câmera e personagem
	var r1 := await trilha_camera(Vector3(cob.x - 3.0, 0.05, cob.z - 3.4), Vector3(0, 0, 1), PI * 0.5, 0.0, 75, false)
	ok("andar de lado atrás do pilar sem tocar: ângulo igual ao do toque", r1["desvio"] < 0.005, "desvio máx %.4f rad" % r1["desvio"])
	ok("andar de lado atrás do pilar: só a distância muda (encurta e volta)", r1["dist_min"] < 4.0 and r1["dist_final"] > _dist_normal_teste() - 0.1, "dist mín %.2f, final %.2f" % [r1["dist_min"], r1["dist_final"]])
	ok("andar de lado atrás do pilar: sem vai-e-vem nem câmera dentro do cenário", r1["inversoes"] <= 1 and r1["colada"] == 0 and r1["fora"] == 0, "inversões %d, colada %d, fora do quadro %d" % [r1["inversoes"], r1["colada"], r1["fora"]])
	ok("andar de lado atrás do pilar: centro da tela fixo (mira parada)", r1["mira"] < 0.05, "centro andou %.3f m além do personagem" % r1["mira"])
	var r2 := await trilha_camera(Vector3(cob.x - 3.0, 0.05, cob.z - 3.4), Vector3(0, 0, 1), PI * 0.5, 0.5, 75, false)
	ok("andar atrás do pilar girando a câmera: ângulo segue só o toque", r2["desvio"] < 0.005 and r2["colada"] == 0, "desvio %.4f rad, colada %d" % [r2["desvio"], r2["colada"]])
	var r3 := await trilha_camera(Vector3(-4.6, 0.05, -Arena.APOTEMA + 2.0), Vector3(1, 0, 0), PI, 0.3, 45, true)
	ok("esquiva rente ao muro: ângulo do toque e câmera fora do cenário", r3["desvio"] < 0.005 and r3["colada"] == 0 and r3["fora"] == 0, "desvio %.4f rad, colada %d, fora %d, dist %.1f–%.1f" % [r3["desvio"], r3["colada"], r3["fora"], r3["dist_min"], r3["dist_max"]])
	# cobertura bloqueia flecha mesmo com a câmera se reposicionando
	var cb := Arena.COBERTURAS[1] as Vector3
	var ar2 := partida.lutadores[0]
	var gb := partida.lutadores[1]
	por(ar2, Vector3(cb.x, 0.05, cb.z - 4.0), PI)
	por(gb, Vector3(cb.x, 0.05, cb.z + 2.4), 0)
	partida.cam_yaw = PI
	await frames(30)
	var vg := gb.vida
	ar2.entrada.yaw_camera = PI
	apertar(ar2, 0)
	await frames(80)
	ok("cobertura bloqueia flecha (mira pelo toque, não pela posição da câmera)", gb.vida == vg, "dist câmera %.1f" % partida.cam.dist)
	# derrota: enquadramento limpo da arena antes do menu
	gb.global_position = ar2.global_position + Vector3(0, 0, 1.6)
	ar2.receber_dano(999, gb)
	await frames(100)
	var cam_fim := partida.camera.global_position
	var tela_v := partida.camera.unproject_position(gb.global_position + Vector3.UP * 1.0)
	var larg := partida.get_viewport().get_visible_rect().size.x
	ok("derrota: câmera enquadra o vencedor à direita do painel", partida.cam.fim and partida.camera.is_position_in_frustum(gb.global_position + Vector3.UP) and tela_v.x > larg * 0.55 and tela_v.x < larg * 0.95, "vencedor em x=%.0f%% da tela" % (tela_v.x / larg * 100.0))
	partida.queue_free()
	partida = null
	await frames(2)

	print("== Fim de partida e revanche ==")
	await nova("pantera", "arqueiro")
	lg = duelo(2.4)
	p = lg[0]; a = lg[1]
	var fim := [-1]
	partida.terminou.connect(func(v): fim[0] = v)
	a.vida = 5
	apertar(p, 0)
	await frames(30)
	ok("vida zerada encerra a partida", partida.acabou and a.morto and partida.vencedor == 0)
	await frames(100)
	ok("vencedor identificado (sinal terminou)", fim[0] == 0)
	partida.reiniciar()
	await frames(5)
	ok("revanche reinicia vida, posições e recargas", not partida.acabou and a.vida == a.kit.vida and p.vida == p.kit.vida and p.cd[0] == 0.0 and not a.morto)

	print("== Mira fixa no centro da tela ==")
	await teste_mira()

	print("== HUD de toque e tela de resultado ==")
	await nova("arqueiro", "golem")
	partida.modo = "local"
	var camada := CanvasLayer.new()
	partida.add_child(camada)
	var hud := ControlesToque.new()
	hud.partida = partida
	camada.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	partida.controles = hud
	lg = duelo(9.0)
	var eu_h: Lutador = lg[0]
	await frames(30)
	var hb0: Array = hud.botao_layout(0)
	var hb4: Array = hud.botao_layout(4)
	var tam_h := hud.size
	ok("HUD: ações ficam dentro da tela, à direita", hb0.size() == 2 and hb4.size() == 2 and (hb0[0] as Vector2).x + hb0[1] < tam_h.x and (hb4[0] as Vector2).x + hb4[1] < tam_h.x and (hb0[0] as Vector2).x > tam_h.x * 0.6, "tela %s" % tam_h)
	# joystick + câmera ao mesmo tempo
	var yaw_h := partida.cam_yaw
	var pos_h := eu_h.global_position
	toque(0, Vector2(tam_h.x * 0.14, tam_h.y * 0.78), true)
	toque(1, Vector2(tam_h.x * 0.55, tam_h.y * 0.45), true)
	for k in 30:
		arrastar(0, Vector2(tam_h.x * 0.14, tam_h.y * 0.78 - 80.0), Vector2(0, -3))
		# `relative` propositalmente errado (como chega no navegador com dois dedos): a HUD mede por dedo
		arrastar(1, Vector2(tam_h.x * 0.55 + k * 6.0, tam_h.y * 0.45), Vector2(400, 0))
		await frames(1)
	ok("toque simultâneo: anda e gira a câmera juntos", eu_h.global_position.distance_to(pos_h) > 0.8 and absf(angle_difference(partida.cam_yaw, yaw_h)) > 0.4 and absf(angle_difference(partida.cam_yaw, yaw_h)) < 1.0, "andou %.1f m, câmera %.2f rad" % [eu_h.global_position.distance_to(pos_h), angle_difference(partida.cam_yaw, yaw_h)])
	toque(0, Vector2.ZERO, false)
	toque(1, Vector2.ZERO, false)
	await frames(5)
	# gesto de câmera que passa por cima do botão de ataque continua sendo câmera
	var acoes0 := n_acoes(eu_h)
	var cb0: Vector2 = hb0[0]
	toque(2, cb0 + Vector2(-260, -40), true)
	for k in 14:
		arrastar(2, cb0 + Vector2(-260 + k * 20, -40 + k * 3), Vector2(20, 3))
		await frames(1)
	toque(2, cb0, false)
	await frames(20)
	ok("gesto de câmera sobre os botões não ataca", n_acoes(eu_h) == acoes0 and eu_h.cd[0] == 0.0)
	# habilidade junto à borda direita
	toque(3, cb0 + Vector2(hb0[1] * 0.6, 0), true)
	await frames(2)
	toque(3, Vector2.ZERO, false)
	await frames(20)
	ok("toque no ataque básico perto da borda direita dispara", n_acoes(eu_h) > acoes0)
	# fim de partida: HUD some, controles desligados
	partida.lutadores[1].receber_dano(9999, eu_h)
	await frames(10)
	ok("fim de partida esconde a HUD", partida.acabou and not hud.visible)
	var acoes1 := n_acoes(eu_h)
	var cd_ant: float = eu_h.cd[1]
	toque(4, cb0, true)
	await frames(2)
	toque(4, Vector2.ZERO, false)
	var hb1: Array = hud.botao_layout(1)
	toque(5, hb1[0], true)
	await frames(2)
	toque(5, Vector2.ZERO, false)
	await frames(10)
	ok("toque na tela de resultado não dispara golpes", n_acoes(eu_h) == acoes1 and eu_h.cd[1] == cd_ant)
	partida.reiniciar()
	await frames(3)
	ok("revanche: HUD volta visível com recargas zeradas", hud.visible and not partida.acabou and eu_h.cd[0] == 0.0 and eu_h.cd[1] == 0.0 and eu_h.vida == eu_h.kit.vida)
	await frames(30)
	var acoes2 := n_acoes(eu_h)
	toque(6, (hud.botao_layout(0) as Array)[0], true)
	await frames(2)
	toque(6, Vector2.ZERO, false)
	await frames(20)
	ok("revanche: controles respondem de novo", n_acoes(eu_h) > acoes2)
	partida.controles = null
	partida.queue_free()
	partida = null
	await frames(2)

	print("== Teclado e mouse (PC) ==")
	for k in Jogo.ORDEM:
		await teste_pc(k)
	await teste_toque_ignora_teclado()

	print("== Partidas completas bot x bot ==")
	var completas := 0
	var lista := []
	var pares := []
	for k0 in Jogo.ORDEM:
		for k1 in Jogo.ORDEM:
			pares.append([k0, k1])
	for k1 in Jogo.ORDEM + ["tanuki"]:   # o bot também joga de Tanuki
		pares.append(["tanuki", k1])
	for par in pares:
		var k0: String = par[0]
		var k1: String = par[1]
		if true:
			await nova(k0, k1)
			for i in 2:
				var bot := Bot.new()
				bot.configurar(partida.lutadores[i], 0.8)
				partida.bots[i] = bot
			var t := 0
			while not partida.acabou and t < 60 * 150:
				await frames(1)
				t += 1
			if partida.acabou:
				completas += 1
			lista.append("%s x %s: %s em %.0fs" % [k0, k1, ("venceu " + partida.lutadores[partida.vencedor].kit.id) if partida.acabou else "sem fim", t / 60.0])
	for s in lista:
		print("     " + s)
	ok("partidas bot x bot terminam com vencedor", completas >= lista.size() - 1, "%d/%d" % [completas, lista.size()])

	var total := resultados.size()
	var passou := resultados.filter(func(r): return r[1]).size()
	print("RESULTADO: %d/%d" % [passou, total])
	var f := FileAccess.open("user://teste_combate.txt", FileAccess.WRITE)
	for r in resultados:
		f.store_line(("OK    " if r[1] else "FALHA ") + r[0] + "  " + r[2])
	f.store_line("RESULTADO: %d/%d" % [passou, total])
	for s in lista:
		f.store_line(s)
	f.close()
	get_tree().quit(0 if passou == total else 1)


# ------------------------------------------------------------------ PC (teclado e mouse)

func tecla(fisica: Key, apertada: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = fisica
	e.pressed = apertada
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func botao_mouse(b: MouseButton, apertado: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = b
	e.pressed = apertado
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func mover_mouse(rel: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.relative = rel
	e.screen_relative = rel
	Input.parse_input_event(e)
	Input.flush_buffered_events()


## Aperta e solta uma tecla (ou botão do mouse) e espera o golpe sair.
func usar(t: Variant, q := 4) -> void:
	if t is int and t < 10:
		botao_mouse(t, true)
		await frames(2)
		botao_mouse(t, false)
	else:
		tecla(t, true)
		await frames(2)
		tecla(t, false)
	await frames(q)


func zerar_recargas(l: Lutador) -> void:
	for i in l.cd.size():
		l.cd[i] = 0.0
	l.cd_fortificar = 0.0


func andar_com(teclas: Array, quadros: int, l: Lutador) -> Vector3:
	var p0 := l.global_position
	for t in teclas:
		tecla(t, true)
	await frames(quadros)
	for t in teclas:
		tecla(t, false)
	await frames(2)
	return l.global_position - p0


func teste_pc(k: String) -> void:
	Jogo.assistencia_mira = false   # aqui se mede que o golpe segue a câmera (a assistência tem teste próprio)
	if partida:
		partida.queue_free()
		await frames(1)
	partida = Partida.new()
	get_tree().root.add_child(partida)
	# modo local: com câmera de verdade (a mira sai do centro dela)
	partida.iniciar({"modo": "local", "kits": [k, "golem" if k != "golem" else "pantera"], "local_idx": 0, "bots": [false, false]})
	await frames(3)
	var camada := CanvasLayer.new()
	partida.add_child(camada)
	var hud := ControlesPC.new()
	hud.partida = partida
	hud.forcar_captura = true
	camada.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	partida.controles = hud
	var lg := duelo(14.0)
	var eu: Lutador = lg[0]
	await frames(25)
	var n := k.to_upper()
	ok("%s PC: sem controles de toque e mouse sem emular dedo" % n, get_tree().root.find_children("*", "ControlesToque", true, false).is_empty() and not Input.emulate_touch_from_mouse)
	# movimento relativo à câmera, nas quatro direções e na diagonal
	var yc := partida.cam_yaw
	var frente := Vector3(-sin(yc), 0, -cos(yc))
	var direita := Vector3(cos(yc), 0, -sin(yc))
	var dW: Vector3 = await andar_com([KEY_W], 20, eu)
	var dD: Vector3 = await andar_com([KEY_D], 20, eu)
	var dS: Vector3 = await andar_com([KEY_S], 20, eu)
	var dA: Vector3 = await andar_com([KEY_A], 20, eu)
	var ang := func(d: Vector3, alvo: Vector3) -> float: return rad_to_deg(Vector2(d.x, d.z).angle_to(Vector2(alvo.x, alvo.z)))
	ok("%s PC: WASD anda para frente, direita, trás e esquerda da câmera" % n,
		absf(ang.call(dW, frente)) < 12 and absf(ang.call(dD, direita)) < 12 and absf(ang.call(dS, -frente)) < 12 and absf(ang.call(dA, -direita)) < 12 and dW.length() > 0.5,
		"desvios %.0f° %.0f° %.0f° %.0f°" % [ang.call(dW, frente), ang.call(dD, direita), ang.call(dS, -frente), ang.call(dA, -direita)])
	por(eu, Vector3(-7, 0.05, 0), -PI * 0.5)
	await frames(3)
	var dWD: Vector3 = await andar_com([KEY_W, KEY_D], 20, eu)
	ok("%s PC: diagonal não é mais rápida (normalizada) e vai a 45°" % n,
		absf(Vector2(dWD.x, dWD.z).length() / Vector2(dW.x, dW.z).length() - 1.0) < 0.12 and absf(ang.call(dWD, (frente + direita).normalized())) < 12,
		"diagonal/reto = %.2f" % (Vector2(dWD.x, dWD.z).length() / Vector2(dW.x, dW.z).length()))
	# câmera pelo mouse: 360° na horizontal, vertical com limites, sensibilidade e inversão
	mover_mouse(Vector2(1, 0))     # o 1º movimento depois de prender o cursor é descartado (pulo do navegador)
	await frames(1)
	var y0 := partida.cam_yaw
	mover_mouse(Vector2(100, 0))
	await frames(1)
	var giro := rad_to_deg(angle_difference(y0, partida.cam_yaw))
	ok("%s PC: mouse gira a câmera (100 px = %.0f°, para a direita)" % [n, -giro], absf(-giro - 100.0 * ControlesPC.GRAUS_POR_PIXEL * Jogo.sens_h) < 0.5)
	for i in 36:
		mover_mouse(Vector2(100, 0))
	await frames(1)
	ok("%s PC: volta completa de 360° sem trava" % n, absf(angle_difference(y0, partida.cam_yaw) - deg_to_rad(giro)) < 0.02 or absf(rad_to_deg(angle_difference(y0, partida.cam_yaw)) - giro) < 1.0)
	for i in 30:
		mover_mouse(Vector2(0, 100))
	await frames(1)
	var p_baixo := partida.cam_pitch
	for i in 60:
		mover_mouse(Vector2(0, -100))
	await frames(1)
	ok("%s PC: vertical limitada (%.0f° a %.0f°)" % [n, p_baixo, partida.cam_pitch], p_baixo == Partida.PITCH_MIN and partida.cam_pitch == Partida.PITCH_MAX)
	partida.cam_pitch = -14.0
	Jogo.inverter_y = true
	mover_mouse(Vector2(0, 50))
	var p_inv := partida.cam_pitch
	Jogo.inverter_y = false
	Jogo.sens_h = 2.0
	var y1 := partida.cam_yaw
	mover_mouse(Vector2(50, 0))
	var g2 := -rad_to_deg(angle_difference(y1, partida.cam_yaw))
	Jogo.sens_h = 1.0
	ok("%s PC: inverter eixo e sensibilidade horizontal valem" % n, p_inv > -14.0 and absf(g2 - 10.0) < 0.5, "pitch %.1f, giro %.1f°" % [p_inv, g2])
	# saltos do navegador (ao prender o cursor ou o salto do Chrome) não jogam a câmera para longe
	var ys := partida.cam_yaw
	var ps := partida.cam_pitch
	mover_mouse(Vector2(1800, -900))
	await frames(1)
	var pulou := absf(angle_difference(ys, partida.cam_yaw)) > 0.001 or partida.cam_pitch != ps
	mover_mouse(Vector2(20, 0))
	await frames(1)
	ok("%s PC: salto absurdo do mouse é ignorado, movimento normal continua valendo" % n, not pulou and absf(angle_difference(ys, partida.cam_yaw)) > 0.01)
	hud.forcar_captura = false
	mover_mouse(Vector2(300, 0))
	await frames(1)
	var y_solto := partida.cam_yaw
	mover_mouse(Vector2(40, 0))
	await frames(1)
	ok("%s PC: com o cursor solto o mouse não gira a câmera" % n, partida.cam_yaw == y_solto)
	hud.forcar_captura = true
	await frames(2)
	partida.cam_pitch = -14.0
	partida.cam_yaw = -PI * 0.5
	await frames(3)
	# cada tecla aciona a habilidade do personagem; recarga impede repetir
	var teclas := [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, KEY_Q, KEY_SHIFT, KEY_R]
	var nomes := ["Botão esq.", "Botão dir.", "Q", "Shift", "R"]
	var saiu := []
	for i in 5:
		por(eu, Vector3(-4.0, 0.05, 0), -PI * 0.5)
		por(partida.lutadores[1], Vector3(4.0, 0.05, 0), PI * 0.5)
		zerar_recargas(eu)
		eu.acao = ""
		eu.atordoado_t = 0.0
		await frames(40)
		zerar_recargas(eu)
		var a0 := n_acoes(eu)
		await usar(teclas[i])
		if i == 4 and k == "arqueiro":
			ok("ARQUEIRO PC: R entra na mira da Chuva sem disparar", hud.mirando_chuva and n_acoes(eu) == a0)
			await usar(MOUSE_BUTTON_LEFT)   # botão esquerdo confirma
		if n_acoes(eu) > a0 and eu.cd[i] > 0.0:
			saiu.append(nomes[i])
		await frames(60)
	ok("%s PC: Botão esq., Botão dir., Q, Shift e R acionam as 5 habilidades" % n, saiu.size() == 5, "saíram: %s" % ", ".join(saiu))
	# recarga: apertar de novo antes de recarregar não repete
	por(eu, Vector3(-4.0, 0.05, 0), -PI * 0.5)
	zerar_recargas(eu)
	eu.acao = ""
	await frames(30)
	await usar(KEY_Q, 40)
	var a1 := n_acoes(eu)
	var cdq: float = eu.cd[2]
	await usar(KEY_Q, 4)
	ok("%s PC: habilidade em recarga não repete e a HUD marca a recusa" % n, n_acoes(eu) == a1 and cdq > 0.0 and hud._negado[2] > 0.0)
	# andar e atacar ao mesmo tempo; o golpe sai na direção da mira, não do movimento
	por(eu, Vector3(-4.0, 0.05, 0), -PI * 0.5)
	zerar_recargas(eu)
	eu.acao = ""
	await frames(20)
	var a2 := n_acoes(eu)
	tecla(KEY_D, true)
	await frames(12)
	var pm := eu.global_position
	botao_mouse(MOUSE_BUTTON_LEFT, true)
	await frames(2)
	var yaw_golpe := eu.entrada.yaw_mira
	botao_mouse(MOUSE_BUTTON_LEFT, false)
	await frames(10)
	tecla(KEY_D, false)
	await frames(5)
	ok("%s PC: anda de lado e ataca junto; ataque segue a mira" % n, n_acoes(eu) > a2 and eu.global_position.distance_to(pm) > 0.2 and absf(rad_to_deg(angle_difference(yaw_golpe, partida.yaw_da_mira()))) < 3.0 and absf(rad_to_deg(angle_difference(yaw_golpe, partida.cam_yaw))) < 15.0,
		"mira %.0f°, câmera %.0f°" % [rad_to_deg(yaw_golpe), rad_to_deg(partida.cam_yaw)])
	if k == "golem":
		zerar_recargas(eu)
		eu.acao = ""
		await frames(30)
		var a3 := n_acoes(eu)
		await usar(KEY_F, 2)
		var modo := hud.modo_elemento
		await usar(MOUSE_BUTTON_RIGHT, 6)
		ok("GOLEM PC: F e depois Botão dir. fortifica a Terra (sem usar a habilidade)", modo and eu.elemento == 1 and n_acoes(eu) == a3, "elemento %d" % eu.elemento)
	# remapeamento: a especial passa para G; Q para de funcionar
	Teclas.definir("habilidade_especial", Teclas.de_texto("k:%d" % KEY_G))
	por(eu, Vector3(-4.0, 0.05, 0), -PI * 0.5)
	zerar_recargas(eu)
	eu.acao = ""
	await frames(30)
	var a4 := n_acoes(eu)
	await usar(KEY_Q, 20)
	var com_q := n_acoes(eu) - a4
	await usar(KEY_G, 20)
	Teclas.restaurar()
	ok("%s PC: tecla personalizada assume a habilidade" % n, com_q == 0 and n_acoes(eu) > a4 and Teclas.rotulo("habilidade_especial") == "Q")
	# menu aberto: cursor solto, nada anda nem ataca; Esc pede a pausa
	hud.menu_aberto = true
	zerar_recargas(eu)
	eu.acao = ""
	await frames(10)
	var a5 := n_acoes(eu)
	var pmenu := eu.global_position
	var ycm := partida.cam_yaw
	tecla(KEY_W, true)
	await usar(MOUSE_BUTTON_LEFT, 10)
	mover_mouse(Vector2(200, 0))
	tecla(KEY_W, false)
	await frames(3)
	ok("%s PC: com menu aberto o teclado e o mouse não mexem na luta" % n, n_acoes(eu) == a5 and eu.global_position.distance_to(pmenu) < 0.05 and partida.cam_yaw == ycm)
	hud.menu_aberto = false
	await frames(2)
	var pediu := [false]
	hud.sair_pedido.connect(func(): pediu[0] = true)
	await usar(KEY_ESCAPE, 2)
	ok("%s PC: Esc abre a pausa" % n, pediu[0])
	partida.controles = null
	partida.queue_free()
	partida = null
	await frames(2)
	Jogo.assistencia_mira = true


## Modo toque: o teclado e o mouse (como mouse) não comandam o personagem — um modo por vez.
func teste_toque_ignora_teclado() -> void:
	var hud := await partida_com_hud("pantera", "golem")
	var lg := duelo(14.0)
	var eu: Lutador = lg[0]
	await frames(20)
	var a0 := n_acoes(eu)
	var p0 := eu.global_position
	tecla(KEY_W, true)
	await usar(KEY_Q, 20)
	tecla(KEY_W, false)
	await frames(3)
	ok("modo toque: teclado não move nem ataca (sem conflito entre os modos)", n_acoes(eu) == a0 and eu.global_position.distance_to(p0) < 0.05)
	partida.controles = null
	partida.queue_free()
	partida = null
	await frames(2)


func teste_kabuto() -> void:
	await nova("kabuto", "pantera")
	var lg := duelo(0.75 + 0.45 + 1.8)
	var kb: Lutador = lg[0]
	var p: Lutador = lg[1]
	var h := kb.kit
	# Tsuppari: pouco dano, empurra longe
	var v0 := p.vida
	var x0 := p.global_position.x
	apertar(kb, 0)
	await frames(45)
	ok("Kabuto Tsuppari: acerta e empurra para longe", is_equal_approx(v0 - p.vida, h.basico.dano) and p.global_position.x - x0 > 0.45, "dano %.0f, empurrou %.1f m" % [v0 - p.vida, p.global_position.x - x0])
	# Tachiai: arrancada curta, atordoa
	lg = duelo(5.0)
	kb = lg[0]; p = lg[1]
	v0 = p.vida
	var k0 := kb.global_position.x
	apertar(kb, 1)
	var atordoou := false
	for i in 50:
		await frames(1)
		atordoou = atordoou or p.atordoado_t > 0.0
	ok("Kabuto Tachiai: avança, acerta e atordoa", kb.global_position.x - k0 > 2.0 and is_equal_approx(v0 - p.vida, h.h1.dano) and atordoou, "avançou %.1f m" % (kb.global_position.x - k0))
	await frames(40)
	lg = duelo(14.0)
	kb = lg[0]
	kb.cd[1] = 0.0
	apertar(kb, 1)
	var exposto := 0
	for i in 80:
		await frames(1)
		if kb.fase == "recuperando":
			exposto += 1
	ok("Kabuto Tachiai errado: fica exposto na recuperação", exposto >= int(h.h1.recuperacao * 60) - 3, "%d quadros" % exposto)
	# Yorikiri: agarra, conduz e solta com dano
	await frames(40)
	lg = duelo(0.75 + 0.45 + 1.4)
	kb = lg[0]; p = lg[1]
	v0 = p.vida
	x0 = p.global_position.x
	apertar(kb, 2)
	var agarrou := false
	var levou := 0.0
	var atordoado_yori := false
	for i in 120:
		await frames(1)
		if p.agarrado_por == kb:
			agarrou = true
			levou = p.global_position.x - x0
		atordoado_yori = atordoado_yori or p.atordoado_t > 0.0
	await frames(30)
	ok("Kabuto Yorikiri: agarra e conduz o oponente", agarrou and levou > 2.0, "levou %.1f m" % levou)
	ok("Kabuto Yorikiri: solta com dano e atordoamento", p.agarrado_por == null and is_equal_approx(v0 - p.vida, h.h2.dano) and atordoado_yori and kb.acao == "", "dano %.0f" % (v0 - p.vida))
	# Yorikiri contra o muro: bate mais forte
	kb.cd[2] = 0.0
	por(kb, Vector3(4.0, 0.05, -Arena.APOTEMA + 4.2), 0.0)
	por(p, Vector3(4.0, 0.05, -Arena.APOTEMA + 4.2 - 2.4), PI)
	p.atordoado_t = 0.0
	await frames(3)
	v0 = p.vida
	apertar(kb, 2)
	await frames(120)
	ok("Kabuto Yorikiri contra o muro: dano extra", p.vida == v0 - h.h2.dano - h.h2.extra and int(kb.estatisticas["acertos"].get("yorikiri_muro", 0)) == 1, "dano %.0f" % (v0 - p.vida))
	# Quitina Firme: absorve, não é empurrado nem atordoado, e devolve
	lg = duelo(0.75 + 0.45 + 1.2)
	kb = lg[0]; p = lg[1]
	await frames(30)
	var vk := kb.vida
	var pos_k := kb.global_position
	apertar(kb, 3)
	await frames(3)
	p.cd[1] = 0.0
	apertar(p, 1)        # investida da Pantera (empurra e atordoa)
	await frames(30)
	var levado := vk - kb.vida
	ok("Kabuto Quitina: absorve parte do dano, sem empurrão nem atordoamento", levado > 0.0 and levado <= p.kit.h1.dano * (1.0 - h.h3.extra) + 0.01 and kb.global_position.distance_to(pos_k) < 0.3 and kb.atordoado_t == 0.0, "levou %.1f de %.0f" % [levado, p.kit.h1.dano])
	var vp := p.vida
	await frames(60)
	ok("Kabuto Quitina: revida com empurrão ao terminar", int(kb.estatisticas["acertos"].get("quitina_revide", 0)) == 1 and p.vida < vp)
	# Ultimate: arrancada longa, agarra e conduz
	await frames(40)
	lg = duelo(7.0)
	kb = lg[0]; p = lg[1]
	p.atordoado_t = 0.0
	v0 = p.vida
	apertar(kb, 4)
	var agarrou2 := false
	for i in 180:
		await frames(1)
		agarrou2 = agarrou2 or p.agarrado_por == kb
	ok("Kabuto Yokozuna: arranca, agarra e solta com o golpe final", agarrou2 and p.agarrado_por == null and v0 - p.vida >= h.h4.dano - 0.01 and kb.acao == "", "dano %.0f, ação '%s'" % [v0 - p.vida, kb.acao])
	await frames(40)
	lg = duelo(16.0)
	kb = lg[0]
	kb.cd[4] = 0.0
	apertar(kb, 4)
	var exposto2 := 0
	for i in 150:
		await frames(1)
		if kb.fase == "recuperando":
			exposto2 += 1
	ok("Kabuto Yokozuna errado: fica exposto", exposto2 >= int(h.h4.recuperacao * 60) - 3, "%d quadros" % exposto2)


func balanco(k: String, n: int) -> void:
	for o in Jogo.ORDEM:
		if o == k:
			continue
		var vit := 0
		var est := {}
		var tempo := 0.0
		for r in n:
			var lado := r % 2
			await nova(k if lado == 0 else o, o if lado == 0 else k)
			for i in 2:
				var bot := Bot.new()
				bot.configurar(partida.lutadores[i], 0.8)
				partida.bots[i] = bot
			var t := 0
			while not partida.acabou and t < 60 * 150:
				await frames(1)
				t += 1
			tempo += t / 60.0
			if partida.acabou and partida.vencedor == lado:
				vit += 1
			var eu: Lutador = partida.lutadores[lado]
			for tipo in ["acoes", "acertos"]:
				for a in eu.estatisticas[tipo]:
					var ch: String = tipo + ":" + a
					est[ch] = int(est.get(ch, 0)) + int(eu.estatisticas[tipo][a])
			est["vida_final_op"] = float(est.get("vida_final_op", 0.0)) + partida.lutadores[1 - lado].vida
		print("BAL %s x %s: %d/%d vitórias, %.0fs média · %s" % [k, o, vit, n, tempo / n, est])


func _faixa_livre() -> bool:
	# do spawn oeste ao leste pela linha z=0 não há colisão
	var espaco := partida.get_world_3d().direct_space_state
	for z in [-1.5, 0.0, 1.5]:
		var q := PhysicsRayQueryParameters3D.create(Vector3(-12, 0.8, z), Vector3(12, 0.8, z), 1)
		if not espaco.intersect_ray(q).is_empty():
			return false
	return true
