class_name ObjetoTanuki
extends Node3D
## A autoridade simula contato. No convidado o projétil reproduz o voo até o próximo evento.
signal evento(tipo: String, ponto: Vector3)
enum Tipo { BASICO, FUMACA, RICOCHETE }

var tipo: int
var dono: Lutador
var h: Habilidade
var velocidade := Vector3.ZERO
var restante := 0.0
var rebateu := false
var encerrado := false
var gravidade := 0.0
var id_visual := 0
var replica := false

func iniciar(l: Lutador, indice: int, origem: Vector3, mira: Vector3) -> void:
	dono=l
	tipo=indice
	h=l.kit.hab(indice)
	global_position=origem
	restante=h.alcance
	if tipo in [Tipo.BASICO,Tipo.RICOCHETE]:
		velocidade=origem.direction_to(mira)*h.velocidade
	else:
		var direcao: Vector3=(mira-l.global_position).slide(Vector3.UP).limit_length(h.alcance)
		var xy:=l.global_position+direcao
		var alvo:=Vector3(xy.x,l.global_position.y,xy.z)
		var tempo:=maxf(.1,origem.distance_to(alvo)/maxf(.1,h.velocidade))
		gravidade=8.0*h.altura_arco/(tempo*tempo)
		velocidade=(alvo-origem)/tempo+Vector3.UP*gravidade*tempo*.5
	desenhar()
	if dono.partida.modo == "host":
		id_visual = dono.partida.reservar_id_tanuki()
		dono.partida.evento("tanuki_voo", {"id": id_visual, "tipo": tipo, "pos": origem, "vel": velocidade, "g": gravidade})

func corrigir_voo() -> void:
	if id_visual:
		dono.partida.evento("tanuki_trajeto", {"id": id_visual, "pos": global_position, "vel": velocidade})

func retirar_visual() -> void:
	if id_visual:
		dono.partida.evento("tanuki_fim_voo", {"id": id_visual})
		id_visual = 0

func desenhar() -> void:
	var arq := "res://personagens/tanuki/Capsula.glb"
	if tipo==Tipo.FUMACA and ResourceLoader.exists(arq):
		var item: Node3D=load(arq).instantiate()
		add_child(item)
		preload("res://personagens/tanuki/visual.gd").estilizar(item)
	else:
		var visual:=MeshInstance3D.new()
		var malha:=SphereMesh.new()
		malha.radius=.073
		malha.height=malha.radius*2.
		malha.radial_segments=12
		malha.rings=5
		visual.mesh=malha
		visual.material_override=Estilo.material([Color.WHEAT,Color.CADET_BLUE,Color.ORANGE,Color.WHITE,Color.GOLD][tipo])
		add_child(visual)

func _physics_process(dt: float) -> void:
	if encerrado:return
	if replica:
		global_position += velocidade * dt + Vector3.DOWN * gravidade * dt * dt * .5
		velocidade.y -= gravidade * dt
		return
	if not is_instance_valid(dono) or dono.partida.acabou:
		if is_instance_valid(dono):retirar_visual()
		queue_free()
		return
	if tipo in [Tipo.BASICO,Tipo.RICOCHETE]:
		avancar_tiro(dt)
	else:
		avancar_arco(dt)

func contato(de: Vector3, ate: Vector3, mascara: int) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(de,ate,mascara,[dono.get_rid()]))

func sumir() -> void:
	retirar_visual()
	encerrado=true
	queue_free()

func avancar_tiro(dt: float) -> void:
	var passo:=minf(restante,velocidade.length()*dt)
	while passo>.00001:
		var de:=global_position
		var rumo:=velocidade.normalized()
		var fim:=de+rumo*passo
		var colisao:=contato(de,fim,1|2|4)
		global_position=colisao.get("position",fim)
		var gasto:=de.distance_to(global_position)
		restante-=gasto
		if colisao.is_empty():break
		if colisao.collider==dono.oponente and not dono.oponente.morto and dono.oponente.bloqueia_projetil(rumo,global_position):
			evento.emit("bloqueio",global_position)
			sumir()
			return
		if colisao.collider==dono.oponente and not dono.oponente.morto:
			dono._acertar(dono.oponente,h.dano,h.nome)
			evento.emit("acerto",global_position)
			sumir()
			return
		var normal: Vector3=colisao.normal
		if tipo!=Tipo.RICOCHETE or rebateu or absf(normal.y)>.55 or colisao.collider is Lutador:
			evento.emit("bloqueio",global_position)
			sumir()
			return
		rebateu=true
		evento.emit("rebote",global_position)
		velocidade=velocidade.bounce(normal)
		global_position+=normal*.002
		corrigir_voo()
		passo-=gasto
	if restante<=.001:sumir()

func avancar_arco(dt: float) -> void:
	var de:=global_position
	var fim:=de+velocidade*dt+Vector3.DOWN*gravidade*dt*dt*.5
	velocidade.y-=gravidade*dt
	var colisao:=contato(de,fim,1|4)
	if colisao.is_empty():
		global_position=fim
		if global_position.y < -12:sumir()
		return
	global_position=colisao.position+colisao.normal*.003
	evento.emit("fumaca",global_position)
	dono.partida.evento("tanuki_fumaca", {"pos":global_position, "raio":h.raio, "duracao":h.duracao})
	sumir()

## Volume da nuvem: uma esfera de raio `raio` cujo centro fica FUMACA_ALTURA acima do ponto de queda.
## O efeito visual usa o mesmo raio (escala raio/1.8), e a regra de ocultação usa a mesma esfera.
const FUMACA_ALTURA := 0.9


## Nuvens ativas (o nó sai do grupo ao terminar a duração).
static func nuvens() -> Array:
	var arvore := Engine.get_main_loop() as SceneTree
	if arvore == null:
		return []
	return arvore.get_nodes_in_group("fumaca_tanuki")


## Verdadeiro se alguma nuvem cruza o segmento entre a e b (centros dos lutadores).
## Usada pela IA de combate, pela mira vermelha e pelos indicadores de quem está na fumaça.
static func bloqueia(a: Vector3, b: Vector3) -> bool:
	for n in nuvens():
		var c: Node3D = n
		if not c.has_meta("raio"):
			continue
		var centro := c.global_position + Vector3.UP * FUMACA_ALTURA
		if distancia_ao_segmento(centro, a, b) <= float(c.get_meta("raio")):
			return true
	return false


static func distancia_ao_segmento(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var k := 0.0
	if ab.length_squared() > 1e-9:
		k = clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return p.distance_to(a + ab * k)


static func criar_fumaca(pai: Node3D, ponto: Vector3, raio_efeito: float, duracao: float) -> void:
	var efeito:=Node3D.new()
	pai.add_child(efeito)
	efeito.add_to_group("fumaca_tanuki")
	efeito.add_to_group("objetos_tanuki")
	efeito.set_meta("raio", raio_efeito)
	efeito.global_position=ponto
	efeito.scale=Vector3.ONE*raio_efeito/1.8
	var arquivo:="res://personagens/tanuki/Nuvem.glb"
	if ResourceLoader.exists(arquivo):
		var modelo: Node3D=load(arquivo).instantiate()
		efeito.add_child(modelo)
		var player: AnimationPlayer=modelo.find_children("*","AnimationPlayer",true,false)[0]
		player.play("Cortina",-1,3.2/maxf(.05,duracao))
		var mat:=StandardMaterial3D.new()
		mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.vertex_color_use_as_albedo=true
		for parte in modelo.find_children("*","MeshInstance3D",true,false):parte.material_override=mat
	else:
		for i in 12:
			var a:=TAU*i/8.
			var alto:=i>=8
			var raio:=.52 if alto else 1.04
			var p:=Vector3(raio*cos(a),1.12 if alto else .52,raio*sin(a))
			var bola:=SphereMesh.new()
			bola.radius=.77
			bola.height=1.45
			bola.radial_segments=14
			bola.rings=7
			var o:=MeshInstance3D.new()
			o.mesh=bola
			o.material_override=Estilo.material(Color("#a3b5ba").darkened(.04*(i%3)))
			efeito.add_child(o)
			o.scale=Vector3.ONE*.01
			var tween:=o.create_tween()
			tween.set_parallel(true)
			tween.tween_property(o,"scale",Vector3.ONE,.21)
			tween.tween_property(o,"position",p,.25)
			tween.chain().tween_interval(maxf(.01,duracao-.65))
			tween.chain().tween_property(o,"scale",Vector3.ONE*.001,.4)
	pai.get_tree().create_timer(maxf(.05,duracao),false).timeout.connect(efeito.queue_free)
