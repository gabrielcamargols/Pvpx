class_name MolasTanuki
extends SkeletonModifier3D
## Pose das Botas com Mola por cima do clipe do Tanuki. Roda depois da animação e só soma rotações
## nas pernas, nos pés, na mochila e na cauda. Os clipes animam todos esses ossos, então a soma não acumula.
## Fases vêm do Lutador (acao "Botas_Mola"; fase "preparo", "arrancada", "ricochete", "freada"). A fase
## "ricochete" é sincronizada pela rede, por isso a pose de rebote acompanha o contato em todos os clientes.

## Nomes lógicos → ossos do rig Meshy (D = lado -X do jogo, que é +X do modelo; o modelo é virado 180°).
## O modelo novo não tem mochila nem cauda (ossos ausentes são ignorados).
const OSSO := {"DCoxa": "Bone_007", "DCanela": "Bone_006", "DPe": "Bone_005", "ECoxa": "Bone_011", "ECanela": "Bone_010",
	"EPe": "Bone_009", "Mochila": "", "Cauda": ""}
## Eixo de dobra: o +X do jogo, que no espaço do modelo (virado 180° em Y) é -X.
const EIXO_MODELO := Vector3(-1.0, 0.0, 0.0)
const NOMES := ["DCoxa", "DCanela", "DPe", "ECoxa", "ECanela", "EPe", "Mochila", "Cauda"]

var lutador: Lutador
var _ossos := {}
var _eixos := {}
var _ang := {"Mochila": 0.0, "Cauda": 0.0}
var _vel := {"Mochila": 0.0, "Cauda": 0.0}


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or lutador == null:
		return
	if _ossos.is_empty():
		for n in NOMES:
			var i := sk.find_bone(OSSO[n]) if OSSO[n] != "" else -1
			_ossos[n] = i
			if i >= 0:
				# eixo no espaço local do osso, a partir da orientação de repouso
				var g := sk.get_bone_global_rest(i).basis.get_rotation_quaternion()
				_eixos[n] = g.inverse() * EIXO_MODELO
	var botas := lutador.acao == "Botas_Mola"
	var h: Habilidade = lutador.kit.h3
	var flex := 0.0       # joelhos dobrados na compressão (positivo = dobra)
	var pulso := 0.0      # extensão das molas no rebote (positivo = estende)
	var pisada := 0.0     # apoio do pé no rebote
	var passo := 0.0      # passo curto da freada
	var lean := 0.0       # inclinação da mochila e da cauda pelo movimento
	if botas:
		lean = clampf(lutador.velocidade_vis, 0.0, 1.5) * 0.35
		match lutador.fase:
			"preparo":
				flex = clampf(lutador.acao_t / maxf(h.preparo, 0.001), 0.0, 1.0) * 0.75
			"ricochete":
				var tr: float = lutador._t_fase()
				pulso = exp(-8.0 * tr) + 0.6 * exp(-10.0 * maxf(tr - 0.06, 0.0)) * float(tr > 0.06)
				pisada = exp(-12.0 * tr)
			"freada":
				var k := clampf(lutador._t_fase() / Lutador.BOTAS_FREADA, 0.0, 1.0)
				passo = sin(PI * k)
	# mochila e cauda seguem com atraso (mola amortecida)
	for n in ["Mochila", "Cauda"]:
		var alvo := lean * (1.0 if n == "Mochila" else 1.6)
		var v: float = _vel[n] + ((alvo - float(_ang[n])) * 70.0 - float(_vel[n]) * 9.0) * delta
		_vel[n] = v
		_ang[n] = float(_ang[n]) + v * delta
	_girar(sk, "DCanela", flex * 0.8 - pulso * 0.5)
	_girar(sk, "ECanela", flex * 0.8 - pulso * 0.5)
	_girar(sk, "DCoxa", flex * 0.4 + passo * 0.35 - pulso * 0.2)
	_girar(sk, "ECoxa", flex * 0.4 - passo * 0.35 - pulso * 0.2)
	_girar(sk, "DPe", -pisada * 0.35)
	_girar(sk, "EPe", -pisada * 0.35)
	_girar(sk, "Mochila", float(_ang["Mochila"]))
	_girar(sk, "Cauda", float(_ang["Cauda"]))


func _girar(sk: Skeleton3D, nome: String, angulo: float) -> void:
	var i: int = _ossos[nome]
	if i < 0 or is_zero_approx(angulo):
		return
	var q := sk.get_bone_pose_rotation(i)
	sk.set_bone_pose_rotation(i, q * Quaternion(_eixos[nome], angulo))
