class_name ParametrosSaru
extends Resource
## Números do kit do Saru (balanceamento editável no Inspector: abra dados/saru.tres → Parâmetros).
## Distâncias em metros, tempos em segundos, ângulos em graus.
## Danos são multiplicadores de D (dano_referencia), como na especificação: D = espada da Pantera.
## As recargas ficam nas Habilidades do kit (basico, h1..h4), como nos outros personagens.

@export var dano_referencia := 9.0           ## D: dano de um básico normal de um lutador equivalente
@export var comprimento_bastao := 2.0        ## bastão em repouso
@export var altura_golpe := 1.1              ## altura da origem dos golpes (peito)

@export_group("Combo do Bastão (básico)")
@export var combo_alcance := PackedFloat32Array([2.6, 2.8, 3.0])
@export var combo_arco := PackedFloat32Array([100.0, 110.0, 220.0])
@export var combo_dano := PackedFloat32Array([0.8, 0.9, 1.2])          ## × D
@export var combo_preparo := PackedFloat32Array([0.16, 0.18, 0.25])
@export var combo_ativo := PackedFloat32Array([0.12, 0.12, 0.16])
@export var combo_recuperacao := PackedFloat32Array([0.22, 0.25, 0.40])
@export var combo_empurrao_final := 1.2      ## 3ª etapa: empurra até esta distância
@export var combo_buffer := 0.20             ## últimos s da etapa em que o próximo comando fica guardado
@export var combo_janela := 0.55             ## s após a etapa para continuar o combo
@export var mov_ataque := 0.45               ## fração da velocidade durante o combo

@export_group("Ritmo Marcial (passiva)")
@export var ritmo_por_acumulo := 0.05        ## velocidade de ataque por acúmulo
@export var ritmo_max := 5
@export var ritmo_expira := 4.0              ## s sem acertar até zerar

@export_group("Bastão Extensível (Q)")
@export var q_alcance := 6.0
@export var q_largura := 0.65                ## largura total da faixa
@export var q_dano := 1.25                   ## × D
@export var q_empurrao := 1.6
@export var q_preparo := 0.20
@export var q_ativo := 0.18
@export var q_recuperacao := 0.32

@export_group("Defesa Giratória (botão direito)")
@export var def_preparo := 0.12
@export var def_ativo := 1.0
@export var def_recuperacao := 0.25
@export var def_cone := 120.0                ## abertura total
@export var def_reducao := 0.60              ## redução de golpes frontais bloqueáveis (não projéteis)
@export var def_mov := 0.45

@export_group("Salto Acrobático (Shift)")
@export var salto_distancia := 4.5
@export var salto_altura := 1.2              ## altura visual do arco
@export var salto_preparo := 0.14
@export var salto_deslocamento := 0.38
@export var salto_pouso := 0.18
@export var salto_altura_livre := 0.6        ## acima desta altura visual o salto passa sobre lutadores

@export_group("Bastão Colossal (ultimate)")
@export var ult_preparo := 0.85
@export var ult_impacto := 0.10
@export var ult_recuperacao := 0.65
@export var ult_alcance := 8.0
@export var ult_nucleo := 1.6                ## largura do núcleo
@export var ult_externa := 3.6               ## largura total (inclui o núcleo)
@export var ult_dano_nucleo := 2.8           ## × D
@export var ult_dano_externo := 1.4          ## × D
@export var ult_atordoamento := 0.8
@export var ult_empurrao := 2.0
