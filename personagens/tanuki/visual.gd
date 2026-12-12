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
	animador=modelo.find_children("*","AnimationPlayer",true,false)[0]
	ossos=modelo.find_children("*","Skeleton3D",true,false)[0]
	for nome in ["Corrida","Guarda"]:animador.get_animation(nome).loop_mode=Animation.LOOP_LINEAR
	animador.play("Guarda")

func animar(dt: float) -> void:
	if not animador:return
	var alvo:=lutador.acao
	var locomocao:=alvo==""
	if locomocao:alvo="Corrida" if lutador.velocidade_vis>.05 else "Guarda"
	if alvo!=clipe and animador.has_animation(alvo):
		clipe=alvo
		animador.play(clipe,.055)
		if not lutador.autoridade and not locomocao:
			animador.seek(lutador.acao_t, true)
	if locomocao:
		var velocidade := lutador.get_real_velocity().slide(Vector3.UP).length() if lutador.autoridade else lutador.velocidade_vis * lutador.kit.velocidade
		animador.speed_scale=clampf(velocidade/.83355,.1,2.65) if alvo=="Corrida" else 1.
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
			if id=="Bomba_Invisivel_Colocar":anexo.scale=Vector3.ONE*.70
	if id!="" and is_instance_valid(anexo):
		anexo.global_position=encaixe(id)

func ponto_soltura(id:String) -> Vector3:
	var p:Array=origens[id]
	return to_global(Vector3(float(p[0]),float(p[1]),float(p[2])))

func encaixe(id: String) -> Vector3:
	if ossos:
		var nome:="Base_Bomba" if id=="Bomba_Invisivel_Colocar" else "Palma_E"
		var osso:=ossos.get_bone_global_pose(ossos.find_bone(nome))
		return ossos.to_global(osso.origin)
	return lutador.global_position+Vector3.UP*.90+lutador.frente()*.30
