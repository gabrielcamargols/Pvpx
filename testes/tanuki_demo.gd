extends Node
## Ensaio coreografado no Treino. Usa o mesmo Lutador, colisões, câmera e projéteis da partida.
var p:Partida
var l:Lutador
var r:Lutador
var frame:=0
var pouso:=Vector3.ZERO
var armada:=false
var titulo:=Label.new()
var detalhe:=Label.new()
func _ready():
	p=Partida.new()
	add_child(p)
	p.iniciar({"modo":"local","kits":["tanuki","pantera"],"bots":[false,false]})
	l=p.lutadores[0];r=p.lutadores[1]
	l.objeto_tanuki.connect(func(o):
		print("PLANTIO ",frame," ",l.acao)
		o.evento.connect(func(evento,pos):
			print("EVENTO ",frame," ",evento," ",pos," vida ",r.vida)
			if evento=="armada":
				armada=true;pouso=pos
			if evento=="detonada":
				titulo.text="PISADA   ·   1 impacto"
				detalhe.text="Pantera    120 → 104 PV"))
	var body:=StaticBody3D.new()
	p.add_child(body)
	var shape:=BoxShape3D.new()
	shape.size=Vector3(.30,1.28,3.65)
	var coll:=CollisionShape3D.new()
	coll.shape=shape
	body.add_child(coll)
	body.position=Vector3(1.45,.64,-1.85)
	Estilo.peca(body,Estilo.caixa(.30,1.28,3.65),Color("79998e"))
	Estilo.peca(body,Estilo.caixa(.34,.065,3.69),Color("daa85c"),Vector3(0,.64,0))
	var lay:=CanvasLayer.new()
	add_child(lay)
	var hud:=ControlesPC.new()
	hud.partida=p
	lay.add_child(hud)
	var panel:=PanelContainer.new()
	lay.add_child(panel)
	panel.position=Vector2(22,134)
	var style:=StyleBoxFlat.new()
	style.bg_color=Color("233638ec")
	style.set_corner_radius_all(6)
	style.content_margin_left=14
	style.content_margin_right=14
	style.content_margin_top=6
	style.content_margin_bottom=8
	panel.add_theme_stylebox_override("panel",style)
	var v:=VBoxContainer.new()
	panel.add_child(v);v.add_child(titulo);v.add_child(detalhe)
	titulo.add_theme_font_size_override("font_size",23);detalhe.add_theme_font_size_override("font_size",16)
	titulo.modulate=Color("f4c478")
	resetar(Vector3(-.65,.015,1.1),Vector3(.58,.015,-1.8),0)
	texto("TANUKI   ·   Ultimate","R   /   Bomba invisível")
func texto(t:String,d:String):
	titulo.text=t
	detalhe.text=d
func resetar(pos:Vector3,rival:Vector3,yaw:float):
	l.reiniciar(pos,yaw);r.reiniciar(rival,PI);p.cam_yaw=yaw+.29;p.cam_pitch=-15;p.cam.reiniciar();p.cam.atualizar(1)
func tiro(i:int,alvo:Vector3):
	var d:=alvo-l.global_position
	l.entrada.yaw_camera=atan2(-d.x,-d.z)
	l.entrada.mira=alvo
	l.entrada.pressionado|=1<<i
func mover_corpo(lut:Lutador,d:Vector3):
	lut.entrada.yaw_camera=0
	lut.entrada.mover=Vector2(d.x,-d.z).limit_length(1.)
func _physics_process(_dt):
	frame+=1
	match frame:
		20:mover_corpo(l,Vector3.FORWARD)
		50:
			mover_corpo(l,Vector3.ZERO)
			texto("R   ·   Plantio com a mão","Estilingue na direita   ·   bomba na esquerda")
			l.entrada.pressionado |= 1 << 4
		68:texto("F10   ·   Bomba armada","Invisível no piso   ·   Pantera 120 PV")
		99:
			texto("DONO   ·   Passagem livre","Tanuki atravessa o ponto e se afasta")
			mover_corpo(l,(pouso-l.global_position).slide(Vector3.UP).normalized())
		145:mover_corpo(l,Vector3(-.55,0,-.84))
		184:mover_corpo(l,Vector3.LEFT)
		213:mover_corpo(l,Vector3.ZERO)
		226:texto("RIVAL   ·   Aproximação","Pantera entra andando na área de contato")
		390:
			print("FIM DEMO ",l.vida," ",r.vida)
			get_tree().quit()
	if frame>=226 and armada and r.vida==r.kit.vida:
		mover_corpo(r,(pouso-r.global_position).slide(Vector3.UP).normalized()*.38)
	elif frame>=226:r.entrada.mover=Vector2.ZERO
