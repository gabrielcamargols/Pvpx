class_name SaruEfeitos
extends RefCounted
## Sons e efeitos cosméticos do Saru (não definem colisão). Os sons são sintetizados (o projeto não traz áudio),
## como a mola do Tanuki; os impactos usam o Effekseer (Vfx) quando disponível e, sempre, anéis/poeira nativos.
## Emissores e players são de uso único (autofree): nada se acumula.

static var _sons := {}


static func som(no: Node3D, nome: String, pos := Vector3.INF) -> void:
	if no == null or not no.is_inside_tree():
		return
	if not _sons.has(nome):
		_sons[nome] = _gerar(nome)
	var p := AudioStreamPlayer3D.new()
	p.stream = _sons[nome]
	p.max_distance = 35.0
	p.unit_size = 6.0
	p.volume_db = -4.0
	no.add_child(p)
	if pos != Vector3.INF:
		p.global_position = pos
	else:
		p.position = Vector3.UP * 1.0
	p.play()
	p.finished.connect(p.queue_free)


## Eventos da partida (vêm do anfitrião, chegam iguais no convidado).
static func evento(partida: Partida, tipo: String, d: Dictionary) -> void:
	match tipo:
		"saru_impacto":
			var forte := bool(d.get("forte", false))
			Vfx.tocar(partida, "saru_impacto_forte" if forte else "saru_impacto", d["pos"])
			partida._faiscas(d["pos"], Color(1.0, 0.85, 0.5))
			som(partida, "impacto_forte" if forte else "impacto", d["pos"])
		"saru_defesa":
			var pos: Vector3 = d["pos"]
			Vfx.tocar(partida, "saru_bloqueio", pos)
			partida._faiscas(pos, Color(0.75, 0.9, 1.0) if d.get("tipo", "") == "projetil" else Color(1.0, 0.8, 0.45))
			som(partida, "bloqueio" if d.get("tipo", "") == "projetil" else "bloqueio_parcial", pos)
		"saru_salto":
			_poeira(partida, d["pos"], 0.7)
		"saru_pouso":
			_poeira(partida, d["pos"], 1.0)
		"saru_ult_impacto":
			var o: Vector3 = d["pos"]
			var dir: Vector3 = d["dir"]
			var L: float = d["alcance"]
			var n := maxi(3, int(L / 1.4))
			for i in n:
				var p := o + dir * (L * (i + 1) / n)
				_poeira(partida, p, 1.1 + 0.4 * float(i) / n)
			partida._anel_impacto(o + dir * L, float(d["externa"]) * 0.8, Color(1.0, 0.6, 0.25))
			Vfx.tocar(partida, "saru_ult", o + dir * L)
			som(partida, "colossal", o + dir * L * 0.5)
			var cam := partida.cam
			if cam and cam.has_method("tremer"):
				var eu := partida.lutador_local()
				if eu.global_position.distance_to(o + dir * L * 0.5) < 14.0:
					cam.tremer(0.6)


static func _poeira(partida: Partida, pos: Vector3, tam: float) -> void:
	partida._anel_impacto(pos, 0.9 * tam, Color(0.82, 0.72, 0.58, 0.8))
	for i in 4:
		var mi := Estilo.peca(partida, Estilo.esfera(0.16 * tam, 5, 3), Color(0.85, 0.77, 0.64), pos + Vector3.UP * 0.1)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(0.85, 0.77, 0.64, 0.7)
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var a := TAU * i / 4.0 + randf() * 0.6
		var alvo := pos + Vector3(cos(a), 0.25, sin(a)) * 0.55 * tam
		var tw := partida.create_tween()
		tw.tween_property(mi, "position", alvo, 0.35)
		tw.parallel().tween_property(mi, "scale", Vector3.ONE * 1.8, 0.35)
		tw.parallel().tween_property(m, "albedo_color:a", 0.0, 0.35)
		tw.tween_callback(mi.queue_free)


# ------------------------------------------------------------------ síntese

static func _gerar(nome: String) -> AudioStreamWAV:
	var taxa := 22050
	var dur: float = {"balanco": 0.22, "balanco_forte": 0.32, "extensao": 0.2, "retracao": 0.16, "impacto": 0.18,
		"impacto_forte": 0.3, "bloqueio": 0.3, "bloqueio_parcial": 0.22, "giro": 0.9, "apoio": 0.08, "pouso": 0.16,
		"colossal": 0.7}.get(nome, 0.2)
	var n := int(taxa * dur)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(nome)
	var bytes := PackedByteArray()
	var fase := 0.0
	var lp := 0.0
	for i in n:
		var t := float(i) / taxa
		var u := t / dur
		var ruido := rng.randf_range(-1.0, 1.0)
		var v := 0.0
		match nome:
			"balanco", "balanco_forte":
				var corte := lerpf(0.05, 0.35, sin(u * PI)) * (0.7 if nome == "balanco_forte" else 1.0)
				lp += (ruido - lp) * corte
				v = lp * sin(u * PI) * 1.6
			"extensao", "retracao":
				var f := lerpf(260.0, 820.0, u) if nome == "extensao" else lerpf(820.0, 300.0, u)
				fase += TAU * f / taxa
				lp += (ruido - lp) * 0.2
				v = (sin(fase) * 0.35 + lp * 0.5) * (1.0 - u) * minf(1.0, u * 30.0)
			"impacto", "impacto_forte":
				var f0 := 110.0 if nome == "impacto" else 75.0
				fase += TAU * f0 * (1.0 - 0.4 * u) / taxa
				v = sin(fase) * exp(-t * 18.0) * 0.9 + ruido * exp(-t * 60.0) * 0.6
			"bloqueio":
				v = (sin(TAU * 1250.0 * t) + 0.6 * sin(TAU * 1870.0 * t) + 0.4 * sin(TAU * 2730.0 * t)) * exp(-t * 14.0) * 0.35
			"bloqueio_parcial":
				fase += TAU * 180.0 / taxa
				v = (sin(fase) * 0.6 + sin(TAU * 900.0 * t) * 0.25) * exp(-t * 20.0) + ruido * exp(-t * 50.0) * 0.4
			"giro":
				lp += (ruido - lp) * 0.25
				v = lp * (0.55 + 0.45 * sin(TAU * 26.0 * t)) * sin(u * PI) * 0.9
			"apoio":
				fase += TAU * 420.0 / taxa
				v = sin(fase) * exp(-t * 60.0) + ruido * exp(-t * 90.0) * 0.4
			"pouso":
				fase += TAU * 70.0 / taxa
				lp += (ruido - lp) * 0.1
				v = sin(fase) * exp(-t * 22.0) + lp * exp(-t * 18.0) * 0.8
			"colossal":
				fase += TAU * lerpf(70.0, 42.0, u) / taxa
				lp += (ruido - lp) * 0.06
				v = sin(fase) * exp(-t * 5.0) + lp * exp(-t * 4.0) * 1.4 + ruido * exp(-t * 40.0) * 0.5
		var s := int(clampf(v * 0.7, -1.0, 1.0) * 32000.0)
		bytes.append(s & 0xFF)
		bytes.append((s >> 8) & 0xFF)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = taxa
	w.stereo = false
	w.data = bytes
	return w
