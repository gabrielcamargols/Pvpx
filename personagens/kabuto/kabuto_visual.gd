extends VisualBase
## Kabuto (besouro lutador de sumô). Modelo e animações do Blender: assets/kabuto/kabuto.glb
## (original em Modelos/Kabuto/PvPx_Kabutomushi_Animado.glb, sem o rig duplicado e as formas dos ossos).
##
## As cinco ações do GLB são amostradas pelo tempo de cada golpe (acao_t), como na Pantera:
##   Base_Baixa_Sumo ............ guarda (laço)
##   Empurrao_Duas_Palmas ....... Tsuppari (básico) e o empurrão final do Yorikiri e da ultimate
##   Investida_Curta ............ Tachiai e a arrancada da ultimate
##   Agarrao_Frontal ............ Yorikiri e o agarrão da ultimate
##   Recuperacao_Impacto_Lateral  Quitina Firme, reação a dano e atordoado
## O GLB não traz andar, morte nem queda: o andar é um gingado de sumô feito nos ossos das pernas
## por cima da guarda, e a morte tomba o corpo inteiro.

const S := 0.74          # o GLB tem 3,17 m com o chifre; no jogo ≈ 2,35 m
const ANIMS := ["Base_Baixa_Sumo", "Empurrao_Duas_Palmas", "Agarrao_Frontal", "Investida_Curta", "Recuperacao_Impacto_Lateral"]

var corpo: Node3D
var modelo: Node3D
var esq: Skeleton3D
var _anims := {}
var _faixas := {}
var _peso_acao := 0.0
var _ultima_acao := []
var _t_morte := 0.0
var _passo := 0.0
var _ossos := {}

static var _mats := {}


func _ready() -> void:
	corpo = pivo(self, "Corpo", Vector3.ZERO)
	modelo = load("res://assets/kabuto/kabuto.glb").instantiate()
	modelo.name = "Modelo_Blender"
	modelo.scale = Vector3.ONE * S
	corpo.add_child(modelo)
	esq = modelo.find_children("*", "Skeleton3D", true, false)[0]
	_trocar_malha()
	_estilo(modelo)
	var ap: AnimationPlayer = modelo.find_children("*", "AnimationPlayer", true, false)[0]
	for n in ANIMS:
		_preparar(ap.get_animation(n), n)
	ap.stop()
	ap.process_mode = Node.PROCESS_MODE_DISABLED     # as ações são amostradas aqui, não tocadas
	for n in ["Quadril", "Coxa.L", "Coxa.R", "Canela.L", "Canela.R", "Pe.L", "Pe.R", "Coluna"]:
		_ossos[n] = esq.find_bone(n)
	_aplicar([["Base_Baixa_Sumo", 0.0, 1.0]])


## O modelo novo (assets/kabuto/kabuto_novo.res) veio sem rig: foi alinhado ao esqueleto do GLB e herdou os pesos de pele
## da malha antiga (tools/kabuto_pesos.py). As malhas antigas saem; o esqueleto e as animações continuam os do GLB.
func _trocar_malha() -> void:
	var pele: Skin = null
	for mi in modelo.find_children("*", "MeshInstance3D", true, false):
		if pele == null and mi.name == "Corpo e quitina":
			pele = (mi as MeshInstance3D).skin
		mi.get_parent().remove_child(mi)
		mi.queue_free()
	var novo := MeshInstance3D.new()
	novo.name = "Corpo_novo"
	novo.mesh = load("res://assets/kabuto/kabuto_novo.res")
	esq.add_child(novo)
	novo.skin = pele
	novo.skeleton = NodePath("..")


## Cel shading + contorno nos materiais do Blender (cores mantidas). Compartilhados entre instâncias.
func _estilo(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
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
				if not mi.name.begins_with("Olho"):
					nm.next_pass = Estilo.material_contorno(Estilo.Contorno.NORMAL, 0.02 / S)
				_mats[m] = nm
			mi.set_surface_override_material(s, _mats[m])
	for c in n.get_children():
		_estilo(c)


func _preparar(a: Animation, nome: String) -> void:
	_anims[nome] = a
	var lista := []
	for t in a.get_track_count():
		var osso := esq.find_bone(str(a.track_get_path(t).get_concatenated_subnames()))
		if osso < 0 or esq.get_bone_name(osso) == "Raiz":
			continue          # sem root motion: o jogo move o lutador
		lista.append([osso, a.track_get_type(t), t])
	_faixas[nome] = lista


func _dur(nome: String) -> float:
	return (_anims[nome] as Animation).length


## Mistura de ações: [[nome, tempo, peso], ...] → {osso: [pos, rot, escala]}.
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


func _aplicar(camadas: Array) -> Dictionary:
	var p := _amostrar(camadas)
	for o in p:
		esq.set_bone_pose_position(o, p[o][0])
		esq.set_bone_pose_rotation(o, p[o][1])
		esq.set_bone_pose_scale(o, p[o][2])
	return p


## Gira um osso em torno do próprio eixo X (perna para a frente/trás) por cima da pose.
func _girar(osso: String, ang: float, eixo := Vector3.RIGHT) -> void:
	var o: int = _ossos[osso]
	if o < 0:
		return
	esq.set_bone_pose_rotation(o, esq.get_bone_pose_rotation(o) * Quaternion(eixo, ang))


# ---------------------------------------------------------------- animação

func animar(dt: float) -> void:
	var l := lutador
	var t := l.acao_t
	var tf := t - float(l.dados.get("t0", 0.0))
	var mov := clampf(l.velocidade_vis, 0.0, 1.0)
	var golpe := []
	match l.acao:
		"tsuppari":
			golpe = ["Empurrao_Duas_Palmas", t * _dur("Empurrao_Duas_Palmas") / l.kit.basico.duracao]
		"tachiai":
			var h := l.kit.h1
			match l.fase:
				"preparo": golpe = ["Investida_Curta", prog(t, 0.0, h.preparo) * 0.3]
				"avanco": golpe = ["Investida_Curta", 0.3 + prog(tf, 0.0, h.duracao) * 0.32]
				"acertou": golpe = ["Investida_Curta", 0.62 + prog(tf, 0.0, 0.35) * 0.6]
				_: golpe = ["Investida_Curta", 0.62 + prog(tf, 0.0, h.recuperacao) * 0.6]
		"yorikiri":
			var h2 := l.kit.h2
			match l.fase:
				"preparo": golpe = ["Agarrao_Frontal", prog(t, 0.0, h2.preparo) * 0.32]
				"conduzir": golpe = ["Agarrao_Frontal", 0.32 + prog(tf, 0.0, 0.3) * 0.31]
				"fim": golpe = ["Empurrao_Duas_Palmas", 0.42 + prog(tf, 0.0, 0.4) * 0.58]
				_: golpe = ["Agarrao_Frontal", 0.32 + prog(tf, 0.0, h2.recuperacao) * 0.95]
		"quitina":
			golpe = ["Recuperacao_Impacto_Lateral", t * _dur("Recuperacao_Impacto_Lateral") / l.kit.h3.duracao]
		"yokozuna":
			var h4 := l.kit.h4
			match l.fase:
				"preparo": golpe = ["Investida_Curta", prog(t, 0.0, h4.preparo) * 0.3]
				"arrancada": golpe = ["Investida_Curta", 0.45 + prog(tf, 0.0, 0.15) * 0.15]
				"conduzir": golpe = ["Agarrao_Frontal", 0.45 + prog(tf, 0.0, 0.2) * 0.18]
				"fim": golpe = ["Empurrao_Duas_Palmas", 0.42 + prog(tf, 0.0, 0.5) * 0.58]
				_: golpe = ["Investida_Curta", 0.62 + prog(tf, 0.0, h4.recuperacao) * 0.6]
	if l.agarrado_por != null or bool(l.dados.get("agarrado", false)):
		golpe = ["Recuperacao_Impacto_Lateral", 0.28]
	elif l.atordoado_t > 0.0:
		golpe = ["Recuperacao_Impacto_Lateral", 0.22 + 0.08 * sin(tempo * 7.0)]
	if l.morto:
		_t_morte += dt
		golpe = ["Recuperacao_Impacto_Lateral", minf(_t_morte, 0.27)]
	else:
		_t_morte = 0.0
	if not golpe.is_empty():
		_peso_acao = minf(1.0, _peso_acao + dt / 0.06)
		_ultima_acao = golpe
	else:
		_peso_acao = maxf(0.0, _peso_acao - dt / 0.15)
	var camadas := [["Base_Baixa_Sumo", fmod(tempo, _dur("Base_Baixa_Sumo")), 1.0 - _peso_acao]]
	if _peso_acao > 0.0 and not _ultima_acao.is_empty():
		camadas.append([_ultima_acao[0], _ultima_acao[1], _peso_acao])
	if l.hit_t > 0.0 and not l.morto and l.acao != "quitina":
		var k := clampf(l.hit_t / 0.15, 0.0, 1.0)
		camadas.append(["Recuperacao_Impacto_Lateral", (1.0 - k) * 0.27, k * 0.8])
	_aplicar(camadas)
	# gingado de sumô ao andar: passos curtos e pesados, quadril balançando de um lado para o outro
	var anda := mov if l.acao in ["", "tsuppari"] or l.fase in ["conduzir", "arrancada"] else 0.0
	if l.morto or l.agarrado_por != null:
		anda = 0.0
	_passo += dt * lerpf(4.0, 8.5, anda)
	var sp := sin(_passo)
	if anda > 0.02:
		_girar("Coxa.L", -sp * 0.55 * anda)
		_girar("Coxa.R", sp * 0.55 * anda)
		_girar("Canela.L", maxf(0.0, sp) * 0.7 * anda)
		_girar("Canela.R", maxf(0.0, -sp) * 0.7 * anda)
		_girar("Quadril", sp * 0.12 * anda, Vector3.UP)
	corpo.position.y = absf(sp) * 0.06 * anda
	var balanco := sp * 0.07 * anda
	if l.atordoado_t > 0.0 and not l.morto:
		balanco += sin(tempo * 5.0) * 0.08
	# morte: tomba de costas sobre a carapaça
	var queda := prog(_t_morte, 0.15, 0.75)
	corpo.rotation = Vector3(deg_to_rad(80.0) * queda * queda, 0.0, balanco)
	corpo.position.y -= 0.25 * queda
