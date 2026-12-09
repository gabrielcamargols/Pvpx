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
static var _inst: BotaoTelaCheia
var _fixo := false            # true = uma tela escolheu a posição (colocar); false = canto superior direito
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


static func instancia() -> BotaoTelaCheia:
	return _inst


func _enter_tree() -> void:
	_inst = self


## Coloca o botão centrado em `centro`, com lado `lado` (cada tela decide onde ele fica).
func colocar(centro: Vector2, lado: float) -> void:
	visible = true
	_fixo = true
	size = Vector2(lado, lado)
	position = centro - size * 0.5
	_atualizar_area()


## Volta ao canto superior direito (respeitando as margens seguras).
func padrao() -> void:
	visible = true
	_fixo = false
	_posicionar()


## Some durante a luta no PC (cursor preso; a HUD do PC não tem botões flutuantes).
func esconder() -> void:
	visible = false
	area = Rect2()
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.pvpxBotaoTC = {x: 0, y: 0, w: 0, h: 0};", true)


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
	if not visible:
		return
	if _fixo:
		_atualizar_area()
		return
	var vp := get_viewport_rect().size
	var s := _escala()
	var m := TemaUI.margens_seguras(get_viewport())
	size = Vector2(LADO, LADO) * s
	position = Vector2(vp.x - size.x - maxf(MARGEM * s, m.z + 6.0 * s), maxf(MARGEM * s, m.y + 6.0 * s))
	_atualizar_area()


func _atualizar_area() -> void:
	var vp := get_viewport_rect().size
	var s := _escala()
	area = Rect2(position, size).grow(4.0 * s)
	queue_redraw()
	if OS.has_feature("web") and vp.x > 0.0:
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
	# octógono do tema com o ícone de quadrado (vazado = janela; preenchido = em tela cheia)
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5
	TemaUI.octogono_botao(self, c, r, TemaUI.GRAFITE, TemaUI.CREME, maxf(2.0, r * 0.07))
	Icones.desenhar(self, "tela_cheia_ativa" if _ativo else "tela_cheia", c, r * 0.95, TemaUI.CREME)
