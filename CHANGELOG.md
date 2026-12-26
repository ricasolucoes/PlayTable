# Release Notes

---

## [Futuro]

- [ ] **Overlay de vitória de 3 s com o Veo** — só se o orçamento do APK sobreviver ao lote acima; senão vai para `fastlane/` com `.gdignore`
- [ ] **Os 70 ids vazios em `core/configs/play_games_ids.json`** — só o Play Console resolve

## [Unreleased](https://github.com/ricagames-studio/PlayTable/compare/v0.14.0...develop)

---

## [v0.14.0 (2026-12-25)](https://github.com/ricagames-studio/PlayTable/compare/v0.13.0...v0.14.0)

### 🎨 Melhorias

- [x] **Quem começa** — alterna a cada revanche nos jogos de duas pessoas em rede.
- [x] **Pessoa parada** — quem passa 3 minutos sem tocar na tela na própria vez é avisado e deixa a mesa.
- [x] **Cartão de resultado** — tocar fora dele mantém o botão de jogar de novo.
- [x] **Regras em rede** — Blefe, Stop e Batalha de Dados explicam como a partida em rede funciona.

### 🐛 Correções

- [x] **Damas** — só perde por falta de jogada quem está na vez, e vinte lances de dama de cada lado sem captura empatam.
- [x] **Gamão** — quem pode usar os dois dados é obrigado a usar; se só um cabe, tem de ser o maior.
- [x] **Truco** — a resposta a um pedido não vale para o pedido seguinte.
- [x] **Dica em rede** — não aparece mais em Buraco, Cacheta e Pife.
- [x] **Partidas acumuladas** — muitas partidas do mesmo jogo sem abrir o Cassino não travam mais as mesas.

- [x] **Revanche em rede** — a rodada nova abre na mesma ordem em todos os aparelhos, mesmo se alguém sai naquele instante. Se quem abriu a sala sai, o pedido passa para quem fica no lugar.
- [x] **Fim de partida em rede** — a última jogada não se perde quando a sala fecha, e o resultado continua na tela depois que o adversário sai.
- [x] **Procura no Wi-Fi** — continua quando a internet não responde.
- [x] **Texas Hold’em em rede** — a mão seguinte espera o resultado terminar de aparecer em cada aparelho, e a máquina que assume o primeiro lugar também aumenta a aposta.
- [x] **21 em rede** — a queda da sala no meio da rodada devolve o botão de jogar de novo.
- [x] **Memória, Gamão, Damas e Quatro em Linha em rede** — retrato do vencedor, dados e jogadas soltas depois da queda.
- [x] **Mesas do Cassino** — a saída é reenviada se a rede falhar, e uma jogada recusada atualiza o saldo antes da próxima.

### 🔧 Técnico

- [x] **Salas:** protocolo 3. O servidor atende também a versão 2, em salas separadas.
- [x] **Serviço do cassino:** encerra e reabre depois de falha persistente de gravação.

---

## [v0.13.0 (2026-12-24)](https://github.com/ricagames-studio/PlayTable/compare/v0.12.0...v0.13.0)

### 🎨 Melhorias

- [x] **Apostas no Texas Hold’em** — atalhos de valor (2×, 3× e 4× antes do flop; ⅓, ½ e o pote depois) e All-in com o total. Segurar − ou + corre o valor, e o controle deslizante ficou do tamanho do dedo.
- [x] **Política de privacidade** — link nos ajustes do menu principal.
- [x] **Salas de todos os jogos** — a tela Online abre com todas as salas públicas. Os jogos aparecem só em Filtrar e em Novo jogo.
- [x] **Acesso ao Cassino** — as moedas ficam no topo do Início e abrem o Cassino com um toque. A tela Jogos ganhou a aba Cassino, e o Voltar retorna para ela.
- [x] **Campo Minado por gestos** — um toque abre a casa; segurar ou tocar duas vezes põe e tira a bandeira.
- [x] **Filtros do catálogo** — cada filtro ligado vira uma etiqueta fixa no topo, que sai com um toque. As opções mostram quantos jogos trazem, e o filtro não fica mais salvo ao fechar o aplicativo.
- [x] **Texas Hold’em com nome próprio** — o Poker aparece como Texas Hold’em em Cartas e também no Cassino, separado do Video Poker. A busca encontra por “poker” e por “texas”.

---

## [v0.12.0 (2026-12-22)](https://github.com/ricagames-studio/PlayTable/compare/v0.11.1...v0.12.0)

### ✨ Novidades

- [x] **Amigos** — adicionar por código, aceitar, bloquear, ver quem está online e convidar para uma sala. O nome é sorteado e a conta pode ser apagada no aplicativo.
- [x] **Video Poker separado do Poker** — o Video Poker passou para o Cassino, com cena, regras e fichas próprias. O Poker fica em Cartas e abre direto no Texas Hold’em.
- [x] **Partidas online em 27 jogos** — de 2 a 6 aparelhos na mesma mesa, no Wi-Fi sem internet ou de qualquer lugar por código, sala aberta ou partida rápida. Quem perde o sinal volta para o mesmo lugar sem perder jogadas.
- [x] **Mesa que continua** — nos jogos de várias pessoas, a partida segue quando alguém sai.
- [x] **Navegação fixa** — Início, Jogos, Online e Perfil ficam no rodapé do telefone e na lateral em tela larga.
- [x] **Página do jogo** — capa, descrição, modos, conquistas e últimas partidas, com as opções de jogar aqui ou online.
- [x] **Busca e favoritos** — a busca encontra o jogo em qualquer categoria e ignora acentos. A estrela guarda o jogo em Favoritos.
- [x] **Perfil com apelido, avatar e histórico** — o perfil mostra as últimas partidas, os jogos mais jogados e as estatísticas. O apelido é opcional e não aparece nas salas online.
- [x] **Jogos de Festa** — módulo novo com Dados do Blefe, Batalha de Dados, Purrinha, Onde está o Ás? e Stop.

### 🎨 Melhorias

- [x] **Cartas fora do Cassino** — Truco Paulista, Truco Mineiro, Fodinha, Buraco, Cacheta, Pife e Sete e Meio estão em Cartas. O Cassino mostra só os jogos de aposta.
- [x] **Menus** — duas colunas, seções por tipo de jogo e capas sem texto, fotografadas no próprio jogo.
- [x] **Início** — o último jogo aparece primeiro, para continuar com um toque.
- [x] **Salas online** — a tela separa internet e Wi-Fi, e a sala mostra quem chegou e os lugares livres.
- [x] **Tablet e tela larga** — início, catálogo, perfil e salas ganham colunas em vez de esticar.
- [x] **Mesas** — os jogos ganham o salão do Poker ao fundo, tampo de feltro ou madeira, placas de estado e botões no mesmo estilo.

### 🐛 Correções

- [x] **Mesa branca no Nim, na Torre de Hanói e no Resta Um** — os nomes `wood_walnut` e `wood_maple` não existiam na tabela de materiais e a mesa saía de marfim.
- [x] **Mesa parada em Dragão x Tigre** — as cartas não mudam mais de lugar quando o resultado aparece.
- [x] **Coleção sem efeito** — o verso de carta escolhido vale nas mesas de baralho, a moldura contorna o avatar e a mesa aparece no alto do perfil. O Jogo da Memória e o Jogo de Cores mantêm o verso próprio.
- [x] **Nome do jogo cortado na barra** — nomes longos quebram em duas linhas.

### 🔧 Técnico

- [x] **Serviço de amigos** (`core/services/FriendsService.gd`, `rust/rooms/src/friends.rs`) — presença e convites só em memória, com passe assinado pelo RicaGames. O protocolo das salas não mudou. Ver `docs/server/amigos.md`.
- [x] **Peças compartilhadas da mesa** (`shared/table/`) — `TableRoom`, `TableSeat`, `TableStyle` e `TableGlyph`. As regras visuais estão em `docs/DIRECAO_VISUAL.md`.
- [x] **Peças das telas fora da partida** (`core/telas/HubUI.gd`, `HubPage.gd`, `HubSheet.gd`) — botões, abas, superfícies, navegação e folha modal. O `test_hub` mede as telas em 12 resoluções e três idiomas.
- [x] **Capas em segundo plano** — o cartão pede a arte quando chega perto da tela. O catálogo inteiro abre em 66 ms no Mac, contra 307 ms carregando tudo antes.
- [x] **Ferramentas** — `tools/shots.sh` captura várias telas num processo só, `tools/cover.sh` refaz as capas e `tools/test_only.sh` roda um arquivo de teste. As três usam uma fila comum.

---

## [v0.11.1 (2026-12-20)](https://github.com/ricagames-studio/PlayTable/compare/v0.11.0...v0.11.1)

- Em Damas, o tabuleiro destaca as capturas obrigatórias e limpa a seleção ao reiniciar durante um arraste.
- Em partidas locais para duas pessoas, o painel de resultados oferece uma nova partida sem sugerir avanço de nível. Empates deixam de repetir o título.
- Melhoramos os gestos no Texas Hold’em e ajustamos o tabuleiro e os controles em jogos como Xadrez, Memória e Quatro em Linha.

---

## [v0.11.0 (2026-12-20)](https://github.com/ricagames-studio/PlayTable/compare/v0.10.1...v0.11.0)

### ✨ Novidades

- [x] **Texas Hold’em** — enfrente quatro adversários virtuais ou escolha o Video Poker na mesma sala. Cada mesa mantém suas fichas.
- [x] **12 jogos no Cassino sem gastar PT** — Dados do Blefe, Onde está o Ás?, Purrinha, Truco Paulista, Truco Mineiro, Buraco, Cacheta, Pife, Fodinha, Sete e Meio, Batalha de Dados e Stop. No Stop, de duas a seis pessoas jogam no mesmo aparelho.
- [x] **Mesas compartilhadas** — Dragão x Tigre e Dados do Blefe agora aceitam até seis pessoas quando conectados ao servidor. No Blefe, cada participante só vê os próprios dados até alguém desafiar a aposta.

### 🎨 Melhorias

- [x] **Xadrez** — novo motor de jogo, histórico de lances, escolha de lado e opção de desfazer.
- [x] **Paciência e Spider** — arraste sequências entre as colunas e confira os naipes e os destinos antes de soltar.
- [x] **Batalha Naval** — arraste os navios da bandeja para o mapa, ajuste a mira e solte para disparar. Os cascos acompanham o movimento da água e aparecem no mapa inimigo quando afundam.
- [x] **Fichas de 1 PT e probabilidades** — nos seis jogos com moedas virtuais, a ajuda mostra as chances de ganhar, perder ou manter o saldo. As moedas continuam sem valor monetário.
- [x] **Carteira por instalação** — a conexão identifica a instalação e preserva o histórico da carteira local ao sincronizar.

### 🐛 Correções

- [x] **Reinício de partidas** — a troca de modo cancela jogadas pendentes da máquina e impede que um resultado anterior bloqueie a nova partida. No Gamão, Desfazer recupera uma jogada e um dado por vez.
- [x] **Toques** — gestos cancelados e toques duplos rápidos deixam de confirmar uma segunda ação nos jogos sociais e nas rodadas do Cassino.
- [x] **Dragão x Tigre** — as cartas entram viradas para baixo antes do fechamento e são reveladas no mesmo lugar. Abrir o histórico não desloca a mesa.

### 🔧 Técnico

- [x] **Versões e notas das lojas** — Android código `20` e iOS build `31`. Os testes conferem se os dois scripts usam a mesma versão e exigem notas próprias para cada idioma do Google Play.

---

## [v0.10.1 (2026-12-15)](https://github.com/ricagames-studio/PlayTable/compare/ios-v0.9.2...v0.10.1)

### ✨ Novidades

- [x] **Cassino e carteira virtual** — partidas concluídas nos jogos clássicos rendem moedas PlayTable. O Cassino fica disponível com 10 moedas e após o aceite do aviso. As moedas não têm valor monetário.
- [x] **Seis modalidades** — Roleta Americana com `0` e `00`, Keno, Baccarat, Caça-níqueis, Roda da Fortuna e Dragon Tiger. Todos têm modo individual. Com o serviço configurado, a Roleta também oferece mesas compartilhadas de até seis pessoas.

### 🎨 Melhorias

- [x] **Fichas Android em português, inglês e espanhol** — textos locais destacam desafios e conquistas locais, mantêm os 22 jogos acessíveis desde o início e explicam o multiplayer online opcional; publicação ainda pendente

### 🐛 Correções

- [x] **Cartas e peças de Damas pretas no iPhone** (`shared/3d/Quality3D.gd`) — no iPhone 11 (Metal, renderer mobile) todo material com textura e filtro anisotrópico dava "Failed to compile Metal library" e a malha saía preta: o baralho inteiro de Copas, Paciência, Spider, 21, Pôquer e UNO, e a arte gerada das peças de Damas. O filtro agora sai de `Quality3D.texture_filter()`, sem anisotrópico no iOS; os números do Campo Minado (`DecalGrid3D`) perderam o mesmo sampler. As peças de Damas voltam a usar a arte gerada no lugar dos discos lisos
- [x] **Emoji e símbolos em branco no iPhone** (`core/i18n/FontFallbacks.gd`) — o robô do modo, o troféu, o 👥, as setas de desfazer e os naipes dependiam do fallback de fonte do sistema, que o iOS não tem. Noto Emoji e Noto Sans Symbols vão no pacote como fallback da fonte padrão, com as métricas verticais ajustadas para não engordar nenhuma linha
- [x] **Xadrez e Trilha não abriam** — as duas cenas ainda usavam o `ModeSwitch`, apagado junto com o WIP; passaram para o botão de modo da barra, como Damas. No pacote exportado o Xadrez também caía em "isn't a constant expression" nos `const := PackedInt32Array(...)`, que viraram `static var`
- [x] **Sudoku torto** — cada casa media o próprio texto e a casa preenchida saía mais alta que a vazia; agora é um quadrado do tamanho que a faixa permite, com o teclado ocupando a largura
- [x] **Texto de status ilegível sobre mesa clara** — o véu da barra era desenhado por cima do status e o apagava, e com o notch ele acabava antes da própria barra. Véu atrás do 2D, até o fim do cabeçalho, e contorno escuro no placar e no status
- [x] **A mão do UNO saía cortada**, **a tabela do Pôquer cobria o status**, **o Memória cortava a última fileira e mostrava 0/8 com 10 pares**, **o botão de modo do General caía em cima do status** e **a barra da Spider cortava os rótulos**
- [x] **Moldura do Reversi e de Damas em retalhos** — o topo da moldura e o feltro ficavam no mesmo plano e brigavam no depth buffer; o feltro desceu 4 mm e a moldura subiu 8 mm
- [x] **Botões do rodapé vazando da tela** (`shared/BaseGame.gd`) — a faixa de baixo descontava a margem de dentro da própria altura; o "Jogar de novo" do 21 saía da tela de vez em quando (o teste M6 falhava intermitente também na `master`)
- [x] **Teste do painel de regras dependia do idioma da máquina** (`tests/gdscript/integration/test_rolagem.gd`) — em espanhol a regra do gamão cabe inteira na tela e o teste falhava por não ter o que rolar; agora fixa `pt_BR` pelo `LocaleManager` antes de montar a cena e devolve o idioma anterior no `after_each`
- [x] **Dominó com a orientação da pedra copiada na cena** (`games/domino/DominoGame.gd`) — o jogador e a IA tinham cada um a sua conta inline para virar a pedra, e `DominoRules.orient_tile_for_side`, a que a suíte cobria, não era chamada por ninguém. As duas jogadas passam por `assentar_pedra()`, que chama a regra; teste pela cena nas duas pontas e guarda contra a cópia voltar. Era o último resto do achado *Regras duplicadas* da v0.4.0

### 🔧 Técnico

- [x] **Versão** — PlayTable `0.10.1`, Android código `19` e iOS build `30`.
- [x] **Capturas no próprio aparelho** (`core/debug/DeviceShots.gd`) — com `--device-shots` (ou `Documents/device_shots.flag`) o app percorre as 31 telas, grava um PNG de cada em `Documents/device_shots/` e sai; com o gatilho `probe`, `MaterialProbe.gd` desenha um material por vez para achar o que o Metal não compila
- [x] **Os seis achados da v0.4.0 conferidos no código atual** — cinco já estavam resolvidos em versões anteriores e seguiam com `- [ ]`; agora marcados com a versão e o commit que os resolveu. Testes novos pela cena onde só a regra solta era testada: a cor do curinga da IA do UNO (jogado da mão e comprado, com desempate fixo) e o Quatro em Linha do toque na coluna até a vitória, conferindo que a ficha para no furo desenhado para ela
- [x] **Ficha da App Store revisada** (`fastlane/`, `export_presets.cfg`) — marketing aponta para o repositório no GitHub e suporte para o contato da RicaSoluções, nos três idiomas; as notas da revisão descrevem o vídeo anexado hoje (iPhone 11, iOS 18) e citam as fontes Noto sob a SIL OFL 1.1, cuja licença (`shared/assets/fonts/OFL.txt`) passa a ir no pacote; `content_rights_contains_third_party_content` vira `true`. Com `IOS_SUBMIT_FOR_REVIEW=true`, o envio para a revisão para com erro enquanto faltar a gravação nova (`playtable_review_demo_latest_ios.mp4`) ou as notas ainda falarem da antiga

---

## [v0.9.2 (2026-09-22)](https://github.com/ricagames-studio/PlayTable/compare/v0.9.1...ios-v0.9.2)

### ✨ Novidades

- [x] **PlayTable no iPhone e no iPad** (`export_presets.cfg`, `scripts/ios_export.sh`) — primeira versão iOS, 0.9.2 (build 25), com o mesmo número de versão do Android. O preset exporta o projeto Xcode com o time da conta, alvo mínimo iOS 15 e o addon `jogos_core` dentro do pacote
- [x] **Cromo de jogo compartilhado para o celular** (`shared/ui/GameTopBar.gd`, `addons/jogos_core/screen/`) — barra de topo, faixas de HUD e tokens de interface (raio, toque mínimo, cores) iguais em todos os jogos; os HUDs passaram para as faixas seguras e o `fit_table` mede a área útil já sem o notch
- [x] **Tabuleiro do Ludo refeito para o celular** (`games/ludo/`) — casas, bases e peões redesenhados para ler a meio metro do rosto
- [x] **Cinco jogos ganharam a mesa compartilhada** (`shared/ui/ModeSwitch.gd`) — Damas, Reversi, Mancala, Senet e Ludo passam a aceitar duas pessoas no mesmo aparelho, e não só uma pessoa contra a máquina. Eram cinco jogos anunciando "vs IA" e nada mais; agora o menu diz "2 Jogadores" neles porque o jogo faz jus ao rótulo. O botão de modo é um só, no mesmo canto de todos: no Ludo a mesa de dois usa os quadrantes opostos — vermelho e verde, como se joga um Ludo de dois de verdade —, e os peões dos assentos que não jogam saem da mesa em vez de ficarem parados na base parecendo esquecidos. No Mancala as seis covas de cima passaram a ter anel e a responder ao toque, que era o que faltava para o segundo jogador existir

### 🐛 Correções

- [x] **A interface não fica mais sob o notch nem sob a barra de gestos** (`addons/jogos_core/screen/jogos_safe_area.gd`) — o recorte seguro vinha do iOS em pixels e a janela em pontos, a conta rejeitava o recorte e o inset caía para zero: a barra de perfil e o botão de voltar ficavam atrás da Dynamic Island. Agora a conta reconhece a densidade da tela, e no retrato do iOS há um piso de topo e de rodapé mesmo antes de o sistema informar o recorte; o menu reenquadra a barra quando a viewport muda
- [x] **A navegação responde ao toque no iPhone** (`addons/jogos_core/input/jogos_tap_button.gd`) — botões que trocavam de foco ou de tela no meio do toque paravam de responder; o toque agora é tratado pelo botão do próprio addon
- [x] **As peças pretas de Damas e de Reversi se distinguem do tabuleiro** (`shared/3d/MaterialFactory3D.gd`) — no renderer móvel, sem SSAO, as duas cores viravam o mesmo borrão escuro. Cada lado ganhou material próprio: marfim acetinado claro e obsidiana polida com contraluz
- [x] **As cartas aparecem antes de o atlas aquecer** — a primeira mão abria com cartas invisíveis até a textura terminar de carregar
- [x] **O Sudoku cabe na faixa segura** e **o General volta a abrir**

### 🔧 Técnico

- [x] **Modularização em `jogos_core`** — tela, entrada e autoloads canônicos saíram para `addons/jogos_core/`, reaproveitáveis pelos outros jogos da pasta
- [x] **Publicação automática na App Store** (`.github/workflows/release-appstore.yml`) — tag `ios-v*` exporta, assina e envia ao TestFlight; `workflow_dispatch` escolhe TestFlight ou App Store, com capturas de iPhone e iPad e nomes localizados aceitos pela loja
- [x] **Pré-aquecimento dos materiais 3D** no menu, em `call_deferred`, para o primeiro jogo não travar

---

## [v0.9.1 (2026-09-08)](https://github.com/ricagames-studio/PlayTable/compare/v0.9.0...v0.9.1)

### ✨ Novidades

- [x] **Partida pela internet, de verdade** (`core/net/NetworkManager.gd`, RicaGames) — a porta "pela internet" do lobby deixou de cair em "online indisponível". Ela apontava para `wss://playtable.ricasolucoes.com.br`, um domínio que nunca teve DNS: nenhuma partida online jamais chegou a sair. Agora a sala é cadastro no RicaGames (`POST https://games.ricasolucoes.com.br/api/v1/rooms`) e devolve um código de cinco caracteres, sem O/0 nem I/1, que o jogador dita ao amigo pelo telefone; a partida em si corre num relay WebSocket ao lado do Laravel, porque o PHP responde a um pedido e morre, e uma partida dura minutos. **Nenhum RPC mudou**: quem joga Jogo da Velha, Quatro em Linha ou Reversi não sabe se a jogada foi pela rede local ou pela internet. O endereço do socket vem na resposta da sala, não no código do aplicativo — mudar o relay de máquina não pede versão nova
- [x] **A frota da Batalha Naval é posicionada pelo jogador** (`games/batalha_naval/`) — a partida abre num modo de posicionamento: navio a navio, do porta-aviões ao destroyer, tocando no próprio mapa; o navio nasce centrado no dedo e encostado na borda quando falta espaço, **Deitado/De pé** troca o eixo, **Sortear** resolve a frota inteira de uma vez e **Começar** só acende com os cinco na água. Tocar num navio já posto o devolve para a mão. Antes a frota do jogador era sorteada junto com a da IA: metade de uma batalha naval é escolher onde esconder os navios, e essa metade não existia
- [x] **A mão do adversário no UNO fica na mesa** (`games/unolike/UnoLikeGame.gd`) — um leque de cartas de costas no alto do feltro, uma por carta, que cresce e encolhe com a mão da IA. O número existia só como um dígito no canto da barra, ao lado do próprio placar; agora quem está com uma carta só se lê de relance

### 🎨 Melhorias

- [x] **Escolher o peão no Ludo é tocar no peão** (`games/ludo/`) — a tira de botões "Peão 1".."Peão 4" no pé da tela saiu. O peão que pode andar levanta, o anel acende na casa onde ele pararia, e vale tocar no peão, tocar no anel, ou arrastar um até o outro. O próprio dado da mesa também rola no toque
- [x] **O modal de cor do UNO cabe e escurece a mesa** — os quatro botões estavam espremidos numa caixa de 360x200 e pintados por `self_modulate`, que o tema comia; agora são quatro alvos de 176x96 na cor de verdade, com véu por trás

### 🐛 Correções

- [x] **O aplicativo da loja abria em “Unable to set up the Godot Engine! Aborting”** (`build_aab.sh`) — o AAB publicado não levava o jogo dentro: `base/assets/` tinha **um** arquivo, `main.pck`, e nenhum `project.binary`. No Android a engine lê `res://` pelo AssetManager e o `Main::setup` procura `project.binary` na raiz de assets — o nome `main.pck` não existe em lugar nenhum da engine (conferido na `libgodot_android.so` e na `godot-lib.aar`), e um pacote só entraria por `--main-pack`, que sai de `assets/_cl_`, que este build não escreve. Sem achar o projeto o `Main::setup` falha, o `GodotLib.initialize` devolve `false` e o Java abre o alerta. Até a v0.7.0 o pck era escrito em `android/build/assets/`, que o gradle não lê: ele era ignorado e o AAB saía com os arquivos soltos que o `build_apk.sh` tinha deixado em `src/main/assets` — abria por acidente. A v0.8.0 apontou o pck para a pasta certa e passou a apagar a pasta antes, e com isso apagou a única coisa que fazia o pacote abrir: da v0.8.0 (code 14) à v0.9.0 (code 16), tudo o que subiu para a loja estava morto no boot, em qualquer aparelho. O AAB agora extrai os assets soltos como o APK já fazia (496 arquivos em `base/assets/`), e os dois scripts conferem `project.binary` dentro do artefato antes de dar o build por pronto
- [x] **O código da sala online aparece para quem a abriu** (`core/telas/LobbyScreen.gd`) — quem criava a sala ficava olhando "Conectando a Pela internet...", sem nada para dizer ao amigo. Agora lê-se "Sala ABCDE — esperando o amigo entrar", e o código chega antes mesmo de o socket abrir
- [x] **Escolher a cor depois do curinga não travava mais a partida** (`games/unolike/UnoLikeGame.tscn`) — as ligações dos quatro botões moravam na cena com a cor passada como número cru (`binds = [0]`, `[1]`, `[2]`, `[3]`), e em `Card.ColorType` esses números são `NONE`, `RED`, `BLACK` e `BLUE`: escolher "Vermelho" punha a mesa em "sem cor" e, dali em diante, carta nenhuma combinava. A cor agora sai do enum, no código
- [x] **As listas rolam no dedo** (`shared/ui/DragScroll.gd`) — a coleção do perfil, a tira de abas, os menus de jogos, o lobby, o painel de regras e a mão cheia do UNO ficavam presos na primeira tela. O `ScrollContainer` da engine rola na roda do mouse e na barra lateral, mas não no arrasto de toque: medido no 4.7.2 com evento sintético fiel, no `SubViewport` e na janela raiz, com e sem `--headless`, `scroll_vertical` termina em zero e `scroll_started` nunca sai. A rolagem passou a ser nossa — zona morta, inércia e `NOTIFICATION_SCROLL_BEGIN` para o botão sob o dedo não disparar quando o gesto vira rolagem
- [x] **O cartão do perfil deixa o dedo passar** (`shared/ui/UIKit.gd`) — `PanelContainer` nasce em `MOUSE_FILTER_STOP` e engolia o arrasto antes de ele chegar à rolagem; a carta do UNO fazia o mesmo com `accept_event()`, e por isso a mão cheia só respondia nas cartas já visíveis

---

## [v0.9.0 (2026-09-06)](https://github.com/ricagames-studio/PlayTable/compare/v0.8.1...v0.9.0)

### ✨ Novidades

- [x] **Partidas em rede** (`core/net/NetworkManager.gd`, `core/telas/LobbyScreen.tscn`) — Jogo da Velha, Quatro em Linha e Reversi entre dois aparelhos na mesma rede Wi‑Fi, ou no hotspot de um deles, sem servidor e sem cadastro: quem cria a sala vira servidor ENet e responde por UDP a quem procura na rede; o outro toca na sala da lista ou digita o endereço. Cada jogo ganhou o assento (quem abriu a sala é o 1), a trava de só tocar na própria vez e o `_on_net_move()` que aplica a jogada do outro pelo mesmo caminho da local — no Reversi isso virou um `_aplicar_jogada()` só, para a pessoa, a IA e o outro aparelho. Reiniciar recomeça nos dois; se o outro sai, a partida trava sem mexer na escada. A porta "pela internet" já está no lobby e fala o mesmo protocolo por um relay WebSocket (`docs/server/api-contract.md` §7.1); enquanto o servidor não existir ela cai em "online indisponível" depois de 8 s e o resto do aplicativo segue inteiro. Cartão "Em rede" no menu e filtro "Em rede" nas listas
- [x] **Cartão de fim de partida** (`shared/ui/ResultPanel.gd`) — em todos os jogos: o resultado, o degrau em que a partida foi jogada e para onde a escada foi, com **Próximo nível** quando ela subiu, jogar de novo caso contrário, e o menu. Tocar fora esconde o cartão para olhar a mesa. Era o que faltava na Torre de Hanói ("depois que ganhei não deu pra fazer mais nada"): cada vitória agora é um disco a mais, de 3 a 8, em vez da reta esticada em que metade das vitórias devolvia a mesma torre, e a demonstração automática deixa de contar como vitória
- [x] **Campo Minado com progressão** — o degrau monta o campo: de 8x8 com 6 minas a 16x10 com 36, a densidade do *expert* clássico, com as colunas presas em 10 para a casa caber no dedo. Antes só o número de minas mudava, sempre no mesmo 9x9, e vencer sete vezes levava ao topo da escada pagando o dobro de XP pelo mesmo jogo
- [x] **Música de fundo, bem baixa** — quatro climas gerados no próprio aplicativo (`core/audio/MusicSynth.gd`: menu, tabuleiro, cartas, quebra-cabeça), escritos como acordes, escala e arpejo com semente fixa, renderizados numa thread e tocados a -21 dB com fade a cada troca de tela. Livre de licença porque nasce aqui, e o loop emenda sem estalo porque as caudas do último compasso já somam no primeiro. Chave própria ao lado da do som, as duas gravadas no perfil
- [x] **Efeitos em 16 bits e seis sons novos** — derrota, subida de nível, dados, embaralhar, erro e bandeira; a vitória ganhou colchão e cauda. Já ligados na derrota de todo jogo, na bandeira e na casa aberta do Campo Minado, na jogada recusada do Reversi e no embaralhar dos quatro jogos de baralho. Os catorze arquivos de áudio de `core/audio/` (YouTube Audio Library, ver `AUDIO_LICENSES.md`) substituem a síntese de mesmo nome quando existem

### 🎨 Melhorias

- [x] **A casa aberta do Campo Minado se distingue da fechada** — era a mesma ardósia com 20% mais luz e sumia na mesa; virou uma placa de arenito claro e mais baixa, forma **e** cor, como o botão alto e o chão raso do Campo Minado de sempre
- [x] **Cartas legíveis no telefone** — o índice do canto ocupava 11% da altura da carta, uns 12 px na mesa a meio metro do rosto; agora ocupa 30% da altura e 34% da largura, com contorno da própria cor para engrossar o traço e o naipe embaixo. O atlas sobe de 150x210 para 180x252 fora do tier baixo, porque o telefone mostra a carta com quase o dobro dos pixels que o atlas tinha
- [x] **O ícone do aplicativo aparece** — os builds fazem `--export-pack` e chamam o gradle direto, e era o exportador do Godot quem escreveria os ícones em `res/mipmap-*`: o pacote saía com o robô do Godot. `tools/make_launcher_icons.py` gera, a partir de `icon.png`, o ícone legado por densidade, as duas camadas do adaptativo e a silhueta monocromática do tema; `android/icons/install.sh` copia em todo build

### 🐛 Correções

- [x] **A abertura é do jogo, não do Godot** (`tools/make_splash.py`) — o robô da engine aparecia duas vezes antes do menu. O Android 12+ desenha a abertura a partir de `res/drawable/splash_icon`, e quem escreve esse arquivo é o exportador do Godot, por onde este repositório não passa (`--export-pack` e gradle direto): sem ele o gradle empacotava o que vem dentro do `godot-lib.aar`. Logo depois a engine desenhava o próprio logo, porque `application/boot_splash/image` estava vazio. As duas telas passam a sair da mesma composição — a arte do `icon.png` sobre o mesmo azul-marinho do ícone, com a marca da Rica Soluções embaixo — e a troca de uma para a outra não dá salto. A escala é **medida**: o sistema mostra só os 2/3 centrais mascarados num círculo, e herdar os 78% do ícone do launcher, que só precisa caber numa zona segura quadrada, cortava a borda da mesa e as faíscas. `android/icons/install.sh` copia `drawable*` junto dos `mipmap*`, e um teste cobra o que falha calado: os dois arquivos existirem, os dois fundos serem a mesma cor, a marca ser 2,5:1 (a vista do Android tem 200x80 dp fixos e deforma o resto) e a arte caber no círculo

### 🔧 Técnico

**Asset opcional nunca por `preload()`:** o preload de um arquivo ausente ou ainda não importado é erro de compilação do script inteiro, e o `AudioManager` é autoload — o aplicativo abria sem som nenhum e sem `SceneManager` junto. Os arquivos entram por `ResourceLoader.exists()` + `load()`, com a síntese de reserva; sem eles nada muda na tela nem no ouvido.

**O refit do `BaseGame` sem `await`:** uma corrotina que acorda depois de o nó ter sido liberado imprime "Resumed function after await, but class instance is gone" no meio da suíte. A espera de dois quadros virou uma cadeia de `call_deferred`, que num objeto já liberado é descartada em silêncio.

**Ordem das tags:** o cartão de resultado, o áudio, as cartas, o Campo Minado e o ícone entraram nos commits imediatamente anteriores às tags `v0.8.0` e `v0.8.1`, que foram fechadas por outra frente de trabalho antes de estes itens serem descritos. Ficam aqui porque é aqui que o leitor os encontra.

---

## [v0.8.1 (2026-09-06)](https://github.com/ricagames-studio/PlayTable/compare/v0.8.0...v0.8.1)

### 🐛 Correções

- [x] **Cartas do Memória voltam a mostrar a arte** — o catálogo mantém as texturas vivas entre a chamada de desenho e a renderização. Antes o PNG existia, mas era liberado e as cartas apareciam como retângulos brancos. Conferido por captura antes/depois e teste de vida útil da textura.

### 🔧 Técnico

- [x] **Android 0.8.1, código 15** — correção posterior à tag v0.8.0, sem reescrever a versão publicada.

---

## [v0.8.0 (2026-09-06)](https://github.com/ricagames-studio/PlayTable/compare/v0.7.0...v0.8.0)

### ✨ Novidades

- [x] **Arte dos sete manifestos entregue** — 20 imagens com proveniência; esmeraldas da recompensa e do Mancala regeneradas após conferência visual.

- [x] **"Como se joga" nos vinte e dois jogos** — botão "?" na `GameTopBar` e um painel com objetivo, passos e uma dica de estratégia por jogo (os cantos do Reversi, a cova a seis casas do depósito no Mancala, a armadilha dupla do Quatro em Linha), que abre sozinho na primeira partida de cada jogo. Não havia nada disso: zero chaves `RULES_` no CSV. A estrutura fica em `core/configs/rules.json` e o texto no CSV, 99 chaves nos três idiomas; ler pela primeira vez paga XP e a conquista `ACH_RULES_READER`. O teste varre o catálogo: jogo novo entra reprovando até ganhar as suas regras
- [x] **Arrastar a peça com o dedo** (`shared/3d/DragPicker3D.gd`) — pegar a peça é o gesto que a pessoa tenta primeiro, e só o Resta Um aceitava. O padrão saiu dele e virou uma camada reusável: cada alvo é projetado da própria mesa 3D, o toque vai para o alvo **mais próximo** dentro de um raio, e o raio sai da menor distância real entre alvos projetados — três pinos ganham raio generoso, sessenta e quatro casas ganham raio apertado, sem ninguém escrever número. Hanói, Resta Um, Damas e Gamão arrastam; os dois toques continuam valendo em todos. No Gamão a camada 2D de vinte e seis botões reposicionados a cada reenquadramento saiu: cada ponta virou um alvo com três amostras da base ao topo da pilha (`set_targets` aceita uma lista de pontos por alvo), e as vinte e quatro pontas ganharam a moldura do `CellHalo3D` em três cores — escolhida, destino e "dá para pegar"
- [x] **Um anel só para o aplicativo inteiro** (`shared/3d/CellHalo3D.gd`) — Mancala, Uno, Hanói, Nim, Resta Um e Dominó desenham o próprio tabuleiro e cada um montava o seu halo (três toros, um `BoxMesh` por pilha, trinta e três cavidades recolorindo, dois discos de glow). Agora é o mesmo anel do `Board3D`, num `MultiMesh` com o `StateShader3D`: N alvos custam uma chamada de desenho e acender não cria material. O Nim ganhou a moldura retangular (`setup_frames`), o anel de quem tem alvo comprido
- [x] **Gamão de pé em retrato** — o tabuleiro é 7,6 x 5,2 e deitado ocupava um terço da altura útil com a câmera já no teto de 80°: a folga era geométrica, não de enquadramento. Girado um quarto de volta, o percurso corre na vertical: a casa do jogador embaixo à esquerda, a saída dele na borda de perto, a peça sobe pela coluna da direita, cruza em cima e desce pela da esquerda. Pontas, peças, dados, molduras e alvos do toque giram juntos sem saber disso. A barra e a saída, que eram duas caixas douradas de material próprio, viraram dois `CellHalo3D` de um alvo com a moldura do próprio tamanho, nas mesmas três cores das pontas
- [x] **Mancala de pé, com a contagem na mesa e o toque pela cova** — deitado era 6,8 x 2,4 e ocupava um sexto da altura da tela com a cova a 68 px; de pé cabe na altura inteira e a cova passa de 90 px. As covas do jogador descem pela coluna da esquerda, a Kalah dele é a de baixo, as da IA sobem pela direita: a mesma semeadura anti-horária. A fileira de seis botões no pé da tela saiu (era uma grade 2D sobre um tabuleiro 3D); o toque vai para a cova mais próxima pelo `DragPicker3D`, e a contagem é um `Label3D` na mesa ao lado de cada cova, inclusive as Kalahs, que não tinham número
- [x] **Ludo: o anel mostra onde o peão pararia, e o peão vai lá arrastado** — levantar o peão dizia qual pode andar, nada dizia para onde, e a única escolha era o botão "Peão N". A casa de destino de cada peão que pode andar acende com o anel do `Board3D`, o peão aceita arrasto até ela (soltar fora devolve o peão e mantém a escolha), e tocar o peão levantado também escolhe. Os botões continuam
- [x] **Pipeline de arte pela API do Gemini** (`tools/gen_art.py`) — seis manifestos em `tools/art/`, dezessete assets: mina, bandeira e a tira de algarismos do Campo Minado; as cinco classes de navio; os discos de Damas e Reversi; as sementes do Mancala; verso e moldura do Uno. Bíblia de estilo em todo prompt, herói gerado primeiro como referência, chroma-key com *despill* que recusa recorte ruim, proveniência por hash e `.import` de decalque semeado (sem compressão de VRAM, senão a ASTC borra a borda do algarismo). E o lado que consome, escrito para funcionar **com os arquivos ausentes**: `MaterialFactory3D.get_textured()` projeta a arte sobre a malha da peça em espaço de objeto (o disco que vira e a esfera que salta levam a arte junto) e devolve o procedural quando não há PNG; `Token3D.art_by_material` liga arte a material, porque o Reversi troca de material no meio da virada; `DecalGrid3D` desenha os oito algarismos de um atlas só numa chamada; mina, bandeira e navios entram como `Sprite3D` deitado sobre a geometria; o Uno ganha moldura de papel sob as faces vetoriais e o verso gerado. Sem os arquivos, nada muda na tela
- [x] **Caminho Numérico expandido** — casas bloqueadas, pontes que o caminho cruza nos dois eixos, estrelas obrigatórias, portais em pares e setas direcionais; gerador por Warnsdorff com guarda de paridade que resolve o próprio quebra-cabeça antes de entregar; trinta níveis de 3x3 a 7x7 com contagem regressiva; 65 testes em quatro camadas. O catálogo passa a contar 22 jogos, com as capas do Caminho Numérico e do Sudoku no menu
- [x] **`GameShell`** — status, rótulo de nível e botão de reiniciar deixam de ser montados à mão em cada cena: quinze cenas instanciam o mesmo painel, `GameTimer` substitui a contagem em `_process`, e `GenericGame` vira `PlaceholderScreen`, que é o que sempre foi
- [x] **A pista do Ludo aparece** — o percurso existia só na conta; agora as vinte e oito casas são discos de marfim, a largada de cada cor tem a cor dela, as retas finais vão coloridas até a chegada dourada. Quatro peões por lado, três tiradas para quem está com tudo na base, e o peão que pode andar levanta no tabuleiro
- [x] **Cinco navios com silhueta** (`MeshBuilder3D.ship_hull`) — proa afilada, popa reta, costado chanfrado e torre de comando; porta-aviões e destroier eram a mesma caixa cinza. UV planar vista de cima, pronta para a arte gerada
- [x] **Três sons novos** — explosão, água e captura, sintetizados como os sete que existiam. Reversi, Damas, Mancala, Ludo e Uno não tocavam nada do início ao fim
- [x] **O Uno fica jogável com o dedo** — carta de 100x148 (era 78 px, abaixo do alvo mínimo), o botão Comprar sai de cima do descarte, e a cor ativa vira o mesmo anel do Board3D, que não tem lado para ficar torto

### 🎨 Melhorias

- [x] **As 22 capas do menu caem de 18,1 MB para 4,2 MB** — o cartão mostra a capa em 672x300 e a arte vinha em 1024x1024 com qualidade de origem; reamostradas para 1024 de lado, JPEG progressivo a 80. Era um quinto do APK
- [x] **Save unificado** — `SaveManager` guarda tudo em `user://save_data.cfg` por seção, migra o JSON e o perfil antigos na primeira abertura, e só grava quando algo mudou, adiado ou no fechamento
- [x] **Barra de ações com ícone** onde não cabia texto (Hanói, Gamão, Nim), e o Gamão deita a câmera até 80° porque ponta de gamão se lê de cima
- [x] **A IA fraca parece inexperiente, não aleatória** — o degrau de entrada sorteava 34% das jogadas nas Damas e 62% dos tiros na Batalha Naval; uma curva só para as nove IAs, de 0,45 no degrau 1 a zero no topo, e o que separa os degraus volta a ser o orçamento de busca
- [x] **Sementes do Mancala em espiral áurea** em vez de empilhadas; **pilhas do Nim que dá para contar** (espaçamento 0,58 contra fichas de 0,60)
- [x] **A frota aliada da Batalha Naval se lê** — os dois mapas empilhados são mais fundos que largos, e em retrato é a altura que manda: cada décimo que a frota ganha é um décimo que o radar perde. A casa da frota vai de 0,33 para 0,40 (o pino da IA era um ponto) e a do radar de 0,58 para 0,56
- [x] **A captura de tela sai em 720x1280 de verdade** — `root.size` não redimensiona a janela do sistema, que ficava nos 360x640 do override, e a captura escondia borda de um pixel; `tools/shot.gd` e a sonda `_probe_shot.gd` chamam `DisplayServer.window_set_size`, o mesmo efeito de `--resolution`
- [x] **Manifesto do Memória, pasta por asset e recorte por proporção** — `tools/art/memoria.json` cobre os três PNG legados; como o `AssetCatalog` os lê em `cards/` e `rewards/`, o asset pode declarar a própria `out_dir`. O verso é esticado no retângulo da carta e não pode passar pelo chroma: entra `crop_aspect` (recorte central 5:8 do modelo quadrado). A tira de algarismos do Campo Minado deixa de ser fatiada, porque o `DecalGrid3D` lê a tira inteira e as fatias iriam para o APK sem uso

### 🐛 Correções

- [x] **Revisão da publicação** — botão das varetas do Senet reconectado, células do Sudoku reabilitadas ao reiniciar e números fixos legíveis; anotações do Sudoku e controles do Uno e Spider deixam de sobrepor a HUD. O cabeçalho do perfil limita textos longos à largura disponível.

- [x] **Quatro jogos não compilavam** depois do refactor do `GameShell` — o Nim usava `shell` sem declarar, o Campo Minado pedia `game_timer` em vez de `timer`, o Gamão ligava um botão que saiu da cena, e a cena das Damas trazia um `[ext_resource]` depois dos `[node]`
- [x] **O Nim congelava** — lambda em GDScript captura variável local por valor, e a contagem de tweens nunca fechava; **e as pilhas do Nim sumiam** no aparelho, porque `queue_free()` não remove na hora e o `HeapsParent` morria com as pilhas dentro
- [x] **Os "losangos brancos"** — `TorusMesh.rings` e `ring_segments` trocados desenham um quadrado rodado, e `StandardMaterial3D` não emite na cor da instância. Entrou o `StateShader3D`
- [x] **Os números do Campo Minado nunca existiram** — `NUMBER_COLORS` estava no arquivo e ninguém a lia; sem a contagem o jogo não tinha como ser jogado
- [x] **O Resta Um não tinha recorde** — a métrica "menos é melhor" só gravava em vitória, que exige uma esfera; e **as marcas radiais na borda do disco** não eram sombra: o tampo de mogno e o feltro da mesa terminavam ambos em y=0 e disputavam o pixel triângulo a triângulo. O tabuleiro subiu 3 cm
- [x] **O Gamão era jogado sobre uma prancha lisa de mogno** — a "moldura externa" era uma caixa do tamanho do tabuleiro inteiro com o topo em y=0,06, e tapava o feltro, as vinte e quatro pontas e qualquer halo rente à mesa; só as peças apareciam, e ninguém reparou. Virou quatro réguas em volta da base, e as pontas subiram meio centímetro para não disputar o z com o feltro
- [x] **O Reversi parecia surdo** — `highlight_cell` decidia o estado comparando cores por `is_equal_approx`, e as quatro casas legais da abertura nunca apareciam
- [x] **O dado do Ludo morria** quando chamado no ar, e os peões não andavam com dois por lado e saída só no 6
- [x] **Os números do Mancala ficavam sobre as sementes**; o status de quatro jogos era cortado por `clip_text` onde estava a informação
- [x] **Os botões da HUD morriam sob o picker** — o `DragPicker3D` é um Control de tela cheia com `MOUSE_FILTER_STOP`, e adicionado por último ficava por cima do Desfazer do Hanói. Agora se põe no índice 0 sozinho, e `test_touch_input.gd` clica um botão com o picker na cena. O mesmo teste achou o botão de reiniciar do `GameShell` do Hanói nascendo debaixo da barra de dificuldade, visível pela metade e sem receber toque quando a partida acabava; o reiniciar do Hanói passa a ser o da barra de ações, que sempre esteve à vista
- [x] **A suíte mudava de resultado conforme a hora** — `PlayerProfile.date_offset()` partia do relógio Unix, que é UTC, e `update_daily_streak()` compara com a data local: no Brasil o dia em UTC vira às 21h, e entre 21h e meia-noite quatro testes de sequência diária comparavam "ontem em UTC" com "hoje local" e falhavam. É a metade explicável do "560/562 num commit, 562/562 noutro" registrado na Fase 1. A conta passa a ser sobre a string da data local, sem fuso. E uma cena de Damas liberada com a busca da IA ainda no `WorkerThreadPool` fazia o Godot abortar ao sair (SIGSEGV num mutex, código 134) com todos os testes verdes: o teste de arrasto espera a vez voltar
- [x] **A suíte** — dupla conexão do `BtnModeToggle` no Jogo da Velha, seletor de naipes vazio no Spider, rótulos do `GameShell` abaixo do piso, congelamento de sequência que cobria ausência inteira; `test_difficulty.gd` acessava `SaveManager.settings`, que não existe mais, e o backup do save nunca acontecia (`snapshot()`/`restore()`); `run_gut.sh` guardava só o `config.save` antigo e deixava a suíte gravar no `save_data.cfg` de quem joga; e o smoke do Sudoku, que é `SceneTree` e não `GutTest`, fazia o runner sair com código 1 em toda execução — foi para `tools/check_sudoku.gd`
- [x] **Serviços** — o `AchievementEngine` reentrava no meio da lista de desbloqueios, o `LeagueSystem` zerava o piso da liga na virada de temporada, e o `QuestEngine` semeava o sorteio com `hash()` de String, que não é estável entre versões da engine
- [x] **O anel saía mint e a peça escolhida saía creme** — a cor da instância do `MultiMesh` chega crua ao fragmento, e o `StateShader3D` a usava como linear; os tokens são sRGB. (0.24, 0.78, 0.46) lido como linear é (135, 228, 182) na tela, não (61, 198, 117). O shader converte; o ACES e o glow do ambiente só acrescentavam por cima. Era a dúvida do "anel do pino do Hanói creme, não ouro"
- [x] **A suíte** — o carimbo do import de `run_gut.sh` olha o caminho do arquivo, e não só o `class_name` (mover `GridGame.gd` para `TouchGrid.gd` deixava o cache do Godot apontando para um arquivo que não existia); `wait_frames` deprecado vira `wait_process_frames` (seis avisos por execução); a espera do turno da IA do Reversi sobe de 6 s para 20 s, porque no degrau 10 a busca passa dos 6 s com outra sessão do Godot e um build do Android ao lado; teste de cena que espera um ou dois quadros e libera a cena acordava o `_schedule_refit()` do `BaseGame` num nó já liberado, e passa a esperar a bandeira baixar; e a base do Mancala subiu 3 cm, porque o topo em y=0 disputava o pixel com o tampo do ambiente

### 🔧 Técnico

- [x] **Android 0.8.0, código 13** — APK, AAB e CI leem a versão do mesmo preset. O AAB passa a exportar o PCK novo na pasta que o Gradle empacota, sem arquivos soltos antigos. A CI instala o template Android correspondente, reaplica ícones e PGS, usa SDK 36 e executa testes antes de publicar. O publicador valida a edição e interrompe em falhas de metadados.
- [x] **Ficha da loja revisada** — catálogo real de 22 jogos em 27 localidades, sem prometer Xadrez, Trilha ou recursos online ainda indisponíveis.

**O achado do `casino_green`:** `TabletopEnvironment3D` aplica esse tema por padrão, e é o único com `camera_max_tilt = 56` — teto que existe para a face da carta não achatar. Treze tabuleiros herdavam o teto de mesa de carteado e paravam em dois terços da largura. Resta Um, Campo Minado, Hanói, Ludo, Mancala, Nim e Reversi declaram o próprio tema; a Torre de Hanói tem teto próprio de 42°, porque é o único jogo cujo conteúdo é vertical.

**O runner do GUT fica por cima da cena:** o rodapé no canto inferior direito e a saída de texto na metade de baixo recebem o toque que `push_input` empurra ali, e a falha parece regressão de layout. Teste de toque pelo viewport mira a metade de cima, ou empurra os eventos direto no `DragPicker3D`.

**`SurfaceTool`:** ou todo vértice tem normal ou nenhum tem, e sem UV não há tangentes — os dois abortam o commit da malha sem dizer qual triângulo. **`MultiMesh` em modo headless** não devolve o que recebeu (`get_instance_color`, `get_instance_transform`); `CellHalo3D` e `DecalGrid3D` expõem o próprio registro (`color_of`, `cell_of`, `slot_of`), e é por aí que a suíte confere.

**Faxina:** 1.278 arquivos de arte que nenhuma cena carregava saíram de `shared/assets/` (cinco JPG de origem, 676 fatias, variações de carta, peça, ficha e recompensa), mais 29 do lote seguinte; ficam os três que o Memória lê, listados como `LEGADO` em `tests/gdscript/unit/test_art_provenance.gd`, o portão que exige `model:` e `date:` num `.prompt.md` ao lado de todo PNG. `GridGame` virou `TouchGrid`, um ajudante estático: nenhum jogo precisava herdar dele. Os documentos de planejamento da expansão do Caminho Numérico foram para `docs/caminho_numerico/`.

**Nomes de hoje:** `shared/GridGame.gd` virou `shared/TouchGrid.gd` (o `class_name` já era `TouchGrid`), o órfão `GenericGame.gd.uid` saiu, e `docs/CICLO_DE_VIDA_DOS_JOGOS.md` e `docs/INDEX.md` dizem como ler os nomes antigos. O `-gtest=` do GUT 9.7 não filtra nada nesta configuração; para rodar um arquivo é `-gselect=<trecho do nome>`.

**Suíte:** de 634 para 651 testes no lote anterior; este lote acrescenta oito (Gamão de pé, barra e saída; anel e arrasto do Ludo; tabuleiro de pé e toque do Mancala; arrasto do Ludo e toque do Mancala pelo picker).

---

## [v0.7.0 (2026-08-31)](https://github.com/ricagames-studio/PlayTable/compare/v0.6.0...v0.7.0)

### ✨ Novidades

- [x] **Reversi com busca de verdade (`ReversiAI`)** — negamax com poda alfa-beta, orçamento de nós por degrau e aprofundamento iterativo, no mesmo molde da `CheckersAI`. A avaliação mudou de fase junto com a partida: mobilidade e fronteira mandam na abertura e no meio, contagem de peças só passa a valer quando o tabuleiro esvazia. A geração não aloca por jogada gerada — devolve só os índices, e as peças viradas saem na jogada que a busca de fato desce
- [x] **Quatro em Linha com busca (`ConnectFourAI`)** — negamax sobre janelas de quatro casas, com desempate por centralidade. A IA anterior enxergava zero lances à frente: vencer agora, bloquear agora, e senão a primeira coluna livre de uma ordem fixa. Perdia para a armadilha dupla, que é a linha padrão de vitória do jogo
- [x] **Mancala com busca que entende o turno extra (`MancalaAI`)** — o turno extra não troca o lado na busca, então ela enxerga o encadeamento de covas que esvazia meio tabuleiro antes de o outro lado tocar numa gema. A semeadura passou a ser uma só: a cena tinha duas cópias dela, uma por lado, e nenhuma era a que a IA usava
- [x] **Batalha Naval com mapa de densidade de probabilidade (`BattleshipAI`)** — para cada navio que ainda flutua, conta-se em quantas posições legais ele caberia passando por cada casa. Isso resolve caçar e perseguir de uma vez: o padrão de paridade sai de graça, e a posição que cobre um acerto vale muito mais. A IA carrega memória explícita e nunca enxerga a grade do jogador
- [x] **Senet, Ludo, Dominó e Uno com IA que avalia a jogada** (`SenetAI`, `LudoAI`, `DominoAI`, `UnoAI`) — os quatro sorteavam entre as jogadas legais. Agora o Senet evita a Casa da Água e protege peça encostada, o Ludo prefere capturar e tirar peão da base, o Dominó descarta a pedra cara primeiro e lê o que os passes do adversário denunciaram, e o Uno joga carta de ação antes de número (nesta implementação as quatro dão turno extra) e guarda o curinga
- [x] **A escada de dificuldade chegou aos 19 jogos** — era lida por dois (Damas e Jogo da Velha). Agora ela vira orçamento de busca no Reversi, Quatro em Linha e Mancala; chance de erro na Batalha Naval, Senet, Ludo, Dominó, Uno, Gamão e Nim; número de discos na Torre de Hanói; e número de minas no Campo Minado. Onde ela não muda nada — Paciência, Memória, Resta Um, Poker e 21 — ela continua só pagando XP
- [x] **Os 19 jogos falam os três idiomas** — o CSV tinha uma chave de nome traduzida por jogo que ninguém lia, e o catálogo trazia o nome escrito em português; as descrições (`GAME_DESC_*`) o catálogo citava e o CSV não tinha. Dentro das partidas era pior: cada frase de vez, de resultado, cada botão e cada rótulo do placar estava escrito na cena ou no script. Agora `GameDefinition.title` é chave e quem mostra chama `display_name()`; as ~300 frases dos jogos viraram chave, e o CSV passou de 323 para 675 linhas nos três idiomas
- [x] **Paciência Spider, o vigésimo jogo** — dois baralhos, dez colunas e oito sequências do Rei ao Ás, com 1 a 4 naipes à escolha. A mesa é dirigida por botão grande e não por arrasto de carta 3D: tocar numa coluna seleciona a maior sequência móvel no fim dela e tocar no destino move o bloco, porque acertar uma carta de meio centímetro com o dedo é sorte, não jogabilidade. O desafio diário é determinístico — a semente sai da data, então todo mundo recebe o mesmo embaralhamento no mesmo dia, sem servidor nem internet. Cada desafio vencido paga uma coroa e sete seguidos pagam um troféu (`games/paciencia_spider/`)
- [x] **Três jogos passam o aparelho para a pessoa ao lado** — Jogo da Velha, Quatro em Linha e Memória ganharam o botão que troca entre IA e dois jogadores na mesma mesa. Os dois primeiros nasciam com `vs_ai` ligado e sem como desligar; o catálogo até anunciava "2 Jogadores" na tag, e a tag foi corrigida antes da outra ponta. No Memória a regra das cartas não muda: os pares é que viram pontos, errar passa a vez e acertar joga de novo
- [x] **O tabuleiro do Memória cresce com a escada de dificuldade** — era 4x4 e oito pares, sempre; a escada andava a cada vitória e não mudava nada. Agora vai de 3x4 (seis pares) no degrau 1 a 7x8 (vinte e oito pares) no degrau 10, e o degrau 3 continua sendo o 4x4 de sempre, para ninguém encontrar uma mesa diferente sem ter vencido antes. Vinte e oito pares exigem vinte e oito símbolos, e a carta tinha oito desenhados: dez figuras geométricas novas entraram, e o medalhão passou a ser desenhado sob `draw_set_transform`, então a mesma rotina serve à carta grande do 3x4 e à pequena do 7x8
- [x] **Filtro de jogos no canto do cabeçalho** — o botão abre um painel com duas famílias: modo (Solo, Contra a IA, 2 Jogadores) e progresso (Já joguei, Nunca joguei). A escolha sobrevive à partida, porque voltar de um jogo instancia o menu de novo — e para ela não sumir de vista, o botão acende em ouro e uma linha abaixo do cabeçalho diz o que está valendo e quantos jogos sobraram ("Solo · Nunca joguei — 4 jogos"). Quando nada passa, a lista mostra o porquê e o botão que desfaz

### 🎨 Melhorias

- [x] **O degrau aparece na HUD dos 19 jogos** (`BaseGame.difficulty_suffix()`) — o número existia, andava a cada partida e mexia no XP de 0,6× a 2,0× sem o jogador nunca ver: só as Damas e o Jogo da Velha o mostravam. Cada jogo pendura o degrau no rótulo estável que já tinha, sem rótulo novo na cena
- [x] **Gamão, Nim e Torre de Hanói passaram a ter uma escada só** — os três tinham um segundo sistema de dificuldade por botão, que não conversava com a escada. Agora o botão empurra a escada e é o `DifficultyManager` quem grava

- [x] **Cartão de perfil do menu virou cartão-botão** — como cartão mais botão separados, em 3:4 (720x960) os dois somavam ~220 px e empurravam o rodapé para fora da tela. Tocar no progresso leva ao progresso, que é para onde o dedo ia mesmo
- [x] **O piso de 14 sp e o alvo de 88 px chegaram às vinte e uma cenas** — cento e vinte e cinco `theme_override_font_sizes` saíram das cenas, números de 13 a 36 px escritos um a um e quase todos abaixo do piso; o `MainTheme` passou a declarar `default_font_size = 28`, `Label = 28` e `Button = 32`, então o tamanho tem um lugar só. Oitenta botões foram para 88x88 px, o mínimo de toque de 48 dp — os menores estavam em 46x44 (o "pegar" do Nim) e 60x65 (as fundações da Paciência). `clip_text` entrou nos rótulos de largura fixa, porque com a fonte maior o espanhol quebra o cabeçalho que o português não quebrava
- [x] **Varredura de layout fora do GUT** (`tools/mobile_layout_audit.gd`) — o GUT resume as violações depois das seis primeiras, e com centena e meia delas a lista completa era o que faltava para saber por onde começar. Roda as 24 cenas nas três proporções e imprime tudo
- [x] **Captura de tela por idioma** (`tools/shot_idioma.gd`) — o idioma vem do perfil salvo, e não da linha de comando: sem isto só dava para conferir a tela na língua da máquina, e uma tradução que estourou o botão só apareceria no aparelho de quem fala aquela língua
- [x] **Matriz de conquistas gerada do catálogo** (`tools/gen_achievement_matrix.py`) — a versão escrita à mão tinha derivado do código: prometia uma conquista de Xadrez, jogo que o PlayTable não tem, e não trazia nada de Gamão, Torre de Hanói, Nim nem Resta Um. A coluna "Mapeada" mostra quantos ids do Play Console ainda faltam
- [x] **Checklist do Play Console reescrito** — separa o que já está no repositório do que só a conta do Google resolve, e diz a ordem que funciona: sem `app_id` o SDK nem inicializa, e sem login nada é enviado (fica na fila e sobe depois)
- [x] **Um jogo por linha nos dois menus** — em duas colunas a arte de cada jogo ficava com 320x145 px de viewport, um selo para quem segura o telefone a meio metro do rosto. Agora o cartão ocupa a linha inteira (672x300), a arte sangra até a borda arredondada, o título sobe de 20 para 38 px e a tag de 13 para 27 — acima do piso de 14 sp da régua de layout. Os botões do cabeçalho passaram de 54 para 88 px de altura, que é o mínimo de toque de 48 dp

### 🐛 Correções

- [x] **A lista de jogos não rolava no dedo, só na roda do mouse** — `Button` nasce em `MOUSE_FILTER_STOP`, e STOP interrompe a subida do evento pela árvore: o toque e os arrastos morriam no cartão e o `ScrollContainer` nunca os via. Com o cartão ocupando a linha inteira, dezenove deles cobriam toda a área de rolagem e não sobrava um pixel por onde o dedo alcançasse o container. A roda continuou rolando porque o Godot deixa evento de roda subir por cima de um filho que para o resto — foi por isso que o defeito atravessou o computador sem aparecer, e só o telefone o mostrou. `UIKit.rolavel()` põe o controle em `MOUSE_FILTER_PASS`, e as duas sondas que mediram isso ficaram versionadas (`tools/_probe_click.gd`, `tools/_probe_stop.gd`)
- [x] **`SCORE_PLAYER_1` e `SCORE_PLAYER_2` não tinham linha no CSV** — os três modos locais pedem esses rótulos ao placar de duelo, e a barra de cima mostraria a chave crua nos três idiomas
- [x] **O Jogo da Velha nunca abria partida** — `begin_match()` não era chamado em lugar nenhum, então nenhuma partida dele existia para a gamificação. O Quatro em Linha abria no reinício mas não no `_ready()`, e a primeira partida de cada sessão terminava sem ter começado
- [x] **O Quatro em Linha aceitava toque durante a queda da ficha** — com a coluna cheia pela metade dava para soltar duas fichas antes de a primeira pousar, e no modo local a vez pulava sem a segunda pessoa jogar
- [x] **Perder para a IA tocava o som de empate** no Jogo da Velha e no Quatro em Linha (`play_draw()` em vez de `play_win()`) — alguém venceu de qualquer jeito
- [x] **Os botões do Blackjack passavam 12 px da tela** — "Pedir Carta", "Parar" e "Nova Rodada" somavam 732 px numa tela de 720. Agora dividem a largura que existe, em vez de exigir a que o texto pede; era o português estourando, e em espanhol estouraria mais
- [x] **Torre de Hanói e Nim tinham alvos de 69 px** — os botões de disco, preset, degrau e pilha são montados em código e traziam altura escrita à mão (42, 38, 36 e 48 px). Passaram a usar `UIKit.TOQUE_MIN`
- [x] **O Gamão escrevia o número da ponta em 13 px** dentro dos vinte e seis alvos projetados — metade do piso de 14 sp, ilegível no aparelho e ocupando o alvo. O rótulo foi para o `tooltip_text`: o contorno já diz onde tocar, e a ponta está numerada no próprio tabuleiro 3D
- [x] **O aviso de foco chegava antes de existir árvore para pausar** — `SceneManager` é autoload e o OS pode notificar `FOCUS_OUT`/`FOCUS_IN` antes de ele entrar na SceneTree, o que fazia `get_tree().paused` derrubar a chamada e imprimir erro em toda abertura
- [x] **A busca colhia o empate da raiz sobre limites da poda, não sobre notas exatas** (Reversi e Quatro em Linha) — com a janela estreitada por `alfa`, a jogada refutada volta valendo exatamente `alfa` e empatava com a melhor, entrando no sorteio de desempate. Quanto mais funda a busca, mais corte, e mais jogada ruim no empate: medido com erro e ruído zerados, a busca de profundidade 5 do Quatro em Linha **perdia de 3 a 27** para a de profundidade 3 — pensar mais deixava a IA pior. Com a raiz abrindo toda jogada em janela cheia, o mesmo confronto virou 25 a 5
- [x] **O Quatro em Linha alternava a paridade da busca** — com o orçamento parando o aprofundamento em profundidades diferentes conforme a posição, ora a nota vinha de logo depois de um lance da IA, ora de logo depois de um lance do adversário. As duas leituras não se comparam, e é o efeito ímpar/par clássico do jogo. Agora o aprofundamento só anda em profundidade ímpar
- [x] **O minimax do Reversi não distinguia vitória de derrota** — a contagem de peças do nó terminal era lida para duas variáveis declaradas `bool`: 60 e 4 viravam `true` e `true`, e a comparação dava empate. Vencer de 60 a 4 e perder de 4 a 60 valiam os dois zero. Junto disso, no nó do adversário o lado oposto era derivado da peça da IA e não de quem estava jogando, então um lado sem jogada virava fim de partida com o tabuleiro cheio de jogadas — e passar a vez é rotina no Reversi. Os dois defeitos se somavam e cegavam a busca justamente nos últimos lances, que é onde o Reversi se decide na contagem
- [x] **A IA boa da Batalha Naval nunca era chamada** — `get_ai_shot()` tinha duas sobrecargas num parâmetro sem tipo: passando a grade, sorteava casa; passando pilha de caça e disparados, fazia caça com paridade. A cena passava a grade. A caça existia, era testada, e a IA de verdade precisava de perto de 96 tiros para afundar cinco navios, quando o jogador precisa de uns 45 — perder era quase impossível. A sobrecarga saiu: sem tipo no parâmetro, nada denunciava isso
- [x] **O Dominó cobrava a regra da compra de um lado só** — o jogador só podia passar com o monte vazio, e a IA comprava UMA pedra e passava a vez mesmo quando a pedra comprada encaixava. Agora os dois compram até poder jogar
- [x] **A IA do Dominó era `playable[0]`** — a primeira pedra jogável na ordem em que caiu na mão, e sempre a ponta esquerda quando a pedra batia com ela. É o mesmo `moves[0]` que o cabeçalho da `CheckersAI` documenta ter substituído nas Damas
- [x] **Gamão, Nim e Torre de Hanói perdiam a dificuldade escolhida** — os três guardavam a escolha num campo da cena. Gamão e Nim nasciam sempre em "Mestre", a Torre de Hanói sempre em 3 discos — o mais fácil —, e a escolha morria ao fechar o jogo
- [x] **O Nim contava a dificuldade duas vezes no XP** — ele multiplicava o próprio XP pelo nível escolhido, e a gamificação multiplicava de novo pelo `xp_scale` do degrau
- [x] **Campo Minado pagava o dobro de XP pelo mesmo tabuleiro** — o 9×9 com 10 minas era fixo e a escada andava do mesmo jeito: sete vitórias levavam ao degrau 10 e ao XP dobrado sem nada ficar mais difícil. O `count` de `generate_mines()` já existia e ninguém passava; agora o degrau vale de 6 a 22 minas
- [x] **Data malformada no perfil derrubava a conta da sequência** — a data vem de um arquivo em `user://`, que é editável; data inválida fazia o `Time` reclamar no console a cada abertura e a conta saía assim mesmo. O calendário agora valida e conhece ano bissexto
- [x] **O realce do preset do Nim comparava as três primeiras letras do texto do botão** com as do id (`"cla"` contra `"Clássico"`), e já errava dois dos quatro presets em português — `"pyr"` nunca casa com `"Pirâmide"`. Com o nome traduzido erraria em todo idioma; agora a chave do preset fica no próprio nó
- [x] **A mão do Poker era comparada pelo nome escrito** — a conquista do Royal Flush casava a *string* `"Royal Flush"`, que sairia do ar assim que o nome fosse traduzido. O avaliador agora devolve chave (`POKER_HAND_ROYAL_FLUSH`), que não muda de idioma
- [x] **`e` no lugar de `y` no espanhol de `COMING_SOON_DESC`** — português vazado na coluna de outro idioma
- [x] **A tag do cartão prometia "2 Jogadores" em jogo que não tem** — Quatro em Linha, Jogo da Velha e Damas nascem com `vs_ai` ligado e sem botão que o desligue; só Nim e Gamão passam o aparelho para outra pessoa. Os subtítulos eram um `match` de dezenove caminhos de cena escrito à mão, e além de mentir estavam fixos em português: o nome do jogo mudava de idioma e a tag embaixo não. Agora saem do catálogo, que é onde a informação nasce

### 🔧 Técnico

**Tradução travada por teste** (`tests/gdscript/unit/test_i18n.gd`): três guardas novas, porque a falha aqui é silenciosa — o jogo não quebra, só fala a língua errada para quem não olha. `test_toda_chave_citada_no_codigo_tem_linha_no_csv` percorre `tr("X")` e `text = "X"` das cenas; `test_nenhuma_cena_tem_frase_escrita_no_lugar_da_chave` e `test_nenhum_script_escreve_frase_direto_na_tela` pegam a frase escrita à mão (número, símbolo e emoji passam — não são frase); e `test_os_marcadores_de_formato_batem_nos_tres_idiomas` compara os `%d`/`%s` entre as colunas, porque `tr("X") % [a, b]` estoura em tempo de execução quando a tradução daquele idioma tem menos marcadores, e só para quem está naquele idioma. As duas primeiras acharam oito sobras que a varredura manual não tinha visto.

**O que continua em português:** a arte das capas dos jogos (`games/*/intro.jpg`) tem texto embutido — regenerá-las por idioma é trabalho de Gemini, não de CSV.

**A régua de layout fechou** (`test_layout_mobile.gd`): M1 passou a medir o conjunto de tabuleiros e não um só achado pelo nome — a Batalha Naval tem dois lado a lado, e enquadrar só o radar deixava a frota fora do quadro; a comparação virou "a câmera cobre" em vez de "a câmera é igual a", porque folga não é defeito. M4 passou a cobrar o piso em vez de proibir toda sobrescrita — um título de modal legitimamente quer ser maior que o corpo. Torre de Hanói, Nim e Gamão entraram nas listas da régua e do teste de toque, os três jogos que ninguém media. A única isenção é o alvo posicionado por `unproject_position` sobre tabuleiro 3D (`alvo_projetado`): doze pontas do Gamão atravessam 720 px, ~50 px cada, e engordá-las até 88 px faria cada uma roubar metade da vizinha — a saída de verdade é mandar o toque para a casa mais próxima, e ela é trabalho à parte.

**Roadmap até o Sidekick:** as fases 1 a 13 entraram no `.planning/ROADMAP.md` — descoberta, fundação do serviço de gamificação com Event Bus, Play Games Services v2, conquistas, Game Stats, XP/missões/sequências, social, LiveOps, Sidekick, segurança e anti-cheat, QA de sincronização, performance e rollout.


- [x] **Oito testes na sequência diária** — é o motor de retorno do jogo e não tinha um teste sequer. Cobrem as cinco transições que importam: dia seguinte soma; várias partidas no mesmo dia contam como um; um dia perdido sem congelamento zera; com congelamento a sequência sobrevive e o congelamento é consumido; dois dias perdidos não são cobertos por um só; e voltar depois de duas semanas marca o retorno mas recomeça a contagem
- [x] **O degrau 8 ao 10 do Quatro em Linha empata dentro do ruído** — está medido e anotado no código: não é orçamento faltando, é a avaliação chegando ao teto. Do degrau 1 ao 8 a escada separa com folga (o 5 ganha do 3 por 24 a 6, o 7 ganha do 5 por 26 a 4); do 8 para cima a busca já resolve toda a tática que a nota enxerga. Separar os três de cima exige avaliação melhor, não mais nós
- [x] **Bancadas de força e de custo para as IAs novas** — `tools/_forca_reversi.gd` e `tools/_forca_quatro.gd` põem cada degrau contra o de baixo e contra a IA antiga, no molde de `_forca_damas.gd`; `tools/_bench_reversi.gd` e `_bench_quatro.gd` medem o custo por jogada. Até aqui só as Damas tinham essa garantia, e foi ela que apontou o orçamento de nós de cada degrau
- [x] **Suíte em 562 testes**, todos passando — o livro-razão de layout (`ABERTOS`) está vazio pela primeira vez: M1, M3, M4 e M6 são assertivas duras. Os 73 novos cobrem cada defeito acima com o teste que o teria pego: o nó terminal do Reversi distinguindo 60×4 de 4×60, o lado sem jogada não sendo fim de partida, a Batalha Naval afundando a frota em menos de 65 tiros (a IA de sorteio precisa de ~96), o Quatro em Linha não jogando debaixo da vitória do adversário, e a geração de cada busca batendo casa a casa com as regras que a cena joga
- [x] **Gênero e modo viraram dado do catálogo** (`GameDefinition.genre`, `GameDefinition.modes`) — o modo é bandeira, e não escolha única, porque um jogo pode ser mais de um. É o que o cartão lê para montar a tag e o que o filtro cruza para decidir o que mostrar; o progresso vem de `PlayerProfile.per_game`, lido direto para o menu não gravar estatística zerada nos dezenove jogos só por ter sido aberto

---

## [v0.6.0 (2026-08-27)](https://github.com/ricagames-studio/PlayTable/compare/v0.5.0...v0.6.0)

### ✨ Novidades

- [x] **Motor de gamificação completo** — 55 conquistas em JSON cobrindo os 19 jogos reais, missões diárias e semanais que trocam de lote quando a janela vira (antes eram sorteadas uma vez e ficavam `completed` para sempre), ligas com ELO, maestria por jogo e coleção. `PlayerProfile` v2 guarda `lifetime_xp` monotônico com o nível derivado, e migra o perfil v1 sem ninguém perder progresso
- [x] **Os 19 jogos publicam a partida** — `BaseGame.finish_game()` anuncia o resultado no `GameEventBus` e nenhum jogo precisa conhecer conquista, missão ou XP
- [x] **Tela de perfil com cinco abas** — Resumo, Missões, Conquistas (as 55 agrupadas por categoria, com progresso: "37/50 vitórias" motiva, cadeado fechado não), Maestria e Coleção. No menu principal, um cartão com nível, barra de XP, sequência e *uma* linha de "falta pouco". O motor calculava tudo isso e gravava em disco sem que uma linha de interface lesse qualquer número
- [x] **Escada de dificuldade de 1 a 10, uma por jogo (`DifficultyManager`)** — venceu sobe um degrau, perdeu desce um, empatou fica. O degrau serve à IA (quanto pensar) e à gamificação (`xp_scale`: vencer no degrau 10 paga o dobro, no degrau 1 paga 60%), senão o caminho mais rápido para o XP era ficar de propósito no fácil
- [x] **Damas com IA que anda na escada** — a busca passou a ser cortada por orçamento de nós, não por profundidade, e o degrau 10 cabe num telefone. A IA devolve o turno inteiro com a cadeia de capturas já escolhida, em vez de a cena continuar a cadeia sozinha pegando a primeira da lista
- [x] **Jogo da Velha com dez degraus e minimax que varia** — do degrau 8 em diante a IA abre a partida, e entre jogadas de mesma nota o minimax sorteia. Antes o jogador abria sempre e, contra minimax perfeito, não podia perder: a escada travava no topo para sempre e a partida ficava decorada depois de vista uma vez
- [x] **Integração real com o Google Play Games** — plugin Android próprio escrito contra o PGS v2 (login automático, conquistas, placares, eventos e Saved Games com conflito manual), `APP_ID` no manifesto e permissão de internet no export. Antes era uma fachada de 240 linhas em volta de um plugin que não existia no repositório, e todo método saía na primeira linha em silêncio
- [x] **Fila offline do Play Games** — conquista fechada no avião chega quando a rede volta. Persistida em disco e colapsando repetição: dez partidas offline viram um placar com o melhor valor e um evento com a soma, não vinte envios
- [x] **Save na nuvem com merge de verdade** — no conflito entre dois aparelhos, contador fica com o maior e conquista com a união. Resolver pelo mais recente descartaria o progresso do outro aparelho; ninguém perde conquista por ter jogado no tablet
- [x] **Bônus de login diário e congelamento de sequência** — o bônus escala com a sequência e é pago na *abertura*, não no fim da partida: recompensa que só chega depois de jogar não ajuda quem abriu o app sem saber o que fazer. A cada 5 dias de sequência vem um congelamento, e um dia perdido deixa de apagar semanas
- [x] **Batalha Naval com os dois mapas na mesa** — batalha naval é um jogo de comparar dois mapas, e um deles vivia escondido atrás de um botão. O navio afundado sobe do fundo no lugar exato das casas e estoura a partir do contorno do casco
- [x] **Biblioteca de sprites nomeados e `AssetCatalog`** — recorte dos spritesheets em arquivos com nome semântico (`card_back_blue`, `checker_red`, `dice_blue`, `coin_gold`), substituindo o acesso por índice das fatias cruas
- [x] **Cartões do menu com a arte de introdução de cada jogo**

### 🎨 Melhorias

- [x] **O tabuleiro passa a ocupar a tela** — o enquadramento é medido na borda de perto do conteúdo, não no plano do foco (em perspectiva a borda próxima projeta mais larga, e a folga de 12% existia só para esconder isso: caiu para 4%). Quando a largura manda, a câmera inclina mais até o teto do tema — 74° no tabuleiro, 56° na mesa de carteado, para a face da carta não achatar
- [x] **Os 19 jogos enquadram a mesa pela HUD real** — `BaseGame.fit_table()` mede as faixas de HUD que a cena tem em tempo de execução; mexer no cabeçalho reenquadra sozinho. Antes cada jogo escrevia a área útil à mão, em pixels
- [x] **Captura obrigatória também para o jogador, nas Damas** — a regra sempre valeu em `get_all_valid_moves`, mas a tela não cobrava: dava para passear com outra peça enquanto a IA era obrigada a comer
- [x] **Blackjack, Poker e Paciência com a mesa perto e as cartas legíveis**
- [x] **Mão do Uno deixa de ser uma fileira de botões apagados**
- [x] **Verso das cartas do Jogo da Memória usando o sprite do catálogo**

### 🐛 Correções

- [x] **Dado saía como um cubo branco** — e, depois de os pontos irem para o lugar certo, ainda ficavam invisíveis
- [x] **As pedras do Dominó não apareciam**, nem na mesa nem na mão
- [x] **Baralho saía todo preto no Blackjack e na Paciência**
- [x] **A camada de toque do Gamão ficava embaixo das pontas**
- [x] **Resta Um** — a esfera pega no furo mais próximo, e passou a aceitar arrastar
- [x] **Carta colorida do Uno** — se é UNO, a carta tem de ser de UNO
- [x] **Memória, Poker e 4 em Linha não reportavam partida** — herdavam `BaseGame` mas terminavam direto no próprio modal. Quem só jogava esses três não ganhava XP, não mantinha sequência e não desbloqueava nada
- [x] **Nim e Torre de Hanói emitiam seis conquistas que não existiam** — ids soltos que iam parar no perfil como texto e, com o Play Games ligado, seriam recusados pelo servidor. Agora os jogos publicam fatos e o catálogo decide o que vira conquista
- [x] **"20 / 19 jogos experimentados"** — a contagem lia as chaves gravadas em vez do catálogo, e o id de fallback `playtable` (que a suíte de testes produz) virava um vigésimo jogo, fechando sozinha a conquista de jogar todos

### 🔧 Técnico

- [x] **Testes** — 470 no total: os 31 do motor de gamificação (incluindo a nuvem e a política de ids do Play Games), os 9 da escada de dificuldade, os do toque nos dois mapas da Batalha Naval e a comparação casa a casa entre as duas gerações de captura das Damas (a busca repete a regra direto no vetor de casas porque o Dicionário de `CheckersRules` é lixo puro num nó de busca)
- [x] **Ferramentas de bancada das Damas** — `tools/_bench_damas.gd` mede o custo por jogada em cada degrau (212 ms de média e 441 ms no pior nó, num Mac) e `tools/_forca_damas.gd` joga um degrau contra o outro. Foi ele que mostrou o degrau 7 perdendo do 5
- [x] **Captura de tela** — sai na resolução lógica do aparelho e chama métodos na cena antes do disparo
- [x] **`android/pgs/` versionado, `android/build/` descartável** — a integração Android inteira (fonte do plugin, meta-data do manifesto, dependências do SDK) mora em `android/pgs/` e é reaplicada por `install.sh`, que é idempotente e tem `--check`. `android/build/` é gerado pelo Godot e está no `.gitignore`: reinstalar o modelo de compilação apagaria tudo. Os build scripts chamam o instalador sozinhos e passam a dependência pela propriedade oficial `-Pplugins_remote_binaries`, sem `build.gradle` editado à mão
- [x] **220 chaves de tradução novas** em pt-BR, inglês e espanhol — conquistas, missões, ligas, itens de coleção e a tela de perfil. A suíte cobra: conquista sem tradução aparece na tela como id cru
- [x] **`android/build/` fora do import do Godot**, e binários de tradução reimportados com o Godot 4.7.2

---

## [v0.5.0 (2026-08-26)](https://github.com/ricagames-studio/PlayTable/compare/v0.4.0...v0.5.0)

### ✨ Novidades

- [x] **Gamão 3D / Backgammon (`games/gamao/`)** — Implementação completa do clássico jogo de tabuleiro e estratégia de Gamão em 3D imersivo. Tabuleiro clássico entalhado em nogueira e mogno nobre com feltro verde aveludado, 24 pontas triangulares em bordo e mogno, 30 peças chanfradas em marfim e obsidiana, barra central e bandejas laterais de bear-off, física e rolagem de dados 3D, e movimentação fluida em arco parabólico via Tweens.
- [x] **Regras Oficiais e IA Tática de Gamão** — Regras completas de captura de blots para a barra, reentrada obrigatória, bloqueio de pontos (2+ peças), recolhimento final (Bear-off), cálculo de Pip Count em tempo real e IA com 3 níveis de dificuldade (Fácil, Médio, Mestre) e modos vs IA / 2 Jogadores Local.
- [x] **Gamificação e Conexão de Eventos** — Integração com `GameEventBus` (`match_completed`, `xp_gained`), `PlayerProfile` (vitórias, partidas, streak diário), recompensas multiplicadas por Gammon (2x) e Backgammon (3x), modal de resultado e suporte a Desfazer (Undo) no turno.
- [x] **Jogo de Nim 3D (`games/nim/`)** — Implementação do lendário jogo de estratégia matemática e raciocínio combinatório em 3D. Tabuleiro em nogueira e mogno nobre com canaletas aveludadas, moedas/gemas chanfradas em PBR com física e animação em arco até a cesta de descarte.
- [x] **IA Inteligente com Teorema de Bouton (Nim-Sum)** — Algoritmo de Nim-Sum com 3 níveis de dificuldade (Fácil, Médio, Mestre) com suporte a estratégias perfeitas nos modos Normal Play e Misère (Marienbad).
- [x] **Modo 2 Jogadores Local e Presets Clássicos** — Suporte a partidas de Pass-and-Play local, alternância de regras Normal e Misère, e presets `[1, 2, 3]`, `[3, 4, 5]`, `[1, 3, 5, 7]` (Marienbad) e `[1, 2, 3, 4, 5]`.
- [x] **Gamificação e Conquistas de Nim** — Concessão de XP, integração com `PlayerProfile` e conquistas (`ACH_NIM_FIRST_WIN`, `ACH_NIM_MISERE_MASTER`, `ACH_NIM_PYRAMID_SOLVER`).
- [x] **Torres de Hanói 3D (`games/hanoi/`)** — Implementação completa do clássico jogo de lógica e estratégia matemática em 3D imersivo. Apresenta base e pinos nobres em mogno, nogueira e ouro polido, discos com pedras preciosas (Rubi, Âmbar, Ouro, Esmeralda, Turquesa, Safira, Ametista, Obsidiana), movimentação parabólica suave em arco por Tweens, amortecimento elástico e som de encaixe sem bugs.
- [x] **Seletor de Dificuldade de 3 a 8 Discos** — Configuração instantânea da quantidade de discos com cálculo automático do número mínimo ótimo de movimentos (\(2^n - 1\)).
- [x] **Recursos de Acessibilidade e Apoio** — Sistema ilimitado de Desfazer (Undo), Dicas (Hints) e Solver Automático demonstrativo com animação passo a passo da solução ótima recursiva.
- [x] **Integração com Gamificação & Maestria** — Avaliação por estrelas (1 a 3 estrelas), disparo de eventos `GameEventBus`, concessão de XP e conquistas (`ACH_HANOI_3_PERFECT`, `ACH_HANOI_5_SOLVED`, `ACH_HANOI_MASTER`) e integração com `PlayerProfile` e `MasteryEngine`.

### 🐛 Correções

- [x] **Damas não aceitavam clique** — o raiz de cada jogo é uma `Control` de tela inteira e, no filtro de mouse padrão, retém o toque antes de ele chegar ao `Picker` do `Board3D`. As Damas são o único jogo que entra por *picking* 3D — o merge da `safety-p07` apagou a grade 2D delas — e ficaram injogáveis: sem clique não há seleção, sem seleção não há salto. `BaseGame._init()` põe o raiz em `MOUSE_FILTER_IGNORE` para os 16 jogos; os botões da HUD seguem recebendo o toque
- [x] **Um toque disparava `cell_clicked` duas vezes** — com `emulate_mouse_from_touch` ligado (o padrão do projeto) cada toque chega como `InputEventScreenTouch` e de novo como `InputEventMouseButton` emulado, e o `Picker` tratava os dois. Com a emulação ligada só o mouse conta
- [x] **A frota da Batalha Naval nunca foi desenhada** — `_render_ship_3d` lia `ship["is_vertical"]`, `start_row` e `start_col`, chaves que `BattleshipRules` nunca gravou (o navio é `{name, size, cells, hits, sunk}`). A aba *Frota* morria no primeiro navio com *Invalid access*. Os cascos agora saem das `cells` — e ganharam cor clara, porque o casco antigo tinha a mesma luminância das casas do oceano
- [x] **Batalha Naval entra pelo próprio tabuleiro** — o toque vinha de uma grade 2D de botões de 32 px (17 dp num telefone comum) alinhada à mão sobre uma câmera fixa que não coincidia com ela. Passa a usar o `cell_clicked` do `Board3D`, com a câmera enquadrando o tabuleiro como nas Damas. Pinos caem e assentam, o de acerto pulsa, os navios emergem um a um ao abrir a aba da frota, e tocar na aba errada ou numa coordenada já atacada responde no status em vez de calar
- [x] **`tests/gdscript/integration/test_touch_input.gd`** — nenhum teste simulava um toque, e a aba *Frota* só renderiza ao trocar de aba; foi por isso que tudo acima passou. Os seis testes novos empurram um clique de verdade pelo viewport raiz (um `SubViewport` solto não processa *picking* para eventos empurrados) e conferem seleção nas Damas, tiro na Batalha Naval, a frota desenhada com contraste, o raiz dos 16 jogos e o disparo único por toque
- [x] **Quatro em Linha desenhado de cabeça para baixo** — `_make_move` calculava `visual_row = (ROWS - 1) - row` apoiado num comentário que dizia *"logic row 0 is bottom"*, mas `drop_piece` preenche do índice `ROWS-1` para o 0: a linha `ROWS-1` é o fundo. Como no desenho o y cresce para baixo, linha lógica e linha visual já coincidiam — a inversão punha a primeira ficha de cada coluna no topo, com a pilha crescendo para baixo. A conta virou `cell_center_y()`, um método nomeado que os testes conseguem interrogar
- [x] **Fundação vazia da Paciência aceitava qualquer ás** — `can_place_on_foundation` ganhou o parâmetro `required_suit`; com `-1` o contrato antigo segue valendo. As duas chamadas de `KlondikeGame` passavam `req_suit` e conferiam `card.suit` por fora, cada uma com sua cópia da condição
- [x] **IA do Uno jogava com a cor fixa** — `UnoRules.pick_best_color_for_hand` existia e implementava a heurística de maioria, mas `UnoLikeGame` não a chamava: ao jogar um curinga a IA fixava azul, ou vermelho no caminho de comprar-e-jogar
- [x] **Trocar a qualidade não descartava o que já tinha sido gerado** — `MeshBuilder3D` guarda malhas construídas com `Quality3D.radial_segments()` e `TextureFactory3D` guarda texturas, e nenhuma das chaves de cache inclui o *tier*. As três `clear_cache()` existiam exatamente para isso e ninguém as chamava: depois de `set_tier()` as peças continuavam com a geometria do nível anterior pelo resto da sessão
- [x] **Arquivo de teste descartado pelo GUT não reprovava nada** — um `.gd` que não compila era descartado com *"Ignoring script … because it does not extend GutTest"*, um aviso no meio da saída, e a suíte seguia verde com menos testes. Aconteceu com `test_table_item_3d.gd`, que sumiu inteiro por um `:=` sobre `add_child_autofree()`. O runner agora sai com 1. No mesmo arquivo, o carimbo de reimportação passou a cobrir a lista de `class_name`: uma classe nova só entra no `global_script_class_cache.cfg` depois de um `--import`, e até lá quem herda dela morre em *"Could not find base class"*

### 🔧 Técnico

- [x] **As outras duas cópias de regras foram fechadas** — o Jogo da Velha tinha `_check_win`, `_is_draw` e `_get_ai_move` inline sobre um `Array` plano enquanto `TicTacToeRules` fazia o mesmo sobre `Grid2D` sem ninguém chamar; havia até um teste varrendo as 6.561 posições possíveis só para travar a divergência entre as duas. Ele provou a equivalência, o que tornou a troca segura, e agora confere o que sobrou. `MemoryRules` era um caso diferente: recebia `Card` e lia `custom_data["pair_id"]`, um modelo que `MemoryGame` nunca usou — não era lógica duplicada, era regra escrita para outro jogo. Passou a falar em símbolos, que é o que a cena tem. `Deck.create_memory_deck()`, que só alimentava o modelo abandonado, saiu junto
- [x] **Tipo de retorno em todas as funções** — eram 41 sem declarar, agora zero. Declarar o retorno destravou a inferência rio abaixo: `shared/` foi de 66% para 95% tipado sem escrever um tipo à mão
- [x] **Os 70 `@onready` ganharam tipo** — `:=` não serve neles: inferiria `Node` e quebraria o acesso aos membros da subclasse. O tipo real saiu da própria cena, lendo os `.tscn`. Os casos que sobravam vinham de `Grid2D.get_cell()`, que devolve `Variant`, e foram anotados com o tipo que o código já assumia. O parser reprovou 16 dessas anotações de primeira, todas em `MinesweeperRules`, onde eu tinha escrito `int` sobre um `Dictionary` — exatamente o erro que a tipagem existe para expor
- [x] **39 constantes `preload` mortas** em 20 arquivos, todas duplicando classes que já têm `class_name` e nenhuma usada uma única vez
- [x] **Os links do CHANGELOG estavam quebrados** — apontavam para `github.com/ricagames-studio/PlayTable`, que responde *Repository not found*. O repositório é `ricagames-studio/PlayTable`, e os seis links de comparação de versão não abriam

- [x] **Framework de jogadores e rede removido** — `IPlayerController`, `HumanPlayerController`, `AIPlayerController`, `RemotePlayerController`, `TurnManager`, `Player` e `GameAction` somavam 235 linhas e nenhum dos 16 jogos instanciava qualquer uma delas; os dois únicos usos do identificador `Player` fora do `core_engine` eram comentários. Pior que o peso morto: `test_core_systems.gd` cobria `TurnManager` e `GameAction` com dez testes, então parte da suíte verde falava de código que o aplicativo não executa. Saiu junto, com `ConnectFourBoardVisual.gd`, que ninguém referenciava
- [x] **O Quatro em Linha tinha duas implementações completas das mesmas regras** — a cena usava `ConnectFourBoard` e `ConnectFourAI`; a suíte exercitava `ConnectFourRules`, que ninguém chamava. Ficou o `ConnectFourRules`, melhor nos dois pontos onde diferiam: clona o grid para simular em vez de escrever em `board.grid` e desfazer depois — o próprio `ConnectFourAI` trazia um *"WARNING: Simulates moves by directly mutating board.grid"* no cabeçalho — e tem a preferência pela coluna central que faltava. `ROWS` e `COLS` eram declarados em cinco arquivos e `CELL_SIZE` em três, com o raio do furo sob dois nomes para o mesmo `34.0`
- [x] **`TableItem3D`, base de `Card3D` e `Token3D`** — os dois faziam `extends Node3D` e tinham convergido sozinhos: `_kill`, `hover` e `select` idênticos, `reject` batendo em 7 das 10 linhas, `vanish` em 9 das 14, e a sombra de contato o mesmo bloco com outro tamanho de quad. A única diferença real do `reject()` era a amplitude do tremor, agora `reject_shake`/`reject_settle` escritos uma vez. Card3D 214 → 172 linhas, Token3D 269 → 242
- [x] **`CardCollection`, base de `CardPile`, `CardHand` e `Deck`** — as três repetiam `size()`, `is_empty()`, `clear()` e `to_dict()` com corpos idênticos, e `count()` era alias de `size()` dentro do próprio arquivo, a mesma função escrita duas vezes em três arquivos. Nenhuma chamada a `count()` existia em `games/` nem em `tests/`: saiu em vez de subir
- [x] **`GameMenu`, base de `MenuTabuleiro` e `MenuCartas`** — os dois eram idênticos em 29 das 31 linhas, divergindo na consulta ao catálogo e no caminho gravado em `current_menu`. Cada um caiu para 12 linhas
- [x] **O status da partida passa pelo `set_status()` do `BaseGame`** — a API nasceu na deduplicação da v0.4.0 e ninguém adotou: os 16 jogos escreviam em `status_label.text` direto, 96 vezes, por fora da guarda de nulo que o próprio `BaseGame` documenta
- [x] **Tipagem estática em `games/` e `core/`** — 421 declarações locais passaram a usar `:=`. As 136 restantes foram revertidas uma a uma porque o Godot recusou: ou o valor vem de `Dictionary`/`Array`, que devolvem `Variant`, ou a função chamada não declara retorno. `games` foi de 0% para 69% tipado, `core` de 3% para 100%
- [x] **`shared/pecas/Piece.gd` virou `shared/ui/Piece2D.gd`** — o nome colidia com o `class_name Piece` de `shared/core_engine/board/Piece.gd`, que é outra coisa, e `shared/pecas` era o único diretório em português dentro de `shared/`

- [x] **Engine migrada para o Godot 4.7.2** — `config/features` saiu de `4.3`, que ja nao correspondia ao editor em uso (o `Godot.app` da raiz e 4.6 e a CI fixava `4.6.3-stable`), e passou a declarar `4.7`. O pin da CI foi para `4.7.2-stable` e o template de build Android foi reinstalado a partir da `android_source.zip` da versao nova, que sobe `compileSdk` e `targetSdk` para 36 e exige JDK 17. A suite inteira roda na engine nova sem uma linha alterada: 404 testes, 398 passando, 6 pending de layout que ja existiam


## [v0.4.0 (2026-08-24)](https://github.com/ricagames-studio/PlayTable/compare/v0.3.0...v0.4.0)

### ✨ Novidades

- [x] **Suíte de testes que roda o GDScript de verdade** — 350 testes GUT em 20 arquivos, executados headless contra os `.gd` e os `.tscn` de produção. Um arquivo por jogo (`tests/gdscript/unit/`), mais núcleo, i18n e um teste de integração que instancia as 16 cenas de verdade
- [x] **CI no GitHub Actions** — `.github/workflows/ci.yml` roda a suíte em todo push e pull request, com Godot 4.6.3 e o addon GUT em cache, e publica o relatório JUnit como artefato
- [x] **`tests/run_gut.sh`** — runner local que acha um Godot 4.4+ no `PATH`, no repositório ou em `/Applications`, instala o GUT sob demanda e reimporta os recursos quando a engine ou o addon mudam
- [x] **Mesa 3D reconstruída** — o trabalho que estava parado num branch de segurança desde antes da v0.3.0 entrou: `CameraRig3D` (enquadramento calculado a partir do próprio tabuleiro, sem distância escrita à mão), `GameTheme3D` (paletas nomeadas por ambientação), `TextureFactory3D` e `CardArt2D` (texturas e faces de carta geradas em tempo de execução), `CardAtlas3D`, `Quality3D` (níveis de qualidade) e `Tokens3D` (constantes de arco, duração e espessura que os jogos repetiam). Mais cinco ferramentas de bancada em `tools/` para prévia de atlas, *benchmark* de textura e conferência de malha e referências
- [x] **Google Play Games** — `core/services/PlayGamesManager.gd` entra como autoload, com o roteiro de integração em `docs/PLAY_GAMES_SIDEKICK.md`
- [x] **Ficha de loja em 27 idiomas** — título, descrição curta, descrição completa, *feature graphic* e capturas para `ar`, `de-DE`, `en-AU/CA/GB/US`, `es-419/ES/US`, `fr-CA/FR`, `hi-IN`, `id`, `it-IT`, `ja-JP`, `ko-KR`, `nl-NL`, `pl-PL`, `pt-BR/PT`, `ru-RU`, `sv-SE`, `th`, `tr-TR`, `vi`, `zh-CN/TW`
- [x] **Política de privacidade** — `PRIVACY_POLICY.md` e `docs/privacy.html`, exigidas pela ficha da Play Store
- [x] **`build_aab.sh`** — gera e assina o *bundle* de release. A senha do *keystore* é lida de um arquivo fora do repositório; nada de credencial versionada

### 🐛 Correções

- [x] **Tweens soltos disparando sobre nós já liberados** — dez chamadas usavam `get_tree().create_tween()`, que cria o tween na SceneTree em vez de amarrá-lo ao nó animado. Ao trocar de cena, reiniciar a partida ou dar `queue_free` nas cartas do Jogo da Memória, o tween seguia rodando e chamava o callback sobre uma instância morta (*Trying to call a lambda with an invalid instance*). Trocadas por `Node.create_tween()`, que é o que o resto do projeto já usava
- [x] **Resta Um estava intransitável** — `PegSolitaireGame._execute_jump` lia `target_dict["jumped"]`, chave que `PegSolitaireRules.get_valid_moves_for_peg` nunca devolveu (as chaves são `from`, `over` e `land`). O acesso derrubava a função com *Invalid access to property or key* antes de qualquer `set_cell`: selecionar uma esfera funcionava, tocar no furo de destino não fazia absolutamente nada. Nenhuma partida podia ser jogada até o fim
- [x] **A suíte de testes não rodava desde a migração para a Godot 4.6** — `tests/run_gut.sh` só chamava o `install_gut.sh` quando `addons/gut/gut_cmdln.gd` estava ausente, então a versão fixada nunca era conferida e o GUT 9.3.0 da época da 4.3 sobreviveu à migração feita na v0.3.0. Na 4.6 esse addon nem carrega: o 9.3.0 declara `class_name Logger` e a 4.6 passou a ter uma classe nativa com esse nome, então o `gut.gd` morre em *Parse Error: The member "Logger" shadows a native class*. Pior, o `gut_cmdln.gd` ainda saía com código 0 — a CI e o runner local davam verde sem ter executado um único teste. O runner agora sempre delega ao `install_gut.sh`, que já compara o carimbo `.gut_version` com a versão fixada

### 🔧 Técnico

- [x] **Ciclo de vida dos 16 jogos concentrado em `shared/`** — o botão voltar tinha 14 cópias, o reiniciar 11 (mais 3 sob outro nome), o fim de partida 8 e a grade de toque 6. Nasceram `shared/BaseGame.gd` (navegação de volta, reinício, `game_over`, `finish_game()`, `set_status()`, `reveal_result_modal()`) e `shared/GridGame.gd` (`build_touch_grid()`, herdada pelos 6 jogos cujo tabuleiro é uma grade). Os 16 jogos e a tela de *placeholder* migraram **um por commit**, com a suíte verde em cada um: `_on_btn_back_pressed` foi de 14 para 1, `_on_btn_restart_pressed` de 11 para 1 e `_setup_touch_grid` de 6 para 0. `games/` perdeu 207 linhas e `shared/` ganhou 152, das quais 146 são as duas classes novas
- [x] **Nenhuma abstração forçada nos jogos de cartas** — o corte não é *tabuleiro × cartas* e sim *quem tem grade de células*: Mancala, Ludo e Dominó são de tabuleiro e herdam direto de `BaseGame`; Blackjack, Uno-like e Paciência são de cartas e compartilham voltar, reiniciar e fim de partida. O Poker é o caso-limite — video poker não tem fim de partida nem botão reiniciar, a rodada anda por um `game_phase` de três estados — e por isso herda **só a navegação**, deixando `finish_game()`, `btn_restart` e `_start_new_game()` intocados. Nenhuma bandeira ou condicional foi acrescentada a `BaseGame` para acomodar exceção
- [x] **A IA dos 4 jogos continua separada** — `get_best_move` aparece 4 vezes, mas são 4 algoritmos que só coincidem no nome: heurística fixa devolvendo `int` no Jogo da Velha, minimax com poda alfa-beta devolvendo `Vector2i` no Reversi, primeira jogada válida devolvendo `Dictionary` nas Damas e vencer/bloquear/aleatório sobre um `ConnectFourBoard` no Quatro em Linha. Uma assinatura comum exigiria um tipo de estado comum e um conceito de jogada comum, para quatro implementações que não se substituem. **Fica como está**
- [x] **Bandeiras de fim de partida unificadas** — `game_won` da Paciência era o `game_over` do jogo com outro nome (guardava os quatro tratadores de toque e nada mais) e virou a bandeira herdada: uma a menos, não uma a mais. No Blackjack, `_start_game()` passou a se chamar `_start_new_game()` — era a única das 11 cópias do botão reiniciar que chamava outro nome. E o botão voltar da tela de *placeholder*, 14ª cópia, virou o `menu_scene_path` que ela preenche a partir da chave `current_menu`
- [x] **14 testes novos para a camada compartilhada** (mais 4 que vieram junto das migrações, somando 18 no total) — `tests/gdscript/unit/test_shared_lifecycle.gd` bate direto em `BaseGame` e `GridGame` (os dois nomes de cada botão caindo no mesmo método, `finish_game()` com e sem os nós opcionais, a mesa 3D comemorando só na vitória, e o tamanho, o callback, as casas desligadas e a remontagem da grade). Em `test_catalog.gd`, dois guardas pelo lado de fora: as 16 cenas instanciam como `BaseGame` apontando para o menu da própria categoria, e nenhum `.gd` de `games/` volta a declarar sua cópia do voltar, do reiniciar ou do `game_over`
- [x] **`core/estatisticas/` é um diretório vazio** — o plano de unificação previa ligar o ciclo compartilhado a `core/estatisticas`, `core/save`, `core/i18n` e `core/audio`. Só o áudio entrou (`play_click()`, que os botões voltar e reiniciar agora tocam nos 16 jogos, antes só em 3). Estatísticas não existem: o diretório está vazio e o git não rastreia nada dentro dele. `SaveManager` só tem `set_setting`/`get_setting` e nenhum jogo persiste partida ou placar — integrar exigiria inventar o contrato. E os status dos jogos são português fixo, sem chave no `translations.csv`: traduzir é projeto próprio. Os três cortes seguem a regra do próprio plano, de não acrescentar bandeira nem condicional a `BaseGame` para acomodar exceção
- [x] **`docs/CICLO_DE_VIDA_DOS_JOGOS.md`** — o levantamento função a função contra o que `shared/` já oferecia, com a contagem antes e depois e o registro de que `GenericGame` nunca foi classe-base, apesar do nome: é a tela de "em breve" mostrada quando um `GameDefinition` tem `is_implemented = false`
- [x] **GUT 9.7.1 como framework** — roda por `-s addons/gut/gut_cmdln.gd`, sem janela e sem habilitar plugin, e sai com código 1 quando há falha. O addon não é versionado (11 MB de código de terceiros, 8,8 MB deles num único `.tscn` do painel do editor): `tests/install_gut.sh` busca a versão fixada sob demanda. A versão está amarrada à engine — o 9.7.x exige Godot 4.4+ e o 9.3.x é o último que roda na 4.3
- [x] **Os 7 arquivos Python de teste foram removidos** — `test_board_games.py`, `test_card_games.py`, `test_integration_simulations.py`, `test_core_systems.py`, `test_i18n.py`, `test_all_games_catalog.py` e `run_tests.py`. Eles reimplementavam as regras de cada jogo em Python e testavam a reimplementação; os 70 arquivos `.gd` que rodam no aplicativo não eram exercitados por nada. Os casos foram aproveitados como especificação, um jogo por vez, e cada migração apagou o equivalente Python
- [x] **`export_presets.cfg`** — passa a excluir `tests/*`, `addons/*` e `.gutconfig.json`, para o APK não carregar código de teste
- [x] **Todos os branches de trabalho convergiram** — `claude/p07-gut-testes-reais`, `claude/p15-deduplicacao-jogos`, `claude/p04-varredura-segredos` e `claude/safety-p07` entraram na `develop` e daí na `master`; só `master` e `develop` seguem existindo. O único conflito real foi em `games/damas/CheckersGame.gd`, onde os dois lados mexeram no `_ready()`: ficou a herança de `GridGame` e o preenchimento dos nós de `BaseGame` da p15, mais o `apply_theme()`, o `set_safe_area()` e o `frame_content()` da safety-p07
- [x] **Campo Minado passou a falar com o tabuleiro pela API de estado** — `_sync_revealed_3d` e `_trigger_game_over` mexiam direto em `board_3d.cell_meshes[r][c]`, montando `StandardMaterial3D` na mão para cada casa; agora usam `board_3d.set_cell_state()` com `HIGHLIGHT`, `LAST_MOVE` e `INVALID`
- [x] **Empacotamento em AAB** — `export_presets.cfg` passa a `gradle_build/export_format=1`, com `min_sdk=24` e `target_sdk=35`, e o caminho de saída vira `build/android/PlayTable.aab`

**Achados registrados, ainda sem decisão:**

- [x] **Regras duplicadas e código morto** — *Jogo da Velha e Memória resolvidos na v0.5.0 (`4470448`, `f0d1fdd`), Quatro em Linha na v0.5.0 (`8e3df06`); a orientação do Dominó em [Unreleased]* — `TicTacToeRules.gd`, `ConnectFourRules.gd` e `MemoryRules.gd` não são referenciados por ninguém: as cenas têm a própria cópia das regras. `DominoGame` repete a orientação da pedra inline em dois lugares em vez de chamar `DominoRules.orient_tile_for_side`. Enquanto as duas versões existirem, os testes cobrem as duas — no Jogo da Velha, um teste compara as 6.561 posições possíveis para travar a divergência
- [x] **IA do Uno joga com a cor fixa** — *resolvido na v0.5.0 (`195bcc9`); teste pela cena em [Unreleased]* — `UnoRules.pick_best_color_for_hand` implementa a heurística de maioria que o teste Python cobria, mas `UnoLikeGame` não a chama: ao jogar um curinga, a IA fixa `active_color` em azul (ou vermelho, no caminho de comprar-e-jogar)
- [x] **`ConnectFourAI` promete minimax e não entrega** — *resolvido na v0.7.0 (`4494b52`), negamax com poda alfa-beta* — o cabeçalho diz *"minimax with alpha-beta pruning"*; o código é vencer/bloquear/aleatório, sem poda e sem a preferência pela coluna central que o `ConnectFourRules` tem
- [x] **Tabuleiro do Quatro em Linha desenhado de cabeça para baixo** — *resolvido na v0.5.0 (`195bcc9`); teste do toque à vitória em [Unreleased]* — `ConnectFourGame._make_move` calcula `visual_row = (ROWS - 1) - row` apoiado num comentário que diz *"logic row 0 is bottom"*, mas `drop_piece` preenche do índice 5 para o 0, então a linha 0 é o topo. A primeira ficha de cada coluna é desenhada em cima e a pilha cresce para baixo
- [x] **Nomes dos jogos nunca são traduzidos** — *resolvido na v0.7.0 (`977aa1f`)* — o `GameCatalog` aponta para chaves `GAME_DESC_*` que não existem no `translations.csv`, enquanto o CSV traz 16 chaves `GAME_*` com o nome de cada jogo que ninguém consome: `MenuTabuleiro` e `MenuCartas` montam o botão com `game.title`, texto fixo em português
- [x] **`KlondikeRules.can_place_on_foundation` não confere o naipe na fundação vazia** — *resolvido na v0.5.0 (`195bcc9`)* — aceita qualquer ás em qualquer uma das quatro. Só não vira bug porque `KlondikeGame` confere `card.suit == req_suit` antes de chamar

## [v0.3.0 (2026-08-23)](https://github.com/ricagames-studio/PlayTable/compare/v0.2.1...v0.3.0)

### 🎨 Melhorias

- [x] **APK 11 MB menor** — as 16 capturas de tela em `screenshots/` eram importadas pelo Godot e viajavam dentro do aplicativo, porque o preset usa `export_filter="all_resources"`; um `.gdignore` no diretório tira as imagens do pacote sem removê-las do repositório. De 63,5 MB para 52,4 MB

### 🔧 Técnico

- [x] **Migração para Godot 4.6** — a 4.3 não tem como ser compilada no buildserver do F-Droid: o Debian trixie de lá só oferece JDK 21 e 25, o Godot exige exatamente o 17 em todas as versões, e o Gradle 8.2 que a 4.3 carrega sequer roda em Java 21 (suporte veio no 8.5). A 4.6 traz Gradle 8.11.1 e AGP 8.6.1, que rodam em 21. Os 70 scripts e 27 cenas importaram e exportaram sem uma única alteração em `project.godot` ou `export_presets.cfg`
- [x] **Arquivos `.uid` versionados** — o Godot 4.4+ passou a identificar cada script por UID em vez de caminho; os 70 arquivos entram no versionamento, como a documentação do Godot exige, para que mover um script não quebre as referências

## [v0.2.1 (2026-08-22)](https://github.com/ricagames-studio/PlayTable/compare/v0.2.0...v0.2.1)

### 🐛 Correções

- [x] **Autoloads ocultados por `class_name`** — `SceneManager`, `SaveManager`, `AudioManager` e `LocaleManager` declaravam uma classe global com o mesmo nome do singleton; no Godot 4.3 isso gerava `Class "X" hides an autoload singleton` e fazia 26 scripts (todos os menus e os 16 jogos) falharem ao carregar. Removida a linha `class_name` dos quatro autoloads
- [x] **Links quebrados na documentação** — os 16 links do catálogo no `README.md` apontavam para `file:///Users/...`; agora são relativos. Links do `CHANGELOG.md` migrados do GitLab privado para o GitHub
- [x] **`LICENSE`** — placeholder `[Developer Name]` substituído por `Ricardo Sierra`

### 🔧 Técnico

- [x] **`export_presets.cfg` completo e sem chaves** — o preset era um stub de ~17 chaves que o Godot 4.3 rejeitava (keystore parcialmente preenchida e `architecture/*` no singular, ignorado em favor de `architectures/*`). Regenerado com as 202 chaves de um preset real, sem nenhuma chave `keystore/*`, `package/signed=false`, `arm64-v8a` + `armeabi-v7a`, `package/name="PlayTable"`
- [x] **Preparação para F-Droid** — `export_presets.cfg` versionado (removido do `.gitignore`), cache do editor `.godot/` removido do índice (o `uid_cache.bin` reprovava no scanner e o `project_metadata.cfg` vazava caminhos absolutos). Scanner do F-Droid passa de 1 problema para 0
- [x] **Keystore de release removida do histórico** — a chave privada de assinatura estava versionada e publicamente acessível no GitHub e no GitLab, com a senha em claro no `build_apk.sh`. Histórico reescrito com `git filter-repo`, senha redigida e chave marcada como comprometida. Os SHAs de todos os commits mudaram e as tags foram recriadas
- [x] **`build_apk.sh`** — export sempre sem assinatura; assinatura virou passo separado com `apksigner`, usando `KEYSTORE_PATH` (fora do repositório) e `KEYSTORE_PASSWORD` via ambiente

## [v0.2.0 (2026-08-19)](https://github.com/ricagames-studio/PlayTable/compare/v0.1.0...v0.2.0)

### ✨ Novidades

- [x] **Suíte de Testes Automatizados e de Integração:** 64 testes unitários e de integração E2E criados e 100% aprovados, cobrindo todos os 16 minijogos de tabuleiro e cartas, persistência, regras de IA, internacionalização e simulações completas de partidas sem deadlocks
- [x] **Runner de Testes Mestre (`tests/run_tests.py`):** Script executável via terminal com relatório visual consolidado de cobertura por jogo e métricas de execução
- [x] **Catálogo Completo dos 11 Jogos de Tabuleiro Validados:** Regras e testes implementados para Jogo da Velha, Damas, Batalha Naval, Quatro em Linha, Resta Um (Solitário), Campo Minado, Dominó, Ludo, Reversi, Mancala e Senet Egípcio
- [x] **Catálogo Completo dos 5 Jogos de Cartas Validados:** Regras e testes implementados para Paciência Klondike, Jogo da Memória, 21 (Blackjack), Cartas das Cores (Uno-like) e Poker (Video Poker)
- [x] **Internacionalização (i18n):** Suporte multilíngue completo com `LocaleManager.gd` e catálogos traduzidos em Português (`pt_BR`), Inglês (`en`) e Espanhol (`es`)
- [x] **Sistema de Áudio Centralizado:** Implementação de `AudioManager.gd` para efeitos sonoros e controle de volume persistente

### 🎨 Melhorias

- [x] **Ícone Vetorial Autoral (`icon.svg`):** Arte vetorial minimalista com dados e cartas estilizados em gradiente dourado e tema escuro
- [x] **Aprimoramento Visual 3D:** Peças esculpidas, tabuleiros texturizados e integração com `TabletopBackground.gd` e `TabletopEnvironment3D`
- [x] **Tema Escuro Moderno:** `MainTheme.tres` otimizado com botões arredondados, contrastes legíveis e estilo tabletop sofisticado

### 🐛 Correções

- [x] **Compatibilidade Godot 4 GDScript:** Corrigidas chamadas de construtor `super()` em `AIPlayerController.gd` e alinhadas assinaturas de métodos em todas as regras dos jogos (`BattleshipRules`, `CheckersRules`, `DominoRules`, `KlondikeRules`, `MinesweeperRules`, `PokerEvaluator`, `ReversiRules`, `PegSolitaireRules` e `UnoRules`)
- [x] **Paridade de Enums em Cartas:** Adicionados `SpecialType` e `ColorType` para descarte correto no Uno-like e tratamento de Ás dinâmico no Blackjack
- [x] **Resolução de Modal no macOS:** Tratado travamento de diálogo modal de persistência do AppKit via `-ApplePersistenceIgnoreState YES` na execução headless

### 🔧 Técnico

- [x] **Pipeline de Build Android (`build_apk.sh`):** Exportação headless automatizada gerando APK assinado (`JogosDeMesaOffline.apk`) via `apksigner` com `release.keystore`
- [x] **Arquitetura Modular:** Separação estrita em `core/` (save, áudio, i18n, navegação), `shared/` (motores de peças, tabuleiros, baralhos) e `games/` (módulos isolados por jogo)
- [x] **Zero Ads, Zero Tracking & 100% Offline:** Sem SDKs invasivos, sem internet necessária e dados salvos exclusivamente no dispositivo local

---

## [v0.1.0 (2026-08-18)](https://github.com/ricagames-studio/PlayTable/releases/tag/v0.1.0)

### ✨ Novidades

- [x] **Estrutura Base do Projeto:** Inicialização do repositório Godot 4.3 Engine para 16 minijogos de tabuleiro e cartas
- [x] **Navegação & Telas:** Menus de seleção divididos em Menu Principal, Menu de Tabuleiros e Menu de Cartas
- [x] **Persistência de Dados (`SaveManager.gd`):** Gerenciamento de configurações locais em JSON (`user://config.save`)
- [x] **Documentação Arquitetural:** Criação dos guias técnicos em `docs/` e `README.md`
