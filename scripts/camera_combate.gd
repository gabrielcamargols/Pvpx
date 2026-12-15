class_name CameraCombate
extends Node3D
## Câmera de combate em terceira pessoa.
##
## Regra durante a luta: o cenário só muda a DISTÂNCIA da câmera ao personagem. A orientação
## (yaw e pitch) é sempre exatamente a do toque do jogador; não há giro automático, troca de lado
## nem mudança de altura por causa de obstáculo. A câmera fica num eixo fixo atrás do ombro
## (pivô + ombro + trás) e, quando algo bloqueia, só desliza para a frente nesse eixo. Como ela se
## move ao longo da própria linha de visão, o centro da tela continua apontando para o mesmo
## lugar (a mira não mexe), só o enquadramento fica mais perto.
##
## Duas coisas encurtam a distância: a esfera da câmera encostando no cenário (nunca atravessa) e
## o corpo do personagem sumir atrás de algo (o muro da arena é mais baixo que o pivô: a linha
## pivô → câmera passa por cima dele, mas o tronco ficaria escondido). Ao liberar, volta à
## distância normal devagar, só depois de um instante com folga, para não ficar indo e voltando
## na quina de um pilar.
##
## Na vitória/derrota (fim) vale outro enquadramento, com órbita lenta da arena.

const DIST_NORMAL := 5.2
const DIST_EXTRA_GOLEM := 1.2
const DIST_MIN := 1.1
const RAIO := 0.3                   # esfera de colisão da câmera (limite duro: nunca atravessa)
const ANTECIPA_MAX := 1.5           # m que as sondas laterais podem encurtar além do eixo
const LADO_SONDA := 0.5             # m: eixos paralelos ao lado do eixo da câmera (antecipam pilares)
const OMBRO := 0.55                 # personagem levemente à esquerda da tela
const MARGEM := 0.05                # folga extra entre a esfera e o cenário
const PASSO_VISAO := 0.15           # passo ao procurar a distância em que o corpo aparece
const VEL_APROXIMAR := 12.0         # m/s ao se aproximar por causa do corpo escondido
const VEL_AFASTAR := 2.6            # m/s ao voltar (suave)
const ESPERA_AFASTAR := 0.2         # s com folga contínua antes de começar a voltar
const HISTERESE := 0.25             # m de folga exigidos para contar como "liberou"
const ALTURA_PIVO_MIN := 1.85      # m acima dos pés
const MASCARA := 1 | 8              # cenário + peças só da câmera (estandartes)
const ALTURAS_FIM := [0.0, 0.8, 1.6, 2.6]
const PASSO_APROX_FIM := 0.45

var partida: Partida
var camera: Camera3D
var dist := DIST_NORMAL             # distância na tela
var alt := 0.0                      # altura extra: só no enquadramento final (0 durante a luta)
var _alvo_dist := DIST_NORMAL       # fim: distância pedida pela checagem de física
var _alvo_alt := 0.0
var _limite := DIST_NORMAL          # luta: maior distância permitida (colisão e visão do corpo)
var _limite_colisao := DIST_NORMAL  # luta: só a colisão da esfera (respeitada na hora)
var _ombro := OMBRO                 # desvio lateral efetivo (menor só se houver parede ao lado)
var _livre_ha := 0.0
var _pivo := Vector3.ZERO
var _pivo_iniciado := false
var _esfera := SphereShape3D.new()
var _esfera_fina := SphereShape3D.new()

# enquadramento da derrota/vitória
var fim := false
var _fim_k := 0.0
var _fim_yaw := 0.0
var vis_atual := 1.0                # fração do corpo visível (para testes)


func configurar(p: Partida) -> void:
	partida = p
	name = "CameraCombate"
	_esfera.radius = RAIO
	_esfera_fina.radius = 0.14
	camera = Camera3D.new()
	camera.fov = Jogo.fov
	camera.near = 0.08
	camera.current = true
	add_child(camera)


func reiniciar() -> void:
	fim = false
	if camera:
		camera.h_offset = 0.0
		camera.v_offset = 0.0
	_tremor = 0.0
	_fim_k = 0.0
	_pivo_iniciado = false
	dist = _dist_normal()
	alt = 0.0
	_alvo_dist = dist
	_alvo_alt = 0.0
	_limite = dist
	_limite_colisao = dist
	_ombro = OMBRO
	_livre_ha = 0.0


func _dist_normal() -> float:
	return DIST_NORMAL + (DIST_EXTRA_GOLEM if partida.lutador_local().kit.id == "golem" else 0.0)


func _vencedor() -> Lutador:
	var v: int = partida.vencedor
	return partida.lutadores[v] if v >= 0 and v < partida.lutadores.size() else partida.lutador_local()


func _dist_fim() -> float:
	return 5.2 + (1.6 if _vencedor().kit.id == "golem" else 0.0)


func _pivo_alvo() -> Vector3:
	var l := partida.lutador_local()
	if fim:
		var w := _vencedor()
		return w.global_position + Vector3.UP * w.kit.altura * 0.62
	# altura fixa do pivô (não muda com obstáculos): pelo menos ALTURA_PIVO_MIN, para a esfera da
	# câmera passar por cima do muro baixo (1,48 m com a tampa; a esfera tem 0,3 m) mesmo com o Arqueiro, que é baixo
	return l.global_position + Vector3.UP * maxf(l.kit.altura * 0.85 + 0.35, ALTURA_PIVO_MIN)


func _yaw() -> float:
	return lerp_angle(partida.cam_yaw, _fim_yaw, _fim_k) if fim else partida.cam_yaw


func _pitch() -> float:
	return lerpf(partida.cam_pitch, -9.0, _fim_k) if fim else partida.cam_pitch


## Direção do pivô para a câmera (para trás e para cima conforme o pitch) e o vetor "direita".
func _eixos() -> Array:
	var b := Basis(Vector3.UP, _yaw()) * Basis(Vector3.RIGHT, deg_to_rad(_pitch()))
	return [b * Vector3(0, 0, 1), Basis(Vector3.UP, _yaw()) * Vector3.RIGHT]


## Pontos do corpo que precisam aparecer. Na luta: peito e cabeça. As pernas podem sumir atrás de
## algo baixo (o muro): exigir o tronco inteiro deixava a câmera tão perto, rente ao muro, que o
## personagem saía por baixo do quadro sem poder mudar o ângulo.
func _pontos_corpo() -> Array:
	var l := partida.lutador_local()
	if fim:
		var w := _vencedor()
		return [w.global_position + Vector3.UP * 0.3, w.global_position + Vector3.UP * w.kit.altura * 0.55,
			w.global_position + Vector3.UP * w.kit.altura * 0.92]
	return [l.global_position + Vector3.UP * l.kit.altura * 0.7, l.global_position + Vector3.UP * l.kit.altura * 0.92]


func _visiveis(espaco: PhysicsDirectSpaceState3D, de: Vector3, pts: Array) -> int:
	var n := 0
	for p in pts:
		var q := PhysicsRayQueryParameters3D.create(de, p, MASCARA)
		if espaco.intersect_ray(q).is_empty():
			n += 1
	return n


## Base da câmera durante a luta: exatamente o yaw e o pitch do toque.
func _base_luta() -> Basis:
	return Basis(Vector3.UP, partida.cam_yaw) * Basis(Vector3.RIGHT, deg_to_rad(partida.cam_pitch))


## Pivô usado agora (horizontal exato no personagem; vertical suavizado em atualizar).
func _pivo_atual() -> Vector3:
	return _pivo if _pivo_iniciado else _pivo_alvo()


## Chamado no passo de física: mede até onde a câmera pode ir no eixo atrás do ombro.
func resolver(dt: float) -> void:
	if partida == null:
		return
	if fim:
		_resolver_fim()
		return
	var espaco := get_world_3d().direct_space_state
	var dn := _dist_normal()
	var b := _base_luta()
	var pivo := _pivo_atual()
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _esfera
	q.collision_mask = MASCARA
	# 1) desvio do ombro (só diminui se houver parede encostada à direita)
	q.transform = Transform3D(Basis.IDENTITY, pivo)
	q.motion = b.x * OMBRO
	var f_lat: float = espaco.cast_motion(q)[0]
	# 0,9: não deixa a esfera começar o recuo já encostada na parede (o recuo daria zero)
	_ombro = OMBRO * (1.0 if f_lat >= 0.999 else clampf(f_lat * 0.9, 0.0, 1.0))
	var base := pivo + b.x * _ombro
	# 2) para trás no eixo da visão: o primeiro contato da esfera é o limite físico
	q.transform = Transform3D(Basis.IDENTITY, base)
	q.motion = b.z * (dn + MARGEM)
	var f: float = espaco.cast_motion(q)[0]
	if f <= 0.001:
		# a esfera já começou encostada (personagem colado na parede ou ao lado da cobertura):
		# mede de novo com uma esfera menor, em vez de grudar a câmera no pivô
		q.shape = _esfera_fina
		f = espaco.cast_motion(q)[0]
		q.shape = _esfera
	var lim_col := clampf(f * (dn + MARGEM) - MARGEM, 0.0, dn)
	# sondas paralelas, meio metro para cada lado na horizontal: quando um pilar está para entrar
	# de lado no eixo, a câmera já vem se aproximando no ritmo normal e o limite duro quase nunca
	# precisa "puxar" de uma vez. Na mesma altura do eixo, então o muro baixo não as afeta.
	var lim_suave := dn
	for lado in [-1.0, 1.0]:
		q.transform = Transform3D(Basis.IDENTITY, base)
		q.motion = b.x * (LADO_SONDA * lado)
		var fl: float = espaco.cast_motion(q)[0]
		if fl < 0.999:
			continue          # parede colada ao lado: não serve de sonda
		q.transform = Transform3D(Basis.IDENTITY, base + b.x * (LADO_SONDA * lado))
		q.motion = b.z * (dn + MARGEM)
		var fs: float = espaco.cast_motion(q)[0]
		lim_suave = minf(lim_suave, clampf(fs * (dn + MARGEM) - MARGEM, 0.0, dn))
	# a sonda só antecipa: nunca encurta mais que ANTECIPA_MAX além do que o eixo precisa
	lim_suave = maxf(lim_suave, maxf(lim_col - ANTECIPA_MAX, minf(lim_col, DIST_MIN)))
	# 3) no mesmo eixo, a maior distância de onde tronco e cabeça aparecem
	var pts := _pontos_corpo()
	var lim := minf(lim_col, lim_suave)
	while lim > DIST_MIN and _visiveis(espaco, base + b.z * lim, pts) < pts.size():
		lim -= PASSO_VISAO
	_limite_colisao = lim_col
	_limite = maxf(minf(lim, lim_col), minf(DIST_MIN, lim_col))
	vis_atual = float(_visiveis(espaco, base + b.z * minf(dist, lim_col), pts)) / pts.size()


## Chamado todo quadro: posiciona a câmera.
func atualizar(dt: float) -> void:
	if partida == null:
		return
	if fim:
		_atualizar_fim(dt)
		return
	var pivo_alvo := _pivo_alvo()
	if not _pivo_iniciado:
		_pivo = pivo_alvo
		_pivo_iniciado = true
	else:
		# horizontal exato (um pivô atrasado deixava a câmera atrás do muro); vertical suave (pulos)
		_pivo = Vector3(pivo_alvo.x, lerpf(_pivo.y, pivo_alvo.y, minf(1.0, 10.0 * dt)), pivo_alvo.z)
	alt = 0.0
	# distância: encosta no cenário → entra na hora (nunca atravessa); corpo escondido → aproxima
	# rápido; folga → espera um instante com folga contínua e volta devagar (sem vai-e-vem na quina)
	if dist > _limite_colisao:
		dist = _limite_colisao
		_livre_ha = 0.0
	if dist > _limite + 0.01:
		dist = move_toward(dist, _limite, VEL_APROXIMAR * dt)
		_livre_ha = 0.0
	elif _limite > dist + 0.01 and (_limite > dist + HISTERESE or _limite >= _dist_normal() - 0.01 or _livre_ha >= ESPERA_AFASTAR):
		_livre_ha += dt
		if _livre_ha >= ESPERA_AFASTAR:
			var falta := _limite - dist
			dist = move_toward(dist, _limite, minf(VEL_AFASTAR, maxf(0.5, falta * 2.5)) * dt)
	else:
		_livre_ha = 0.0
	var b := _base_luta()
	camera.global_transform = Transform3D(b, _pivo + b.x * _ombro + b.z * dist)
	# tremor breve (impactos fortes): desloca a imagem sem girar a câmera, então a mira não muda
	_tremor = maxf(0.0, _tremor - dt * 3.0)
	camera.v_offset = sin(Time.get_ticks_msec() * 0.06) * 0.07 * _tremor * _tremor


var _tremor := 0.0

## Tremor curto e opcional (0..1). Não altera a orientação nem o ponto da mira.
func tremer(forca: float) -> void:
	_tremor = maxf(_tremor, clampf(forca, 0.0, 1.0))


# ------------------------------------------------------------------ enquadramento final

func _posicao(pivo: Vector3, d: float, h: float, dir: Vector3) -> Vector3:
	return pivo + Vector3.UP * h + dir * d


func _dist_segura(espaco: PhysicsDirectSpaceState3D, pivo: Vector3, h: float, dir: Vector3, dn: float) -> float:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _esfera
	q.collision_mask = MASCARA
	var inicio := pivo
	if h > 0.0:
		q.transform = Transform3D(Basis.IDENTITY, pivo)
		q.motion = Vector3.UP * h
		if espaco.cast_motion(q)[0] < 0.999:
			return -1.0
		inicio = pivo + Vector3.UP * h
	q.transform = Transform3D(Basis.IDENTITY, inicio)
	q.motion = dir * dn
	return maxf(0.0, espaco.cast_motion(q)[0]) * dn


func _resolver_fim() -> void:
	var espaco := get_world_3d().direct_space_state
	var dn := _dist_fim()
	var pivo := _pivo_alvo()
	var dir: Vector3 = _eixos()[0]
	var pts := _pontos_corpo()
	var melhor := [-1, DIST_MIN, 0.0]
	for h in ALTURAS_FIM:
		var d := _dist_segura(espaco, pivo, h, dir, dn)
		if d < 0.0:
			continue
		while d >= DIST_MIN - 0.01:
			var v := _visiveis(espaco, _posicao(pivo, d, h, dir), pts)
			if v > melhor[0]:
				melhor = [v, d, h]
			if v == pts.size():
				break
			d -= PASSO_APROX_FIM
		if melhor[0] == pts.size():
			break
	_alvo_dist = melhor[1]
	_alvo_alt = melhor[2]
	var seg := _dist_segura(espaco, pivo, alt, dir, dn)
	_limite = seg if seg >= 0.0 else DIST_MIN


func _atualizar_fim(dt: float) -> void:
	_fim_k = minf(1.0, _fim_k + dt * 0.9)
	_fim_yaw += dt * 0.03               # gira bem devagar
	var pivo_alvo := _pivo_alvo()
	_pivo = _pivo.lerp(pivo_alvo, minf(1.0, 3.0 * dt)) if _pivo_iniciado else pivo_alvo
	_pivo_iniciado = true
	if _alvo_dist < dist:
		dist = move_toward(dist, _alvo_dist, VEL_APROXIMAR * dt)
	else:
		dist = move_toward(dist, _alvo_dist, VEL_AFASTAR * dt)
	if dist > _limite + 0.15:
		dist = move_toward(dist, _limite, VEL_APROXIMAR * dt)
	alt = move_toward(alt, _alvo_alt, (4.0 if _alvo_alt > alt else 1.6) * dt)
	var pos := _posicao(_pivo, dist, alt, _eixos()[0])
	camera.global_position = pos
	if not pos.is_equal_approx(_pivo):
		camera.look_at(_pivo, Vector3.UP)
	# vencedor à direita da tela; a esquerda fica para o painel de resultado
	camera.h_offset = lerpf(0.0, -dist * 0.3, _fim_k)


func entrar_fim() -> void:
	if fim:
		return
	fim = true
	_fim_k = 0.0
	# enquadramento final: o vencedor de frente (puxado para o lado do centro da arena, para a câmera
	# não ficar atrás de um muro), deslocado para a direita da tela ao lado do painel
	var w := _vencedor()
	var frente := w.frente()
	var para_centro := -Vector3(w.global_position.x, 0.0, w.global_position.z)
	para_centro = para_centro.normalized() if para_centro.length() > 0.5 else Vector3.ZERO
	var oferta := (frente + para_centro * 0.7)
	oferta = oferta.normalized() if oferta.length() > 0.1 else frente
	# a câmera fica em pivô + oferta; o olhar aponta para -oferta
	_fim_yaw = atan2(oferta.x, oferta.z)
