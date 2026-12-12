extends VisualBase
## Pantera Cinza (Guerreiro).
## FINAL (Blender, com rig): corpo, rosto e peitoral → assets/pantera/pantera_cinza_rig.glb
##   (68 ossos de deformação; rig de controle completo em docs/rig/pantera/Pantera_rig.blend).
##   A animação vem do esqueleto: as ações do GLB são amostradas pelo tempo de cada golpe (acao_t),
##   então o golpe na tela bate exatamente com o tempo do jogo.
## PROVISÓRIO (código): ombreiras, braçadeiras, cinto, placa das costas, placas do saiote, joelheiras,
##   botas, espada e as duas abas vermelhas — presos aos ossos por BoneAttachment3D.
## Abas vermelhas: malhas independentes (AbaFrente, AbaTras), cada uma com sua própria cadeia de
##   3 ossos ligada ao osso "Quadril" do Skeleton3D "EsqueletoAbas". Ao trocar pelo rig final,
##   mantenha os nomes das cadeias: Quadril → AbaFrente_1..3 e Quadril → AbaTras_1..3.

const S := 1.7   # o GLB tem 1 m de altura
const ACO := Color("5b6576")
const ACO_CLARO := Color("6e7a8c")
const ACO_ESCURO := Color("3c4350")
const VERMELHO := Color("c8202a")
const COURO := Color("5a4034")
const LAMINA := Color("b9c4d2")
const PUNHO := Color("4a3328")

var corpo: Node3D
var modelo: Node3D
var braco_espada: Node3D
var espada: Node3D
const LAMINA_NO_OSSO := Vector3(0.587, 0.48, 0.653)   # direção da lâmina em Arma.R (corpo: cima e um pouco para a direita)
var brilho: MeshInstance3D
var esqueleto: Skeleton3D          # abas (cadeias próprias)
var _ossos := {}
var esq: Skeleton3D                # esqueleto do modelo
var _anims := {}                   # nome → Animation
var _faixas := {}                  # nome → [[osso, tipo, trilha], ...]
var _ossos_rosto: Array[int] = []
var _acao_ant := ""
var _peso_acao := 0.0
var _ultima_acao := []             # [nome, t] da última pose de golpe (para soltar suave)
var _t_morte := 0.0
var _piscar_em := 2.0
const OSSOS_ROSTO := ["Mandibula", "Orelha1.L", "Orelha2.L", "Orelha1.R", "Orelha2.R", "Olho.L", "Olho.R",
	"Pupila.L", "Pupila.R", "Sobrancelha.L", "Sobrancelha.R"]
const ANIMS := ["Guarda", "Corrida_Guarda", "Golpe_Espada", "Golpe_Cabo", "Investida_Pose", "Investida_Recupera",
	"Esquiva_Direita", "Esquiva_Esquerda", "Ultimate_Carga", "Ultimate_Golpe", "Atordoado", "Dano", "Morte",
	"Expr_Neutra", "Expr_Combate", "Expr_Impacto", "Expr_Esforco", "Piscar"]


func _ready() -> void:
	corpo = pivo(self, "Corpo", Vector3.ZERO)
	modelo = load("res://assets/pantera/pantera_cinza_rig.glb").instantiate()
	modelo.name = "Modelo_Blender"
	modelo.scale = Vector3.ONE * S
	modelo.position = Vector3(0, 0.5 * S, 0)
	modelo.rotation_degrees.y = 90.0
	corpo.add_child(modelo)
	_aplicar_estilo_glb(modelo)
	esq = modelo.find_children("*", "Skeleton3D", true, false)[0]
	var ap: AnimationPlayer = modelo.find_children("*", "AnimationPlayer", true, false)[0]
	for n in ANIMS:
		_preparar_anim(ap.get_animation(n), n)
	ap.stop()
	ap.process_mode = Node.PROCESS_MODE_DISABLED     # as ações são amostradas aqui, não tocadas
	for n in OSSOS_ROSTO:
		_ossos_rosto.append(esq.find_bone(n))
	_aplicar_pose([["Guarda", 0.0, 1.0]])             # retrato e primeiro quadro já em guarda, com a espada
	# armadura provisória: montada no espaço do corpo e depois presa ao osso mais próximo
	var arm := pivo(corpo, "Armadura_PROVISORIA", Vector3.ZERO)
	_armadura(arm)
	_abas(corpo)
	braco_espada = _anexo("Arma.R")
	espada = pivo(braco_espada, "Espada_PROVISORIA", Vector3.ZERO)   # punho no soquete; lâmina ao longo do osso
	# na guarda a lâmina sai do punho (mão direita, Arma.R) para cima, ao lado do corpo direito, e não à frente do rosto.
	# Vetor no espaço do osso Arma.R, medido na pose Guarda (ver LEIA-ME da Pantera).
	espada.basis = Basis(Quaternion(Vector3.UP, LAMINA_NO_OSSO.normalized()))
	_espada(espada)
	_prender_armadura(arm)
	var anexo_q := _anexo("Quadril")
	var gt := esqueleto.global_transform
	esqueleto.get_parent().remove_child(esqueleto)
	anexo_q.add_child(esqueleto)
	esqueleto.global_transform = gt


## Materiais estilizados, compartilhados por todas as Panteras. Uma cópia por instância fazia o
## Godot acusar "material is null" ao liberar uma partida com duas Panteras (mesma malha do GLB).
static var _mats_estilizados := {}


func _aplicar_estilo_glb(n: Node) -> void:
	# cel shading + contorno nos materiais vindos do Blender, mantendo as cores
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
				nm.normal_enabled = false
				var nome := m.resource_name
				if nome.begins_with("tripo"):
					# peitoral: aço cinza-azulado chapado (sem a textura da Tripo, para manter cores chapadas)
					nm.albedo_texture = null
					nm.albedo_color = ACO_CLARO
				if not nome.begins_with("Olho") and not nome.begins_with("Sobrancelha") and not nome.begins_with("Nariz"):
					nm.next_pass = Estilo.material_contorno(Estilo.Contorno.NORMAL, 0.012 / S)
				_mats_estilizados[m] = nm
				mi.set_surface_override_material(s, nm)
	for c in n.get_children():
		_aplicar_estilo_glb(c)


func _armadura(a: Node3D) -> void:
	var C := Estilo.Contorno.CAIXA
	for lado in [-1.0, 1.0]:
		var x: float = lado
		# ombreiras em camadas
		Estilo.peca(a, Estilo.caixa(0.36, 0.13, 0.36), ACO_CLARO, Vector3(0.42 * x, 1.17, 0.0), Vector3(0, 0, -22 * x), C, 0.02)
		Estilo.peca(a, Estilo.caixa(0.34, 0.12, 0.34), ACO, Vector3(0.49 * x, 1.07, 0.0), Vector3(0, 0, -34 * x), C, 0.02)
		Estilo.peca(a, Estilo.caixa(0.3, 0.11, 0.3), ACO_ESCURO, Vector3(0.54 * x, 0.97, 0.0), Vector3(0, 0, -44 * x), C, 0.02)
		Estilo.peca(a, Estilo.caixa(0.2, 0.05, 0.1), VERMELHO, Vector3(0.43 * x, 1.245, 0.0), Vector3(0, 0, -22 * x), C, 0.012)
		# braçadeiras vermelhas e manoplas
		Estilo.peca(a, Estilo.cilindro(0.1, 0.1, 0.08, 6), VERMELHO, Vector3(0.5 * x, 0.72, 0.0), Vector3(0, 0, 8 * x), Estilo.Contorno.CILINDRO, 0.015)
		Estilo.peca(a, Estilo.cilindro(0.095, 0.105, 0.18, 6), ACO, Vector3(0.505 * x, 0.6, 0.0), Vector3(0, 0, 8 * x), Estilo.Contorno.CILINDRO, 0.015)
		# placas do saiote (laterais)
		Estilo.peca(a, Estilo.caixa(0.17, 0.3, 0.26), ACO, Vector3(0.2 * x, 0.5, 0.0), Vector3(0, 0, 10 * x), C, 0.015)
		Estilo.peca(a, Estilo.esfera(0.018, 5, 3), VERMELHO, Vector3(0.24 * x, 0.52, -0.13))
		# joelheiras e botas
		Estilo.peca(a, Estilo.caixa(0.17, 0.14, 0.12), ACO_CLARO, Vector3(0.12 * x, 0.3, -0.09), Vector3(-10, 0, 0), C, 0.015)
		Estilo.peca(a, Estilo.caixa(0.17, 0.16, 0.25), ACO, Vector3(0.12 * x, 0.08, -0.03), Vector3.ZERO, C, 0.015)
	# cinto
	Estilo.peca(a, Estilo.caixa(0.44, 0.09, 0.34), COURO, Vector3(0, 0.66, -0.01), Vector3.ZERO, C, 0.012)
	Estilo.peca(a, Estilo.caixa(0.1, 0.07, 0.02), Color("8a6a40"), Vector3(0, 0.66, -0.185))
	# placa das costas (vista traseira é a principal no jogo)
	Estilo.peca(a, Estilo.caixa(0.36, 0.42, 0.06), ACO, Vector3(0, 0.98, 0.15), Vector3(-6, 0, 0), C, 0.015)
	Estilo.peca(a, Estilo.caixa(0.04, 0.36, 0.03), ACO_ESCURO, Vector3(0, 1.0, 0.185), Vector3(-6, 0, 0))
	for i in 2:
		Estilo.peca(a, Estilo.caixa(0.16, 0.035, 0.02), COURO, Vector3(0, 0.9 - i * 0.08, 0.19))
		for xx in [-0.05, 0.05]:
			Estilo.peca(a, Estilo.esfera(0.014, 5, 3), VERMELHO, Vector3(xx, 0.9 - i * 0.08, 0.2))


# ---------------------------------------------------------------- abas com ossos

func _abas(pai: Node3D) -> void:
	esqueleto = Skeleton3D.new()
	esqueleto.name = "EsqueletoAbas"
	esqueleto.position = Vector3(0, 0.64, 0)   # quadril
	pai.add_child(esqueleto)
	var raiz := esqueleto.add_bone("Quadril")
	esqueleto.set_bone_rest(raiz, Transform3D.IDENTITY)
	var seg := 0.16
	for cadeia in [["AbaFrente", -0.175], ["AbaTras", 0.17]]:
		var nome: String = cadeia[0]
		var z: float = cadeia[1]
		var ant := raiz
		var ids: Array[int] = []
		for k in 3:
			var b := esqueleto.add_bone("%s_%d" % [nome, k + 1])
			esqueleto.set_bone_parent(b, ant)
			var off := Vector3(0, 0, z) if k == 0 else Vector3(0, -seg, 0)
			esqueleto.set_bone_rest(b, Transform3D(Basis.IDENTITY, off))
			ids.append(b)
			ant = b
		_ossos[nome] = ids
	esqueleto.reset_bone_poses()
	for cadeia in [["AbaFrente", -0.175, 0.24], ["AbaTras", 0.17, 0.3]]:
		var mi := MeshInstance3D.new()
		mi.name = cadeia[0]
		mi.mesh = _malha_aba(cadeia[1], cadeia[2], seg, _ossos[cadeia[0]])
		var m := Estilo.material(VERMELHO).duplicate() as StandardMaterial3D
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.next_pass = null
		mi.material_override = m
		esqueleto.add_child(mi)
		mi.skeleton = NodePath("..")
		mi.skin = esqueleto.create_skin_from_rest_transforms()


## Placa fina dividida em 3 segmentos, com pesos nos ossos da cadeia (malha independente).
func _malha_aba(z: float, largura: float, seg: float, ossos: Array) -> ArrayMesh:
	var esp := 0.03
	var linhas := 4
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var bo := PackedInt32Array()
	var pe := PackedFloat32Array()
	var sinal := -1.0 if z < 0.0 else 1.0
	var func_peso := func(r: int) -> Array:
		match r:
			0: return [[ossos[0], 1.0]]
			1: return [[ossos[0], 0.5], [ossos[1], 0.5]]
			2: return [[ossos[1], 0.5], [ossos[2], 0.5]]
		return [[ossos[2], 1.0]]
	var add := func(p: Vector3, nn: Vector3, r: int) -> void:
		v.append(p)
		n.append(nn)
		var w: Array = func_peso.call(r)
		for k in 4:
			if k < w.size():
				bo.append(w[k][0]); pe.append(w[k][1])
			else:
				bo.append(0); pe.append(0.0)
	for r in linhas - 1:
		var y0 := -seg * r
		var y1 := -seg * (r + 1)
		var w0 := largura * (1.0 - 0.06 * r)
		var w1 := largura * (1.0 - 0.06 * (r + 1))
		for face in [-1.0, 1.0]:
			var zz: float = z + face * esp * 0.5
			var nn := Vector3(0, 0, face)
			var a := Vector3(-w0 * 0.5, y0, zz); var b := Vector3(w0 * 0.5, y0, zz)
			var c := Vector3(w1 * 0.5, y1, zz); var d := Vector3(-w1 * 0.5, y1, zz)
			if face * sinal > 0.0:
				for t in [[a, r], [b, r], [c, r + 1], [a, r], [c, r + 1], [d, r + 1]]:
					add.call(t[0], nn, t[1])
			else:
				for t in [[a, r], [c, r + 1], [b, r], [a, r], [d, r + 1], [c, r + 1]]:
					add.call(t[0], nn, t[1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_BONES] = bo
	arr[Mesh.ARRAY_WEIGHTS] = pe
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am


# ---------------------------------------------------------------- espada folha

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
	b.name = "Anexo_" + osso.replace(".", "_")
	b.bone_name = osso
	esq.add_child(b)
	_anexos[osso] = b
	return b


## Cada peça da armadura vai para o osso mais próximo do seu centro (pés: osso do pé).
func _prender_armadura(arm: Node3D) -> void:
	var candidatos := ["Peito", "Coluna2", "Quadril", "Clavicula.L", "Clavicula.R", "BracoTorcao.L", "BracoTorcao.R",
		"AntebracoTorcao.L", "AntebracoTorcao.R", "Coxa.L", "Coxa.R", "Canela.L", "Canela.R", "Pe.L", "Pe.R"]
	var seg := {}
	for n in candidatos:
		var i := esq.find_bone(n)
		var r := esq.get_bone_global_rest(i)
		var filho := -1
		for c in esq.get_bone_children(i):
			filho = c
			break
		var a: Vector3 = esq.global_transform * r.origin
		var b: Vector3 = esq.global_transform * (esq.get_bone_global_rest(filho).origin if filho >= 0 else r.origin + r.basis.y * 0.05)
		seg[n] = [a, b]
	for peca in arm.get_children():
		var p3 := peca as Node3D
		var c: Vector3 = p3.global_position
		var melhor := ""
		var dmin := 1e9
		for n in seg:
			var a: Vector3 = seg[n][0]
			var b: Vector3 = seg[n][1]
			var d := Geometry3D.get_closest_point_to_segment(c, a, b).distance_to(c)
			if d < dmin:
				dmin = d
				melhor = n
		if c.y < 0.2:
			melhor = "Pe.L" if p3.global_position.x < global_position.x else "Pe.R"
		var gt := p3.global_transform
		arm.remove_child(p3)
		_anexo(melhor).add_child(p3)
		p3.global_transform = gt


func _preparar_anim(a: Animation, nome: String) -> void:
	_anims[nome] = a
	var lista := []
	for t in a.get_track_count():
		var osso := esq.find_bone(str(a.track_get_path(t).get_concatenated_subnames()))
		if osso < 0 or esq.get_bone_name(osso) == "Raiz":
			continue          # sem root motion: o jogo move o lutador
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


func _aplicar_pose(camadas: Array, rosto := []) -> void:
	var p := _amostrar(camadas)
	if not rosto.is_empty():
		var r := _amostrar(rosto)
		for o in _ossos_rosto:
			if r.has(o):
				p[o] = r[o]
	for o in p:
		esq.set_bone_pose_position(o, p[o][0])
		esq.set_bone_pose_rotation(o, p[o][1])
		esq.set_bone_pose_scale(o, p[o][2])


func _dur(nome: String) -> float:
	return (_anims[nome] as Animation).length


# ---------------------------------------------------------------- animação pelo esqueleto

func animar(dt: float) -> void:
	var l := lutador
	var t := l.acao_t
	var mov := clampf(l.velocidade_vis, 0.0, 1.0)
	var g := 0.0
	# locomoção: guarda parada ↔ corrida em guarda (fase contínua)
	var loco := [["Guarda", fmod(tempo, _dur("Guarda")), 1.0 - mov],
		["Corrida_Guarda", fmod(tempo * 1.1, _dur("Corrida_Guarda")), mov]]
	var golpe := []          # [nome, tempo]
	var expr := "Expr_Neutra"
	match l.acao:
		"espada":
			golpe = ["Golpe_Espada", t]
			expr = "Expr_Combate"
		"cabo":
			golpe = ["Golpe_Cabo", t]
			expr = "Expr_Combate"
		"investida":
			expr = "Expr_Combate"
			if l.fase == "recuperando":
				var k := prog(t - float(l.dados.get("t0", 0.0)), 0.0, l.kit.h1.recuperacao)
				golpe = ["Investida_Recupera", k * _dur("Investida_Recupera")]
			else:
				golpe = ["Investida_Pose", 0.0]
		"esquiva":
			var dd: Vector3 = l.dados.get("dir", l.direita())
			golpe = ["Esquiva_Direita" if dd.dot(l.direita()) >= 0.0 else "Esquiva_Esquerda", t]
		"ultimate":
			var h := l.kit.h4
			if l.fase == "preparo":
				g = prog(t, 0.0, h.preparo)
				golpe = ["Ultimate_Carga", g * _dur("Ultimate_Carga")]
				expr = "Expr_Esforco"
			else:
				var tt := t - float(l.dados.get("t0", 0.0))
				golpe = ["Ultimate_Golpe", tt]
				g = 1.0 - prog(tt, 0.0, 0.15)
				expr = "Expr_Combate"
	if l.atordoado_t > 0.0:
		golpe = ["Atordoado", fmod(tempo, _dur("Atordoado"))]
		expr = "Expr_Impacto"
	if l.morto:
		_t_morte += dt
		golpe = ["Morte", _t_morte]
		expr = "Expr_Impacto"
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
		camadas.append(["Dano", (1.0 - k) * _dur("Dano"), k * 1.5])
		expr = "Expr_Impacto"
	# rosto: expressão + piscar de vez em quando
	var rosto := [[expr, 0.0, 1.0]]
	_piscar_em -= dt
	if _piscar_em < 0.2 and expr != "Expr_Impacto":
		rosto = [["Piscar", (0.2 - maxf(_piscar_em, 0.0)) / 0.2 * _dur("Piscar"), 1.0]]
	if _piscar_em < 0.0:
		_piscar_em = randf_range(2.5, 5.0)
	_aplicar_pose(camadas, rosto)
	(brilho.material_override as StandardMaterial3D).albedo_color.a = 0.55 * g * (0.8 + 0.2 * sin(tempo * 30.0))
	# abas: balançam com o movimento (cadeia de ossos)
	var balanco := -mov * 0.5 + sin(tempo * 7.0) * 0.08 * (0.3 + mov)
	for nome in _ossos:
		var ids: Array = _ossos[nome]
		var f := 0.7 if nome == "AbaFrente" else 1.0
		for k in ids.size():
			var ang := balanco * f * (0.6 + 0.4 * k)
			esqueleto.set_bone_pose_rotation(ids[k], Quaternion(Vector3.RIGHT, ang * 0.6))
