extends VisualBase
## Pantera (Guerreiro): gato cavaleiro (Meshy, esqueleto Mixamo, 52 ossos com dedos) e espada longa de cristal.
## Animação procedural feita para este corpo e para cada habilidade (sem os clipes do Great Sword Pack):
##   • camada inferior: quadril e pés por IK, passadas na velocidade real (frente, lado, ré), arranque e freada;
##   • camada superior: guarda assimétrica, braço livre acompanhando a passada, espada junto ao corpo na corrida;
##   • golpes: poses por fase, nos tempos do kit (preparo, instante do acerto, deslocamento, recuperação).
## A espada é sempre referenciada pela mão direita: a pose define onde a empunhadura e a lâmina devem estar, o IK
## leva a mão direita até lá e a espada é posta a partir da mão real. A mão esquerda entra e sai do cabo por fase
## (peso do IK misturado; a palma chega ao cabo antes de os dedos fecharem).
## Espaço do Corpo: -Z frente, +X direita, +Y cima (o modelo Mixamo olha para +Z e é girado 180°).

const S := 0.895                  # o FBX tem 1,9 m; o lutador mede 1,7 m
const ALT_TORNOZELO := 0.12       # altura do tornozelo com o pé plano (Corpo)
const ESCALA_CRISTAL := 0.46
const PUNHO_CRISTAL_Y := -1.25    # centro da empunhadura da mão direita na malha da espada
## Pontos da espada (no espaço da espada, metros, a partir do centro da mão direita, +Y = ponta)
const ESP_GUARDA := 0.07
const ESP_POMO := -0.127
const ESP_PONTA := 1.276
const ESP_AUX := -0.085           # centro da mão esquerda no cabo (entre a direita e o pomo)
## Centro do punho fechado no espaço do osso da mão (o canal da palma segue o eixo Z da mão)
const DESLOC_PUNHO := Vector3(0.0, 0.088, 0.008)
const DESLOC_PUNHO_ESQ := Vector3(0.0, 0.088, 0.008)
const DEDOS := ["Thumb", "Index", "Middle", "Ring", "Pinky"]
## Fechamento das falanges (graus em +X local), medido para o cabo de ~2 cm de raio
const PEGA := {"Thumb": [24.0, 18.0, 30.0], "Index": [40.0, 62.0, 40.0], "Middle": [44.0, 66.0, 42.0],
	"Ring": [46.0, 66.0, 42.0], "Pinky": [50.0, 64.0, 40.0]}
const MAO_RELAXADA := {"Thumb": [6.0, 6.0, 8.0], "Index": [10.0, 16.0, 10.0], "Middle": [12.0, 20.0, 12.0],
	"Ring": [14.0, 22.0, 14.0], "Pinky": [16.0, 24.0, 16.0]}
const MAO_ABERTA := {"Thumb": [-6.0, 0.0, 0.0], "Index": [-2.0, -4.0, -4.0], "Middle": [-2.0, -4.0, -4.0],
	"Ring": [-2.0, -4.0, -4.0], "Pinky": [-2.0, -4.0, -4.0]}

var corpo: Node3D
var modelo: Node3D
var esq: Skeleton3D
var espada: Node3D
var brilho: MeshInstance3D
var _ossos := {}
var _rest_q := {}
var _glob_q := {}
var _deltas := {}

# espada pedida pela pose (Corpo): centro da mão direita, direção da lâmina, linha do fio
var _ep := Vector3(0.2, 1.0, -0.2)
var _ed := Vector3(0, 0.5, -0.85)
var _ef := Vector3.UP
var _polo_d := Vector3(0.7, -0.2, 0.6)
var _esp_base_ant := Quaternion.IDENTITY
var _tem_base_ant := false
# mão esquerda: peso no cabo (0 livre .. 1 no cabo), alvo livre do pulso (Corpo), fechamento dos dedos
var _aux_peso := 0.0
var _aux_livre := Vector3(-0.3, 1.0, -0.2)
var _aux_dedos := 0.0             # -1 aberta, 0 relaxada, 1 empunhando
var _aux_ponto := ESP_AUX         # onde a mão esquerda segura (espaço da espada)
var _polo_e := Vector3(-0.7, -0.2, 0.6)
var _dedos_d := 1.0

# locomoção
var _vel_m := Vector3.ZERO
var _pos_ant := Vector3.INF
var _fase_m := 0.0
var _freio := 0.0
var _arranque := 0.0
var _mov_k := 0.0
var _corrida := 0.0
var _guarda_off := 0.0
var _postura := {}
var _alvos_pe := {}
var _pes_fixos := false           # o golpe põe os pés (sem passadas)

# transição entre ações e reações
var _ult_pose := {}
var _snap := {}
var _cf_t := 1.0
var _cf_dur := 0.0
var _acao_pose := ""
var _fase_pose := ""
var _t_morte := 0.0
var _t_atord := 0.0
var _hit_dir := Vector3.BACK
var _hit_ant := 0.0


func _ready() -> void:
	corpo = pivo(self, "Corpo", Vector3.ZERO)
	modelo = load("res://assets/pantera/guerreiro.fbx").instantiate()
	modelo.name = "Modelo_Guerreiro"
	modelo.scale = Vector3.ONE * S
	modelo.rotation_degrees.y = 180.0
	corpo.add_child(modelo)
	_aplicar_estilo(modelo)
	for ap in modelo.find_children("*", "AnimationPlayer", true, false):
		(ap as AnimationPlayer).stop()
		ap.queue_free()
	esq = modelo.find_children("*", "Skeleton3D", true, false)[0]
	for i in esq.get_bone_count():
		var n := esq.get_bone_name(i).trim_prefix("mixamorig_")
		_ossos[n] = i
		_rest_q[i] = esq.get_bone_rest(i).basis.get_rotation_quaternion()
		_glob_q[i] = esq.get_bone_global_rest(i).basis.get_rotation_quaternion()
	espada = pivo(corpo, "Espada", Vector3.ZERO)
	_espada_cristal(espada)
	# pose de guarda já no início (retratos e vitrine, que não animam)
	_postura = {"agacha": 0.0, "abre": 0.0, "avanco": 0.0}
	_deltas.clear()
	_guarda_superior()
	_aplicar_deltas()
	_alvos_pe = {}
	_base_pes()
	_pernas_ik()
	_posicionar_espada()


## Materiais estilizados, compartilhados por todas as Panteras (evita cópia por instância).
static var _mats_estilizados := {}


func _aplicar_estilo(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			if m is BaseMaterial3D and _mats_estilizados.has(m):
				mi.set_surface_override_material(s, _mats_estilizados[m])
			elif m is BaseMaterial3D:
				var nm := (m as BaseMaterial3D).duplicate() as BaseMaterial3D
				nm.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
				nm.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
				nm.roughness = 1.0
				nm.metallic = 0.0
				nm.metallic_texture = null
				nm.roughness_texture = null
				nm.normal_enabled = false
				nm.next_pass = Estilo.material_contorno(Estilo.Contorno.NORMAL, 0.012 / S)
				_mats_estilizados[m] = nm
				mi.set_surface_override_material(s, nm)
	for c in n.get_children():
		_aplicar_estilo(c)


func _espada_cristal(e: Node3D) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "EspadaCristal"
	mi.mesh = load("res://assets/pantera/espada_cristal.res")
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/pantera/espada_cristal.png")
	m.roughness = 0.6
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.next_pass = Estilo.material_contorno(Estilo.Contorno.NORMAL, 0.012 / ESCALA_CRISTAL)
	mi.material_override = m
	mi.scale = Vector3.ONE * ESCALA_CRISTAL
	mi.position = Vector3(0, -PUNHO_CRISTAL_Y * ESCALA_CRISTAL, 0)   # empunhadura da mão direita na origem
	e.add_child(mi)
	brilho = Estilo.peca(e, Estilo.esfera(0.16, 6, 3), Color(1.0, 0.35, 0.2), Vector3(0, 0.72, 0))
	var mb := StandardMaterial3D.new()
	mb.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mb.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mb.albedo_color = Color(1.0, 0.4, 0.2, 0.0)
	brilho.material_override = mb
	brilho.scale = Vector3(1.2, 5.0, 1.2)


## Pontos da espada no mundo (para medir o acerto): "ponta", "guarda", "pomo", "mao".
func ponto_espada(qual: String) -> Vector3:
	var y := {"ponta": ESP_PONTA, "guarda": ESP_GUARDA, "pomo": ESP_POMO, "mao": 0.0}.get(qual, 0.0) as float
	return espada.global_transform * Vector3(0, y, 0)


# ------------------------------------------------------------------ ossos

## Rotação no espaço do modelo (FBX: +Z frente, +X esquerda do personagem, +Y cima), em graus.
func _rot(osso: String, eixo: Vector3, graus: float) -> void:
	var i: int = _ossos[osso]
	var q := Quaternion(eixo.normalized(), deg_to_rad(graus))
	_deltas[i] = q * (_deltas.get(i, Quaternion.IDENTITY) as Quaternion)


func _aplicar_deltas() -> void:
	for i in esq.get_bone_count():
		var q: Quaternion = _rest_q[i]
		if _deltas.has(i):
			var g: Quaternion = _glob_q[i]
			q = q * (g.inverse() * (_deltas[i] as Quaternion) * g)
		esq.set_bone_pose_rotation(i, q)
		esq.set_bone_pose_position(i, esq.get_bone_rest(i).origin)
	esq.force_update_all_bone_transforms()


func _rel() -> Transform3D:
	return corpo.global_transform.affine_inverse() * esq.global_transform


func _para_esq(p: Vector3) -> Vector3:
	return _rel().affine_inverse() * p


func _girar_osso(osso: int, de: Vector3, para: Vector3) -> void:
	if de.length() < 1e-5 or para.length() < 1e-5:
		return
	var q := Quaternion(de.normalized(), para.normalized())
	var g := esq.get_bone_global_pose(osso)
	var nova := Basis(q) * g.basis
	var pai := esq.get_bone_parent(osso)
	var pb := esq.get_bone_global_pose(pai).basis if pai >= 0 else Basis.IDENTITY
	esq.set_bone_pose_rotation(osso, (pb.inverse() * nova).get_rotation_quaternion())
	esq.force_update_all_bone_transforms()


## IK de dois ossos (braço: Arm/ForeArm/Hand; perna: UpLeg/Leg/Foot). Alvo e polo no Corpo.
func _ik_ossos(n_a: String, n_b: String, n_c: String, alvo_c: Vector3, polo_c: Vector3) -> bool:
	var a: int = _ossos[n_a]
	var b: int = _ossos[n_b]
	var c: int = _ossos[n_c]
	var alvo := _para_esq(alvo_c)
	var polo := _para_esq(polo_c)
	var A := esq.get_bone_global_pose(a).origin
	var B := esq.get_bone_global_pose(b).origin
	var C := esq.get_bone_global_pose(c).origin
	var la := A.distance_to(B)
	var lb := B.distance_to(C)
	var at := alvo - A
	var d := clampf(at.length(), 0.01, (la + lb) * 0.999)
	var alcanca := at.length() <= (la + lb) * 1.02
	var eixo := at.normalized()
	var cos_a := clampf((la * la + d * d - lb * lb) / (2.0 * la * d), -1.0, 1.0)
	var perp := (polo - A) - eixo * (polo - A).dot(eixo)
	if perp.length() < 1e-4:
		perp = Vector3.DOWN
	perp = perp.normalized()
	var E := A + eixo * la * cos_a + perp * la * sqrt(1.0 - cos_a * cos_a)
	_girar_osso(a, B - A, E - A)
	B = esq.get_bone_global_pose(b).origin
	C = esq.get_bone_global_pose(c).origin
	_girar_osso(b, C - B, (A + eixo * d) - B)
	return alcanca


func _dedos(lado: String, fecha: float) -> void:
	for f in DEDOS:
		var p: Array = PEGA[f]
		var r: Array = MAO_RELAXADA[f]
		var a: Array = MAO_ABERTA[f]
		for k in 3:
			var g: float = lerpf(r[k], p[k], fecha) if fecha >= 0.0 else lerpf(r[k], a[k], -fecha)
			var i: int = _ossos[lado + "Hand" + f + str(k + 1)]
			esq.set_bone_pose_rotation(i, (_rest_q[i] as Quaternion) * Quaternion(Vector3.RIGHT, deg_to_rad(g)))
	esq.force_update_all_bone_transforms()


# ------------------------------------------------------------------ espada e mãos

## Pose da espada pedida pela animação (Corpo). `fio` = linha do fio (perpendicular à lâmina; o sinal não
## importa, a lâmina tem dois fios); `polo` = para onde o cotovelo direito aponta.
func _espada_em(pega: Vector3, dir: Vector3, fio: Vector3, polo := Vector3(0.7, -0.2, 0.6)) -> void:
	_ep = pega
	_ed = dir.normalized()
	_ef = fio
	_polo_d = polo


## Mão (osso) → espada: a lâmina sai pelo -Z da mão (lado do polegar) e os fios seguem os dedos.
func _mao_para_espada() -> Transform3D:
	var b := Basis(Quaternion(Vector3.UP, Vector3(0, 0, -1))) * Basis(Vector3.UP, PI * 0.5)
	return Transform3D(b, DESLOC_PUNHO)


func _posicionar_espada() -> void:
	var rel := _rel()
	var rel_inv := rel.affine_inverse()
	var esc := rel.basis.get_scale().x
	var rb := rel.basis.orthonormalized()
	# base da espada no Corpo, com os dois sinais possíveis do fio; fica a que menos torce o pulso e a mais
	# próxima do quadro anterior (sem estalo de 180°)
	var y := _ed
	var x0 := _ef - y * _ef.dot(y)
	if x0.length() < 1e-3:
		x0 = Vector3.UP - y * y.y if absf(y.y) < 0.9 else Vector3.RIGHT
	x0 = x0.normalized()
	var h: int = _ossos["RightHand"]
	var fa: int = _ossos["RightForeArm"]
	var T := _mao_para_espada()
	var melhor := -INF
	var base_e := Basis()
	for s in [1.0, -1.0]:
		var x: Vector3 = x0 * s
		var be := Basis(x, y, x.cross(y))
		var bh_c: Basis = be * T.basis.inverse()                  # mão no Corpo
		var bh: Basis = rb.inverse() * bh_c                        # mão no esqueleto
		var f := (esq.get_bone_global_pose(h).origin - esq.get_bone_global_pose(fa).origin).normalized()
		var nota := bh.y.normalized().dot(f)
		if _tem_base_ant:
			nota += 2.5 * (1.0 - _esp_base_ant.angle_to(be.get_rotation_quaternion()) / PI)
		if nota > melhor:
			melhor = nota
			base_e = be
	_esp_base_ant = base_e.get_rotation_quaternion()
	_tem_base_ant = true
	# mão direita: o centro do punho cai na pega; a rotação vem da espada
	var mao_c := Transform3D(base_e, _ep) * Transform3D(T.basis, T.origin * esc).affine_inverse()
	for _k in 2:
		_ik_ossos("RightArm", "RightForeArm", "RightHand", mao_c.origin, _polo_d)
	var pai := esq.get_bone_global_pose(fa).basis.orthonormalized()
	var bh_esq: Basis = rb.inverse() * mao_c.basis
	esq.set_bone_pose_rotation(h, (pai.inverse() * bh_esq.orthonormalized()).get_rotation_quaternion())
	esq.force_update_all_bone_transforms()
	_dedos("Right", _dedos_d)
	# a espada sai da mão real (referência contínua, mesmo se o braço não alcançar)
	var gh := esq.get_bone_global_pose(h)
	var mao_real := rel * Transform3D(gh.basis.orthonormalized(), gh.origin)
	espada.transform = Transform3D(mao_real.basis * T.basis, mao_real * (T.origin))
	espada.transform.basis = espada.transform.basis.orthonormalized()
	_mao_auxiliar(rel, rb)


## Mão esquerda: livre (braço acompanha a passada ou equilibra) ↔ no cabo, com o peso do IK misturado.
func _mao_auxiliar(rel: Transform3D, rb: Basis) -> void:
	var h: int = _ossos["LeftHand"]
	var fa: int = _ossos["LeftForeArm"]
	var T := _mao_para_espada()
	var esc := rel.basis.get_scale().x
	var w := clampf(_aux_peso, 0.0, 1.0)
	var pulso := _aux_livre
	var rot_alvo := Quaternion.IDENTITY
	if w > 0.0:
		var et := espada.transform
		var ponto: Vector3 = et * Vector3(0, _aux_ponto, 0)
		var base_m: Basis = et.basis * T.basis.inverse()          # mesma orientação da direita (pegada de duas mãos)
		var pulso_cabo := ponto - base_m * (DESLOC_PUNHO_ESQ * esc)    # o centro da palma cai no cabo
		pulso = _aux_livre.lerp(pulso_cabo, w)
		rot_alvo = (rb.inverse() * base_m).orthonormalized().get_rotation_quaternion()
	for _k in 2:
		_ik_ossos("LeftArm", "LeftForeArm", "LeftHand", pulso, _polo_e)
	var pai := esq.get_bone_global_pose(fa).basis.orthonormalized()
	var livre_q := (pai * Basis(_rest_q[h] as Quaternion)).get_rotation_quaternion()
	var q := livre_q.slerp(rot_alvo, w) if w > 0.0 else livre_q
	esq.set_bone_pose_rotation(h, (pai.inverse() * Basis(q)).get_rotation_quaternion())
	esq.force_update_all_bone_transforms()
	_dedos("Left", _aux_dedos)


## Entrada e saída da mão esquerda no cabo por um parâmetro 0..1 (0 livre, 1 empunhando): a palma chega ao cabo
## até 0,7 e os dedos só fecham depois; na saída os dedos abrem primeiro e a palma sai depois.
func _aux(k: float, livre: Vector3, polo := Vector3(-0.7, -0.2, 0.6), ponto := ESP_AUX) -> void:
	_aux_peso = smoothstep(0.0, 0.7, k)
	_aux_dedos = lerpf(-0.4, 1.0, smoothstep(0.7, 1.0, k)) if k > 0.0 else 0.0
	_aux_livre = livre
	_polo_e = polo
	_aux_ponto = ponto


# ------------------------------------------------------------------ animar

func animar(dt: float) -> void:
	var l := lutador
	_deltas.clear()
	corpo.position = Vector3.ZERO
	corpo.rotation = Vector3.ZERO
	modelo.position = Vector3.ZERO
	_pes_fixos = false
	_postura = {"agacha": 0.0, "abre": 0.0, "avanco": 0.0}
	_dedos_d = 1.0
	_t_morte = move_toward(_t_morte, 1.0 if l.morto else 0.0, dt * 1.6)
	_t_atord = move_toward(_t_atord, 1.0 if l.atordoado_t > 0.0 and not l.morto else 0.0, dt * 6.0)
	_medir_movimento(dt)
	_atualizar_guarda(dt)
	_inicio_transicao()
	var g := 0.0
	match l.acao:
		"espada": _pose_espada(l)
		"investida": _pose_investida(l)
		"cabo": _pose_cabo(l)
		"esquiva": _pose_esquiva(l)
		"ultimate": g = _pose_carregado(l)
		_: _guarda_superior()
	if not _pes_fixos:
		_camada_inferior(dt)
	_reacoes(l, dt)
	_aplicar_deltas()
	_pernas_ik()
	_posicionar_espada()
	_aplicar_transicao(dt)
	if Jogo.args.has("sem_efeitos"):
		g = 0.0                      # o brilho da carga é efeito visual
	(brilho.material_override as StandardMaterial3D).albedo_color.a = 0.55 * g * (0.8 + 0.2 * sin(tempo * 30.0))


## Lâmina no espaço do golpe: azimute (graus, + = à direita da linha do golpe), elevação (graus, + = para cima).
func _dir_golpe(fr: Vector3, az: float, el: float) -> Vector3:
	var dir := fr.rotated(Vector3.UP, deg_to_rad(-az))
	var lado := dir.cross(Vector3.UP).normalized()
	return dir.rotated(lado, deg_to_rad(el)).normalized()


## Linha do golpe no Corpo (descontado o giro visual da guarda).
func _frente_golpe(l: Lutador) -> Vector3:
	var fr := corpo.global_basis.inverse() * l.frente()
	fr.y = 0.0
	return fr.normalized() if fr.length() > 1e-3 else Vector3.FORWARD


func _sobre(fr: Vector3, p: Vector3) -> Vector3:
	## ponto dado no espaço do golpe (x = direita do golpe, y = cima, z = frente) → Corpo
	var dir := fr
	var lado := dir.cross(Vector3.UP).normalized()
	return lado * p.x + Vector3.UP * p.y + dir * p.z


# ------------------------------------------------------------------ locomoção

func _medir_movimento(dt: float) -> void:
	var p := lutador.global_position
	if _pos_ant == Vector3.INF:
		_pos_ant = p
	var v := (p - _pos_ant) / maxf(dt, 1e-4)
	v.y = 0.0
	_pos_ant = p
	if v.length() > 30.0 or lutador.acao in ["investida", "esquiva"]:
		v = Vector3.ZERO if lutador.acao in ["investida", "esquiva"] else _vel_m
	var antes := _vel_m.length()
	_vel_m = _vel_m.lerp(v, 1.0 - exp(-dt * 14.0))
	var vl := _vel_m.length()
	var acel := (vl - antes) / maxf(dt, 1e-4)
	var alvo_freio := clampf(-acel / 16.0, 0.0, 1.0) if vl > 0.5 else 0.0
	var alvo_arr := clampf(acel / 18.0, 0.0, 1.0) if vl < 5.0 else 0.0
	_freio = move_toward(_freio, alvo_freio, dt * (7.0 if alvo_freio > _freio else 2.5))
	_arranque = move_toward(_arranque, alvo_arr, dt * (8.0 if alvo_arr > _arranque else 3.0))
	_mov_k = move_toward(_mov_k, smoothstep(0.1, 1.0, vl), dt * 6.0)
	_corrida = move_toward(_corrida, smoothstep(2.5, 5.6, vl), dt * 4.0)


## Perto do oponente o tronco fica virado para ele e as pernas andam de lado ou de ré (só visual).
func _atualizar_guarda(dt: float) -> void:
	var l := lutador
	var alvo := 0.0
	var o := l.oponente
	if l.acao == "" and not l.morto and o != null and not o.morto:
		var d := o.global_position - l.global_position
		d.y = 0.0
		var dist := d.length()
		if dist > 0.1:
			var yaw_o := atan2(-d.x, -d.z)
			var w := smoothstep(9.0, 5.5, dist)
			if _vel_m.length() > 3.5:
				var yaw_m := atan2(-_vel_m.x, -_vel_m.z)
				if absf(angle_difference(yaw_o, yaw_m)) > deg_to_rad(115.0):
					w = 0.0
			alvo = angle_difference(l.yaw, yaw_o) * w
	_guarda_off = lerp_angle(_guarda_off, alvo, 1.0 - exp(-dt * (25.0 if l.acao != "" else 8.0)))
	corpo.rotation.y = _guarda_off


## Base parada: pé esquerdo à frente, direito atrás e aberto (guarda baixa, quadril encaixado).
func _base_pes() -> void:
	var abre := float(_postura.get("abre", 0.0))
	var av := float(_postura.get("avanco", 0.0))
	_alvos_pe["Left"] = [Vector3(-0.15 - abre, ALT_TORNOZELO, -0.2 - av), 0.0]
	_alvos_pe["Right"] = [Vector3(0.2 + abre, ALT_TORNOZELO, 0.2 + av * 0.4), 0.0]


## Camada inferior: no apoio o pé fica plantado (anda para trás na velocidade real do corpo); no balanço volta
## num arco. Serve para frente, lado e ré, para arrancar e para frear.
func _camada_inferior(dt: float) -> void:
	var v := _vel_m.length()
	var run := _corrida
	var k := _mov_k
	var beta := lerpf(0.62, 0.38, run)
	var a_max := lerpf(0.3, 0.5, run)
	var periodo := 1.0
	if v > 0.05:
		periodo = clampf(2.0 * a_max / (v * beta), 0.32, 1.1)
	_fase_m = fposmod(_fase_m + dt / periodo * smoothstep(0.05, 0.35, v), 1.0)
	var vl := corpo.global_transform.basis.inverse() * _vel_m
	vl.y = 0.0
	var dir := vl.normalized() if vl.length() > 0.05 else Vector3.FORWARD
	var lateral := absf(dir.x)
	var a := minf(v * periodo * beta * 0.5, a_max) * (1.0 - 0.4 * lateral)
	var agacha := 0.1 + 0.03 * run + float(_postura["agacha"]) + 0.07 * _freio + 0.04 * _arranque
	var bob := lerpf(0.02, 0.05, run) * k
	var fb := fposmod(_fase_m * 2.0 - beta * 0.5, 1.0)
	modelo.position.y = -agacha - bob * (0.5 + 0.5 * cos(TAU * fb))
	_base_pes()
	var x_esq := 0.0
	for lado in ["Left", "Right"]:
		var ph := fposmod(_fase_m + (0.0 if lado == "Left" else 0.5), 1.0)
		var x := 0.0
		var lift := 0.0
		var pitch := 0.0
		if ph < beta:
			var u := ph / beta
			x = lerpf(a, -a, u)
			pitch = 20.0 * smoothstep(0.55, 1.0, u)
		else:
			var u := (ph - beta) / (1.0 - beta)
			x = lerpf(-a, a, smoothstep(0.0, 1.0, u))
			lift = lerpf(0.09, 0.22, run) * sin(PI * u)
			pitch = lerpf(20.0, -14.0, smoothstep(0.0, 0.45, u)) * (1.0 - smoothstep(0.8, 1.0, u))
		if lado == "Left":
			x_esq = x / maxf(a, 0.01)
		var sx := -1.0 if lado == "Left" else 1.0
		var base: Vector3 = _alvos_pe[lado][0]
		var marcha := Vector3(sx * 0.15, 0.0, 0.0) + dir * x
		var pos := base.lerp(marcha, k)
		pos += dir * 0.22 * _freio * (1.0 if lado == "Left" else 0.6)
		pos.y = ALT_TORNOZELO + lift * k
		_alvos_pe[lado] = [pos, pitch * k]
	var frente_k := -dir.z * k
	var giro := (6.0 + 8.0 * run) * x_esq * frente_k
	_rot("Hips", Vector3.UP, -giro)
	_rot("Hips", Vector3.RIGHT, (4.0 + 10.0 * run) * frente_k - 9.0 * _freio + 6.0 * _arranque)
	_rot("Hips", Vector3.FORWARD, 3.0 * sin(TAU * _fase_m) * k)
	_rot("Spine", Vector3.UP, giro * 0.8)
	# de lado: o quadril se abre para a direção da passada
	_rot("Hips", Vector3.UP, 10.0 * dir.x * k * (1.0 - run))


func _pernas_ik() -> void:
	for lado in ["Left", "Right"]:
		var alvo: Array = _alvos_pe[lado]
		var sx := -1.0 if lado == "Left" else 1.0
		_ik_ossos(lado + "UpLeg", lado + "Leg", lado + "Foot", alvo[0], Vector3(sx * 0.2, 0.5, -0.9))
		_pe_plano(lado, alvo[1])


func _pe_plano(lado: String, pitch: float) -> void:
	var f: int = _ossos[lado + "Foot"]
	var pai := esq.get_bone_parent(f)
	var alvo := Basis(Quaternion(Vector3.RIGHT, deg_to_rad(pitch))) * Basis(_glob_q[f] as Quaternion)
	var pb := esq.get_bone_global_pose(pai).basis.orthonormalized()
	esq.set_bone_pose_rotation(f, (pb.inverse() * alvo).get_rotation_quaternion())
	esq.force_update_all_bone_transforms()


## Guarda assimétrica: ombro esquerdo à frente, espada na direita perto do quadril com a ponta na altura do
## peito do rival, braço esquerdo livre à frente do corpo. Andando, o braço livre acompanha a passada; na
## corrida a espada vai junto ao corpo, com a ponta para trás e longe das pernas.
func _guarda_superior() -> void:
	var k := _mov_k
	var run := _corrida * k
	var ph := TAU * _fase_m
	var resp := sin(tempo * 2.2) * 0.01 * (1.0 - k)
	_rot("Spine", Vector3.UP, -14.0 * (1.0 - run))           # peito girado: ombro esquerdo à frente
	_rot("Spine1", Vector3.UP, -6.0 * (1.0 - run))
	_rot("Head", Vector3.UP, 18.0 * (1.0 - run))
	_rot("Spine", Vector3.RIGHT, 8.0 + 16.0 * run - 16.0 * _freio + 10.0 * _arranque)
	_rot("Spine1", Vector3.RIGHT, 4.0 + 4.0 * run)
	_rot("Head", Vector3.RIGHT, -(8.0 + 20.0 * run) + 12.0 * _freio)
	var y_peito := 1.0 + resp - float(_postura.get("agacha", 0.0))
	# espada: guarda (ponta à frente, na linha do peito do rival) → corrida (junto ao corpo, ponta para trás)
	var pega_g := Vector3(0.21, y_peito - 0.05, -0.2)
	var dir_g := Vector3(-0.18, 0.42, -0.89)
	var pega_c := Vector3(0.27, y_peito - 0.12, 0.02)
	var dir_c := Vector3(0.12, 0.38, 0.92)
	var pega := pega_g.lerp(pega_c, run)
	var dir := dir_g.slerp(dir_c.normalized(), smoothstep(0.0, 1.0, run))
	# balanço na passada
	pega += Vector3(0.0, 0.02 * absf(sin(ph)), 0.05 * sin(ph)) * k
	pega += Vector3(0.0, 0.04, -0.06) * _freio
	_espada_em(pega, dir, Vector3.UP.lerp(Vector3.RIGHT, run), Vector3(0.8, -0.3, 0.5))
	# braço livre: à frente do peito na guarda; andando acompanha a passada (contrário à perna esquerda)
	var livre := Vector3(-0.2, y_peito + 0.02, -0.3)
	var balanco := Vector3(-0.26, y_peito - 0.15, 0.0) + Vector3(0.0, 0.05 * absf(cos(ph)), -0.22 * cos(ph))
	livre = livre.lerp(balanco, smoothstep(0.0, 0.6, k))
	livre += Vector3(0.0, 0.05, -0.1) * _freio
	_aux(0.0, livre, Vector3(-0.8, -0.6, 0.2))
	_aux_dedos = 0.0


# ------------------------------------------------------------------ transições

func _inicio_transicao() -> void:
	var l := lutador
	var fase := l.fase if l.acao in ["investida"] else ""
	if l.acao == _acao_pose and fase == _fase_pose:
		return
	if not _ult_pose.is_empty():
		_snap = _ult_pose
		_cf_t = 0.0
		if l.acao == "":
			_cf_dur = 0.2 if _acao_pose in ["ultimate", "investida"] else 0.14
		elif l.acao == _acao_pose:
			# troca de fase da Investida: no contato não mistura com a pose de um quadro atrás (a 21 m/s ela
			# estaria 36 cm mais longe e a lâmina entraria no rival); no erro, mistura curta
			_cf_dur = 0.0 if fase == "acertou" else 0.05
		else:
			_cf_dur = 0.05
	_acao_pose = l.acao
	_fase_pose = fase


func _aplicar_transicao(dt: float) -> void:
	_cf_t += dt
	if _cf_t < _cf_dur and not _snap.is_empty():
		var w := smoothstep(0.0, 1.0, _cf_t / _cf_dur)
		var rots: Array = _snap["rots"]
		for i in esq.get_bone_count():
			esq.set_bone_pose_rotation(i, (rots[i] as Quaternion).slerp(esq.get_bone_pose_rotation(i), w))
		esq.force_update_all_bone_transforms()
		modelo.position = (_snap["mp"] as Vector3).lerp(modelo.position, w)
		corpo.position = (_snap["cp"] as Vector3).lerp(corpo.position, w)
		var gh := esq.get_bone_global_pose(_ossos["RightHand"])
		var mao_real := _rel() * Transform3D(gh.basis.orthonormalized(), gh.origin)
		var T := _mao_para_espada()
		espada.transform = Transform3D((mao_real.basis * T.basis).orthonormalized(), mao_real * T.origin)
	var rots2 := []
	for i in esq.get_bone_count():
		rots2.append(esq.get_bone_pose_rotation(i))
	_ult_pose = {"rots": rots2, "mp": modelo.position, "cp": corpo.position}


# ------------------------------------------------------------------ curvas

## Catmull-Rom por chaves [[t, valor], ...] (float ou Vector3): passa pelas chaves sem parar nelas.
func _curva(chaves: Array, t: float) -> Variant:
	var n := chaves.size()
	if t <= float(chaves[0][0]):
		return chaves[0][1]
	if t >= float(chaves[n - 1][0]):
		return chaves[n - 1][1]
	var i := 0
	while i < n - 2 and t > float(chaves[i + 1][0]):
		i += 1
	var t0: float = chaves[i][0]
	var t1: float = chaves[i + 1][0]
	var u := (t - t0) / maxf(t1 - t0, 1e-5)
	var p1 = chaves[i][1]
	var p2 = chaves[i + 1][1]
	var p0 = chaves[i - 1][1] if i > 0 else p1
	var p3 = chaves[i + 2][1] if i + 2 < n else p2
	# tangentes escaladas pelo tamanho dos intervalos vizinhos (tempos não uniformes)
	var tp: float = chaves[i - 1][0] if i > 0 else t0 - (t1 - t0)
	var tn: float = chaves[i + 2][0] if i + 2 < n else t1 + (t1 - t0)
	var m1 = (p2 - p0) / (t1 - tp) * (t1 - t0) if i > 0 else (p2 - p1)
	var m2 = (p3 - p1) / (tn - t0) * (t1 - t0) if i + 2 < n else (p2 - p1)
	var u2 := u * u
	var u3 := u2 * u
	return p1 * (2 * u3 - 3 * u2 + 1) + m1 * (u3 - 2 * u2 + u) + p2 * (-2 * u3 + 3 * u2) + m2 * (u3 - u2)


# ------------------------------------------------------------------ ESPADA (ataque básico, uma mão)
## Kit: preparo 0,14 s = instante do dano (cone de 110°, 2,3 m); total 0,42 s; anda a 35% da velocidade.
## Corte de direita para a esquerda, levemente descendente: o quadril gira primeiro, o ombro leva a espada e o
## braço livre abre para trás e para a esquerda. A lâmina passa pela frente (azimute 0) exatamente em 0,14 s e
## varre a área útil (±55°) num intervalo curto em volta dele.
const ESP_T_ACERTO := 0.14
const ESP_AZ := [[0.0, 12.0], [0.07, 105.0], [0.14, 0.0], [0.2, -78.0], [0.3, -100.0], [0.42, -40.0]]
const ESP_EL := [[0.0, 26.0], [0.07, 38.0], [0.14, -4.0], [0.2, -20.0], [0.3, -28.0], [0.42, 6.0]]
const ESP_PEGA := [[0.0, Vector3(0.2, 0.95, 0.2)], [0.07, Vector3(0.33, 1.22, 0.02)], [0.14, Vector3(0.08, 1.06, 0.42)],
	[0.2, Vector3(-0.18, 0.98, 0.32)], [0.3, Vector3(-0.24, 0.92, 0.18)], [0.42, Vector3(0.12, 0.95, 0.18)]]
const ESP_QUADRIL := [[0.0, 0.0], [0.07, -24.0], [0.14, 16.0], [0.22, 28.0], [0.42, 8.0]]
const ESP_TRONCO := [[0.0, -14.0], [0.07, -32.0], [0.14, 2.0], [0.2, 26.0], [0.3, 30.0], [0.42, 4.0]]

func _pose_espada(l: Lutador) -> void:
	var t := l.acao_t
	var fr := _frente_golpe(l)
	var az: float = _curva(ESP_AZ, t)
	var el: float = _curva(ESP_EL, t)
	var quadril: float = _curva(ESP_QUADRIL, t)
	var tronco: float = _curva(ESP_TRONCO, t)
	_rot("Hips", Vector3.UP, quadril)
	_rot("Spine", Vector3.UP, tronco * 0.55)
	_rot("Spine1", Vector3.UP, tronco * 0.3)
	_rot("Spine2", Vector3.UP, tronco * 0.15)
	_rot("Head", Vector3.UP, -(quadril + tronco) * 0.9)      # o olhar fica na linha do golpe
	var inclina := 10.0 + 8.0 * smoothstep(0.05, 0.16, t) * (1.0 - smoothstep(0.25, 0.42, t))
	_rot("Spine", Vector3.RIGHT, inclina)
	_rot("Head", Vector3.RIGHT, -inclina * 0.7)
	var carga := smoothstep(0.1, 0.16, t) * (1.0 - smoothstep(0.26, 0.42, t))
	_postura = {"agacha": 0.03 + 0.04 * carga, "abre": 0.02, "avanco": 0.1 * carga}
	modelo.position.z = -0.05 * carga                       # o peso vai para o pé da frente no corte
	var dir := _dir_golpe(fr, az, el)
	var pega := _sobre(fr, _curva(ESP_PEGA, t) as Vector3)
	var tang := Vector3.UP.cross(dir)
	var fio := Vector3.UP.lerp(tang, smoothstep(0.0, 0.07, t) * (1.0 - smoothstep(0.3, 0.42, t)))
	_espada_em(pega, dir, fio, Vector3(0.8, -0.4, 0.4))
	# braço livre: estende para a frente na carga e abre para trás e para a esquerda no corte (contrapeso)
	var livre := _sobre(fr, (_curva([[0.0, Vector3(-0.2, 1.0, 0.3)], [0.07, Vector3(-0.3, 1.12, 0.35)],
		[0.14, Vector3(-0.42, 1.05, 0.05)], [0.24, Vector3(-0.48, 1.0, -0.12)], [0.42, Vector3(-0.28, 0.98, 0.12)]], t) as Vector3))
	_aux(0.0, livre, Vector3(-0.9, -0.4, 0.2))
	_aux_dedos = lerpf(0.0, -0.6, carga)


# ------------------------------------------------------------------ INVESTIDA
## Kit: preparo 0,15 s parado; avanço a 21 m/s por até 0,42 s; acerta num cone de 1,1 m à frente → "acertou"
## (0,3 s parado); não acerta → "recuperando" (1,2 s, exposto). A mão esquerda entra no cabo no preparo e as
## duas mãos guiam a ponta na arrancada. No acerto: freada e o corpo recua com o contato. No erro: a espada
## crava no chão e o esforço de tirá-la marca a janela de punição.
func _pose_investida(l: Lutador) -> void:
	var fr := _frente_golpe(l)
	var h := l.kit.h1
	var tf := l._t_fase()
	_pes_fixos = true
	match l.fase:
		"preparo":
			var u := clampf(l.acao_t / h.preparo, 0.0, 1.0)
			var k := smoothstep(0.0, 1.0, u)
			_tronco(fr, -10.0 * k, 10.0 + 14.0 * k)
			modelo.position.y = -0.1 - 0.1 * k
			modelo.position.z = 0.06 * k                     # peso atrás, pronto para explodir
			_pes(fr, Vector3(-0.16, 0, -0.28 - 0.06 * k), Vector3(0.22, 0, 0.3 + 0.08 * k), 0.0, 18.0 * k)
			var pega := _sobre(fr, Vector3(0.18, 1.0, 0.2).lerp(Vector3(0.12, 0.98, 0.05), k))
			var dir := _dir_golpe(fr, lerpf(10.0, 2.0, k), lerpf(26.0, -2.0, k))
			_espada_em(pega, dir, Vector3.UP, Vector3(0.8, -0.5, 0.3))
			_aux(clampf(u * 1.35, 0.0, 1.0), _sobre(fr, Vector3(-0.2, 1.0, 0.3)), Vector3(-0.8, -0.5, 0.3))
		"avanco":
			var s := clampf(tf / h.duracao, 0.0, 1.0)
			var k := smoothstep(0.0, 0.25, s)
			_tronco(fr, -4.0, 26.0 * k + 6.0)
			modelo.position.y = -0.2 + 0.04 * sin(PI * clampf(tf / 0.12, 0.0, 1.0))
			# passada longa de arrancada: pé da frente alcança, o de trás empurra com o calcanhar alto
			var alt := fmod(tf * 9.0, 1.0)
			var frente_e := lerpf(-0.45, -0.62, sin(PI * alt))
			_pes(fr, Vector3(-0.14, 0.04 * sin(PI * alt), frente_e), Vector3(0.18, 0.12, 0.62), -10.0, 40.0)
			var pega := _sobre(fr, Vector3(0.05, 1.0, 0.05).lerp(Vector3(0.02, 1.02, 0.42), k))
			var dir := _dir_golpe(fr, 0.0, -3.0)
			var pd := _ponta_na_superficie(l, fr, pega, dir)
			_espada_em(pd[0], pd[1], Vector3.UP, Vector3(0.8, -0.6, 0.2))
			_aux(1.0, Vector3.ZERO, Vector3(-0.8, -0.6, 0.2))
		"acertou":
			# contato: a espada para, o corpo recua com o choque e os pés escorregam na freada
			var r := clampf(tf / 0.3, 0.0, 1.0)
			var choque := smoothstep(0.0, 0.06, tf) * exp(-tf / 0.1)
			_tronco(fr, -4.0, 30.0 - 18.0 * choque - 14.0 * smoothstep(0.4, 1.0, r))
			modelo.position.y = -0.22 + 0.08 * smoothstep(0.3, 1.0, r)
			modelo.position.z = 0.1 * choque
			var desliza := smoothstep(0.0, 0.5, r)
			_pes(fr, Vector3(-0.14, 0.0, -0.5 - 0.15 * desliza), Vector3(0.2, 0.0, 0.42 - 0.1 * desliza), -6.0 * (1.0 - desliza), 20.0 * (1.0 - desliza))
			var pega := _sobre(fr, Vector3(0.02, 1.02, 0.42 - 0.12 * choque).lerp(Vector3(0.12, 0.98, 0.2), smoothstep(0.5, 1.0, r)))
			var dir := _dir_golpe(fr, 0.0, lerpf(-3.0, 18.0, smoothstep(0.4, 1.0, r)))
			var pd := _ponta_na_superficie(l, fr, pega, dir)
			_espada_em(pd[0], pd[1], Vector3.UP, Vector3(0.8, -0.6, 0.2))
			var solta := smoothstep(0.55, 1.0, r)
			_aux(1.0 - solta, _sobre(fr, Vector3(-0.22, 1.0, 0.25)), Vector3(-0.8, -0.6, 0.2))
		"recuperando":
			_pose_investida_cravada(l, fr, clampf(tf / h.recuperacao, 0.0, 1.0), tf)
		_:
			_guarda_superior()
			_pes_fixos = false


## A ponta não entra no corpo do rival à frente: no contato a lâmina é empurrada para cima até a ponta ficar
## na superfície dele (o choque levanta a espada); devolve [pega, dir].
func _ponta_na_superficie(l: Lutador, fr: Vector3, pega: Vector3, dir: Vector3) -> Array:
	var o := l.oponente
	if o == null or o.morto:
		return [pega, dir]
	var rel_o := corpo.global_basis.inverse() * (o.global_position - l.global_position)
	var lateral := (rel_o - fr * rel_o.dot(fr))
	lateral.y = 0.0
	if lateral.length() > o.kit.raio + 0.3:
		return [pega, dir]
	var sup := rel_o.dot(fr) - o.kit.raio
	var p := pega
	var livre := sup - p.dot(fr)                           # quanto de lâmina cabe à frente da pega
	if livre < 0.15:
		p -= fr * (0.15 - livre)
		livre = 0.15
	var horiz := dir.dot(fr) * ESP_PONTA
	if horiz <= livre:
		return [p, dir]
	var el := acos(clampf(livre / ESP_PONTA, 0.0, 1.0))
	var lado := fr.cross(Vector3.UP).normalized()
	return [p, fr.rotated(lado, el).normalized()]


## Erro: a ponta crava no chão à frente; o Guerreiro puxa com as duas mãos (tranco, recua o quadril) e só
## solta perto do fim da recuperação de 1,2 s, voltando à guarda.
func _pose_investida_cravada(_l: Lutador, fr: Vector3, r: float, tf: float) -> void:
	var crava := smoothstep(0.0, 0.1, r)               # a ponta desce e entra no chão
	var sai := smoothstep(0.72, 0.8, r)                 # a espada sai do chão
	var volta := smoothstep(0.8, 1.0, r)
	var puxa := smoothstep(0.15, 0.7, r) * (1.0 - sai)
	var tranco := 0.5 + 0.5 * sin(tf * 22.0)            # puxões curtos
	_tronco(fr, -4.0, lerpf(30.0, 38.0, crava) - 22.0 * puxa - 6.0 * tranco * puxa - 20.0 * volta * 0.0)
	modelo.position.y = -0.22 + 0.04 * puxa - 0.02 * tranco * puxa + 0.12 * volta
	modelo.position.z = 0.08 * puxa
	_pes(fr, Vector3(-0.14, 0.0, -0.62 + 0.3 * volta), Vector3(0.2, 0.0, 0.4 - 0.15 * volta), -6.0 * (1.0 - volta), 10.0 * (1.0 - volta))
	# ponta fincada a 1,25 m à frente: a pega gira em volta dela enquanto ele puxa
	var ponta := _sobre(fr, Vector3(0.02, 0.0, 1.12))
	var el := lerpf(-3.0, -52.0, crava) + 14.0 * puxa + 3.0 * tranco * puxa
	var dir := _dir_golpe(fr, 0.0, el)
	var pega := ponta - dir * (ESP_PONTA + 0.12 * (1.0 - crava))
	if sai > 0.0:
		var livre_pega := _sobre(fr, Vector3(0.12, 1.0, 0.28))
		var livre_dir := _dir_golpe(fr, 6.0, lerpf(-10.0, 24.0, volta))
		pega = pega.lerp(livre_pega.lerp(_sobre(fr, Vector3(0.2, 0.95, 0.2)), volta), sai)
		dir = dir.slerp(livre_dir, sai).normalized()
	_espada_em(pega, dir, Vector3.UP, Vector3(0.8, -0.7, 0.1))
	_aux(1.0 - smoothstep(0.86, 1.0, r), _sobre(fr, Vector3(-0.22, 1.0, 0.25)), Vector3(-0.8, -0.7, 0.1))


# ------------------------------------------------------------------ CABO (pomo)
## Kit: preparo 0,10 s = instante do dano (cone de 70°, 1,7 m; preciso dentro de 22° atordoa); total 0,38 s;
## parado. A espada vira junto ao corpo (lâmina para trás por cima do ombro, pomo à frente); a mão esquerda
## apoia o punho direito na preparação e o golpe é um soco curto de ombro e cotovelo com o pomo.
func _pose_cabo(l: Lutador) -> void:
	var fr := _frente_golpe(l)
	var h := l.kit.h2
	var t := l.acao_t
	_pes_fixos = true
	# alcance do pomo: até o rival (no instante do acerto), limitado ao que o braço e um meio passo alcançam
	var alvo_z := 0.7
	var o := l.oponente
	if o != null:
		var d := o.global_position - l.global_position
		d.y = 0.0
		alvo_z = clampf(d.length() - o.kit.raio, 0.42, 0.8)
	var arma := smoothstep(0.0, 0.06, t)                      # vira a espada (pomo à frente)
	var soco := smoothstep(0.045, h.preparo, t) * (1.0 - smoothstep(0.16, 0.32, t))
	var volta := smoothstep(0.2, h.duracao, t)
	_tronco(fr, lerpf(-14.0, -24.0, arma) + 30.0 * soco - 6.0 * volta, 10.0 + 8.0 * soco)
	modelo.position.y = -0.11 - 0.03 * soco
	var passo := clampf((alvo_z - 0.55) / 0.25, 0.0, 1.0) * soco   # meio passo se o rival está mais longe
	modelo.position.z = -0.2 * passo
	_pes(fr, Vector3(-0.15, 0.0, -0.22 - 0.2 * passo), Vector3(0.2, 0.0, 0.2), 0.0, 8.0 * soco)
	var dir_g := _dir_golpe(fr, 10.0, 26.0)
	var dir_c := (Vector3.UP * 0.78 + fr * -0.55 + fr.cross(Vector3.UP).normalized() * 0.3).normalized()
	var dir := dir_g.slerp(dir_c, arma * (1.0 - volta)).normalized()
	# pomo = pega - dir·0,127: a pega vai recolhida junto ao peito e sai num soco curto até o pomo tocar o rival
	var pomo_rec := _sobre(fr, Vector3(0.12, 1.08, 0.12))
	var pomo_soco := _sobre(fr, Vector3(0.04, 1.1, alvo_z))
	var pomo := pomo_rec.lerp(pomo_soco, soco)
	var pega := pomo + dir * (-ESP_POMO)
	pega = pega.lerp(_sobre(fr, Vector3(0.2, 0.95, 0.2)), volta)
	_espada_em(pega, dir, fr.cross(Vector3.UP), Vector3(0.9, -0.5, 0.2))
	# mão esquerda: apoia o punho direito durante a preparação e solta logo depois do golpe
	var k := smoothstep(0.0, 0.07, t) * (1.0 - smoothstep(0.14, 0.26, t))
	# a esquerda segura junto à guarda, por cima da direita: o pomo fica exposto abaixo das duas mãos
	_aux(k, _sobre(fr, Vector3(-0.2, 1.0, 0.25)), Vector3(-0.8, -0.6, 0.2), ESP_GUARDA)


# ------------------------------------------------------------------ ESQUIVA
## Kit: 3,8 m para o lado em 0,28 s. A lâmina fica recolhida junto ao corpo na mão direita, o braço livre faz
## contrapeso, o pé oposto à direção empurra e o joelho do lado da chegada absorve a freada.
func _pose_esquiva(l: Lutador) -> void:
	var h := l.kit.h3
	var u := clampf(l.acao_t / h.duracao, 0.0, 1.0)
	var fr := _frente_golpe(l)
	var dd: Vector3 = l.dados.get("dir", l.direita())
	var lado := 1.0 if dd.dot(l.direita()) >= 0.0 else -1.0
	var dir_c := corpo.global_basis.inverse() * dd
	dir_c.y = 0.0
	dir_c = dir_c.normalized()
	_pes_fixos = true
	var empurra := smoothstep(0.0, 0.3, u) * (1.0 - smoothstep(0.35, 0.6, u))
	var ar := smoothstep(0.2, 0.4, u) * (1.0 - smoothstep(0.68, 0.82, u))
	var chega := smoothstep(0.7, 0.85, u)
	var absorve := chega * (1.0 - smoothstep(0.88, 1.0, u) * 0.5)
	corpo.position.y = 0.13 * ar
	# o corpo inclina para a direção da esquiva e volta na chegada
	_rot("Hips", Vector3.FORWARD, 14.0 * lado * (empurra + ar) * (1.0 - chega * 0.7))
	_rot("Spine", Vector3.FORWARD, 8.0 * lado * ar)
	_rot("Spine", Vector3.RIGHT, 12.0 + 8.0 * absorve)
	_rot("Head", Vector3.FORWARD, -10.0 * lado * ar)
	modelo.position.y = -0.1 - 0.06 * empurra - 0.14 * absorve
	# pés: o de chegada (lado da esquiva) alcança e planta; o oposto empurra e vem junto no ar
	var chegada := "Right" if lado > 0.0 else "Left"
	var empurrao := "Left" if lado > 0.0 else "Right"
	var base_c := Vector3(0.2 * lado, 0.0, 0.0)
	var base_e := Vector3(-0.17 * lado, 0.0, 0.0)
	var p_chegada := base_c + dir_c * (0.22 * ar + 0.12 * chega) + Vector3(0, 0.16 * ar * (1.0 - chega), 0)
	var p_empurra := base_e - dir_c * 0.32 * empurra + Vector3(0, 0.12 * ar, 0) + dir_c * 0.1 * chega
	var pos := {chegada: p_chegada, empurrao: p_empurra}
	_alvos_pe["Left"] = [pos["Left"] + Vector3(0, ALT_TORNOZELO, -0.1), 30.0 * empurra if empurrao == "Left" else -10.0 * ar]
	_alvos_pe["Right"] = [pos["Right"] + Vector3(0, ALT_TORNOZELO, 0.12), 30.0 * empurra if empurrao == "Right" else -10.0 * ar]
	# espada recolhida junto ao corpo: a lâmina sobe junto ao braço, ponta para trás e para cima
	var rec := smoothstep(0.0, 0.25, u) * (1.0 - smoothstep(0.82, 1.0, u))
	var pega := Vector3(0.21, 0.95, -0.2).lerp(Vector3(0.24, 1.02, -0.04), rec)
	var dir := Vector3(-0.18, 0.42, -0.89).normalized().slerp(Vector3(0.08, 0.75, 0.65).normalized(), rec)
	_espada_em(pega, dir, Vector3.RIGHT, Vector3(0.9, -0.5, 0.3))
	# braço livre: contrapeso para o lado contrário do movimento
	var contra := Vector3(-0.55, 1.12, -0.05) if lado > 0.0 else Vector3(0.0, 1.18, -0.42)
	_aux(0.0, Vector3(-0.2, 1.0, -0.3).lerp(contra, smoothstep(0.0, 0.35, u) * (1.0 - smoothstep(0.8, 1.0, u))), Vector3(-0.9, -0.3, 0.3))
	_aux_dedos = -0.5 * ar


# ------------------------------------------------------------------ GOLPE CARREGADO (R)
## Kit: carga de 0,95 s (parado, mira devagar); em 0,95 s o dano (cone de 150°, 3,3 m) e o impacto no chão
## (evento "impacto" a 2 m à frente); mais 0,5 s. A mão esquerda entra no cabo durante a carga, as duas mãos
## conduzem o corte frontal de cima para baixo (a lâmina passa pela frente no instante do dano) e a auxiliar
## solta na recuperação.
const CARGA_EL := [[0.0, 26.0], [0.32, 104.0], [0.82, 112.0], [0.88, 122.0], [0.95, 0.0], [1.02, -34.0],
	[1.25, -36.0], [1.45, 22.0]]
const CARGA_PEGA := [[0.0, Vector3(0.2, 0.95, 0.2)], [0.32, Vector3(0.06, 1.36, 0.04)], [0.82, Vector3(0.05, 1.38, 0.02)],
	[0.88, Vector3(0.05, 1.41, -0.02)], [0.95, Vector3(0.02, 1.25, 0.5)], [1.02, Vector3(0.02, 0.92, 0.5)],
	[1.25, Vector3(0.04, 0.92, 0.46)], [1.45, Vector3(0.18, 0.96, 0.22)]]

func _pose_carregado(l: Lutador) -> float:
	var fr := _frente_golpe(l)
	var h := l.kit.h4
	var t := l.acao_t if l.fase == "preparo" else h.preparo + l._t_fase()
	_pes_fixos = true
	var carga := smoothstep(0.0, 0.35, t)
	var desce := smoothstep(0.86, 1.0, t)
	var fim := smoothstep(1.25, 1.45, t)
	# corpo: base larga e baixa; arqueia na carga e dobra no corte; o joelho da frente recebe o golpe
	_tronco(fr, -8.0 * carga * (1.0 - desce), lerpf(4.0, -8.0, carga) + 40.0 * desce * (1.0 - fim) + 8.0 * fim)
	var tremor := sin(tempo * 47.0) * 0.006 * carga * (1.0 - desce)
	modelo.position.y = -0.1 - 0.08 * carga - 0.1 * desce * (1.0 - fim) + tremor
	modelo.position.z = 0.05 * carga * (1.0 - desce) - 0.1 * desce * (1.0 - fim)
	_pes(fr, Vector3(-0.2, 0.0, -0.3 - 0.12 * desce * (1.0 - fim)), Vector3(0.24, 0.0, 0.3), 0.0, 10.0 * desce * (1.0 - fim))
	var el: float = _curva(CARGA_EL, t)
	var dir := _dir_golpe(fr, 0.0, el)
	var lado := fr.cross(Vector3.UP).normalized()
	_espada_em(_sobre(fr, _curva(CARGA_PEGA, t) as Vector3), dir, dir.cross(lado), Vector3(0.8, -0.3, 0.4))
	# a mão esquerda entra no cabo na carga (palma até ~0,45 s, dedos fecham até ~0,55 s) e solta no fim
	var k := smoothstep(0.18, 0.55, t) * (1.0 - smoothstep(1.25, 1.4, t))
	_aux(k, _sobre(fr, Vector3(-0.22, 1.05, 0.25)), Vector3(-0.8, -0.3, 0.4))
	return smoothstep(0.1, h.preparo, t) * (1.0 - smoothstep(h.preparo, h.preparo + 0.15, t))


# ------------------------------------------------------------------ apoio das poses

## Tronco no espaço do golpe: giro (graus, + = para a esquerda) e inclinação para a frente; o olhar compensa.
func _tronco(_fr: Vector3, giro: float, inclina: float) -> void:
	_rot("Hips", Vector3.UP, giro * 0.5)
	_rot("Spine", Vector3.UP, giro * 0.3)
	_rot("Spine1", Vector3.UP, giro * 0.2)
	_rot("Head", Vector3.UP, -giro)
	_rot("Spine", Vector3.RIGHT, inclina * 0.6)
	_rot("Spine1", Vector3.RIGHT, inclina * 0.3)
	_rot("Head", Vector3.RIGHT, -inclina * 0.7)


## Pés no espaço do golpe (x direita, z frente): esquerdo e direito, inclinação de cada pé.
func _pes(fr: Vector3, e: Vector3, d: Vector3, pitch_e := 0.0, pitch_d := 0.0) -> void:
	var pe_e := _sobre(fr, Vector3(e.x, 0.0, -e.z)) + Vector3(0, ALT_TORNOZELO + e.y, 0)
	var pe_d := _sobre(fr, Vector3(d.x, 0.0, -d.z)) + Vector3(0, ALT_TORNOZELO + d.y, 0)
	_alvos_pe["Left"] = [pe_e, pitch_e]
	_alvos_pe["Right"] = [pe_d, pitch_d]


# ------------------------------------------------------------------ reações

func _reacoes(l: Lutador, _dt: float) -> void:
	# dano: o tronco recua para longe de onde veio o golpe e a cabeça acompanha
	if l.hit_t > 0.0 and not l.morto:
		var k := clampf(l.hit_t / 0.15, 0.0, 1.0)
		_rot("Spine", Vector3.RIGHT, -14.0 * k)
		_rot("Spine1", Vector3.RIGHT, -6.0 * k)
		_rot("Head", Vector3.RIGHT, -10.0 * k)
		_rot("Spine", Vector3.FORWARD, 6.0 * k * sin(tempo * 3.0))
		modelo.position.z += 0.05 * k
	# atordoado: joelhos cedem, tronco cai para a frente, cabeça gira, a ponta da espada desce ao chão
	if _t_atord > 0.0:
		var a := _t_atord
		_rot("Spine", Vector3.RIGHT, 14.0 * a)
		_rot("Head", Vector3.FORWARD, sin(tempo * 7.0) * 14.0 * a)
		_rot("Head", Vector3.RIGHT, (10.0 + 6.0 * cos(tempo * 7.0)) * a)
		modelo.position.y -= 0.08 * a
		modelo.position.x += 0.03 * sin(tempo * 3.5) * a
		var dir := _ed.slerp(Vector3(0.1, -0.75, -0.65).normalized(), a).normalized()
		_espada_em(_ep.lerp(Vector3(0.22, 0.85, -0.12), a), dir, Vector3.UP.lerp(Vector3.FORWARD, a), _polo_d)
		_aux(0.0, _aux_livre.lerp(Vector3(-0.28, 0.82, -0.02), a), _polo_e)
		_aux_dedos = 0.0
	# derrota: os joelhos cedem e ele tomba para trás; a mão direita afrouxa
	if _t_morte > 0.0:
		var m := _t_morte
		var cai := smoothstep(0.25, 1.0, m)
		_pes_fixos = true
		_base_pes()
		modelo.position.y = -0.35 * smoothstep(0.0, 0.4, m) + 0.25 * cai
		corpo.rotation.x = deg_to_rad(82.0 * cai)
		corpo.position.y = 0.18 * cai
		corpo.position.z = 0.35 * cai
		_rot("Spine", Vector3.RIGHT, 10.0 * (1.0 - cai))
		_rot("Head", Vector3.RIGHT, -16.0 * cai)
		_dedos_d = lerpf(1.0, 0.55, cai)
		_espada_em(Vector3(0.36, 0.7, 0.0).lerp(Vector3(0.5, 0.6, 0.15), cai), Vector3(0.6, -0.1, -0.8), Vector3.UP, Vector3(0.9, 0.0, 0.3))
		_aux(0.0, Vector3(-0.45, 0.75, 0.05), Vector3(-0.9, 0.0, 0.3))


## Medição (testes): erro da mão direita (pega pedida × espada posta), distância da palma esquerda ao ponto do
## cabo, peso do IK e fechamento dos dedos da mão esquerda.
func medir_maos() -> Dictionary:
	var gh := esq.get_bone_global_pose(_ossos["LeftHand"])
	var rel := _rel()
	var palma: Vector3 = rel * (gh * DESLOC_PUNHO_ESQ)
	var cabo: Vector3 = espada.transform * Vector3(0, _aux_ponto, 0)
	return {"erro_d": espada.transform.origin.distance_to(_ep), "erro_e": palma.distance_to(cabo),
		"peso": _aux_peso, "dedos": _aux_dedos}
