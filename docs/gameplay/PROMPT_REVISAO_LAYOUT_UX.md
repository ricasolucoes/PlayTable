# PlayTable | Revisão de layout e experiência de jogo

Copie a partir de **Missão** para iniciar a revisão. Por padrão, os agentes vão jogar, investigar e propor correções. Para implementar e testar as correções na mesma execução, troque a linha **Modo** por **Modo — revisar e corrigir**.

## Missão

Revise minuciosamente cada jogo do PlayTable com **um subagente exclusivo por jogo**. Atue como coordenador e responsável pela qualidade da coleção. Quero conseguir entrar em cada jogo, entender o objetivo, fazer a primeira jogada, reconhecer a resposta, corrigir um erro e concluir ou retomar a partida sem precisar de ajuda externa.

**Modo — revisar.** Preserve o código do produto. Entregue evidências, propostas concretas e testes de reprodução. No modo **revisar e corrigir**, implemente também as melhorias justificadas, crie testes de regressão e repita a validação antes de encerrar.

Use Batalha Naval como referência de cuidado com espaço de jogo, gestos, animação, som e testes. Preserve a identidade de cada modalidade. Inclua o próprio Batalha Naval na revisão e procure problemas que ainda restem nele.

## Coordenação

1. Leia as instruções do projeto, confira branch, HEAD, alterações locais, índice e processos ativos. Trabalhe na pasta e branch atuais. Preserve integralmente as alterações de outras sessões. Respeite a trava de banco, a separação de organizações e as restrições de APIs. Use apenas os subagentes nativos autorizados nesta tarefa, sem scripts de orquestração via APIs GPT.
2. Monte o inventário atual com `core/configs/GameCatalog.gd`. Una `get_board_games()`, `get_card_games()` e `get_casino_games()`. A função `get_all_games()` reúne apenas as duas primeiras listas. Confira ID, título traduzido, cena, modos declarados, disponibilidade real e caminhos pelos menus. Elimine duplicações por ID e investigue divergências.
3. Registre uma fila com jogo, ID, cena, modos, agente, estado, evidências, pendências e resultado. O inventário abaixo é uma referência inicial. Atualize-o conforme o checkout. Liste cenas fora do catálogo em separado, identifique componentes auxiliares e explique qualquer exclusão. Não reative jogos.
4. Crie um agente novo por ID, nomeado `ux_<id>`, e envie a ficha de trabalho abaixo já preenchida. Cada agente acompanha seu jogo até a validação final. Execute em lotes conforme os limites do ambiente. Ao terminar um jogo, libere a vaga e abra o próximo agente. Se uma vaga estiver temporariamente indisponível, mantenha o jogo na fila. Não delegue vários jogos ao mesmo agente nem crie agentes aninhados.
5. Cada agente usa seu próprio perfil descartável e sua pasta de evidências fora do repositório. Organize capturas gráficas e escuta de áudio uma por vez para evitar disputa por foco e mistura de sons. Preserve as janelas e os processos abertos pelo usuário. Centralize importações, compilações e a suíte completa. Evite que vários processos gravem o mesmo cache ou arquivo simultaneamente.
6. No modo de correção, cada agente edita apenas arquivos exclusivos de `games/<id>/` e testes exclusivos daquele jogo. O coordenador resolve mudanças em `shared/`, `core/`, traduções, recursos e testes compartilhados. Confirme os consumidores de cada componente e reteste todos os jogos afetados. Antes de escrever, confira `git status --short`, existência do caminho e conteúdo atual. Preserve trabalhos concorrentes. Sem troca de branch, worktree, cópia do projeto, reset, stash, limpeza, commit, push ou publicação.
7. Use perfis locais descartáveis, dados fictícios e ambientes de teste existentes. Não use contas reais, servidores de produção, fichas do jogador ou operações financeiras. Não altere banco, migrações, regras, probabilidades, economia, progressão nem desbloqueios. Quando a validação depender de um recurso indisponível, identifique exatamente o limite e prossiga com os demais casos.

## Ficha de trabalho do subagente

Você é responsável exclusivamente por **<jogo>** (`<id>`), cena **<cena>**, modos **<modos>**. O modo da tarefa é **<modo>**. Seu cenário prioritário é **<cenário da tabela>**. Guarde as evidências em **<pasta exclusiva>**. Não abra outros agentes.

### Jogue e observe

- Entre pelo menu correspondente e confira a abertura direta da cena. Registre o que é possível entender nos primeiros cinco segundos, qual é a próxima ação e o que ocupa espaço sem ajudar a jogar.
- Percorra preparação, ajuda, primeira ação, meio da partida, estado de maior ocupação, jogada inválida, cancelamento, fim de partida, reinício e volta ao menu. Exercite vitória, derrota e empate quando aplicáveis. Teste o botão principal do resultado pela interface.
- Reproduza os modos realmente oferecidos. Em partidas locais, confira troca de vez e sigilo. Em rede ou mesa, verifique espera, desconexão e retomada em ambiente de teste. Identifique simulações e casos que dependem de dois aparelhos.
- Teste toques e arrastos passando pelo viewport. Inclua cantos, alvos vizinhos, soltura fora da área, toque duplo, entrada durante animação e perda de foco. Quando uma ação falhar, explique a consequência para o jogador e mostre como reproduzir.
- Confira enquadramento, área útil, proporção das peças, perspectiva, contraste, fontes, recortes, margens de segurança, mão cheia, teclado, rolagem, placar e mensagens. Verifique se a área clicável coincide com a arte e se o dedo esconde a informação necessária.
- Observe se é possível distinguir seleção, ação válida, bloqueio, turno, erro e resultado sem depender só da cor ou do som. Verifique se a animação explica o movimento, se a resposta da IA é legível, se o áudio ocorre no instante certo e se o reinício interrompe efeitos anteriores. Teste som desligado e movimento reduzido.
- Faça ao menos uma partida completa. Para alcançar estados raros, use cenários reproduzíveis e identifique os que foram preparados por código. Separe a prova de interação real da prova de lógica.

### Verifique os formatos

Use o Godot indicado por `scripts/godot_bin.sh` e confirme a versão em `.godot-version`. Capture a cena renderizada de verdade. Confira a dimensão da imagem final. O projeto pode iniciar com janela de 360 × 640 mesmo quando a área lógica é maior.

| Perfil | Dimensão de referência |
|---|---|
| Celular em pé | 720 × 1280 |
| Celular alto | 720 × 1600 |
| Celular deitado | 1280 × 720 |
| Tablet em pé | 720 × 960 |
| Tablet deitado | 960 × 720 |
| Desktop largo | 1920 × 1080 |

Para cada formato, capture a abertura e o estado mais cheio da partida. Registre também seleção, erro e resultado no formato que melhor exponha cada problema. Confira português, inglês e espanhol, sobretudo os textos mais longos e as telas mais estreitas. Diferencie formatos simulados no Godot, orientação disponível no aplicativo e dispositivos físicos efetivamente usados.

Aproveite `tools/shot.gd`, `tools/shot_call.gd`, `tools/shot_idioma.gd` e `tools/mobile_layout_audit.gd` onde servirem. Confira a lista real de cenas de cada ferramenta. Para animações, gestos e áudio, grave uma sequência curta e confira a reprodução. O modo headless atende testes de lógica e geometria. Para validar som, use saída de áudio ativa ou ouça a gravação com áudio real do motor.

### Cenário prioritário de cada jogo

Use a linha do seu ID como ponto de partida. Adapte os gestos às regras e ações que o jogo realmente oferece.

| ID | Situação que precisa ser demonstrada |
|---|---|
| `quatro_em_linha` | Mire nas colunas extremas, tente uma cheia e acompanhe a queda até a linha vencedora. |
| `jogo_da_velha` | Diferencie jogador e adversário, teste uma casa ocupada e verifique vitória e empate. |
| `damas` | Faça captura em cadeia, confira os destinos permitidos e reconheça uma peça promovida. |
| `batalha_naval` | Arraste um navio pela ponta, gire na borda, corrija a mira, cancele e acompanhe água, acerto e afundamento. |
| `reversi` | Confira casas válidas, virada de peças em várias direções e passagem da vez sem jogada. |
| `mancala` | Escolha uma cova cheia e acompanhe a última semente, captura e turno adicional. |
| `ludo` | Distinga peões empilhados, saídas, capturas e chegada com mais de uma opção de movimento. |
| `senet` | Confira sentido do percurso, casas especiais e retirada de peças no fim. |
| `solitario` | Selecione uma esfera, complete um salto e confira a indicação de fim sem movimentos. |
| `campo_minado` | Distinga abrir e marcar, inclusive nos cantos, e confira a revelação após uma mina. |
| `sudoku` | Alterne célula e teclado, diferencie números fixos e editáveis e confira conflitos. |
| `domino` | Com a mão cheia, escolha entre duas pontas válidas e confira orientação, compra ou passe. |
| `hanoi` | Mova o menor disco, tente uma posição inválida e confira o encaixe entre torres cheias. |
| `nim` | Selecione e revise uma retirada e confira se o resultado da última peça está claro. |
| `gamao` | Confira pilhas altas, dados disponíveis, retorno da barra e retirada de peças. |
| `caminho_numerico` | Trace um caminho junto à borda, volte uma casa e tente passar por uma posição inválida. |
| `paciencia` | Mova uma sequência longa, teste uma coluna vazia e alcance cartas parcialmente cobertas. |
| `paciencia_spider` | Com colunas longas, confira seleção parcial, distribuição e remoção de sequência completa. |
| `memoria` | Toque rapidamente numa terceira carta enquanto um par incorreto está virando. |
| `blackjack` | Acompanhe uma mão longa, total com ás, vez da banca e resultado antes da próxima rodada. |
| `unolike` | Use uma mão extensa, escolha uma cor, confira compra acumulada e mudança do sentido. |
| `poker` | Marque cartas para manter, troque as demais e confira combinação e tabela de pagamento. |
| `roleta_americana` | Distinga 0 e 00, posições vizinhas e fichas acumuladas. Acompanhe fechamento e número sorteado. |
| `keno` | Selecione números nas bordas e diferencie escolhidos, sorteados e acertos no resultado. |
| `baccarat` | Acompanhe a distribuição, a terceira carta quando houver e a leitura do lado vencedor. |
| `caca_niqueis` | Confira travamento durante o giro e a identificação de símbolos e linhas premiadas. |
| `roda_da_fortuna` | Compare o segmento sob o ponteiro com o resultado após a desaceleração. |
| `dragon_tiger` | Verifique se a mesa fica estável ao revelar cartas, exibir histórico e apresentar empate. |
| `dados_blefe` | Confira dados privados, lance vigente, próximo lance possível, contestação e revelação. |
| `onde_esta_as` | Acompanhe as trocas e verifique se a carta tocada corresponde à escolhida na revelação. |
| `purrinha` | Confira escolha oculta, palpites, revelação do total e mudança de quem começa. |
| `truco_paulista` | Identifique vira, manilhas, pedido de aumento e opções de resposta. |
| `truco_mineiro` | Confira manilhas fixas, valor da mão e respostas ao aumento conforme esta variante. |
| `buraco` | Confira mão cheia, jogos baixados, compra do lixo e identificação de canastras. |
| `cacheta` | Diferencie compra, organização da mão, descarte e batida. |
| `pife` | Confira seleção de cartas sobrepostas, formação dos jogos e descarte final. |
| `fodinha` | Compare palpite, vazas conquistadas, vez atual e fechamento da rodada. |
| `sete_e_meio` | Diferencie meio ponto, total atual, decisão de parar e estouro. |
| `batalha_dados` | Acompanhe cada dado desde a jogada até a comparação e atualização do placar. |
| `stop` | Abra o teclado em campos baixos, troque de categoria e confira o tempo e a revisão das respostas. |

A referência inicial cobre 16 jogos de tabuleiro, 6 de cartas e 18 no menu Cassino. Confira também as cenas de `copas`, `general`, `trilha` e `xadrez` fora do catálogo. Se ainda forem jogáveis, faça uma rodada complementar de revisão, com um agente por cena e resultado separado. Mantenha essas cenas fora dos menus. Pastas só com regras, scripts sem cena de entrada ou recursos auxiliares ficam no inventário técnico.

### Entregue a revisão individual

Abra com o maior obstáculo para jogar e algo que deve ser preservado. Para cada problema, informe gravidade, estado, formato, idioma, passos, comportamento observado, impacto, evidência e correção proposta. Use P0 para bloqueio ou perda de estado, P1 para erro de interação ou informação essencial ilegível, P2 para dificuldade recorrente e P3 para refinamento visual. Não invente falhas para cumprir uma cota.

Mostre uma proposta concreta para os principais ajustes. Por exemplo, indique o que sai da área de jogo durante a partida, quanto espaço é recuperado e qual gesto ou decisão fica mais fácil. Inclua um esquema da tela quando houver mudança de composição. Descreva como verificar o resultado e indique arquivos e testes relevantes.

No modo **revisar e corrigir**, reproduza o problema, registre o antes, implemente, adicione um teste que detecte a regressão e capture o depois com o mesmo estado, idioma e tamanho. Preserve a arte própria do projeto e as convenções dos componentes compartilhados. Quando a mudança depender de outro arquivo, envie ao coordenador uma solicitação precisa e valide de novo após a integração.

## Fechamento pelo coordenador

- Confira a cobertura de cada ID e mantenha uma tabela com jogo, modos e formatos verificados, problema principal, prioridade, evidência, estado e pendências. Separe o que foi observado, corrigido, retestado e o que continua sem validação.
- Agrupe causas comuns por componente e informe todos os jogos afetados. Preserve conclusões específicas quando dois jogos tiverem necessidades diferentes. Confira pessoalmente os problemas P0 e P1 e as capturas que sustentam cada conclusão.
- No modo de correção, execute os testes focados de cada jogo, os testes de toque, layout e idiomas e a suíte completa com `tests/run_gut.sh` após a integração. Examine erros do motor, testes ignorados e avisos além do código de saída. Identifique falhas paralelas com evidências.
- Entregue um índice navegável com links para os relatórios, capturas e vídeos por jogo. Abra o resumo com os cinco problemas de maior impacto, se houver, e a ordem recomendada de ação. Informe quantos jogos foram inventariados, jogados até o fim, corrigidos e validados. Não declare cobertura total enquanto houver jogos sem resultado identificado.
