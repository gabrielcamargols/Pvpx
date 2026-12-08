# Rig da Pantera Cinza (Guerreiro) — PvPx

Primeiro dos três rigs. Feito no Blender 5.3.1 e conferido no Godot 4.7.

## Arquivos

| Arquivo | O que é |
|---|---|
| `assets/pantera/pantera_cinza.glb` | Modelo original, sem nenhuma alteração (fica no repositório como referência) |
| `Pantera_rig.blend` | Rig completo: ossos de deformação, mecanismo e controles, pesos, 19 ações de teste, espada e armadura provisória do jogo presas aos ossos (só como referência) |
| `assets/pantera/pantera_cinza_rig.glb` | Versão do jogo: malha, materiais, 68 ossos de deformação, 19 animações de teste e 13 de jogo |
| `imagens/` | Esqueleto, poses de teste em 4 vistas, rosto, animações, a verificação no Godot e os golpes no jogo |
| `scripts/` | Os scripts que montam o rig, os pesos, as animações e os testes (refazem tudo a partir do original) |

## 1. Análise do modelo

- **Malha:** 1 891 vértices, 3 422 triângulos, uma peça única no corpo. O focinho, o nariz e o interior das orelhas são ilhas separadas. Olhos (branco, pupila e contorno) e sobrancelhas são objetos à parte. O peitoral da Tripo tem 6 354 vértices em 312 peças soltas.
- **Proporções:** 1 m de altura no arquivo (1,7 m no jogo). A cabeça ocupa um quarto da altura. Os braços são longos e descem abertos, com punhos grandes já fechados. Os pés são patas plantígradas com três dedos esculpidos.
- **Centro de gravidade:** fica na pelve, um pouco atrás, porque o peitoral pesa na frente. Por isso a coluna foi posta mais perto das costas.
- **Articulações:** posição tirada de cortes transversais da malha, não de proporções humanas padrão. Ombro em z 0,142; cotovelo em 0,020; punho em −0,085; quadril em −0,128; joelho em −0,268; tornozelo em −0,408.
- **Mãos:** três dedos e um polegar, curvados em punho.
- **Rosto:** a boca é fechada e não tem interior, então a mandíbula só abre pouco. Os olhos são discos e não têm pálpebras: o piscar é feito achatando o olho na vertical.
- **Cauda:** não existe no modelo, então não há ossos de cauda.
- **Topologia:** a malha veio decimada. Tem 367 triângulos-agulha, 287 arestas com menos de 1 mm e 349 vértices sobrepostos. O lado do tronco é formado por poucos triângulos muito grandes, que vão da axila até a cintura.

## 2. Hierarquia de deformação (vai para o jogo)

```
Raiz
└ Quadril
  ├ Coluna1 └ Coluna2 └ Peito
  │   ├ Pescoco └ Cabeca ├ Mandibula
  │   │                  ├ Orelha1.L/R └ Orelha2.L/R
  │   │                  ├ Olho.L/R └ Pupila.L/R
  │   │                  └ Sobrancelha.L/R
  │   ├ Clavicula.L/R └ Braco ├ BracoTorcao
  │   │                       ├ CotoveloMeio            (ajudante de volume)
  │   │                       └ Antebraco ├ AntebracoTorcao
  │   │                                   └ Mao ├ Polegar1 └ Polegar2
  │   │                                         ├ Dedo1_1 └ Dedo1_2  (idem Dedo2, Dedo3)
  │   │                                         └ Arma                (soquete, sem pesos)
  │   └ Escapula.L/R
  ├ Coxa.L/R ├ Canela └ Pe └ DedosPe
  │          └ JoelhoMeio                           (ajudante de volume)
  ├ AbaFrente_1 └ _2 └ _3                           (abas vermelhas do saiote)
  └ AbaTras_1 └ _2 └ _3
```

São 68 ossos. O sufixo `.L` é o lado esquerdo do personagem (+Y no Blender); `.R` é o direito. A espada vai em `Arma.R`.

- **Ossos extras:** só onde fazem falta. São as torções do braço e do antebraço, os ajudantes de cotovelo e joelho, as escápulas, a pupila separada do olho e os soquetes das armas.
- **Abas:** as cadeias `AbaFrente_1..3` e `AbaTras_1..3` presas ao `Quadril` mantêm os nomes que o jogo já usa.

## 3. Controles (no `.blend`)

São 75 controles (`CTRL_` e `FK_`) e 22 ossos de mecanismo (`MCH_`). Os ossos de deformação só copiam os controles, nunca são animados direto. Todos os controles têm forma própria e cor por lado: azul para a esquerda, vermelho para a direita, amarelo no centro e verde no rosto. Estão organizados em coleções: Controles, FK, IK, Rosto, Dedos, Abas e soquetes. A deformação e o mecanismo ficam escondidos.

| Controle | Função |
|---|---|
| `CTRL_Raiz` | Controle global (mover e escalar o personagem todo) |
| `CTRL_Torso` | Centro de massa: sobe, desce, inclina o corpo inteiro |
| `CTRL_Quadril` | Rotação do quadril, girando na altura das articulações das coxas |
| `CTRL_Coluna1`, `CTRL_Coluna2`, `CTRL_Peito` | Coluna em três segmentos, para ondular |
| `CTRL_Pescoco`, `CTRL_Cabeca` | Pescoço e cabeça independentes |
| `CTRL_Clavicula.*`, `CTRL_Escapula.*` | Ombro independente do braço: encolher, avançar e recuar o ombro |
| `FK_Braco/Antebraco/Mao.*` | Braço em FK |
| `CTRL_IK_Mao.*` + `CTRL_Polo_Braco.*` | Braço em IK, com pólo para o cotovelo |
| `FK_Coxa/Canela/Pe/DedosPe.*` | Perna em FK |
| `CTRL_IK_Pe.*` + `CTRL_Polo_Perna.*` | Perna em IK, com pólo para o joelho |
| `CTRL_RolarPe.*` | Rolamento do pé, girando em X: negativo apoia no calcanhar; de 0 a 40° rola na base dos dedos; acima de 40° sobe na ponta |
| `CTRL_Propriedades` | Propriedades `ik_braco_L/R` e `ik_perna_L/R`: 0 = FK, 1 = IK, com mistura entre os dois |
| `CTRL_Empunhadura.*` | Girar +X aperta o punho; −X abre a mão |
| `CTRL_Dedo*_*`, `CTRL_Polegar*` | Cada falange, somada à empunhadura |
| `CTRL_Arma.*` | Ajuste fino da posição da espada na mão |
| `CTRL_Olhar` (+ `.L/.R`) | Alvo à frente do rosto; as pupilas correm dentro do branco seguindo o alvo |
| `CTRL_Piscar.*` | Descer de 0 a −2 cm fecha o olho |
| `CTRL_Sobrancelha.*` | Girar em Y inclina a sobrancelha; mover sobe e desce |
| `CTRL_Mandibula` | Abre até 22° |
| `CTRL_Orelha1/2.*` | Orelhas para trás, para a frente e para os lados |
| `CTRL_AbaFrente_*`, `CTRL_AbaTras_*` | Abas do saiote |

- **Limites anatômicos** (no próprio controle, então o animador vê o limite):
  - cotovelo: dobra só para a frente, até 150°;
  - joelho: dobra só para trás, até 155°;
  - punho: ±75° na flexão, ±80° na torção e ±35° no desvio lateral;
  - pescoço e cabeça: ±35 a 50° por eixo;
  - coluna: ±30° por segmento;
  - dedos, orelhas, sobrancelhas e mandíbula também têm limite.
- **IK do cotovelo e do joelho:** funcionam como dobradiça (só giram em um eixo).
- **Repouso:** conferido nas quatro combinações de IK/FK. Os ossos de deformação ficam exatamente na pose original.

## 4. Pesos: o que foi corrigido

O peso automático (calor) foi usado só para separar as regiões. O resultado dele não servia:

- Os ossos dos olhos e das sobrancelhas pegaram mais de 300 vértices da pele da testa.
- A mandíbula pegou 168 vértices da cabeça.
- O osso do peito ficou com só 2 vértices.
- Na axila havia um degrau de 100% tronco para 100% braço.

A partir disso, cada região foi refeita:

| Região | Correção |
|---|---|
| Cabeça e rosto | Cabeça rígida; orelhas com gradiente da base para a ponta; mandíbula só no queixo e no lábio inferior. Olhos, pupilas e sobrancelhas 100% nos próprios ossos, sem tocar a pele |
| Pescoço | Faixas suaves Peito → Pescoço → Cabeça, sem invadir os ombros |
| Ombros e axilas | Transição calculada em relação à articulação. O deltoide segue o braço; o topo do ombro divide com a clavícula; a axila do lado do tronco fica quase toda no tronco, porque os triângulos grandes do flanco tombavam |
| Cotovelos e joelhos | Faixa de 2,6 cm (cotovelo) e 3 cm (joelho). O ajudante de volume, que gira metade da articulação, segura a pele da dobra e diminui o achatamento |
| Torção | O antebraço recebe aos poucos metade da torção da mão, até o punho; perto do ombro, metade da torção do braço é desfeita. Evita o efeito de papel de bala |
| Punhos e dedos | Falanges rígidas, com junta suave; a pele entre os dedos mistura com a mão |
| Quadril e virilha | Transição calculada em relação à junta da coxa; a nádega acompanha mais o quadril |
| Coluna | Faixas de 3 cm entre os segmentos; a escápula pega um pouco das costas e a clavícula o topo do peito |
| Triângulos-agulha | As pontas de cada agulha (arestas de menos de 1,5 mm) recebem o mesmo peso. Assim ela se move rígida e não vira uma lasca na pose. Vértices sobrepostos também recebem pesos iguais (sem rasgo) |
| Peitoral (aço) | Rígido: 65% Peito e 35% Coluna2 em todas as peças, que se movem juntas e não se desmancham. As alças dos ombros acompanham 40% da clavícula |

Por fim, os pesos foram normalizados, com no máximo 4 influências por vértice (bom para celular). Nenhum vértice ficou sem peso.

## 5. Testes de deformação (na malha real)

14 poses, cada uma renderizada de frente, de lado, de trás e em 3/4 (`imagens/Pantera_testes_poses.jpg`). Para cada pose medi:

- o maior estiramento de aresta (desconsiderando arestas de menos de 3 mm);
- a maior compressão;
- as faces que viraram do avesso em relação ao osso dominante;
- as faces que perderam mais de 75% da área.

| Pose | Estica máx. | Comprime mín. | Faces viradas | Faces achatadas |
|---|---|---|---|---|
| neutra | 1,00 | 1,00 | 0 | 0 |
| braços abertos 75° | 2,19 | 0,37 | 3 | 0 |
| braços à frente 90° | 3,83 | 0,48 | 3 | 3 |
| braços para cima 140° | 4,26 | 0,22 | 16 | 4 |
| cotovelos 115° | 2,70 | 0,21 | 8 | 8 |
| torção do punho 75° | 2,83 | 0,28 | 8 | 2 |
| mãos abrindo e fechando | 2,86 | 0,47 | 3 | 0 |
| torção do tronco 50° | 1,88 | 0,64 | 4 | 0 |
| tronco à frente 52° | 1,30 | 0,47 | 10 | 0 |
| tronco de lado 35° | 1,76 | 0,66 | 7 | 2 |
| cabeça (giro e inclinação) | 2,80 | 0,57 | 5 | 0 |
| perna à frente 85° / joelho 110° | 4,03 | 0,19 | 12 | 4 |
| perna aberta 45° | 3,80 | 0,66 | 5 | 0 |
| agachamento profundo | 3,71 | 0,07 | 20 | 13 |

Com braços abertos, a versão com peso automático tinha 8 faces viradas e o degrau visível na axila; a final tem 3 faces viradas.

Também testei, nas animações:

- caminhada e corrida;
- agachamento, salto com aterrissagem e torção do tronco;
- cabeça olhando em volta;
- flexão de braços e pernas;
- empunhadura, golpe de espada, investida e esquiva;
- uma pose extrema de combate.

O rosto foi testado com piscar, olhar para o lado, olhar para baixo, mandíbula aberta e quatro expressões: neutra, combate, impacto e esforço. As expressões vão como animações de 1 quadro (`Expr_*`) e `Piscar`, para usar como camada aditiva no AnimationTree.

## 6. Godot

- **Importação:** o `pantera_cinza_rig.glb` importou no Godot 4.7 como Skeleton3D com 68 ossos e AnimationPlayer com as 19 animações. As 6 malhas vêm com skin e materiais.
- **Espada:** um `BoneAttachment3D` em `Arma.R` acompanha a mão em todas as animações (`imagens/godot_verificacao.png`). O eixo do punho da espada é o eixo Y do osso, que aponta para a frente na pose de repouso.
- **Corpo de cima e de baixo:** podem ser separados no AnimationTree com filtros de osso. A divisão natural é `Coluna1` para cima e `Quadril` + pernas para baixo.
- **Mira direcional:** pode ir como animação aditiva em `Coluna2`, `Peito`, `Pescoco` e `Cabeca`.
- **Root motion:** a `Investida` e a `Esquiva` movem a `Raiz`. Se o jogo usar root motion, aponte o AnimationTree para `Raiz`; se não, ignore essa trilha.
- **Rotação no jogo:** a orientação é a mesma do GLB original (frente em +X no Blender). O jogo continua girando o modelo em 90°, como faz hoje.
- **No jogo** (`personagens/pantera/pantera_visual.gd`): o visual carrega o GLB com rig e amostra as ações pelo tempo de cada golpe (`acao_t`), então a animação bate com o tempo de acerto do jogo. Não usa AnimationPlayer para tocar. Ações de jogo (no lugar, sem root motion): `Guarda`, `Corrida_Guarda` (misturadas pela velocidade), `Golpe_Espada`, `Golpe_Cabo`, `Investida_Pose`, `Investida_Recupera`, `Esquiva_Direita`/`Esquerda`, `Ultimate_Carga`, `Ultimate_Golpe`, `Atordoado`, `Dano` (por cima) e `Morte`. Entra no golpe em 0,05 s e volta à guarda em 0,15 s. O rosto troca de expressão por estado (combate nos golpes, esforço carregando a ultimate, impacto ao levar dano ou atordoado) e pisca a cada 2,5–5 s. A espada vai num `BoneAttachment3D` em `Arma.R`; cada peça da armadura provisória vai para o osso mais próximo; as abas seguem o `Quadril`.

## 7. Limitações conhecidas

- **Agulhas da malha original:** com os braços acima de ~120°, algumas lascas finas aparecem nas costas, logo abaixo da axila. São triângulos-agulha que ligam a axila à cintura. Resolver exige limpar a topologia dessa região (dissolver triângulos degenerados, sem mudar a silhueta). Não fiz isso sem a sua aprovação.
- **Cotovelo e joelho em dobra máxima:** acima de ~110° perdem volume na parte de dentro. É o limite de uma malha com um só anel de vértices na dobra. Os ajudantes de volume reduzem, mas não eliminam. No agachamento profundo, a parte de trás do joelho se achata (13 faces), escondida pela própria perna.
- **Peitoral rígido:** numa torção forte do tronco, a cintura aparece um pouco por baixo da placa. É o comportamento esperado de uma placa de aço que não dobra.
- **Armadura provisória:** ombreiras, braçadeiras, cinto, botas, abas e espada continuam sendo geradas pelo código do jogo. No `.blend` elas aparecem só como referência, presas aos ossos mais próximos. No jogo, vão por `BoneAttachment3D`.
- **Testes:** foram feitos em renderizações e medições na malha. A animação procedural do jogo ainda não foi trocada pelo rig.
