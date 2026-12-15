class_name SaruCombate
extends RefCounted
## Kit do Saru (macaco-japonês, bastão telescópico). Chamado pelo Lutador:
##   tentar(i)  → SaruCombate.iniciar(l, i)   (a recarga já foi cobrada na confirmação)
##   _tick_acao → SaruCombate.tick(l, dt)
## Números em ParametrosSaru (dados/saru.tres → Parâmetros); recargas nas Habilidades do kit.
## Todo dano passa por Lutador._acertar → receber_dano (mitigação, empurrão, atordoamento comuns).
## O tempo de cada ação vem de acao_t (passo de física), nunca de timers ou await: interromper a ação
## (atordoamento, morte) apaga o estado e não sobra nada para reativar hitbox depois.
##
## Ações (Lutador.acao):              fases (Lutador.fase)
##   saru_combo  (básico, 3 etapas)   preparo → ativo → recuperacao
##   saru_defesa (botão direito)      preparo → ativo → recuperacao
##   saru_q      (Q)                  preparo → ativo → recuperacao
##   saru_salto  (Shift)              preparo → ar → pouso
##   saru_ult    (R)                  preparo → impacto → recuperacao

const COMBO := "saru_combo"
const DEFESA := "saru_defesa"
const EXT := "saru_q"
const SALTO := "saru_salto"
const ULT := "saru_ult"
const NOMES := [COMBO, DEFESA, EXT, SALTO, ULT]
const CENARIO := 1 | 4          # muros, coberturas, chão e barreiras (sem lutadores)


static func par(l: Lutador) -> ParametrosSaru:
	return l.kit.parametros as ParametrosSaru


static func D(l: Lutador) -> float:
	return par(l).dano_referencia


# ------------------------------------------------------------------ passiva: Ritmo Marcial

static func mult_ritmo(l: Lutador) -> float:
	return 1.0 + par(l).ritmo_por_acumulo * l.ritmo


static func _ganhar_ritmo(l: Lutador) -> void:
	var P := par(l)
	l.ritmo = mini(P.ritmo_max, l.ritmo + 1)
	l.ritmo_t = P.ritmo_expira          # no máximo, só renova a duração


## Chamado todo passo de física (Lutador.simular).
static func passo_passivo(l: Lutador, dt: float) -> void:
	if l.ritmo > 0:
		l.ritmo_t -= dt
		if l.ritmo_t <= 0.0:
			l.ritmo = 0
			l.ritmo_t = 0.0
	if l.acao == "" and l.combo_janela > 0.0:
		l.combo_janela -= dt
		if l.combo_janela <= 0.0:
			zerar_combo(l)


static func zerar_combo(l: Lutador) -> void:
	l.combo_prox = 1
	l.combo_janela = 0.0


## Morte, troca de personagem ou reinício: zera passiva e combo.
static func zerar_tudo(l: Lutador) -> void:
	zerar_combo(l)
	l.ritmo = 0
	l.ritmo_t = 0.0


# ------------------------------------------------------------------ início das ações

static func iniciar(l: Lutador, i: int) -> void:
	if i != 0:
		zerar_combo(l)               # uma habilidade interrompe a sequência do combo
	match i:
		0:
			_iniciar_etapa(l, l.combo_prox if l.combo_janela > 0.0 else 1)
		1:
			l._mirar_camera()
			l._iniciar(DEFESA, 1)
			l.dados["dir"] = l.frente()       # direção travada até o fim
		2:
			l._mirar_camera()
			l._iniciar(EXT, 2)
			l.dados["dir"] = l.frente()
			l.dados["alcance"] = alcance_ext(l, l.frente())
			l.dados["atingidos"] = {}
		3:
			var d := l._dir_entrada()
			if d.length() < 0.1:
				d = Vector3(-sin(l.entrada.yaw_mira), 0.0, -cos(l.entrada.yaw_mira))
			d = Vector3(d.x, 0.0, d.z).normalized()
			l._iniciar(SALTO, 3)
			l.yaw = atan2(-d.x, -d.z)
			l.dados["dir"] = d
			l.dados["dist"] = destino_salto(l, d)
			l.dados["feito"] = 0.0
			l.velocity.x = 0.0
			l.velocity.z = 0.0
			l.partida.evento("saru_salto", {"pos": l.global_position})
		4:
			l._mirar_camera()
			l._iniciar(ULT, 4)
			l.dados["dir"] = l.frente()
			l.dados["alcance"] = alcance_ult(l, l.frente())


static func _iniciar_etapa(l: Lutador, etapa: int) -> void:
	l._mirar_camera()                       # cada etapa segue a mira no início, não durante o golpe
	l._iniciar(COMBO, 0)
	var m := mult_ritmo(l)                  # fixo até o fim da etapa
	l.dados["etapa"] = etapa
	l.dados["mult"] = m
	l.dados["ang_ant"] = angulo_varredura(l, etapa, 0.0)
	l.dados["atingidos"] = {}
	l.dados["acertou"] = false
	l.dados["buffer"] = false
	l.combo_janela = 0.0
	l.partida.evento("saru_balanco", {"quem": l.indice, "etapa": etapa})


## [preparo, ativo, fim] da etapa atual, já divididos pelo multiplicador do Ritmo (animação, hitbox e buffer juntos).
static func tempos_etapa(l: Lutador) -> Array:
	var P := par(l)
	var k := clampi(int(l.dados.get("etapa", 1)) - 1, 0, 2)
	var m := float(l.dados.get("mult", 1.0))
	var prep := P.combo_preparo[k] / m
	var ativo := P.combo_ativo[k] / m
	return [prep, ativo, prep + ativo + P.combo_recuperacao[k] / m]


## Ângulo do bastão em relação à frente (graus, + = direita) na fração s da fase ativa.
## 1: varredura horizontal da direita para a esquerda; 2: diagonal no sentido oposto; 3: giro amplo.
static func angulo_varredura(l: Lutador, etapa: int, s: float) -> float:
	var a := par(l).combo_arco[clampi(etapa - 1, 0, 2)] * 0.5
	var e := s * s * (3.0 - 2.0 * s)        # acelera e desacelera o bastão
	return lerpf(-a, a, e) if etapa == 2 else lerpf(a, -a, e)


# ------------------------------------------------------------------ passo das ações

static func tick(l: Lutador, dt: float) -> void:
	match l.acao:
		COMBO: _tick_combo(l, dt)
		DEFESA: _tick_defesa(l, dt)
		EXT: _tick_ext(l, dt)
		SALTO: _tick_salto(l, dt)
		ULT: _tick_ult(l, dt)
		_: l.terminar_acao()


static func _tick_combo(l: Lutador, dt: float) -> void:
	var P := par(l)
	var d := l.dados
	var etapa := int(d["etapa"])
	var tt := tempos_etapa(l)
	var t := l.acao_t
	l._mover_livre(dt, P.mov_ataque, false)        # sem girar: não aumenta a área do golpe
	if l.fase == "preparo" and t >= tt[0]:
		l._fase("ativo")
	if l.fase == "ativo":
		var s := clampf((t - tt[0]) / maxf(tt[1], 0.001), 0.0, 1.0)
		var a1 := angulo_varredura(l, etapa, s)
		_varrer(l, float(d["ang_ant"]), a1, etapa)
		d["ang_ant"] = a1
		if s >= 1.0:
			l._fase("recuperacao")
	# buffer: comando recebido nos últimos combo_buffer s da etapa
	if l._press & 1 and etapa < 3 and t >= tt[2] - P.combo_buffer / float(d["mult"]):
		d["buffer"] = true
	if t >= tt[2]:
		if d["buffer"] and etapa < 3:
			_iniciar_etapa(l, etapa + 1)
			return
		l.terminar_acao()
		if etapa < 3:
			l.combo_prox = etapa + 1
			l.combo_janela = P.combo_janela
		else:
			zerar_combo(l)


## Varredura do bastão entre o ângulo do passo anterior e o atual (independe do FPS).
## Acerta no máximo uma vez por alvo na etapa; paredes no caminho bloqueiam.
static func _varrer(l: Lutador, a0: float, a1: float, etapa: int) -> void:
	var P := par(l)
	var o := l.oponente
	var d := l.dados
	if o == null or o.morto or (d["atingidos"] as Dictionary).has(o.indice):
		return
	var k := etapa - 1
	if not em_arco(l, o, a0, a1, P.combo_alcance[k]):
		return
	if not l.linha_de_visao(o):
		return
	d["atingidos"][o.indice] = true
	var rel := o.global_position - l.global_position
	rel.y = 0.0
	var ef := {}
	if etapa == 3:
		ef["deslocar"] = rel.normalized() * P.combo_empurrao_final
	if not d["acertou"]:
		d["acertou"] = true
		_ganhar_ritmo(l)                 # uma etapa dá no máximo um acúmulo
	l._acertar(o, P.combo_dano[k] * D(l), "%s%d" % [COMBO, etapa], ef)
	l.partida.evento("saru_impacto", {"pos": o.centro() - rel.normalized() * o.kit.raio, "forte": etapa == 3})


## O alvo está no setor varrido [a0, a1] (graus em relação à frente) até o alcance? Conta o raio do alvo.
static func em_arco(l: Lutador, o: Lutador, a0: float, a1: float, alcance: float) -> bool:
	if absf(o.global_position.y - l.global_position.y) > 2.0:
		return false
	var rel := o.global_position - l.global_position
	rel.y = 0.0
	var dist := rel.length()
	if dist - o.kit.raio > alcance:
		return false
	if dist < 0.35:
		return true
	var phi := rad_to_deg(atan2(rel.dot(l.direita()), rel.dot(l.frente())))
	var delta := rad_to_deg(atan2(o.kit.raio, dist))
	return phi >= minf(a0, a1) - delta and phi <= maxf(a0, a1) + delta


# ---- Defesa Giratória

static func _tick_defesa(l: Lutador, dt: float) -> void:
	var P := par(l)
	var t := l.acao_t
	l._mover_livre(dt, P.def_mov, false)     # direção da defesa travada
	l.yaw = atan2(-Vector3(l.dados["dir"]).x, -Vector3(l.dados["dir"]).z)
	if l.fase == "preparo" and t >= P.def_preparo:
		l._fase("ativo")
	elif l.fase == "ativo" and t >= P.def_preparo + P.def_ativo:
		l._fase("recuperacao")
	if t >= P.def_preparo + P.def_ativo + P.def_recuperacao:
		l.terminar_acao()


## A defesa está ativa e `de_onde` (direção do Saru até a origem do golpe/projétil) cai no cone frontal?
static func defende(l: Lutador, de_onde: Vector3) -> bool:
	if l.acao != DEFESA or l.fase != "ativo" or l.morto:
		return false
	var v := Vector3(de_onde.x, 0.0, de_onde.z)
	if v.length() < 0.01:
		return true
	return rad_to_deg(Vector3(l.dados["dir"]).angle_to(v.normalized())) <= par(l).def_cone * 0.5


# ---- Bastão Extensível

## Primeiro obstáculo sólido na linha do golpe (mesmo cálculo para a hitbox, a faixa de aviso e o visual).
static func alcance_ext(l: Lutador, dir: Vector3) -> float:
	var P := par(l)
	return _raio_ate_muro(l, l.global_position + Vector3.UP * P.altura_golpe, dir, P.q_alcance)


static func _raio_ate_muro(l: Lutador, de: Vector3, dir: Vector3, maximo: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(de, de + dir * maximo, 1)
	var r := l.get_world_3d().direct_space_state.intersect_ray(q)
	if r.is_empty():
		return maximo
	return de.distance_to(r["position"])


## Distância da ponta do bastão à origem do golpe agora (sobe na fase ativa, volta na recuperação).
static func ponta_ext(l: Lutador) -> float:
	var P := par(l)
	var base := P.comprimento_bastao * 0.5
	var L := float(l.dados.get("alcance", P.q_alcance))
	var t := l.acao_t
	if t < P.q_preparo:
		return base
	if t < P.q_preparo + P.q_ativo:
		return lerpf(base, L, (t - P.q_preparo) / P.q_ativo)
	var s := clampf((t - P.q_preparo - P.q_ativo) / maxf(P.q_recuperacao * 0.6, 0.01), 0.0, 1.0)
	return lerpf(L, base, s)


static func _tick_ext(l: Lutador, dt: float) -> void:
	var P := par(l)
	var t := l.acao_t
	l._parar(dt, 60.0)                       # firma os pés
	if l.fase == "preparo" and t >= P.q_preparo:
		l._fase("ativo")
		l.partida.evento("saru_ext", {"quem": l.indice})
	if l.fase == "ativo":
		_acerto_ext(l, ponta_ext(l) if t < P.q_preparo + P.q_ativo else float(l.dados["alcance"]))
		if t >= P.q_preparo + P.q_ativo:
			l._fase("recuperacao")
	if t >= P.q_preparo + P.q_ativo + P.q_recuperacao:
		l.terminar_acao()


static func _acerto_ext(l: Lutador, ponta: float) -> void:
	var P := par(l)
	var o := l.oponente
	if o == null or o.morto or (l.dados["atingidos"] as Dictionary).has(o.indice):
		return
	var dir: Vector3 = l.dados["dir"]
	var rel := o.global_position - l.global_position
	rel.y = 0.0
	var ao_longo := rel.dot(dir)
	var lateral := (rel - dir * ao_longo).length()
	var r := o.kit.raio
	if ao_longo < -r or ao_longo - r > ponta or lateral > P.q_largura * 0.5 + r:
		return
	if absf(o.global_position.y - l.global_position.y) > 1.6 or not l.linha_de_visao(o):
		return
	l.dados["atingidos"][o.indice] = true
	l._acertar(o, P.q_dano * D(l), EXT, {"deslocar": dir * P.q_empurrao})
	l.partida.evento("saru_impacto", {"pos": o.centro() - dir * r, "forte": true})


# ---- Salto Acrobático

## Distância alcançável: a cápsula varre o caminho contra o cenário, o destino precisa de chão e não pode
## terminar dentro de outro lutador (recua até achar lugar seguro).
static func destino_salto(l: Lutador, dir: Vector3) -> float:
	var P := par(l)
	var espaco := l.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = l._colisao.shape
	q.transform = Transform3D(Basis.IDENTITY, l._colisao.global_position + Vector3.UP * 0.06)
	q.motion = dir * P.salto_distancia
	q.collision_mask = CENARIO
	q.exclude = [l.get_rid()]
	var frac := espaco.cast_motion(q)
	var dist := P.salto_distancia * frac[0]
	var o := l.oponente
	while dist > 0.0:
		var alvo := l.global_position + dir * dist
		var chao := espaco.intersect_ray(PhysicsRayQueryParameters3D.create(alvo + Vector3.UP * 0.8, alvo + Vector3.DOWN * 1.5, 1))
		var livre := true
		if o != null and not o.morto:
			var sep := Vector2(alvo.x - o.global_position.x, alvo.z - o.global_position.z).length()
			livre = sep >= l.kit.raio + o.kit.raio + 0.05
		if not chao.is_empty() and livre:
			break
		dist = maxf(0.0, dist - 0.1)
	return dist


## Altura visual do arco (0 no chão) na fração s do deslocamento.
static func altura_arco(l: Lutador, s: float) -> float:
	return 4.0 * par(l).salto_altura * s * (1.0 - s)


static func progresso_salto(l: Lutador) -> float:
	var P := par(l)
	if l.acao != SALTO:
		return 0.0
	return clampf((l.acao_t - P.salto_preparo) / P.salto_deslocamento, 0.0, 1.0)


static func _tick_salto(l: Lutador, dt: float) -> void:
	var P := par(l)
	var d := l.dados
	l.velocity.x = 0.0
	l.velocity.z = 0.0
	if l.fase == "preparo":
		if l.acao_t >= P.salto_preparo:
			l._fase("ar")
		else:
			return
	if l.fase == "ar":
		var s := progresso_salto(l)
		var falta := float(d["dist"]) * s - float(d["feito"])
		if falta > 0.0:
			_deslocar(l, Vector3(d["dir"]) * falta, s)
		if s >= 1.0 or d.get("parou", false):
			l._fase("pouso")
			l.partida.evento("saru_pouso", {"pos": l.global_position})
		return
	if l.fase == "pouso" and l._t_fase() >= P.salto_pouso:
		l.terminar_acao()


## No alto do arco (ou enquanto as cápsulas ainda se sobrepõem) o salto passa sobre o oponente: os dois corpos
## deixam de colidir entre si (exceção de colisão), mas a hurtbox continua valendo para golpes e projéteis.
static func atravessa_lutadores(l: Lutador) -> bool:
	if l.acao != SALTO or l.fase != "ar" or l.morto:
		return false
	if altura_arco(l, progresso_salto(l)) >= par(l).salto_altura_livre:
		return true
	var o := l.oponente
	return o != null and Vector2(l.global_position.x - o.global_position.x, l.global_position.z - o.global_position.z).length() \
		< l.kit.raio + o.kit.raio


## Movimento contínuo do salto (física, sem teleporte). O cenário colide sempre.
static func _deslocar(l: Lutador, mover: Vector3, _s: float) -> void:
	l._sincronizar_excecao()
	for _k in 3:
		if mover.length_squared() < 1e-10:
			break
		var col := l.move_and_collide(mover)
		if col == null:
			l.dados["feito"] = float(l.dados["feito"]) + mover.length()
			break
		l.dados["feito"] = float(l.dados["feito"]) + col.get_travel().length()
		var n := col.get_normal()
		if absf(n.y) >= 0.5:
			mover = col.get_remainder().slide(n)     # chão: desliza
			continue
		l.dados["parou"] = true                      # parede ou lutador: pousa no ponto seguro
		break


# ---- Bastão Colossal

static func alcance_ult(l: Lutador, dir: Vector3) -> float:
	return _raio_ate_muro(l, l.global_position + Vector3.UP * 0.5, dir, par(l).ult_alcance)


static func _tick_ult(l: Lutador, dt: float) -> void:
	var P := par(l)
	var t := l.acao_t
	l._parar(dt, 60.0)
	if l.fase == "preparo" and t >= P.ult_preparo:
		l._fase("impacto")
		_impacto_ult(l)
	elif l.fase == "impacto" and t >= P.ult_preparo + P.ult_impacto:
		l._fase("recuperacao")
	if t >= P.ult_preparo + P.ult_impacto + P.ult_recuperacao:
		l.terminar_acao()


## Resultado da ultimate para um alvo: "nucleo", "externa" ou "" (fora). Núcleo tem prioridade.
static func zona_ult(l: Lutador, o: Lutador, dir: Vector3, L: float) -> String:
	var P := par(l)
	var rel := o.global_position - l.global_position
	rel.y = 0.0
	var ao_longo := rel.dot(dir)
	var lateral := absf(rel.dot(Vector3(-dir.z, 0.0, dir.x)))
	var r := o.kit.raio
	if ao_longo < -r or ao_longo - r > L or absf(o.global_position.y - l.global_position.y) > 2.5:
		return ""
	if lateral - r <= P.ult_nucleo * 0.5:
		return "nucleo"
	if lateral - r <= P.ult_externa * 0.5:
		return "externa"
	return ""


static func _impacto_ult(l: Lutador) -> void:
	var P := par(l)
	var dir: Vector3 = l.dados["dir"]
	var L := float(l.dados["alcance"])
	l.partida.evento("saru_ult_impacto", {"pos": l.global_position, "dir": dir, "alcance": L,
		"nucleo": P.ult_nucleo, "externa": P.ult_externa})
	var o := l.oponente
	if o == null or o.morto:
		return
	var z := zona_ult(l, o, dir, L)
	if z == "" or not l.linha_de_visao(o):
		return
	if z == "nucleo":
		l._acertar(o, P.ult_dano_nucleo * D(l), "saru_ult_nucleo", {"atordoar": P.ult_atordoamento})
	else:
		var rel := o.global_position - l.global_position
		var lado := Vector3(-dir.z, 0.0, dir.x)
		var sinal := 1.0 if rel.dot(lado) >= 0.0 else -1.0
		l._acertar(o, P.ult_dano_externo * D(l), "saru_ult_externa", {"deslocar": lado * sinal * P.ult_empurrao})
