class_name Teclas
extends RefCounted
## Ações do jogador no InputMap (padrões em project.godot, seção [input]) e o remapeamento salvo.
##
## O teclado/mouse lê estas ações; o toque aciona as mesmas ações internas da HUD (HudCombate.apertar).
## Cada ação tem uma tecla principal personalizável. Movimento também aceita as setas por padrão.

## [ação, nome na tela, índice da ação interna (-1 = movimento/menu)]
const ACOES := [
	["mover_frente", "Avançar", -1],
	["mover_tras", "Recuar", -1],
	["mover_esquerda", "Esquerda", -1],
	["mover_direita", "Direita", -1],
	["ataque_basico", "Ataque básico", 0],
	["habilidade_secundaria", "Habilidade secundária", 1],
	["habilidade_especial", "Habilidade especial", 2],
	["esquiva", "Esquiva / habilidade da classe", 3],
	["ultimate", "Ultimate", 4],
	["elemento", "Fortificar elemento (Golem)", 5],
	["pausa", "Menu de pausa", -1],
]

## Ação interna (botão da HUD) → ação do InputMap.
const DA_HAB := ["ataque_basico", "habilidade_secundaria", "habilidade_especial", "esquiva", "ultimate", "elemento"]


static func nome(acao: String) -> String:
	for a in ACOES:
		if a[0] == acao:
			return a[1]
	return acao


## Volta todas as ações para os padrões do projeto.
static func restaurar() -> void:
	InputMap.load_from_project_settings()


## Aplica o que foi salvo ("teclas" → ação: "k:<tecla física>" ou "m:<botão do mouse>").
static func carregar(c: ConfigFile) -> void:
	if not c.has_section("teclas"):
		return
	for a in ACOES:
		var txt := str(c.get_value("teclas", a[0], ""))
		var ev := de_texto(txt)
		if ev:
			definir(a[0], ev)


static func salvar(c: ConfigFile) -> void:
	if c.has_section("teclas"):
		c.erase_section("teclas")
	for a in ACOES:
		var ev := principal(a[0])
		if ev and not _igual_ao_padrao(a[0], ev):
			c.set_value("teclas", a[0], para_texto(ev))


static func _igual_ao_padrao(acao: String, ev: InputEvent) -> bool:
	var p = ProjectSettings.get_setting("input/" + acao, {})
	if typeof(p) != TYPE_DICTIONARY or (p.get("events", []) as Array).is_empty():
		return false
	return InputMap.action_has_event(acao, ev) and para_texto(p["events"][0]) == para_texto(ev) \
		and InputMap.action_get_events(acao).size() == (p["events"] as Array).size()


## Troca a tecla de uma ação. Se outra ação já usava a mesma tecla, ela perde essa tecla.
static func definir(acao: String, ev: InputEvent) -> void:
	for a in ACOES:
		if a[0] != acao and InputMap.has_action(a[0]):
			for e in InputMap.action_get_events(a[0]):
				if para_texto(e) == para_texto(ev):
					InputMap.action_erase_event(a[0], e)
	InputMap.action_erase_events(acao)
	InputMap.action_add_event(acao, ev)


static func principal(acao: String) -> InputEvent:
	if not InputMap.has_action(acao):
		return null
	var evs := InputMap.action_get_events(acao)
	return evs[0] if evs.size() > 0 else null


static func para_texto(ev: InputEvent) -> String:
	if ev is InputEventKey:
		var k := ev as InputEventKey
		return "k:%d" % (k.physical_keycode if k.physical_keycode != 0 else k.keycode)
	if ev is InputEventMouseButton:
		return "m:%d" % (ev as InputEventMouseButton).button_index
	return ""


static func de_texto(txt: String) -> InputEvent:
	if txt.begins_with("k:"):
		var k := InputEventKey.new()
		k.physical_keycode = int(txt.substr(2)) as Key
		return k
	if txt.begins_with("m:"):
		var m := InputEventMouseButton.new()
		m.button_index = int(txt.substr(2)) as MouseButton
		return m
	return null


## Texto da tecla para a HUD e as configurações ("Q", "Shift", "Esc", "Botão esq.").
static func rotulo(acao: String, curto := false) -> String:
	var ev := principal(acao)
	return rotulo_evento(ev, curto) if ev else "—"


static func rotulo_evento(ev: InputEvent, curto := false) -> String:
	if ev is InputEventMouseButton:
		match (ev as InputEventMouseButton).button_index:
			MOUSE_BUTTON_LEFT: return "BE" if curto else "Botão esq."
			MOUSE_BUTTON_RIGHT: return "BD" if curto else "Botão dir."
			MOUSE_BUTTON_MIDDLE: return "BM" if curto else "Botão do meio"
			MOUSE_BUTTON_XBUTTON1: return "M4" if curto else "Mouse 4"
			MOUSE_BUTTON_XBUTTON2: return "M5" if curto else "Mouse 5"
			MOUSE_BUTTON_WHEEL_UP: return "Roda ↑"
			MOUSE_BUTTON_WHEEL_DOWN: return "Roda ↓"
		return "Mouse %d" % (ev as InputEventMouseButton).button_index
	if ev is InputEventKey:
		var k := ev as InputEventKey
		var fis := k.physical_keycode if k.physical_keycode != 0 else k.keycode
		match fis:
			KEY_ESCAPE: return "Esc"
			KEY_SPACE: return "Espaço"
			KEY_SHIFT: return "Shift"
			KEY_CTRL: return "Ctrl"
			KEY_ALT: return "Alt"
			KEY_TAB: return "Tab"
			KEY_ENTER: return "Enter"
			KEY_UP: return "↑"
			KEY_DOWN: return "↓"
			KEY_LEFT: return "←"
			KEY_RIGHT: return "→"
		var cod: Key = KEY_NONE
		if DisplayServer.get_name() != "headless" and not OS.has_feature("web"):
			cod = DisplayServer.keyboard_get_keycode_from_physical(fis)   # rótulo do layout do teclado (AZERTY etc.)
		var t := OS.get_keycode_string(cod if cod != KEY_NONE else fis)
		return t.to_upper() if t.length() == 1 else t
	return "?"


## O botão do mouse correspondente (para desenhar o ícone do mouse na HUD), ou 0.
static func botao_mouse(acao: String) -> int:
	var ev := principal(acao)
	return (ev as InputEventMouseButton).button_index if ev is InputEventMouseButton else 0
