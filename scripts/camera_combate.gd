class_name CameraCombate
extends Node3D
## Câmera de combate em terceira pessoa.
##
## Problema que ela resolve: o muro da arena (1,3 m) é mais baixo que o pivô da câmera. Um
## SpringArm só testa a linha pivô → câmera, que passa POR CIMA do muro; a câmera parava do lado
## de fora e o muro tapava o corpo do personagem. Aqui, além da colisão da câmera, testamos a
## visão da câmera até o CORPO (pés, tronco, cabeça). Se o corpo some, a câmera se aproxima; se
## ainda assim estiver apertado (cantos), sobe um pouco e olha por cima. Quando libera, volta à
## distância normal devagar, sem saltos.
##
## O ângulo horizontal (yaw) e o vertical (pitch) continuam sendo os do toque do jogador; só a
## distância e a altura mudam, então a mira e a direção do movimento não se alteram.

const DIST_NORMAL := 5.2
const DIST_EXTRA_GOLEM := 1.2
const DIST_MIN := 1.5
const RAIO := 0.3                   # esfera de colisão da câmera
const OMBRO := 0.55                 # personagem levemente à esquerda da tela
const ALTURAS := [0.0, 0.6, 1.2, 1.9, 2.6]
const PASSO_APROX := 0.45
const VEL_APROXIMAR := 18.0         # m/s ao se aproximar (precisa acompanhar a esquiva longa)
const VEL_AFASTAR := 3.2            # m/s ao voltar (suave)
const VEL_SUBIR := 7.0
const VEL_DESCER := 1.6
const ESPERA_AFASTAR := 0.25        # s com o caminho livre antes de começar a voltar
const MASCARA := 1                  # só o cenário (muros, pilares, coberturas)

var partida: Partida
var camera: Camera3D
var dist := DIST_NORMAL             # valores suavizados (o que está na tela)
var alt := 0.0
var _alvo_dist := DIST_NORMAL       # valores pedidos pela checagem de física
var _alvo_alt := 0.0
var _limite := DIST_NORMAL          # distância máxima sem encostar no cenário, na altura atual
var _livre_ha := 0.0
var _pivo := Vector3.ZERO
var _pivo_iniciado := false
var _esfera := SphereShape3D.new()

# enquadramento da derrota/vitória
var fim := false
var _fim_k := 0.0
var _fim_yaw := 0.0
var vis_atual := 1.0                # fração do corpo visível (para testes)
var _olhar_frente := 2.0
var _olhar_baixa := 0.0


func configurar(p: Partida) -> void:
	partida = p
	name = "CameraCombate"
	_esfera.radius = RAIO
	camera = Camera3D.new()
	camera.fov = 68.0
	camera.near = 0.08
	camera.current = true
	add_child(camera)


func reiniciar() -> void:
	fim = false
	_fim_k = 0.0
	_pivo_iniciado = false
	dist = _dist_normal()
	alt = 0.0
	_alvo_dist = dist
	_alvo_alt = 0.0
	_limite = dist


func _dist_normal() -> float:
	return DIST_NORMAL + (DIST_EXTRA_GOLEM if partida.lutador_local().kit.id == "golem" else 0.0)


func _pivo_alvo() -> Vector3:
	var l := partida.lutador_local()
	if fim:
		var o := l.oponente
		var meio := (l.global_position + o.global_position) * 0.5 if o else l.global_position
		return meio + Vector3.UP * 1.0
	return l.global_position + Vector3.UP * (l.kit.altura * 0.85 + 0.35)


## Durante esquivas/avanços rápidos, escolhe a câmera para onde o personagem vai parar.
func _desloc_previsto() -> Vector3:
	var l := partida.lutador_local()
	if fim or not l.dados.has("dir") or not l.dados.has("i"):
		return Vector3.ZERO
	if l.acao != "salto" and l.acao != "esquiva":
		return Vector3.ZERO
	var h := l.kit.hab(l.dados["i"])
	var resta := maxf(0.0, h.duracao - l.acao_t)
	var d: Vector3 = l.dados["dir"]
	var alvo := l.global_position + d * (h.alcance / h.duracao) * resta
	# não prever através de muros: corta no primeiro obstáculo
	var q := PhysicsRayQueryParameters3D.create(l.global_position + Vector3.UP * 0.5, alvo + Vector3.UP * 0.5, MASCARA)
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	if not r.is_empty():
		alvo = r["position"] - Vector3.UP * 0.5 - d * l.kit.raio
	var desl := alvo - l.global_position
	desl.y = 0.0
	return desl


func _yaw() -> float:
	return lerp_angle(partida.cam_yaw, _fim_yaw, _fim_k) if fim else partida.cam_yaw


func _pitch() -> float:
	return lerpf(partida.cam_pitch, -30.0, _fim_k) if fim else partida.cam_pitch


## Direção do pivô para a câmera (para trás e para cima conforme o pitch) e o vetor "direita".
func _eixos() -> Array:
	var b := Basis(Vector3.UP, _yaw()) * Basis(Vector3.RIGHT, deg_to_rad(_pitch()))
	return [b * Vector3(0, 0, 1), Basis(Vector3.UP, _yaw()) * Vector3.RIGHT]


func _pontos_corpo() -> Array:
	var l := partida.lutador_local()
	if fim:
		var pts := []
		for lu in partida.lutadores:
			pts.append(lu.global_position + Vector3.UP * lu.kit.altura * 0.5)
			pts.append(lu.global_position + Vector3.UP * lu.kit.altura * 0.95)
		return pts
	# pontos um pouco abaixo de pés/tronco/cabeça: margem para não aprovar "visão de raspão"
	return [l.global_position + Vector3.UP * 0.25, l.global_position + Vector3.UP * l.kit.altura * 0.48,
		l.global_position + Vector3.UP * l.kit.altura * 0.85]


func _visiveis(espaco: PhysicsDirectSpaceState3D, de: Vector3, pts: Array) -> int:
	var n := 0
	for p in pts:
		var q := PhysicsRayQueryParameters3D.create(de, p, MASCARA)
		if espaco.intersect_ray(q).is_empty():
			n += 1
	return n


## Distância segura (sem encostar no cenário) para uma altura: sobe do pivô e depois recua.
func _dist_segura(espaco: PhysicsDirectSpaceState3D, pivo: Vector3, h: float, dir: Vector3, dir_ombro: Vector3, dn: float) -> float:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _esfera
	q.collision_mask = MASCARA
	var inicio := pivo
	if h > 0.0:
		q.transform = Transform3D(Basis.IDENTITY, pivo)
		q.motion = Vector3.UP * h
		var fr := espaco.cast_motion(q)
		if fr[0] < 0.999:
			return -1.0          # sem espaço para subir aqui
		inicio = pivo + Vector3.UP * h
	q.transform = Transform3D(Basis.IDENTITY, inicio)
	q.motion = dir * dn + dir_ombro * OMBRO
	var f := espaco.cast_motion(q)
	return maxf(0.0, f[0]) * dn


func _posicao(pivo: Vector3, d: float, h: float, dir: Vector3, dir_ombro: Vector3, dn: float) -> Vector3:
	return pivo + Vector3.UP * h + dir * d + dir_ombro * OMBRO * (d / dn)


## Chamado no passo de física: escolhe distância e altura que mantêm o personagem visível.
func resolver(dt: float) -> void:
	if partida == null:
		return
	var espaco := get_world_3d().direct_space_state
	var dn := 9.0 if fim else _dist_normal()
	var pivo := _pivo_alvo()
	var previsto := _desloc_previsto()
	pivo += previsto
	var eixos := _eixos()
	var dir: Vector3 = eixos[0]
	var dir_ombro: Vector3 = eixos[1] * (0.0 if fim else 1.0)
	var pts := _pontos_corpo()
	for i in pts.size():
		pts[i] += previsto
	var precisa := pts.size() - 1        # tronco e cabeça bastam; os pés podem sumir atrás de algo baixo
	# a posição atual ainda enxerga o personagem? então só muda se o ganho for claro (sem indecisão)
	var v_atual := _visiveis(espaco, _posicao(pivo, dist, alt, dir, dir_ombro, dn), pts)
	var score_atual := -INF
	if v_atual >= precisa:
		score_atual = dist - alt * 1.6 + (1.5 if v_atual == pts.size() else 0.0)
	var melhor_d := -1.0
	var melhor_h := 0.0
	var melhor_score := -INF
	var limite_por_h := {}
	var reserva := [-1, DIST_MIN, 0.6]   # se nada atender: a posição que mostra mais do corpo
	var alturas: Array = [0.0, 1.5, 3.0] if fim else ALTURAS
	for h in alturas:
		var seg := _dist_segura(espaco, pivo, h, dir, dir_ombro, dn)
		if seg < 0.0:
			continue
		limite_por_h[h] = seg
		var d := seg
		while d >= DIST_MIN - 0.01:
			var c := _posicao(pivo, d, h, dir, dir_ombro, dn)
			var v := _visiveis(espaco, c, pts)
			if v > reserva[0]:
				reserva = [v, d, h]
			if v >= precisa:
				# prefere longe e baixo; corpo inteiro visível vale um pouco mais
				var score: float = d - h * 1.6 + (1.5 if v == pts.size() else 0.0)
				# continuidade: mudanças grandes custam (a transição em si pode tapar o personagem)
				score -= absf(h - alt) * 0.8 + absf(d - dist) * 0.25
				if absf(h - _alvo_alt) < 0.01:
					score += 0.5
				if score > melhor_score:
					melhor_score = score
					melhor_d = d
					melhor_h = h
				break
			d -= PASSO_APROX
		if melhor_d >= dn - 0.05 and melhor_h == 0.0:
			break            # caso comum: caminho livre na distância normal, sem custo extra
	if melhor_d < 0.0:
		melhor_d = reserva[1]
		melhor_h = reserva[2]
	if score_atual > -INF and melhor_score < score_atual + 0.8 and dist <= (limite_por_h.get(_alvo_alt, dn) + 0.15):
		melhor_d = dist      # fica onde está: já enxerga o personagem
		melhor_h = _alvo_alt if absf(_alvo_alt - alt) < 0.05 else alt
	# histerese na distância: só pede para se afastar se o ganho for real (evita vai-e-vem)
	if melhor_d > _alvo_dist and melhor_d - _alvo_dist < 0.5 and absf(melhor_h - _alvo_alt) < 0.01:
		melhor_d = _alvo_dist
	_alvo_dist = melhor_d
	_alvo_alt = melhor_h
	# limite físico exatamente na altura que está na tela agora
	var seg_atual := _dist_segura(espaco, pivo, alt, dir, dir_ombro, dn)
	_limite = seg_atual if seg_atual >= 0.0 else DIST_MIN
	vis_atual = float(v_atual) / pts.size()


## Chamado todo quadro: suaviza e posiciona a câmera.
func atualizar(dt: float) -> void:
	if partida == null:
		return
	if fim:
		_fim_k = minf(1.0, _fim_k + dt * 0.9)
		_fim_yaw += dt * 0.06               # gira bem devagar
	var dn := 9.0 if fim else _dist_normal()
	var pivo_alvo := _pivo_alvo()
	if not _pivo_iniciado:
		_pivo = pivo_alvo
		_pivo_iniciado = true
	elif fim:
		_pivo = _pivo.lerp(pivo_alvo, minf(1.0, 3.0 * dt))
	else:
		# horizontal exato (um pivô atrasado deixava a câmera atrás do muro); vertical suave (pulos)
		_pivo = Vector3(pivo_alvo.x, lerpf(_pivo.y, pivo_alvo.y, minf(1.0, 10.0 * dt)), pivo_alvo.z)
	# distância: aproxima rápido, volta devagar e só depois de um instante com o caminho livre
	if _alvo_dist < dist - 0.01:
		_livre_ha = 0.0
		dist = move_toward(dist, _alvo_dist, VEL_APROXIMAR * dt)
	else:
		_livre_ha += dt
		if _livre_ha >= ESPERA_AFASTAR:
			var falta := _alvo_dist - dist
			dist = move_toward(dist, _alvo_dist, minf(VEL_AFASTAR, maxf(0.6, falta * 3.0)) * dt)
	# nunca atravessar o cenário: se a câmera estiver além do limite físico, entra nele
	# (no mesmo ritmo da aproximação: a esfera de 0,3 m dá folga e não há salto)
	var apertado := dist > _limite + 0.15
	if apertado:
		dist = move_toward(dist, _limite, VEL_APROXIMAR * dt)
	# altura: sobe mais rápido quando a altura atual está apertada e a escolhida tem espaço
	var vel_alt := VEL_SUBIR * (1.8 if apertado else 1.0) if _alvo_alt > alt else VEL_DESCER
	alt = move_toward(alt, _alvo_alt, vel_alt * dt)
	var eixos := _eixos()
	var dir: Vector3 = eixos[0]
	var dir_ombro: Vector3 = eixos[1] * (0.0 if fim else 1.0)
	var pos := _posicao(_pivo, dist, alt, dir, dir_ombro, dn)
	# olha para um ponto à frente do personagem: o yaw da câmera é exatamente o do toque (mira alinhada)
	camera.global_position = pos
	if fim:
		if not pos.is_equal_approx(_pivo):
			camera.look_at(_pivo, Vector3.UP)
		return
	# olha o mais à frente possível (para ver a arena e o adversário), desde que pés e cabeça do
	# personagem fiquem dentro do quadro. O yaw do olhar é sempre o do toque: mira alinhada.
	var l := partida.lutador_local()
	var pes := l.global_position + Vector3.UP * 0.1
	var cabeca := l.global_position + Vector3.UP * l.kit.altura
	var frente_h := -Vector3(dir.x, 0.0, dir.z).normalized()
	var base := _pivo + dir_ombro * OMBRO * (dist / dn)
	var meta := [0.0, 1.0]
	for a_frente in [3.0, 2.0, 1.2, 0.5, 0.0]:
		var achou := false
		for baixa in [0.0, 0.5, 1.0]:
			var teste: Vector3 = base + frente_h * a_frente - Vector3.UP * baixa
			if pos.is_equal_approx(teste):
				continue
			camera.look_at(teste, Vector3.UP)
			if camera.is_position_in_frustum(pes) and camera.is_position_in_frustum(cabeca):
				meta = [a_frente, baixa]
				achou = true
				break
		if achou:
			break
	# suaviza só "quanto à frente" e "quanto abaixo": a direção horizontal fica exata (mira alinhada);
	# para trazer o personagem de volta ao quadro, a correção é rápida; para olhar mais longe, é suave
	var k_frente := 7.0 if meta[0] < _olhar_frente else 2.5
	var k_baixa := 7.0 if meta[1] > _olhar_baixa else 2.5
	_olhar_frente = lerpf(_olhar_frente, meta[0], minf(1.0, k_frente * dt))
	_olhar_baixa = lerpf(_olhar_baixa, meta[1], minf(1.0, k_baixa * dt))
	var alvo_final := base + frente_h * _olhar_frente - Vector3.UP * _olhar_baixa
	if not pos.is_equal_approx(alvo_final):
		camera.look_at(alvo_final, Vector3.UP)


func entrar_fim() -> void:
	if fim:
		return
	fim = true
	_fim_k = 0.0
	# enquadramento final visto de DENTRO da arena: a câmera fica do lado do centro e olha para os
	# lutadores, com o muro e as árvores ao fundo (nunca por cima do muro, de fora para dentro)
	# e de lado em relação à linha entre os dois, para nenhum esconder o outro
	var meio := _pivo_alvo()
	var para_centro := -Vector3(meio.x, 0.0, meio.z)
	para_centro = para_centro.normalized() if para_centro.length() > 0.5 else Vector3.ZERO
	var l := partida.lutador_local()
	var linha := Vector3.ZERO
	if l.oponente:
		linha = l.oponente.global_position - l.global_position
		linha.y = 0.0
	var lado := Vector3(linha.z, 0.0, -linha.x).normalized() if linha.length() > 0.3 else para_centro
	if para_centro != Vector3.ZERO and lado.dot(para_centro) < 0.0:
		lado = -lado
	var oferta := (lado + para_centro * 0.6).normalized() if (lado + para_centro * 0.6).length() > 0.1 else lado
	if oferta == Vector3.ZERO:
		_fim_yaw = partida.cam_yaw
	else:
		# a câmera fica em pivô + oferta; o olhar aponta para -oferta
		_fim_yaw = atan2(oferta.x, oferta.z)
