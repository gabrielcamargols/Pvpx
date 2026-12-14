extends SceneTree
## Repassa os 7 clipes do Tanuki antigo (rig "Rig_Tanuki", personagens/tanuki/Tanuki.glb) para o rig Meshy novo
## (personagens/tanuki/Tanuki_novo.glb, ossos "Bone_###") e grava personagens/tanuki/tanuki_novo_anims.res.
##   godot --headless --path . --script res://tools/montar_anims_tanuki_novo.gd
## Tronco, cabeça e pernas copiam a rotação global (delta em relação ao repouso); os braços copiam a DIREÇÃO de cada
## segmento (os repousos dos dois rigs são muito diferentes); a bacia copia o deslocamento. Tudo no espaço do jogo
## (o modelo novo é virado 180° em Y: o GLB olha para +Z).

const CLIPES := ["Bomba_Fumaca", "Bomba_Invisivel_Colocar", "Corrida", "Dash_Curto", "Guarda", "Tiro_Basico", "Tiro_Ricochete"]
const ESCALA_RIG_ANTIGO := 0.694614
const ESCALA_NOVO := 0.695
const FPS := 30.0
const CAMINHO := "SmartRigArmature/Skeleton3D:"
# osso novo → osso antigo (delta global). O número é o quanto o osso segue de Peito (0 = Bacia, 1 = Peito).
const TRONCO := {"Bone_000": ["Bacia", 0.0], "Bone_003": ["Bacia", 0.0], "Bone_002": ["Peito", 0.0], "Bone_001": ["Peito", 0.0]}
const CABECA := ["Bone_021", "Bone_020"]
const PERNAS := {
	"Bone_007": "DCoxa", "Bone_006": "DCanela", "Bone_005": "DPe", "Bone_004": "DPe",
	"Bone_011": "ECoxa", "Bone_010": "ECanela", "Bone_009": "EPe", "Bone_008": "EPe",
}
# braços: [clavícula, braço, antebraço, mão] novos; [ombro, cotovelo, pulso] antigos
const BRACOS := [
	[["Bone_015", "Bone_014", "Bone_013", "Bone_012"], ["DBraco", "DAntebraco", "DMao"]],
	[["Bone_019", "Bone_018", "Bone_017", "Bone_016"], ["EBraco", "EAntebraco", "EMao"]],
]

var o: Node
var oe: Skeleton3D
var ne: Skeleton3D
var rq := Quaternion(Vector3.UP, PI)
var rest_o := {}      # nome → Transform3D (espaço do esqueleto, repouso)
var rest_n := {}      # índice → Transform3D (modelo)


func _initialize() -> void:
	o = load("res://personagens/tanuki/Tanuki.glb").instantiate()
	root.add_child(o)
	oe = o.find_children("*", "Skeleton3D", true, false)[0]
	var n: Node = load("res://personagens/tanuki/Tanuki_novo.glb").instantiate()
	root.add_child(n)
	ne = n.find_children("*", "Skeleton3D", true, false)[0]
	var ap: AnimationPlayer = o.find_children("*", "AnimationPlayer", true, false)[0]
	for b in oe.get_bone_count():
		rest_o[oe.get_bone_name(b)] = _fk(oe, b, true)
	for b in ne.get_bone_count():
		rest_n[b] = _fk(ne, b, true)
	var lib := AnimationLibrary.new()
	for nome in CLIPES:
		lib.add_animation(nome, _clipe(ap.get_animation(nome)))
		print("clipe ", nome)
	ResourceSaver.save(lib, "res://personagens/tanuki/tanuki_novo_anims.res")
	print("OK")
	quit()


func _fk(e: Skeleton3D, b: int, repouso := false) -> Transform3D:
	var t := e.get_bone_rest(b) if repouso else e.get_bone_pose(b)
	var p := e.get_bone_parent(b)
	while p >= 0:
		t = (e.get_bone_rest(p) if repouso else e.get_bone_pose(p)) * t
		p = e.get_bone_parent(p)
	return t


func _posar_antigo(a: Animation, t: float) -> void:
	for i in a.get_track_count():
		var b := oe.find_bone(str(a.track_get_path(i).get_concatenated_subnames()))
		if b < 0:
			continue
		match a.track_get_type(i):
			Animation.TYPE_POSITION_3D: oe.set_bone_pose_position(b, a.position_track_interpolate(i, t))
			Animation.TYPE_ROTATION_3D: oe.set_bone_pose_rotation(b, a.rotation_track_interpolate(i, t))
			Animation.TYPE_SCALE_3D: oe.set_bone_pose_scale(b, a.scale_track_interpolate(i, t))


func _clipe(a: Animation) -> Animation:
	var novo := Animation.new()
	novo.length = a.length
	novo.loop_mode = a.loop_mode
	var trilha_rot := {}
	for b in ne.get_bone_count():
		var i := novo.add_track(Animation.TYPE_ROTATION_3D)
		novo.track_set_path(i, NodePath(CAMINHO + ne.get_bone_name(b)))
		trilha_rot[b] = i
	var i_pos := novo.add_track(Animation.TYPE_POSITION_3D)
	var b0 := ne.find_bone("Bone_000")
	novo.track_set_path(i_pos, NodePath(CAMINHO + "Bone_000"))
	var quadros := int(round(a.length * FPS))
	var bacia_repouso: Vector3 = (rest_o["Bacia"] as Transform3D).origin * ESCALA_RIG_ANTIGO
	for k in range(quadros + 1):
		var t := minf(k / FPS, a.length)
		_posar_antigo(a, t)
		var anim := {}
		for b in oe.get_bone_count():
			anim[oe.get_bone_name(b)] = _fk(oe, b)
		var gd := _globais(anim)
		for b in ne.get_bone_count():
			var p := ne.get_bone_parent(b)
			var q: Quaternion = (rq.inverse() * gd[b]) if p < 0 else (gd[p].inverse() * gd[b])
			novo.rotation_track_insert_key(trilha_rot[b], t, q.normalized())
		var desloc: Vector3 = ((anim["Bacia"] as Transform3D).origin * ESCALA_RIG_ANTIGO - bacia_repouso)
		var pos: Vector3 = ne.get_bone_rest(b0).origin + rq.inverse() * desloc / ESCALA_NOVO
		novo.position_track_insert_key(i_pos, t, pos)
	return novo


## Rotação global desejada (espaço do jogo) de cada osso do esqueleto novo.
func _globais(anim: Dictionary) -> Dictionary:
	var gd := {}
	var delta := {}
	for nome in anim:
		delta[nome] = (anim[nome] as Transform3D).basis.get_rotation_quaternion() * (rest_o[nome] as Transform3D).basis.get_rotation_quaternion().inverse()
	for b in ne.get_bone_count():
		gd[b] = null
	var por_nome := {}
	for b in ne.get_bone_count():
		por_nome[ne.get_bone_name(b)] = b
	# tronco: delta global da bacia→peito
	for nome in TRONCO:
		var peso := {"Bone_000": 0.0, "Bone_003": 0.33, "Bone_002": 0.66, "Bone_001": 1.0}[nome] as float
		var d: Quaternion = (delta["Bacia"] as Quaternion).slerp(delta["Peito"], peso)
		gd[por_nome[nome]] = d * _rep(por_nome[nome])
	for nome in CABECA:
		gd[por_nome[nome]] = (delta["Cabeca"] as Quaternion) * _rep(por_nome[nome])
	for nome in PERNAS:
		gd[por_nome[nome]] = (delta[PERNAS[nome]] as Quaternion) * _rep(por_nome[nome])
	for par in BRACOS:
		var nn: Array = par[0]
		var oo: Array = par[1]
		var ib: int = por_nome[nn[0]]
		var peito: int = por_nome["Bone_001"]
		gd[ib] = _seguir(gd, ib, peito)
		var ombro: Vector3 = (anim[oo[0]] as Transform3D).origin
		var cotov: Vector3 = (anim[oo[1]] as Transform3D).origin
		var pulso: Vector3 = (anim[oo[2]] as Transform3D).origin
		gd[por_nome[nn[1]]] = _apontar(por_nome[nn[1]], por_nome[nn[2]], (cotov - ombro).normalized())
		gd[por_nome[nn[2]]] = _apontar(por_nome[nn[2]], por_nome[nn[3]], (pulso - cotov).normalized())
		# punho: mudança da rotação relativa mão/antebraço do rig antigo, aplicada ao novo
		var q_ante_a: Quaternion = (anim[oo[1]] as Transform3D).basis.get_rotation_quaternion()
		var q_mao_a: Quaternion = (anim[oo[2]] as Transform3D).basis.get_rotation_quaternion()
		var q_ante_r: Quaternion = (rest_o[oo[1]] as Transform3D).basis.get_rotation_quaternion()
		var q_mao_r: Quaternion = (rest_o[oo[2]] as Transform3D).basis.get_rotation_quaternion()
		var mudanca := (q_ante_r.inverse() * q_mao_r).inverse() * (q_ante_a.inverse() * q_mao_a)
		var ia: int = por_nome[nn[2]]
		var ih: int = por_nome[nn[3]]
		var rel_novo := _rep(ia).inverse() * _rep(ih)
		gd[ih] = (gd[ia] as Quaternion) * rel_novo * mudanca
	# o resto (dedos, ...) acompanha o pai
	for b in ne.get_bone_count():
		_resolver(gd, b)
	return gd


func _resolver(gd: Dictionary, b: int) -> Quaternion:
	if gd[b] != null:
		return gd[b]
	var p := ne.get_bone_parent(b)
	if p < 0:
		gd[b] = _rep(b)
	else:
		gd[b] = _resolver(gd, p) * _rep(p).inverse() * _rep(b)
	return gd[b]


func _rot_modelo(b: int) -> Quaternion:
	return (rest_n[b] as Transform3D).basis.get_rotation_quaternion()


## Repouso do osso novo no espaço do jogo (rotação).
func _rep(b: int) -> Quaternion:
	return rq * _rot_modelo(b)


func _seguir(gd: Dictionary, b: int, pai: int) -> Quaternion:
	return (_resolver(gd, pai)) * _rep(pai).inverse() * _rep(b)


## Gira o repouso do osso `b` para que seu eixo (até `filho`) aponte na direção `alvo` (espaço do jogo).
func _apontar(b: int, filho: int, alvo: Vector3) -> Quaternion:
	var dir_rep: Vector3 = (rq * (rest_n[filho] as Transform3D).origin - rq * (rest_n[b] as Transform3D).origin).normalized()
	return Quaternion(dir_rep, alvo) * _rep(b)
