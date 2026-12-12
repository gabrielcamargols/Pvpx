extends VisualBase

var animador: AnimationPlayer
var ossos: Skeleton3D
var clipe := ""
var anexo: Node3D
var item_id := ""
var origens:Dictionary={}
const ASSET := "res://personagens/tanuki/Tanuki.glb"

func _ready() -> void:
	origens=JSON.parse_string(FileAccess.get_file_as_string("res://personagens/tanuki/solturas.json"))
	if not ResourceLoader.exists(ASSET):return
	var modelo: Node3D=load(ASSET).instantiate()
	add_child(modelo)
	estilizar(modelo)
	animador=modelo.find_children("*","AnimationPlayer",true,false)[0]
	ossos=modelo.find_children("*","Skeleton3D",true,false)[0]
	for nome in ["Corrida","Guarda"]:animador.get_animation(nome).loop_mode=Animation.LOOP_LINEAR
	animador.play("Guarda")

var molas: MolasTanuki
var _fase_ant := ""
static var _som_mola: AudioStreamWAV

func animar(dt: float) -> void:
	if not animador:return
	if molas == null and ossos:
		molas = MolasTanuki.new()
		molas.lutador = lutador
		ossos.add_child(molas)
	var alvo:=lutador.acao
	var locomocao:=alvo==""
	if locomocao:alvo="Corrida" if lutador.velocidade_vis>.05 else "Guarda"
	# Botas com Mola usa o clipe do dash (o mesmo esqueleto); a pose de rebote vem do MolasTanuki
	var clipe_alvo := "Dash_Curto" if alvo == "Botas_Mola" else alvo
	if alvo=="Botas_Mola":
		_evento_botas()
	if clipe_alvo!=clipe and animador.has_animation(clipe_alvo):
		clipe=clipe_alvo
		animador.play(clipe,.055)
		if not lutador.autoridade and not locomocao:
			animador.seek(lutador.acao_t, true)
	if alvo=="Botas_Mola":
		animador.seek(minf(lutador.acao_t, animador.get_animation("Dash_Curto").length), true)
	if locomocao:
		var velocidade := lutador.get_real_velocity().slide(Vector3.UP).length() if lutador.autoridade else lutador.velocidade_vis * lutador.kit.velocidade
		animador.speed_scale=clampf(velocidade/.83355,.1,3.6) if alvo=="Corrida" else 1.
	else:
		animador.speed_scale=1.
	if alvo=="Bomba_Invisivel_Colocar":
		animador.seek(lutador.acao_t,true)
	var id:=alvo if alvo in ["Bomba_Fumaca","Bomba_Invisivel_Colocar"] and not lutador.dados.get("soltou",false) else ""
	if id=="Bomba_Invisivel_Colocar" and lutador.acao_t < 2./30.: id=""
	if id!=item_id:
		if is_instance_valid(anexo):
			anexo.hide()
			anexo.queue_free()
		item_id=id
		var arquivo:="res://personagens/tanuki/"+("Bomba.glb" if id=="Bomba_Invisivel_Colocar" else "Capsula.glb")
		if id!="" and ResourceLoader.exists(arquivo):
			anexo=load(arquivo).instantiate()
			add_child(anexo)
			estilizar(anexo)
			if id=="Bomba_Invisivel_Colocar":anexo.scale=Vector3.ONE*.70
	if id!="" and is_instance_valid(anexo):
		anexo.global_position=encaixe(id)

## Faísca e som de mola quando a fase vira "ricochete" (a fase é sincronizada na rede).
func _evento_botas() -> void:
	var f := lutador.fase
	if f == "ricochete" and _fase_ant != "ricochete":
		var ponto: Vector3 = lutador.dados.get("contato", lutador.global_position + Vector3.UP * .5)
		_faisca(ponto)
		_som()
	_fase_ant = f


func _faisca(ponto: Vector3) -> void:
	var local := to_local(ponto)
	for k in 6:
		var s := MeshInstance3D.new()
		var esfera := SphereMesh.new()
		esfera.radius = .025
		esfera.height = .05
		esfera.radial_segments = 6
		esfera.rings = 3
		s.mesh = esfera
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(1.0, 0.85, 0.3)
		s.material_override = m
		s.position = local
		add_child(s)
		var dir := Vector3(randf_range(-1.0, 1.0), randf_range(0.2, 1.0), randf_range(-1.0, 1.0)).normalized() * randf_range(.35, .6)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(s, "position", local + dir, .18)
		tw.tween_property(s, "scale", Vector3.ZERO, .18)
		tw.chain().tween_callback(s.queue_free)


func _som() -> void:
	if _som_mola == null:
		_som_mola = _gerar_som()
	var p := AudioStreamPlayer3D.new()
	p.stream = _som_mola
	p.max_distance = 30.0
	p.position = Vector3.UP * .4
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)


## Mola sintetizada: chirp que desce em ~0,3 s (o projeto não traz arquivos de áudio).
static func _gerar_som() -> AudioStreamWAV:
	var taxa := 22050
	var n := int(taxa * .32)
	var bytes := PackedByteArray()
	var fase := 0.0
	for i in n:
		var t := float(i) / taxa
		var f := 200.0 + 520.0 * exp(-t * 14.0)
		fase += TAU * f / taxa
		var amp := exp(-t * 9.0)
		var v := int(clampf(sin(fase) * amp * .6, -1.0, 1.0) * 32000.0)
		bytes.append(v & 0xFF)
		bytes.append((v >> 8) & 0xFF)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = taxa
	w.stereo = false
	w.data = bytes
	return w


func ponto_soltura(id:String) -> Vector3:
	var p:Array=origens[id]
	return to_global(Vector3(float(p[0]),float(p[1]),float(p[2])))

func encaixe(id: String) -> Vector3:
	if ossos:
		var nome:="Base_Bomba" if id=="Bomba_Invisivel_Colocar" else "Palma_E"
		var osso:=ossos.get_bone_global_pose(ossos.find_bone(nome))
		return ossos.to_global(osso.origin)
	return lutador.global_position+Vector3.UP*.90+lutador.frente()*.30



## Mesmo acabamento dos outros lutadores: cel shading chapado (sem brilho) e contorno escuro,
## mantendo as cores do Blender. Materiais compartilhados entre os Tanukis e as bombas.
static var _mats_estilo := {}

static func estilizar(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i)
			if not (m is BaseMaterial3D):
				continue
			if not _mats_estilo.has(m):
				var nm := (m as BaseMaterial3D).duplicate() as BaseMaterial3D
				nm.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
				nm.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
				nm.roughness = 1.0
				nm.metallic = 0.0
				nm.normal_enabled = false
				var nome := m.resource_name
				if not (nome.begins_with("Olhos") or nome.begins_with("Lentes")):
					nm.next_pass = Estilo.material_contorno(Estilo.Contorno.NORMAL, 0.015)
				_mats_estilo[m] = nm
			mi.set_surface_override_material(i, _mats_estilo[m])
	for c in n.get_children():
		estilizar(c)
