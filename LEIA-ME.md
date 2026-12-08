# PvPx — protótipo jogável (Godot 4.7)

Arena 1v1 em terceira pessoa para celular. Três personagens: Pantera Cinza, Golem Elemental e Arqueiro.

## Jogar no navegador

**https://gabrielcamargols.github.io/Pvpx/**

Funciona no celular e no PC (no PC, o mouse faz as vezes do dedo; também dá para usar WASD, Espaço e 1–4).
No navegador existe só o modo Treino: o jogo em rede usa ENet (UDP), que navegadores não suportam.
A versão web usa o renderizador Compatibility (WebGL 2), mais simples que o Mobile do app.

Para publicar uma versão nova: exporte com o preset **Web** (`godot --headless --path . --export-release "Web" ../build/web/index.html`)
e envie o conteúdo da pasta para a branch `gh-pages` (com um arquivo vazio `.nojekyll`).

## Como abrir

1. Instale o **Godot 4.7** (versão padrão, sem C#).
2. No Gerenciador de Projetos: **Importar** → escolha `PvPx/Jogo/project.godot`.
3. Aperte **F5** (ou o botão ▶). Na primeira abertura o Godot importa os arquivos; isso leva alguns segundos.

No PC, o mouse funciona como toque (arrastar = câmera, clicar = botões). Também dá para usar o teclado
para testar: **WASD** move, **Espaço** = ataque, **1–4** = ações, **Q** = botão de elemento do Golem.

## Modos

- **Treino (contra o computador):** escolha o seu personagem e o do oponente → LUTAR!
- **Jogar com um amigo (mesma rede Wi-Fi):** um aparelho toca em *Criar sala* e mostra o IP; o outro digita o IP e toca em *Entrar*. Cada um escolhe o personagem e o anfitrião toca em *COMEÇAR*. No fim, os dois tocam em *Revanche*.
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
Na vitória/derrota, os controles somem e a câmera sobe para um enquadramento da arena.

Para reproduzir os cenários de câmera (o Arqueiro anda sozinho e a câmera gira):
- no navegador: `https://gabrielcamargols.github.io/Pvpx/?auto=camera&cenario=pilar`
  (cenários: `muro`, `canto`, `pilar`, `esquiva`, `derrota`, `pilar_lateral`, `pilar_girando`, `esquiva_muro`;
  com `&toque=1` o roteiro só posiciona o Arqueiro e quem anda é você, e o console mostra
  `CAM ... yaw_toque ... yaw_cam ... dist ...` a cada 0,1 s)
- no PC: `godot --path . -- --auto=camera --cenario=pilar`

## Controles por toque

| Área | Função |
|---|---|
| Metade esquerda | Joystick dinâmico (aparece onde o polegar encostar) |
| Arrastar na metade direita | Gira a câmera (mira) |
| Botão grande vermelho | Ataque básico |
| 4 botões em arco | As quatro ações do personagem; o último (roxo) é a ultimate |
| Botão "II" no topo | Pausa |
| Quadrado no canto superior direito | Tela cheia (toque de novo para sair). No celular, também trava a tela na horizontal |

- Os ataques saem para onde a câmera aponta. Se o oponente estiver perto do centro da tela, uma ajuda de mira de 22° corrige o golpe.
- **Golem — fortificação elemental:** toque em **ELEM.** e depois na ação do elemento (TERRA, AR, ÁGUA ou FOGO). Esse toque só *ativa* o elemento; ele não usa a habilidade. Ativar e usar continuam sendo ações separadas. A gema correspondente brilha no peito do Golem e aparece uma aura colorida no chão, que é o sinal para o adversário. A habilidade fortificada causa ×1,5 de dano e as outras ×0,75. Tocar de novo no mesmo elemento desativa.
- **Arqueiro — Chuva de Flechas:** o primeiro toque em CHUVA entra no modo mira (aparece um círculo amarelo que segue a câmera); o segundo toque dispara. No jogo, um círculo vermelho avisa onde as flechas vão cair.

## Balanceamento

Todos os valores ficam em `dados/pantera.tres`, `dados/golem.tres` e `dados/arqueiro.tres`. Abra o arquivo no Inspector e edite vida, velocidade e, em cada ação, recarga, dano, alcance, preparo, duração, recuperação, raio, atordoamento e lentidão. O comentário de cada kit em `tools/gerar_kits.gd` diz o que o campo `extra` significa em cada ação.

## Modelos e o que é provisório

Detalhes em `docs/criterios_visuais.md`.

- **Pantera:** o corpo, o rosto e o peitoral vêm do seu Blender (`assets/pantera/pantera_cinza.glb`). Ombreiras, braçadeiras, cinto, costas, saiote, botas e espada são **provisórios**, feitos em código.
- **Abas vermelhas:** `AbaFrente` e `AbaTras` são malhas independentes, cada uma ligada a uma cadeia própria de 3 ossos (`Quadril → AbaFrente_1..3` e `Quadril → AbaTras_1..3`) dentro do `Skeleton3D` "EsqueletoAbas". Elas já balançam com o movimento.
- **Golem e Arqueiro:** modelos e animações **provisórios**, feitos em código.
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
São 74 verificações: seleção das 9 combinações, colisões (coberturas, muros, entradas, lutadores), cada habilidade dos três kits, coberturas bloqueando flechas, a onda e golpes corpo a corpo, checagens da cena 3D (câmera, sol, ambiente, malhas visíveis), câmera de combate (ângulo sempre igual ao do toque ao andar atrás de uma cobertura, girando a câmera e saltando rente ao muro; só a distância muda, sem vai-e-vem nem câmera dentro do cenário), fim de partida, revanche e 9 partidas completas bot × bot. O último resultado está em `testes/ultimo_resultado.txt`.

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
scripts/ui/controles_toque.gd   controles por toque e HUD
scripts/bot.gd             oponente do treino
scripts/jogo.gd            autoload: kits, sala de rede, revanche
dados/*.tres               valores editáveis de cada personagem
personagens/*/             modelos (cena + script)
docs/                      referências, critérios visuais, capturas
testes/                    testes automáticos
```
