class_name SaruIndicadores
extends Node3D
## Indicadores de alcance do Saru, desenhados no chão a partir dos MESMOS números e cortes de parede da hitbox
## (ParametrosSaru e SaruCombate.alcance_ext / alcance_ult / destino_salto):
##   básico ... setor da etapa (alcance e arco) durante a preparação
##   Q ........ faixa com a largura e o comprimento efetivos (cortada no primeiro obstáculo)
##   RMB ...... cone frontal real do bloqueio enquanto a defesa está armada/ativa
##   Shift .... marca do ponto de pouso alcançável
##   R ........ faixa externa e núcleo, durante toda a preparação (o oponente vê e pode sair)
## Só aparecem durante a ação (nada fica ligado o tempo todo). Seus indicadores: turquesa (cor do jogador na HUD),
## contorno contínuo; do oponente: vermelho, contorno tracejado (não depende só da cor).
## Depuração: --debug_hitbox (ou ?debug_hitbox=1 no navegador) mantém as áreas visíveis também nas fases ativas
## e mostra o raio da hurtbox dos dois lutadores.

const COR_MEU := TemaUI.TURQUESA      # como a vida do jogador na HUD
const COR_RIVAL := TemaUI.VERMELHO

var l: Lutador
var _nos := {}
var _chaves := {}
var _salto_dest := Vector3.ZERO
var _salto_ativo := false
var _debug := false


func configurar(lut: Lutador) -> void:
	l = lut
	_debug = Jogo.args.has("debug_hitbox")


func _meu() -> bool:
	return l.partida == null or l.indice == l.partida.local_idx


func _process(_dt: float) -> void:
	if l == null or l.partida == null:
		return
	if l.partida.modo == "teste" and not Jogo.args.has("visual"):
		return
	var P := SaruCombate.par(l)
	var vivo := not l.morto
	var a := l.acao
	var f := l.fase
	var cheio := _debug
	# básico: setor da etapa
	var etapa := int(l.dados.get("etapa", 1))
	var k := clampi(etapa - 1, 0, 2)
	var ver_combo := vivo and a == SaruCombate.COMBO and (f == "preparo" or (cheio and f == "ativo"))
	_mostrar("combo", ver_combo, "setor:%d" % etapa, func(): return _setor(0.45, P.combo_alcance[k], P.combo_arco[k]),
		l.global_position, l.yaw, 0.12)
	# Q: faixa
	var L_q := float(l.dados.get("alcance", -1.0))
	if a == SaruCombate.EXT and L_q < 0.0:
		L_q = SaruCombate.alcance_ext(l, l.frente())
	var ver_q := vivo and a == SaruCombate.EXT and (f == "preparo" or f == "ativo")
	_mostrar("q", ver_q, "faixa:%.2f" % L_q, func(): return _faixa(P.q_largura, L_q), l.global_position, l.yaw, 0.2)
	# defesa: cone frontal
	var ver_def := vivo and a == SaruCombate.DEFESA and f != "recuperacao"
	_mostrar("def", ver_def, "cone", func(): return _setor(0.3, 1.7, P.def_cone), l.global_position, l.yaw, 0.16)
	# salto: ponto de pouso
	if a == SaruCombate.SALTO and not _salto_ativo:
		_salto_ativo = true
		var dist := float(l.dados.get("dist", -1.0))
		if dist < 0.0:
			dist = SaruCombate.destino_salto(l, l.frente())
		_salto_dest = l.global_position + l.frente() * dist
	elif a != SaruCombate.SALTO:
		_salto_ativo = false
	var ver_salto := vivo and a == SaruCombate.SALTO and f != "pouso"
	_mostrar("salto", ver_salto, "anel", func(): return _anel(l.kit.raio + 0.12), _salto_dest, 0.0, 0.25)
	# ultimate: faixa externa e núcleo
	var L_u := float(l.dados.get("alcance", -1.0))
	if a == SaruCombate.ULT and L_u < 0.0:
		L_u = SaruCombate.alcance_ult(l, l.frente())
	var ver_ult := vivo and a == SaruCombate.ULT and (f == "preparo" or f == "impacto")
	var pulso := 0.22 + 0.12 * absf(sin(l.acao_t * 9.0))
	_mostrar("ult_ext", ver_ult, "ue:%.2f" % L_u, func(): return _faixa(P.ult_externa, L_u), l.global_position, l.yaw, pulso * 0.7)
	_mostrar("ult_nuc", ver_ult, "un:%.2f" % L_u, func(): return _faixa(P.ult_nucleo, L_u), l.global_position, l.yaw, pulso * 1.4, 0.05)
	# depuração: raio das hurtboxes
	if _debug:
		_mostrar("hb_eu", vivo, "hb", func(): return _anel(l.kit.raio), l.global_position, 0.0, 0.0)
		if l.oponente:
			_mostrar("hb_op", not l.oponente.morto, "hb%.2f" % l.oponente.kit.raio, func(): return _anel(l.oponente.kit.raio),
				l.oponente.global_position, 0.0, 0.0)


## Mostra/atualiza o indicador `nome`. `gerar` devolve [contorno PackedVector2Array, fechado] e só roda quando a chave muda.
func _mostrar(nome: String, ver: bool, chave: String, gerar: Callable, pos: Vector3, yaw: float, alfa: float, dy := 0.0) -> void:
	var n: Node3D = _nos.get(nome)
	if not ver:
		if n:
			n.visible = false
		return
	var meu := _meu()
	var ch := chave + ("m" if meu else "r")
	if n == null or _chaves.get(nome, "") != ch:
		if n:
			n.queue_free()
		n = _construir(gerar.call(), not meu, COR_MEU if meu else COR_RIVAL)
		n.top_level = true
		add_child(n)
		_nos[nome] = n
		_chaves[nome] = ch
	n.visible = true
	n.global_transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(pos.x, 0.045 + dy, pos.z))
	var preench: MeshInstance3D = n.get_child(0)
	(preench.material_override as StandardMaterial3D).albedo_color.a = alfa


# ------------------------------------------------------------------ formas (XZ, frente = -Z)

func _setor(r0: float, r1: float, ang: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var n := maxi(6, int(ang / 8.0))
	for i in n + 1:
		var a := deg_to_rad(lerpf(-ang * 0.5, ang * 0.5, float(i) / n))
		pts.append(Vector2(sin(a) * r1, -cos(a) * r1))
	for i in range(n, -1, -1):
		var a := deg_to_rad(lerpf(-ang * 0.5, ang * 0.5, float(i) / n))
		pts.append(Vector2(sin(a) * r0, -cos(a) * r0))
	return pts


func _faixa(w: float, L: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(-w * 0.5, 0), Vector2(-w * 0.5, -L), Vector2(w * 0.5, -L), Vector2(w * 0.5, 0)])


func _anel(r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 28:
		var a := TAU * i / 28.0
		pts.append(Vector2(cos(a) * r, sin(a) * r))
	return pts


func _construir(pts: PackedVector2Array, tracejado: bool, cor: Color) -> Node3D:
	var raiz := Node3D.new()
	# preenchimento translúcido
	var fill := MeshInstance3D.new()
	var tri := Geometry2D.triangulate_polygon(pts)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in tri:
		st.add_vertex(Vector3(pts[i].x, 0, pts[i].y))
	fill.mesh = st.commit()
	fill.material_override = _mat(Color(cor, 0.2))
	fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	raiz.add_child(fill)
	# contorno: contínuo (seu) ou tracejado (rival)
	var linha := MeshInstance3D.new()
	var sl := SurfaceTool.new()
	sl.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := 0.05
	var traco := 0.28
	var vao := 0.16
	var acum := 0.0
	for i in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		var lado := (b - a).length()
		if lado < 1e-4:
			continue
		var d := (b - a) / lado
		var nrm := Vector2(-d.y, d.x) * w * 0.5
		var t := 0.0
		while t < lado:
			var seg := lado - t
			var desenha := true
			if tracejado:
				var cic := fmod(acum + t, traco + vao)
				desenha = cic < traco
				seg = minf(seg, (traco - cic) if desenha else (traco + vao - cic))
			if desenha:
				var p0 := a + d * t
				var p1 := a + d * (t + seg)
				for q in [p0 - nrm, p1 - nrm, p1 + nrm, p0 - nrm, p1 + nrm, p0 + nrm]:
					sl.add_vertex(Vector3(q.x, 0.004, q.y))
			t += maxf(seg, 0.001)
		acum += lado
	linha.mesh = sl.commit()
	linha.material_override = _mat(Color(cor, 0.9))
	linha.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	raiz.add_child(linha)
	return raiz


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = true
	m.render_priority = 2
	m.albedo_color = c
	return m
