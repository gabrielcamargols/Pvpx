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


func configurar(l: Lutador, dif: float) -> void:
	eu = l
	dificuldade = dif
	rng.seed = 1234 + l.indice


func resetar() -> void:
	_espera = 0.6
	_mirando_chuva = false


func pensar(dt: float) -> void:
	var e := eu.entrada
	var o := eu.oponente
	e.mover = Vector2.ZERO
	if o == null or eu.morto or o.morto:
		return
	var d := o.global_position - eu.global_position
	d.y = 0
	var dist := d.length() - o.kit.raio - eu.kit.raio
	e.yaw_camera = atan2(-d.x, -d.z)
	e.mira = o.global_position + Vector3(o.velocity.x, 0, o.velocity.z) * 0.6
	_troca_lado -= dt
	if _troca_lado <= 0.0:
		_troca_lado = rng.randf_range(1.2, 2.8)
		_lado = -_lado
	var ideal := 1.2
	match eu.kit.id:
		"arqueiro": ideal = 9.0
		"golem": ideal = 1.4
		"kabuto": ideal = 1.0
	if eu.acao == "fogo":
		e.mover = Vector2(0, 1)   # mira o avanço no oponente
		return
	if dist > ideal + 0.8:
		e.mover = Vector2(_lado * 0.35, 1.0)
	elif dist < ideal - 2.5:
		e.mover = Vector2(_lado * 0.6, -1.0)
	else:
		e.mover = Vector2(_lado, 0.0)
	_espera -= dt
	if _espera > 0.0 or eu.acao != "":
		return
	var acao := _escolher(dist)
	if acao >= 0:
		e.pressionado |= 1 << acao
		_espera = lerpf(0.9, 0.25, dificuldade) + rng.randf_range(0.0, 0.35)


func _pronto(i: int) -> bool:
	return eu.cd[i] <= 0.0


func _escolher(dist: float) -> int:
	var o := eu.oponente
	var opor := o.acao != "" and o.fase == "preparo"
	match eu.kit.id:
		"pantera":
			if o.acao == "investida" and o.fase == "recuperando" and dist < 3.0 and _pronto(4):
				return 4
			if _pronto(4) and dist < 2.5 and (o.atordoado_t > 0.3 or rng.randf() < 0.15):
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
			if _pronto(4) and dist > 2.0 and dist < 8.0 and (o.atordoado_t > 0.2 or rng.randf() < 0.25):
				return 4
			if _pronto(2) and dist < 1.8:
				return 2
			if _pronto(1) and dist > 2.0 and dist < 6.0:
				return 1          # Tachiai fecha a distância
			if dist < 2.0:
				return 0
		"arqueiro":
			if _pronto(3) and dist < 3.0:
				return 3
			if _pronto(2) and dist < 1.4:
				return 2
			if _pronto(4) and dist < 15.0 and (o.lento_t > 0.0 or o.atordoado_t > 0.0 or rng.randf() < 0.2):
				return 4
			if _pronto(1) and dist < 14.0 and rng.randf() < 0.5:
				return 1
			if dist < 30.0:
				return 0
	return -1
