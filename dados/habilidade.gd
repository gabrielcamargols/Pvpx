class_name Habilidade
extends Resource
## Valores de uma ação de um kit. Todos editáveis no Inspector (abra dados/<kit>.tres).
## Nem todo campo é usado por toda habilidade; o comentário de cada kit diz quais valem.

@export var nome := "Ação"
@export var icone := "?"                 ## Texto curto mostrado no botão
@export_range(0.0, 60.0, 0.05) var recarga := 1.0     ## segundos
@export var dano := 10.0
@export var alcance := 2.0               ## metros
@export_range(0.0, 360.0) var angulo := 90.0   ## abertura do golpe, graus
@export var preparo := 0.2               ## segundos antes do efeito
@export var duracao := 0.5               ## segundos da fase ativa / total
@export var recuperacao := 0.0           ## segundos vulnerável depois (ex.: errar a investida)
@export var raio := 0.0                  ## área (metros)
@export var velocidade := 0.0            ## projétil / deslocamento (m/s)
@export var atordoamento := 0.0          ## segundos
@export var lentidao := 0.0              ## 0..1 (fração da velocidade perdida)
@export var lentidao_duracao := 0.0
@export var extra := 0.0                 ## parâmetro específico (ver comentário no kit)

@export_group("Lançamento em arco")
@export var altura_arco := 0.30  ## Elevação adicional sobre o trajeto entre saída e pouso, em metros.
