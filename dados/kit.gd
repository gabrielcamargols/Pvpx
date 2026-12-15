class_name Kit
extends Resource
## Dados de um personagem. Edite os .tres em dados/ para balancear.

@export var id := "pantera"
@export var nome := "Pantera Cinza"
@export var classe := "Guerreiro"
@export var vida := 100.0
@export var velocidade := 6.0
@export var raio := 0.45                 ## raio da cápsula de colisão
@export var altura := 1.7
@export var visual: PackedScene          ## cena do modelo; troque pelo modelo final
@export var cor_hud := Color(0.55, 0.6, 0.7)

@export_group("Ações")
@export var basico: Habilidade
@export var h1: Habilidade
@export var h2: Habilidade
@export var h3: Habilidade
@export var h4: Habilidade

@export_group("Golem: fortificação elemental")
@export var mult_fortificado := 1.5      ## dano da habilidade do elemento ativo
@export var mult_enfraquecido := 0.75    ## dano das outras habilidades com elemento ativo
@export var recarga_fortificar := 4.0


@export_group("Parâmetros específicos do personagem")
@export var parametros: Resource         ## ex.: ParametrosSaru (dados/saru.tres)


func hab(i: int) -> Habilidade:
	match i:
		0: return basico
		1: return h1
		2: return h2
		3: return h3
		4: return h4
	return null
