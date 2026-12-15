extends VisualBase
## Saru — modelo Meshy riggado (Saru_rig.fbx, esqueleto estilo Mixamo, 22 ossos) com os pesos de pele corrigidos
## (saru_malha_limpa.res, gerada por gera_malha_limpa.gd) e o bastão telescópico feito em código.
##
## ANIMAÇÕES PROVISÓRIAS: o FBX não traz nenhum clipe (só "rest"), então toda a animação é feita aqui nos ossos,
## lida do estado do Lutador (acao, fase, acao_t, dados), como no Golem. Os nomes da especificação
## (Saru_Idle, Saru_Run, Saru_Attack_01..03, Saru_Staff_Extend/Retract, Saru_Defense_*, Saru_Vault_*, Saru_Ult_*,
## Saru_Hit, Saru_Stun, Saru_Death) correspondem às funções _pose_* abaixo e podem ser trocados por clipes reais.
##
## O bastão é o elemento principal: cada pose define onde ele está (pega, direção, comprimento) a partir dos MESMOS
## dados da hitbox (ângulo da varredura, ponta do Bastão Extensível, faixa da ultimate); as duas mãos seguem a pega
## por IK de dois ossos. Assim mão e bastão não se separam e a arma coincide com a área de dano.
##
## Convenções: no nó Corpo, -Z = frente, +X = direita, metros do jogo. O FBX olha para +Z e é girado 180°.

const MODELO := "res://personagens/saru/Saru_rig.fbx"
const MALHA_LIMPA := "res://personagens/saru/saru_malha_limpa.res"
const ALTURA_FBX := 1.9
const S := 1.6 / ALTURA_FBX        # no jogo o Saru tem 1,6 m

const COR_MADEIRA := Color("a3482a")
const COR_METAL := Color("d4a53c")
const COR_FAIXA := Color("ead8ae")

var corpo: Node3D
var modelo: Node3D
var esq: Skeleton3D
var bastao: Node3D
var _tubos := {}
var _ossos := {}
var _rest_q := {}          # rotação local de repouso
var _glob_q := {}          # rotação global de repouso (espaço do esqueleto)
var _deltas := {}          # rotações no espaço do modelo, compostas por pose
var _passo := 0.0
var _t_morte := 0.0
var _giro_def := 0.0
var _rastro: MeshInstance3D
var _rastro_pts: Array = []
var _fase_ant := ""
var _acao_ant := ""
var _etapa_ant := 0
var _ind: SaruIndicadores
var _frente := 1.25
var _disco: MeshInstance3D
static var _mats := {}


func _ready() -> void:
	corpo = pivo(self, "Corpo", Vector3.ZERO)
	modelo = (load(MODELO) as PackedScene).instantiate()
	modelo.name = "Modelo_Meshy"
	modelo.scale = Vector3.ONE * S
	modelo.rotation.y = PI
	corpo.add_child(modelo)
	esq = modelo.find_children("*", "Skeleton3D", true, false)[0]
	var mi: MeshInstance3D = modelo.find_children("*", "MeshInstance3D", true, false)[0]
	mi.mesh = load(MALHA_LIMPA) as Mesh
	_estilo(mi)
	for ap in modelo.find_children("*", "AnimationPlayer", true, false):
		(ap as AnimationPlayer).stop()
		ap.queue_free()
	for i in esq.get_bone_count():
		var n := esq.get_bone_name(i).trim_prefix("mixamorig_")
		_ossos[n] = i
		_rest_q[i] = esq.get_bone_rest(i).basis.get_rotation_quaternion()
		_glob_q[i] = esq.get_bone_global_rest(i).basis.get_rotation_quaternion()
	_criar_bastao()
	_rastro = MeshInstance3D.new()
	_rastro.top_level = true
	_rastro.mesh = ImmediateMesh.new()
	var mr := StandardMaterial3D.new()
	mr.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mr.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mr.vertex_color_use_as_albedo = true
	mr.cull_mode = BaseMaterial3D.CULL_DISABLED
	_rastro.material_override = mr
	_rastro.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rastro)
	# pose de guarda já no início (retratos, vitrine e menu, que não animam)
	_pose_guarda(0.0)
	_aplicar_deltas()
	_maos_no_bastao(0.0, 0.26)


func configurar(l: Lutador) -> void:
	super.configurar(l)
	if l.partida != null:
		_ind = SaruIndicadores.new()
		_ind.name = "Indicadores"
		add_child(_ind)
		_ind.configurar(l)


## Cel shading + contorno, como nos outros lutadores (cores do Meshy mantidas). Material compartilhado.
func _estilo(mi: MeshInstance3D) -> void:
	for s in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(s)
		if not (m is BaseMaterial3D):
			continue
		if not _mats.has(m):
			var nm := (m as BaseMaterial3D).duplicate() as BaseMaterial3D
			nm.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
			nm.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
			nm.roughness = 1.0
			nm.metallic = 0.0
			nm.next_pass = Estilo.material_contorno(Estilo.Contorno.NORMAL, 0.018 / S)
			_mats[m] = nm
		mi.set_surface_override_material(s, _mats[m])


# ------------------------------------------------------------------ bastão telescópico

## Prisma de 8 lados ao longo de Z (-0,5..0,5), raio 1: escalado por (raio, raio, comprimento).
static var _malha_tubo: ArrayMesh

static func malha_tubo() -> ArrayMesh:
	if _malha_tubo == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var n := 8
		for i in n:
			var a0 := TAU * i / n
			var a1 := TAU * (i + 1) / n
			var p0 := Vector3(cos(a0), sin(a0), 0)
			var p1 := Vector3(cos(a1), sin(a1), 0)
			var nm := ((p0 + p1) * 0.5).normalized()
			st.set_normal(nm)
			for v in [p0 + Vector3(0, 0, -0.5), p1 + Vector3(0, 0, 0.5), p1 + Vector3(0, 0, -0.5),
					p0 + Vector3(0, 0, -0.5), p0 + Vector3(0, 0, 0.5), p1 + Vector3(0, 0, 0.5)]:
				st.add_vertex(v)
			for z in [-0.5, 0.5]:
				st.set_normal(Vector3(0, 0, signf(z)))
				if z > 0.0:
					st.add_vertex(Vector3(0, 0, z)); st.add_vertex(p0 + Vector3(0, 0, z)); st.add_vertex(p1 + Vector3(0, 0, z))
				else:
					st.add_vertex(Vector3(0, 0, z)); st.add_vertex(p1 + Vector3(0, 0, z)); st.add_vertex(p0 + Vector3(0, 0, z))
		_malha_tubo = st.commit()
	return _malha_tubo


func _tubo(nome: String, cor: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nome
	mi.mesh = malha_tubo()
	mi.material_override = Estilo.material(cor, Estilo.Contorno.NORMAL, 0.012)
	bastao.add_child(mi)
	_tubos[nome] = mi
	return mi


func _criar_bastao() -> void:
	bastao = Node3D.new()
	bastao.name = "Bastao"
	corpo.add_child(bastao)
	# frente (-Z): três tubos encaixados que deslizam; trás (+Z): tubo único; ponteiras de metal fixas
	_tubo("t1", COR_MADEIRA); _tubo("t2", COR_MADEIRA); _tubo("t3", COR_MADEIRA); _tubo("tras", COR_MADEIRA)
	_tubo("anel1", COR_METAL); _tubo("anel2", COR_METAL)
	_tubo("ponta", COR_METAL); _tubo("ponta_tras", COR_METAL)
	_tubo("faixa", COR_FAIXA)
	# borrão do giro da Defesa Giratória: disco frontal translúcido (não é uma bolha de 360°)
	_disco = MeshInstance3D.new()
	var cil := CylinderMesh.new()
	cil.top_radius = 1.0
	cil.bottom_radius = 1.0
	cil.height = 0.01
	cil.radial_segments = 24
	_disco.mesh = cil
	var md := StandardMaterial3D.new()
	md.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	md.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	md.albedo_color = Color(1.0, 0.86, 0.6, 0.0)
	md.cull_mode = BaseMaterial3D.CULL_DISABLED
	_disco.material_override = md
	_disco.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_disco.rotation_degrees = Vector3(90, 0, 0)
	_disco.visible = false
	corpo.add_child(_disco)


## Coloca um tubo de z0 a z1 (eixo local do bastão) com o raio dado.
func _pos_tubo(nome: String, z0: float, z1: float, r: float) -> void:
	var mi: MeshInstance3D = _tubos[nome]
	var c := absf(z1 - z0)
	mi.visible = c > 0.001
	mi.transform = Transform3D(Basis.from_scale(Vector3(r, r, maxf(c, 0.001))), Vector3(0, 0, (z0 + z1) * 0.5))


## pega = ponto da mão direita (Corpo), dir = rumo da ponta; frente/tras em metros; esp = espessura (1 = normal).
func _bastao(pega: Vector3, dir: Vector3, frente: float, tras: float, esp := 1.0) -> void:
	var d := dir.normalized()
	var up := Vector3.UP if absf(d.y) < 0.95 else Vector3.FORWARD
	bastao.transform = Transform3D(Basis.looking_at(d, up), pega)
	var a1 := frente * 0.45
	var a2 := frente * 0.75
	var tp := 0.07 * sqrt(esp)
	_pos_tubo("t1", 0.0, -a1, 0.028 * esp)
	_pos_tubo("t2", -a1, -a2, 0.023 * esp)
	_pos_tubo("t3", -a2, -(frente - tp), 0.018 * esp)
	_pos_tubo("anel1", -a1 + 0.012, -a1 - 0.012, 0.033 * esp)
	_pos_tubo("anel2", -a2 + 0.012, -a2 - 0.012, 0.028 * esp)
	_pos_tubo("ponta", -(frente - tp), -frente, 0.034 * esp)       # ponteira mantém a espessura
	_pos_tubo("tras", 0.0, tras - 0.06, 0.028 * esp)
	_pos_tubo("ponta_tras", tras - 0.06, tras, 0.034 * esp)
	_pos_tubo("faixa", -0.34, 0.1, 0.031 * esp)
	_frente = frente


## Ponto do bastão (Corpo) a `z` do ponto da pega ao longo da ponta.
func _no_bastao(z: float) -> Vector3:
	return bastao.transform * Vector3(0, 0, -z)


func ponta_mundo() -> Vector3:
	return bastao.global_transform * Vector3(0, 0, -_frente)


# ------------------------------------------------------------------ poses nos ossos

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


## Corpo → espaço do esqueleto.
func _para_esq(p: Vector3) -> Vector3:
	var rel := corpo.global_transform.affine_inverse() * esq.global_transform
	return rel.affine_inverse() * p


## Gira o osso (no espaço global do esqueleto) para que o vetor `de` aponte para `para`.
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


## IK de dois ossos: leva a mão (lado "Left"/"Right") até `alvo` (Corpo), cotovelo para o lado de `polo`.
## Devolve false se o alvo está fora do alcance do braço (a mão fica esticada na direção dele).
func _ik(lado: String, alvo_c: Vector3, polo_c: Vector3) -> bool:
	var a: int = _ossos[lado + "Arm"]
	var b: int = _ossos[lado + "ForeArm"]
	var c: int = _ossos[lado + "Hand"]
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


func _maos_no_bastao(z_dir: float, z_esq: float, esq_livre := false) -> void:
	_ik("Right", _no_bastao(z_dir), Vector3(0.55, 0.7, 0.35))
	if not esq_livre:
		if not _ik("Left", _no_bastao(z_esq), Vector3(-0.55, 0.7, 0.35)):
			pass


# ------------------------------------------------------------------ animar

func animar(dt: float) -> void:
	var l := lutador
	_deltas.clear()
	corpo.position = Vector3.ZERO
	corpo.rotation = Vector3.ZERO
	modelo.position.y = 0.0
	var alvo_morte := 1.0 if l.morto else 0.0
	_t_morte = move_toward(_t_morte, alvo_morte, dt * 2.5)
	var vel := clampf(l.velocidade_vis, 0.0, 1.2)
	_passo += dt * (2.0 + 9.0 * vel)
	_eventos_locais()
	var esq_livre := false
	var pega_z := [0.0, 0.26]
	_disco.visible = false     # z da mão direita e da esquerda no bastão
	match l.acao:
		SaruCombate.COMBO: esq_livre = _pose_ataque(l)
		SaruCombate.EXT: _pose_extensao(l)
		SaruCombate.DEFESA: pega_z = _pose_defesa(l, dt)
		SaruCombate.SALTO: pega_z = _pose_salto(l)
		SaruCombate.ULT: pega_z = _pose_ult(l)
		_: _pose_guarda(vel)
	if l.atordoado_t > 0.0 and not l.morto:
		_rot("Head", Vector3.FORWARD, sin(tempo * 9.0) * 14.0)
		_rot("Spine1", Vector3.RIGHT, 12.0)
	if l.hit_t > 0.0:
		_rot("Spine1", Vector3.RIGHT, -12.0 * l.hit_t / 0.15)
	if _t_morte > 0.0:
		corpo.rotation.x = deg_to_rad(80.0 * _t_morte)       # Saru_Death: tomba para trás
		corpo.position.y = 0.15 * _t_morte
	_aplicar_deltas()
	_maos_no_bastao(pega_z[0], pega_z[1], esq_livre)
	_atualizar_rastro(l)


## Idle / corrida: bastão atravessado na frente do peito, ponta para a esquerda e para cima.
func _pose_guarda(vel: float) -> void:
	var k := clampf(vel, 0.0, 1.0)
	var s := sin(_passo)
	var resp := sin(tempo * 2.4) * 0.012 * (1.0 - k)
	_pernas(k, s)
	_rot("Spine", Vector3.RIGHT, 8.0 + 10.0 * k)
	_rot("Head", Vector3.RIGHT, -6.0 - 8.0 * k)
	modelo.position.y = -0.04 - absf(s) * 0.05 * k + resp
	var pega := Vector3(0.17, 0.93 + resp + absf(s) * 0.02 * k, -0.28)
	var d := Vector3(-0.86, 0.36 - 0.1 * k, -0.38)
	_bastao(pega, d, 1.25, 0.75)


## Pernas: corrida (fase s) misturada com a base levemente flexionada.
func _pernas(k: float, s: float) -> void:
	var flex := 14.0
	_rot("LeftUpLeg", Vector3.RIGHT, -flex - 38.0 * s * k)
	_rot("RightUpLeg", Vector3.RIGHT, -flex + 38.0 * s * k)
	_rot("LeftLeg", Vector3.RIGHT, flex * 1.6 + 55.0 * maxf(0.0, s) * k)
	_rot("RightLeg", Vector3.RIGHT, flex * 1.6 + 55.0 * maxf(0.0, -s) * k)
	_rot("LeftFoot", Vector3.RIGHT, -6.0)
	_rot("RightFoot", Vector3.RIGHT, -6.0)


## Saru_Attack_01/02/03: o bastão segue exatamente o ângulo da varredura da hitbox (SaruCombate.angulo_varredura).
func _pose_ataque(l: Lutador) -> bool:
	var P := SaruCombate.par(l)
	var etapa := int(l.dados.get("etapa", 1))
	var tt := SaruCombate.tempos_etapa(l)
	var t0: float = tt[0]
	var t1: float = tt[1]
	var t2: float = tt[2]
	var t := l.acao_t
	var a_ini := SaruCombate.angulo_varredura(l, etapa, 0.0)
	var a_fim := SaruCombate.angulo_varredura(l, etapa, 1.0)
	var ang: float
	var ext := 0.0                # 0 = bastão normal, 1 = ponta no alcance da etapa
	if t < t0:
		var k := smoothstep(0.0, 1.0, t / maxf(t0, 0.01))
		ang = lerpf(0.0, a_ini * (1.12 if etapa == 3 else 1.05), k)      # antecipação (mais clara no 3º)
	elif t < t0 + t1:
		var s := (t - t0) / maxf(t1, 0.01)
		ang = SaruCombate.angulo_varredura(l, etapa, s)
		ext = 1.0
	else:
		var r := clampf((t - t0 - t1) / maxf(t2 - t0 - t1, 0.01), 0.0, 1.0)
		ang = lerpf(a_fim, a_fim * 0.6, r)
		ext = 1.0 - smoothstep(0.0, 0.5, r)
	var rad := deg_to_rad(ang)
	var giro := ang * (0.55 if etapa < 3 else 0.7)
	_rot("Spine", Vector3.UP, -giro * 0.45)
	_rot("Spine1", Vector3.UP, -giro * 0.35)
	_rot("Spine2", Vector3.UP, -giro * 0.2)
	_rot("Spine", Vector3.RIGHT, 14.0)
	_rot("Head", Vector3.UP, giro * 0.6)
	_pernas(0.0, 0.0)
	_rot("LeftUpLeg", Vector3.RIGHT, -16.0)
	_rot("RightUpLeg", Vector3.RIGHT, 10.0)
	modelo.position.y = -0.08
	if etapa == 3:
		modelo.position.y = -0.1 + 0.06 * sin(clampf((t - t0) / maxf(t1, 0.01), 0.0, 1.0) * PI)
	var dir := Vector3(sin(rad), 0.0, -cos(rad))
	var altura := 0.98
	if etapa == 2:
		# diagonal: começa baixo à esquerda e sobe para a direita
		var s2 := clampf((t - t0) / maxf(t1, 0.01), 0.0, 1.0)
		dir.y = lerpf(-0.28, 0.3, s2)
		altura = lerpf(0.86, 1.08, s2)
	var pega := Vector3(0.0, altura, 0.0) + Vector3(dir.x, 0, dir.z).normalized() * 0.3
	var alcance: float = P.combo_alcance[etapa - 1]
	var frente := lerpf(1.25, alcance - 0.3, ext)
	_bastao(pega, dir, frente, lerpf(0.75, 0.3, ext))
	return etapa == 3 and ext > 0.0 and absf(ang) > 70.0     # giro amplo: só a mão direita


## Saru_Staff_Extend / Saru_Staff_Retract: o bastão sai na linha da mira com a ponta em SaruCombate.ponta_ext.
func _pose_extensao(l: Lutador) -> void:
	var P := SaruCombate.par(l)
	var t := l.acao_t
	var firme := smoothstep(0.0, P.q_preparo, t)
	_rot("Spine", Vector3.UP, 22.0 * firme)
	_rot("Spine", Vector3.RIGHT, 10.0 + 8.0 * firme)
	_rot("Head", Vector3.UP, -18.0 * firme)
	_rot("LeftUpLeg", Vector3.RIGHT, -32.0 * firme)
	_rot("LeftLeg", Vector3.RIGHT, 30.0 * firme)
	_rot("RightUpLeg", Vector3.RIGHT, 18.0 * firme)
	_rot("RightLeg", Vector3.RIGHT, 22.0 * firme)
	modelo.position.y = -0.08 * firme
	var ponta := SaruCombate.ponta_ext(l)
	var recuo := 0.1 * (1.0 - smoothstep(P.q_preparo * 0.5, P.q_preparo, t)) * firme
	var pega := Vector3(0.1, P.altura_golpe - 0.08, -0.16 + recuo)
	_bastao(pega, Vector3(0, 0.0, -1.0), maxf(0.3, ponta - absf(pega.z)), 0.55)


## Saru_Defense_Start/Loop/End: bastão girando como hélice à frente do peito, mãos no centro.
func _pose_defesa(l: Lutador, dt: float) -> Array:
	var P := SaruCombate.par(l)
	var t := l.acao_t
	var k := smoothstep(0.0, P.def_preparo, t)
	if l.fase == "recuperacao":
		k = 1.0 - smoothstep(0.0, P.def_recuperacao, l._t_fase())
	_giro_def += dt * lerpf(4.0, 26.0, k)
	_pernas(0.0, 0.0)
	_rot("Spine", Vector3.RIGHT, 12.0)
	_rot("LeftUpLeg", Vector3.RIGHT, -12.0)
	_rot("RightUpLeg", Vector3.RIGHT, 6.0)
	modelo.position.y = -0.07
	var centro := Vector3(0.0, 1.03, -0.4)
	var d := Vector3(cos(_giro_def), sin(_giro_def), 0.0).lerp(Vector3(-0.86, 0.36, -0.38), 1.0 - k)
	_bastao(centro, d, 1.0, 1.0)
	_disco.visible = k > 0.05
	_disco.position = centro
	_disco.scale = Vector3.ONE * 1.0
	(_disco.material_override as StandardMaterial3D).albedo_color.a = 0.22 * k * (0.85 + 0.15 * sin(tempo * 40.0))
	return [0.06, -0.06]


## Saru_Vault_Start/Air/Land: bastão fincado à frente, arco do salto (só visual) e pouso agachado.
func _pose_salto(l: Lutador) -> Array:
	var P := SaruCombate.par(l)
	var s := SaruCombate.progresso_salto(l)
	if l.fase == "preparo":
		var k := smoothstep(0.0, P.salto_preparo, l.acao_t)
		_pernas(0.0, 0.0)
		_rot("LeftUpLeg", Vector3.RIGHT, -30.0 * k)
		_rot("RightUpLeg", Vector3.RIGHT, -30.0 * k)
		_rot("LeftLeg", Vector3.RIGHT, 50.0 * k)
		_rot("RightLeg", Vector3.RIGHT, 50.0 * k)
		_rot("Spine", Vector3.RIGHT, 22.0 * k)
		modelo.position.y = -0.16 * k
		var pega := Vector3(0.1, 1.0, -0.3)
		var chao := Vector3(0.0, 0.0, -1.1)
		_bastao(pega, chao - pega, pega.distance_to(chao), 0.45)
		return [0.0, 0.3]
	if l.fase == "ar":
		corpo.position.y = SaruCombate.altura_arco(l, s)
		var tuck := sin(s * PI)
		_rot("LeftUpLeg", Vector3.RIGHT, -70.0 * tuck)
		_rot("RightUpLeg", Vector3.RIGHT, -60.0 * tuck)
		_rot("LeftLeg", Vector3.RIGHT, 95.0 * tuck)
		_rot("RightLeg", Vector3.RIGHT, 90.0 * tuck)
		_rot("Spine", Vector3.RIGHT, 18.0 * tuck)
		# o bastão sai do chão e acompanha as mãos, deitado na diagonal acima da cabeça
		var pega2 := Vector3(0.12, lerpf(1.0, 1.28, tuck), lerpf(-0.3, -0.12, tuck))
		var d2 := Vector3(0.0, -0.9, -0.42).lerp(Vector3(-0.9, 0.25, -0.2), smoothstep(0.0, 0.35, s))
		_bastao(pega2, d2, lerpf(1.1, 1.25, s), 0.75)
		return [0.0, 0.26]
	# pouso
	var r := clampf(l._t_fase() / P.salto_pouso, 0.0, 1.0)
	var agacha := sin(r * PI) * 0.9 + (1.0 - r) * 0.1
	_pernas(0.0, 0.0)
	_rot("LeftUpLeg", Vector3.RIGHT, -40.0 * agacha)
	_rot("RightUpLeg", Vector3.RIGHT, -40.0 * agacha)
	_rot("LeftLeg", Vector3.RIGHT, 70.0 * agacha)
	_rot("RightLeg", Vector3.RIGHT, 70.0 * agacha)
	_rot("Spine", Vector3.RIGHT, 20.0 * agacha)
	modelo.position.y = -0.2 * agacha
	_bastao(Vector3(0.17, 0.9, -0.28), Vector3(-0.86, 0.36, -0.38), 1.25, 0.75)
	return [0.0, 0.26]


## Saru_Ult_Start/Impact/Recover: salta no lugar, ergue o bastão, que cresce até o comprimento da faixa,
## e o desce na linha travada; a ponta toca o chão no fim da faixa no instante do impacto.
func _pose_ult(l: Lutador) -> Array:
	var P := SaruCombate.par(l)
	var t := l.acao_t
	var L := float(l.dados.get("alcance", P.ult_alcance))
	var up := smoothstep(0.0, 0.35, t) * (1.0 - smoothstep(0.62, P.ult_preparo, t))
	corpo.position.y = 0.9 * up
	var cresce := smoothstep(0.25, 0.7, t)
	var desce := smoothstep(0.68, P.ult_preparo, t)
	var volta := 0.0
	if l.fase == "recuperacao":
		volta = smoothstep(0.0, P.ult_recuperacao * 0.7, l._t_fase())
	var esp := lerpf(1.0, 2.6, cresce) * (1.0 - volta) + volta
	var pega := Vector3(0.05, lerpf(1.25, 1.05, desce), lerpf(-0.12, -0.35, desce))
	# do alto (quase vertical, levemente para trás) até a ponta no chão no fim da faixa
	var chao := Vector3(0.0, 0.05, -L) - pega
	var dir := Vector3(0.0, 1.0, 0.18).normalized().slerp(chao.normalized(), desce)
	var frente := lerpf(1.25, chao.length(), cresce)
	if volta > 0.0:
		frente = lerpf(chao.length(), 1.25, volta)
		dir = chao.normalized().slerp(Vector3(-0.86, 0.36, -0.38).normalized(), volta)
	_rot("Spine", Vector3.RIGHT, lerpf(-14.0, 34.0, desce) * (1.0 - volta))
	_rot("Head", Vector3.RIGHT, lerpf(-10.0, -24.0, desce))
	var dobra := maxf(1.0 - up, 0.0) * 0.8 + desce * 0.4
	_pernas(0.0, 0.0)
	_rot("LeftUpLeg", Vector3.RIGHT, -40.0 * dobra - 20.0 * up)
	_rot("RightUpLeg", Vector3.RIGHT, -30.0 * dobra - 50.0 * up)
	_rot("LeftLeg", Vector3.RIGHT, 70.0 * dobra + 40.0 * up)
	_rot("RightLeg", Vector3.RIGHT, 60.0 * dobra + 80.0 * up)
	modelo.position.y = -0.12 * dobra
	_bastao(pega, dir, frente, 0.6, esp)
	return [0.0, 0.3]


# ------------------------------------------------------------------ rastro, sons e efeitos

func _atualizar_rastro(l: Lutador) -> void:
	var ativo := (l.acao == SaruCombate.COMBO and l.fase == "ativo") or (l.acao == SaruCombate.EXT and l.fase == "ativo") \
		or (l.acao == SaruCombate.ULT and l.acao_t > 0.68 and l.fase != "recuperacao")
	var ponta := bastao.global_transform * Vector3(0, 0, -_frente)
	var meio := bastao.global_transform * Vector3(0, 0, -_frente * 0.55)
	if ativo:
		_rastro_pts.push_front([ponta, meio, 0.0])
	for p in _rastro_pts:
		p[2] += get_process_delta_time()
	while _rastro_pts.size() > 0 and (_rastro_pts.back()[2] > 0.12 or _rastro_pts.size() > 9):
		_rastro_pts.pop_back()
	var im := _rastro.mesh as ImmediateMesh
	im.clear_surfaces()
	if _rastro_pts.size() < 2:
		return
	var cor := Color(1.0, 0.92, 0.7) if l.acao != SaruCombate.ULT else Color(1.0, 0.75, 0.4)
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in _rastro_pts.size():
		var a := 0.55 * (1.0 - float(i) / (_rastro_pts.size() - 1))
		im.surface_set_color(Color(cor, a))
		im.surface_add_vertex(_rastro_pts[i][0])
		im.surface_set_color(Color(cor, a * 0.2))
		im.surface_add_vertex(_rastro_pts[i][1])
	im.surface_end()


## Sons e efeitos que dependem só do estado sincronizado (funcionam igual no convidado da rede).
func _eventos_locais() -> void:
	var l := lutador
	var etapa := int(l.dados.get("etapa", 0))
	var mudou := l.acao != _acao_ant or l.fase != _fase_ant or (l.acao == SaruCombate.COMBO and etapa != _etapa_ant)
	if mudou and l.partida != null and not (l.partida.modo == "teste" and not Jogo.args.has("visual")):
		match [l.acao, l.fase]:
			[SaruCombate.COMBO, "ativo"]: SaruEfeitos.som(self, "balanco_forte" if etapa == 3 else "balanco")
			[SaruCombate.EXT, "ativo"]: SaruEfeitos.som(self, "extensao")
			[SaruCombate.EXT, "recuperacao"]: SaruEfeitos.som(self, "retracao")
			[SaruCombate.DEFESA, "ativo"]: SaruEfeitos.som(self, "giro")
			[SaruCombate.SALTO, "preparo"]: SaruEfeitos.som(self, "apoio")
			[SaruCombate.SALTO, "pouso"]: SaruEfeitos.som(self, "pouso")
			[SaruCombate.ULT, "preparo"]: SaruEfeitos.som(self, "extensao")
	_acao_ant = l.acao
	_fase_ant = l.fase
	_etapa_ant = etapa
