extends Area3D
## Instância exclusivamente autoritativa. A área representa o disco baixo de contato.
signal evento(tipo: String, ponto: Vector3)
const FOLGA_VERTICAL := .035
const RAIO_DA_PECA := .145
const DIRECAO_LOCAL := Vector3(.405, 0, -.220)
var dono: Lutador
var h: Habilidade
var aguarda_saida := false
var consumida := false
var quadro_plantio := 0
var visual_id := -1

static func piso_valido(l: Lutador) -> Variant:
	if not l.is_on_floor() or l.agarrado_por != null: return null
	var base := l.global_position
	var centro := base + l.global_basis * DIRECAO_LOCAL.normalized() * l.kit.h4.alcance
	var espaco := l.get_world_3d().direct_space_state
	var amostra: Dictionary
	var raio := RAIO_DA_PECA   # o piso é validado sob a peça; a área de pisada (h4.raio) é maior
	for i in 13:
		var pos := centro
		if i:
			var ang := TAU * (i-1) / 12.
			pos += Vector3(cos(ang),0,sin(ang)) * raio
		amostra = espaco.intersect_ray(PhysicsRayQueryParameters3D.create(pos + Vector3.UP*.09, pos + Vector3.DOWN*.09, 1|4))
		if amostra.is_empty() or amostra.normal.y < .94 or absf(amostra.position.y - base.y) > .025: return null
		if i == 0: centro.y = amostra.position.y
	# Percurso da peça até o contato. Um obstáculo estreito bloqueia mesmo com piso do outro lado.
	var forma := CylinderShape3D.new()
	forma.radius = RAIO_DA_PECA
	forma.height = .14
	var consulta := PhysicsShapeQueryParameters3D.new()
	consulta.shape = forma
	consulta.collision_mask = 1|4
	consulta.transform.origin = base + Vector3.UP*.10
	if not espaco.intersect_shape(consulta,1).is_empty(): return null
	consulta.motion = centro - base
	if espaco.cast_motion(consulta)[0] < .999: return null
	consulta.transform.origin = centro + Vector3.UP*.10
	consulta.motion = Vector3.ZERO
	if not espaco.intersect_shape(consulta,1).is_empty(): return null
	return centro

func armar(l: Lutador, ponto: Vector3) -> void:
	dono = l
	h = l.kit.h4
	global_position = ponto
	collision_layer = 0
	collision_mask = 2
	visible = false
	var disco := CylinderShape3D.new()
	disco.radius = h.raio
	disco.height = 2. * FOLGA_VERTICAL
	var col := CollisionShape3D.new()
	col.shape = disco
	add_child(col)
	var r := dono.oponente
	aguarda_saida = not r.morto and r.is_on_floor() and dentro(r.global_position)
	quadro_plantio = Engine.get_physics_frames()
	visual_id = dono.partida.reservar_id_tanuki()
	dono.partida.armadilha_armada(dono, visual_id, global_position)
	evento.emit("armada", global_position)

func _exit_tree() -> void:
	if visual_id >= 0 and is_instance_valid(dono) and is_instance_valid(dono.partida) and dono.partida.is_inside_tree():
		dono.partida.armadilha_removida(dono, visual_id)
		visual_id = -1

## Sem parede entre a peça e o ponto de pisada (um rival do outro lado de um muro não ativa).
func visivel_de(p: Vector3) -> bool:
	var a := global_position + Vector3.UP * .10
	var b := Vector3(p.x, global_position.y + .10, p.z)
	if a.distance_squared_to(b) < .0001: return true
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func dentro(p: Vector3) -> bool:
	var d := p-global_position
	return absf(d.y) <= FOLGA_VERTICAL and Vector2(d.x,d.z).length_squared() <= h.raio*h.raio

func _physics_process(_dt: float) -> void:
	if consumida or Engine.get_physics_frames() == quadro_plantio: return
	if not is_instance_valid(dono) or dono.partida.acabou:
		queue_free()
		return
	var r := dono.oponente
	if r.morto or not r.is_on_floor() or r.agarrado_por != null or absf(r.global_position.y-global_position.y)>FOLGA_VERTICAL:
		aguarda_saida = false
		return
	var fim := r.global_position
	if aguarda_saida:
		aguarda_saida = dentro(fim)
		return
	var passou := dentro(fim)
	var contato := fim
	var ini := r.pes_inicio_passo
	var curso := (fim-ini).slide(Vector3.UP)
	if not passou and r.apoiado_inicio_passo and absf(ini.y-global_position.y)<=FOLGA_VERTICAL and curso.length_squared()>.00000001:
		var t := clampf((global_position-ini).dot(curso)/curso.length_squared(),0.,1.)
		contato = ini.lerp(fim,t)
		passou = dentro(contato)
	if not passou: return
	if not visivel_de(contato): return
	consumida = true
	set_physics_process(false)
	set_deferred("monitoring", false)
	var rumo := (fim-global_position).slide(Vector3.UP)
	if rumo.length_squared()<.000001: rumo=curso
	if rumo.length_squared()<.000001: rumo=r.frente()
	dono._acertar(r,h.dano,h.nome,{"empurrao":rumo.normalized()*h.extra, "radial":true})
	dono.partida.evento("impacto", {"pos":global_position,"raio":h.raio*2.,"cor":Color.SANDY_BROWN, "altura":global_position.y+.025})
	evento.emit("detonada",global_position)
	queue_free()
