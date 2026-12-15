class_name Vfx
extends RefCounted
## Efeitos visuais com o plugin Effekseer (addons/effekseer). Se a extensão não estiver disponível
## (ex.: build sem suporte a extensões), todas as chamadas viram "nada acontece".

const DIR := "res://efeitos/efk/"
## nome → [arquivo, escala, cor, deslocamento_y]
const EFEITOS := {
	"flecha_acerto": ["sample-material2/ToonHit", 0.12, Color(1.0, 0.95, 0.8), 0.0],
	"flecha_parede": ["sample-material2/ToonHit", 0.08, Color(0.8, 0.85, 1.0), 0.0],
	"flecha_rastro": ["samples/Laser03", 0.12, Color(0.8, 1.0, 0.8), 0.0],
	"adaga_corte": ["samples/Simple_Ribbon_Sword", 1.0, Color(0.9, 1.0, 0.9), 0.0],
	"salto_inicio": ["samples/Simple_Distortion", 0.1, Color(0.7, 1.0, 0.7), 0.05],
	"salto_pouso": ["samples/Simple_Distortion", 0.2, Color(0.7, 1.0, 0.7), 0.05],
	"chuva_zona": ["samples/Simple_Ring_Shape2", 1.0, Color(1.0, 0.5, 0.4), 0.0],
	"chuva_impacto": ["sample-material2/ToonHit", 0.1, Color(1.0, 0.9, 0.6), 0.0],
	"saru_impacto": ["sample-material2/ToonHit", 0.09, Color(1.0, 0.85, 0.55), 0.0],
	"saru_impacto_forte": ["sample-material2/ToonHit", 0.15, Color(1.0, 0.7, 0.35), 0.0],
	"saru_bloqueio": ["sample-material2/ToonHit", 0.07, Color(0.75, 0.9, 1.0), 0.0],
	"saru_ult": ["sample-material2/ToonHit", 0.22, Color(1.0, 0.65, 0.3), 0.0],
}
static var _cache := {}
static var _ok := -1


static func disponivel() -> bool:
	if _ok < 0:
		_ok = 1 if ClassDB.class_exists("EffekseerEmitter3D") else 0
	return _ok == 1


static func _carregar(arquivo: String) -> Resource:
	if not _cache.has(arquivo):
		_cache[arquivo] = load(DIR + arquivo + ".efkefc")
	return _cache[arquivo]


## Cria o emissor (não toca). dir: direção para onde o efeito aponta (−Z do nó).
static func _criar(nome: String, escala_extra: float) -> Node3D:
	if not disponivel() or not EFEITOS.has(nome):
		return null
	var cfg: Array = EFEITOS[nome]
	var res := _carregar(cfg[0])
	if res == null:
		return null
	var em: Node3D = ClassDB.instantiate("EffekseerEmitter3D")
	em.set("effect", res)
	em.set("color", cfg[2])
	em.scale = Vector3.ONE * float(cfg[1]) * escala_extra
	return em


## Toca uma vez numa posição do mundo e some sozinho.
static func tocar(pai: Node, nome: String, pos: Vector3, dir := Vector3.ZERO, escala := 1.0) -> Node3D:
	var em := _criar(nome, escala)
	if em == null:
		return null
	em.set("autofree", true)
	pai.add_child(em)
	em.global_position = pos + Vector3.UP * float(EFEITOS[nome][3])
	if dir.length() > 0.01:
		em.look_at(em.global_position + dir, Vector3.UP)
	em.call("play")
	return em


## Efeito em laço preso a um nó (rastro de flecha etc.).
static func anexar(no: Node3D, nome: String, escala := 1.0) -> Node3D:
	var em := _criar(nome, escala)
	if em == null:
		return null
	em.set("autofree", false)
	no.add_child(em)
	em.call("play")
	return em
