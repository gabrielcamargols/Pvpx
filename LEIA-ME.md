# PvPx — protótipo jogável (Godot 4.7)

Arena 1v1 em terceira pessoa para celular e PC. Personagens: Pantera Cinza, Golem Elemental, Arqueiro, Kabuto, Tanuki e Saru.

## Jogar no navegador

**https://gabrielcamargols.github.io/Pvpx/**

Funciona no celular e no PC. O jogo detecta o aparelho: no computador abre com teclado e mouse e a HUD
do PC; no celular e no tablet, com o joystick virtual e os botões de toque. Dá para trocar em
Configurações → Jogo → Controles.
No navegador dá para jogar online com um amigo por código de sala (WebRTC; sinalização pelo servidor público do PeerJS). A sala por IP (ENet) continua só no app.
A versão web usa o renderizador Compatibility (WebGL 2), mais simples que o Mobile do app.

Para publicar uma versão nova: exporte com o preset **Web** (`godot --headless --path . --export-release "Web" ../build/web/index.html`)
e envie o conteúdo da pasta para a branch `gh-pages` (com um arquivo vazio `.nojekyll`).

## Como abrir

1. Instale o **Godot 4.7** (versão padrão, sem C#).
2. No Gerenciador de Projetos: **Importar** → escolha `PvPx/Jogo/project.godot`.
3. Aperte **F5** (ou o botão ▶). Na primeira abertura o Godot importa os arquivos; isso leva alguns segundos.

No PC o jogo abre com teclado e mouse (veja abaixo). Para testar os controles de toque no PC, escolha
**Toque** em Configurações → Jogo → Controles: aí o mouse volta a fazer as vezes do dedo.

## Identidade visual e telas

Estilo único para menu, HUD e resultado em `scripts/ui/tema_ui.gd`: painéis grafite `#202735` com cantos
chanfrados e superfície fosca, texto creme `#F5E9D6`, ação principal vermelha `#D94B43`, vida do jogador
turquesa `#45C9BA`, vida do oponente e ultimate em âmbar `#F0AD54`. Ícones de traço grosso em
`scripts/ui/icones.gd`; retratos renderizados a partir dos próprios modelos (`scripts/ui/retratos.gd`).
O logo é `assets/ui/logo_pvpx.png`; as imagens de referência estão em `docs/referencias/ui/`.

- **Menu principal:** logo e botões à esquerda (**Jogar** em destaque), os três personagens na arena à
  direita (`scripts/ui/fundo_menu.gd`). **Jogar** abre a escolha de personagens
  (o seu e o do oponente) e daí o **Lutar** começa a luta. A engrenagem no canto superior abre as configurações: tela cheia, dificuldade do
  computador e sensibilidade da câmera (salvas em `user://config.cfg`).
- **HUD:** retrato, nome e vida de cada lutador nos cantos de cima; pausa no centro. Joystick embaixo à
  esquerda; ações em arco embaixo à direita, ataque básico maior e ultimate com anel âmbar próprio (o anel
  enche durante a recarga e pulsa quando está pronta). Em recarga, o ícone escurece e mostra o tempo
  restante em número grande. O Golem tem o botão de gema (fortificar) e a indicação do elemento ativo; não
  tem esquiva. A HUD respeita bordas, entalhes e barras do navegador e se reorganiza em telas mais estreitas.
- **Resultado:** a HUD some e os controles de combate desligam; o painel mostra Vitória/Derrota e quem
  venceu, com a câmera enquadrando o vencedor ao lado do painel. **Revanche** reinicia com a HUD zerada;
  **Trocar personagem** volta à seleção e **Menu** ao menu.

## Modos

- **Treino (contra o computador):** **Jogar** no menu → escolha o seu personagem e o do oponente → Lutar.
- **Jogar com um amigo pela internet:** um toca em *Criar sala online* e passa o código de 4 letras (ou toca em *Copiar convite* e manda o link `...?sala=CÓDIGO`); o outro digita o código e toca em *Entrar*.
- **Jogar com um amigo (mesma rede Wi-Fi, só no app):** um aparelho toca em *Criar sala* e mostra o IP; o outro digita o IP e toca em *Entrar*. Cada um escolhe o personagem e o anfitrião toca em *COMEÇAR*. No fim, os dois tocam em *Revanche*.
  Porta usada: 7777 (UDP).

## Câmera de combate

`scripts/camera_combate.gd`. Durante a luta, o cenário só muda a **distância** da câmera ao
personagem: o ângulo horizontal e o vertical são sempre os do seu toque, sem giro automático,
troca de lado nem subida. A câmera fica num eixo fixo atrás do ombro e, quando um muro, pilar ou
cobertura entra no caminho, desliza para a frente nesse eixo só o necessário para ficar do lado do
personagem (a esfera da câmera nunca atravessa o cenário, e peito e cabeça precisam aparecer).
Como ela anda sobre a própria linha de visão, o centro da tela e a mira não mexem. Quando libera,
espera um instante com folga e volta devagar à distância normal, o que evita o vai-e-vem na quina
de um pilar. Duas sondas paralelas ao eixo antecipam um pilar que entra de lado, para a
aproximação não ser um estalo. Colado num muro ou cobertura com a câmera apontada para trás dele,
a câmera chega bem perto (o ângulo continua o seu); gire a câmera para afastá-la.
Na vitória/derrota, os controles somem e a câmera enquadra o vencedor à direita do painel de
resultado. Os estandartes e o vão das entradas também barram a câmera (camada `so_camera`), sem
afetar lutadores e flechas.

Para testes no navegador, `?telemetria=1` escreve o estado da partida no console a cada meio segundo
e, a cada ação do jogador, uma linha `ACAO ... yaw ... mira ... mover ...` (e `PROJ` para projéteis).
`&bot_parado=1` deixa o oponente do treino parado.

Para reproduzir os cenários de câmera (o Arqueiro anda sozinho e a câmera gira):
- no navegador: `https://gabrielcamargols.github.io/Pvpx/?auto=camera&cenario=pilar`
  (cenários: `muro`, `canto`, `pilar`, `esquiva`, `derrota`, `pilar_lateral`, `pilar_girando`, `esquiva_muro`;
  com `&toque=1` o roteiro só posiciona o Arqueiro e quem anda é você, e o console mostra
  `CAM ... yaw_toque ... yaw_cam ... dist ...` a cada 0,1 s)
- no PC: `godot --path . -- --auto=camera --cenario=pilar`

## Controles no PC (teclado e mouse)

| Tecla | Pantera | Golem | Arqueiro | Kabuto | Saru |
|---|---|---|---|---|---|
| **W A S D** (ou setas) | anda (relativo à câmera; diagonal normalizada) | anda | anda | anda | anda |
| **Mouse** | câmera e mira (360° na horizontal; vertical de −60° a 25°) | idem | idem | idem | idem |
| **Botão esquerdo** (segurar repete) | Espada | Soco | Flecha | Tsuppari | Combo do Bastão (3 etapas) |
| **Botão direito** | Investida | Terra (agarrão) | Disparo Triplo | Tachiai | Defesa Giratória |
| **Q** | Cabo | Ar (giro em área) | Adaga | Yorikiri | Bastão Extensível |
| **Shift** | Esquiva | Água (o Golem não esquiva) | Esquiva Longa | Quitina Firme (o Kabuto não esquiva) | Salto Acrobático |
| **R** | Golpe Carregado | Fogo — Berserk | Chuva de Flechas: R mira, botão esquerdo (ou R) dispara, botão direito cancela | Hakkeyoi — Yokozuna | Bastão Colossal |
| **F** | — | Fortificar elemento: F e depois a tecla do elemento | — | — | — |
| **Esc** | pausa (e volta da pausa) | | | | |

A tecla E não é usada. Todas as teclas podem ser trocadas em Configurações → Teclas (clique e aperte a
nova; se outra ação usava a mesma tecla, ela fica sem). O cursor fica preso durante a luta e solto nos
menus. No navegador o cursor é preso já no clique de **Lutar** (ou **Revanche**): a luta começa sem
clicar na arena. A câmera só segue o mouse com o cursor preso, e movimentos absurdos num único evento
(o pulo de quando o navegador prende o cursor, ou o salto conhecido do Chrome) são descartados. Se o navegador soltar o cursor (Esc ou troca de aba), a pausa abre. No treino a
pausa congela a luta de verdade.

HUD do PC: placas de vida dos dois lutadores nos cantos de cima, tempo da luta no centro, mira menor e
a barra de habilidades embaixo no centro (ícone, tecla, recarga com o tempo restante, aro âmbar da
ultimate, gema do Golem), com a sua vida em número logo acima. Não há joystick, botões flutuantes nem
áreas de toque. A escala acompanha a resolução (testada em 1280×720, 1920×1080, 2560×1440 e
3840×2160) e pode ser ajustada em Configurações → Vídeo.

Configurações (salvas em `user://config.cfg`):
- **Jogo:** tela cheia, dificuldade do computador, modo de controle (Automático, Teclado e mouse, Toque).
- **Controles:** sensibilidade horizontal e vertical do mouse, inverter eixo vertical (no toque,
  sensibilidade da câmera) e campo de visão.
- **Teclas:** remapeamento de todas as ações e Restaurar padrão.
- **Vídeo:** modo da janela (janela, sem bordas, tela cheia), resolução, VSync, limite de FPS, escala da
  HUD e o **filtro de pixel** (teste de estilo: Desligado, Leve, Médio, Forte, Máximo = 360, 240, 160 e
  110 pixels na altura da tela; e Cores do filtro: Todas, Retrô ou Poucas). O filtro só pixeliza a cena
  3D; a HUD e os menus ficam nítidos. Vem ligado no Médio. Para testes: `?pixel=160` na URL
  (`?pixel=0` desliga). No navegador, a janela e a resolução seguem o navegador (fica só o botão de tela cheia).

Detecção do aparelho: app Android/iOS → toque. No navegador → toque se o sistema for móvel (Android,
iPhone, iPad) ou se o ponteiro principal for o dedo sem mouse; notebook com tela de toque continua PC.
Para testes: `?controle=pc` ou `?controle=toque` na URL (ou `--controle=` na linha de comando).

Entrada: as ações ficam no InputMap (`project.godot`, seção `[input]`; nomes e remapeamento em
`scripts/entrada/teclas.gd`). As duas HUDs herdam de `HudCombate` (`scripts/ui/hud_combate.gd`), que
tem as ações internas (básico, 3 habilidades, ultimate, elemento do Golem, pausa), as recargas e a mira:
o toque e o teclado/mouse só mudam a origem do comando. Só uma das duas existe por vez.

## Controles por toque

| Área | Função |
|---|---|
| Parte de baixo à esquerda | Joystick dinâmico (aparece onde o polegar encostar) |
| Arrastar no centro / acima das ações | Gira a câmera (mira). Um gesto que começa na área da câmera continua sendo câmera mesmo se passar por cima dos botões |
| Botão grande vermelho | Ataque básico |
| 4 botões em arco | As quatro ações do personagem; a de anel âmbar é a ultimate |
| Botão de pausa no topo | Pausa (Continuar, Recomeçar, Configurações, Sair) |
| Quadrado ao lado da pausa (ou no canto superior direito nos menus) | Tela cheia (toque de novo para sair). No celular, também trava a tela na horizontal |

Joystick e câmera/ações funcionam ao mesmo tempo (vários dedos). O deslocamento da câmera é medido
por dedo, porque no navegador o `relative` de um arrasto com dois dedos pode vir calculado a partir do
outro dedo. Ícones do Arqueiro: arco, três flechas, adaga, salto e chuva de flechas.

- **Mira fixa no centro da tela.** Você mira girando a câmera; os golpes e projéteis vão para o ponto
  sob a mira, mesmo andando de lado ou com a câmera aproximada de um muro (as linhas do personagem e
  da câmera convergem nesse ponto, já que a câmera fica atrás do ombro). Não há ajuda de mira
  automática. A mira fica vermelha sobre o oponente e âmbar mirando a Chuva.
  - Pantera: espada, golpe com o cabo, investida (direção da mira no momento da ativação) e golpe
    carregado da ultimate. A esquiva lateral segue o joystick.
  - Golem: agarrão e onda de água; o Berserk começa na direção da mira e depois o joystick conduz.
    O giro de ar continua em volta do Golem.
  - Arqueiro: tiro, Disparo Triplo (a rajada acompanha a mira) e adaga. A esquiva longa segue o joystick.
  - Alcances e áreas de acerto não mudaram; flechas saem do Arqueiro e as coberturas continuam bloqueando.
- **Golem — fortificação elemental:** toque na **gema** e depois na ação do elemento (TERRA, AR, ÁGUA ou FOGO). Esse toque só *ativa* o elemento; ele não usa a habilidade. Ativar e usar continuam sendo ações separadas. A gema correspondente brilha no peito do Golem e aparece uma aura colorida no chão, que é o sinal para o adversário. A habilidade fortificada causa ×1,5 de dano e as outras ×0,75. Tocar de novo no mesmo elemento desativa.
- **Arqueiro — Chuva de Flechas:** o primeiro toque na chuva entra no modo mira: um disco âmbar no chão mostra a área exata onde as flechas vão cair (o mesmo raio e o mesmo centro do golpe), sob a mira; o segundo toque dispara. No jogo, um círculo vermelho avisa onde as flechas vão cair.

- **Kabuto (Sumotori) — habilidades tiradas das animações do modelo:**
  - **Tsuppari** (básico, animação *Empurrão de Duas Palmas*): empurrão de palmas, pouco dano, joga o
    oponente para trás.
  - **Tachiai** (*Investida Curta*): arrancada curta de ombro e chifre na direção da mira; atordoa um
    instante. Se errar, fica exposto na recuperação.
  - **Yorikiri** (*Agarrão Frontal*): agarra pela frente e conduz o oponente andando para a frente; se
    ele bater num muro ou cobertura, o golpe causa dano extra e atordoa mais. Errar deixa o braço
    estendido por um tempo.
  - **Quitina Firme** (*Recuperação de Impacto Lateral*): finca os pés e fecha a carapaça por 1,1 s:
    recebe 35% do dano e não é empurrado nem atordoado. Se absorveu algum golpe, devolve com um empurrão
    em volta ao terminar. O Kabuto não tem esquiva; esta é a habilidade de classe dele.
  - **Hakkeyoi — Yokozuna** (ultimate; *Investida Curta* + *Agarrão Frontal* + *Empurrão*): postura,
    arrancada longa; no contato agarra, conduz o oponente e termina com o empurrão de palmas. Contra o
    muro, dano extra.
  - Pesado: é empurrado menos que os outros (só o Golem é mais pesado).

- **Tanuki (Atirador) — integrado do pacote `PvPx_Treino_Ultimate_R`** (relatório do pacote em
  `docs/tanuki/Revisao_Ultimate_R.md`): Tiro Básico (botão esquerdo), Bomba de Fumaça (botão direito),
  Tiro Ricochete (Q), Botas com Mola (Shift) e **Bomba Invisível** (R no PC, botão de ultimate no toque):
  o Tanuki planta a bomba com a mão esquerda no chão ao lado; ela fica invisível e explode quando o
  rival pisa nela (16 de dano e empurrão). A tecla E continua sem uso. Velocidade 5,6 (o pacote vinha com 1,5; a corrida acelera a animação até 3,6×). O Tanuki está na seleção do
  Treino e da sala, mas fora de `Jogo.ORDEM` (o bot ainda não sabe jogar com ele, e as partidas bot × bot
  dos testes não o incluem). Botas com Mola: arranca na direção travada na mira, percorre 4,5 m no total (antes e depois do
  rebote), ricocheteia uma vez na primeira parede ou cobertura sólida, um segundo obstáculo ou um oponente encerram a habilidade;
  recarga 2 s; a pose das molas e a faísca saem da fase "ricochete", que vai pela rede. Testes do personagem: `testes/tanuki_revisao.tscn` (36 verificações,
  aceita `-- hz=30|60|120`); demonstração: `testes/tanuki_demo.tscn`; rede: `testes/tanuki_rede.tscn`.

## Balanceamento

Todos os valores ficam em `dados/pantera.tres`, `dados/golem.tres`, `dados/arqueiro.tres` e `dados/kabuto.tres`. Abra o arquivo no Inspector e edite vida, velocidade e, em cada ação, recarga, dano, alcance, preparo, duração, recuperação, raio, atordoamento e lentidão. O comentário de cada kit em `tools/gerar_kits.gd` diz o que o campo `extra` significa em cada ação.

## Modelos e o que é provisório

Detalhes em `docs/criterios_visuais.md`.

- **Pantera (Guerreiro):** modelo do gato cavaleiro (Meshy, esqueleto Mixamo com dedos) em `assets/pantera/guerreiro.fbx` e espada longa de cristal. A animação é procedural, feita para este corpo e para cada habilidade em `personagens/pantera/pantera_visual.gd` (não usa mais os clipes do Great Sword Pack): pés por IK com passadas na velocidade real, guarda assimétrica, poses por fase de cada golpe nos tempos do kit, a espada referenciada pela mão direita e a mão esquerda entrando e saindo do cabo por fase. Para analisar: `testes/pantera_demo.tscn` (`--perfil`, `--ver_acerto`, `--sem_efeitos`, `--casos=`). O rig antigo (`pantera_cinza_rig.glb`) fica no repositório como referência.
- **Abas vermelhas:** `AbaFrente` e `AbaTras` são malhas independentes, cada uma ligada a uma cadeia própria de 3 ossos (`Quadril → AbaFrente_1..3` e `Quadril → AbaTras_1..3`) dentro do `Skeleton3D` "EsqueletoAbas". Elas já balançam com o movimento.
- **Golem e Arqueiro:** modelos e animações **provisórios**, feitos em código.
- **Kabuto:** modelo e as 5 animações vêm do seu Blender (`Modelos/Kabuto/PvPx_Kabutomushi_Animado.glb`).
  No jogo fica `assets/kabuto/kabuto.glb`, a mesma malha e as mesmas animações sem o segundo rig que
  vinha duplicado e sem as esferas de forma dos ossos (script em `docs/kabuto/limpar_glb.py`). As ações
  são amostradas pelo tempo de cada golpe. O modelo não tem animação de andar, morte nem queda: o andar
  é um gingado de sumô feito nos ossos das pernas e a morte tomba o corpo de costas.
- **Para trocar um modelo:** substitua a cena `personagens/<nome>/<nome>_visual.tscn` ou aponte o campo *Visual* do `.tres` para a cena nova. O script do modelo pode estender `VisualBase` e tocar um AnimationPlayer em `animar()`.

## Testes automáticos

Verificadores oficiais das skills de Godot (em `tools/terceiros/`, licença Apache 2.0; detalhes no LEIA-ME de lá).
Num clone novo, rode `godot --headless --path . --import` antes, para o Godot registrar os `class_name`.
```
python3 tools/terceiros/check_godot_project.py .                                   # referências quebradas, maiúsculas, uids
godot --headless --path . --script res://tools/terceiros/check_scripts_compile.gd  # todos os scripts compilam
```

Rodada rápida de fumaça (o Godot sai com código 0 mesmo com erro de script, então o que vale é o log):
```
godot --headless --path . --fixed-fps 60 --quit-after 600 --scene res://cenas/main.tscn -- --auto=treino --p1=pantera --p2=golem --bot1 > run.log 2>&1
grep -nE "^ *(SCRIPT ERROR|ERROR):" run.log      # nenhuma linha = passou
```

Bateria de combate:

```
godot --headless --path . --fixed-fps 60 res://testes/teste_combate.tscn
```
São 171 verificações: seleção das 16 combinações, colisões (coberturas, muros, entradas, lutadores), cada habilidade dos quatro kits (no Kabuto: empurrão do Tsuppari, Tachiai acertando e errando, Yorikiri conduzindo e contra o muro, Quitina absorvendo e revidando, ultimate acertando e errando), coberturas bloqueando flechas, a onda e golpes corpo a corpo, checagens da cena 3D (câmera, sol, ambiente, malhas visíveis), câmera de combate (ângulo sempre igual ao do toque ao andar atrás de uma cobertura, girando a câmera e saltando rente ao muro; só a distância muda, sem vai-e-vem nem câmera dentro do cenário) e de resultado, mira fixa no centro (o ponto mirado fica no centro da tela, inclusive com a câmera perto do muro; andando de lado, cada golpe direcional dos três personagens segue a mira e não o movimento; a flecha passa pelo ponto mirado; a Chuva cai no círculo mostrado; as esquivas e o Berserk seguem o joystick), HUD de toque (toque simultâneo, gesto de câmera sobre os botões, botão junto à borda direita, HUD escondida e toques ignorados no resultado, revanche com a HUD zerada), teclado e mouse para cada personagem (sem controles de toque no PC, WASD
nas quatro direções da câmera e na diagonal normalizada, giro do mouse de 360°, limites verticais,
sensibilidade e inversão, as cinco habilidades pelas teclas, a Chuva com R e o botão esquerdo, a
fortificação do Golem com F, recarga, andar e atacar juntos com o golpe na direção da mira, tecla
personalizada, nada responde com menu aberto, Esc abre a pausa) e o modo toque ignorando o teclado, fim de partida, revanche e 16 partidas completas bot × bot. O último resultado está em `testes/ultimo_resultado.txt`.

Balanço rápido de um personagem (6 partidas bot × bot contra cada um dos outros, com as estatísticas):
```
SO_BAL=kabuto N_BAL=6 godot --headless --path . --fixed-fps 60 res://testes/teste_combate.tscn
```

Teste em rede com dois processos na mesma máquina (cada um controlado por um bot):
```
godot --headless --path . -- --auto=host --kit=golem --bot --revanche=1 --sair-apos=75 --resultado=host.json
godot --headless --path . -- --auto=join --ip=127.0.0.1 --kit=arqueiro --bot --revanche=1 --sair-apos=75 --resultado=cliente.json
```

## Estrutura

```
cenas/main.tscn            cena inicial (menus e partida)
scripts/partida.gd         regras da partida, projéteis, efeitos, rede (host autoritativo)
scripts/lutador.gd         movimento e todas as habilidades
scripts/arena.gd           clareira octogonal (gerada em código a partir do concept)
scripts/ui/hud_combate.gd       base das HUDs: ações internas, recargas, mira, placas de vida
scripts/ui/controles_toque.gd   HUD e controles do celular (joystick e botões)
scripts/ui/controles_pc.gd      HUD e controles do PC (teclado e mouse, cursor preso)
scripts/entrada/teclas.gd       ações do InputMap, nomes e remapeamento salvo
scripts/ui/tema_ui.gd      cores, fontes, painéis chanfrados e Theme compartilhados
scripts/ui/icones.gd       ícones das ações e da interface
scripts/ui/retratos.gd     retratos dos personagens (renderizados dos modelos)
scripts/ui/fundo_menu.gd   cena 3D do fundo do menu
assets/ui/                 logo
scripts/bot.gd             oponente do treino
scripts/jogo.gd            autoload: kits, sala de rede, revanche, configurações e detecção do aparelho
dados/*.tres               valores editáveis de cada personagem
personagens/*/             modelos (cena + script)
docs/                      referências, critérios visuais, capturas
testes/                    testes automáticos
```


## Saru (macaco acrobático com bastão telescópico)

Kit em `personagens/saru/saru_combate.gd`; números editáveis em `dados/saru.tres` (recargas nas habilidades,
o resto em **Parâmetros**, um `ParametrosSaru` com danos em múltiplos de D = 11,5).
Vida 140, velocidade 6,82 m/s (valores do balanceamento de dezembro, abaixo).

| Ação | O que faz |
|---|---|
| **Combo do Bastão** (básico) | 3 etapas: varredura 2,6 m/100° (0,8D), diagonal 2,8 m/110° (0,9D), giro 3,0 m/220° (1,2D, empurra 1,2 m). Um clique = uma etapa; comando nos últimos 0,2 s emenda a próxima; janela de 0,55 s depois. Anda a 45%. |
| **Defesa Giratória** (botão direito, 9 s) | 1 s ativa num cone frontal de 120°: projéteis (flecha, estilingue) bloqueados; golpes corpo a corpo de frente −60%. Costas, agarrões e áreas passam. |
| **Bastão Extensível** (Q, 6 s) | estocada em linha de até 6 m × 0,65 m (1,25D, empurra 1,6 m); a ponta avança com o bastão e para no primeiro obstáculo. |
| **Salto Acrobático** (Shift, 5 s) | até 4,5 m na direção do movimento (ou da mira), com arco visual de 1,2 m; passa sobre o oponente no alto do arco; para em paredes; sem dano nem invulnerabilidade. |
| **Bastão Colossal** (R, 35 s) | aviso de 0,85 s no chão; faixa de 8 m: núcleo 1,6 m (2,8D + atordoa 0,8 s), externa 3,6 m (1,4D + empurra 2 m). |
| **Ritmo Marcial** (passiva) | cada etapa do combo que acerta dá +5% de velocidade de ataque (máx. 25%); expira em 4 s sem acertar. Marcas sobre o botão do básico. |

Os indicadores de alcance (turquesa = seus, vermelho tracejado = do rival) saem dos mesmos dados da hitbox.
`--debug_hitbox` (ou `?debug_hitbox=1`) mostra as áreas também nas fases ativas e o raio das hurtboxes.
O modelo é `personagens/saru/Saru_rig.fbx` (Meshy) com pesos corrigidos (`gera_malha_limpa.gd`); o FBX não traz
clipes, então as animações são provisórias, feitas nos ossos em `saru_visual.gd`, com o bastão em código.

Testes: `godot --headless --path . --audio-driver Dummy res://testes/saru_habilidades.tscn -- hz=60` (e `hz=30`);
rede: `testes/saru_rede.tscn` (uma instância com `-- --servidor` e outra sem); poses: `testes/saru_poses.tscn`.


## Balanceamento

`testes/balanceamento.tscn` faz um torneio de todos contra todos com bots dos dois lados (mesma dificuldade,
alternando o lado da arena) e grava `/tmp/balanceamento.csv`:
`godot --headless --path . --audio-driver Dummy --fixed-fps 60 res://testes/balanceamento.tscn -- n=40 dif=0.8`
(`so=tanuki` limita aos confrontos de um personagem). Mede o kit junto com a IA de cada bot.

Ajuste de dezembro (todos subiram ao nível do Golem; 600 lutas, dificuldade 0,8):

| | antes | depois | mudanças |
|---|---|---|---|
| Golem | 82% | 54,5% | vida 150→165, velocidade 4,6→5,8 (alcança os atiradores) |
| Kabuto | 78% | 65,5% | vida 145→155, velocidade 5,4→5,9, Tsuppari 9→10 |
| Pantera | 65% | 56% | vida 120→145, Espada 9→10 |
| Saru | 42% | 43,5% | vida 108→140, D 9→11,5 |
| Arqueiro | 30% | 45,5% | vida 90→150, Flecha 12→15 e preparo 0,6→0,45 s, Triplo 6→8, Adaga 6→11, Esquiva Longa 5→4 s |
| Tanuki | 3,5% | 35% | vida 110→160, Tiro 7→12 (28 m/s, 20 m, recarga 0,5 s), Ricochete 12→18, Bomba 16→26, Botas 2→1,5 s; mira do bot corrigida |
