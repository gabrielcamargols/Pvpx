extends Node
## Diagnóstico da locomoção do Saru: ângulos de joelho e cotovelo nos OSSOS e na MALHA deformada (skinning
## calculado na CPU com os mesmos pesos e binds do jogo), parado, andando, correndo, de lado e de ré.
##   godot --headless --path . --audio-driver Dummy res://testes/saru_diagnostico.tscn
## Saída: por trecho, faixa (mín–máx) de cada ângulo. "malha" usa os centróides dos vértices dominados pela coxa,
## canela e pé (ou braço, antebraço e mão), então mostra se a pele dobra junto com o osso.
var p: Partida
var s: Lutador
var esq: Skeleton3D
var mi: MeshInstance3D
var V: PackedVector3Array
var B: PackedInt32Array
var W: PackedFloat32Array
var por := 4
var mapa: Array[int] = []
var grupos := {}


func _ready() -> void:
	_rodar.call_deferred()


func _rodar() -> void:
	p = Partida.new()
	add_child(p)
	p.iniciar({"modo": "teste", "kits": ["saru", "pantera"], "bots": [false, false]})
	await get_tree().physics_frame
	s = p.lutadores[0]
	p.lutadores[1].global_position = Vector3(-4, 0.05, 6)
	s.global_position = Vector3(0, 0.05, 0)
	esq = s.visual.find_children("*", "Skeleton3D", true, false)[0]
	mi = s.visual.find_children("*", "MeshInstance3D", true, false).filter(func(m): return m.skin != null)[0]
	var arr := mi.mesh.surface_get_arrays(0)
	V = arr[Mesh.ARRAY_VERTEX]
	B = arr[Mesh.ARRAY_BONES]
	W = arr[Mesh.ARRAY_WEIGHTS]
	por = B.size() / V.size()
	for b in mi.skin.get_bind_count():
		mapa.append(esq.find_bone(mi.skin.get_bind_name(b)))
	# vértices por osso dominante
	for v in V.size():
		var dom := 0
		var wd := -1.0
		for k in por:
			if W[v * por + k] > wd:
				wd = W[v * por + k]
				dom = mapa[B[v * por + k]]
		var n := esq.get_bone_name(dom).trim_prefix("mixamorig_")
		if not grupos.has(n):
			grupos[n] = PackedInt32Array()
		grupos[n].append(v)
	var trechos := [["parado", Vector2.ZERO], ["andando (40%)", Vector2(0, 0.4)], ["correndo", Vector2(0, 1)],
		["de lado", Vector2(1, 0)], ["de ré", Vector2(0, -1)], ["parando", Vector2.ZERO]]
	for t in trechos:
		s.global_position = Vector3(0, 0.05, 6)
		s.entrada.mover = t[1]
		var r := {}
		var pe_ant := Vector3.INF
		var desl := []
		for q in 75:
			await get_tree().physics_frame
			if q < 25:
				continue
			await get_tree().process_frame
			_medir(r)
			var pe := esq.global_transform * _osso("LeftFoot")
			_faixa(r, "pe_y", pe.y)
			# apoio pela fase da passada (meio do apoio, longe do toque e da saída)
			var vis = s.visual
			var beta: float = lerpf(0.6, 0.36, vis._corrida)
			var u: float = vis._fase_m / beta
			if pe_ant != Vector3.INF and u > 0.15 and u < 0.85 and vis._mov_k > 0.9:
				desl.append(Vector2(pe.x - pe_ant.x, pe.z - pe_ant.z).length() / get_process_delta_time())
			pe_ant = pe
		var linha := "%-14s vel %.2f |" % [t[0], s.velocidade_vis]
		for k in ["joelhoE_osso", "joelhoE_malha", "joelhoD_osso", "cotoveloE_osso", "cotoveloE_malha", "cotoveloD_osso", "quadril_x", "quadril_y"]:
			linha += " %s %3.0f–%3.0f" % [k, r[k][0], r[k][1]]
		var md := 0.0
		for x in desl: md += x
		linha += " | pé no chão desliza %.2f m/s, altura do pé %.2f–%.2f m" % [md / maxf(1, desl.size()), r["pe_y"][0], r["pe_y"][1]]
		print(linha)
	get_tree().quit()


func _ang(a: Vector3, b: Vector3, c: Vector3) -> float:
	return rad_to_deg((a - b).angle_to(c - b))


func _faixa(r: Dictionary, k: String, v: float) -> void:
	var f: Array = r.get(k, [999.0, -999.0])
	r[k] = [minf(f[0], v), maxf(f[1], v)]


func _osso(n: String) -> Vector3:
	return esq.get_bone_global_pose(esq.find_bone("mixamorig_" + n)).origin


func _centro_malha(n: String) -> Vector3:
	var M := []
	for b in mi.skin.get_bind_count():
		M.append(esq.get_bone_global_pose(mapa[b]) * mi.skin.get_bind_pose(b))
	var soma := Vector3.ZERO
	var idx: PackedInt32Array = grupos.get(n, PackedInt32Array())
	for v in idx:
		var pp := Vector3.ZERO
		for k in por:
			var w := W[v * por + k]
			if w > 0.0:
				pp += w * ((M[B[v * por + k]] as Transform3D) * V[v])
		soma += pp
	return soma / maxf(1.0, idx.size())


func _medir(r: Dictionary) -> void:
	_faixa(r, "joelhoE_osso", _ang(_osso("LeftUpLeg"), _osso("LeftLeg"), _osso("LeftFoot")))
	_faixa(r, "joelhoD_osso", _ang(_osso("RightUpLeg"), _osso("RightLeg"), _osso("RightFoot")))
	_faixa(r, "cotoveloE_osso", _ang(_osso("LeftArm"), _osso("LeftForeArm"), _osso("LeftHand")))
	_faixa(r, "cotoveloD_osso", _ang(_osso("RightArm"), _osso("RightForeArm"), _osso("RightHand")))
	_faixa(r, "joelhoE_malha", _ang(_centro_malha("LeftUpLeg"), _osso("LeftLeg"), _centro_malha("LeftLeg")))
	_faixa(r, "cotoveloE_malha", _ang(_centro_malha("LeftArm"), _osso("LeftForeArm"), _centro_malha("LeftForeArm")))
	var hb := esq.get_bone_global_pose(esq.find_bone("mixamorig_Hips"))
	_faixa(r, "quadril_x", rad_to_deg(hb.basis.get_euler().x))
	_faixa(r, "quadril_y", rad_to_deg(hb.basis.get_euler().y))
