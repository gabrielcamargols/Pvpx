class_name TemaUI
extends RefCounted
## Identidade visual do PvPx, num lugar só: cores, fonte, painéis e botões com cantos chanfrados,
## superfícies foscas (cor chapada, sem brilho) e margens seguras da tela.
## Menu, seleção, HUD, pausa, configurações e resultado usam estas funções e este Theme.

const GRAFITE := Color("202735")          # painéis
const GRAFITE_CLARO := Color("2c3446")
const GRAFITE_ESCURO := Color("141925")
const CREME := Color("F5E9D6")            # texto e bordas
const VERMELHO := Color("D94B43")         # ações principais
const VERMELHO_ESCURO := Color("a8352f")
const TURQUESA := Color("45C9BA")         # vida do jogador
const AMBAR := Color("F0AD54")            # vida do adversário e destaque da ultimate
const SOMBRA := Color(0, 0, 0, 0.35)

const CHANFRO := 14                       # tamanho do corte dos cantos (px na tela de 720 de altura)

static var _fonte: Font
static var _fonte_titulo: Font
static var _tema: Theme


## Fonte padrão em negrito (a fonte embutida do Godot, engrossada: funciona igual na web).
static func fonte() -> Font:
	if _fonte == null:
		var f := FontVariation.new()
		f.base_font = ThemeDB.fallback_font
		f.variation_embolden = 0.55
		_fonte = f
	return _fonte


static func fonte_titulo() -> Font:
	if _fonte_titulo == null:
		var f := FontVariation.new()
		f.base_font = ThemeDB.fallback_font
		f.variation_embolden = 1.0
		f.spacing_glyph = 1
		_fonte_titulo = f
	return _fonte_titulo


# ------------------------------------------------------------------ formas

## Retângulo com os quatro cantos cortados em 45°.
static func chanfrado(r: Rect2, c: float) -> PackedVector2Array:
	c = minf(c, minf(r.size.x, r.size.y) * 0.45)
	var a := r.position
	var b := r.end
	return PackedVector2Array([
		Vector2(a.x + c, a.y), Vector2(b.x - c, a.y), Vector2(b.x, a.y + c), Vector2(b.x, b.y - c),
		Vector2(b.x - c, b.y), Vector2(a.x + c, b.y), Vector2(a.x, b.y - c), Vector2(a.x, a.y + c)])


## Octógono com lados planos em cima/baixo (formato dos botões de ação).
static func octogono(centro: Vector2, raio: float) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in 8:
		var a := deg_to_rad(22.5 + 45.0 * i)
		p.append(centro + Vector2(cos(a), sin(a)) * raio)
	return p


static func fechar(p: PackedVector2Array) -> PackedVector2Array:
	var q := p.duplicate()
	q.append(p[0])
	return q


## Painel fosco: sombra, fundo, borda creme.
static func painel(ci: CanvasItem, r: Rect2, fundo := GRAFITE, borda := CREME, esp := 3.0, c := float(CHANFRO), sombra := true) -> void:
	if sombra:
		ci.draw_colored_polygon(chanfrado(Rect2(r.position + Vector2(0, esp * 1.6), r.size), c), SOMBRA)
	ci.draw_colored_polygon(chanfrado(r, c), fundo)
	if esp > 0.0:
		ci.draw_polyline(fechar(chanfrado(r.grow(-esp * 0.5), c)), borda, esp, true)


## Botão octogonal (HUD): fundo, borda, e um anel interno sutil para dar volume sem brilho.
static func octogono_botao(ci: CanvasItem, centro: Vector2, raio: float, fundo: Color, borda := CREME, esp := 3.0) -> void:
	ci.draw_colored_polygon(octogono(centro + Vector2(0, esp * 1.4), raio), SOMBRA)
	ci.draw_colored_polygon(octogono(centro, raio), fundo)
	ci.draw_polyline(fechar(octogono(centro, raio * 0.86)), Color(1, 1, 1, 0.07), esp, true)
	ci.draw_polyline(fechar(octogono(centro, raio - esp * 0.5)), borda, esp, true)


## Texto com contorno escuro (legível sobre qualquer fundo).
static func texto(ci: CanvasItem, pos: Vector2, txt: String, tam: int, cor := CREME, centro := true, f: Font = null, contorno := -1) -> void:
	if f == null:
		f = fonte()
	var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x
	var p := pos - Vector2(w * 0.5, -tam * 0.36) if centro else pos
	var oc := maxi(3, tam / 5) if contorno < 0 else contorno
	if oc > 0:
		ci.draw_string_outline(f, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, oc, GRAFITE_ESCURO)
	ci.draw_string(f, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, cor)


static func largura_texto(txt: String, tam: int, f: Font = null) -> float:
	return (f if f else fonte()).get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x


# ------------------------------------------------------------------ Theme dos controles (Button, Panel...)

static func _caixa(fundo: Color, borda: Color, esp: int, c: int, sombra := true) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fundo
	s.border_color = borda
	s.set_border_width_all(esp)
	s.set_corner_radius_all(c)
	s.corner_detail = 1                   # um único segmento por canto = canto chanfrado
	s.anti_aliasing = true
	s.content_margin_left = 26
	s.content_margin_right = 26
	s.content_margin_top = 12
	s.content_margin_bottom = 12
	if sombra:
		s.shadow_color = SOMBRA
		s.shadow_size = 0
		s.shadow_offset = Vector2(0, 5)
	return s


static func tema() -> Theme:
	if _tema:
		return _tema
	var t := Theme.new()
	t.default_font = fonte()
	t.default_font_size = 26
	# botão padrão = secundário (grafite com borda creme)
	var tipos := {
		"Button": [GRAFITE, GRAFITE_CLARO, GRAFITE_ESCURO],
		"BotaoPrimario": [VERMELHO, VERMELHO.lightened(0.12), VERMELHO_ESCURO],
	}
	for tipo in tipos:
		var cores: Array = tipos[tipo]
		if tipo != "Button":
			t.set_type_variation(tipo, "Button")
		t.set_stylebox("normal", tipo, _caixa(cores[0], CREME, 3, 16))
		t.set_stylebox("hover", tipo, _caixa(cores[1], CREME, 3, 16))
		t.set_stylebox("pressed", tipo, _caixa(cores[2], AMBAR, 3, 16))
		t.set_stylebox("focus", tipo, StyleBoxEmpty.new())
		var dis := _caixa(cores[0].darkened(0.35), CREME.darkened(0.5), 3, 16)
		t.set_stylebox("disabled", tipo, dis)
		t.set_color("font_color", tipo, CREME)
		t.set_color("font_hover_color", tipo, CREME)
		t.set_color("font_pressed_color", tipo, CREME)
		t.set_color("font_focus_color", tipo, CREME)
		t.set_color("font_disabled_color", tipo, CREME.darkened(0.45))
		t.set_color("font_outline_color", tipo, GRAFITE_ESCURO)
		t.set_constant("outline_size", tipo, 0)
	# cartões selecionáveis (seleção de personagem): grafite, borda âmbar quando marcados
	t.set_type_variation("Cartao", "Button")
	t.set_stylebox("normal", "Cartao", _caixa(GRAFITE, CREME.darkened(0.35), 3, 16))
	t.set_stylebox("hover", "Cartao", _caixa(GRAFITE_CLARO, CREME, 3, 16))
	t.set_stylebox("pressed", "Cartao", _caixa(GRAFITE_CLARO, AMBAR, 5, 16))
	t.set_stylebox("hover_pressed", "Cartao", _caixa(GRAFITE_CLARO, AMBAR, 5, 16))
	t.set_stylebox("focus", "Cartao", StyleBoxEmpty.new())
	t.set_color("font_color", "Cartao", CREME)
	# painel
	var p := _caixa(GRAFITE, CREME, 3, 18)
	p.content_margin_left = 30
	p.content_margin_right = 30
	p.content_margin_top = 24
	p.content_margin_bottom = 26
	t.set_stylebox("panel", "PanelContainer", p)
	# textos
	t.set_color("font_color", "Label", CREME)
	t.set_color("font_outline_color", "Label", GRAFITE_ESCURO)
	t.set_constant("outline_size", "Label", 6)
	# campo de texto (IP) e controle deslizante
	var campo := _caixa(GRAFITE_ESCURO, CREME, 2, 10, false)
	t.set_stylebox("normal", "LineEdit", campo)
	t.set_stylebox("focus", "LineEdit", _caixa(GRAFITE_ESCURO, AMBAR, 2, 10, false))
	t.set_color("font_color", "LineEdit", CREME)
	t.set_color("font_placeholder_color", "LineEdit", CREME.darkened(0.45))
	var trilho := _caixa(GRAFITE_ESCURO, CREME.darkened(0.4), 2, 6, false)
	trilho.content_margin_top = 6
	trilho.content_margin_bottom = 6
	t.set_stylebox("slider", "HSlider", trilho)
	var cheio := _caixa(AMBAR, AMBAR, 0, 6, false)
	cheio.content_margin_top = 6
	cheio.content_margin_bottom = 6
	t.set_stylebox("grabber_area", "HSlider", cheio)
	t.set_stylebox("grabber_area_highlight", "HSlider", cheio)
	t.set_icon("grabber", "HSlider", _textura_pegador(CREME))
	t.set_icon("grabber_highlight", "HSlider", _textura_pegador(AMBAR))
	_tema = t
	return t


static func _textura_pegador(cor: Color) -> Texture2D:
	var img := Image.create(30, 30, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var pts := octogono(Vector2(15, 15), 13)
	for y in 30:
		for x in 30:
			if Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), pts):
				img.set_pixel(x, y, cor)
	return ImageTexture.create_from_image(img)


# ------------------------------------------------------------------ margens seguras

## Margens da área segura (recortes, barras do sistema) em unidades do viewport: x=esq, y=topo, z=dir, w=baixo.
static func margens_seguras(vp: Viewport) -> Vector4:
	var tam := vp.get_visible_rect().size
	if OS.has_feature("web"):
		var j = JavaScriptBridge.eval("""(function(){
			var d=document.getElementById('pvpx-safe');
			if(!d){d=document.createElement('div');d.id='pvpx-safe';
			d.style.cssText='position:fixed;left:0;top:0;width:0;height:0;visibility:hidden;padding:env(safe-area-inset-top) env(safe-area-inset-right) env(safe-area-inset-bottom) env(safe-area-inset-left)';
			document.body.appendChild(d);}
			var s=getComputedStyle(d);
			return [parseFloat(s.paddingLeft)||0,parseFloat(s.paddingTop)||0,parseFloat(s.paddingRight)||0,parseFloat(s.paddingBottom)||0,window.innerWidth,window.innerHeight].join(',');
		})()""", true)
		if typeof(j) == TYPE_STRING:
			var v := String(j).split(",")
			if v.size() == 6 and float(v[4]) > 0.0:
				var kx := tam.x / float(v[4])
				var ky := tam.y / float(v[5])
				return Vector4(float(v[0]) * kx, float(v[1]) * ky, float(v[2]) * kx, float(v[3]) * ky)
		return Vector4.ZERO
	var seguro := DisplayServer.get_display_safe_area()
	var tela := DisplayServer.screen_get_size()
	var janela := DisplayServer.window_get_size()
	if seguro.size.x <= 0 or janela != tela:
		return Vector4.ZERO
	var k := tam / Vector2(janela)
	return Vector4(seguro.position.x * k.x, seguro.position.y * k.y,
		(tela.x - seguro.end.x) * k.x, (tela.y - seguro.end.y) * k.y)
