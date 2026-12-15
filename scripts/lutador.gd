class_name Lutador
extends CharacterBody3D
## Um combatente. A simulação só roda em quem tem autoridade (partida local ou host).
## No cliente de rede, o estado chega pronto por snapshot e só o visual é atualizado.

signal morreu(quem: Lutador)
signal objeto_tanuki(no: Node3D)

const GRAVIDADE := 24.0
const BIT_FORTIFICAR := 5   # bits 5..8 = fortificar elemento 1..4 (Golem)

class Entrada:
	var mover := Vector2.ZERO        # x = direita, y = frente (relativo à câmera)
	var yaw_camera := 0.0            # direção da câmera (movimento relativo a ela)
	var yaw_mira := 0.0              # direção de ataque (mira fixa no centro da tela)
	var pressionado := 0             # bits: 0 ataque, 1..4 habilidades, 5..8 fortificar
	var mira := Vector3.ZERO         # ponto no chão (Chuva de Flechas)

var kit: Kit
var indice := 0
var partida: Node
var oponente: Lutador
var visual: VisualBase
var autoridade := true

var vida := 100.0
var cd: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
var cd_fortificar := 0.0
var acao := ""
var acao_t := 0.0
var fase := ""
var dados := {}
var atordoado_t := 0.0
var lento_t := 0.0
var lento_fator := 0.0
var bonus_t := 0.0
var bonus_fator := 0.0
var agarrado_por: Lutador = null
var elemento := 0            # Golem: 0 nenhum, 1 Terra, 2 Ar, 3 Água, 4 Fogo
var hit_t := 0.0
var morto := false
var yaw := 0.0
var entrada := Entrada.new()
var velocidade_vis := 0.0    # 0..1, para animação
var impulso_radial := Vector3.ZERO
var pes_inicio_passo := Vector3.ZERO
var apoiado_inicio_passo := false
var no_ar := false
var estatisticas := {"acoes": {}, "acertos": {}}
# Saru: passiva Ritmo Marcial, janela do combo e o comando recebido neste passo (buffer do combo)
var ritmo := 0
var ritmo_t := 0.0
var combo_prox := 1
var combo_janela := 0.0
var _press := 0
# empurrão por distância (golpes do Saru): percorre desloc_resto em DESLOC_T, colidindo com o cenário
var desloc_resto := Vector3.ZERO
var desloc_vel := 0.0
const DESLOC_T := 0.15

## Golpes corpo a corpo que uma defesa frontal (Saru) pode reduzir. Agarrões, áreas e projéteis ficam de fora.
const GOLPES_CORPO := ["espada", "investida", "cabo", "cabo_preciso", "ultimate", "soco", "tsuppari", "tachiai", "adaga",
	"saru_combo1", "saru_combo2", "saru_combo3", "saru_q"]

var _colisao: CollisionShape3D


func configurar(k: Kit, idx: int, p: Node) -> void:
	kit = k
	indice = idx
	partida = p
	name = "Lutador%d" % (idx + 1)
	collision_layer = 2
	collision_mask = 1 | 2 | 4
	floor_snap_length = 0.3
	_colisao = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = k.raio
	cap.height = maxf(k.altura, k.raio * 2.0 + 0.01)
	_colisao.shape = cap
	_colisao.position.y = cap.height * 0.5
	add_child(_colisao)
	if k.visual:
		visual = k.visual.instantiate()
	else:
		visual = VisualBase.new()
	add_child(visual)
	visual.configurar(self)


func reiniciar(pos: Vector3, y: float) -> void:
	global_position = pos
	yaw = y
	rotation.y = y
	vida = kit.vida
	impulso_radial = Vector3.ZERO
	for i in cd.size():
		cd[i] = 0.0
	cd_fortificar = 0.0
	acao = ""; acao_t = 0.0; fase = ""; dados = {}
	atordoado_t = 0.0; lento_t = 0.0; bonus_t = 0.0
	agarrado_por = null
	elemento = 0
	hit_t = 0.0
	morto = false
	velocity = Vector3.ZERO
	entrada = Entrada.new()
	estatisticas = {"acoes": {}, "acertos": {}}
	ritmo = 0; ritmo_t = 0.0; combo_prox = 1; combo_janela = 0.0
	desloc_resto = Vector3.ZERO
	_sincronizar_excecao()


func frente() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


func direita() -> Vector3:
	return Vector3(cos(yaw), 0.0, -sin(yaw))


func centro() -> Vector3:
	return global_position + Vector3.UP * kit.altura * 0.55


func carga() -> float:
	## 0..1 durante o preparo da ação atual (para indicadores visuais).
	if acao == "":
		return 0.0
	var h := _hab_da_acao()
	if h == null or h.preparo <= 0.0:
		return 1.0
	return clampf(acao_t / h.preparo, 0.0, 1.0)


func _hab_da_acao() -> Habilidade:
	if dados.has("i"):
		return kit.hab(dados["i"])
	return null


# ------------------------------------------------------------------ simulação

func simular(dt: float) -> void:
	pes_inicio_passo = global_position
	apoiado_inicio_passo = is_on_floor() and agarrado_por == null
	cd_fortificar = maxf(0.0, cd_fortificar - dt)
	for i in cd.size():
		cd[i] = maxf(0.0, cd[i] - dt)
	hit_t = maxf(0.0, hit_t - dt)
	lento_t = maxf(0.0, lento_t - dt)
	bonus_t = maxf(0.0, bonus_t - dt)
	var pressionado := entrada.pressionado
	entrada.pressionado = 0
	_press = pressionado
	if kit.id == "saru":
		SaruCombate.passo_passivo(self, dt)

	if agarrado_por != null:
		if acao == "Bomba_Invisivel_Colocar": terminar_acao()
		velocity = Vector3.ZERO
		return   # quem agarrou controla a posição
	if morto:
		velocity.x = move_toward(velocity.x, 0.0, 20.0 * dt)
		velocity.z = move_toward(velocity.z, 0.0, 20.0 * dt)
		_gravidade_e_mover(dt)
		return
	if atordoado_t > 0.0:
		atordoado_t -= dt
		velocity.x = move_toward(velocity.x, 0.0, 25.0 * dt)
		velocity.z = move_toward(velocity.z, 0.0, 25.0 * dt)
		_gravidade_e_mover(dt)
		return

	# fortificação elemental (Golem): ação distinta do uso da habilidade
	for e in range(1, 5):
		if pressionado & (1 << (BIT_FORTIFICAR + e - 1)):
			fortificar(e)

	if acao != "":
		acao_t += dt
		_tick_acao(dt)
	else:
		_mover_livre(dt, 1.0)
		for i in range(0, 5):
			if pressionado & (1 << i):
				if tentar(i):
					break
	_gravidade_e_mover(dt)


## Saru: exceção de colisão com o oponente só enquanto o salto passa por cima dele. Recalculada todo passo a
## partir do estado, então interrupção, morte ou reinício desfazem a exceção sozinhos.
var _excecao: Lutador = null

func _sincronizar_excecao() -> void:
	var quer := kit.id == "saru" and oponente != null and SaruCombate.atravessa_lutadores(self)
	if quer and _excecao == null:
		_excecao = oponente
		add_collision_exception_with(_excecao)
		_excecao.add_collision_exception_with(self)
	elif not quer and _excecao != null:
		if is_instance_valid(_excecao):
			remove_collision_exception_with(_excecao)
			_excecao.remove_collision_exception_with(self)
		_excecao = null


func _gravidade_e_mover(dt: float) -> void:
	if _excecao != null or (kit.id == "saru" and acao == SaruCombate.SALTO):
		_sincronizar_excecao()
	if desloc_resto.length_squared() > 1e-8:
		_deslocar_empurrao(dt)
	# O empurrão radial também desloca um alvo que entrou correndo contra a bomba.
	if not impulso_radial.is_zero_approx():
		var rumo := impulso_radial.normalized()
		velocity += rumo * maxf(0., impulso_radial.length() - velocity.dot(rumo))
		impulso_radial = impulso_radial.move_toward(Vector3.ZERO, 54. * dt)
	if not is_on_floor():
		velocity.y -= GRAVIDADE * dt
	elif velocity.y < 0.0:
		velocity.y = 0.0
	move_and_slide()
	no_ar = not is_on_floor()
	rotation.y = yaw
	velocidade_vis = clampf(Vector2(velocity.x, velocity.z).length() / maxf(0.1, kit.velocidade), 0.0, 1.5)


## Empurrão com distância exata (no máximo desloc_resto), parando em muros e lutadores.
func _deslocar_empurrao(dt: float) -> void:
	if agarrado_por != null:
		desloc_resto = Vector3.ZERO
		return
	var mover := desloc_resto.limit_length(desloc_vel * dt)
	desloc_resto -= mover
	for _k in 3:
		if mover.length_squared() < 1e-10:
			break
		var col := move_and_collide(mover)
		if col == null:
			break
		var n := col.get_normal()
		if absf(n.y) >= 0.5:
			mover = col.get_remainder().slide(n)
			continue
		desloc_resto = Vector3.ZERO      # bateu em parede ou lutador
		break


func _mult_vel() -> float:
	var m := 1.0
	if lento_t > 0.0:
		m *= 1.0 - lento_fator
	if bonus_t > 0.0:
		m *= 1.0 + bonus_fator
	return m


func _dir_entrada() -> Vector3:
	var m := entrada.mover
	if m.length() > 1.0:
		m = m.normalized()
	return Vector3(m.x, 0.0, -m.y).rotated(Vector3.UP, entrada.yaw_camera)


func _mover_livre(dt: float, fator: float, virar := true) -> void:
	var dir := _dir_entrada()
	var alvo := dir * kit.velocidade * _mult_vel() * fator
	var acel := 40.0 if dir.length() > 0.05 else 30.0
	velocity.x = move_toward(velocity.x, alvo.x, acel * dt)
	velocity.z = move_toward(velocity.z, alvo.z, acel * dt)
	if virar and dir.length() > 0.1:
		yaw = lerp_angle(yaw, atan2(-dir.x, -dir.z), minf(1.0, 14.0 * dt))


func _parar(dt: float, forca := 30.0) -> void:
	velocity.x = move_toward(velocity.x, 0.0, forca * dt)
	velocity.z = move_toward(velocity.z, 0.0, forca * dt)


func _mirar_camera() -> void:
	yaw = entrada.yaw_mira


func _iniciar(nome: String, i: int, f := "preparo") -> void:
	acao = nome
	acao_t = 0.0
	fase = f
	dados = {"i": i}
	var c: Dictionary = estatisticas["acoes"]
	c[nome] = int(c.get(nome, 0)) + 1


func _fase(f: String) -> void:
	fase = f
	dados["t0"] = acao_t


func _t_fase() -> float:
	return acao_t - float(dados.get("t0", 0.0))


func terminar_acao() -> void:
	acao = ""
	acao_t = 0.0
	fase = ""
	if dados.has("alvo") and is_instance_valid(dados["alvo"]):
		var alvo: Lutador = dados["alvo"]
		if alvo.agarrado_por == self:
			alvo.agarrado_por = null
	dados = {}


func _registrar_acerto(nome: String) -> void:
	var c: Dictionary = estatisticas["acertos"]
	c[nome] = int(c.get(nome, 0)) + 1


## Tenta usar a ação i (0 = básico). Retorna true se começou.
func tentar(i: int) -> bool:
	var h := kit.hab(i)
	if h == null or cd[i] > 0.0 or acao != "":
		return false
	if kit.id=="tanuki" and i==3 and not is_on_floor():return false
	if kit.id == "tanuki" and i == 4 and preload("res://personagens/tanuki/armadilha.gd").piso_valido(self) == null: return false
	cd[i] = h.recarga
	match kit.id:
		"saru":
			SaruCombate.iniciar(self, i)
		"tanuki":
			_iniciar(h.nome,i)
			velocity.x=0.0
			velocity.z=0.0
			if i==3:
				# Botas com Mola: a direção horizontal é travada na mira da câmera ao acionar
				_mirar_camera()
				dados["dir"]=frente().normalized()
				dados["resta"]=h.alcance
				dados["ricochetes"]=0
			elif i == 4:
				fase = "plantando"
			else:
				_mirar_camera()
			rotation.y=yaw
		"pantera":
			match i:
				0: _mirar_camera(); _iniciar("espada", i)
				1: _mirar_camera(); _iniciar("investida", i)
				2: _mirar_camera(); _iniciar("cabo", i)
				3:
					_mirar_camera()
					_iniciar("esquiva", i, "salto")
					var lado := signf(entrada.mover.x)
					if lado == 0.0:
						lado = 1.0
					dados["dir"] = direita() * lado
				4: _mirar_camera(); _iniciar("ultimate", i)
		"golem":
			match i:
				0: _mirar_camera(); _iniciar("soco", i)
				1: _mirar_camera(); _iniciar("terra", i)
				2: _iniciar("ar", i, "giro")
				3: _mirar_camera(); _iniciar("agua", i)
				4:
					_mirar_camera()
					_iniciar("fogo", i, "berserk")
					dados["dur"] = h.duracao * (1.3 if elemento == 4 else 1.0)
		"kabuto":
			match i:
				0: _mirar_camera(); _iniciar("tsuppari", i)
				1: _mirar_camera(); _iniciar("tachiai", i)
				2: _mirar_camera(); _iniciar("yorikiri", i)
				3: _iniciar("quitina", i, "firme")
				4: _mirar_camera(); _iniciar("yokozuna", i)
		"arqueiro":
			match i:
				0: _mirar_camera(); _iniciar("tiro", i)
				1: _mirar_camera(); _iniciar("triplo", i)
				2: _mirar_camera(); _iniciar("adaga", i)
				3:
					_iniciar("salto", i, "salto")
					var d := _dir_entrada()
					if d.length() < 0.1:
						d = -frente()
					dados["dir"] = d.normalized()
					velocity.y = 6.0
					partida.evento("arq_salto", {"pos": global_position})
				4:
					_mirar_camera()
					var m := entrada.mira
					if m == Vector3.ZERO:
						m = global_position + frente() * h.alcance * 0.6
					var off := m - global_position
					off.y = 0.0
					if off.length() > h.alcance:
						off = off.normalized() * h.alcance
					dados_mira = global_position + off
					dados_mira.y = 0.0
					if off.length() > 0.5:
						yaw = atan2(-off.x, -off.z)
					_iniciar("chuva", i)
					dados["mira"] = dados_mira
	return true

var dados_mira := Vector3.ZERO


func fortificar(e: int) -> void:
	if kit.id != "golem" or cd_fortificar > 0.0 or morto:
		return
	elemento = 0 if elemento == e else e
	cd_fortificar = kit.recarga_fortificar
	partida.evento("elemento", {"quem": indice, "elemento": elemento})


## Multiplicador de dano do Golem conforme o elemento ativo.
func mult(i: int) -> float:
	if kit.id != "golem" or elemento == 0 or i == 0:
		return 1.0
	return kit.mult_fortificado if elemento == i else kit.mult_enfraquecido


func fortificado(i: int) -> bool:
	return kit.id == "golem" and elemento == i


func no_cone(alcance: float, angulo: float, precisao := -1.0) -> bool:
	var o := oponente
	if o == null or o.morto:
		return false
	var d := o.global_position - global_position
	d.y = 0.0
	if absf(o.global_position.y - global_position.y) > 2.5:
		return false
	var dist := d.length() - o.kit.raio
	if dist > alcance:
		return false
	if d.length() < 0.05:
		return true
	var ang := rad_to_deg(frente().angle_to(d.normalized()))
	var lim := angulo * 0.5 if precisao < 0.0 else precisao
	# perto demais, o corpo do alvo cobre um ângulo maior
	lim += rad_to_deg(atan2(o.kit.raio, maxf(0.3, d.length()))) if precisao < 0.0 else 0.0
	return ang <= lim and linha_de_visao(o)


## Raio no mundo (camada 1: muros e coberturas) entre os dois. Chamado no passo de física.
func linha_de_visao(o: Lutador) -> bool:
	var espaco := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(centro(), o.centro(), 1)
	return espaco.intersect_ray(q).is_empty()


func dist_oponente() -> float:
	if oponente == null:
		return INF
	var d := oponente.global_position - global_position
	d.y = 0.0
	return d.length() - oponente.kit.raio - kit.raio


func _tick_tanuki(dt: float) -> void:
	var i:=int(dados["i"])
	var h:=kit.hab(i)
	var fim: float=[13.,31.,31.,11.,18.][i]/30.
	if i==3:
		_tick_botas(dt, h)
		return
	elif i == 4:
		if acao_t + .000001 >= h.preparo and not dados.get("soltou",false):
			dados["soltou"] = true
			var ponto = preload("res://personagens/tanuki/armadilha.gd").piso_valido(self)
			if ponto == null:
				terminar_acao()
				return
			var bomba := preload("res://personagens/tanuki/armadilha.gd").new()
			partida.add_child(bomba)
			bomba.add_to_group("objetos_tanuki")
			objeto_tanuki.emit(bomba)
			bomba.armar(self,ponto)
			fase = "recuperacao"
	elif acao_t+.000001>=h.preparo and not dados.get("soltou",false):
		dados["soltou"]=true
		var origem: Vector3=visual.call("ponto_soltura",acao)
		var mira:=origem+frente()*h.alcance
		if entrada.mira!=Vector3.ZERO:mira=entrada.mira
		var proj:=preload("res://personagens/tanuki/objeto.gd").new()
		partida.add_child(proj)
		proj.add_to_group("objetos_tanuki")
		proj.iniciar(self,i,origem,mira)
		objeto_tanuki.emit(proj)
	if acao_t+.000001>=fim:terminar_acao()


const BOTAS_FREADA := 0.25        # s da fase de freada (pose), depois que a distância acaba
const BOTAS_FREIO := 1.2          # m restantes em que a freada começa a desacelerar
const BOTAS_RICOCHETE := 0.12     # s em que a fase "ricochete" fica visível (pose e faísca sincronizadas)
const BOTAS_DECAIMENTO := 16.0    # 1/s: velocidade = decaimento * distância restante (para suave no fim)
const BOTAS_DURACAO_MAX := 1.2    # trava de segurança da habilidade


## Botas com Mola (h3 do Tanuki): compressão, arrancada na direção travada da mira, um ricochete
## na primeira parede ou cobertura sólida e freada. h.alcance é o trajeto total, antes e depois do rebote.
## Um segundo obstáculo ou um oponente encerram a habilidade sem ricochete. Oponentes não são pontos de rebote.
func _tick_botas(dt: float, h: Habilidade) -> void:
	if fase == "preparo":
		velocity = Vector3.ZERO
		if acao_t >= h.preparo:
			_fase("arrancada")
		return
	if acao_t >= BOTAS_DURACAO_MAX:
		terminar_acao()
		return
	var resta := float(dados["resta"])
	if dados.get("parado", false) or resta <= 0.005:
		if fase != "freada":
			_parar_botas()
		if _t_fase() >= BOTAS_FREADA:
			terminar_acao()
		return
	if fase == "ricochete" and _t_fase() >= BOTAS_RICOCHETE:
		_fase("arrancada")
	if fase == "arrancada" and resta <= BOTAS_FREIO:
		_fase("freada")
	var v := minf(h.velocidade, resta * BOTAS_DECAIMENTO)
	var mover := Vector3(dados["dir"]) * minf(v * dt, resta)
	for _k in 3:
		if mover.length_squared() < 1e-10:
			break
		var col := move_and_collide(mover)
		if col == null:
			dados["resta"] = float(dados["resta"]) - mover.length()
			break
		dados["resta"] = float(dados["resta"]) - col.get_travel().length()
		var rem := col.get_remainder()
		var n := col.get_normal()
		if col.get_collider() is Lutador:
			dados["parado"] = true
			break
		if absf(n.y) >= 0.5:
			# chão ou rampa: desliza ao longo da superfície, sem ricochete
			mover = rem.slide(n)
			continue
		if int(dados["ricochetes"]) > 0:
			# segundo obstáculo: encerra a habilidade
			dados["parado"] = true
			break
		# primeira parede ou cobertura sólida: reflete a direção pela normal horizontal
		dados["ricochetes"] = 1
		var nh := Vector3(n.x, 0.0, n.z).normalized()
		var d: Vector3 = Vector3(dados["dir"])
		dados["dir"] = (d - 2.0 * d.dot(nh) * nh).normalized()
		mover = rem - 2.0 * rem.dot(nh) * nh
		dados["contato"] = col.get_position()
		_fase("ricochete")
	if float(dados["resta"]) <= 0.005 and fase != "freada":
		_parar_botas()


func _parar_botas() -> void:
	velocity = Vector3.ZERO
	_fase("freada")


func _tick_acao(dt: float) -> void:
	if kit.id == "saru":
		SaruCombate.tick(self, dt)
		return
	if kit.id=="tanuki":
		_tick_tanuki(dt)
		return
	var h := _hab_da_acao()
	var t := acao_t
	match acao:
		# ---------------- PANTERA
		"espada", "soco", "adaga":
			_mover_livre(dt, 0.35, false)
			if fase == "preparo" and t >= h.preparo:
				_fase("golpe")
				if kit.id == "arqueiro":
					partida.evento("arq_adaga", {"pos": global_position + Vector3.UP * 0.9 + frente() * 0.9, "dir": frente()})
				if no_cone(h.alcance, h.angulo):
					_acertar(oponente, h.dano * mult(0), acao, {"empurrao": frente() * 3.0})
			if t >= h.duracao:
				terminar_acao()
		"investida":
			if fase == "preparo":
				_parar(dt, 40.0)
				if t >= h.preparo:
					_fase("avanco")
			elif fase == "avanco":
				var v := frente() * (h.alcance / h.duracao)
				velocity.x = v.x; velocity.z = v.z
				if no_cone(1.1, h.angulo):
					_acertar(oponente, h.dano, "investida", {"empurrao": frente() * 9.0 + Vector3.UP * 3.0, "atordoar": 0.25})
					_fase("acertou")
				elif _t_fase() >= h.duracao:
					_fase("recuperando")   # errou: espada cravada, exposto
			elif fase == "acertou":
				_parar(dt, 60.0)
				if _t_fase() >= 0.3:
					terminar_acao()
			elif fase == "recuperando":
				_parar(dt, 45.0)
				if _t_fase() >= h.recuperacao:
					terminar_acao()
		"cabo":
			_parar(dt)
			if fase == "preparo" and t >= h.preparo:
				_fase("golpe")
				if no_cone(h.alcance, h.angulo):
					var preciso := no_cone(h.alcance, 0.0, h.extra)
					var ef := {"empurrao": frente() * 2.0}
					if preciso:
						ef["atordoar"] = h.atordoamento
					_acertar(oponente, h.dano, "cabo_preciso" if preciso else "cabo", ef)
			if t >= h.duracao:
				terminar_acao()
		"esquiva":
			var d: Vector3 = dados["dir"]
			var v := d * (h.alcance / h.duracao)
			velocity.x = v.x; velocity.z = v.z
			if t >= h.duracao:
				velocity.x *= 0.2; velocity.z *= 0.2
				terminar_acao()
		"ultimate":
			if fase == "preparo":
				_parar(dt)
				yaw = lerp_angle(yaw, entrada.yaw_mira, minf(1.0, 3.0 * dt))  # ajusta a mira devagar
				if t >= h.preparo:
					_fase("golpe")
					if no_cone(h.alcance, h.angulo):
						_acertar(oponente, h.dano, "ultimate", {"empurrao": frente() * 10.0 + Vector3.UP * 4.0, "atordoar": 0.4})
					partida.evento("impacto", {"pos": global_position + frente() * 2.0, "raio": h.alcance, "cor": Color(1, 0.3, 0.2)})
			elif _t_fase() >= h.duracao:
				terminar_acao()
		# ---------------- GOLEM
		"terra":
			if fase == "preparo":
				_parar(dt)
				if t >= h.preparo:
					if no_cone(h.alcance, h.angulo) and oponente.agarrado_por == null:
						dados["alvo"] = oponente
						oponente.agarrado_por = self
						oponente.terminar_acao()
						_fase("erguer")
						_registrar_acerto("terra_agarrou")
					else:
						_fase("recolher")   # errou: precisa recolher o braço
			elif fase == "erguer":
				var alvo: Lutador = dados["alvo"]
				var k := clampf(_t_fase() / 0.45, 0.0, 1.0)
				alvo.global_position = global_position + frente() * (kit.raio + alvo.kit.raio + 0.3) + Vector3.UP * (2.2 * sin(k * PI * 0.5))
				alvo.velocity = Vector3.ZERO
				if k >= 1.0:
					_fase("bater")
			elif fase == "bater":
				var alvo2: Lutador = dados["alvo"]
				var k2 := clampf(_t_fase() / 0.15, 0.0, 1.0)
				var base := global_position + frente() * (kit.raio + alvo2.kit.raio + 0.4)
				alvo2.global_position = base + Vector3.UP * (2.2 * (1.0 - k2))
				if k2 >= 1.0:
					alvo2.agarrado_por = null
					var at := h.atordoamento * (2.0 if fortificado(1) else 1.0)
					_acertar(alvo2, h.dano * mult(1), "terra", {"atordoar": at})
					partida.evento("impacto", {"pos": base, "raio": 1.6, "cor": Color(0.85, 0.6, 0.25)})
					dados.erase("alvo")
					_fase("fim")
			elif fase == "fim":
				_parar(dt)
				if _t_fase() >= 0.25:
					terminar_acao()
			elif fase == "recolher":
				_parar(dt)
				if _t_fase() >= h.recuperacao:
					terminar_acao()
		"ar":
			_mover_livre(dt, 0.45, false)
			yaw += dt * 14.0
			var raio := h.raio + (1.0 if fortificado(2) else 0.0)
			var prox := float(dados.get("prox", 0.0))
			if t >= prox:
				dados["prox"] = prox + h.extra
				if oponente and not oponente.morto and global_position.distance_to(oponente.global_position) - oponente.kit.raio <= raio:
					var fora := (oponente.global_position - global_position)
					fora.y = 0.0
					_acertar(oponente, h.dano * mult(2), "ar", {"empurrao": fora.normalized() * 3.5})
			if t >= h.duracao:
				yaw = entrada.yaw_mira
				terminar_acao()
		"agua":
			_parar(dt, 60.0)   # permanece no lugar
			if fase == "preparo" and t >= h.preparo:
				_fase("onda")
				partida.criar_onda(self, h, fortificado(3), mult(3))
			if t >= h.duracao:
				terminar_acao()
		"fogo":
			# Berserk: avança sem parar; o jogador só controla a direção
			var d2 := _dir_entrada()
			if d2.length() > 0.2:
				var alvo_yaw := atan2(-d2.x, -d2.z)
				yaw = rotate_toward(yaw, alvo_yaw, 2.6 * dt)
			var v2 := frente() * h.velocidade
			velocity.x = v2.x; velocity.z = v2.z
			var prox2 := float(dados.get("prox", 0.0))
			if t >= prox2 and oponente and not oponente.morto:
				var dist := global_position.distance_to(oponente.global_position) - oponente.kit.raio - kit.raio
				if dist <= h.raio:
					dados["prox"] = t + h.extra
					var lado := (oponente.global_position - global_position)
					lado.y = 0.0
					_acertar(oponente, h.dano * mult(4), "fogo", {"empurrao": lado.normalized() * 6.0 + Vector3.UP * 2.5})
			if t >= float(dados.get("dur", h.duracao)):
				terminar_acao()
		# ---------------- KABUTO (sumô)
		"tsuppari":
			# empurrão de duas palmas: pouco dano, empurra longe
			_mover_livre(dt, 0.3, false)
			if fase == "preparo" and t >= h.preparo:
				_fase("golpe")
				if no_cone(h.alcance, h.angulo):
					_acertar(oponente, h.dano, "tsuppari", {"empurrao": frente() * h.extra + Vector3.UP * 1.5})
			if t >= h.duracao:
				terminar_acao()
		"tachiai":
			# investida curta de ombro e chifre: atordoa um instante
			if fase == "preparo":
				_parar(dt, 40.0)
				if t >= h.preparo:
					_fase("avanco")
			elif fase == "avanco":
				var vt := frente() * (h.alcance / h.duracao)
				velocity.x = vt.x; velocity.z = vt.z
				if no_cone(1.0, h.angulo):
					_acertar(oponente, h.dano, "tachiai", {"empurrao": frente() * 10.0 + Vector3.UP * 2.0, "atordoar": h.atordoamento})
					_fase("acertou")
				elif _t_fase() >= h.duracao:
					_fase("recuperando")
			elif fase == "acertou":
				_parar(dt, 50.0)
				if _t_fase() >= 0.35:
					terminar_acao()
			elif fase == "recuperando":
				_parar(dt, 40.0)
				if _t_fase() >= h.recuperacao:
					terminar_acao()
		"yorikiri":
			# agarra pela frente e conduz o oponente; contra um muro, bate mais forte
			if fase == "preparo":
				_parar(dt)
				if t >= h.preparo:
					if no_cone(h.alcance, h.angulo) and oponente.agarrado_por == null:
						_agarrar(oponente)
						_fase("conduzir")
						_registrar_acerto("yorikiri_agarrou")
					else:
						_fase("recolher")
			elif fase == "conduzir":
				if _conduzir(h.velocidade) or _t_fase() >= h.duracao:
					var muro := bool(dados.get("muro", false))
					_soltar(h.dano + (h.extra if muro else 0.0), "yorikiri_muro" if muro else "yorikiri",
						frente() * 8.0 + Vector3.UP * 3.0, h.atordoamento * (1.5 if muro else 1.0))
					_fase("fim")
			elif fase == "fim":
				_parar(dt)
				if _t_fase() >= 0.4:
					terminar_acao()
			elif fase == "recolher":
				_parar(dt)
				if _t_fase() >= h.recuperacao:
					terminar_acao()
		"quitina":
			# finca os pés e fecha a carapaça: absorve dano e não é empurrado nem atordoado;
			# se absorveu algum golpe, devolve com um empurrão em volta ao terminar
			_parar(dt, 60.0)
			if t >= h.duracao:
				if int(dados.get("absorveu", 0)) > 0 and oponente and not oponente.morto:
					var fora := oponente.global_position - global_position
					fora.y = 0.0
					if fora.length() - oponente.kit.raio <= h.raio:
						_acertar(oponente, h.dano, "quitina_revide", {"empurrao": fora.normalized() * 9.0 + Vector3.UP * 2.0})
					partida.evento("impacto", {"pos": global_position, "raio": h.raio, "cor": Color(0.55, 0.36, 0.22)})
				terminar_acao()
		"yokozuna":
			# ultimate: postura, arrancada longa; no contato agarra e conduz até soltar ou bater no muro
			if fase == "preparo":
				_parar(dt)
				yaw = lerp_angle(yaw, entrada.yaw_mira, minf(1.0, 4.0 * dt))
				if t >= h.preparo:
					_fase("arrancada")
			elif fase == "arrancada":
				var vy := frente() * h.velocidade
				velocity.x = vy.x; velocity.z = vy.z
				if no_cone(1.2, h.angulo) and oponente.agarrado_por == null:
					_agarrar(oponente)
					_fase("conduzir")
					_registrar_acerto("yokozuna_agarrou")
				elif _t_fase() >= h.alcance / h.velocidade:
					_fase("recuperando")
			elif fase == "conduzir":
				if _conduzir(h.velocidade * 0.7) or _t_fase() >= h.duracao:
					var muro2 := bool(dados.get("muro", false))
					_soltar(h.dano + (h.extra if muro2 else 0.0), "yokozuna_muro" if muro2 else "yokozuna",
						frente() * 12.0 + Vector3.UP * 4.0, h.atordoamento * (1.5 if muro2 else 1.0))
					partida.evento("impacto", {"pos": global_position + frente() * 1.6, "raio": 2.4, "cor": Color(1, 0.55, 0.2)})
					_fase("fim")
			elif fase == "fim":
				_parar(dt)
				if _t_fase() >= 0.5:
					terminar_acao()
			elif fase == "recuperando":
				_parar(dt, 35.0)
				if _t_fase() >= h.recuperacao:
					terminar_acao()
		# ---------------- ARQUEIRO
		"tiro":
			_mover_livre(dt, 0.4, false)
			yaw = lerp_angle(yaw, entrada.yaw_mira, minf(1.0, 12.0 * dt))
			if fase == "preparo" and t >= h.preparo:
				_fase("solto")
				partida.criar_flecha(self, frente(), h)
			if t >= h.duracao:
				terminar_acao()
		"triplo":
			_mover_livre(dt, 0.5, false)
			yaw = lerp_angle(yaw, entrada.yaw_mira, minf(1.0, 12.0 * dt))   # a rajada segue a mira
			var n := int(dados.get("n", 0))
			if n < 3 and t >= h.preparo + n * 0.09:
				dados["n"] = n + 1
				_fase("solto")
				var spread := deg_to_rad(randf_range(-h.extra, h.extra))
				partida.criar_flecha(self, frente().rotated(Vector3.UP, spread), h)
			if t >= h.duracao:
				terminar_acao()
		"salto":
			var d3: Vector3 = dados["dir"]
			var v3 := d3 * (h.alcance / h.duracao)
			velocity.x = v3.x; velocity.z = v3.z
			if d3.length() > 0.1:
				yaw = lerp_angle(yaw, atan2(-d3.x, -d3.z), minf(1.0, 10.0 * dt))
			if t >= h.duracao and is_on_floor():
				velocity.x *= 0.5; velocity.z *= 0.5
				bonus_t = h.lentidao_duracao   # bônus começa ao pousar
				bonus_fator = h.extra
				partida.evento("pouso", {"quem": indice})
				terminar_acao()
			elif t >= h.duracao + 1.0:
				terminar_acao()
		"chuva":
			_parar(dt, 60.0)   # fincou os pés
			if fase == "preparo" and t >= h.preparo:
				_fase("disparo")
				partida.criar_chuva(self, dados["mira"], h)
				partida.evento("chuva_zona", {"pos": dados["mira"], "raio": h.raio})
			if t >= h.preparo + 0.65:
				terminar_acao()
		_:
			terminar_acao()


## Kabuto: segura o oponente à frente (ele para de agir até ser solto).
func _agarrar(alvo: Lutador) -> void:
	dados["alvo"] = alvo
	alvo.agarrado_por = self
	alvo.terminar_acao()
	dados["muro"] = false


## Kabuto: anda para a frente levando o oponente colado ao peito. Só muros e coberturas (camada 1)
## param o oponente; true quando ele bate num deles (ou caiu/morreu).
func _conduzir(vel: float) -> bool:
	var alvo: Lutador = dados.get("alvo")
	if alvo == null or not is_instance_valid(alvo) or alvo.morto:
		return true
	var passo := frente() * vel
	velocity.x = passo.x; velocity.z = passo.z
	var pos := global_position + frente() * (kit.raio + alvo.kit.raio + 0.15)
	pos.y = alvo.global_position.y
	var antes := alvo.collision_mask
	alvo.collision_mask = 1
	var col := alvo.move_and_collide(pos - alvo.global_position)
	alvo.collision_mask = antes
	alvo.velocity = Vector3.ZERO
	if col != null and absf(col.get_normal().y) < 0.5:
		dados["muro"] = true
		velocity.x = 0.0; velocity.z = 0.0
		return true
	return false


## Kabuto: solta o oponente agarrado com o golpe final.
func _soltar(dano: float, nome: String, empurrao: Vector3, atordoar: float) -> void:
	var alvo: Lutador = dados.get("alvo")
	dados.erase("alvo")
	if alvo == null or not is_instance_valid(alvo):
		return
	if alvo.agarrado_por == self:
		alvo.agarrado_por = null
	_acertar(alvo, dano, nome, {"empurrao": empurrao, "atordoar": atordoar})


func _acertar(alvo: Lutador, dano: float, nome: String, efeitos := {}) -> void:
	if alvo == null or alvo.morto:
		return
	_registrar_acerto(nome)
	var ef := efeitos.duplicate()
	if not ef.has("tipo"):
		ef["tipo"] = "corpo" if nome in GOLPES_CORPO else "outro"
	if not ef.has("origem"):
		ef["origem"] = global_position      # de onde veio o golpe (o atacante no momento do acerto)
	alvo.receber_dano(dano, self, ef)


## Um projétil bloqueável que vinha na direção `dir_proj` foi detido (defesa frontal do Saru)?
## Quem chama descarta o projétil sem dano. Só o anfitrião/partida local decide.
func bloqueia_projetil(dir_proj: Vector3, pos: Vector3) -> bool:
	if kit.id != "saru" or not SaruCombate.defende(self, -dir_proj):
		return false
	partida.evento("saru_defesa", {"quem": indice, "tipo": "projetil", "pos": pos})
	return true


func receber_dano(q: float, de: Lutador, efeitos := {}) -> void:
	if morto:
		return
	if acao == "quitina":
		# Quitina Firme: absorve parte do dano e ignora empurrão e atordoamento
		q *= 1.0 - kit.h3.extra
		dados["absorveu"] = int(dados.get("absorveu", 0)) + 1
		efeitos = efeitos.duplicate()
		efeitos.erase("empurrao")
		efeitos.erase("deslocar")
		efeitos.erase("atordoar")
	if kit.id == "saru" and efeitos.get("tipo", "") == "corpo" and efeitos.has("origem"):
		# Defesa Giratória: golpe frontal bloqueável (não projétil) perde parte do dano; CC continua valendo
		if SaruCombate.defende(self, Vector3(efeitos["origem"]) - global_position):
			q *= 1.0 - SaruCombate.par(self).def_reducao
			partida.evento("saru_defesa", {"quem": indice, "tipo": "parcial", "pos": centro()})
	vida = maxf(0.0, vida - q)
	hit_t = 0.15
	partida.evento("dano", {"quem": indice, "q": q, "pos": centro() + Vector3.UP * 0.8})
	if efeitos.has("empurrao") and agarrado_por == null:
		if acao == "Bomba_Invisivel_Colocar": terminar_acao()
		var e: Vector3 = efeitos["empurrao"]
		var massa := 0.45 if kit.id == "golem" else (0.6 if kit.id == "kabuto" else 1.0)
		if efeitos.get("radial",false):
			impulso_radial = e * massa
		else:
			velocity += e * massa
	if efeitos.has("deslocar") and agarrado_por == null:
		var massa2 := 0.45 if kit.id == "golem" else (0.6 if kit.id == "kabuto" else 1.0)
		desloc_resto = Vector3(efeitos["deslocar"]) * massa2
		desloc_resto.y = 0.0
		desloc_vel = desloc_resto.length() / DESLOC_T
	if efeitos.has("atordoar") and float(efeitos["atordoar"]) > 0.0:
		var at := float(efeitos["atordoar"])
		if acao == "fogo":
			at *= 0.0   # Berserk não é interrompido
		elif acao != "":
			terminar_acao()
		if kit.id == "saru":
			SaruCombate.zerar_combo(self)
		atordoado_t = maxf(atordoado_t, at)
		if at > 0.3:
			partida.evento("atordoado", {"quem": indice, "t": at})
	if efeitos.has("lento"):
		lento_t = maxf(lento_t, float(efeitos.get("lento_t", 2.0)))
		lento_fator = float(efeitos["lento"])
	if vida <= 0.0:
		morto = true
		if acao != "":
			terminar_acao()
		if kit.id == "saru":
			SaruCombate.zerar_tudo(self)
		atordoado_t = 0.0
		morreu.emit(self)


# ------------------------------------------------------------------ rede

func estado() -> Array:
	return [global_position, yaw, vida, acao, acao_t, fase, cd.duplicate(), cd_fortificar, elemento,
		atordoado_t, lento_t, bonus_t, hit_t, morto, velocidade_vis, no_ar, agarrado_por != null,
		dados.get("mira", Vector3.ZERO), bool(dados.get("soltou", false)),
		[int(dados.get("etapa", 0)), ritmo, ritmo_t, float(dados.get("mult", 1.0))]]


func aplicar_estado(s: Array, dt: float) -> void:
	var alvo_pos: Vector3 = s[0]
	if global_position.distance_to(alvo_pos) > 3.0:
		global_position = alvo_pos
	else:
		global_position = global_position.lerp(alvo_pos, minf(1.0, 18.0 * dt))
	yaw = lerp_angle(yaw, s[1], minf(1.0, 18.0 * dt))
	rotation.y = yaw
	vida = s[2]
	if acao != s[3]:
		dados = {}
	acao = s[3]; acao_t = s[4]; fase = s[5]
	var c: Array = s[6]
	for i in c.size():
		cd[i] = c[i]
	cd_fortificar = s[7]; elemento = s[8]
	atordoado_t = s[9]; lento_t = s[10]; bonus_t = s[11]; hit_t = s[12]
	morto = s[13]; velocidade_vis = s[14]; no_ar = s[15]
	if s[17] != Vector3.ZERO:
		dados["mira"] = s[17]
	# fase "agarrado" só serve para o visual
	dados["agarrado"] = s[16]
	if kit.id == "tanuki" and s.size() > 18:
		dados["soltou"] = s[18]
	if kit.id == "saru" and s.size() > 19:
		var sx: Array = s[19]
		if int(sx[0]) > 0:
			dados["etapa"] = sx[0]
			dados["mult"] = sx[3]
		ritmo = sx[1]; ritmo_t = sx[2]
	if acao != "":
		for i in range(5):
			if kit.hab(i) and _nome_acao_indice(i) == acao:
				dados["i"] = i


func _nome_acao_indice(i: int) -> String:
	if kit.id == "tanuki":
		return kit.hab(i).nome
	var nomes := {
		"pantera": ["espada", "investida", "cabo", "esquiva", "ultimate"],
		"golem": ["soco", "terra", "ar", "agua", "fogo"],
		"arqueiro": ["tiro", "triplo", "adaga", "salto", "chuva"],
		"kabuto": ["tsuppari", "tachiai", "yorikiri", "quitina", "yokozuna"],
		"saru": SaruCombate.NOMES,
	}
	return nomes[kit.id][i]
