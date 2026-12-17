class_name Partida
extends Node3D
## Uma partida 1v1. Modos:
##  "local"   — você contra o bot (treino) no mesmo aparelho
##  "host"    — anfitrião: simula tudo e envia o estado ao convidado
##  "cliente" — convidado: envia comandos e desenha o estado recebido
##  "teste"   — sem interface, comandos injetados por testes automáticos

signal terminou(vencedor: int)

const SNAP_A_CADA := 2          # envia estado a cada 2 frames de física (30 Hz)
var _telemetria: bool = Jogo.args.has("telemetria")
var _log_acao := ""
var _log_fase := ""
var mira_no_oponente := false   # o centro da tela está sobre o oponente (HUD pinta a mira)
var fumaca_entre := false       # a nuvem da Bomba de Fumaça bloqueia a visão entre os dois. Decidido no anfitrião.
const ALCANCE_MIRA := 60.0      # m: até onde o raio do centro da tela procura o alvo da mira

var modo := "local"
var local_idx := 0
var arena: Arena
var lutadores: Array[Lutador] = []
var bots := {}                  # idx -> Bot
var controles: Node             # ControlesToque
var rig: Node3D
var cam: CameraCombate
var camera: Camera3D
var cam_yaw := 0.0
var cam_pitch := -14.0
var acabou := false
var vencedor := -1
var tempo := 0.0

var _proj := []                 # projéteis e áreas (só na autoridade)
var _prox_id := 1
var _tanuki_visuais := {}
var _nos_proj := {}             # id -> Node3D (visual)
var _eventos := []              # [id, tipo, dados]
var _prox_evento := 1
var _ultimo_evento_visto := 0
var _frame := 0
var _cont_remoto := PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0])
var _indicadores := []
var _mira_preview: MeshInstance3D
var _log := []


func iniciar(cfg: Dictionary) -> void:
	modo = cfg.get("modo", "local")
	local_idx = cfg.get("local_idx", 0)
	arena = Arena.new()
	arena.name = "Arena"
	add_child(arena)
	var ids: Array = cfg["kits"]
	for i in 2:
		var l := Lutador.new()
		l.configurar(Jogo.kit(ids[i]), i, self)
		l.autoridade = modo != "cliente"
		add_child(l)
		l.reiniciar(arena.spawn[i], arena.spawn_yaw[i])
		l.morreu.connect(_ao_morrer)
		lutadores.append(l)
		_indicadores.append(_criar_indicadores(l))
	lutadores[0].oponente = lutadores[1]
	lutadores[1].oponente = lutadores[0]
	var b: Array = cfg.get("bots", [false, false])
	for i in 2:
		if b[i]:
			var bot := Bot.new()
			bot.configurar(lutadores[i], float(cfg.get("dificuldade", 0.6)))
			bots[i] = bot
	if modo != "teste":
		_criar_camera()
	cam_yaw = arena.spawn_yaw[local_idx]


func lutador_local() -> Lutador:
	return lutadores[local_idx]


func autoridade() -> bool:
	return modo != "cliente"


func reservar_id_tanuki() -> int:
	var id := _prox_id
	_prox_id += 1
	return id


## Armadilha armada do Tanuki: só o dono recebe a peça e o círculo. O anfitrião decide pisada, dano e
## empurrão; ao convidado dono ele envia apenas a posição (RPC dirigido), nunca ao rival.
var _armadilhas_vis := {}

func armadilha_armada(dono: Lutador, id: int, ponto: Vector3) -> void:
	if modo == "cliente":
		return
	if dono.indice == local_idx:
		_mostrar_armadilha(id, ponto)
	elif modo == "host" and Jogo.conectado() and not bots.has(dono.indice):
		var convidados := multiplayer.get_peers()
		if convidados.size() > 0:
			_armadilha_rede.rpc_id(convidados[0], id, ponto, true)


func armadilha_removida(dono: Lutador, id: int) -> void:
	if modo == "cliente":
		return
	if dono.indice == local_idx:
		_apagar_armadilha(id)
	elif modo == "host" and Jogo.conectado() and not bots.has(dono.indice):
		var convidados := multiplayer.get_peers()
		if convidados.size() > 0:
			_armadilha_rede.rpc_id(convidados[0], id, Vector3.ZERO, false)


@rpc("authority", "reliable")
func _armadilha_rede(id: int, ponto: Vector3, ativa: bool) -> void:
	if modo != "cliente":
		return
	if ativa:
		_mostrar_armadilha(id, ponto)
	else:
		_apagar_armadilha(id)


func _mostrar_armadilha(id: int, ponto: Vector3) -> void:
	_apagar_armadilha(id)
	var v := ArmadilhaVisual.new()
	add_child(v)
	v.global_position = ponto
	v.montar(lutadores[local_idx].kit.h4.raio)
	_armadilhas_vis[id] = v


func _apagar_armadilha(id: int) -> void:
	if _armadilhas_vis.has(id):
		if is_instance_valid(_armadilhas_vis[id]):
			_armadilhas_vis[id].queue_free()
		_armadilhas_vis.erase(id)


func reiniciar() -> void:
	_tanuki_visuais.clear()
	for o in get_children():
		if not is_instance_valid(o):continue
		if o.is_in_group("objetos_tanuki"):o.free()
		elif o.is_in_group("armadilha_visual"):o.free()
	_armadilhas_vis.clear()
	for i in 2:
		lutadores[i].reiniciar(arena.spawn[i], arena.spawn_yaw[i])
	for p in _proj:
		if p.has("no") and is_instance_valid(p["no"]):
			p["no"].queue_free()
	_proj.clear()
	for id in _nos_proj:
		if is_instance_valid(_nos_proj[id]):
			_nos_proj[id].queue_free()
	_nos_proj.clear()
	acabou = false
	vencedor = -1
	cam_yaw = arena.spawn_yaw[local_idx]
	cam_pitch = -14.0
	if cam:
		cam.reiniciar()
	if controles:
		controles.resetar()     # revanche: HUD volta ao estado inicial
	for b in bots.values():
		b.resetar()


# ------------------------------------------------------------------ câmera

func _criar_camera() -> void:
	cam = CameraCombate.new()
	add_child(cam)
	cam.configurar(self)
	camera = cam.camera
	rig = cam
	_mira_preview = MeshInstance3D.new()
	_mira_preview.mesh = _malha_anel(1.0, 0.82)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 0.9, 0.3, 0.8)
	m.no_depth_test = true
	_mira_preview.material_override = m
	_mira_preview.visible = false
	add_child(_mira_preview)
	# área exata onde as flechas caem: disco translúcido do mesmo raio da Chuva (borda = raio)
	var disco := MeshInstance3D.new()
	disco.mesh = _malha_anel(1.0, 0.0)
	var md := StandardMaterial3D.new()
	md.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	md.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	md.albedo_color = Color(0.94, 0.68, 0.33, 0.28)
	md.no_depth_test = true
	md.cull_mode = BaseMaterial3D.CULL_DISABLED
	disco.material_override = md
	_mira_preview.add_child(disco)
	var centro_m := MeshInstance3D.new()
	centro_m.mesh = _malha_anel(0.07, 0.0, 16)
	centro_m.material_override = m
	_mira_preview.add_child(centro_m)


const PITCH_MIN := -60.0        # olhando de cima (graus)
const PITCH_MAX := 25.0         # olhando de baixo


## Arrasto do dedo (pixels da tela), com a sensibilidade do toque.
func girar_camera(delta: Vector2) -> void:
	var k: float = Jogo.sensibilidade
	girar_camera_graus(delta.x * 0.22 * k, delta.y * 0.18 * k)


## Giro em graus: + yaw = para a direita, + pitch = para baixo. Horizontal sem limite (360°).
func girar_camera_graus(yaw_graus: float, pitch_graus: float) -> void:
	cam_yaw = wrapf(cam_yaw - deg_to_rad(yaw_graus), -PI, PI)
	cam_pitch = clampf(cam_pitch - pitch_graus, PITCH_MIN, PITCH_MAX)


func _atualizar_camera(dt: float) -> void:
	if cam == null:
		return
	var l := lutador_local()
	cam.atualizar(dt)
	# oponente entre a câmera e o personagem: fica translúcido em vez de tapar a tela
	var o := l.oponente
	if o and o.visual and camera:
		var cam := camera.global_position
		var c := o.global_position + Vector3.UP * o.kit.altura * 0.5
		var perto := cam.distance_to(c) < o.kit.raio + o.kit.altura * 0.5 + 0.9
		o.visual.transparencia(0.75 if perto else 0.0)


## Ponto do mundo sob a mira fixa no centro da tela: o raio do centro da câmera, a partir do
## personagem (nada entre a câmera e ele conta), até o primeiro cenário ou lutador.
func ponto_da_mira() -> Vector3:
	var l := lutador_local()
	if camera == null:
		return l.global_position + l.frente() * 20.0
	var fw := -camera.global_transform.basis.z
	var origem := camera.global_position
	# começa na altura do personagem ao longo do raio (a câmera pode estar colada a um muro atrás)
	var ate_pers := maxf(0.0, (l.global_position - origem).dot(fw))
	var de := origem + fw * ate_pers
	var q := PhysicsRayQueryParameters3D.create(de, de + fw * ALCANCE_MIRA, 1 | 2, [l.get_rid()])
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	mira_no_oponente = not r.is_empty() and r["collider"] is Lutador and not fumaca_entre
	return r["position"] if not r.is_empty() else de + fw * ALCANCE_MIRA


## Direção horizontal de ataque: do personagem até o ponto sob a mira (as linhas convergem no
## centro da tela, apesar de a câmera ficar atrás do ombro). Com o ponto colado no personagem, usa
## a direção da câmera, para a mira não "virar" ao passar perto de um muro.
func yaw_da_mira() -> float:
	var l := lutador_local()
	var d := ponto_da_mira() - l.global_position
	d.y = 0.0
	var h := d.length()
	if h < 0.05:
		return cam_yaw
	var conv := atan2(-d.x, -d.z)
	var k := clampf((h - 1.5) / 2.0, 0.0, 1.0)
	return lerp_angle(cam_yaw, conv, k)


## Ponto do chão para onde a câmera aponta (mira da Chuva de Flechas).
func ponto_mira(alcance: float) -> Vector3:
	var l := lutador_local()
	if camera == null:
		return l.global_position + l.frente() * alcance * 0.6
	var origem := camera.global_position
	var dir := -camera.global_transform.basis.z
	var p: Vector3
	if dir.y < -0.05:
		p = origem + dir * (-origem.y / dir.y)
	else:
		p = l.global_position + Vector3(dir.x, 0, dir.z).normalized() * alcance
	var off := p - l.global_position
	off.y = 0
	if off.length() > alcance:
		off = off.normalized() * alcance
	return l.global_position + off


func mostrar_mira(ativo: bool, pos: Vector3, raio: float) -> void:
	if _mira_preview == null:
		return
	_mira_preview.visible = ativo
	if ativo:
		_mira_preview.global_position = Vector3(pos.x, 0.08, pos.z)
		_mira_preview.scale = Vector3.ONE * raio


# ------------------------------------------------------------------ loop

func _physics_process(dt: float) -> void:
	tempo += dt
	_frame += 1
	if cam:
		cam.resolver(dt)
	if modo == "cliente":
		_enviar_entrada()
		return
	for i in 2:
		var l := lutadores[i]
		if bots.has(i):
			if Jogo.args.has("bot_parado"):   # diagnóstico: oponente parado (testes de mira no navegador)
				l.entrada.mover = Vector2.ZERO
				l.entrada.pressionado = 0
			else:
				bots[i].pensar(dt)
		elif i == local_idx and controles and modo != "teste":
			controles.preencher(l.entrada, self)
		elif modo == "host" and i != local_idx:
			pass   # entrada já chegou por RPC
	if not acabou:
		for l in lutadores:
			_definir_mira(l)
			l.simular(dt)
	else:
		for l in lutadores:
			l.entrada.pressionado = 0
			l.entrada.mover = Vector2.ZERO
			l.simular(dt)
	_simular_proj(dt)
	if modo != "cliente" and lutadores.size() == 2:
		fumaca_entre = ObjetoTanuki.bloqueia(lutadores[0].centro(), lutadores[1].centro())
	if _telemetria:
		_log_mira()
	if modo == "host" and _frame % SNAP_A_CADA == 0 and Jogo.conectado():
		_snapshot.rpc(_montar_snapshot())


func _process(dt: float) -> void:
	_atualizar_camera(dt)
	for i in lutadores.size():
		# indicadores do oponente (marca e nome) somem enquanto a fumaça bloqueia a visão entre os dois
		_atualizar_indicadores(lutadores[i], _indicadores[i], dt, i != local_idx and fumaca_entre)
	if modo == "cliente":
		for p in _nos_proj.values():
			pass
	else:
		for p in _proj:
			_atualizar_visual_proj(p, dt)


## Quem joga pelo toque já chega com yaw_mira (mira do centro da tela, em preencher ou pela rede).
## Bots e testes miram pela direção da própria "câmera". Sem ajuda de mira automática: o ataque
## vai exatamente para onde a mira aponta.
func _definir_mira(l: Lutador) -> void:
	var humano_local := l.indice == local_idx and controles != null and modo != "teste"
	var humano_remoto := modo == "host" and l.indice != local_idx and not bots.has(l.indice)
	if not humano_local and not humano_remoto:
		l.entrada.yaw_mira = l.entrada.yaw_camera


## Diagnóstico (?telemetria=1): a cada ação/fase do jogador local, o rumo do ataque, a mira e o
## movimento, para conferir no navegador que o golpe segue a mira e não o joystick.
func _log_mira() -> void:
	var l := lutador_local()
	if l.acao == _log_acao and l.fase == _log_fase:
		return
	_log_acao = l.acao
	_log_fase = l.fase
	if l.acao == "":
		return
	var v := Vector3(l.velocity.x, 0, l.velocity.z)
	print("ACAO %s fase %s yaw %.3f mira %.3f vel_yaw %.3f vel %.1f mover %.2f,%.2f cam %.3f" % [l.acao, l.fase, wrapf(l.yaw, -PI, PI),
		wrapf(l.entrada.yaw_mira, -PI, PI), atan2(-v.x, -v.z), v.length(), l.entrada.mover.x, l.entrada.mover.y, wrapf(cam_yaw, -PI, PI)])


func _ao_morrer(quem: Lutador) -> void:
	if acabou:
		return
	acabou = true
	vencedor = 1 - quem.indice
	_registrar("fim", {"vencedor": vencedor})
	if modo == "host":
		_fim_rede.rpc(vencedor)
	if cam:
		cam.entrar_fim()   # enquadramento limpo da arena antes do menu
	get_tree().create_timer(2.0).timeout.connect(func(): terminou.emit(vencedor))


# ------------------------------------------------------------------ projéteis e áreas

func _novo(p: Dictionary) -> Dictionary:
	if _telemetria and int(p.get("dono", -1)) == local_idx:
		var v := Vector3.ZERO
		if p.get("dir", null) is Vector3:
			v = p["dir"]
		elif p.get("vel", null) is Vector3:
			v = p["vel"]
		var c: Vector3 = p["pos"]
		print("PROJ %s yaw %.3f pos %.2f %.2f" % [p["tipo"], atan2(-v.x, -v.z) if v != Vector3.ZERO else 0.0, c.x, c.z])
	p["id"] = _prox_id
	_prox_id += 1
	_proj.append(p)
	p["no"] = _criar_visual_proj(p["tipo"], p)
	return p


func criar_flecha(dono: Lutador, dir: Vector3, h: Habilidade) -> void:
	var origem := dono.global_position + Vector3.UP * 1.1 + dir * 0.5
	_novo({"tipo": "flecha", "pos": origem, "vel": dir.normalized() * h.velocidade, "dono": dono.indice,
		"dano": h.dano, "restante": h.alcance, "nome": "flecha"})
	evento("disparo", {"pos": origem, "dir": dir.normalized()})


func criar_onda(dono: Lutador, h: Habilidade, forte: bool, mult: float) -> void:
	var dir := dono.frente()
	var origem := dono.global_position + dir * (dono.kit.raio + 0.6)
	origem.y = 0.0
	_novo({"tipo": "onda", "pos": origem, "dir": dir, "vel": h.velocidade, "largura": h.raio + (0.8 if forte else 0.0),
		"restante": h.alcance, "dano": h.dano * mult, "lento": minf(0.8, h.lentidao * (1.35 if forte else 1.0)),
		"lento_t": h.lentidao_duracao * (1.4 if forte else 1.0), "dono": dono.indice, "acertou": false})


func criar_chuva(dono: Lutador, centro: Vector3, h: Habilidade) -> void:
	_novo({"tipo": "chuva", "pos": centro, "raio": h.raio, "t": 0.0, "aviso": h.extra, "dur": h.duracao,
		"dano": h.dano, "ticks": 0, "dono": dono.indice})


func _simular_proj(dt: float) -> void:
	var espaco := get_world_3d().direct_space_state
	var remover := []
	for p in _proj:
		match p["tipo"]:
			"flecha":
				var de: Vector3 = p["pos"]
				var passo: Vector3 = p["vel"] * dt
				var ate := de + passo
				var q := PhysicsRayQueryParameters3D.create(de, ate, 1 | 2, [lutadores[p["dono"]].get_rid()])
				q.hit_from_inside = true   # alvo vindo rápido na direção da flecha: o raio pode começar dentro da cápsula
				var r := espaco.intersect_ray(q)
				if not r.is_empty():
					if r["collider"] is Lutador:
						var alvo: Lutador = r["collider"]
						if not alvo.morto and alvo.bloqueia_projetil(passo.normalized(), r["position"]):
							pass   # Defesa Giratória do Saru: flecha neutralizada pela frente
						elif not alvo.morto:
							lutadores[p["dono"]]._registrar_acerto("flecha")
							alvo.receber_dano(p["dano"], lutadores[p["dono"]], {"empurrao": passo.normalized() * 1.5})
							evento("flecha_acerto", {"pos": r["position"], "dir": -passo.normalized()})
					else:
						evento("bloqueio", {"pos": r["position"]})
					remover.append(p)
					continue
				p["pos"] = ate
				p["restante"] -= passo.length()
				if p["restante"] <= 0.0:
					remover.append(p)
			"onda":
				var dir: Vector3 = p["dir"]
				var de2: Vector3 = p["pos"]
				var passo2: Vector3 = dir * float(p["vel"]) * dt
				var q2 := PhysicsRayQueryParameters3D.create(de2 + Vector3.UP * 0.6, de2 + passo2 + Vector3.UP * 0.6, 1)
				if not espaco.intersect_ray(q2).is_empty():
					evento("bloqueio", {"pos": de2 + Vector3.UP * 0.6})
					remover.append(p)
					continue
				p["pos"] = de2 + passo2
				p["restante"] -= passo2.length()
				var alvo2 := lutadores[1 - int(p["dono"])]
				if not p["acertou"] and not alvo2.morto:
					var rel: Vector3 = alvo2.global_position - (p["pos"] as Vector3)
					rel.y = 0
					var ao_longo: float = rel.dot(dir)
					var lateral: float = (rel - dir * ao_longo).length()
					if absf(ao_longo) < 0.7 + alvo2.kit.raio and lateral < p["largura"] + alvo2.kit.raio and alvo2.global_position.y < 2.0:
						p["acertou"] = true
						lutadores[p["dono"]]._registrar_acerto("agua")
						alvo2.receber_dano(p["dano"], lutadores[p["dono"]], {"lento": p["lento"], "lento_t": p["lento_t"], "empurrao": dir * 2.0})
				if p["restante"] <= 0.0:
					remover.append(p)
			"chuva":
				p["t"] += dt
				var t: float = p["t"] - p["aviso"]
				if t >= 0.0:
					var n := 5
					var prox := int(p["ticks"])
					if prox < n and t >= float(prox) * p["dur"] / float(n - 1) * 0.999:
						p["ticks"] = prox + 1
						var alvo3 := lutadores[1 - int(p["dono"])]
						var d: Vector3 = alvo3.global_position - p["pos"]
						d.y = 0
						if not alvo3.morto and d.length() <= p["raio"] + alvo3.kit.raio * 0.5:
							lutadores[p["dono"]]._registrar_acerto("chuva")
							alvo3.receber_dano(p["dano"], lutadores[p["dono"]])
				if p["t"] > p["aviso"] + p["dur"] + 0.3:
					remover.append(p)
	for p in remover:
		_proj.erase(p)
		if is_instance_valid(p.get("no")):
			p["no"].queue_free()


# ------------------------------------------------------------------ visuais de projéteis

func _criar_visual_proj(tipo: String, p: Dictionary) -> Node3D:
	if modo == "teste" and not Jogo.args.has("visual"):
		return null
	var n := Node3D.new()
	add_child(n)
	match tipo:
		"flecha":
			Estilo.peca(n, Estilo.caixa(0.04, 0.04, 0.8), Color("a07850"), Vector3.ZERO)
			Estilo.peca(n, Estilo.prisma(0.1, 0.16, 0.03), Color("e8ecf2"), Vector3(0, 0, -0.46), Vector3(-90, 0, 0))
			Estilo.peca(n, Estilo.caixa(0.12, 0.02, 0.14), Color("f2efe6"), Vector3(0, 0, 0.36))
		"onda":
			var mi := MeshInstance3D.new()
			# perfil de onda: prisma deitado, crista à frente (-Z), largura em X
			mi.mesh = Estilo.facetar(Estilo.prisma(1.0, 1.0, 1.0, 0.7))
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.25, 0.8, 1.0, 0.7)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
			m.emission_enabled = true
			m.emission = Color(0.1, 0.5, 0.8)
			mi.material_override = m
			mi.name = "Onda"
			n.add_child(mi)
			var esp := Estilo.peca(n, Estilo.caixa(1.0, 0.12, 0.3), Color(0.9, 0.98, 1.0), Vector3(0, 1.1, 0.1))
			esp.name = "Espuma"
		"chuva":
			var anel := MeshInstance3D.new()
			anel.mesh = _malha_anel(1.0, 0.9)
			var m2 := StandardMaterial3D.new()
			m2.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m2.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m2.albedo_color = Color(1.0, 0.2, 0.15, 0.9)
			anel.material_override = m2
			anel.name = "Anel"
			n.add_child(anel)
			var disco := MeshInstance3D.new()
			var cil := CylinderMesh.new()
			cil.top_radius = 1.0; cil.bottom_radius = 1.0; cil.height = 0.02; cil.radial_segments = 24
			disco.mesh = cil
			var m3 := m2.duplicate() as StandardMaterial3D
			m3.albedo_color = Color(1.0, 0.25, 0.15, 0.22)
			disco.material_override = m3
			disco.name = "Disco"
			n.add_child(disco)
			var flechas := Node3D.new()
			flechas.name = "Flechas"
			n.add_child(flechas)
			for i in 14:
				var f := Node3D.new()
				Estilo.peca(f, Estilo.caixa(0.03, 0.7, 0.03), Color("a07850"), Vector3.ZERO)
				Estilo.peca(f, Estilo.prisma(0.08, 0.14, 0.02), Color("e8ecf2"), Vector3(0, -0.4, 0), Vector3(180, 0, 0))
				f.visible = false
				flechas.add_child(f)
	if tipo == "flecha":
		Vfx.anexar(n, "flecha_rastro")
	n.set_meta("tipo", tipo)
	return n


func _atualizar_visual_proj(p: Dictionary, dt: float) -> void:
	var n: Node3D = p.get("no")
	if n == null or not is_instance_valid(n):
		return
	match p["tipo"]:
		"flecha":
			n.global_position = p["pos"]
			var v: Vector3 = p["vel"]
			if v.length() > 0.1:
				n.look_at(n.global_position + v, Vector3.UP)
		"onda":
			n.global_position = p["pos"]
			var d: Vector3 = p["dir"]
			n.look_at(n.global_position + d, Vector3.UP)
			var w: float = p["largura"]
			var onda: Node3D = n.get_node("Onda")
			onda.scale = Vector3(1.4, 1.2 + 0.15 * sin(tempo * 12.0), w * 2.0)
			onda.rotation_degrees = Vector3(0, 90, 0)
			onda.position.y = 0.6
			n.get_node("Espuma").scale = Vector3(w * 2.0, 1, 1)
		"chuva":
			n.global_position = Vector3(p["pos"].x, 0.06, p["pos"].z)
			var r: float = p["raio"]
			var t: float = p["t"]
			var aviso: float = p["aviso"]
			n.get_node("Anel").scale = Vector3(r, 1, r)
			var disco: MeshInstance3D = n.get_node("Disco")
			disco.scale = Vector3(r, 1, r) * clampf(t / maxf(0.01, aviso), 0.0, 1.0)
			(n.get_node("Anel") as MeshInstance3D).material_override.albedo_color.a = 0.55 + 0.4 * absf(sin(t * 10.0))
			var fl: Node3D = n.get_node("Flechas")
			var chovendo := t >= aviso - 0.25
			for i in fl.get_child_count():
				var f: Node3D = fl.get_child(i)
				f.visible = chovendo
				if chovendo:
					var fase := fmod(t * 2.2 + i * 0.137, 1.0)
					var a := float(i) * 2.399
					var rr := r * sqrt(fmod(i * 0.618, 1.0))
					f.position = Vector3(cos(a) * rr, 9.0 * (1.0 - fase), sin(a) * rr)
					if i % 3 == 0:
						var ult: float = n.get_meta("fase_%d" % i, 0.0)
						if fase < ult:
							Vfx.tocar(self, "chuva_impacto", n.global_position + f.position * Vector3(1, 0, 1))
						n.set_meta("fase_%d" % i, fase)


func _malha_anel(r_ext: float, r_int: float, n := 40) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var p0 := Vector3(cos(a0), 0, sin(a0))
		var p1 := Vector3(cos(a1), 0, sin(a1))
		st.add_vertex(p0 * r_int); st.add_vertex(p1 * r_ext); st.add_vertex(p0 * r_ext)
		st.add_vertex(p0 * r_int); st.add_vertex(p1 * r_int); st.add_vertex(p1 * r_ext)
	return st.commit()


# ------------------------------------------------------------------ eventos e efeitos

func evento(tipo: String, d: Dictionary) -> void:
	if modo == "cliente":
		return
	_eventos.append([_prox_evento, tipo, d])
	_prox_evento += 1
	if _eventos.size() > 40:
		_eventos.pop_front()
	_registrar(tipo, d)
	_tratar_evento(tipo, d)
	if modo == "host" and Jogo.conectado():
		_evento_rede.rpc(tipo, d)


@rpc("authority", "reliable")
func _evento_rede(tipo: String, d: Dictionary) -> void:
	if modo != "cliente":
		return
	_registrar(tipo, d)
	_tratar_evento(tipo, d)


func _registrar(tipo: String, d: Dictionary) -> void:
	_log.append({"t": snappedf(tempo, 0.01), "e": tipo, "d": d.duplicate()})


func log_eventos() -> Array:
	return _log


func _tratar_evento(tipo: String, d: Dictionary) -> void:
	if tipo == "saru_defesa":
		# a pose reage ao bloqueio mesmo sem efeitos (o bastão cede no instante do impacto)
		var quem := int(d.get("quem", -1))
		if quem >= 0 and quem < lutadores.size() and lutadores[quem].visual and lutadores[quem].visual.has_method("reagir_bloqueio"):
			lutadores[quem].visual.reagir_bloqueio()
	if (modo == "teste" and not Jogo.args.has("visual")) or Jogo.args.has("sem_efeitos"):
		return
	match tipo:
		"tanuki_voo":
			if modo == "cliente":
				var obj := preload("res://personagens/tanuki/objeto.gd").new()
				obj.replica = true
				obj.tipo = d["tipo"]
				obj.velocidade = d["vel"]
				obj.gravidade = d["g"]
				add_child(obj)
				obj.global_position = d["pos"]
				obj.add_to_group("objetos_tanuki")
				obj.desenhar()
				_tanuki_visuais[d["id"]] = obj
		"tanuki_trajeto":
			if _tanuki_visuais.has(d["id"]):
				var obj: Node3D = _tanuki_visuais[d["id"]]
				obj.global_position = d["pos"]
				obj.set("velocidade", d["vel"])
		"tanuki_fim_voo":
			if _tanuki_visuais.has(d["id"]):
				_tanuki_visuais[d["id"]].queue_free()
				_tanuki_visuais.erase(d["id"])
		"tanuki_fumaca":
			preload("res://personagens/tanuki/objeto.gd").criar_fumaca(self, d["pos"], d["raio"], d["duracao"])
		"dano":
			var lb := Label3D.new()
			lb.text = str(roundi(d["q"]))
			lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			lb.no_depth_test = true
			lb.font_size = 96
			lb.outline_size = 24
			lb.modulate = Color(1, 0.95, 0.3) if d["quem"] != local_idx else Color(1, 0.35, 0.3)
			lb.position = d["pos"] + Vector3(randf_range(-0.3, 0.3), 0, 0)
			add_child(lb)
			var tw := create_tween()
			tw.tween_property(lb, "position:y", lb.position.y + 1.2, 0.7)
			tw.parallel().tween_property(lb, "modulate:a", 0.0, 0.7).set_delay(0.3)
			tw.tween_callback(lb.queue_free)
			_faiscas(d["pos"] - Vector3.UP * 0.8, Color(1, 0.9, 0.5))
		"impacto":
			_anel_impacto(d["pos"], d["raio"], d["cor"], d.get("altura",.1))
		"bloqueio":
			_faiscas(d["pos"], Color(0.9, 0.9, 1.0))
			Vfx.tocar(self, "flecha_parede", d["pos"])
		"flecha_acerto":
			Vfx.tocar(self, "flecha_acerto", d["pos"], d.get("dir", Vector3.ZERO))
		"arq_adaga":
			Vfx.tocar(self, "adaga_corte", d["pos"], d["dir"])
		"arq_salto":
			Vfx.tocar(self, "salto_inicio", d["pos"])
		"chuva_zona":
			var z := Vfx.tocar(self, "chuva_zona", d["pos"])
			if z != null:
				z.scale = Vector3(0.85, 0.2, 0.85) * float(d["raio"])
		"pouso":
			_anel_impacto(lutadores[d["quem"]].global_position, 1.0, Color(0.5, 1.0, 0.5))
			if lutadores[d["quem"]].kit.id == "arqueiro":
				Vfx.tocar(self, "salto_pouso", lutadores[d["quem"]].global_position)
		"saru_impacto", "saru_defesa", "saru_salto", "saru_pouso", "saru_ult_impacto":
			SaruEfeitos.evento(self, tipo, d)
		"elemento":
			if d["elemento"] > 0:
				var cores := [Color.WHITE, Color("f0a020"), Color("4aa0ff"), Color("30e0e0"), Color("ff3a20")]
				_anel_impacto(lutadores[d["quem"]].global_position, 2.2, cores[d["elemento"]])


func _anel_impacto(pos: Vector3, raio: float, cor: Color, altura := .1) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _malha_anel(1.0, 0.8)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = cor
	mi.material_override = m
	mi.position = Vector3(pos.x, altura, pos.z)
	mi.scale = Vector3.ONE * 0.2
	add_child(mi)
	var tw := create_tween()
	tw.tween_property(mi, "scale", Vector3.ONE * raio, 0.25)
	tw.parallel().tween_property(m, "albedo_color:a", 0.0, 0.35)
	tw.tween_callback(mi.queue_free)


func _faiscas(pos: Vector3, cor: Color) -> void:
	for i in 6:
		var mi := Estilo.peca(self, Estilo.prisma(0.08, 0.2, 0.04), cor, pos)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = cor
		mi.material_override = m
		var dir := Vector3(randf_range(-1, 1), randf_range(0.2, 1), randf_range(-1, 1)).normalized()
		mi.rotation = Vector3(randf() * TAU, randf() * TAU, 0)
		var tw := create_tween()
		tw.tween_property(mi, "position", pos + dir * 0.8, 0.22)
		tw.parallel().tween_property(mi, "scale", Vector3.ONE * 0.1, 0.22)
		tw.tween_callback(mi.queue_free)


func _criar_indicadores(l: Lutador) -> Dictionary:
	var ind := {}
	if modo == "teste" and not Jogo.args.has("visual"):
		return ind
	var est := Node3D.new()
	for i in 3:
		var e := Estilo.peca(est, Estilo.prisma(0.16, 0.16, 0.05), Color(1, 0.9, 0.2), Vector3(cos(i * TAU / 3) * 0.35, 0, sin(i * TAU / 3) * 0.35))
		e.material_override = Estilo.material(Color(1, 0.9, 0.2), Estilo.Contorno.NENHUM, 0, 1.0)
	add_child(est)
	ind["estrelas"] = est
	var anel := MeshInstance3D.new()
	anel.mesh = _malha_anel(1.0, 0.75)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.3, 0.7, 1.0, 0.7)
	anel.material_override = m
	add_child(anel)
	ind["anel"] = anel
	var marca := MeshInstance3D.new()
	marca.mesh = _malha_anel(1.0, 0.86)
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mm.albedo_color = Color(0.3, 0.5, 1.0, 0.8) if l.indice == 0 else Color(1.0, 0.75, 0.2, 0.8)
	marca.material_override = mm
	add_child(marca)
	ind["marca"] = marca
	var nome := Label3D.new()
	nome.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	nome.font_size = 40
	nome.outline_size = 12
	nome.no_depth_test = true
	add_child(nome)
	ind["texto"] = nome
	return ind


func _atualizar_indicadores(l: Lutador, ind: Dictionary, _dt: float, oculto := false) -> void:
	if ind.is_empty():
		return
	var topo := l.global_position + Vector3.UP * (l.kit.altura + 0.45)
	var est: Node3D = ind["estrelas"]
	est.visible = l.atordoado_t > 0.0 and not l.morto and not oculto
	est.global_position = topo
	est.rotation.y = tempo * 6.0
	var anel: MeshInstance3D = ind["anel"]
	anel.global_position = l.global_position + Vector3.UP * 0.06
	anel.scale = Vector3.ONE * (l.kit.raio + 0.45)
	anel.visible = (l.lento_t > 0.0 or l.bonus_t > 0.0) and not l.morto and not oculto
	(anel.material_override as StandardMaterial3D).albedo_color = Color(0.3, 0.7, 1.0, 0.75) if l.lento_t > 0.0 else Color(0.4, 1.0, 0.4, 0.75)
	var marca: MeshInstance3D = ind["marca"]
	marca.global_position = l.global_position + Vector3.UP * 0.04
	marca.scale = Vector3.ONE * (l.kit.raio + 0.25)
	marca.visible = not l.morto and not oculto
	var lb: Label3D = ind["texto"]
	lb.visible = not oculto and not l.morto
	lb.global_position = topo + Vector3.UP * 0.35
	var txt := ""
	if l.acao == "investida" and l.fase == "recuperando":
		txt = "EXPOSTO!"
	elif l.atordoado_t > 0.3:
		txt = "ATORDOADO"
	elif l.lento_t > 0.0:
		txt = "LENTO"
	elif l.acao == "ultimate" and l.fase == "preparo":
		txt = "CARREGANDO!"
	elif l.acao == "fogo":
		txt = "BERSERK!"
	lb.text = txt
	lb.modulate = Color(1, 0.4, 0.3) if txt == "EXPOSTO!" or txt == "BERSERK!" else Color(1, 1, 0.6)


# ------------------------------------------------------------------ rede

func _montar_snapshot() -> Array:
	var ps := []
	for p in _proj:
		match p["tipo"]:
			"flecha": ps.append([p["id"], 0, p["pos"], p["vel"]])
			"onda": ps.append([p["id"], 1, p["pos"], p["dir"], p["largura"]])
			"chuva": ps.append([p["id"], 2, p["pos"], p["raio"], p["t"], p["aviso"]])
	return [lutadores[0].estado(), lutadores[1].estado(), ps, acabou, vencedor, fumaca_entre]


@rpc("authority", "unreliable_ordered")
func _snapshot(s: Array) -> void:
	if modo != "cliente" or lutadores.is_empty():
		return
	var dt := get_physics_process_delta_time() * SNAP_A_CADA
	lutadores[0].aplicar_estado(s[0], dt)
	lutadores[1].aplicar_estado(s[1], dt)
	if s.size() > 5:
		fumaca_entre = bool(s[5])
	var vistos := {}
	for q in s[2]:
		var id: int = q[0]
		vistos[id] = true
		var tipo: String = ["flecha", "onda", "chuva"][q[1]]
		if not _nos_proj.has(id):
			_nos_proj[id] = _criar_visual_proj(tipo, {})
		var p := {"tipo": tipo, "no": _nos_proj[id]}
		match tipo:
			"flecha": p["pos"] = q[2]; p["vel"] = q[3]
			"onda": p["pos"] = q[2]; p["dir"] = q[3]; p["largura"] = q[4]
			"chuva": p["pos"] = q[2]; p["raio"] = q[3]; p["t"] = q[4]; p["aviso"] = q[5]
		_atualizar_visual_proj(p, dt)
	for id in _nos_proj.keys():
		if not vistos.has(id):
			if is_instance_valid(_nos_proj[id]):
				_nos_proj[id].queue_free()
			_nos_proj.erase(id)


@rpc("authority", "reliable")
func _fim_rede(v: int) -> void:
	if modo != "cliente" or acabou:
		return
	acabou = true
	vencedor = v
	_registrar("fim", {"vencedor": v})
	if cam:
		cam.entrar_fim()
	get_tree().create_timer(2.0).timeout.connect(func(): terminou.emit(v))


var _cont_local := PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0])

func _enviar_entrada() -> void:
	if not Jogo.conectado():
		return
	var l := lutador_local()
	if bots.has(local_idx):
		bots[local_idx].pensar(get_physics_process_delta_time())
	elif controles:
		controles.preencher(l.entrada, self)
	for b in 9:
		if l.entrada.pressionado & (1 << b):
			_cont_local[b] += 1
	l.entrada.pressionado = 0
	_entrada_remota.rpc_id(1, l.entrada.mover, l.entrada.yaw_camera, _cont_local, l.entrada.mira, l.entrada.yaw_mira)


@rpc("any_peer", "unreliable_ordered")
func _entrada_remota(mover: Vector2, yaw_cam: float, cont: PackedInt32Array, mira: Vector3, yaw_mira: float) -> void:
	if modo != "host":
		return
	var l := lutadores[1 - local_idx]
	l.entrada.mover = mover
	l.entrada.yaw_camera = yaw_cam
	l.entrada.yaw_mira = yaw_mira
	l.entrada.mira = mira
	for b in mini(9, cont.size()):
		if cont[b] > _cont_remoto[b]:
			l.entrada.pressionado |= (1 << b)
		_cont_remoto[b] = maxi(_cont_remoto[b], cont[b])
