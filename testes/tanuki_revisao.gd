extends Node

var erros:=0
var testes:=0
var p:Partida
var l:Lutador
var r:Lutador
var objetos:Array[Node3D]=[]
var eventos:Dictionary={}
var inicio:=Vector3(0,8,0)
var ponto:=Vector3.ZERO
var pes_impacto:=Vector3.ZERO
var direcao_impacto:=Vector3.ZERO
func _ready():
	executar.call_deferred()
func verificar(rotulo:String,passou:bool):
	testes+=1
	print("OK " if passou else "FALHOU ",rotulo)
	if not passou:erros+=1
func esperar(t:float):
	for i in ceili(t*Engine.physics_ticks_per_second):
		await get_tree().physics_frame
func bloco(pos:Vector3,tamanho:Vector3):
	var corpo:=StaticBody3D.new()
	var forma:=BoxShape3D.new()
	forma.size=tamanho
	var col:=CollisionShape3D.new()
	col.shape=forma
	corpo.add_child(col)
	p.add_child(corpo)
	corpo.global_position=pos
	return corpo
func registro(obj:Node3D):
	objetos.append(obj)
	obj.evento.connect(func(tipo:String,pos:Vector3):
		eventos[tipo]=eventos.get(tipo,0)+1
		if tipo=="armada":ponto=pos
		if tipo=="detonada":
			pes_impacto=r.global_position
			direcao_impacto=(pes_impacto-pos).slide(Vector3.UP)
			if direcao_impacto.length_squared()<.000001:direcao_impacto=(pes_impacto-r.pes_inicio_passo).slide(Vector3.UP)
			direcao_impacto=direcao_impacto.normalized())
func preparar():
	for o in objetos:
		if is_instance_valid(o):o.queue_free()
	objetos.clear()
	eventos.clear()
	l.reiniciar(inicio,0)
	r.reiniciar(inicio+Vector3(-4,0,-6),0)
	await esperar(.12)
func acionar(id:int,alvo:Vector3):
	l.entrada.mira=alvo
	l.entrada.pressionado|=1<<id
## Roda uma arrancada de Botas com Mola com a mira em yaw_mira. Retorna o fim, o percurso e se houve rebote.
func plano(v:Vector3)->Vector2:
	return Vector2(v.x,v.z)

func rodar_botas(yaw_mira:float,paredes:Array,com_oponente:=false)->Dictionary:
	await preparar()
	l.entrada.yaw_camera=yaw_mira
	l.entrada.yaw_mira=yaw_mira
	if com_oponente:
		r.global_position=inicio+Vector3(0,0,-3.2)
		await esperar(.1)
	var comeco:=l.global_position
	var vida0:=l.vida
	acionar(3,Vector3.ZERO)
	var anterior:=comeco
	var percurso:=0.0
	var ricochete:=false
	var tempo:=0.0
	while tempo<1.6:
		await get_tree().physics_frame
		tempo+=1.0/Engine.physics_ticks_per_second
		var agora:=l.global_position
		percurso+=Vector2(agora.x-anterior.x,agora.z-anterior.z).length()
		anterior=agora
		if l.fase=="ricochete":ricochete=true
		if l.acao=="" and tempo>.3:break
	for parede in paredes:
		if is_instance_valid(parede):parede.queue_free()
	if com_oponente:r.global_position=inicio+Vector3(-4,0,-6)
	return {"fim":anterior,"percurso":percurso,"ricochete":ricochete,"dano":vida0-l.vida,"acao_fim":l.acao}
func executar():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("hz="):Engine.physics_ticks_per_second=int(a.trim_prefix("hz="))
	p=Partida.new()
	add_child(p)
	p.iniciar({"modo":"teste","kits":["tanuki","pantera"],"bots":[false,false]})
	l=p.lutadores[0]
	r=p.lutadores[1]
	l.objeto_tanuki.connect(registro)
	bloco(inicio+Vector3(0,-.2,-2),Vector3(20,.4,20))
	bloco(inicio+Vector3(1.3,1.2,-2),Vector3(.2,2.4,14))
	await preparar()
	r.global_position=inicio+Vector3(0,0,-3)
	acionar(0,r.centro())
	await esperar(.9)
	verificar("Básico reto, um disparo e um dano",objetos.size()==1 and eventos.get("acerto")==1 and is_equal_approx(r.vida,r.kit.vida-l.kit.basico.dano))
	await preparar()
	acionar(0,inicio+Vector3(2,.9,-2))
	await esperar(.9)
	verificar("Básico termina no muro",eventos.get("bloqueio")==1 and not eventos.has("rebote") and is_equal_approx(r.vida,r.kit.vida))
	await preparar()
	var origem:=l.global_position+Vector3(0,.9,-.3)
	var contato:=inicio+Vector3(1.2,.9,-2)
	var refletido:=origem.direction_to(contato).bounce(Vector3.LEFT)
	r.global_position=contato+2.1*refletido-Vector3.UP*.9
	acionar(2,contato)
	await esperar(1.5)
	verificar("Q rebate uma vez e acerta depois do muro",objetos.size()==1 and eventos.get("rebote")==1 and eventos.get("acerto")==1 and is_equal_approx(r.vida,r.kit.vida-l.kit.h2.dano))
	await preparar()
	r.global_position=inicio+Vector3(0,0,-1)
	acionar(1,r.centro())
	await esperar(1.55)
	verificar("Fumaça no impacto e HP dos dois intacto",objetos.size()==1 and eventos.get("fumaca")==1 and r.vida==r.kit.vida and l.vida==l.kit.vida)
	# Botas com Mola (h3): trajeto total de 4,5 m, ricochete na primeira parede, segunda parede encerra
	var reta:=await rodar_botas(0.0,[])
	verificar("Botas reta: 4,5 m em linha reta, sem ricochete, sem dano",absf(reta.percurso-4.5)<.08 and absf(reta.fim.x)<.03 and absf(reta.fim.z+4.5)<.08 and not reta.ricochete and reta.dano==0.0)
	# o pilar do cenário de teste (x de 1,2 a 1,4) é o primeiro obstáculo: contato em x 0,88, reta reflete
	var diagonal:=await rodar_botas(-PI*.25,[])
	verificar("Botas diagonal: rebote da parede pela normal, 4,5 m no total",diagonal.ricochete and absf(diagonal.percurso-4.5)<.1 and plano(diagonal.fim).distance_to(Vector2(-1.42,-3.18))<.05 and diagonal.dano==0.0)
	var dupla:=await rodar_botas(-PI*.25,[bloco(Vector3(0,9.5,-3.5),Vector3(40,3,1))])
	verificar("Botas com segunda parede: ricocheteia uma vez e para no segundo obstáculo",dupla.ricochete and plano(dupla.fim).distance_to(Vector2(-.92,-2.68))<.05 and dupla.percurso<3.9 and dupla.acao_fim=="")
	var frente_muro:=await rodar_botas(0.0,[bloco(Vector3(0,9.5,-2.5),Vector3(40,3,1))])
	verificar("Botas de frente: o contato devolve o Tanuki na direção de onde veio",frente_muro.ricochete and frente_muro.fim.z>.9 and frente_muro.fim.z<1.4 and absf(frente_muro.fim.x)<.05)
	var oponente:=await rodar_botas(0.0,[],true)
	verificar("Oponente encerra a arrancada sem ser ponto de rebote",not oponente.ricochete and oponente.fim.z>-2.9 and oponente.fim.z<-2.1)
	await preparar()
	acionar(4,inicio+Vector3(0,0,-2))
	await esperar(1.4)
	verificar("R planta invisível, armado e sem dano",objetos.size()==1 and is_instance_valid(objetos[0]) and not objetos[0].visible and eventos.get("armada")==1 and r.vida==r.kit.vida)
	if is_instance_valid(objetos[0]):
		l.global_position=ponto+Vector3.UP*.01
		await esperar(.35)
		l.global_position=inicio + Vector3(-2,0,0)
		r.global_position=ponto+Vector3.UP*1.4
		await esperar(.15)
		verificar("Dono e passagem aérea não ativam",is_instance_valid(objetos[0]) and not eventos.has("detonada"))
		r.reiniciar(inicio+Vector3(-2,0,-3),0)
		await esperar(l.kit.h4.recarga+.3)
		verificar("Armadilha persiste depois da recarga",is_instance_valid(objetos[0]) and not eventos.has("detonada"))
		acionar(4,inicio+Vector3(-2,0,-3))
		await esperar(1.45)
		verificar("Novo R cria outro objeto, sem detonar o anterior",objetos.size()==2 and is_instance_valid(objetos[0]) and not eventos.has("detonada"))
		var antiga:Vector3=objetos[0].global_position
		l.global_position=inicio+Vector3(-3,0,1)
		r.global_position=antiga+Vector3(0,.005,.62)
		r.entrada.mover=Vector2.UP * -1.
		for passo in range(Engine.physics_ticks_per_second):
			await get_tree().physics_frame
			if eventos.has("detonada"):break
		r.entrada.mover=Vector2.ZERO
		await esperar(.35)
		print("PISADA ",eventos," antes ",r.kit.vida," apos ",r.vida," ponto ",antiga," pes ",r.global_position," dono ",l.global_position)
		verificar("Pisada retira HP uma vez e empurra para fora",eventos.get("detonada")==1 and not is_instance_valid(objetos[0]) and absf(r.vida-r.kit.vida+l.kit.h4.dano)<.001 and (r.global_position-pes_impacto).dot(direcao_impacto)>.20)
	await casos_de_plantio()
	await verificar_entrada()
	print("RESUMO ",testes-erros,"/",testes,"  física ",Engine.physics_ticks_per_second)
	get_tree().quit(1 if erros else 0)
func verificar_entrada():
	var pc:=ControlesPC.new()
	pc.partida=p
	pc.forcar_captura=true
	add_child(pc)
	pc._bloqueio=0.
	var pc_ok:=true
	for i in 5:
		var acao:=pc.acao_do_kit(i)
		var esperado:String=["ataque_basico","habilidade_secundaria","habilidade_especial","esquiva","ultimate"][i]
		pc_ok=pc_ok and acao==esperado
		var e:InputEvent=InputMap.action_get_events(acao)[0].duplicate()
		e.pressed=true
		get_viewport().push_input(e)
		pc_ok=pc_ok and bool(pc._pendente & (1<<i))
		pc._pendente=0
	var tecla:=InputEventKey.new()
	tecla.physical_keycode=KEY_E
	tecla.pressed=true
	get_viewport().push_input(tecla)
	verificar("PC: cinco entradas na HUD e E inativo",pc_ok and pc._pendente==0)
	await preparar()
	pc._bloqueio=0.
	tecla.physical_keycode=KEY_R
	get_viewport().push_input(tecla)
	pc.preencher(l.entrada,p)
	await esperar(.43)
	verificar("evento físico R planta uma instância",eventos.get("armada")==1 and objetos.size()==1)
	pc.free()
	var toque:=ControlesToque.new()
	toque.partida=p
	add_child(toque)
	toque._calcular_layout()
	toque._bloqueio=0.
	var toque_ok:=true
	for item in toque._L["botoes"]:
		var id:int=item[0]
		if id>4:continue
		var t:=InputEventScreenTouch.new()
		t.index=id;t.position=item[1];t.pressed=true
		get_viewport().push_input(t,true)
		toque_ok=toque_ok and bool(toque._pendente & (1<<id))
		toque._pendente=0
		t.pressed=false
		get_viewport().push_input(t,true)
	verificar("Toque: cinco alvos da HUD recebem ScreenTouch",toque_ok)
	var base: Vector2 = toque._L["joy_base"]
	pressionar(0, base, true)
	arrastar(0, base + Vector2.RIGHT * float(toque._L["joy_r"]))
	var multitoque_ok := true
	var mira := Vector2(toque.size.x * .52, toque.size.y * .47)
	pressionar(2, mira, true)
	for item in toque._L["botoes"]:
		var id: int = item[0]
		if id > 4:continue
		pressionar(1, item[1], true)
		multitoque_ok = multitoque_ok and toque._movimento().x > .98 and toque._pendente == (1 << id)
		pressionar(1, item[1], false)
		toque._pendente = 0
	arrastar(2, toque._L["botoes"][0][1])
	multitoque_ok = multitoque_ok and toque._cam_delta.length() > 0 and toque._pendente == 0 and toque._movimento().x > .98
	pressionar(2, toque._L["botoes"][0][1], false)
	pressionar(0, base, false)
	verificar("Joystick, rotação da câmera e cinco botões com dedos independentes", multitoque_ok and toque._movimento().is_zero_approx() and toque._dedos.is_empty())
	await preparar()
	toque._bloqueio=0.
	var alvo:Vector2=toque._L["botoes"][4][1]
	pressionar(1,alvo,true)
	toque.preencher(l.entrada,p)
	pressionar(1,alvo,false)
	await esperar(.43)
	verificar("ultimate da HUD planta pela mesma ação",eventos.get("armada")==1 and objetos.size()==1 and l.acao=="Bomba_Invisivel_Colocar")
	toque.free()

func pressionar(indice: int, pos: Vector2, ativo: bool) -> void:
	var toque := InputEventScreenTouch.new()
	toque.index = indice
	toque.position = pos
	toque.pressed = ativo
	get_viewport().push_input(toque, true)

func arrastar(indice: int, pos: Vector2) -> void:
	var gesto := InputEventScreenDrag.new()
	gesto.index = indice
	gesto.position = pos
	get_viewport().push_input(gesto, true)

func plantar():
	acionar(4,inicio + Vector3(8,0,-12))
	await esperar(.47)
	return objetos.back() if not objetos.is_empty() else null

func casos_de_plantio():
	await preparar()
	var planta = await plantar()
	if not is_instance_valid(planta):
		verificar("instância autoritativa de plantio",false)
		return
	var previsto := l.global_position + Vector3(.405,0,-.22)
	print("F10 ",ponto, " prev ",previsto," pos ",l.global_position," eventos ",eventos)
	verificar("base do F10 coincide com a armadilha e ignora mira distante", ponto.distance_to(previsto)<.006 and eventos.get("armada")==1)
	l.visual.animador.play("Bomba_Invisivel_Colocar",0.)
	l.visual.animador.seek(9./30.,true)
	l.visual.animador.advance(0.)
	l.visual.ossos.force_update_all_bone_transforms()
	var base_importada:Vector3=l.visual.encaixe("Bomba_Invisivel_Colocar")
	print("Erro socket GLB/piso em m: ",base_importada.distance_to(ponto))
	verificar("socket importado no Godot coincide com o ponto do mundo",base_importada.distance_to(ponto)<.005)
	l.receber_dano(1.,r,{"atordoar":.45})
	l.global_position=inicio+Vector3(-2,0,1)
	await esperar(.65)
	verificar("interrupção após F10 e dono saindo preservam a mesma instância", is_instance_valid(planta) and planta.global_position.distance_to(previsto)<.006 and objetos.size()==1)
	r.global_position=ponto+Vector3(1.60,0,.55)
	r.pes_inicio_passo=r.global_position   # teleporte do teste não é travessia
	r.entrada.mover=Vector2(0,1)
	await esperar(.31)
	r.entrada.mover=Vector2.ZERO
	verificar("trajeto ao lado do disco passa livre",not eventos.has("detonada"))
	var plataforma = bloco(ponto+Vector3(0,.88,0),Vector3(2,.24,2))
	r.reiniciar(ponto+Vector3.UP*1.05,0)
	r.pes_inicio_passo=r.global_position
	await esperar(.4)
	verificar("pés apoiados em outro andar passam livres",r.is_on_floor() and not eventos.has("detonada"))
	plataforma.queue_free()
	await preparar()
	acionar(4, Vector3.ZERO)
	await esperar(.15)
	l.receber_dano(1.,r,{"atordoar":.35})
	await esperar(.6)
	verificar("interrupção antes do F10 cancela mão e armadilha", objetos.is_empty() and l.acao=="" and l.visual.item_id=="")
	await preparar()
	var muro = bloco(inicio+Vector3(.24,.45,-.135),Vector3(.06,.9,.30))
	await esperar(.08)
	verificar("muro entre a mão e o ponto rejeita o início", preload("res://personagens/tanuki/armadilha.gd").piso_valido(l)==null and not l.tentar(4))
	muro.queue_free()
	await preparar()
	acionar(4,Vector3.ZERO)
	await esperar(.13)
	muro=bloco(inicio+Vector3(.405,.16,-.22),Vector3(.12,.32,.12))
	await esperar(.6)
	verificar("obstáculo novo antes do F10 impede o plantio",objetos.is_empty())
	muro.queue_free()
	await preparar()
	l.global_position=inicio+Vector3(9.53,.005,0)
	await esperar(.1)
	verificar("centro apoiado mas disco além da borda é recusado",l.is_on_floor() and not l.tentar(4))
	l.global_position+=Vector3.UP*1.5
	await esperar(.08)
	verificar("sem apoio não inicia a ação",not l.tentar(4))
	await preparar()
	# Isola a regra de ocupação, inclusive quando a colisão dos corpos impediria sobrepor os lutadores.
	var arm = preload("res://personagens/tanuki/armadilha.gd").new()
	p.add_child(arm)
	arm.add_to_group("objetos_tanuki")
	registro(arm)
	arm.armar(l,r.global_position)
	await esperar(.20)
	var centro:Vector3=arm.global_position
	verificar("ocupante inicial aguarda saída",not eventos.has("detonada") and arm.aguarda_saida)
	r.entrada.mover=Vector2.RIGHT
	await esperar(.2)
	r.entrada.mover=Vector2.LEFT
	await esperar(.55)
	verificar("reentrada do ocupante aplica dano uma vez",eventos.get("detonada")==1 and r.vida==r.kit.vida-l.kit.h4.dano)
	await preparar()
	planta=await plantar()
	l.global_position=inicio+Vector3(-2,0,2)
	# Impulso horizontal do motor: nos dois extremos do passo os pés ficam fora do disco.
	await esperar(.28)
	r.reiniciar(ponto+Vector3(-.42,.001,0),0)
	await esperar(.1)
	r.velocity=Vector3.RIGHT*(.90*Engine.physics_ticks_per_second)
	await esperar(.19)
	print("PASSO ",ponto," rival ",r.global_position, " eventos ",eventos, " limite ",1.2-r.kit.raio)
	verificar("travessia entre passos detectada e empurrão bloqueado pelo muro", eventos.get("detonada")==1 and r.vida==r.kit.vida-l.kit.h4.dano and r.global_position.x<=1.2-r.kit.raio+.02)
	await preparar()
	planta=await plantar()
	l.global_position=inicio+Vector3(-3,0,2)
	r.reiniciar(ponto+Vector3(0,.01,1.4),0)
	await esperar(.12)
	r.entrada.yaw_mira=0.
	r.tentar(1)
	await esperar(1.5)
	verificar("investida rente ao chão detona uma vez",eventos.get("detonada")==1 and r.vida==r.kit.vida-l.kit.h4.dano)
	await preparar()
	planta=await plantar()
	p.reiniciar()
	await esperar(.1)
	verificar("reinício limpa a bomba sem detonar",not is_instance_valid(planta) and not eventos.has("detonada"))
	await preparar()
	planta=await plantar()
	l.global_position=inicio+Vector3(-2,0,1)
	await esperar(.16)
	# Caso limite numérico: o segmento começa à esquerda e termina exatamente no centro.
	r.global_position=ponto+Vector3.UP*.001
	r.pes_inicio_passo=ponto+Vector3(-.25,.001,0)
	r.apoiado_inicio_passo=true
	planta._physics_process(1./Engine.physics_ticks_per_second)
	planta._physics_process(1./Engine.physics_ticks_per_second)
	verificar("centro exato usa a direção de entrada e uma única aplicação",eventos.get("detonada")==1 and r.vida==r.kit.vida-l.kit.h4.dano and r.impulso_radial.x>8.9 and absf(r.impulso_radial.z)<.001)
	await esperar(.24)
	verificar("empurrão isolado chega à parede e respeita o raio da cápsula",r.global_position.x>.70 and r.global_position.x<=1.2-r.kit.raio+.005)

