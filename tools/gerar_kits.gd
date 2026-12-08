extends SceneTree
## Gera dados/*.tres com os valores iniciais. Rodar só uma vez (ou para resetar):
##   godot --headless --path . --script res://tools/gerar_kits.gd


func h(nome: String, icone: String, d: Dictionary) -> Habilidade:
	var x := Habilidade.new()
	x.nome = nome
	x.icone = icone
	for k in d:
		x.set(k, d[k])
	return x


func _initialize() -> void:
	# --- Pantera Cinza (Guerreiro) ---
	var p := Kit.new()
	p.id = "pantera"; p.nome = "Pantera Cinza"; p.classe = "Guerreiro"
	p.vida = 120; p.velocidade = 6.2; p.raio = 0.45; p.altura = 1.7
	p.cor_hud = Color(0.55, 0.62, 0.75)
	p.visual = load("res://personagens/pantera/pantera_visual.tscn")
	p.basico = h("Espada", "ESP", {recarga = 0.5, dano = 9, alcance = 2.3, angulo = 110, preparo = 0.14, duracao = 0.42})
	# Investida: alcance = distância; duracao = tempo do avanço; recuperacao = tempo exposto ao errar
	p.h1 = h("Investida", "INV", {recarga = 6.0, dano = 16, alcance = 9.0, angulo = 80, preparo = 0.15, duracao = 0.42, recuperacao = 1.2})
	# Golpe com o cabo: extra = precisão (graus) para o atordoamento
	p.h2 = h("Cabo", "CABO", {recarga = 5.0, dano = 6, alcance = 1.7, angulo = 70, preparo = 0.1, duracao = 0.38, atordoamento = 1.0, extra = 22})
	p.h3 = h("Esquiva", "ESQ", {recarga = 3.5, alcance = 3.8, duracao = 0.28})
	p.h4 = h("Golpe Carregado", "ULT", {recarga = 16.0, dano = 34, alcance = 3.3, angulo = 150, preparo = 0.95, duracao = 0.5})
	ResourceSaver.save(p, "res://dados/pantera.tres")

	# --- Golem Elemental (Tanque) ---
	var g := Kit.new()
	g.id = "golem"; g.nome = "Golem Elemental"; g.classe = "Tanque"
	g.vida = 150; g.velocidade = 4.6; g.raio = 0.85; g.altura = 2.4
	g.cor_hud = Color(0.8, 0.78, 0.86)
	g.visual = load("res://personagens/golem/golem_visual.tscn")
	g.basico = h("Soco", "SOCO", {recarga = 0.8, dano = 10, alcance = 2.8, angulo = 80, preparo = 0.26, duracao = 0.62})
	# Terra: alcance = pegada; atordoamento após a batida; recuperacao = recolher o braço ao errar
	g.h1 = h("Terra", "TERRA", {recarga = 7.0, dano = 18, alcance = 2.5, angulo = 70, preparo = 0.2, duracao = 0.7, recuperacao = 0.9, atordoamento = 0.5})
	# Ar: raio do giro; duracao total; dano por tique (a cada extra s)
	g.h2 = h("Ar", "AR", {recarga = 8.0, dano = 5, raio = 3.0, duracao = 1.3, extra = 0.3})
	# Água: velocidade/alcance da onda; raio = meia largura; lentidão
	g.h3 = h("Água", "ÁGUA", {recarga = 9.0, dano = 9, alcance = 14.0, velocidade = 11.0, raio = 1.7, preparo = 0.55, duracao = 0.85, lentidao = 0.45, lentidao_duracao = 2.5})
	# Fogo (Berserk): velocidade do avanço; dano por tique (a cada extra s); duracao
	g.h4 = h("Fogo — Berserk", "FOGO", {recarga = 20.0, dano = 8, velocidade = 8.5, duracao = 4.0, raio = 1.0, extra = 0.45})
	g.mult_fortificado = 1.5; g.mult_enfraquecido = 0.75; g.recarga_fortificar = 4.0
	ResourceSaver.save(g, "res://dados/golem.tres")

	# --- Arqueiro (Lebre) ---
	var a := Kit.new()
	a.id = "arqueiro"; a.nome = "Arqueiro"; a.classe = "Atirador"
	a.vida = 90; a.velocidade = 6.8; a.raio = 0.38; a.altura = 1.55
	a.cor_hud = Color(0.35, 0.6, 0.35)
	a.visual = load("res://personagens/arqueiro/arqueiro_visual.tscn")
	# Tiro: preparo = puxar o arco; velocidade da flecha; extra = dispersão (graus)
	a.basico = h("Flecha", "ARCO", {recarga = 0.3, dano = 12, alcance = 40, preparo = 0.6, duracao = 0.75, velocidade = 42, extra = 0.0})
	a.h1 = h("Disparo Triplo", "x3", {recarga = 4.5, dano = 6, alcance = 35, preparo = 0.12, duracao = 0.45, velocidade = 38, extra = 4.0})
	a.h2 = h("Adaga", "ADAGA", {recarga = 1.2, dano = 6, alcance = 1.6, angulo = 100, preparo = 0.07, duracao = 0.28})
	# Esquiva longa: extra = bônus de velocidade ao pousar; lentidao_duracao = duração do bônus
	a.h3 = h("Esquiva Longa", "SALTO", {recarga = 5.0, alcance = 6.5, duracao = 0.42, extra = 0.4, lentidao_duracao = 2.0})
	# Chuva: alcance = distância máx. da mira; raio; preparo = fincar os pés; extra = aviso antes do dano; duracao = tempo de chuva
	a.h4 = h("Chuva de Flechas", "CHUVA", {recarga = 15.0, dano = 5, alcance = 16, raio = 3.3, preparo = 0.35, duracao = 1.25, extra = 0.9})
	ResourceSaver.save(a, "res://dados/arqueiro.tres")
	print("KITS OK")
	quit()
