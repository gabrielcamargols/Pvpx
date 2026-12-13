extends VisualBase
## Arqueiro (Lebre): modelo Meshy com esqueleto Mixamo (assets/arqueiro/arqueiro.fbx) e animações do
## Pro Longbow Pack (assets/arqueiro/arqueiro_anims.res, montada por tools/montar_anims_arqueiro.gd).
## A animação sai do esqueleto, amostrada pelo tempo de cada habilidade (acao_t), então a soltura da flecha
## cai no instante em que o jogo cria o projétil. Arco, aljava, flecha e adaga (Meshy) vão presos
## aos ossos (mãos e coluna); só a corda do arco é provisória (código).
##
## Mapa habilidade → clipe do pack:
##   Flecha (preparo .60)     Saque 0→1,02 s (puxa da aljava, encaixa e estica) · Solta na soltura
##   Disparo Triplo (.12/.45) Segura + três pulsos de Solta
##   Adaga (.07/.28)          Golpe (soco curto do pack; a adaga vai na mão direita)
##   Esquiva Longa (salto)    Mergulho (rolamento para a frente; o lutador já vira para a direção do salto)
##   Chuva de Flechas (.35)   Saque rápido, tronco inclinado para trás (mira para o alto) · Solta
##   Parado/andando           Guarda / Corrida · Dano, Atordoado, Morte

const S := 0.9    # o FBX tem 1,9 m (com as orelhas); o lutador mede ~1,7 m
const COURO := Color("6b4529")
const OURO := Color("d6a638")
const VERDE := Color("3f7a3a")
const MAO_ARCO := "mixamorig_LeftHand"
const MAO_CORDA := "mixamorig_RightHand"
const ANIMS := ["Guarda", "Corrida", "Saque", "Segura", "Solta", "Golpe", "Mergulho", "Dano", "Atordoado", "Morte"]
## Arco na mão esquerda (medido na pose de mira): o eixo do arco (Y) é o "para cima" do mundo, a flecha sai
## pelos dedos. Todos no espaço do osso da mão.
const ARCO_CIMA := Vector3(-0.592, 0.011, -0.806)
const ARCO_FLECHA := Vector3(0.333, 0.927, -0.171)
const ARCO_PUNHO := Vector3(0.0, 0.07, 0.0)

var corpo: Node3D
var modelo: Node3D
var esq: Skeleton3D
var arco: Node3D
var flecha_mao: Node3D
var adaga: Node3D
var corda_a: MeshInstance3D
var corda_b: MeshInstance3D
var _anexos := {}
var _anims := {}
var _faixas := {}
var _peso_acao := 0.0
var _ultima_acao := []
var _t_atordoado := 0.0
var _t_morte := 0.0
var _ossos_tronco := []
var _inclina := 0.0


func _ready() -> void:
	corpo = pivo(self, "Corpo", Vector3.ZERO)
	modelo = load("res://assets/arqueiro/arqueiro.fbx").instantiate()
	modelo.name = "Modelo_Arqueiro"
	modelo.scale = Vector3.ONE * S
	modelo.rotation_degrees.y = 180.0        # Mixamo olha para +Z; o jogo, para -Z
	corpo.add_child(modelo)
	_aplicar_estilo(modelo)
	esq = modelo.find_children("*", "Skeleton3D", true, false)[0]
	for n in ["mixamorig_Spine", "mixamorig_Spine1", "mixamorig_Spine2"]:
		_ossos_tronco.append(esq.find_bone(n))
	var lib: AnimationLibrary = load("res://assets/arqueiro/arqueiro_anims.res")
	for n in ANIMS:
		_preparar_anim(lib.get_animation(n), n)
	_aplicar_pose([["Guarda", 0.0, 1.0]])
	_montar_arco()
	_montar_flecha_e_adaga()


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


func _anexo(osso: String) -> BoneAttachment3D:
	if _anexos.has(osso):
		return _anexos[osso]
	var b := BoneAttachment3D.new()
	b.name = "Anexo_" + osso
	b.bone_name = osso
	esq.add_child(b)
	_anexos[osso] = b
	return b


## Adereços (Meshy): malhas compactas em metros, cada uma com sua textura. O contorno é dividido pela
## escala para ter a mesma espessura dos outros modelos.
func _mat_adereco(tex: String, escala: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/arqueiro/props/%s.png" % tex)
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.roughness = 1.0
	m.next_pass = Estilo.material_contorno(Estilo.Contorno.NORMAL, 0.012 / escala)
	return m


func _malha_adereco(pai: Node3D, nome: String, escala: float, pos := Vector3.ZERO, rot := Basis.IDENTITY) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nome
	mi.mesh = load("res://assets/arqueiro/props/%s.res" % nome.to_lower())
	mi.material_override = _mat_adereco(nome.to_lower(), escala)
	mi.basis = rot.scaled(Vector3.ONE * escala)
	mi.position = pos
	pai.add_child(mi)
	return mi


## Arco (emerald ranger): na malha, Y é o comprimento e +X é para onde a flecha vai (as pontas curvam para -X,
## do lado do arqueiro). No espaço do arco do jogo a flecha vai para -Z, então a malha gira 90° em Y.
## A malha não traz corda: a corda é provisória (dois fios das pontas até a mão que puxa).
const ESCALA_ARCO_MALHA := 9.4
const PONTA_ARCO := Vector3(0, 0.55, 0.11)    # ponta de cima da malha, no espaço do arco

func _montar_arco() -> void:
	var mao := _anexo(MAO_ARCO)
	arco = pivo(mao, "Arco", ARCO_PUNHO)
	var y := ARCO_CIMA.normalized()
	var z := -(ARCO_FLECHA - y * ARCO_FLECHA.dot(y)).normalized()
	arco.basis = Basis(y.cross(z).normalized(), y, z)
	_malha_adereco(arco, "Arco", ESCALA_ARCO_MALHA, Vector3.ZERO, Basis(Vector3.UP, PI * 0.5))
	var fio := Color(0.95, 0.9, 0.7)
	corda_a = Estilo.peca(arco, Estilo.caixa(0.008, 1.0, 0.008), fio, Vector3.ZERO)
	corda_b = Estilo.peca(arco, Estilo.caixa(0.008, 1.0, 0.008), fio, Vector3.ZERO)
	_corda(Vector3(0, 0, PONTA_ARCO.z))


## Corda em V: das duas pontas até o ponto de encaixe (a mão da corda, quando está puxando).
func _corda(encaixe: Vector3) -> void:
	var topo := PONTA_ARCO
	var base := Vector3(0, -PONTA_ARCO.y, PONTA_ARCO.z)
	for par in [[corda_a, topo], [corda_b, base]]:
		var seg: MeshInstance3D = par[0]
		var ponta: Vector3 = par[1]
		var comp := ponta.distance_to(encaixe)
		seg.position = (ponta + encaixe) * 0.5
		var dir := (ponta - encaixe).normalized()
		var rot := Basis.IDENTITY
		if absf(dir.dot(Vector3.UP)) < 0.999:
			rot = Basis(Quaternion(Vector3.UP, dir))
		seg.basis = rot.scaled(Vector3(1.0, maxf(comp, 0.01), 1.0))


## Medido no esqueleto (pose de guarda): para trás, para cima e para a direita do personagem, no espaço do osso.
const COSTAS_OSSO := Vector3(-0.834, -0.274, -0.478)
const CIMA_OSSO := Vector3(-0.118, 0.937, -0.329)
const DIREITA_OSSO := Vector3(-0.538, 0.218, 0.814)
const ESCALA_ALJAVA := 4.2
const ESCALA_FLECHA := 0.75
const ESCALA_ADAGA := 2.6

func _montar_flecha_e_adaga() -> void:
	# aljava nas costas, inclinada para o ombro direito, presa à coluna
	var coluna := _anexo("mixamorig_Spine2")
	var cima := (CIMA_OSSO + DIREITA_OSSO * 0.3).normalized()
	var costas := COSTAS_OSSO.normalized()
	var z := -(costas - cima * costas.dot(cima)).normalized()
	var alj := pivo(coluna, "Aljava_Pivo", costas * 0.2 - CIMA_OSSO * 0.03)
	alj.basis = Basis(cima.cross(z).normalized(), cima, z)
	_malha_adereco(alj, "Aljava", ESCALA_ALJAVA, Vector3(0, -0.06 * ESCALA_ALJAVA, 0))
	var mao := _anexo(MAO_CORDA)
	# flecha na mão da corda: a haste sai pelos dedos (+Y da mão); a ponta (cristal) fica em +Y da malha
	flecha_mao = pivo(mao, "FlechaMao", Vector3(0.0, 0.08, 0.0))
	_malha_adereco(flecha_mao, "Flecha", ESCALA_FLECHA, Vector3(0, 0.5 * ESCALA_FLECHA, 0))
	flecha_mao.visible = false
	# adaga na mão da corda durante o golpe: a lâmina sai do punho pelo lado do indicador (-Z da mão)
	adaga = pivo(mao, "Adaga", Vector3(0.0, 0.088, 0.008))
	adaga.basis = Basis(Quaternion(Vector3.UP, Vector3(0, 0, -1)))
	_malha_adereco(adaga, "Adaga", ESCALA_ADAGA, Vector3(0, 0.045 * ESCALA_ADAGA, 0))
	adaga.visible = false


# ---------------------------------------------------------------- amostragem do esqueleto

func _preparar_anim(a: Animation, nome: String) -> void:
	_anims[nome] = a
	var lista := []
	for t in a.get_track_count():
		var osso := esq.find_bone(str(a.track_get_path(t).get_concatenated_subnames()))
		if osso < 0:
			continue
		lista.append([osso, a.track_get_type(t), t])
	_faixas[nome] = lista


## Mistura de clipes: [[nome, tempo, peso], ...].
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
		esq.set_bone_pose_position(o, p[o][0])
		esq.set_bone_pose_rotation(o, p[o][1])
		esq.set_bone_pose_scale(o, p[o][2])
	if absf(_inclina) > 0.001:
		# tronco para trás: a mira vai para o alto (Chuva de Flechas)
		for o in _ossos_tronco:
			var q := esq.get_bone_pose_rotation(o)
			esq.set_bone_pose_rotation(o, q * Quaternion(Vector3.RIGHT, -_inclina / _ossos_tronco.size()))


func _dur(nome: String) -> float:
	return (_anims[nome] as Animation).length


# ---------------------------------------------------------------- animação por habilidade

const ARCO_ESTICADO := 1.02       # Saque: instante em que a corda está esticada
const SOLTA_VEL := 2.2            # a soltura toca mais rápida que no clipe

func animar(dt: float) -> void:
	var l := lutador
	var t := l.acao_t
	var mov := clampf(l.velocidade_vis, 0.0, 1.0)
	var golpe := []           # [clipe, tempo]
	var inclina := 0.0
	var mostra_flecha := false
	var mostra_adaga := false
	var puxando := 0.0
	match l.acao:
		"tiro":
			var h := l.kit.basico
			if t < h.preparo:
				golpe = ["Saque", t / h.preparo * ARCO_ESTICADO]
				mostra_flecha = t > 0.2
				puxando = prog(t, 0.25, h.preparo)
			else:
				golpe = ["Solta", (t - h.preparo) * SOLTA_VEL]
		"triplo":
			var h := l.kit.h1
			if t < h.preparo:
				golpe = ["Segura", 0.0]
				mostra_flecha = true
				puxando = 1.0
			else:
				var ph := fposmod(t - h.preparo, 0.09)
				var fim := h.preparo + 0.27
				golpe = ["Solta", ph * 2.6 if t < fim else 0.25 + (t - fim) * SOLTA_VEL]
		"adaga":
			var h := l.kit.h2
			golpe = ["Golpe", lerpf(0.14, 0.62, prog(t, 0.0, h.duracao))]
			if t < h.preparo + 0.01:
				golpe[1] = lerpf(0.14, 0.3, prog(t, 0.0, h.preparo))
			mostra_adaga = true
		"salto":
			var h := l.kit.h3
			var dur_voo := maxf(h.duracao, 0.5)
			golpe = ["Mergulho", prog(t, 0.0, dur_voo) * 1.35]
		"chuva":
			var h := l.kit.h4
			if t < h.preparo:
				golpe = ["Saque", t / h.preparo * ARCO_ESTICADO]
				mostra_flecha = t > 0.1
				puxando = prog(t, 0.1, h.preparo)
				inclina = 0.85 * prog(t, 0.0, h.preparo)
			else:
				golpe = ["Solta", (t - h.preparo) * 1.0]
				inclina = 0.85 * (1.0 - prog(t, h.preparo, h.preparo + 0.5))
	if l.atordoado_t > 0.0:
		_t_atordoado += dt
		golpe = ["Atordoado", _t_atordoado]
		mostra_flecha = false
		mostra_adaga = false
		inclina = 0.0
	else:
		_t_atordoado = 0.0
	if l.morto:
		_t_morte += dt
		golpe = ["Morte", _t_morte]
		mostra_flecha = false
		mostra_adaga = false
		inclina = 0.0
	else:
		_t_morte = 0.0
	_inclina = lerpf(_inclina, inclina, minf(1.0, 14.0 * dt))
	# entra rápido na habilidade e solta suave para a guarda; o clipe segue tocando durante a saída
	if not golpe.is_empty():
		_peso_acao = minf(1.0, _peso_acao + dt / 0.05)
		_ultima_acao = golpe
	else:
		_peso_acao = maxf(0.0, _peso_acao - dt / 0.2)
		if not _ultima_acao.is_empty():
			_ultima_acao[1] += dt
	var loco := [["Guarda", fmod(tempo, _dur("Guarda")), 1.0 - mov],
		["Corrida", fmod(tempo * 1.9, _dur("Corrida")), mov]]
	var camadas := loco.duplicate()
	if _peso_acao > 0.0 and not _ultima_acao.is_empty():
		for c in camadas:
			c[2] *= 1.0 - _peso_acao
		camadas.append([_ultima_acao[0], _ultima_acao[1], _peso_acao])
	if l.hit_t > 0.0 and not l.morto:
		var k := clampf(l.hit_t / 0.15, 0.0, 1.0)
		camadas.append(["Dano", (1.0 - k) * 0.3, k * 1.5])
	_aplicar_pose(camadas)
	flecha_mao.visible = mostra_flecha
	adaga.visible = mostra_adaga
	if puxando > 0.0 and mostra_flecha:
		# a corda vai até a mão que puxa (ponto da flecha no espaço do arco)
		_corda(arco.to_local(flecha_mao.global_position))
	else:
		_corda(Vector3(0, 0, PONTA_ARCO.z))
