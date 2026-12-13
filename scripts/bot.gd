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
			adianta = 0.2 + dd.length() / eu.kit.hab(0).velocidade
		alvo = o.global_position + Vector3(o.velocity.x, 0, o.velocity.z) * adianta
	else:
		_sem_ver += dt
		if not _tem_visto:
			e.mover = Vector2.ZERO
			return
		alvo = _alvo_visto
	var d := alvo - eu.global_position
	d.y = 0
	var dist := d.length() - o.kit.raio - eu.kit.raio
	e.yaw_camera = atan2(-d.x, -d.z)
	e.mira = alvo
	if eu.kit.id == "tanuki":
		# os tiros do Tanuki voam em linha reta até o ponto da mira: mira no peito, não nos pés (senão vão ao chão)
		e.mira = alvo + Vector3.UP * (o.centro().y - o.global_position.y)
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
		if eu.kit.id == "tanuki":
			# atirador: o tiro básico sai assim que a recarga (0,6 s) permite; as outras ações respiram menos
			_espera = lerpf(0.35, 0.05, dificuldade) + rng.randf_range(0.0, 0.1)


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
