class_name FiltroPixel
extends CanvasLayer
## Filtro de pixel (teste de estilo): a cena 3D é redesenhada em blocos grandes, como se o jogo
## rodasse numa resolução baixa e fosse ampliado sem suavizar. Fica abaixo da HUD e dos menus,
## que continuam nítidos. A grade é definida em "pixels na altura da tela", então o efeito é o mesmo
## em 720p, 1080p ou 4K. Ajuste em Configurações → Vídeo → Filtro de pixel (0 = desligado).

const SHADER := """
shader_type canvas_item;
uniform sampler2D tela : hint_screen_texture, filter_nearest;
uniform float altura = 240.0;   // pixels na altura da tela
uniform float niveis = 0.0;     // cores por canal (0 = sem redução)
void fragment() {
	vec2 tam_tela = 1.0 / SCREEN_PIXEL_SIZE;
	vec2 grade = vec2(altura * tam_tela.x / tam_tela.y, altura);
	vec2 uv = (floor(SCREEN_UV * grade) + 0.5) / grade;
	vec3 c = textureLod(tela, uv, 0.0).rgb;
	if (niveis > 0.0) {
		c = floor(c * niveis + 0.5) / niveis;
	}
	COLOR = vec4(c, 1.0);
}
"""

var _rect: ColorRect
var _mat: ShaderMaterial


func _ready() -> void:
	layer = 1                      # acima do 3D, abaixo da HUD (10) e do botão de tela cheia (20)
	_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER
	_mat.shader = sh
	_rect = ColorRect.new()
	_rect.name = "FiltroPixel"
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.material = _mat
	add_child(_rect)
	atualizar()


func atualizar() -> void:
	var alt := int(Jogo.args.get("pixel", Jogo.pixel_altura))
	visible = alt > 0
	_mat.set_shader_parameter("altura", float(maxi(alt, 1)))
	_mat.set_shader_parameter("niveis", float(Jogo.pixel_niveis))
