class_name Bot
extends RefCounted
## Oponente controlado pelo computador (treino e testes). Usa a mesma Entrada de um jogador.

var eu: Lutador
var dificuldade := 0.6
var _espera := 0.0
var _lado := 1.0
var _troca_lado := 0.0
var _mirando_chuva := false
var rng := RandomNumberGenerator.new()
## Percepção: a nuvem da Bomba de Fumaça bloqueia a visão entre o bot e o alvo. Sem visão, o bot não
## atualiza a mira com a posição real: investiga o último ponto em que viu o alvo e só volta a rastreá-lo
## quando recupera a linha de visão.
var _alvo_visto := Vector3.ZERO
var _tem_visto := false
var _sem_ver := 0.0


var _alvo_lento := Vector3.INF
var _yaw_bot := NAN
var _erro := 0.0
var _erro_alvo := 0.0
var _erro_t := 0.0

func configurar(l: Lutador, dif: float) -> void:
	eu = l
	dificuldade = dif
	rng.seed = 1234 + l.indice


func resetar() -> void:
	_espera = 0.6
	_mirando_chuva = false
	_tem_visto = false
	_sem_ver = 0.0


func pensar(dt: float) -> void:
	var e := eu.entrada
	var o := eu.oponente
	e.mover = Vector2.ZERO
	if o == null or eu.morto or o.morto:
		return
	var viu := not ObjetoTanuki.bloqueia(eu.centro(), o.centro())
	var alvo: Vector3
	if viu:
		_alvo_visto = o.global_position
		_tem_visto = true
		_sem_ver = 0.0
		var adianta := 0.6
		if eu.kit.id == "tanuki":
			# o tiro do Tanuki é lento (velocidade do kit) e tem 0,2 s de preparo: adianta pelo tempo real de voo
			var dd := o.global_position - eu.global_position
			dd.y = 0.0
			# o preparo que falta (não o total: a mira segue sendo atualizada até o tiro sair)
			var hab := eu.kit.hab(0)
			var prep := hab.preparo
			if eu.acao != "" and eu.fase == "preparo":
				hab = eu.kit.hab(eu.dados.get("i", 0))
				prep = maxf(0.0, hab.preparo - eu.acao_t)
			adianta = prep + dd.length() / maxf(hab.velocidade, 1.0)
		alvo = o.global_position + Vector3(o.velocity.x, 0, o.velocity.z) * adianta
	else:
		_sem_ver += dt
		if not _tem_visto:
			e.mover = Vector2.ZERO
			return
		alvo = _alvo_visto
	# mira humana: o bot acompanha o alvo com atraso de reação, gira a "câmera" com velocidade limitada e
	# erra um pouco para o lado (menos na dificuldade alta). Sem isso ele mirava perfeito e na hora.
	var k := 1.0 - exp(-dt * lerpf(5.0, 12.0, dificuldade))
	_alvo_lento = alvo if _alvo_lento == Vector3.INF else _alvo_lento.lerp(alvo, k)
	var d := _alvo_lento - eu.global_position
	d.y = 0
	var dist := (alvo - eu.global_position).slide(Vector3.UP).length() - o.kit.raio - eu.kit.raio
	_erro_t -= dt
	if _erro_t <= 0.0:
		_erro_t = rng.randf_range(0.3, 0.8)
		_erro_alvo = rng.randf_range(-1.0, 1.0) * lerpf(0.9, 0.3, dificuldade)    # metros para o lado
	_erro = move_toward(_erro, _erro_alvo, dt * 1.5)
	var desejado := atan2(-d.x, -d.z) + atan2(_erro, maxf(d.length(), 1.0))
	if is_nan(_yaw_bot):
		_yaw_bot = desejado
	_yaw_bot = rotate_toward(_yaw_bot, desejado, deg_to_rad(lerpf(180.0, 400.0, dificuldade)) * dt)
	e.yaw_camera = _yaw_bot
	e.mira = eu.global_position + (_alvo_lento - eu.global_position).rotated(Vector3.UP, angle_difference(atan2(-d.x, -d.z), _yaw_bot))
	e.mira.y = _alvo_lento.y
	if eu.kit.id == "tanuki":
		# os tiros do Tanuki voam em linha reta até o ponto da mira: mira no peito, não nos pés (senão vão ao chão)
		e.mira = e.mira + Vector3.UP * (o.centro().y - o.global_position.y)
	_troca_lado -= dt
	if _troca_lado <= 0.0:
		_troca_lado = rng.randf_range(0.5, 1.4) if eu.kit.id == "tanuki" else rng.randf_range(1.2, 2.8)
		_lado = -_lado
	var ideal := 1.2
	match eu.kit.id:
		"arqueiro": ideal = 9.0
		"golem": ideal = 1.4
		"kabuto": ideal = 1.0
		"tanuki": ideal = 8.0
		"saru": ideal = 2.3      # limite do combo; recua para o meio-alcance do Bastão Extensível quando ferido
	if eu.acao == "fogo":
		e.mover = Vector2(0, 1)   # mira o avanço no oponente
		return
	if not viu:
		# sem visão: vai até o último ponto visto por alguns segundos, depois fica parado
		if _sem_ver < 3.0 and dist > ideal + 0.8:
			e.mover = Vector2(0, 1)
		else:
			e.mover = Vector2.ZERO
	elif dist > ideal + 0.8:
		e.mover = Vector2(_lado * 0.35, 1.0)
	elif dist < ideal - (2.0 if eu.kit.id == "tanuki" else 2.5):
		e.mover = Vector2(_lado * 0.6, -1.0)
	else:
		e.mover = Vector2(_lado, 0.0)
	_espera -= dt
	if _espera > 0.0 or eu.acao != "":
		return
	var acao := _escolher(dist, viu)
	if acao >= 0:
		e.pressionado |= 1 << acao
		_espera = lerpf(0.9, 0.25, dificuldade) + rng.randf_range(0.0, 0.35)
		if eu.kit.id == "saru" and acao == 0:
			_espera = lerpf(0.4, 0.08, dificuldade) + rng.randf_range(0.0, 0.12)
		if eu.kit.id == "tanuki":
			# atirador: o tiro básico sai assim que a recarga (0,6 s) permite; as outras ações respiram menos
			_espera = lerpf(0.35, 0.05, dificuldade) + rng.randf_range(0.0, 0.1)


## Saru: reação humana — só percebe um golpe depois de `_reacao` s de preparo visível, e às vezes erra.
func _reacao() -> float:
	return lerpf(0.32, 0.14, dificuldade)


## Projétil inimigo visível vindo na direção do bot, a poucos metros (flechas da partida).
func _projetil_vindo() -> bool:
	for p in eu.partida._proj:
		if p["tipo"] != "flecha" or int(p["dono"]) == eu.indice:
			continue
		var rel: Vector3 = eu.centro() - (p["pos"] as Vector3)
		var v: Vector3 = p["vel"]
		if rel.length() < 9.0 and v.normalized().dot(rel.normalized()) > 0.97:
			return true
	return false


## Saru: está dentro de uma área anunciada do oponente (ultimate do Saru, Chuva de Flechas, golpe carregado)?
func _em_aviso(viu: bool) -> bool:
	var o := eu.oponente
	if viu and o.kit.id == "saru" and o.acao == SaruCombate.ULT and o.fase == "preparo":
		return SaruCombate.zona_ult(o, eu, Vector3(o.dados.get("dir", o.frente())), float(o.dados.get("alcance", 8.0))) != ""
	if viu and o.acao == "ultimate" and o.fase == "preparo" and eu.dist_oponente() < o.kit.h4.alcance + 0.5:
		return true
	for p in eu.partida._proj:
		if p["tipo"] == "chuva" and int(p["dono"]) != eu.indice:
			var d: Vector3 = eu.global_position - (p["pos"] as Vector3)
			d.y = 0.0
			if d.length() < float(p["raio"]) + 0.5:
				return true
	return false


func _escolher_saru(dist: float, viu: bool, acao_o: String, fase_o: String, atordoado_o: float) -> int:
	var e := eu.entrada
	var o := eu.oponente
	var P: ParametrosSaru = eu.kit.parametros
	# fugir de área anunciada: salto lateral (validado pelo próprio salto)
	if _pronto(3) and _em_aviso(viu) and rng.randf() < 0.55 + 0.4 * dificuldade:
		e.mover = Vector2(_lado, -0.3)
		return 3
	# defesa: projétil visível vindo, ou golpe frontal em preparo à vista (depois do tempo de reação)
	if _pronto(1) and viu:
		var golpe := acao_o != "" and fase_o == "preparo" and o.acao_t >= _reacao() and dist < 3.5 \
			and (acao_o in Lutador.GOLPES_CORPO or acao_o.begins_with("saru_combo") or acao_o == SaruCombate.EXT)
		var tiro := _projetil_vindo()
		if (golpe or tiro) and rng.randf() < 0.35 + 0.5 * dificuldade:
			return 1
	# ultimate: alvo comprometido (atordoado, em recuperação ou canalizando) dentro da faixa
	if _pronto(4) and viu and dist < P.ult_alcance - 0.8:
		var preso := atordoado_o > 0.4 or fase_o in ["recuperando", "recuperacao", "recolher", "freada"] \
			or (acao_o in ["chuva", "ultimate", "agua", "quitina", "Bomba_Invisivel_Colocar"])
		if preso or rng.randf() < 0.04:
			return 4
	# Bastão Extensível: alvo no corredor de meio alcance, ainda mais se está se afastando ou chegando rápido
	if _pronto(2) and viu and dist > 2.6 and dist < P.q_alcance - 0.4:
		var rel := o.global_position - eu.global_position
		rel.y = 0.0
		var radial := Vector3(o.velocity.x, 0, o.velocity.z).dot(rel.normalized())
		if absf(radial) > 2.0 or rng.randf() < 0.3:
			return 2
	# salto: fecha distância de longe ou escapa quando ferido e colado
	if _pronto(3) and viu:
		if dist > 6.0 and dist < 10.0 and rng.randf() < 0.25:
			e.mover = Vector2(_lado * 0.3, 1.0)
			return 3
		if dist < 1.6 and eu.vida < eu.kit.vida * 0.4 and rng.randf() < 0.3:
			e.mover = Vector2(_lado, -1.0)
			return 3
	# combo: no alcance e de frente (o próprio ataque gira para a mira no início de cada etapa)
	if viu and dist < P.combo_alcance[clampi(eu.combo_prox - 1, 0, 2)] - 0.1:
		return 0
	return -1


func _pronto(i: int) -> bool:
	return eu.cd[i] <= 0.0


func _escolher(dist: float, viu := true) -> int:
	var o := eu.oponente
	# sem visão o bot não sabe o que o alvo está fazendo: só age pela distância ao último ponto
	var acao_o: String = o.acao if viu else ""
	var fase_o: String = o.fase if viu else ""
	var atordoado_o: float = o.atordoado_t if viu else 0.0
	var lento_o: float = o.lento_t if viu else 0.0
	var opor := acao_o != "" and fase_o == "preparo"
	match eu.kit.id:
		"pantera":
			if acao_o == "investida" and fase_o == "recuperando" and dist < 3.0 and _pronto(4):
				return 4
			if _pronto(4) and dist < 2.5 and (atordoado_o > 0.3 or rng.randf() < 0.15):
				return 4
			if _pronto(3) and opor and dist < 4.0 and rng.randf() < dificuldade:
				return 3
			if _pronto(2) and dist < 1.4:
				return 2
			if _pronto(1) and dist > 3.0 and dist < 8.5 and rng.randf() < 0.5:
				return 1
			if dist < 2.1:
				return 0
		"golem":
			if eu.elemento == 0 and eu.cd_fortificar <= 0.0:
				eu.entrada.pressionado |= 1 << (Lutador.BIT_FORTIFICAR + rng.randi_range(0, 3))
			if _pronto(4) and dist < 7.0 and eu.vida < eu.kit.vida * 0.6:
				return 4
			if _pronto(1) and dist < 2.0:
				return 1
			if _pronto(2) and dist < 2.4:
				return 2
			if _pronto(3) and dist > 3.0 and dist < 12.0:
				return 3
			if dist < 2.5:
				return 0
		"kabuto":
			if _pronto(3) and opor and dist < 4.0 and rng.randf() < dificuldade:
				return 3          # Quitina Firme contra golpe vindo
			if _pronto(4) and dist > 2.0 and dist < 8.0 and (atordoado_o > 0.2 or rng.randf() < 0.25):
				return 4
			if _pronto(2) and dist < 1.8:
				return 2
			if _pronto(1) and dist > 2.0 and dist < 6.0:
				return 1          # Tachiai fecha a distância
			if dist < 2.0:
				return 0
		"tanuki":
			var e := eu.entrada
			var ate := eu.oponente.global_position - eu.global_position
			ate.y = 0.0
			var perto := ate.normalized()
			# Botas com Mola: foge de quem encosta (a arrancada vai na direção da câmera, então vira para trás)
			if _pronto(3) and dist < 3.8 and eu.is_on_floor() and (atordoado_o <= 0.0) and rng.randf() < 0.8 + 0.2 * dificuldade:
				e.yaw_camera = atan2(perto.x, perto.z)
				return 3
			# Bomba Invisível: planta quando o rival está perto (ela exige piso válido; senão o Lutador recusa)
			if _pronto(4) and dist < 7.0 and rng.randf() < 0.9:
				return 4
			# Bomba de Fumaça: quando machucado, joga entre os dois para quebrar a visão
			if _pronto(1) and eu.vida < eu.kit.vida * 0.55 and dist > 2.0 and dist < 13.0:
				e.mira = eu.global_position + perto * 2.2
				return 1
			if _pronto(2) and dist > 2.0 and dist < 14.0:
				return 2
			if _pronto(0) and dist < 13.5:
				return 0
		"saru":
			return _escolher_saru(dist, viu, acao_o, fase_o, atordoado_o)
		"arqueiro":
			if _pronto(3) and dist < 3.0:
				return 3
			if _pronto(2) and dist < 1.4:
				return 2
			if _pronto(4) and dist < 15.0 and (lento_o > 0.0 or atordoado_o > 0.0 or rng.randf() < 0.2):
				return 4
			if _pronto(1) and dist < 14.0 and rng.randf() < 0.5:
				return 1
			if dist < 30.0:
				return 0
	return -1
