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
# bastão atual (para a transição entre poses)
var _bp := Vector3.ZERO
var _bd := Vector3.FORWARD
var _bt := 0.75
var _be := 1.0
# camada inferior (locomoção): velocidade medida no visual, fase da passada, frenagem, guarda
const ALT_TORNOZELO := 0.075
var _vel_m := Vector3.ZERO
var _pos_ant := Vector3.INF
var _fase_m := 0.0
var _freio := 0.0
var _mov_k := 0.0
var _corrida := 0.0
var _guarda_off := 0.0
var _postura := {}
var _alvos_pe := {}
# transição suave entre ações (pose final de cada quadro, congelada quando a ação muda)
var _ult_pose := {}
var _snap := {}
var _cf_t := 1.0
var _cf_dur := 0.0
var _acao_pose := ""
var _guarda_pendente: Array = []
# Salto Acrobático (só visual): ponto de apoio da ponta no mundo, giro final e estado da pirueta
var _salto_ativo := false
var _s_apoio := Vector3.ZERO
var _s_ponta0 := Vector3.ZERO
var _s_yaw0 := 0.0
var _s_yaw_fim := 0.0
var _s_fim_ok := false
var _s_ik_pernas := false
var _yaw_mundo_ant := 0.0      # bastão da guarda no peito em repouso; posto após o FK
static var _mats := {}

# ------------------------------------------------------------------ mãos e empunhadura
## Mãos reconstruídas no Blender (personagens/saru/blender/reconstroi_maos.py): cinco dedos separados com
## 3 falanges e polegar, ossos mixamorig_<Lado>Hand<Dedo>1..3 com o X local = eixo de flexão (+ fecha para a
## palma). Na pose de repouso a mão está aberta.
## Empunhadura (personagens/saru/blender/empunhadura.py), no quadro do osso da mão (Y do pulso às pontas, palma
## em +Z; unidades do modelo): a haste cruza a palma na diagonal (PEGA_EIXO, mais alta do lado do indicador)
## com o eixo em PEGA_CENTRO, encostada na palma e na base dos dedos; os ângulos fecham cada dedo e o polegar
## em volta dela sem atravessar a madeira (3 a 5 mm de folga).
const DEDOS := ["Thumb", "Index", "Middle", "Ring", "Pinky"]
const PEGA_CENTRO := Vector3(0.0, 0.15, 0.083)
const PEGA_EIXO := {"Left": Vector3(0.9842, -0.1772, 0.0), "Right": Vector3(0.9842, 0.1772, 0.0)}
const PEGA := {"Thumb": [37.5, 7.5, 60.0], "Index": [0.0, 52.5, 30.0], "Middle": [7.5, 60.0, 30.0],
	"Ring": [15.0, 52.5, 37.5], "Pinky": [22.5, 37.5, 30.0]}
const MAO_RELAXADA := {"Thumb": [8.0, 10.0, 10.0], "Index": [12.0, 20.0, 12.0], "Middle": [14.0, 24.0, 14.0],
	"Ring": [16.0, 26.0, 16.0], "Pinky": [18.0, 28.0, 18.0]}
const MAO_ABERTA := {"Thumb": [-5.0, 0.0, 0.0], "Index": [0.0, -3.0, -3.0], "Middle": [0.0, -3.0, -3.0],
	"Ring": [0.0, -3.0, -3.0], "Pinky": [0.0, -3.0, -3.0]}
var _pega_base_ant := {}                          # base da mão no quadro anterior (sem estalo de pulso)
var _pega_sinal := {"Left": 1.0, "Right": 1.0}   # lado da mão (polegar para a ponta ou para trás)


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
	_postura = {"agacha": 0.0, "abre": 0.0, "avanco": 0.0}
	_camada_superior_guarda()
	_aplicar_deltas()
	_por_guarda()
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
			nm.next_pass = _contorno_saru()
			_mats[m] = nm
		mi.set_surface_override_material(s, _mats[m])


## Contorno do Saru: o mesmo casco invertido do Estilo, com a largura multiplicada pelo alfa da cor do vértice
## (gera_malha_limpa.gd: 1 no corpo, menos na palma e nos dedos, que ficam a poucos mm uns dos outros).
static var _mat_contorno: ShaderMaterial

static func _contorno_saru() -> ShaderMaterial:
	if _mat_contorno == null:
		var sh := Shader.new()
		sh.code = """
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque, shadows_disabled;
uniform float largura = 0.025;
uniform vec4 cor : source_color = vec4(0.09, 0.07, 0.12, 1.0);
void vertex() { VERTEX += NORMAL * largura * COLOR.a; }
void fragment() { ALBEDO = cor.rgb; }
"""
		_mat_contorno = ShaderMaterial.new()
		_mat_contorno.shader = sh
		_mat_contorno.set_shader_parameter("largura", 0.018 / S)
		_mat_contorno.set_shader_parameter("cor", Estilo.COR_CONTORNO)
	return _mat_contorno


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
	var ep := minf(esp, ULT_PEGA_ESP)                  # trecho da empunhadura: cresce pouco
	_pos_tubo("t1", 0.0, -a1, 0.028 * ep)
	_pos_tubo("t2", -a1, -a2, 0.023 * esp)
	_pos_tubo("t3", -a2, -(frente - tp), 0.018 * esp)
	_pos_tubo("anel1", -a1 + 0.012, -a1 - 0.012, 0.033 * esp)
	_pos_tubo("anel2", -a2 + 0.012, -a2 - 0.012, 0.028 * esp)
	_pos_tubo("ponta", -(frente - tp), -frente, 0.034 * esp)       # ponteira mantém a espessura
	_pos_tubo("tras", 0.0, tras - 0.06, 0.028 * ep)
	_pos_tubo("ponta_tras", tras - 0.06, tras, 0.034 * ep)
	_pos_tubo("faixa", -0.34, 0.1, 0.031 * ep)
	_frente = frente
	_bp = pega
	_bd = d
	_bt = tras
	_be = esp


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
	return _ik_ossos(lado + "Arm", lado + "ForeArm", lado + "Hand", alvo_c, polo_c)


## IK de dois ossos genérico (braço: Arm/ForeArm/Hand; perna: UpLeg/Leg/Foot).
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


func _maos_no_bastao(z_dir: float, z_esq: float, esq_livre := false) -> void:
	# haste mais grossa na pegada (Bastão Colossal): os dedos abrem o suficiente para contornar a madeira
	var fecha := lerpf(1.0, 0.78, clampf((_be_pega() - 1.0) / (ULT_PEGA_ESP - 1.0), 0.0, 1.0))
	_empunhar("Right", _no_bastao(z_dir), Vector3(0.55, 0.7, 0.35))
	_dedos("Right", fecha)
	if not esq_livre:
		_empunhar("Left", _no_bastao(z_esq), Vector3(-0.55, 0.7, 0.35))
		_dedos("Left", fecha)
	else:
		_dedos("Left", 0.0)            # mão solta (golpes de uma mão): pose relaxada do modelo


func _be_pega() -> float:
	return minf(_be, ULT_PEGA_ESP)


## Leva a mão até o bastão com a haste dentro da palma: orienta a mão para o canal da palma (X local) seguir a
## haste, com o giro em volta dela que menos torce o pulso; o alvo do pulso fica deslocado para o centro do
## canal cair no eixo da haste; o IK do braço leva o pulso até lá. `ponto` está no eixo da haste (Corpo).
## Devolve a base global da mão (espaço do esqueleto) usada, para quem precisar misturar.
func _empunhar(lado: String, ponto: Vector3, polo: Vector3, mistura := 1.0) -> Basis:
	var h: int = _ossos[lado + "Hand"]
	var fa: int = _ossos[lado + "ForeArm"]
	var rel := corpo.global_transform.affine_inverse() * esq.global_transform
	var P := rel.affine_inverse() * ponto
	var D := (rel.affine_inverse().basis * (_dir_virtual.get(lado, _bd) as Vector3)).normalized()
	var base := Basis()
	for passo in 2:
		var gf := esq.get_bone_global_pose(fa)
		var gh := esq.get_bone_global_pose(h)
		var f := (gh.origin - gf.origin).normalized()
		# a palma "natural" para esse antebraço: a mão com a rotação de repouso em relação a ele
		var z_nat := (gf.basis * esq.get_bone_rest(h).basis).orthonormalized().z
		var melhor := -INF
		# no salto a mão não troca de lado na haste (segura do mesmo jeito do apoio ao pouso)
		var lados: Array = [_pega_sinal[lado]] if lutador != null and lutador.acao == SaruCombate.SALTO and _pega_base_ant.has(lado) else [1.0, -1.0]
		for s: float in lados:
			var x := D * s
			var y := f - x * f.dot(x)
			if y.length() < 1e-3:
				y = gh.basis.orthonormalized().y
			y = y.normalized()
			# o giro da mão em volta da haste parte do quadro anterior e só se aproxima aos poucos do que o
			# antebraço pede (20% por quadro): a mão nunca pula de um lado para o outro (sem estalo de pulso)
			if _pega_base_ant.has(lado):
				var y_ant: Vector3 = Basis(_pega_base_ant[lado] as Quaternion).y
				y_ant = y_ant - x * y_ant.dot(x)
				if y_ant.length() > 1e-3:
					y_ant = y_ant.normalized()
					var paralelo := smoothstep(0.75, 0.97, absf(f.dot(x)))     # antebraço quase na linha da haste
					y = y_ant.slerp(y, 0.2 * (1.0 - paralelo)).normalized()
			var b := Basis(x, y, x.cross(y))
			# continuidade: o lado que fica mais perto da mão do quadro anterior vale muito mais que a torção
			# ideal; sem isso, com o bastão girando rápido os dois lados empatam e a mão vira 180° (estalo)
			var nota := b.z.dot(z_nat) + (0.35 if s == _pega_sinal[lado] else 0.0)
			if _pega_base_ant.has(lado):
				var ant: Quaternion = _pega_base_ant[lado]
				nota += 2.0 * (1.0 - ant.angle_to(b.get_rotation_quaternion()) / PI)
			if nota > melhor:
				melhor = nota
				base = b
				if passo == 1:
					_pega_sinal[lado] = s
		# o canal da palma segue PEGA_EIXO (não o X da mão): gira a base em Z local para o eixo cair na haste
		var e: Vector3 = PEGA_EIXO[lado]
		base = base * Basis(Vector3(0, 0, 1), -atan2(e.y, e.x))
		var pulso := P - base * PEGA_CENTRO
		if mistura < 1.0:
			pulso = gh.origin.lerp(pulso, mistura)
		_ik_ossos(lado + "Arm", lado + "ForeArm", lado + "Hand", rel * pulso, polo)
	_pega_base_ant[lado] = base.get_rotation_quaternion()
	var pai := esq.get_bone_global_pose(fa).basis.orthonormalized()
	var atual := esq.get_bone_global_pose(h).basis.orthonormalized()
	var q := atual.get_rotation_quaternion().slerp(base.get_rotation_quaternion(), mistura)
	esq.set_bone_pose_rotation(h, (pai.inverse() * Basis(q)).get_rotation_quaternion())
	esq.force_update_all_bone_transforms()
	return base


## Mão saindo da haste (sai 0..1): parte da empunhadura e leva o pulso até `longe` (Corpo); a mão volta à
## rotação de repouso em relação ao antebraço conforme se afasta.
func _mao_soltando(lado: String, ponto: Vector3, longe: Vector3, polo: Vector3, sai: float) -> void:
	_empunhar(lado, ponto, polo)
	if sai <= 0.0:
		return
	var h: int = _ossos[lado + "Hand"]
	var rel := corpo.global_transform.affine_inverse() * esq.global_transform
	var pulso := rel * esq.get_bone_global_pose(h).origin
	var local_pega := esq.get_bone_pose_rotation(h)
	_ik_ossos(lado + "Arm", lado + "ForeArm", lado + "Hand", pulso.lerp(longe, sai), polo)
	esq.set_bone_pose_rotation(h, local_pega.slerp(_rest_q[h] as Quaternion, sai))
	esq.force_update_all_bone_transforms()


## Fechamento por dedo ({"Index": 0.5, ...}); dedos que faltam no dicionário ficam empunhando.
func _dedos_cada(lado: String, fecha: Dictionary) -> void:
	for f in DEDOS:
		var c: float = fecha.get(f, 1.0)
		var p: Array = PEGA[f]
		var r: Array = MAO_RELAXADA[f]
		var a: Array = MAO_ABERTA[f]
		for k in 3:
			var g: float = lerpf(r[k], p[k], c) if c >= 0.0 else lerpf(r[k], a[k], -c)
			var i: int = _ossos[lado + "Hand" + f + str(k + 1)]
			esq.set_bone_pose_rotation(i, (_rest_q[i] as Quaternion) * Quaternion(Vector3.RIGHT, deg_to_rad(g)))
	esq.force_update_all_bone_transforms()


## Dedos: fecha = 1 empunhadura (envolve a haste), 0 relaxada (meio fechada, sem bastão), -1 aberta.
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


# ------------------------------------------------------------------ animar

func animar(dt: float) -> void:
	var l := lutador
	_deltas.clear()
	corpo.position = Vector3.ZERO
	corpo.rotation = Vector3.ZERO
	modelo.position.y = 0.0
	modelo.position.z = 0.0
	modelo.position.x = 0.0
	_s_dedos_esq = {}
	_dir_virtual = {}
	_pe_extra = {}
	_s_esq_k = 0.0 if l.acao != SaruCombate.SALTO else _s_esq_k
	var alvo_morte := 1.0 if l.morto else 0.0
	_t_morte = move_toward(_t_morte, alvo_morte, dt * 2.5)
	_medir_movimento(dt)
	_atualizar_guarda(dt)
	_eventos_locais()
	_inicio_transicao()
	var corpo_inteiro := l.acao in [SaruCombate.SALTO, SaruCombate.ULT] or _t_morte > 0.0
	_s_ik_pernas = false
	_postura = {"agacha": 0.0, "abre": 0.0, "avanco": 0.0}
	_guarda_pendente = []
	var esq_livre := false
	var pega_z := [0.0, 0.26]        # z da mão direita e da esquerda no bastão
	_disco.visible = false
	# camada superior (coluna, cabeça, ombros, braços, bastão) — ou o corpo inteiro no salto e na ultimate
	match l.acao:
		SaruCombate.COMBO:
			esq_livre = _pose_ataque(l)
			pega_z = [0.0, _combo_zesq]
		SaruCombate.EXT: pega_z = _pose_extensao(l)
		SaruCombate.DEFESA:
			pega_z = _pose_defesa(l, dt)
			esq_livre = _s_esq_k > 0.0
		SaruCombate.SALTO:
			pega_z = _pose_salto(l)
			esq_livre = _s_esq_k > 0.0
		SaruCombate.ULT: pega_z = _pose_ult(l)
		_: _camada_superior_guarda()
	# camada inferior (quadril, pernas, pés): passadas na velocidade real, também durante golpes e defesa
	if not corpo_inteiro:
		_camada_inferior(dt)
		_ajustar_pes_golpe()
	if l.atordoado_t > 0.0 and not l.morto:
		_rot("Head", Vector3.FORWARD, sin(tempo * 9.0) * 14.0)
		_rot("Spine1", Vector3.RIGHT, 12.0)
	if l.hit_t > 0.0:
		_rot("Spine1", Vector3.RIGHT, -12.0 * l.hit_t / 0.15)
	if _t_morte > 0.0:
		corpo.rotation.x = deg_to_rad(80.0 * _t_morte)       # Saru_Death: tomba para trás
		corpo.position.y = 0.15 * _t_morte
	_aplicar_deltas()
	_por_guarda()
	if not corpo_inteiro or _s_ik_pernas:
		_pernas_ik()
	# IK das mãos depois de combinar as camadas: pegada firme, cotovelos livres para dobrar
	_maos_no_bastao(pega_z[0], pega_z[1], esq_livre)
	if l.acao in [SaruCombate.SALTO, SaruCombate.COMBO, SaruCombate.DEFESA] and _s_esq_k > 0.0:
		# troca de pegada: os dedos abrem primeiro e só então a mão sai da haste; o braço abre para equilibrar.
		# Na volta a mão chega aberta à haste e os dedos fecham de novo em volta dela.
		var aberta := Vector3(-0.42, 1.0 + modelo.position.y, -0.24) if l.acao == SaruCombate.SALTO \
			else (Vector3(-0.58, 1.02 + modelo.position.y, -0.08) if l.acao == SaruCombate.DEFESA \
			else Vector3(-0.55, 0.98 + modelo.position.y, 0.06))
		_mao_soltando("Left", _no_bastao(pega_z[1]), aberta, Vector3(-0.6, 0.3, 0.4), smoothstep(0.15, 1.0, _s_esq_k))
		_dedos_cada("Left", _s_dedos_esq)
	elif l.acao in [SaruCombate.SALTO, SaruCombate.COMBO, SaruCombate.DEFESA] and not _s_dedos_esq.is_empty():
		_dedos_cada("Left", _s_dedos_esq)
	_aplicar_transicao(dt, pega_z, esq_livre)
	_atualizar_rastro(l)
	if l.acao != SaruCombate.SALTO:
		_salto_ativo = false
		_yaw_mundo_ant = l.yaw + corpo.rotation.y


# ------------------------------------------------------------------ locomoção (duas camadas)

## Velocidade medida pelo deslocamento do próprio lutador (vale igual no convidado da rede) e frenagem.
func _medir_movimento(dt: float) -> void:
	var p := lutador.global_position
	if _pos_ant == Vector3.INF:
		_pos_ant = p
	var v := (p - _pos_ant) / maxf(dt, 1e-4)
	v.y = 0.0
	_pos_ant = p
	if lutador.acao == SaruCombate.SALTO:
		v = Vector3.ZERO                 # o salto não é passada
	elif v.length() > 25.0:
		v = _vel_m                       # teleporte (reinício)
	var antes := _vel_m.length()
	_vel_m = _vel_m.lerp(v, 1.0 - exp(-dt * 14.0))
	var vl := _vel_m.length()
	var acel := (vl - antes) / maxf(dt, 1e-4)
	var alvo_freio := clampf(-acel / 16.0, 0.0, 1.0) if vl > 0.5 else 0.0
	_freio = move_toward(_freio, alvo_freio, dt * (7.0 if alvo_freio > _freio else 2.5))
	_mov_k = move_toward(_mov_k, smoothstep(0.1, 1.0, vl), dt * 6.0)
	_corrida = move_toward(_corrida, smoothstep(2.2, 5.2, vl), dt * 4.0)


## Guarda: perto do oponente, o corpo fica virado para ele e as pernas andam de lado ou de ré.
## Só visual — os golpes já miram pela câmera no início (Lutador._mirar_camera).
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
					w = 0.0          # fugindo a toda velocidade: vira e corre
			alvo = angle_difference(l.yaw, yaw_o) * w
	_guarda_off = lerp_angle(_guarda_off, alvo, 1.0 - exp(-dt * (25.0 if l.acao != "" else 8.0)))
	corpo.rotation.y = _guarda_off


## Camada inferior: quadril baixo, pés com IK. No apoio o pé fica plantado (anda para trás na velocidade real
## do corpo); no balanço volta num arco. Serve para qualquer direção (frente, lado, ré) e para a frenagem.
func _camada_inferior(dt: float) -> void:
	var v := _vel_m.length()
	var run := _corrida
	var k := _mov_k
	var beta := lerpf(0.6, 0.36, run)                   # fração do ciclo com o pé no chão
	var a_max := lerpf(0.3, 0.43, run)                   # meia passada máxima (alcance da perna agachada)
	var periodo := 1.0
	if v > 0.05:
		periodo = clampf(2.0 * a_max / (v * beta), 0.33, 1.1)   # cadência rápida: o pé de apoio não desliza
	_fase_m = fposmod(_fase_m + dt / periodo * smoothstep(0.05, 0.35, v), 1.0)
	var vl := corpo.global_transform.basis.inverse() * _vel_m
	vl.y = 0.0
	var dir := vl.normalized() if vl.length() > 0.05 else Vector3.FORWARD
	var a := minf(v * periodo * beta * 0.5, a_max) * (1.0 - 0.45 * absf(dir.x))     # de lado: passos curtos, sem cruzar
	var agacha := 0.08 + 0.03 * run + float(_postura["agacha"]) + 0.06 * _freio
	var bob := lerpf(0.018, 0.045, run) * k
	var fb := fposmod(_fase_m * 2.0 - beta * 0.5, 1.0)
	modelo.position.y = -agacha - bob * (0.5 + 0.5 * cos(TAU * fb))
	var x_esq := 0.0
	for lado in ["Left", "Right"]:
		var ph := fposmod(_fase_m + (0.0 if lado == "Left" else 0.5), 1.0)
		var x := 0.0
		var lift := 0.0
		var pitch := 0.0
		if ph < beta:
			var u := ph / beta
			x = lerpf(a, -a, u)
			pitch = 22.0 * smoothstep(0.55, 1.0, u)             # calcanhar sobe no fim do apoio
		else:
			var u := (ph - beta) / (1.0 - beta)
			x = lerpf(-a, a, smoothstep(0.0, 1.0, u))
			lift = lerpf(0.08, 0.2, run) * sin(PI * u)
			pitch = lerpf(22.0, -14.0, smoothstep(0.0, 0.45, u)) * (1.0 - smoothstep(0.8, 1.0, u))
		if lado == "Left":
			x_esq = x / maxf(a, 0.01)
		var sx := -1.0 if lado == "Left" else 1.0
		# parado: base de luta (pé esquerdo à frente); andando: passada na direção do movimento
		var base := Vector3(sx * (0.17 + float(_postura["abre"])), 0.0, (-0.14 if lado == "Left" else 0.12))
		base.z -= float(_postura["avanco"]) * (1.0 if lado == "Left" else -0.4)
		var marcha := Vector3(sx * 0.13, 0.0, 0.0) + dir * x
		var pos := base.lerp(marcha, k)
		pos += dir * 0.2 * _freio * (1.0 if lado == "Left" else 0.6)      # freando: pés à frente, corpo atrás
		pos.y = ALT_TORNOZELO + lift * k
		_alvos_pe[lado] = [pos, pitch * k]
	# pelve: gira com a perna que avança e inclina para a frente ao correr; a coluna compensa
	var frente_k := -dir.z * k
	var giro := (5.0 + 7.0 * run) * x_esq * frente_k
	_rot("Hips", Vector3.UP, -giro)
	_rot("Hips", Vector3.RIGHT, (3.0 + 10.0 * run) * frente_k - 8.0 * _freio)
	_rot("Hips", Vector3.FORWARD, 3.0 * sin(TAU * _fase_m) * k)
	_rot("Spine", Vector3.UP, giro * 0.85)


## Pés pedidos pelo golpe (depois da locomoção): troca de apoio do 2º golpe e giro do 3º. Em repouso o pé de
## apoio fica firme; andando, as passadas mandam (o ajuste some com a velocidade).
func _ajustar_pes_golpe() -> void:
	var l := lutador
	if l.acao != SaruCombate.COMBO:
		return
	var parado := 1.0 - _mov_k
	for lado in _pe_extra:
		if _alvos_pe.has(lado):
			_alvos_pe[lado][0] = (_alvos_pe[lado][0] as Vector3) + (_pe_extra[lado] as Vector3) * parado
	if int(l.dados.get("etapa", 0)) == 3:
		# o corpo gira no visual: os pés ficam no chão onde estavam (giro desfeito), o direito recolhe
		var psi := corpo.rotation.y - _guarda_off
		var desfaz := Basis(Vector3.UP, -psi)
		for lado in ["Left", "Right"]:
			var p: Vector3 = desfaz * (_alvos_pe[lado][0] as Vector3)
			_alvos_pe[lado][0] = (_alvos_pe[lado][0] as Vector3).lerp(p, parado)
		var rec := float(_ultimo_recolhe)
		var dobrado := Vector3(0.02, 0.24, 0.06)
		_alvos_pe["Right"][0] = (_alvos_pe["Right"][0] as Vector3).lerp(dobrado, rec)
		_alvos_pe["Right"][1] = lerpf(float(_alvos_pe["Right"][1]), -20.0, rec)


func _pernas_ik() -> void:
	for lado in ["Left", "Right"]:
		var alvo: Array = _alvos_pe[lado]
		var sx := -1.0 if lado == "Left" else 1.0
		_ik_ossos(lado + "UpLeg", lado + "Leg", lado + "Foot", alvo[0], Vector3(sx * 0.15, 0.45, -0.9))
		_pe_plano(lado, alvo[1])


## Pé paralelo ao chão (mais a inclinação do passo), independente de como a perna dobrou.
func _pe_plano(lado: String, pitch: float) -> void:
	var f: int = _ossos[lado + "Foot"]
	var pai := esq.get_bone_parent(f)
	var alvo := Basis(Quaternion(Vector3.RIGHT, deg_to_rad(pitch))) * Basis(_glob_q[f] as Quaternion)
	var pb := esq.get_bone_global_pose(pai).basis.orthonormalized()
	esq.set_bone_pose_rotation(f, (pb.inverse() * alvo).get_rotation_quaternion())
	esq.force_update_all_bone_transforms()


## Camada superior em locomoção: guarda baixa parado/andando, bastão carregado na corrida. O tronco
## contra-gira à pelve e o bastão balança no ritmo das passadas; as mãos seguem o bastão por IK.
func _camada_superior_guarda() -> void:
	var k := _mov_k
	var run := _corrida * k
	var ph := TAU * _fase_m
	var resp := sin(tempo * 2.4) * 0.012 * (1.0 - k)
	_rot("Spine", Vector3.RIGHT, 7.0 + 20.0 * run - 18.0 * _freio)
	_rot("Spine1", Vector3.RIGHT, 3.0 + 5.0 * run)
	_rot("Spine2", Vector3.UP, -6.0)
	_rot("Head", Vector3.RIGHT, -(7.0 + 24.0 * run) + 12.0 * _freio)
	_rot("Head", Vector3.UP, 6.0)
	# posições no "peito em repouso" (corpo ereto, sem agachar): depois do FK elas seguem o peito, então a
	# inclinação e o giro do tronco não esticam nem fecham os braços. Cotovelos ~110–130° na guarda.
	var pega_g := Vector3(0.1, 0.92 + resp, -0.32)
	var dir_g := Vector3(-0.92, 0.25, -0.3)
	var pega_c := Vector3(0.2, 0.8, -0.12)
	var dir_c := Vector3(-0.85, 0.15, -0.5)
	var pega := pega_g.lerp(pega_c, run)
	var d := dir_g.lerp(dir_c, run).normalized()
	# balanço sincronizado com as passadas: as mãos sobem/descem e vão e voltam; o bastão gira um pouco
	pega += Vector3(0.025 * sin(ph), 0.025 * absf(sin(ph)) - 0.012, 0.05 * sin(ph)) * k
	d = d.rotated(Vector3.UP, deg_to_rad(9.0 * sin(ph) * k)).rotated(Vector3.RIGHT, deg_to_rad(6.0 * cos(2.0 * ph) * k))
	pega += Vector3(0.0, 0.03, -0.08) * _freio
	d = d.rotated(Vector3.RIGHT, deg_to_rad(-10.0 * _freio)).normalized()
	_guarda_pendente = [pega, d]


## Leva o bastão da guarda (definido no peito em repouso) para o peito atual, depois do FK.
func _por_guarda() -> void:
	if _guarda_pendente.is_empty():
		return
	var peito: int = _ossos["Spine2"]
	var delta := esq.get_bone_global_pose(peito) * esq.get_bone_global_rest(peito).affine_inverse()
	var rel := corpo.global_transform.affine_inverse() * esq.global_transform
	# o repouso é o corpo ereto e sem agachar: tira o deslocamento do modelo antes de aplicar o peito
	var rel0 := rel.translated(Vector3(0, -modelo.position.y, 0))
	var pega: Vector3 = rel * (delta * (rel0.affine_inverse() * (_guarda_pendente[0] as Vector3)))
	var d: Vector3 = rel.basis * (delta.basis * (rel0.basis.inverse() * (_guarda_pendente[1] as Vector3)))
	_bastao(pega, d.normalized(), 1.25, 0.75)


# ------------------------------------------------------------------ transição entre ações

func _inicio_transicao() -> void:
	var l := lutador
	var etapa := int(l.dados.get("etapa", 0)) if l.acao == SaruCombate.COMBO else 0
	if l.acao == _acao_pose and etapa != _etapa_pose and l.acao == SaruCombate.COMBO and not _ult_pose.is_empty():
		# uma etapa emenda na outra: cada golpe termina perto de onde o próximo começa; mistura curta
		_snap = _ult_pose
		_cf_t = 0.0
		_cf_dur = 0.06
	_etapa_pose = etapa
	if l.acao == _acao_pose:
		return
	if not _ult_pose.is_empty():
		_snap = _ult_pose
		_cf_t = 0.0
		if _acao_pose == SaruCombate.SALTO:
			# o pé que tocou primeiro (esquerdo, à frente) vira o apoio da próxima passada
			_fase_m = 0.02
			_cf_dur = 0.2
		elif _acao_pose == SaruCombate.ULT:
			_cf_dur = 0.25           # a ultimate devolve o corpo à locomoção devagar
		elif l.acao == SaruCombate.SALTO:
			_cf_dur = 0.06           # o bastão já vai ao chão no preparo
		elif l.acao in [SaruCombate.COMBO, SaruCombate.EXT, SaruCombate.DEFESA]:
			_cf_dur = 0.08           # entrar num golpe: rápido, dentro da antecipação
		elif l.acao != "":
			_cf_dur = 0.1
		else:
			_cf_dur = 0.16
	_acao_pose = l.acao


func _aplicar_transicao(dt: float, pega_z: Array, esq_livre: bool) -> void:
	_cf_t += dt
	if _cf_t < _cf_dur and not _snap.is_empty():
		var w := smoothstep(0.0, 1.0, _cf_t / _cf_dur)
		var rots: Array = _snap["rots"]
		for i in esq.get_bone_count():
			esq.set_bone_pose_rotation(i, (rots[i] as Quaternion).slerp(esq.get_bone_pose_rotation(i), w))
		modelo.position.y = lerpf(_snap["my"], modelo.position.y, w)
		corpo.position.y = lerpf(_snap["cy"], corpo.position.y, w)
		var d: Vector3 = (_snap["dir"] as Vector3).lerp(_bd, w)
		_bastao((_snap["pega"] as Vector3).lerp(_bp, w), d if d.length() > 0.01 else _bd,
			lerpf(_snap["frente"], _frente, w), lerpf(_snap["tras"], _bt, w), lerpf(_snap["esp"], _be, w))
		esq.force_update_all_bone_transforms()
		var pz: Array = _snap["pz"]
		_maos_no_bastao(lerpf(pz[0], pega_z[0], w), lerpf(pz[1], pega_z[1], w), esq_livre)
	var rots2 := []
	for i in esq.get_bone_count():
		rots2.append(esq.get_bone_pose_rotation(i))
	_ult_pose = {"rots": rots2, "my": modelo.position.y, "cy": corpo.position.y, "pega": _bp, "dir": _bd,
		"frente": _frente, "tras": _bt, "esp": _be, "pz": pega_z}


## Pernas: corrida (fase s) misturada com a base levemente flexionada.
func _pernas(k: float, s: float) -> void:
	var flex := 14.0
	_rot("LeftUpLeg", Vector3.RIGHT, -flex - 38.0 * s * k)
	_rot("RightUpLeg", Vector3.RIGHT, -flex + 38.0 * s * k)
	_rot("LeftLeg", Vector3.RIGHT, flex * 1.6 + 55.0 * maxf(0.0, s) * k)
	_rot("RightLeg", Vector3.RIGHT, flex * 1.6 + 55.0 * maxf(0.0, -s) * k)
	_rot("LeftFoot", Vector3.RIGHT, -6.0)
	_rot("RightFoot", Vector3.RIGHT, -6.0)


## Combo do Bastão (Saru_Attack_01/02/03). O ângulo horizontal do bastão na fase ativa é exatamente o da área de
## acerto (SaruCombate.angulo_varredura), descontado o giro visual do corpo; tempos, alcance e dano são do
## combate. Cada golpe termina na pose em que o próximo começa (o embalo de um prepara o outro).
##   1: varredura horizontal com as duas mãos (direita → esquerda), peso de trás para a frente;
##   2: diagonal ascendente com as duas mãos (baixo-esquerda → alto-direita), troca de apoio e sobe;
##   3: pirueta baixa de 360° sobre o pé esquerdo, bastão só na mão direita, braço esquerdo abre.
## Devolve true quando a mão esquerda está fora da haste.
func _pose_ataque(l: Lutador) -> bool:
	var P := SaruCombate.par(l)
	var etapa := int(l.dados.get("etapa", 1))
	var tt := SaruCombate.tempos_etapa(l)
	var t0: float = tt[0]
	var t1: float = tt[1]
	var t := l.acao_t
	var u := clampf(t / maxf(t0, 0.01), 0.0, 1.0)                    # preparo
	var s := clampf((t - t0) / maxf(t1, 0.01), 0.0, 1.0)             # ativo
	var r := clampf((t - t0 - t1) / maxf(tt[2] - t0 - t1, 0.01), 0.0, 1.0)   # recuperação
	var fase := 0 if t < t0 else (1 if t < t0 + t1 else 2)
	var c := {}
	match etapa:
		1: c = _golpe_varredura(l, P, fase, u, s, r)
		2: c = _golpe_diagonal(l, P, fase, u, s, r)
		_: c = _golpe_pirueta(l, P, fase, u, s, r)
	# torção: o quadril conduz, coluna e peito vêm atrás; a cabeça compensa para seguir olhando o rival
	_rot("Hips", Vector3.UP, c["quadril"])
	_rot("Spine", Vector3.UP, c["tronco"] * 0.55)
	_rot("Spine1", Vector3.UP, c["tronco"] * 0.3)
	_rot("Spine2", Vector3.UP, c["tronco"] * 0.15)
	_rot("Spine", Vector3.RIGHT, c["inclina"])
	_rot("Head", Vector3.UP, -(c["quadril"] + c["tronco"]) * c.get("olhar", 0.85))
	_rot("Head", Vector3.RIGHT, -c["inclina"] * 0.6)
	_postura = {"agacha": c["agacha"], "abre": c.get("abre", 0.07), "avanco": c.get("avanco", 0.1)}
	modelo.position.x = c.get("peso_x", 0.0)
	modelo.position.z = c.get("peso_z", 0.0)
	# bastão: ângulo horizontal no espaço do Corpo = ângulo no mundo + giro visual do Corpo (guarda/pirueta)
	var beta := deg_to_rad(float(c["ang"]) + rad_to_deg(corpo.rotation.y))
	var dir := Vector3(sin(beta), float(c["dir_y"]), -cos(beta)).normalized()
	var horiz := Vector3(dir.x, 0.0, dir.z).normalized()
	var pega: Vector3 = c["pega"] if c.has("pega") else Vector3(0.0, float(c["altura"]), 0.0) + horiz * float(c.get("braco", 0.3))
	var alcance: float = P.combo_alcance[etapa - 1]
	var frente := lerpf(1.25, alcance - float(c.get("folga_ponta", 0.3)), float(c["ext"]))
	if c.has("guarda_k") and float(c["guarda_k"]) > 0.0:
		# volta à guarda pelo mesmo arco: pega e direção da guarda (no peito)
		var g := float(c["guarda_k"])
		pega = pega.lerp(Vector3(0.1, 0.86 + modelo.position.y + 0.08, -0.32), g)
		dir = dir.slerp(Vector3(-0.92, 0.25, -0.3).normalized(), g)
		frente = lerpf(frente, 1.25, g)
	_bastao(pega, dir, frente, lerpf(0.75, 0.3, float(c["ext"])))
	_combo_zesq = c.get("z_esq", 0.26)
	_s_esq_k = c.get("solta", 0.0)
	_s_dedos_esq = c.get("dedos_esq", {})
	_pe_extra = c.get("pes", {})
	_ultimo_recolhe = c.get("recolhe", 0.0)
	return _s_esq_k > 0.0


## 1. Varredura horizontal: joelhos flexionados e peso na perna de trás (cotovelo esquerdo junto às costelas);
## o quadril gira primeiro, o tronco acompanha e o peso passa ao pé da frente quando a ponta cruza o centro;
## termina com a haste baixa à esquerda (início do 2º golpe).
func _golpe_varredura(l: Lutador, P: ParametrosSaru, fase: int, u: float, s: float, r: float) -> Dictionary:
	var a_ini := SaruCombate.angulo_varredura(l, 1, 0.0)
	var a_fim := SaruCombate.angulo_varredura(l, 1, 1.0)
	var c := {}
	if fase == 0:
		var k := smoothstep(0.0, 1.0, u)
		c = {"ang": lerpf(-72.0, a_ini * 1.15, k), "dir_y": lerpf(0.25, 0.02, k), "altura": lerpf(0.98, 0.9, k),
			"braco": lerpf(0.3, 0.2, k), "ext": 0.0, "quadril": -22.0 * k, "tronco": -26.0 * k, "inclina": 8.0 + 6.0 * k,
			"agacha": lerpf(0.08, 0.13, k), "peso_z": 0.05 * k, "peso_x": 0.025 * k, "z_esq": lerpf(0.26, 0.16, k), "avanco": 0.12}
	elif fase == 1:
		var hs := smoothstep(0.0, 0.55, s)               # quadril adiantado
		var ts := smoothstep(0.1, 1.0, s)                # tronco atrás
		var ps := smoothstep(0.3, 0.7, s)                # peso: de trás para a frente quando a ponta passa
		c = {"ang": SaruCombate.angulo_varredura(l, 1, s), "dir_y": 0.02 - 0.08 * s, "altura": 0.9, "braco": lerpf(0.2, 0.36, smoothstep(0.0, 0.5, s)),
			"ext": smoothstep(0.0, 0.3, s), "quadril": lerpf(-22.0, 26.0, hs), "tronco": lerpf(-26.0, 20.0, ts), "inclina": 14.0,
			"agacha": 0.13, "peso_z": lerpf(0.05, -0.07, ps), "peso_x": lerpf(0.025, -0.03, ps), "z_esq": lerpf(0.16, 0.24, s), "avanco": 0.12 + 0.04 * ps}
	else:
		var k := smoothstep(0.0, 1.0, r)
		c = {"ang": lerpf(a_fim, -68.0, k), "dir_y": lerpf(-0.06, -0.36, k), "altura": lerpf(0.9, 0.8, k), "braco": 0.36,
			"ext": 1.0 - smoothstep(0.0, 0.5, r), "quadril": 26.0, "tronco": 20.0, "inclina": 14.0 + 4.0 * k,
			"agacha": 0.13, "peso_z": -0.07, "peso_x": -0.03, "z_esq": 0.24, "avanco": 0.16}
	return c


## 2. Diagonal ascendente: da pose baixa da varredura, troca de apoio (pé esquerdo recua num passo curto, o
## direito avança) e sobe conduzindo o bastão de baixo-esquerda para alto-direita; a cabeça reencontra o rival
## antes do tronco; a recuperação traz o pé esquerdo para baixo do quadril (pivô do 3º golpe).
func _golpe_diagonal(l: Lutador, P: ParametrosSaru, fase: int, u: float, s: float, r: float) -> Dictionary:
	var a_ini := SaruCombate.angulo_varredura(l, 2, 0.0)
	var a_fim := SaruCombate.angulo_varredura(l, 2, 1.0)
	var c := {}
	var passo := 0.0       # pé esquerdo para trás (troca de apoio)
	var ergue := 0.0
	if fase == 0:
		var k := smoothstep(0.0, 1.0, u)
		passo = smoothstep(0.0, 0.8, u)
		ergue = sin(PI * clampf(u / 0.8, 0.0, 1.0))
		c = {"ang": lerpf(-68.0, a_ini * 1.06, k), "dir_y": lerpf(-0.36, -0.42, k), "altura": lerpf(0.8, 0.78, k), "braco": 0.34,
			"ext": 0.0, "quadril": lerpf(26.0, 32.0, k), "tronco": lerpf(20.0, 24.0, k), "inclina": lerpf(18.0, 20.0, k),
			"agacha": lerpf(0.13, 0.15, k), "peso_z": lerpf(-0.07, -0.02, k), "peso_x": lerpf(-0.03, 0.02, k), "z_esq": 0.24, "avanco": lerpf(0.16, 0.04, k)}
	elif fase == 1:
		var e := s * s * (3.0 - 2.0 * s)
		var hs := smoothstep(0.0, 0.55, s)
		var ts := smoothstep(0.1, 1.0, s)
		passo = 1.0
		c = {"ang": SaruCombate.angulo_varredura(l, 2, s), "dir_y": lerpf(-0.42, 0.45, e), "altura": lerpf(0.78, 1.16, e),
			"braco": lerpf(0.34, 0.3, e), "ext": smoothstep(0.0, 0.3, s), "quadril": lerpf(32.0, -22.0, hs), "tronco": lerpf(24.0, -22.0, ts),
			"inclina": lerpf(20.0, -6.0, e), "agacha": lerpf(0.15, -0.01, e), "peso_z": -0.02, "peso_x": 0.02,
			"z_esq": lerpf(0.24, 0.27, e), "avanco": 0.04, "olhar": lerpf(0.6, 1.0, smoothstep(0.0, 0.5, s))}
	else:
		var k := smoothstep(0.0, 1.0, r)
		passo = 1.0 - smoothstep(0.2, 0.9, r)              # o pé esquerdo volta para baixo do quadril (pivô)
		ergue = 0.6 * sin(PI * smoothstep(0.2, 0.9, r))
		c = {"ang": lerpf(a_fim, 70.0, k), "dir_y": lerpf(0.45, 0.3, k), "altura": lerpf(1.16, 1.08, k), "braco": 0.3,
			"ext": 1.0 - smoothstep(0.0, 0.5, r), "quadril": lerpf(-22.0, -18.0, k), "tronco": lerpf(-22.0, -18.0, k), "inclina": lerpf(-6.0, 4.0, k),
			"agacha": lerpf(-0.01, 0.06, k), "peso_z": -0.02, "peso_x": lerpf(0.02, -0.05, k), "z_esq": lerpf(0.27, 0.2, k), "avanco": 0.04}
	c["pes"] = {"Left": Vector3(0.02, 0.07 * ergue, 0.24 * passo), "Right": Vector3(0.0, 0.0, -0.1 * passo)}
	return c


## 3. Pirueta baixa (assinatura): o quadril desce sobre o pé esquerdo e os dedos da mão esquerda abrem antes do
## giro; o corpo gira 360° no visual com o bastão estendido à direita só na mão direita, de modo que a ponta
## passe pela área de acerto no ângulo exato; o cotovelo direito começa recolhido e abre com a extensão; o braço
## esquerdo abre para equilibrar e a perna direita recolhe; na recuperação o pé direito firma, os joelhos
## absorvem, o bastão volta à guarda e só então a mão esquerda retoma a haste.
const PIRUETA_LADO := 75.0           # ângulo do bastão em relação ao corpo durante o giro (à direita)

func _golpe_pirueta(l: Lutador, P: ParametrosSaru, fase: int, u: float, s: float, r: float) -> Dictionary:
	var a_ini := SaruCombate.angulo_varredura(l, 3, 0.0)
	var a_fim := SaruCombate.angulo_varredura(l, 3, 1.0)
	var c := {}
	var psi := 0.0          # giro visual do Corpo (graus, + = para a esquerda)
	var ang := 0.0
	var solta := 0.0
	var dedos := {}
	var recolhe := 0.0      # perna direita recolhida
	var ordem := ["Index", "Middle", "Ring", "Pinky", "Thumb"]
	if fase == 0:
		var k := smoothstep(0.0, 1.0, u)
		psi = (PIRUETA_LADO - a_ini) * k                  # vira um pouco para a direita (carga do giro)
		ang = lerpf(70.0, a_ini, k)
		for i in 5:
			dedos[ordem[i]] = lerpf(1.0, -1.0, smoothstep(0.04 * i, 0.3 + 0.04 * i, u))
		solta = smoothstep(0.0, 0.4, u)
		recolhe = smoothstep(0.7, 1.0, u) * 0.5
		c = {"dir_y": lerpf(0.3, -0.05, k), "ext": 0.0, "quadril": lerpf(-18.0, -10.0, k), "tronco": lerpf(-18.0, -6.0, k),
			"inclina": lerpf(4.0, 16.0, k), "agacha": lerpf(0.06, 0.17, k), "peso_x": lerpf(-0.05, -0.07, k), "peso_z": 0.0,
			"cotovelo": lerpf(0.7, 0.0, k)}
	elif fase == 1:
		ang = SaruCombate.angulo_varredura(l, 3, s)
		psi = PIRUETA_LADO - ang
		solta = 1.0
		for f in ordem:
			dedos[f] = -1.0
		recolhe = 1.0
		var e := smoothstep(0.0, 0.45, s)
		c = {"dir_y": -0.06, "ext": e, "quadril": 24.0 * sin(PI * s) - 10.0 * (1.0 - s), "tronco": -14.0 * sin(PI * s),
			"inclina": 16.0, "agacha": 0.17, "peso_x": -0.07, "peso_z": 0.0, "cotovelo": e}
	else:
		var k := smoothstep(0.0, 0.6, r)
		ang = a_fim - 175.0 * k                            # completa os 360° (ψ de 185° a 360°)
		psi = PIRUETA_LADO - a_fim + 175.0 * k
		recolhe = 1.0 - smoothstep(0.25, 0.5, r)          # o pé direito firma
		var absorve := smoothstep(0.3, 0.55, r) * (1.0 - smoothstep(0.55, 1.0, r))
		solta = 1.0 - smoothstep(0.55, 0.82, r)           # a mão esquerda volta à haste depois da varredura
		for i in 5:
			var c0 := 0.74 + 0.045 * i
			dedos[ordem[i]] = lerpf(-1.0, 1.0, smoothstep(c0, c0 + 0.12, r)) if r > 0.55 else lerpf(-1.0, -0.3, smoothstep(0.0, 0.5, r))
		c = {"dir_y": lerpf(-0.06, -0.15, k), "ext": 1.0 - smoothstep(0.0, 0.45, r), "quadril": lerpf(0.0, 0.0, k),
			"tronco": 0.0, "inclina": lerpf(16.0, 8.0, r), "agacha": lerpf(0.17, 0.08, smoothstep(0.55, 1.0, r)) + 0.06 * absorve,
			"peso_x": lerpf(-0.07, 0.0, smoothstep(0.4, 1.0, r)), "peso_z": 0.0, "cotovelo": 1.0 - smoothstep(0.3, 0.7, r),
			"guarda_k": smoothstep(0.45, 0.9, r)}
	# giro visual do Corpo e pés: o de apoio (esquerdo) fica onde estava no chão; o direito recolhe e volta
	var psi_r := deg_to_rad(psi)
	corpo.rotation.y += psi_r
	c["ang"] = ang
	c["solta"] = solta
	c["dedos_esq"] = dedos
	c["giro_pes"] = psi_r
	c["recolhe"] = recolhe
	c["olhar"] = 0.4
	# mão direita sozinha: cotovelo recolhido junto ao peito → braço estendido na linha do bastão
	var beta := deg_to_rad(ang + rad_to_deg(corpo.rotation.y))
	var horiz := Vector3(sin(beta), 0.0, -cos(beta))
	var ombro := Vector3(0.2, 1.08 + modelo.position.y - float(c["agacha"]), -0.02)
	c["pega"] = ombro.lerp(Vector3(0.16, 0.86 - float(c["agacha"]), -0.12), 1.0 - float(c["cotovelo"])) + horiz * lerpf(0.12, 0.3, float(c["cotovelo"]))
	c["folga_ponta"] = 0.55
	c["z_esq"] = 0.2
	return c


## Bastão Extensível (Q) — Saru_Staff_Extend / Saru_Staff_Retract. Estocada em três tempos, nos tempos do
## combate (q_preparo → q_ativo → q_recuperacao):
##   recolhimento: olhar na mira, joelhos flexionados, peso na perna de trás, cotovelo direito junto às costelas
##     e a mão esquerda trazendo a haste da diagonal da guarda para a linha do golpe;
##   estocada: o pé da frente firma, o quadril gira e leva o peso à frente, o ombro direito acompanha, o
##     cotovelo abre rápido (fica levemente flexionado) e o joelho da frente absorve o avanço do tronco;
##   retração: o cotovelo recolhe e a esquerda guia o bastão de volta à diagonal da guarda; quadril ao centro.
## A ponta visual fica, no mundo, exatamente a SaruCombate.ponta_ext do Saru na direção da mira (a mesma conta
## do acerto); só o trecho à frente da pegada se estende. As duas mãos ficam na haste o tempo todo.
const EXT_GUARDA_PEGA := Vector3(0.1, 0.92, -0.32)
const EXT_GUARDA_DIR := Vector3(-0.92, 0.25, -0.3)
const EXT_ZESQ := 0.3                  # mão esquerda à frente da direita, na haste

func _pose_extensao(l: Lutador) -> Array:
	var P := SaruCombate.par(l)
	var t := l.acao_t
	var u := clampf(t / P.q_preparo, 0.0, 1.0)                                  # recolhimento
	var s := clampf((t - P.q_preparo) / P.q_ativo, 0.0, 1.0)                   # estocada
	var r := clampf((t - P.q_preparo - P.q_ativo) / P.q_recuperacao, 0.0, 1.0) # retração e guarda
	var rec := smoothstep(0.0, 1.0, u)
	# peso e quadril: atrás no recolhimento, o quadril dispara antes do braço, volta ao centro na guarda
	var quadril := 0.0
	var tronco := 0.0
	var peso := 0.0          # + = perna de trás, - = perna da frente (m, no visual)
	var agacha := 0.0
	var cotovelo := 0.0      # 0 = recolhido nas costelas, 1 = estendido (levemente flexionado)
	var volta := 0.0         # 0 = linha do golpe, 1 = diagonal da guarda
	if t < P.q_preparo:
		quadril = -16.0 * rec
		tronco = -14.0 * rec
		peso = 0.07 * rec
		agacha = 0.1 * rec
		volta = 1.0 - smoothstep(0.0, 0.8, u)
	elif t < P.q_preparo + P.q_ativo:
		var q := smoothstep(0.0, 0.45, s)          # o quadril lidera
		var o := smoothstep(0.1, 0.65, s)          # o ombro e o cotovelo vêm logo atrás
		quadril = lerpf(-16.0, 14.0, q)
		tronco = lerpf(-14.0, 12.0, o)
		peso = lerpf(0.07, -0.11, smoothstep(0.0, 0.6, s))
		agacha = 0.1 + 0.04 * smoothstep(0.3, 1.0, s)    # o joelho da frente absorve o avanço
		cotovelo = smoothstep(0.05, 0.6, s)
	else:
		var b := smoothstep(0.0, 0.6, r)           # recolhe junto com a retração da haste
		var g := smoothstep(0.3, 1.0, r)           # corpo e arma chegam juntos à guarda
		quadril = lerpf(14.0, 0.0, g)
		tronco = lerpf(12.0, 0.0, g)
		peso = lerpf(-0.11, 0.0, smoothstep(0.15, 0.9, r))
		agacha = lerpf(0.14, 0.04, g)
		cotovelo = 1.0 - b
		volta = g
	_rot("Hips", Vector3.UP, quadril)
	_rot("Spine", Vector3.UP, tronco * 0.55)
	_rot("Spine1", Vector3.UP, tronco * 0.3)
	_rot("Spine2", Vector3.UP, tronco * 0.15)
	_rot("Spine", Vector3.RIGHT, 8.0 + 8.0 * agacha / 0.14)
	_rot("Head", Vector3.UP, -(quadril + tronco))            # o olhar fica na mira
	_rot("Head", Vector3.RIGHT, -6.0 - 6.0 * agacha / 0.14)
	_postura = {"agacha": agacha, "abre": 0.05 + 0.03 * absf(peso) / 0.11, "avanco": 0.3}
	modelo.position.z = peso
	# linha do golpe no Corpo (a mira do combate, descontado o giro visual do Corpo)
	var mira: Vector3 = l.dados.get("dir", l.frente())
	var dc := (corpo.global_basis.inverse() * mira)
	dc.y = 0.0
	dc = dc.normalized()
	var lado := dc.cross(Vector3.UP).normalized()              # direita do golpe
	var origem := corpo.global_transform.affine_inverse() * l.global_position
	origem.y = 0.0
	# mão direita: nas costelas (recolhida) → à frente do peito, com o cotovelo quase reto; o ombro acompanha
	var y0 := P.altura_golpe - 0.1 - agacha
	var costelas := origem + lado * 0.15 + Vector3.UP * (y0 - 0.06) + dc * 0.02
	var estendida := origem + lado * 0.06 + Vector3.UP * (y0 + 0.02) + dc * 0.46
	var pega := costelas.lerp(estendida, cotovelo) + dc * (-peso * 0.6)
	var dir := (dc + Vector3.UP * 0.02).normalized()
	# entrada e saída: a esquerda traz a haste da diagonal da guarda para a linha (e de volta)
	if volta > 0.0:
		pega = pega.lerp(EXT_GUARDA_PEGA + Vector3(0, -agacha, 0), volta)
		dir = dir.slerp(EXT_GUARDA_DIR.normalized(), volta).normalized()
	var ponta := SaruCombate.ponta_ext(l)
	# acertou: a ponta para na superfície do alvo (onde nasce o efeito de impacto) e retrai dali
	var o := l.oponente
	if o != null and (l.dados.get("atingidos", {}) as Dictionary).has(o.indice):
		var contato := (o.global_position - l.global_position).dot(mira) - o.kit.raio
		ponta = minf(ponta, maxf(contato, P.comprimento_bastao * 0.5))
	var ao_longo := (pega - origem).dot(dc)
	var frente := maxf(0.3, (ponta - ao_longo) / maxf(dir.dot(dc), 0.3))
	if volta > 0.0:
		frente = lerpf(frente, 1.25, volta)
	_bastao(pega, dir, frente, lerpf(0.55, 0.75, volta))
	return [0.0, lerpf(EXT_ZESQ, 0.2, cotovelo)]      # braços estendidos: a esquerda chega mais perto


## Defesa Giratória (Saru_Defense_Start/Loop/End). O bastão gira como hélice no plano frontal, com o centro à
## frente do peito, alternando a empunhadura sem parar a rotação: entra com as duas mãos, a esquerda solta e a
## direita conduz uma volta sozinha (o braço esquerdo abre para equilibrar), a palma esquerda reencontra a haste
## quando ela passa à frente do peito e as duas mãos conduzem a volta seguinte; no último arco desacelera e volta
## à guarda com as duas mãos. As trocas seguem o número de voltas (DEF_JANELA), não o relógio, então a ponta
## nunca para nem salta. As mãos não dão a volta inteira com a haste: o punho só oscila (DEF_PUNHO) e a haste
## rola na pinça do polegar, como no giro real, sem torcer o antebraço.
## Bloqueio confirmado (evento saru_defesa da partida): o cotovelo que conduz cede, o tronco recua, o giro
## perde velocidade e o plano inclina; tudo volta em ~0,3 s a partir da pegada atual.
const DEF_OMEGA := 15.0               # rad/s no giro pleno (~2,4 voltas/s)
const DEF_GUARDA := Vector3(-0.86, 0.36, -0.38)    # direção da haste na guarda (Corpo)
## o giro parte do ângulo da guarda no plano frontal; com ele, as trocas caem com a haste à frente do peito
## (a ponta do lado da mão esquerda passa pela esquerda do peito quando a palma volta)
const DEF_JANELA := Vector4(0.45, 0.6, 1.85, 2.15)   # voltas: solta começa, solta completa, retoma começa, dedos fechados
const DEF_PERIODO := 2.0               # a alternância se repete a cada 2 voltas enquanto houver tempo
const DEF_R := 0.055                   # cada mão a esta distância do centro da haste (duas mãos)
const DEF_PUNHO := 32.0                # oscilação do punho (graus) enquanto a haste rola na mão
const DEF_CENTRO := Vector3(0.0, 1.03, -0.42)

var _def_theta := 0.0
var _def_voltas := 0.0
var _def_imp_t := 99.0                 # tempo desde o último bloqueio confirmado
var _def_tempo_ant := -1.0
var _def_decisao := {}
var _def_rec := Vector3.ZERO           # recuperação: θ inicial, Δθ até a guarda, velocidade inicial normalizada
var _dir_virtual := {}                 # direção que a mão "segura" (Corpo), quando difere da haste real


## Chamado pelo efeito saru_defesa (bloqueio confirmado pelo jogo, no anfitrião e no convidado).
func reagir_bloqueio() -> void:
	_def_imp_t = 0.0


func _def_impulso() -> float:
	var t := _def_imp_t
	return smoothstep(0.0, 0.035, t) * exp(-maxf(t - 0.035, 0.0) / 0.13)


## Fração livre da mão esquerda (0 = na haste, 1 = braço aberto) pelo número de voltas `n`.
func _def_livre(n: float) -> Dictionary:
	var j := DEF_JANELA
	var m := fposmod(n, DEF_PERIODO)
	var dedos := {}
	var ordem := ["Index", "Middle", "Ring", "Pinky", "Thumb"]
	var livre := 0.0
	if m >= j.x and m < j.z:
		var u := clampf((m - j.x) / (j.y - j.x), 0.0, 1.0)
		livre = smoothstep(0.35, 1.0, u)                  # os dedos abrem primeiro, depois a palma sai
		for i in 5:
			dedos[ordem[i]] = lerpf(0.85, -1.0, smoothstep(0.06 * i, 0.45 + 0.06 * i, u))
	elif m >= j.z and m < j.w:
		var u := (m - j.z) / (j.w - j.z)
		livre = 1.0 - smoothstep(0.0, 0.55, u)            # a palma chega à haste antes de os dedos fecharem
		for i in 5:
			var c0 := 0.5 + 0.08 * i
			dedos[ordem[i]] = lerpf(-1.0, 0.85, smoothstep(c0, minf(c0 + 0.3, 1.0), u))
	return {"livre": livre, "dedos": dedos}


func _pose_defesa(l: Lutador, dt: float) -> Array:
	var P := SaruCombate.par(l)
	var t := l.acao_t
	var fim_ativo := P.def_preparo + P.def_ativo
	var th_g := atan2(DEF_GUARDA.y, DEF_GUARDA.x)
	if t < _def_tempo_ant or _def_tempo_ant < 0.0:
		_def_theta = th_g
		_def_rec = Vector3.ZERO
		_def_voltas = 0.0
		_def_imp_t = 99.0
		_def_decisao = {}
	_def_tempo_ant = t
	_def_imp_t += dt
	var imp := _def_impulso()
	var entra := smoothstep(0.0, P.def_preparo, t)
	var sai := 0.0
	if l.fase == "recuperacao":
		sai = smoothstep(0.0, P.def_recuperacao, l._t_fase())
	var k := entra * (1.0 - sai)                          # quanto o giro está "montado"
	# velocidade: acelera na entrada, perde no impacto, desacelera no último arco
	var omega := DEF_OMEGA * (0.25 + 0.75 * entra) * (1.0 - 0.7 * imp) * lerpf(1.0, 0.15, sai)
	if l.fase == "recuperacao":
		# último arco: desacelera por uma curva que para exatamente no ângulo da guarda (sem tranco)
		var T := P.def_recuperacao
		if _def_rec == Vector3.ZERO:
			var w0 := DEF_OMEGA * (1.0 - 0.7 * imp)
			var delta := 1.4 + fposmod(th_g - (_def_theta + 1.4), TAU)
			_def_rec = Vector3(_def_theta, delta, w0 * T / delta)
		var u := clampf(l._t_fase() / T, 0.0, 1.0)
		var v0 := _def_rec.z
		var h := v0 * u + (3.0 - 2.0 * v0) * u * u + (v0 - 2.0) * u * u * u
		var novo := _def_rec.x + _def_rec.y * h
		_def_voltas += (novo - _def_theta) / TAU
		_def_theta = novo
	else:
		_def_theta += omega * dt
		_def_voltas += omega * dt / TAU
	var n := _def_voltas
	# alternância: cada ciclo decide ao começar a soltar se ainda dá tempo de voltar antes da recuperação
	var resta := fim_ativo - t
	var m := fposmod(n, DEF_PERIODO)
	var ciclo := int(floorf(n / DEF_PERIODO))
	if m >= DEF_JANELA.x and not _def_decisao.has(ciclo):
		_def_decisao[ciclo] = l.fase != "recuperacao" and resta > (DEF_JANELA.w - m) * TAU / DEF_OMEGA * 1.15
	var lv := _def_livre(n) if bool(_def_decisao.get(ciclo, false)) else {"livre": 0.0, "dedos": {}}
	if l.fase == "recuperacao" and float(lv["livre"]) > 0.0:
		# a defesa acabou com a mão solta (o impacto atrasou o giro): a esquerda volta durante a recuperação
		var f := smoothstep(0.0, 0.7, sai)
		var dd := {}
		for dedo in (lv["dedos"] as Dictionary):
			dd[dedo] = lerpf(float(lv["dedos"][dedo]), 0.85, smoothstep(0.5, 1.0, f))
		lv = {"livre": float(lv["livre"]) * (1.0 - f), "dedos": dd}
	var livre: float = lv["livre"]
	var uma := smoothstep(0.0, 1.0, livre)                # 1 = só a direita conduz
	# corpo: quadril baixo, joelhos flexionados; o tronco compensa o braço aberto e recua no impacto
	_rot("Spine", Vector3.RIGHT, 12.0 * k - 11.0 * imp)
	_rot("Spine1", Vector3.RIGHT, -5.0 * imp)
	_rot("Spine", Vector3.FORWARD, 5.0 * uma * k)
	_rot("Head", Vector3.RIGHT, -8.0 * k + 6.0 * imp)
	_postura = {"agacha": 0.09 * k, "abre": 0.08 * k, "avanco": 0.1 * k}
	# plano do giro: centro à frente do peito; na volta de uma mão o centro descreve um arco curto (o cotovelo
	# direito acompanha); no impacto o centro recua e o plano inclina para trás
	var th := _def_theta
	var c := DEF_CENTRO + Vector3(0.05, -0.04, 0.12) * (1.0 - entra)
	c += Vector3(0.07 * cos(th + 1.2), 0.05 * sin(th + 1.2), 0.0) * uma * k
	c += Vector3(0.02, -0.05, 0.15) * imp
	var plano := Basis(Vector3.RIGHT, deg_to_rad(-24.0 * imp))
	var d := plano * Vector3(cos(th), sin(th), 0.0)
	if k < 0.999:
		# entrada e saída: a haste já está no ângulo da guarda no plano; só falta a inclinação para a frente
		var gn := DEF_GUARDA.normalized()
		var fora := Vector3(d.x * sqrt(1.0 - gn.z * gn.z), d.y * sqrt(1.0 - gn.z * gn.z), gn.z)
		d = fora.normalized().slerp(d, k).normalized()
	_bastao(c, d, 1.0, 1.0)
	# punhos: seguram uma haste "virtual" que só oscila; a real rola na mão (mistura para a real ao sair)
	var w := deg_to_rad(DEF_PUNHO) * sin(th * 1.0 + 0.4)
	# base: a inclinação da haste na guarda (as mãos já seguram assim antes e depois da defesa)
	var gn := DEF_GUARDA.normalized()
	var vir_d := Basis(Vector3.BACK, w) * gn
	var vir_e := Basis(Vector3.BACK, -w * 0.8) * gn
	_dir_virtual = {"Right": d.slerp(vir_d, k).normalized(), "Left": d.slerp(vir_e, k).normalized()}
	# mãos ao longo da haste: duas mãos a ±DEF_R do centro; uma mão = direita no centro
	# a esquerda fica do lado da ponta (como na guarda); a direita do outro lado do centro
	var z_dir := -DEF_R * k * (1.0 - uma)
	var z_esq := lerpf(0.26, DEF_R, k)
	_s_esq_k = livre
	_s_dedos_esq = lv["dedos"]
	_disco.visible = k > 0.05 and not Jogo.args.has("sem_efeitos")     # o borrão do giro é efeito visual
	_disco.position = c
	_disco.basis = plano * Basis(Vector3.RIGHT, PI * 0.5)
	_disco.scale = Vector3.ONE
	(_disco.material_override as StandardMaterial3D).albedo_color.a = 0.22 * k * (0.85 + 0.15 * sin(tempo * 40.0))
	return [z_dir, z_esq]


## Salto Acrobático (Saru_Vault): a ponta do bastão firma no chão à frente, o corpo passa pelo apoio, tira o
## bastão do chão e faz uma pirueta lateral compacta (rotação só do visual), e pousa num pé, cedendo o joelho.
## Sincronizado pelas fases do SaruCombate (preparo → ar → pouso); tempos, trajetória e colisões são do gameplay.
## O salto controla as duas camadas: pernas e quadril (IK dos pés no preparo e no pouso, FK no ar) e
## tronco, cabeça e braços; o IK das mãos vem depois, sobre a pose final (animar).
const S_APOIO := 0.95           # ponta fincada a esta distância à frente (m)
const S_SOLTA := Vector2(0.15, 0.44)  # fração do arco em que a ponta sai do chão (com a saída dos pés)
const S_GIRO := Vector2(0.33, 0.86)   # fração do arco da pirueta
const S_ABRE := Vector2(0.74, 1.0)    # abre a pose para o pouso
const S_GIRO_INCL := 30.0       # inclinação lateral do giro (graus)

var _s_zesq := 0.3
var _s_dedos_esq := {}
var _combo_zesq := 0.26
var _pe_extra := {}               # deslocamento dos pés (Corpo) pedido pela pose do golpe, depois da locomoção
var _etapa_pose := 0
var _ultimo_recolhe := 0.0           # fechamento por dedo da mão esquerda na troca de pegada (vazio = uniforme)
var _s_esq_k := 0.0             # 0 = mão esquerda no bastão, 1 = braço aberto para equilibrar


func _para_corpo(p: Vector3) -> Vector3:
	return corpo.global_transform.affine_inverse() * p


## Corpo com giro (yaw), inclinação lateral (roll) e altura do arco; gira em torno do quadril.
func _corpo_salto(yaw: float, roll: float, alt: float) -> void:
	var b := Basis(Vector3(0, 0, 1), roll) * Basis(Vector3.UP, yaw)
	var pivo := Vector3(0.0, 0.8 + modelo.position.y, 0.0)
	corpo.transform = Transform3D(b, Vector3(0.0, alt, 0.0) + pivo - b * pivo)


## Ângulo final do corpo (relativo ao gameplay): de frente para o adversário no ponto de pouso, se ele
## estiver perto (como a guarda); sem adversário perto, termina na direção do salto. Giro sempre à esquerda.
func _salto_giro_total(l: Lutador, frente_m: Vector3) -> float:
	var P := SaruCombate.par(l)
	var resta := maxf(float(l.dados.get("dist", P.salto_distancia)) - float(l.dados.get("feito", 0.0)), 0.0)
	var pouso := l.global_position + frente_m * resta * (1.0 - SaruCombate.progresso_salto(l))
	var fim := 0.0
	var o := l.oponente
	if o != null and not o.morto:
		var d := o.global_position - pouso
		d.y = 0.0
		if d.length() > 0.1:
			fim = angle_difference(l.yaw, atan2(-d.x, -d.z)) * smoothstep(9.0, 5.5, d.length())
	var f := fposmod(fim, TAU)
	if f > 1.5 * PI:
		f -= TAU
	return TAU + f


func _pose_salto(l: Lutador) -> Array:
	var P := SaruCombate.par(l)
	var frente_m := Vector3(-sin(l.yaw), 0.0, -cos(l.yaw))
	if not _salto_ativo:
		_salto_ativo = true
		_s_ponta0 = ponta_mundo()
		_s_apoio = l.global_position + frente_m * S_APOIO + Vector3.UP * 0.03
		_s_yaw0 = angle_difference(l.yaw, _yaw_mundo_ant)
		_s_fim_ok = false
		_s_esq_k = 0.0
	if l.fase != "preparo" and not _s_fim_ok:
		_s_fim_ok = true
		_s_yaw_fim = _salto_giro_total(l, frente_m)
	var z_esq := 0.3                    # mão esquerda mais perto da ponta (guia); a direita fica no alto, cotovelo recolhido
	var pega := Vector3.ZERO
	var ponta := Vector3.ZERO
	var tras := 0.6
	_s_esq_k = 0.0
	if l.fase == "preparo":
		# 1. preparação: quadril desce, joelhos dobram; o braço direito leva a ponta até o chão
		var u := clampf(l.acao_t / P.salto_preparo, 0.0, 1.0)
		var k := smoothstep(0.0, 1.0, u)
		modelo.position.y = lerpf(-0.08, -0.22, k)
		_corpo_salto(lerp_angle(_s_yaw0, 0.0, smoothstep(0.0, 0.7, u)), 0.0, 0.0)
		_s_ik_pernas = true
		_alvos_pe["Left"] = [Vector3(-0.17, ALT_TORNOZELO, -0.14), 0.0]
		_alvos_pe["Right"] = [Vector3(0.17, ALT_TORNOZELO, 0.13), 18.0 * k]     # calcanhar sobe: impulso
		_rot("Hips", Vector3.RIGHT, 10.0 * k)
		_rot("Spine", Vector3.RIGHT, 18.0 * k)
		_rot("Spine1", Vector3.RIGHT, 6.0 * k)
		_rot("Head", Vector3.RIGHT, -18.0 * k)
		var toca := smoothstep(0.0, 0.65, u)                  # a ponta toca o chão em ~0,09 s e fica
		pega = Vector3(0.1, 0.92, -0.32).lerp(Vector3(0.14, 0.98 + modelo.position.y, -0.12), k)
		# o bastão gira na mão num arco (direção interpolada), da guarda até a ponta firmar no chão
		var d0 := _para_corpo(_s_ponta0) - pega
		var d1 := _para_corpo(_s_apoio) - pega
		ponta = pega + d0.normalized().slerp(d1.normalized(), toca) * lerpf(d0.length(), d1.length(), toca)
		tras = lerpf(0.75, 0.6, k)
		z_esq = 0.24                    # mesma pegada da guarda: a mão esquerda não desliza
	elif l.fase == "ar":
		var s := SaruCombate.progresso_salto(l)
		modelo.position.y = lerpf(-0.22, 0.0, smoothstep(0.0, 0.15, s))
		var su := clampf((s - S_GIRO.x) / (S_GIRO.y - S_GIRO.x), 0.0, 1.0)
		var e := su * su * su * (su * (su * 6.0 - 15.0) + 10.0)
		var giro := _s_yaw_fim * e
		var env := sin(PI * su)
		# 2. alavanca: com a ponta firme, o quadril passa à frente da pegada (o modelo avança em relação às mãos,
		# que ficam na haste), o tronco recua e as pernas ficam para trás empurrando
		var alav := smoothstep(0.0, 0.1, s) * (1.0 - smoothstep(0.17, 0.36, s))
		modelo.position.z = -0.17 * alav
		_corpo_salto(giro, deg_to_rad(S_GIRO_INCL) * env, SaruCombate.altura_arco(l, s))
		_s_ik_pernas = false
		_salto_pernas_ar(s, alav)
		var curva := lerpf(18.0, -16.0, smoothstep(0.0, 0.12, s)) * (1.0 - smoothstep(0.2, 0.36, s))
		_rot("Hips", Vector3.RIGHT, -10.0 * alav + 8.0 * env)
		_rot("Spine", Vector3.RIGHT, curva + 26.0 * env)          # 3. no meio do giro: enrolado (fechado)
		_rot("Spine1", Vector3.RIGHT, -6.0 * alav + 12.0 * env)
		# 3. pirueta: o quadril conduz e o peito vem atrás; o tronco inclina para o lado do giro
		_rot("Hips", Vector3.UP, 26.0 * env)
		_rot("Spine", Vector3.UP, -(26.0 + 16.0) * env)
		_rot("Spine", Vector3(0, 0, 1), -16.0 * env)
		_rot("Head", Vector3.RIGHT, 10.0 * alav - 6.0 - 8.0 * env)
		_rot("Head", Vector3.UP, _salto_olhar(giro, su))
		# bastão fincado: a mão desce e recua pela haste conforme o quadril passa (cotovelos abrem, empurrando);
		# a soltura gira a haste num arco contínuo até a diagonal rente ao corpo
		var solta := smoothstep(S_SOLTA.x, S_SOLTA.y, s)
		var empurra := smoothstep(0.0, 0.2, s)
		var pega_a := Vector3(0.14, 0.98 + modelo.position.y, -0.12).lerp(Vector3(0.16, 0.7, 0.16), empurra)
		var ponta_a := _para_corpo(_s_apoio)
		var pega_g := Vector3(0.1, 1.0, -0.14)
		var dir_g := Vector3(-0.45, -0.75, 0.3).normalized()
		var dir_a := (ponta_a - pega_a).normalized()
		var comp := lerpf((ponta_a - pega_a).length(), 0.62, solta)
		pega = pega_a.lerp(pega_g, solta)
		ponta = pega + dir_a.slerp(dir_g, solta) * comp
		tras = lerpf(0.6, 0.78, solta)
		# no apoio a mão esquerda desliza um pouco para perto da direita: o braço alcança com o corpo passando
		z_esq = lerpf(lerpf(0.24, 0.12, smoothstep(0.0, 0.12, s)), 0.3, smoothstep(0.5, 1.0, solta))
		# abre antes do pouso: o bastão sai pela frente para a guarda e o braço esquerdo abre para equilibrar
		var abre := smoothstep(S_ABRE.x, S_ABRE.y, s)
		if abre > 0.0:
			var d := _salto_arco_bastao(abre)
			var pega_o := pega_g.lerp(Vector3(0.24, 0.95, -0.3), abre)
			pega = pega_o
			ponta = pega_o + d * lerpf(0.62, 1.25, abre)
			tras = lerpf(0.78, 0.75, abre)
			_s_esq_k = abre
			# soltura: os dedos abrem um depois do outro (indicador primeiro) antes de a mão deixar a haste
			for i in 5:
				var f: String = ["Index", "Middle", "Ring", "Pinky", "Thumb"][i]
				var a0 := 0.04 * i
				_s_dedos_esq[f] = lerpf(1.0, -1.0, smoothstep(a0, a0 + 0.22, abre)) if abre < 0.7 \
					else lerpf(-1.0, -0.4, smoothstep(0.7, 1.0, abre))
	else:
		# 4. pouso elástico: o pé esquerdo toca primeiro e o joelho cede; o direito chega e firma a base
		var r := clampf(l._t_fase() / P.salto_pouso, 0.0, 1.0)
		var a := smoothstep(0.0, 0.3, r) - 0.6 * smoothstep(0.3, 1.0, r)
		modelo.position.y = -(0.02 + 0.22 * a)
		var fim := _s_yaw_fim - TAU
		_corpo_salto(fim, 0.0, 0.0)
		_guarda_off = fim                   # a guarda continua daqui, sem tranco
		_s_ik_pernas = true
		_alvos_pe["Left"] = [Vector3(-0.17, ALT_TORNOZELO, -0.14), 0.0]
		var chega := smoothstep(0.0, 0.4, r)
		_alvos_pe["Right"] = [Vector3(0.2, 0.3, 0.06).lerp(Vector3(0.17, ALT_TORNOZELO, 0.12), chega), lerpf(-12.0, 0.0, chega)]
		_rot("Hips", Vector3.RIGHT, 8.0 * a)
		_rot("Spine", Vector3.RIGHT, 5.0 + 20.0 * a)
		# a cabeça já encontrou o adversário; o peito termina de alinhar agora
		var alinha := 1.0 - smoothstep(0.0, 0.6, r)
		_rot("Spine", Vector3.UP, -12.0 * alinha)
		_rot("Head", Vector3.UP, 12.0 * alinha)
		_rot("Head", Vector3.RIGHT, -6.0 - 12.0 * a)
		# o bastão termina o arco até a guarda e a mão esquerda volta a segurá-lo
		var g := smoothstep(0.0, 0.8, r)
		var d := _salto_arco_bastao(1.0).slerp(Vector3(-0.92, 0.25, -0.3).normalized(), g)
		pega = Vector3(0.24, 0.95, -0.3).lerp(Vector3(0.1, 0.86, -0.32), g) + Vector3(0, modelo.position.y + 0.08 - 0.06 * sin(PI * g), 0)
		ponta = pega + d * 1.25
		tras = 0.75
		z_esq = 0.26
		# retomada: a mão chega aberta à haste (~r 0,4), a palma encosta e os dedos fecham em sequência
		# (indicador, médio, anelar, mínimo) e o polegar fecha por último, por oposição
		_s_esq_k = 1.0 - smoothstep(0.0, 0.55, r)
		for i in 5:
			var f: String = ["Index", "Middle", "Ring", "Pinky", "Thumb"][i]
			var c0 := 0.45 + 0.06 * i
			_s_dedos_esq[f] = lerpf(-1.0, 1.0, smoothstep(c0, c0 + 0.18, r))
	var dir := ponta - pega
	_bastao(pega, dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD, maxf(dir.length(), 0.3), tras)
	_s_zesq = z_esq
	return [0.0, z_esq]


## Arco do bastão na abertura: da diagonal do giro, passa pela frente e chega ao lado da guarda.
func _salto_arco_bastao(k: float) -> Vector3:
	var giro := Vector3(-0.45, -0.75, 0.3).normalized()
	var frente := Vector3(0.1, -0.2, -1.0).normalized()
	var lado := Vector3(-0.85, 0.3, -0.45).normalized()
	return giro.slerp(frente, smoothstep(0.0, 0.5, k)) if k < 0.5 else frente.slerp(lado, smoothstep(0.5, 1.0, k))


## Pernas no ar: empurram (estendem), o joelho esquerdo recolhe primeiro e o direito acompanha mais aberto;
## antes do pouso a esquerda estica para tocar o chão e a direita fica dobrada.
func _salto_pernas_ar(s: float, alav := 0.0) -> void:
	var push := smoothstep(0.0, 0.1, s)
	var kl := smoothstep(0.14, 0.3, s)          # o joelho esquerdo recolhe primeiro...
	var kr := smoothstep(0.22, 0.4, s)          # ...e o direito depois
	var ol := smoothstep(0.66, 0.9, s)          # na descida a perna esquerda abre em direção ao chão
	var orr := smoothstep(0.82, 1.0, s)
	var lt := lerpf(lerpf(lerpf(-35.0, -8.0, push), -118.0, kl), -12.0, ol)
	var lk := lerpf(lerpf(lerpf(60.0, 12.0, push), 145.0, kl), 10.0, ol)
	var rt := lerpf(lerpf(lerpf(-35.0, -4.0, push), -98.0, kr), -55.0, orr)
	var rk := lerpf(lerpf(lerpf(60.0, 8.0, push), 132.0, kr), 80.0, orr)
	# alavanca: as pernas ficam para trás do quadril enquanto ele passa à frente da pegada
	lt += 28.0 * alav * (1.0 - kl)
	rt += 34.0 * alav * (1.0 - kr)
	lk += 35.0 * alav * (1.0 - kl)
	rk += 45.0 * alav * (1.0 - kr)
	_rot("LeftUpLeg", Vector3.RIGHT, lt)
	_rot("LeftLeg", Vector3.RIGHT, lk)
	_rot("RightUpLeg", Vector3.RIGHT, rt)
	_rot("RightLeg", Vector3.RIGHT, rk)
	_rot("RightUpLeg", Vector3(0, 0, 1), -20.0 * kr * (1.0 - orr))     # joelho direito aberto para fora
	_rot("LeftUpLeg", Vector3(0, 0, 1), -6.0 * kl * (1.0 - ol))
	_rot("LeftFoot", Vector3.RIGHT, 25.0 * (push - kl) + 18.0 * ol)    # pé esquerdo aponta para o chão
	_rot("RightFoot", Vector3.RIGHT, 20.0 * (push - kr))


## Olhar na pirueta (graus, relativo ao tronco): no começo a cabeça fica para trás (mantém o alvo); na saída
## vira antes do corpo e já aponta para onde ele vai terminar (o adversário).
func _salto_olhar(giro: float, su: float) -> float:
	if su <= 0.0:
		return 0.0
	var feito := rad_to_deg(giro)
	var resta := rad_to_deg(_s_yaw_fim) - feito
	var lidera := smoothstep(170.0, 115.0, resta)
	return -minf(feito, 50.0) * (1.0 - lidera) + clampf(resta, 0.0, 80.0) * lidera


## Bastão Colossal (R) — Saru_Ult_Start/Impact/Recover. A direção trava ao apertar; o acerto é em
## t = ult_preparo, na faixa de 0 até o alcance (até a parede). A pose segue os mesmos tempos:
##   carga (ULT_CARGA): base aberta, joelhos flexionados, quadril baixo, haste junto ao corpo com o ombro
##     direito atrás; cabeça e peito apontam para a faixa;
##   subida (até ULT_PICO): o joelho esquerdo recolhe antes do direito, o tronco torce um pouco, a haste cresce
##     acima e atrás da cabeça e o corpo inclina à frente como contrapeso; no alto a cabeça já procura a faixa;
##   descida (até ult_preparo): o quadril puxa para baixo, os ombros trazem a haste com as duas mãos, a ponta
##     acelera e toca o chão no fim da faixa exatamente no instante do acerto; pousa aberto e baixo, o joelho da
##     frente carregando mais peso;
##   recuperação: fica baixo enquanto a haste retrai, os cotovelos dobram, o quadril sobe e volta à guarda.
## Pernas por IK o tempo todo: os pés ficam fincados na carga e no pouso e recolhem no ar.
const ULT_CARGA := 0.24           # fim da carga (s)
const ULT_SAI := Vector2(0.24, 0.29)   # cada pé sai do chão (esquerdo primeiro, direito depois)
const ULT_PICO := 0.56            # ponto mais alto (s)
const ULT_POUSO := 0.79           # os pés voltam ao chão, logo antes do impacto
const ULT_ALTURA := 0.8           # altura do salto (m)
const ULT_PEGA_ESP := 1.3         # espessura máxima do trecho da empunhadura (o resto do bastão cresce mais)

var _ult_esp := 1.0

func _pose_ult(l: Lutador) -> Array:
	var P := SaruCombate.par(l)
	var t := l.acao_t
	var L := float(l.dados.get("alcance", P.ult_alcance))
	var T := P.ult_preparo
	_s_ik_pernas = true
	# direção travada no Corpo (descontado o giro visual) e a origem do golpe
	var mira: Vector3 = l.dados.get("dir", l.frente())
	var dc := corpo.global_basis.inverse() * mira
	dc.y = 0.0
	dc = dc.normalized()
	var lado := dc.cross(Vector3.UP).normalized()          # direita do golpe
	var origem := corpo.global_transform.affine_inverse() * l.global_position
	origem.y = 0.0
	# tempos
	var carga := smoothstep(0.0, ULT_CARGA, t)
	var sobe := clampf((t - ULT_CARGA) / (ULT_PICO - ULT_CARGA), 0.0, 1.0)
	var desce := clampf((t - ULT_PICO) / (T - ULT_PICO), 0.0, 1.0)
	var r := 0.0
	if l.fase == "recuperacao":
		r = clampf(l._t_fase() / P.ult_recuperacao, 0.0, 1.0)
	elif l.fase == "impacto":
		r = 0.0
	# altura do corpo: sai do chão, sobe desacelerando e cai acelerando (puxado pela haste)
	var h := 0.0
	if t > ULT_CARGA and t < ULT_POUSO:
		if t < ULT_PICO:
			var a := (t - ULT_CARGA) / (ULT_PICO - ULT_CARGA)
			h = ULT_ALTURA * (1.0 - (1.0 - a) * (1.0 - a))
		else:
			var b := (t - ULT_PICO) / (ULT_POUSO - ULT_PICO)
			h = ULT_ALTURA * (1.0 - b * b)
	corpo.position.y = h
	# pés: no chão (compensando a altura do corpo) ou recolhidos; esquerdo sai antes, direito pousa primeiro
	var ar_e := smoothstep(ULT_SAI.x - 0.02, ULT_SAI.x + 0.06, t) * (1.0 - smoothstep(ULT_POUSO - 0.06, ULT_POUSO, t))
	var ar_d := smoothstep(ULT_SAI.y - 0.02, ULT_SAI.y + 0.06, t) * (1.0 - smoothstep(ULT_POUSO - 0.09, ULT_POUSO - 0.03, t))
	var tuck_e := 0.42 * smoothstep(ULT_SAI.x, ULT_PICO - 0.08, t)
	var tuck_d := 0.3 * smoothstep(ULT_SAI.y + 0.04, ULT_PICO, t)
	var base_e := Vector3(-0.17, 0.0, -0.14)
	var base_d := Vector3(0.17, 0.0, 0.13)
	var carga_e := Vector3(-0.27, 0.0, -0.2)
	var carga_d := Vector3(0.27, 0.0, 0.22)
	var pouso_e := Vector3(-0.3, 0.0, -0.4)              # frente: recebe mais peso
	var pouso_d := Vector3(0.3, 0.0, 0.32)
	var chega := smoothstep(ULT_PICO, ULT_POUSO, t)       # os pés vão abrindo para o pouso durante a descida
	var volta_base := smoothstep(0.35, 0.95, r)
	var pe_e := base_e.lerp(carga_e, carga).lerp(pouso_e, chega).lerp(base_e, volta_base)
	var pe_d := base_d.lerp(carga_d, carga).lerp(pouso_d, chega).lerp(base_d, volta_base)
	pe_e.y = ALT_TORNOZELO - h + ar_e * (h + tuck_e)
	pe_d.y = ALT_TORNOZELO - h + ar_d * (h + tuck_d)
	pe_e.z -= 0.08 * ar_e
	pe_d.z += 0.05 * ar_d
	_alvos_pe["Left"] = [origem + pe_e, -25.0 * ar_e]
	_alvos_pe["Right"] = [origem + pe_d, -35.0 * ar_d + 15.0 * carga * (1.0 - ar_d) * (1.0 - chega)]
	# quadril: baixo na carga, solto no ar, bem baixo no impacto; sobe na recuperação
	var baixo := 0.2 * carga * (1.0 - smoothstep(ULT_CARGA, ULT_CARGA + 0.08, t)) \
		+ 0.27 * smoothstep(ULT_POUSO - 0.04, T, t) * (1.0 - smoothstep(0.3, 0.95, r))
	modelo.position.y = -baixo
	# tronco: ombro direito atrás na carga, torção curta na subida, contrapeso à frente, arco no alto,
	# dobra na descida; a cabeça mira a faixa
	var torce := sin(PI * sobe) * (1.0 - desce)
	var e := desce * desce * (3.0 - 2.0 * desce)
	var pitch := 12.0 * carga
	if t >= ULT_CARGA:
		pitch = lerpf(12.0, 10.0, sobe) - 22.0 * smoothstep(0.65, 1.0, sobe) * (1.0 - e) + 44.0 * e
	pitch = lerpf(pitch, 8.0, smoothstep(0.2, 0.9, r))
	var yaw := -16.0 * carga * (1.0 - sobe) + 14.0 * torce
	yaw *= 1.0 - smoothstep(0.0, 0.5, desce)
	_rot("Hips", Vector3.UP, yaw * 0.6)
	_rot("Spine", Vector3.UP, yaw * 0.4)
	_rot("Spine", Vector3.FORWARD, 9.0 * torce)
	_rot("Hips", Vector3.RIGHT, 8.0 * carga * (1.0 - sobe) + 12.0 * e * (1.0 - r))
	_rot("Spine", Vector3.RIGHT, pitch * 0.6)
	_rot("Spine1", Vector3.RIGHT, pitch * 0.3)
	_rot("Head", Vector3.UP, -yaw)
	_rot("Head", Vector3.RIGHT, -pitch * 0.55 + 16.0 * smoothstep(0.6, 1.0, sobe) * (1.0 - desce) + 6.0 * carga)
	# arma: junto ao corpo na carga; cresce acima e atrás da cabeça na subida; desce até o fim da faixa
	var chao := origem + dc * L + Vector3.UP * 0.05
	var y_ombro := 1.12 - baixo
	var pega_carga := origem + lado * 0.2 + Vector3.UP * (y_ombro - 0.15) + dc * 0.06
	var pega_alto := origem + lado * 0.06 + Vector3.UP * (y_ombro + 0.42) + dc * 0.12
	var pega_pico := origem + lado * 0.04 + Vector3.UP * (y_ombro + 0.36) + dc * 0.18
	var pega_imp := origem + lado * 0.05 + Vector3.UP * (y_ombro - 0.2) + dc * 0.42
	var pega := pega_carga.lerp(pega_alto, smoothstep(0.0, 0.7, sobe)).lerp(pega_pico, smoothstep(0.7, 1.0, sobe))
	pega = pega.lerp(pega_imp, e)
	# ângulo da haste no plano vertical da faixa: 0 = vertical, + = para a frente, - = para trás
	var phi := lerpf(-8.0, -18.0, carga) + (-30.0 + 12.0) * smoothstep(0.0, 1.0, sobe)
	var dir := (Vector3.UP * cos(deg_to_rad(phi)) + dc * sin(deg_to_rad(phi)) + lado * 0.12 * (1.0 - e)).normalized()
	var para_chao := (chao - pega).normalized()
	# a descida acelera até o fim: a ponta percorre o arco de trás até o chão
	var arco := desce * desce * desce * (2.0 - desce)          # lenta no começo, rápida no fim, chega em 1 no acerto
	dir = dir.slerp(para_chao, arco).normalized()
	var crescer := smoothstep(0.1, 0.9, sobe)
	var frente := lerpf(1.25, chao.distance_to(pega) * 0.55, crescer)
	frente = lerpf(frente, chao.distance_to(pega), arco)
	var esp := lerpf(1.0, 2.6, crescer)
	if t >= T:
		# impacto e recuperação: a ponta fica no fim da faixa, depois a haste retrai e volta à guarda
		dir = para_chao
		frente = chao.distance_to(pega)
		var retrai := smoothstep(0.12, 0.6, r)
		var guarda := smoothstep(0.45, 1.0, r)
		frente = lerpf(frente, 1.25, retrai)
		esp = lerpf(2.6, 1.0, retrai)
		var pega_g := Vector3(0.1, 0.92 - baixo, -0.32)
		pega = pega.lerp(pega_imp.lerp(pega_g, 0.5), retrai).lerp(pega_g, guarda)
		dir = dir.slerp(Vector3(-0.92, 0.25, -0.3).normalized(), guarda).normalized()
	_ult_esp = minf(esp, ULT_PEGA_ESP)
	_bastao(pega, dir, frente, lerpf(0.6, 0.75, smoothstep(0.45, 1.0, r)), esp)
	return [0.0, 0.3]


# ------------------------------------------------------------------ rastro, sons e efeitos

func _atualizar_rastro(l: Lutador) -> void:
	var ativo := (l.acao == SaruCombate.COMBO and l.fase == "ativo") or (l.acao == SaruCombate.EXT and l.fase == "ativo") \
		or (l.acao == SaruCombate.ULT and l.acao_t > 0.68 and l.fase != "recuperacao")
	var ponta := bastao.global_transform * Vector3(0, 0, -_frente)
	var meio := bastao.global_transform * Vector3(0, 0, -_frente * 0.55)
	if ativo and not Jogo.args.has("sem_efeitos"):          # o rastro é efeito visual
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
