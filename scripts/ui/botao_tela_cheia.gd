class_name BotaoTelaCheia
extends Control
## Botão de tela cheia (ícone de quadrado) no canto superior direito, em todas as telas.
##
## Navegador: o pedido de tela cheia só é aceito DENTRO do evento de toque/clique do navegador,
## e o Godot processa o toque um quadro depois. Por isso, na web, o toque no botão é tratado por
## um pequeno trecho de JavaScript (instalado aqui), que recebe do Godot a área do botão.
## Ao entrar em tela cheia no celular, também tenta travar a orientação em paisagem.
## App (PC/Android): alterna o modo da janela pelo DisplayServer.

const LADO := 46.0            # tamanho do botão (em unidades da tela de 720 de altura)
const MARGEM := 12.0

static var area := Rect2()    # área do botão em coordenadas do viewport (os controles de toque a ignoram)
var _ativo := false
var _fonte: Font

const JS_INSTALAR := """
(function () {
	if (window.__pvpxTelaCheia) { return; }
	window.__pvpxTelaCheia = true;
	window.pvpxBotaoTC = {x: 0, y: 0, w: 0, h: 0};   // frações do canvas (0..1)
	function noBotao(cx, cy) {
		var c = document.getElementById('canvas');
		if (!c) { return false; }
		var r = c.getBoundingClientRect();
		var b = window.pvpxBotaoTC;
		var x = (cx - r.left) / r.width, y = (cy - r.top) / r.height;
		return x >= b.x && x <= b.x + b.w && y >= b.y && y <= b.y + b.h;
	}
	function emTelaCheia() { return !!(document.fullscreenElement || document.webkitFullscreenElement); }
	window.pvpxEmTelaCheia = emTelaCheia;
	function alternar() {
		var d = document, el = d.documentElement;
		if (!emTelaCheia()) {
			var pedir = el.requestFullscreen || el.webkitRequestFullscreen;
			if (!pedir) { return; }
			var p = pedir.call(el, {navigationUI: 'hide'});
			var travar = function () {
				if (screen.orientation && screen.orientation.lock) { screen.orientation.lock('landscape').catch(function () {}); }
			};
			if (p && p.then) { p.then(travar).catch(function () {}); } else { travar(); }
		} else {
			var sair = d.exitFullscreen || d.webkitExitFullscreen;
			if (sair) { sair.call(d); }
		}
	}
	document.addEventListener('pointerup', function (e) {
		if (noBotao(e.clientX, e.clientY)) { alternar(); }
	}, true);
})();
"""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_fonte = ThemeDB.fallback_font
	if OS.has_feature("web"):
		JavaScriptBridge.eval(JS_INSTALAR, true)
	get_viewport().size_changed.connect(_posicionar)
	_posicionar()


func _escala() -> float:
	return clampf(get_viewport_rect().size.y / 720.0, 0.6, 2.0)


func _posicionar() -> void:
	var vp := get_viewport_rect().size
	var s := _escala()
	size = Vector2(LADO, LADO) * s
	position = Vector2(vp.x - size.x - MARGEM * s, MARGEM * s)
	area = Rect2(position, size).grow(4.0 * s)
	if OS.has_feature("web"):
		var r := Rect2(area.position / vp, area.size / vp)
		JavaScriptBridge.eval("window.pvpxBotaoTC = {x: %f, y: %f, w: %f, h: %f};" % [r.position.x, r.position.y, r.size.x, r.size.y], true)
	queue_redraw()


func _process(_dt: float) -> void:
	var agora := _em_tela_cheia()
	if agora != _ativo:
		_ativo = agora
		queue_redraw()


func _em_tela_cheia() -> bool:
	if OS.has_feature("web"):
		# o navegador devolve 1/0 (número), não true/false
		var r = JavaScriptBridge.eval("(window.pvpxEmTelaCheia && window.pvpxEmTelaCheia()) ? 1 : 0", true)
		return r != null and int(r) != 0
	var m := DisplayServer.window_get_mode()
	return m == DisplayServer.WINDOW_MODE_FULLSCREEN or m == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


func _gui_input(ev: InputEvent) -> void:
	var solto: bool = (ev is InputEventMouseButton and not ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT) \
		or (ev is InputEventScreenTouch and not ev.pressed)
	if not solto:
		return
	accept_event()
	if OS.has_feature("web"):
		return   # na web quem alterna é o JavaScript, dentro do próprio toque do navegador
	var cheia := _em_tela_cheia()
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if cheia else DisplayServer.WINDOW_MODE_FULLSCREEN)


func _draw() -> void:
	var s := _escala()
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color(0.05, 0.04, 0.08, 0.55))
	var m := 11.0 * s
	var q := r.grow(-m)
	if _ativo:
		# em tela cheia: quadrado menor, preenchido (toque para sair)
		var q2 := q.grow(-3.0 * s)
		draw_rect(q2, Color(1, 1, 1, 0.9))
	else:
		draw_rect(q, Color(1, 1, 1, 0.95), false, 3.0 * s)
