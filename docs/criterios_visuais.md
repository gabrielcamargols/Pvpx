# PvPx — Catálogo de referências e critérios visuais

Imagens em `docs/referencias/`.

## 1. Catálogo

| Imagem | Tipo | O que ela define |
|---|---|---|
| `arena_clareira.png` | concept 2D pintado, vista elevada | Layout da arena (piso octogonal nivelado, centro aberto com octógono marcado no chão, duas entradas em arco opostas, quatro coberturas laterais simétricas, muro baixo em volta), paleta do cenário (pedra lilás, frisos dourados, topo das coberturas verde-azulado, vegetação verde saturada, céu azul com nuvens facetadas), estandartes azul (um lado) e amarelo (outro lado), heras sobre o muro, floresta em volta. |
| `pantera_cinza.png` | render 3D low poly (frente, perfil, costas) | Forma e proporção da Pantera: cabeça grande facetada, orelhas pontudas, olhos grandes brancos de contorno preto, armadura em placas cinza-azuladas, ombreiras em camadas, braçadeiras e detalhes vermelhos com rebites, cinto marrom, duas abas de tecido vermelho (frente e trás), joelheiras e botas em placas. Define o nível de faceta (low poly com planos visíveis, sem contorno). |
| `arqueiro_lebre.png` | arte 2D cel (frente, ¾, costas, arco) | Silhueta do Arqueiro: orelhas longas (uma dobrada), corpo esguio, roupa preta, túnica e capa curta verdes com borda dourada, faixa marrom cruzada, aljava nas costas, braçadeiras e botas com aros dourados, arco recurvo verde/marrom/dourado. Define o contorno preto e a sombra em dois tons. |
| `golem_elemental.png` | arte 2D cel (frente, ¾, costas) | Silhueta do Golem: torso largo de pedra clara, cabeça pequena em cunha, ombros esféricos, braços finos que terminam em antebraços/punhos gigantes apoiados no chão (postura de gorila), pernas curtas segmentadas, musgo verde, cordas marrons nas juntas, quatro gemas no peito (âmbar, azul, ciano, vermelho). |

## 2. Quando as referências divergem — o que prevalece

| Aspecto | Prevalece | Por quê |
|---|---|---|
| Geometria e facetas | `pantera_cinza.png` (3D low poly) | É a única referência já em 3D e é o modelo que já existe no Blender; os outros personagens seguem o mesmo nível de faceta. |
| Sombreamento | `arqueiro_lebre.png` / `golem_elemental.png` (cel em 2 tons) | O briefing pede cel shading; aplicamos tons chapados com corte duro de luz em todos, inclusive na Pantera. |
| Contorno | Arqueiro/Golem (contorno escuro) | Ajuda a ler silhuetas numa tela pequena. Contorno fino e escuro nos personagens; o cenário fica sem contorno para não poluir. |
| Paleta do cenário | `arena_clareira.png` | Define a identidade da clareira. Cores chapadas, sem textura pintada. |
| Altura das coberturas | Jogabilidade (diverge do concept) | No concept elas são baixas; no jogo precisam bloquear flechas e esconder o Arqueiro, então ficam com ~1,7 m, mantendo base lilás, friso dourado e topo verde-azulado. |
| Cor da Pantera | armadura atual do Blender + ref. | Aço cinza-azulado com detalhes vermelhos (requisito). |
| Gemas do Golem | `golem_elemental.png` | Cada gema vira o indicador de um elemento: âmbar = Terra, azul = Ar, ciano = Água, vermelho = Fogo. A gema do elemento fortificado brilha (sinal ao adversário). |
| Estandartes | concept | Azul na entrada do Jogador 1, amarelo na do Jogador 2: reforça os lados/cores dos times. |

## 3. Critérios para revisar a cena dentro do jogo

Usar sempre a câmera do jogo (terceira pessoa, atrás do personagem), em resolução de celular (paisagem, ~1280×720 ou menor).

1. **Silhueta pela costa (vista principal):** cada personagem reconhecível só pela silhueta de trás — Pantera (orelhas pontudas + ombreiras largas + aba vermelha + espada), Arqueiro (orelhas longas + aljava + capa verde), Golem (cabeça em cunha + punhos gigantes no chão).
2. **Facetas visíveis:** sem sombreamento suave; planos distinguíveis.
3. **Cel shading:** no máximo 2–3 tons por material, transição dura.
4. **Contorno:** presente nos personagens, ausente no cenário.
5. **Cores chapadas:** sem ruído/textura de alta frequência; contraste entre personagem e piso claro.
6. **Arena:** octógono legível, duas entradas opostas com estandartes, quatro coberturas simétricas, centro livre, vegetação e árvores em volta, céu azul.
7. **Escala:** coberturas mais altas que o Arqueiro e a Pantera; Golem visivelmente maior; centro com espaço para uma investida longa e para o Berserk.
8. **HUD:** vida e recargas legíveis sem cobrir o centro da tela; botões alcançáveis pelos polegares.
9. **Feedback:** flash ao acertar, indicador de preparação (ultimate da Pantera, Chuva de Flechas), brilho das gemas do Golem.

## 4. Estado dos assets nesta versão

| Asset | Estado |
|---|---|
| Pantera — corpo, rosto, peitoral | **Final em andamento**, exportado do Blender (`assets/pantera/pantera_cinza.glb`). |
| Pantera — ombreiras, braçadeiras, cinto, costas, saiote, botas, espada | **PROVISÓRIO** (gerado em código, `personagens/pantera/pantera_visual.gd`). |
| Pantera — abas vermelhas | **PROVISÓRIO**, mas já separadas: `AbaFrente` e `AbaTras` são malhas independentes, cada uma pendurada numa cadeia própria de 3 "ossos" (`Quadril/AbaFrente_Osso1/Osso2/Osso3`) ligada ao quadril. Quando o rig existir, cada cadeia vira uma cadeia de ossos no Skeleton3D. |
| Arqueiro | **PROVISÓRIO** completo (código). |
| Golem | **PROVISÓRIO** completo (código). |
| Animações | **PROVISÓRIAS** (procedurais via código: balanço, golpes, poses). |
| Arena | Montada em código a partir do concept, cores chapadas. |

Para trocar um provisório: substitua o conteúdo de `personagens/<nome>/<nome>_visual.tscn` (ou aponte o `visual_scene` do arquivo `dados/<nome>.tres`) pela cena do modelo final.

## 5. Iluminação (revisão com a skill godot-3d-essentials)

- Tonemapper **AgX** (antes Linear, que estourava os brancos do Golem), saturação 1,2 para manter as cores do concept.
- Luz ambiente em cor neutra lilás (`#bdb6cf`), não do céu: o céu deixava tudo azulado.
- Sol direcional com sombra, energia 1,0; um único WorldEnvironment na cena.
