# PvPx · Ultimate do Tanuki

**R no PC e o botão de ultimate no toque plantam a bomba com a mão esquerda.** O estilingue acompanha a mão direita. E fica livre. O plantio usa a orientação do corpo e a superfície sob a mão. A mira da câmera continua disponível para os tiros e para a fumaça.

## Animação e contato

O arquivo de partida foi o Tanuki_PvPx.blend da revisão com a corrida de balanço lateral e os testes de rede. As curvas de Guarda, Corrida, Tiro_Basico, Tiro_Ricochete, Bomba_Fumaca e Dash_Curto conferem com o original. A revisão usa o mesmo esqueleto, com articulação adicional para o polegar e a abertura da mão esquerda e um osso chamado Base_Bomba.

| Quadros a 30 fps | Movimento |
|---|---|
| F1–3 | Firma os pés, baixa o quadril, busca a bomba e recolhe a arma |
| F4–6 | Mostra o disco do lado da manga esquerda |
| F7–9 | Dobra os joelhos e aproxima a base do piso |
| **F10 · 0,300 s** | **PLANTAR_BOMBA**. A mão abre, a peça da mão some e a área invisível começa a existir no cenário |
| F11–13 | Retira a mão, com as botas apoiadas |
| F14–19 | Retorna à guarda ou retoma a corrida pela entrada de movimento |

O marcador está na Action **Bomba_Invisivel_Colocar** do Blender e nos metadados da animação GLB. O Godot atravessa o instante de 0,300 s no relógio da física e consome o evento uma única vez. F1 corresponde a 0 s.

## Valores de revisão

| Parâmetro em dados/tanuki.tres, recurso h4 | Valor |
|---|---:|
| Distância horizontal da raiz ao centro · alcance | 0,461 m |
| Composição da posição na pose aprovada | 0,405 m para o lado da mão e 0,220 m para a frente |
| Raio horizontal de contato dos pés · raio | 0,150 m |
| Dano · dano | 16 PV |
| Impulso horizontal antes do modificador de massa · extra | 9 m/s |
| Recarga · recarga | 7 s |

A consulta de plantio confere o caminho e o apoio do disco no início e repete a consulta no contato. No pacote, o piso pode variar até 2,5 cm em relação à sola do Tanuki. A detecção usa os pés de um rival vivo, apoiados a até 3,5 cm da altura da superfície. O anfitrião testa o segmento percorrido em cada passo de física. Uma bomba permanece no cenário depois da recarga e cada instância só é consumida uma vez. O impacto reproduz um anel curto no piso. O plantio não envia a posição de uma bomba armada ao cliente adversário.

## Resultados

- **Godot 4.7.2.** Os 33 testes do Tanuki passaram a 30, 60 e 120 Hz. A suíte geral passou em 163/163 verificações.
- **PC e toque.** Eventos de teclado R e de toque no botão de ultimate chegaram à criação da mesma área. E ficou inativo. Também foram exercitados os cinco botões e a independência entre joystick, câmera e dedo de ação.
- **Colisão e estado.** Foram exercitados muro, borda com apoio parcial, falta de piso, obstáculo introduzido durante a animação, interrupções antes e depois de F10, outro andar, passagem aérea e passagem lateral. Um rival já sobre o ponto teve de sair e voltar. Tanto a investida rente ao chão quanto a travessia completa entre duas amostras acionaram a bomba. Ao coincidir com o centro, o alvo foi empurrado na direção de entrada. O teste junto ao muro confirmou que a cápsula do alvo parou na parede. Reiniciar o Treino removeu a área.
- **Dano e demonstração.** Na gravação, a Pantera tinha 120 PV após o plantio e ficou com 104 PV após pisar. O Tanuki atravessou a área e se afastou. A demonstração usa a câmera normal do Treino. O final repete o plantio e a pisada em câmera lenta com ampliação da mesma captura.
- **Rede.** Duas instâncias do Godot trocaram comandos via ENet na mesma máquina. Os ensaios alternaram o Tanuki entre anfitrião e convidado. O cliente reproduziu os sete clipes e os três projéteis das demais habilidades. A ultimate não gerou um quarto projétil. A vida dos jogadores convergiu e a detonação aplicou o dano uma única vez.
- **Visual.** Conferência frontal, lateral e traseira. Os pés e a raiz variaram menos de 0,01 mm nos 19 quadros amostrados. A base importada no Godot ficou a menos de 1 mm do ponto armado no teste de piso plano. Na descida, a comparação geométrica dos quadros visíveis encontrou folga entre o corpo inferior do disco e a mão, e entre o estilingue e a bomba. Os dedos seguram a parte superior da peça.
- **Limites.** Toque emulado no Godot. Teste manual em celular físico, desempenho móvel e redes externas com latência e perda de pacotes continuam pendentes. Entrega local para revisão.

## Reprodução

Abra project.godot e selecione o Tanuki no Treino. Para assistir à sequência gravada, abra testes/tanuki_demo.tscn e pressione F6. A cena testes/tanuki_revisao.tscn executa os testes do personagem. O projeto usa o pacote de Treino sobre a revisão cb28d08 do PvPx.
