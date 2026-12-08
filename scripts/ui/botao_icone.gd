class_name BotaoIcone
extends BaseButton
## Botão octogonal com ícone de traço grosso (engrenagem, pausa, fechar...). Usa TemaUI.

var icone := "engrenagem"
var cor_fundo := TemaUI.GRAFITE
var _aperto := 0.0


static func criar(nome_icone: String, lado := 64.0, fundo := TemaUI.GRAFITE) -> BotaoIcone:
	var b := BotaoIcone.new()
	b.icone = nome_icone
	b.cor_fundo = fundo
	b.custom_minimum_size = Vector2(lado, lado)
	b.size = Vector2(lado, lado)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return b


func _ready() -> void:
	button_down.connect(func(): _aperto = 0.15; queue_redraw())


func _process(dt: float) -> void:
	if _aperto > 0.0:
		_aperto = maxf(0.0, _aperto - dt)
		queue_redraw()


func _draw() -> void:
	var r := minf(size.x, size.y) * 0.5
	var c := size * 0.5
	var k := 1.0 - 0.08 * (_aperto / 0.15)
	var fundo := cor_fundo.lightened(0.12) if (is_hovered() or _aperto > 0.0) else cor_fundo
	TemaUI.octogono_botao(self, c, r * k, fundo, TemaUI.CREME, maxf(2.0, r * 0.07))
	Icones.desenhar(self, icone, c, r * 1.05 * k, TemaUI.CREME)
