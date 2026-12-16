class_name HudCombate
extends Control
## Base das duas HUDs de combate: toque (ControlesToque) e PC (ControlesPC).
##
## Aqui fica tudo o que não depende de onde vem o comando:
##   • as ações internas (apertar): básico, 3 habilidades, ultimate, elemento do Golem e pausa,
##     com os modos do Golem (fortificar) e do Arqueiro (mirar a Chuva);
##   • preencher(): entrega movimento, câmera, mira e ações ao lutador local a cada quadro de física;
##   • recargas, brilho de "ficou pronta", vida animada, mira central e as placas dos lutadores.
## As subclasses só leem a origem dos comandos (toque ou teclado/mouse) e desenham o próprio layout.

signal sair_pedido

const CORES_ELEM := [Color.WHITE, Color("f0a020"), Color("4aa0ff"), Color("30e0e0"), Color("ff3a20")]
const NOMES_ELEM := ["", "TERRA", "AR", "ÁGUA", "FOGO"]
const BLOQUEIO_AO_APARECER := 0.3   # s ignorando comandos logo após a HUD voltar (ex.: clique da revanche)

## Ações internas (índices dos botões e dos bits de Lutador.Entrada.pressionado).
const BASICO := 0
const ULTIMATE := 4
const ELEMENTO := 5
const PAUSA := 6

var partida: Partida
var _pendente := 0
var _cam_delta := Vector2.ZERO
var _flash := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var _negado := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var _pronto := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]      # brilho "ficou pronta"
var _cd_ant := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var modo_elemento := false
var mirando_chuva := false
var _vida_vis := [1.0, 1.0]
var _bloqueio := 0.0
var _visivel_ant := false
var _L := {}                     # layout calculado
var _tamanho_layout := Vector2.ZERO
var _t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Volta ao estado inicial (revanche): recargas, modos e barras.
func resetar() -> void:
	_cam_delta = Vector2.ZERO
	_pendente = 0
	modo_elemento = false
	mirando_chuva = false
	_vida_vis = [1.0, 1.0]
	for i in _pronto.size():
		_pronto[i] = 0.0
		_cd_ant[i] = 0.0
	_bloqueio = BLOQUEIO_AO_APARECER
	_limpar_fonte()


# ------------------------------------------------------------------ ganchos das subclasses

## Movimento pedido pelo jogador: x = direita, y = frente (relativo à câmera), comprimento ≤ 1.
func _movimento() -> Vector2:
	return Vector2.ZERO


## Solta dedos/teclas guardados (fim de partida, revanche).
func _limpar_fonte() -> void:
	pass


func _calcular_layout() -> void:
	_tamanho_layout = size


func _atualizar(_dt: float) -> void:
	pass


func _ao_esconder() -> void:
	pass


func _ao_aparecer() -> void:
	pass


# ------------------------------------------------------------------ ações internas

## O jogador pediu a ação `b` (mesmo caminho para toque, teclado e mouse).
func apertar(b: int) -> void:
	var l := partida.lutador_local()
	if b == PAUSA:
		_flash[PAUSA] = 0.15
		sair_pedido.emit()
		return
	if b == ELEMENTO:
		if l.kit.id != "golem":
			return
		if l.cd_fortificar > 0.0:
			_negado[ELEMENTO] = 0.25
		else:
			modo_elemento = not modo_elemento
			_flash[ELEMENTO] = 0.15
		return
	if modo_elemento and b >= 1:
		# fortificar ≠ usar: este comando só ativa o elemento
		_pendente |= 1 << (Lutador.BIT_FORTIFICAR + b - 1)
		modo_elemento = false
		_flash[b] = 0.2
		return
	modo_elemento = false
	if l.kit.id == "arqueiro" and b == ULTIMATE:
		if l.cd[ULTIMATE] > 0.0 or l.acao != "":
			_negado[ULTIMATE] = 0.25
			return
		if not mirando_chuva:
			mirando_chuva = true
			_flash[ULTIMATE] = 0.15
			return
		mirando_chuva = false
	elif b == BASICO and mirando_chuva:
		mirando_chuva = false
		return
	if l.cd[b] > 0.0 or l.morto:
		_negado[b] = 0.25
	else:
		_flash[b] = 0.18
	_pendente |= 1 << b


## Desfaz um modo pendente (Chuva mirando, elemento escolhendo). true se havia algum.
func cancelar_modo() -> bool:
	var havia := mirando_chuva or modo_elemento
	mirando_chuva = false
	modo_elemento = false
	return havia


## Saru — Ritmo Marcial: cinco marcas sobre o botão do básico (acesas = acúmulos) e um arco fino com o tempo
## que falta para expirar. Só aparece com pelo menos um acúmulo.
func _desenhar_ritmo(c: Vector2, r: float, s: float, l: Lutador, texto_ao_lado := false) -> void:
	if l.ritmo <= 0:
		return
	var P := SaruCombate.par(l)
	var raio := r + 14.0 * s
	for i in P.ritmo_max:
		var a := deg_to_rad(-90.0 + (float(i) - (P.ritmo_max - 1) * 0.5) * 16.0)
		var p := c + Vector2(cos(a), sin(a)) * raio
		var aceso := i < l.ritmo
		draw_circle(p, 5.5 * s, TemaUI.GRAFITE_ESCURO)
		draw_circle(p, 4.0 * s, TemaUI.AMBAR if aceso else Color(TemaUI.CREME, 0.25))
	var frac := clampf(l.ritmo_t / P.ritmo_expira, 0.0, 1.0)
	var a0 := deg_to_rad(-90.0 - 2.0 * 16.0 - 8.0)
	var a1 := deg_to_rad(-90.0 + 2.0 * 16.0 + 8.0)
	draw_arc(c, raio + 9.0 * s, a0, lerpf(a0, a1, frac), 16, Color(TemaUI.AMBAR, 0.85), 2.5 * s, true)
	var pos_txt := c + (Vector2(-r - 24.0 * s, -r * 0.55) if texto_ao_lado else Vector2(0, -raio - 24.0 * s))
	TemaUI.texto(self, pos_txt, "+%d%%" % roundi(P.ritmo_por_acumulo * 100.0 * l.ritmo),
		int(15.0 * s), TemaUI.AMBAR, true)


## Assistência de mira: com o oponente visível, sem parede nem fumaça no caminho e perto do centro da tela
## (cone que abre de perto: ±40° colado, ±15° de longe), os golpes e tiros vão nele. Desligável nas configurações.
const ASSIST_ALCANCE := 25.0

static func assistir_mira(e: Lutador.Entrada, p: Partida, l: Lutador) -> void:
	if not Jogo.assistencia_mira or l == null:
		return
	var o := l.oponente
	if o == null or o.morto or l.morto:
		return
	var d := o.global_position - l.global_position
	d.y = 0.0
	var dist := d.length()
	if dist > ASSIST_ALCANCE or dist < 0.01:
		return
	var yaw_o := atan2(-d.x, -d.z)
	var limite := clampf(atan2(2.5, dist), deg_to_rad(15.0), deg_to_rad(40.0))
	if absf(angle_difference(e.yaw_mira, yaw_o)) > limite:
		return
	if ObjetoTanuki.bloqueia(l.centro(), o.centro()) or not l.linha_de_visao(o):
		return
	e.yaw_mira = yaw_o
	if l.kit.id == "tanuki":
		e.mira = o.centro()


## Compatibilidade com o nome antigo (testes e cenários).
func _apertar(b: int) -> void:
	apertar(b)


## Chamado pela partida a cada frame de física para o lutador local.
func preencher(e: Lutador.Entrada, p: Partida) -> void:
	e.mover = _movimento()
	e.yaw_camera = p.cam_yaw
	if p.lutador_local().kit.id=="tanuki":e.mira=p.ponto_da_mira()
	e.yaw_mira = p.yaw_da_mira()     # mira fixa no centro da tela
	var l := p.lutador_local()
	assistir_mira(e, p, l)
	if mirando_chuva or (_pendente & (1 << ULTIMATE) and l.kit.id == "arqueiro"):
		e.mira = p.ponto_mira(l.kit.h4.alcance)
	e.pressionado |= _pendente
	_pendente = 0


func _process(dt: float) -> void:
	if partida == null:
		return
	_t += dt
	# fim de partida: HUD escondida e controles desligados (o painel de resultado fica sozinho)
	visible = not partida.acabou
	if not visible:
		_limpar_fonte()
		_cam_delta = Vector2.ZERO
		_pendente = 0
		mirando_chuva = false
		modo_elemento = false
		partida.mostrar_mira(false, Vector3.ZERO, 1.0)
		if _visivel_ant:
			_ao_esconder()
		_visivel_ant = false
		return
	if not _visivel_ant:
		_visivel_ant = true
		_bloqueio = BLOQUEIO_AO_APARECER
		_tamanho_layout = Vector2.ZERO
		_ao_aparecer()
	_bloqueio = maxf(0.0, _bloqueio - dt)
	_atualizar(dt)
	if size != _tamanho_layout:
		_calcular_layout()
	if _cam_delta != Vector2.ZERO:
		partida.girar_camera(_cam_delta)
		_cam_delta = Vector2.ZERO
	for i in _flash.size():
		_flash[i] = maxf(0.0, _flash[i] - dt)
		_negado[i] = maxf(0.0, _negado[i] - dt)
	var l := partida.lutador_local()
	for i in 5:
		if _cd_ant[i] > 0.0 and l.cd[i] <= 0.0:
			_pronto[i] = 0.45          # acabou de ficar pronta
		_cd_ant[i] = l.cd[i]
		_pronto[i] = maxf(0.0, _pronto[i] - dt)
	if mirando_chuva and (l.cd[ULTIMATE] > 0.0 or l.morto):
		mirando_chuva = false
	partida.mostrar_mira(mirando_chuva, partida.ponto_mira(l.kit.h4.alcance), l.kit.h4.raio)
	for i in 2:
		var lu := partida.lutadores[i]
		_vida_vis[i] = lerpf(_vida_vis[i], lu.vida / lu.kit.vida, minf(1.0, 5.0 * dt))
	queue_redraw()


# ------------------------------------------------------------------ desenho comum

## Mira fixa no centro da área jogável (o centro da câmera): quatro traços grossos com contorno
## escuro, legível sobre céu claro e chão. Vermelha sobre o oponente; âmbar mirando a Chuva.
## `k` encolhe a mira (o PC usa uma mira mais discreta).
func _desenhar_mira(s: float, k := 1.0) -> void:
	var c := size * 0.5
	var cor := TemaUI.CREME
	if mirando_chuva:
		cor = TemaUI.AMBAR
	elif partida.mira_no_oponente:
		cor = TemaUI.VERMELHO
	s *= k
	var vao := 9.0 * s
	var comp := 15.0 * s
	var esp := 4.0 * s
	for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		var a: Vector2 = c + d * vao
		var b: Vector2 = c + d * (vao + comp)
		draw_line(a - d * 1.5 * s, b + d * 1.5 * s, Color(TemaUI.GRAFITE_ESCURO, 0.85), esp + 3.0 * s)
		draw_line(a, b, cor, esp)
	draw_circle(c, 4.0 * s, Color(TemaUI.GRAFITE_ESCURO, 0.85))
	draw_circle(c, 2.4 * s, cor)


## Retrato, nome, vida e estados de cada lutador nos cantos de cima. Usa do layout:
## ml, mr, mt, retrato, barra_larg, barra_alt.
func _desenhar_lutadores(s: float) -> void:
	for i in 2:
		var lu := partida.lutadores[i]
		var meu := i == partida.local_idx
		var direita := i == 1
		var cor := TemaUI.TURQUESA if meu else TemaUI.AMBAR
		var rt: float = _L["retrato"]
		var bl: float = _L["barra_larg"]
		var ba: float = _L["barra_alt"]
		var mx: float = _L["ml"] if not direita else size.x - float(_L["mr"]) - rt
		var my: float = _L["mt"]
		# placa atrás de nome + barra
		var placa_x := mx + rt - 10.0 * s if not direita else mx - bl - 26.0 * s
		var placa := Rect2(Vector2(placa_x, my + 10.0 * s), Vector2(bl + 36.0 * s, rt - 22.0 * s))
		TemaUI.painel(self, placa, Color(TemaUI.GRAFITE, 0.92), TemaUI.CREME, 2.5 * s, 12.0 * s)
		# retrato
		var rr := Rect2(Vector2(mx, my), Vector2(rt, rt))
		TemaUI.painel(self, rr, TemaUI.GRAFITE_CLARO, TemaUI.CREME, 3.0 * s, 16.0 * s)
		var tex := Retratos.textura(lu.kit.id)
		if tex:
			draw_texture_rect(tex, rr.grow(-6.0 * s), false)
		if lu.morto:
			draw_colored_polygon(TemaUI.chanfrado(rr.grow(-3.0 * s), 14.0 * s), Color(0, 0, 0, 0.55))
		# nome
		var nome := lu.kit.nome
		var tn := int(22.0 * s)
		var ny := my + 26.0 * s
		if not direita:
			TemaUI.texto(self, Vector2(placa.position.x + 26.0 * s, ny + tn * 0.36), nome, tn, TemaUI.CREME, false)
		else:
			TemaUI.texto(self, Vector2(placa.end.x - 26.0 * s - TemaUI.largura_texto(nome, tn), ny + tn * 0.36), nome, tn, TemaUI.CREME, false)
		# barra de vida (acompanha a vida real; branco = dano recente)
		var bx := placa.position.x + 22.0 * s
		var by := my + 46.0 * s
		var fundo := Rect2(Vector2(bx, by), Vector2(bl, ba))
		_desenhar_barra_vida(fundo, lu.vida / lu.kit.vida, _vida_vis[i], cor, direita, s)
		# estados embaixo da placa
		var est := _estados(lu)
		var cx := placa.position.x + 22.0 * s if not direita else placa.end.x - 22.0 * s
		for e in est:
			var te := int(15.0 * s)
			var w := TemaUI.largura_texto(e[0], te) + 20.0 * s
			var x0 := cx if not direita else cx - w
			var ch := Rect2(Vector2(x0, placa.end.y + 6.0 * s), Vector2(w, 26.0 * s))
			TemaUI.painel(self, ch, Color(TemaUI.GRAFITE, 0.9), e[1], 2.0 * s, 7.0 * s, false)
			TemaUI.texto(self, ch.get_center(), e[0], te, e[1])
			cx += (w + 8.0 * s) * (1.0 if not direita else -1.0)


func _estados(lu: Lutador) -> Array:
	var est := []
	if lu.atordoado_t > 0.0: est.append(["ATORDOADO", TemaUI.AMBAR])
	if lu.lento_t > 0.0: est.append(["LENTO", Color("7fb6ff")])
	if lu.bonus_t > 0.0: est.append(["VELOZ", TemaUI.TURQUESA])
	if lu.kit.id == "golem" and lu.elemento > 0: est.append([NOMES_ELEM[lu.elemento], CORES_ELEM[lu.elemento]])
	return est


func _desenhar_barra_vida(fundo: Rect2, f: float, fv: float, cor: Color, da_direita: bool, s: float) -> void:
	draw_colored_polygon(TemaUI.chanfrado(fundo, 6.0 * s), TemaUI.GRAFITE_ESCURO)
	f = clampf(f, 0.0, 1.0)
	fv = clampf(fv, 0.0, 1.0)
	var interno := fundo.grow(-3.0 * s)
	if fv > f and interno.size.x * fv >= 2.0:
		draw_colored_polygon(TemaUI.chanfrado(_parte(interno, fv, da_direita), 4.0 * s), TemaUI.CREME)
	if interno.size.x * f >= 2.0:
		draw_colored_polygon(TemaUI.chanfrado(_parte(interno, f, da_direita), 4.0 * s), cor)
	draw_polyline(TemaUI.fechar(TemaUI.chanfrado(fundo, 6.0 * s)), TemaUI.CREME, 2.0 * s, true)


func _parte(r: Rect2, f: float, da_direita: bool) -> Rect2:
	var w := r.size.x * f
	if da_direita:
		return Rect2(Vector2(r.end.x - w, r.position.y), Vector2(w, r.size.y))
	return Rect2(r.position, Vector2(w, r.size.y))
