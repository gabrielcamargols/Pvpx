extends VisualBase
## Pantera Cinza (Guerreiro): gato cavaleiro (Meshy, esqueleto Mixamo) com as animações do Great Sword Pack.
## Modelo: assets/pantera/guerreiro.fbx (52 ossos "mixamorig_*"). Animações: assets/pantera/guerreiro_anims.res,
##   montada por tools/montar_anims_pantera.gd (12 clipes, sem deslocamento horizontal do quadril).
## A animação vem do esqueleto: cada ação do jogo amostra um clipe do pack, com o tempo do clipe esticado
##   para casar com os tempos de golpe do kit (acao_t). O golpe encosta no instante do acerto.
## A espada (código, provisória) vai num BoneAttachment3D na mão direita (mixamorig_RightHand).

const S := 0.895   # o FBX tem 1,9 m de altura; o lutador mede 1,7 m
const ACO_ESCURO := Color("3c4350")
const LAMINA := Color("b9c4d2")
const PUNHO := Color("4a3328")
const ESCALA_ESPADA := 1.0
## Espada de cristal (Meshy "Crystal Vanguard"): malha com 3,05 m e empunhadura em y≈-1,25; reduzida para ~1,25 m.
const ESCALA_CRISTAL := 0.46
const PUNHO_CRISTAL_Y := -1.25
## Giro da lâmina em torno do próprio eixo (a face larga fica para o lado do corpo ou para a frente).
const ROLAGEM_ESPADA := 0.0
## A lâmina sai da mão direita ao longo de -Z do osso (o punho segura a espada nesse eixo).
const LAMINA_NA_MAO := Vector3(0, 0, -1)
## Centro do punho fechado, no espaço do osso da mão: os dedos saem em +Y e se alinham em Z (o punho segura em Z).
const DESLOC_PUNHO := Vector3(0.0, 0.088, 0.008)
const MAO := "mixamorig_RightHand"
## Deslocamento do cabo ao longo da lâmina, a partir do meio das duas palmas.
const OFFSET_CABO := 0.0
const MAO_ESQ := "mixamorig_LeftHand"
## Centro da palma esquerda no espaço do osso da mão esquerda (espelho do direito).
const DESLOC_PUNHO_ESQ := Vector3(0.0, 0.088, -0.008)
const ANIMS := ["Guarda", "Corrida", "Espada", "Cabo", "Investida", "Esquiva_Esq", "Esquiva_Dir", "Carga", "Giro",
	"Dano", "Atordoado", "Morte"]

var corpo: Node3D
var modelo: Node3D
var braco_espada: Node3D
var _osso_dir := -1
var _osso_esq := -1
var espada: Node3D
var brilho: MeshInstance3D
var esq: Skeleton3D
var _anims := {}                   # nome → Animation
var _faixas := {}                  # nome → [[osso, tipo, trilha], ...]
var _osso_quadril := -1
var _peso_acao := 0.0
var _ultima_acao := []             # [nome, t] da última pose de golpe (para soltar suave)
var _t_morte := 0.0
var _t_atordoado := 0.0


func _ready() -> void:
	corpo = pivo(self, "Corpo", Vector3.ZERO)
	modelo = load("res://assets/pantera/guerreiro.fbx").instantiate()
	modelo.name = "Modelo_Guerreiro"
	modelo.scale = Vector3.ONE * S
	modelo.rotation_degrees.y = 180.0        # Mixamo olha para +Z; o jogo, para -Z
	corpo.add_child(modelo)
	_aplicar_estilo(modelo)
	esq = modelo.find_children("*", "Skeleton3D", true, false)[0]
	_osso_quadril = esq.find_bone("mixamorig_Hips")
	_osso_dir = esq.find_bone(MAO)
	_osso_esq = esq.find_bone(MAO_ESQ)
	var lib: AnimationLibrary = load("res://assets/pantera/guerreiro_anims.res")
	for n in ANIMS:
		_preparar_anim(lib.get_animation(n), n)
	_aplicar_pose([["Guarda", 0.0, 1.0]])
	braco_espada = _anexo(MAO)
	espada = pivo(braco_espada, "Espada_PROVISORIA", DESLOC_PUNHO)
	espada.basis = Basis(Quaternion(Vector3.UP, LAMINA_NA_MAO.normalized())) * Basis(Vector3.UP, ROLAGEM_ESPADA)
	espada.scale = Vector3.ONE * ESCALA_ESPADA
	_espada_cristal(espada)


## Materiais estilizados, compartilhados por todas as Panteras (evita cópia por instância).
static var _mats_estilizados := {}


func _aplicar_estilo(n: Node) -> void:
	# cel shading + contorno, mantendo a textura de cor do modelo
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
	mi.position = Vector3(0, -PUNHO_CRISTAL_Y * ESCALA_CRISTAL, 0)   # empunhadura na origem da mão
	e.add_child(mi)
	brilho = Estilo.peca(e, Estilo.esfera(0.16, 6, 3), Color(1.0, 0.35, 0.2), Vector3(0, 0.72, 0))
	var mb := StandardMaterial3D.new()
	mb.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mb.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mb.albedo_color = Color(1.0, 0.4, 0.2, 0.0)
	brilho.material_override = mb
	brilho.scale = Vector3(1.2, 5.0, 1.2)


func _espada(e: Node3D) -> void:
	# empunhadura no pivô; lâmina larga em forma de folha apontando para +Y local
	Estilo.peca(e, Estilo.cilindro(0.028, 0.028, 0.24, 6), PUNHO, Vector3(0, 0.0, 0), Vector3.ZERO, Estilo.Contorno.CILINDRO, 0.01)
	Estilo.peca(e, Estilo.esfera(0.045, 6, 3), ACO_ESCURO, Vector3(0, -0.14, 0))
	Estilo.peca(e, Estilo.caixa(0.3, 0.05, 0.07), ACO_ESCURO, Vector3(0, 0.14, 0), Vector3.ZERO, Estilo.Contorno.CAIXA, 0.012)
	var lam := MeshInstance3D.new()
	lam.name = "Lamina"
	lam.mesh = Estilo.facetar(_malha_folha(1.0, 0.3, 0.04))
	lam.material_override = Estilo.material(LAMINA, Estilo.Contorno.RADIAL, 0.015)
	lam.position = Vector3(0, 0.165 + 0.475, 0)
	e.add_child(lam)
	brilho = Estilo.peca(e, Estilo.esfera(0.16, 6, 3), Color(1.0, 0.35, 0.2), Vector3(0, 0.6, 0))
	var mb := StandardMaterial3D.new()
	mb.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mb.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mb.albedo_color = Color(1.0, 0.4, 0.2, 0.0)
	brilho.material_override = mb
	brilho.scale = Vector3(1.2, 5.0, 1.2)

## Lâmina em folha: seção em losango, largura máxima a ~40% do comprimento. Centrada na origem.
func _malha_folha(comp: float, larg: float, esp: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 8
	var anel := []
	for i in n + 1:
		var t := float(i) / n
		var w := larg * 0.5 * pow(sin(PI * clampf(t * 0.85 + 0.1, 0.0, 1.0)), 0.8)
		if i == n:
			w = 0.0
		var y := -comp * 0.5 + comp * t
		anel.append([Vector3(-w, y, 0), Vector3(0, y, -esp * (w / (larg * 0.5) if larg > 0 else 0.0)), Vector3(w, y, 0), Vector3(0, y, esp * (w / (larg * 0.5)))])
	for i in n:
		var a: Array = anel[i]
		var b: Array = anel[i + 1]
		for k in 4:
			var k2 := (k + 1) % 4
			st.add_vertex(a[k]); st.add_vertex(b[k2]); st.add_vertex(b[k])
			st.add_vertex(a[k]); st.add_vertex(a[k2]); st.add_vertex(b[k2])
	# base fechada
	var a0: Array = anel[0]
	st.add_vertex(a0[0]); st.add_vertex(a0[1]); st.add_vertex(a0[2])
	st.add_vertex(a0[0]); st.add_vertex(a0[2]); st.add_vertex(a0[3])
	return st.commit()

# ---------------------------------------------------------------- esqueleto: anexos e amostragem

var _anexos := {}

func _anexo(osso: String) -> BoneAttachment3D:
	if _anexos.has(osso):
		return _anexos[osso]
	var b := BoneAttachment3D.new()
	b.name = "Anexo_" + osso
	b.bone_name = osso
	esq.add_child(b)
	_anexos[osso] = b
	return b


func _preparar_anim(a: Animation, nome: String) -> void:
	_anims[nome] = a
	var lista := []
	for t in a.get_track_count():
		var osso := esq.find_bone(str(a.track_get_path(t).get_concatenated_subnames()))
		if osso < 0:
			continue
		lista.append([osso, a.track_get_type(t), t])
	_faixas[nome] = lista


## Mistura de ações: [[nome, tempo, peso], ...]. Devolve {osso: [pos, rot, escala]}.
func _amostrar(camadas: Array) -> Dictionary:
	var out := {}
	var acum := {}
	for c in camadas:
		var w: float = c[2]
		if w <= 0.001:
			continue
		var a: Animation = _anims[c[0]]
		var t: float = clampf(c[1], 0.0, a.length)
		var pose := {}
		for f in _faixas[c[0]]:
			var o: int = f[0]
			if not pose.has(o):
				pose[o] = [esq.get_bone_rest(o).origin, esq.get_bone_rest(o).basis.get_rotation_quaternion(), Vector3.ONE]
			match f[1]:
				Animation.TYPE_POSITION_3D: pose[o][0] = a.position_track_interpolate(f[2], t)
				Animation.TYPE_ROTATION_3D: pose[o][1] = a.rotation_track_interpolate(f[2], t)
				Animation.TYPE_SCALE_3D: pose[o][2] = a.scale_track_interpolate(f[2], t)
		for o in pose:
			if not out.has(o):
				out[o] = pose[o]
				acum[o] = w
			else:
				var k: float = w / (acum[o] + w)
				out[o] = [out[o][0].lerp(pose[o][0], k), (out[o][1] as Quaternion).slerp(pose[o][1], k), out[o][2].lerp(pose[o][2], k)]
				acum[o] += w
	return out


func _aplicar_pose(camadas: Array) -> void:
	var p := _amostrar(camadas)
	for o in p:
		if o != _osso_quadril:
			esq.set_bone_pose_position(o, p[o][0])    # só o quadril desliza; o resto fica no comprimento do osso
		else:
			esq.set_bone_pose_position(o, p[o][0])
		esq.set_bone_pose_rotation(o, p[o][1])
		esq.set_bone_pose_scale(o, p[o][2])


func _dur(nome: String) -> float:
	return (_anims[nome] as Animation).length


## Tempo do clipe por interpolação linear dos pontos [[tempo_do_jogo, tempo_do_clipe], ...].
func _warp(pts: Array, t: float) -> float:
	if t <= pts[0][0]:
		return pts[0][1]
	for i in range(1, pts.size()):
		if t <= pts[i][0]:
			var k: float = (t - pts[i - 1][0]) / (pts[i][0] - pts[i - 1][0])
			return lerpf(pts[i - 1][1], pts[i][1], k)
	return pts[pts.size() - 1][1]


# Mapa entre o tempo do golpe no jogo e o tempo do clipe do pack (o golpe encosta no tempo de acerto do kit).
const W_ESPADA := [[0.0, 0.25], [0.14, 0.67], [0.28, 0.95], [0.42, 1.2]]
const W_CABO := [[0.0, 0.1], [0.10, 0.37], [0.24, 0.7], [0.38, 1.1]]
const W_INVESTIDA := [[0.0, 0.07], [0.15, 0.9], [0.6, 1.45]]


# ---------------------------------------------------------------- animação pelo esqueleto

func animar(dt: float) -> void:
	var l := lutador
	var t := l.acao_t
	var mov := clampf(l.velocidade_vis, 0.0, 1.0)
	var g := 0.0
	# locomoção: guarda parada ↔ corrida (fase contínua)
	var loco := [["Guarda", fmod(tempo, _dur("Guarda")), 1.0 - mov],
		["Corrida", fmod(tempo * 1.1, _dur("Corrida")), mov]]
	var golpe := []          # [nome, tempo]
	match l.acao:
		"espada":
			golpe = ["Espada", _warp(W_ESPADA, t)]
		"cabo":
			golpe = ["Cabo", _warp(W_CABO, t)]
		"investida":
			if l.fase == "recuperando":
				var k := prog(t - float(l.dados.get("t0", 0.0)), 0.0, l.kit.h1.recuperacao)
				golpe = ["Investida", lerpf(1.45, _dur("Investida"), k)]
			else:
				golpe = ["Investida", _warp(W_INVESTIDA, t)]
		"esquiva":
			var dd: Vector3 = l.dados.get("dir", l.direita())
			var nome := "Esquiva_Dir" if dd.dot(l.direita()) >= 0.0 else "Esquiva_Esq"
			golpe = [nome, prog(t, 0.0, l.kit.h3.duracao) * _dur(nome)]
		"ultimate":
			var h := l.kit.h4
			if l.fase == "preparo":
				g = prog(t, 0.0, h.preparo)
				golpe = ["Carga", lerpf(0.2, 2.8, g)]
			else:
				var tt := t - float(l.dados.get("t0", 0.0))
				golpe = ["Giro", 0.2 + tt * 3.0]
				g = 1.0 - prog(tt, 0.0, 0.15)
	if l.atordoado_t > 0.0:
		_t_atordoado += dt
		golpe = ["Atordoado", _t_atordoado]
	else:
		_t_atordoado = 0.0
	if l.morto:
		_t_morte += dt
		golpe = ["Morte", _t_morte]
	else:
		_t_morte = 0.0
	# entra rápido no golpe e solta suave de volta à guarda
	if not golpe.is_empty():
		_peso_acao = minf(1.0, _peso_acao + dt / 0.05)
		_ultima_acao = golpe
	else:
		_peso_acao = maxf(0.0, _peso_acao - dt / 0.15)
	var camadas := loco.duplicate()
	if _peso_acao > 0.0 and not _ultima_acao.is_empty():
		for c in camadas:
			c[2] *= 1.0 - _peso_acao
		camadas.append([_ultima_acao[0], _ultima_acao[1], _peso_acao])
	# reação a dano por cima de tudo
	if l.hit_t > 0.0 and not l.morto:
		var k := clampf(l.hit_t / 0.15, 0.0, 1.0)
		camadas.append(["Dano", (1.0 - k) * 0.35, k * 1.5])
	_aplicar_pose(camadas)
	_empunhar_com_duas_maos()
	(brilho.material_override as StandardMaterial3D).albedo_color.a = 0.55 * g * (0.8 + 0.2 * sin(tempo * 30.0))


## Espada de duas mãos: o eixo da lâmina passa pelas duas palmas (a esquerda embaixo, a direita acima) e o cabo
## fica entre elas. Quando as mãos quase se encostam (o eixo some), volta para a empunhadura de uma mão.
func _empunhar_com_duas_maos() -> void:
	var rd := _fk(_osso_dir)
	var re := _fk(_osso_esq)
	var pd: Vector3 = rd * DESLOC_PUNHO
	var pe: Vector3 = re * DESLOC_PUNHO_ESQ
	var antigo := Transform3D(rd.basis.orthonormalized() * espada_base(), pd)
	var d := pd - pe
	var w := smoothstep(0.10, 0.17, d.length())
	if w <= 0.0:
		espada.transform = rd.affine_inverse() * antigo
		return
	var y_antigo: Vector3 = antigo.basis.y
	var rot := Basis(Quaternion(y_antigo.normalized(), d.normalized()))
	var novo := Transform3D(rot * antigo.basis, (pd + pe) * 0.5 + d.normalized() * OFFSET_CABO)
	var q := antigo.basis.get_rotation_quaternion().slerp(novo.basis.get_rotation_quaternion(), w)
	var t := Transform3D(Basis(q), antigo.origin.lerp(novo.origin, w))
	espada.transform = rd.affine_inverse() * t


func espada_base() -> Basis:
	return Basis(Quaternion(Vector3.UP, LAMINA_NA_MAO.normalized())) * Basis(Vector3.UP, ROLAGEM_ESPADA)


## Transformação do osso no espaço do esqueleto (a pose recém aplicada, sem depender do cache do Skeleton3D).
func _fk(osso: int) -> Transform3D:
	var t := esq.get_bone_pose(osso)
	var p := esq.get_bone_parent(osso)
	while p >= 0:
		t = esq.get_bone_pose(p) * t
		p = esq.get_bone_parent(p)
	return t
