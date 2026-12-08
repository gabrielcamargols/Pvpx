class_name VisualBase
extends Node3D
## Base dos modelos dos personagens. O Lutador chama animar() todo frame.
## Um modelo final pode estender esta classe e tocar um AnimationPlayer em animar().
## Convenção: o personagem olha para -Z, pés em y = 0.

const PI_2 := PI * 0.5
var lutador: Lutador
var _flash := 0.0
var _malhas: Array[GeometryInstance3D] = []
static var _mat_flash: StandardMaterial3D
var tempo := 0.0


func configurar(l: Lutador) -> void:
	lutador = l


func _coletar(n: Node) -> void:
	if n is GeometryInstance3D:
		_malhas.append(n)
	for c in n.get_children():
		_coletar(c)


var _transp := 0.0

func transparencia(v: float) -> void:
	if is_equal_approx(v, _transp):
		return
	_transp = v
	# GeometryInstance3D.transparency não teve efeito no renderizador Mobile com estes materiais;
	# então o modelo é escondido enquanto a câmera estiver dentro dele.
	visible = v < 0.5


## Pisca branco ao receber dano.
func piscar() -> void:
	_flash = 0.12


func _process(dt: float) -> void:
	tempo += dt
	if lutador == null:
		return
	if _malhas.is_empty():
		_coletar(self)
	if _mat_flash == null:
		_mat_flash = StandardMaterial3D.new()
		_mat_flash.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat_flash.albedo_color = Color(1, 1, 1, 0.75)
		_mat_flash.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var antes := _flash > 0.0
	_flash -= dt
	if lutador.hit_t > 0.1 and _flash <= 0.0:
		_flash = 0.12
	if (_flash > 0.0) != antes:
		for m in _malhas:
			if is_instance_valid(m) and m is MeshInstance3D:
				(m as MeshInstance3D).material_overlay = _mat_flash if _flash > 0.0 else null
	animar(dt)


## Sobrescreva. Leia lutador.acao, lutador.acao_t, lutador.fase, lutador.velocidade_vis etc.
func animar(_dt: float) -> void:
	pass


## Utilitários
func suave(a: float, b: float, t: float) -> float:
	return lerpf(a, b, clampf(t, 0.0, 1.0))


func prog(t: float, ini: float, fim: float) -> float:
	if fim <= ini:
		return 1.0 if t >= ini else 0.0
	return clampf((t - ini) / (fim - ini), 0.0, 1.0)


func pivo(pai: Node3D, nome: String, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = nome
	n.position = pos
	pai.add_child(n)
	return n
