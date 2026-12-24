# PlayTable

Bem-vindo ao repositório do **PlayTable** — um aplicativo unificado, gratuito, open source, internacionalizado (i18n) e 100% livre de anúncios que reúne uma coleção de **35 jogos de tabuleiro, cartas e festa**, mais 7 simuladores de cassino com moeda fictícia, em uma experiência polida para dispositivos móveis e desktop (Godot 4.7.2 Engine).

---

## 🛡️ Nossos Princípios Fundamentais

1. **100% Gratuito & Open Source:** Todo o código sob licença MIT. Livre para estudo, modificação e distribuição independente (F-Droid, GitHub Releases).
2. **Offline First** — Os 35 jogos funcionam localmente. 27 deles também têm modo de rede opcional por código de sala.
3. **Internacionalização Nativa (i18n):** Suporte nativo a múltiplos idiomas (Português, Inglês, Espanhol) com troca dinâmica em tempo de execução.
4. **Sem Anúncios (Zero Ads):** Zero propagandas, sem banners, sem intersticiais e sem SDKs de rastreamento.
5. **Sem cadastro obrigatório.** Preferências e estatísticas dos clássicos ficam no aparelho. No teste interno das mesas compartilhadas, o servidor mantém a carteira e a atividade dos perfis provisionados.
6. **Sem Compras no App (Zero IAP)** — Todos os 35 jogos fora do Cassino liberados desde o início, sem paywalls ou microtransações.

---

## Cassino

Os 35 jogos de Tabuleiro, Cartas e Festa concedem moedas PlayTable nas builds com a extensão nativa. A categoria é liberada com 10 moedas e exige o aceite do aviso. Ela reúne Roleta Americana, Keno, Baccarat, Caça-níqueis, Roda da Fortuna, Dragon Tiger e Video Poker, que usa as fichas da própria mesa. Para testar no editor, execute `scripts/build_casino.sh` e abra o projeto com Godot 4.7.2.

Cada jogo tem modo individual local. A Roleta Americana também aceita mesas de até seis pessoas quando o serviço está configurado. A preparação dos pacotes, os testes e os requisitos de distribuição estão descritos no [guia do Cassino](docs/server/cassino.md).

## 🎮 Catálogo dos 35 Jogos Implementados

### 🎲 Jogos de Tabuleiro e Lógica (17 Jogos)
| Jogo | Complexidade | Destaques | Localização |
| :--- | :--- | :--- | :--- |
| **Jogo da Velha** | Muito Baixa | Grade 3x3, IA Minimax, placar e reinício | [`games/jogo_da_velha/`](games/jogo_da_velha/) |
| **Damas** | Baixa | Tabuleiro 8x8, capturas múltiplas, coroação de damas 👑 e IA | [`games/damas/`](games/damas/) |
| **Xadrez** | Alta | Mesa de Damas, peças 2D e 3D, IA de 0 a 10, dois jogadores e histórico de lances | [`games/xadrez/`](games/xadrez/) |
| **Batalha Naval** | Baixa | Grids 10x10 (Radar e Frota), 5 navios, IA Hunt & Target | [`games/batalha_naval/`](games/batalha_naval/) |
| **Quatro em Linha** | Baixa | Grade 7x6, animação de queda, IA e placar | [`games/quatro_em_linha/`](games/quatro_em_linha/) |
| **Solitário (Resta Um)** | Baixa/Média | Cruz de 33 furos, 32 pinos, botão Desfazer (Undo) e avaliação | [`games/solitario/`](games/solitario/) |
| **Campo Minado** | Baixa/Média | 9x9 com 10 minas, 1º clique seguro, flood-fill, modo bandeira e timer | [`games/campo_minado/`](games/campo_minado/) |
| **Dominó** | Média | 28 pedras (duplo-6), compra do dorme, encaixe de pontas e IA | [`games/domino/`](games/domino/) |
| **Ludo Simplificado** | Média | 4 jogadores (Humano + 3 IAs), dado 1-6 animado e capturas | [`games/ludo/`](games/ludo/) |
| **Reversi (Othello)** | Média | Tabuleiro 8x8 verde, viradas em 8 direções e matriz posicional | [`games/reversi/`](games/reversi/) |
| **Mancala (Kalah)** | Baixa/Média | 12 covas + 2 depósitos, semeadura anti-horária, turnos extras e IA | [`games/mancala/`](games/mancala/) |
| **Gamão** | Média | Tabuleiro 3D, dados, capturas e arrasto | [`games/gamao/`](games/gamao/) |
| **Sudoku** | Média | Grade 9x9, anotações e dificuldade progressiva | [`games/sudoku/`](games/sudoku/) |
| **Caminho Numérico** | Média | Caminhos com obstáculos, portais e estrelas | [`games/caminho_numerico/`](games/caminho_numerico/) |
| **Senet Egípcio** | Baixa/Média | Trilha serpenteante 3x10, varetas de lançamento (1-5) e casas sagradas | [`games/senet/`](games/senet/) |
| **Torres de Hanói** | Baixa | 3 a 8 discos 3D, física em arco, solver automático, undo e gamificação | [`games/hanoi/`](games/hanoi/) |
| **Jogo de Nim** | Baixa | 3 a 5 pilhas de gemas 3D, IA Teorema de Bouton, Normal e Misère | [`games/nim/`](games/nim/) |

### 🃏 Jogos de Cartas (13 Jogos)
| Jogo | Complexidade | Destaques | Localização |
| :--- | :--- | :--- | :--- |
| **Paciência Klondike** | Média | 7 colunas no tableau, 4 fundações, monte/descarte e auto-mover | [`games/paciencia/`](games/paciencia/) |
| **Paciência Spider** | Média/Alta | 2 baralhos, 10 colunas, 1 a 4 naipes, desafios diários, coroas e troféus | [`games/paciencia_spider/`](games/paciencia_spider/) |
| **Jogo da Memória** | Baixa | Cartas com emojis, animação 3D de flip e contador de jogadas | [`games/memoria/`](games/memoria/) |
| **21 (Blackjack)** | Baixa | Dealer com parada no 17, fichas/apostas e botão Dobrar | [`games/blackjack/`](games/blackjack/) |
| **Cartas das Cores (Uno)** | Média | 4 cores, cartas de ação (Pular, Inverter, +2, +4, Curinga) e IA | [`games/unolike/`](games/unolike/) |
| **Poker** | Alta | Texas Hold’em contra quatro adversários virtuais, com blinds, all-in e potes paralelos | [`games/poker/`](games/poker/) |
| **Truco Paulista e Truco Mineiro** | Média | Duplas contra a IA, vira ou manilhas fixas, truco e aumentos | [`games/truco_paulista/`](games/truco_paulista/), [`games/truco_mineiro/`](games/truco_mineiro/) |
| **Fodinha** | Média | Palpite de vazas, contagem de erros | [`games/fodinha/`](games/fodinha/) |
| **Buraco** | Alta | Duplas, canastras limpas e sujas, morto | [`games/buraco/`](games/buraco/) |
| **Cacheta e Pife** | Média | Trincas e sequências, com ou sem curinga | [`games/cacheta/`](games/cacheta/), [`games/pife/`](games/pife/) |
| **Sete e Meio** | Baixa | Contra a banca, figuras valem meio | [`games/sete_e_meio/`](games/sete_e_meio/) |

### Jogos de Festa (5 Jogos)
| Jogo | Complexidade | Destaques | Localização |
| :--- | :--- | :--- | :--- |
| **Dados do Blefe** | Média | Cinco dados por pessoa, aumentar ou duvidar; até seis pessoas pelo serviço de mesas | [`games/dados_blefe/`](games/dados_blefe/) |
| **Batalha de Dados** | Baixa | Seis rodadas de dois dados | [`games/batalha_dados/`](games/batalha_dados/) |
| **Purrinha** | Baixa | Palitos escondidos e palpite do total | [`games/purrinha/`](games/purrinha/) |
| **Onde está o Ás?** | Baixa | Cinco rodadas de atenção, cada vez mais rápidas | [`games/onde_esta_as/`](games/onde_esta_as/) |
| **Stop** | Baixa | De duas a seis pessoas no mesmo aparelho | [`games/stop/`](games/stop/) |

---

### Xadrez

Na partida contra a máquina, toque no nível da IA no rodapé e escolha a cor e a dificuldade. Confirme em **Nova partida**. O nível 0 é para treino. O nível 10 usa até 3,5 segundos por lance e escolhe a melhor continuação encontrada na última busca completa. O PlayTable ajusta a dificuldade após cada vitória ou derrota. O botão **Desfazer** volta ao início do seu último turno.

Execute `scripts/build_casino.sh` antes de abrir o editor para usar o [motor de xadrez em Rust](rust/src/chess/). Ele faz parte da extensão nativa compartilhada e joga offline. Sem a extensão, o jogo usa uma busca mais simples em GDScript.

## 🏗️ Arquitetura do Repositório

```text
/
├── core/                  # Sistemas comuns vitais do aplicativo
│   ├── i18n/              # LocaleManager e catálogo de traduções (translations.csv)
│   ├── telas/             # MainMenu, MenuTabuleiro (17 jogos), MenuCartas (13), festa (5) e cassino (7)
│   ├── navegacao/         # SceneManager: Transições suaves entre telas/cenas
│   ├── configs/           # Temas (Claro/Escuro), volume de sons, etc.
│   └── save/              # SaveManager: Armazenamento e persistência local JSON
├── shared/                # Componentes visuais e lógica reaproveitável
│   ├── pecas/             # Componentes de peões e peças
│   └── theme/             # Tema global (MainTheme.tres)
├── games/                 # Módulos dos jogos isolados (Regras, IAs, Lógicas únicas)
├── rust/                  # Extensão nativa: xadrez, cassino, jogos sociais e servidor de mesas
│   └── rooms/             # Servidor de salas online, sem Godot
└── tests/                 # Suíte GUT rodando contra o GDScript de produção
    ├── gdscript/unit/     # Um arquivo por jogo, mais núcleo e i18n
    └── gdscript/integration/  # O catálogo instancia as cenas de verdade
```

---

## 🧪 Testes

A suíte roda o GDScript real, headless, sem abrir janela:

```bash
tests/run_gut.sh                                   # suíte completa
tests/run_gut.sh -gselect=reversi                  # só um arquivo
tests/run_gut.sh -gselect=test_chess               # regras, IA e controles do xadrez
cargo test --manifest-path rust/Cargo.toml --release --lib chess
GODOT_BIN=/caminho/para/godot tests/run_gut.sh     # apontando a engine
```

O script exige a engine de `.godot-version` (hoje 4.7.2-stable), exata: quem
resolve é `scripts/godot_bin.sh`, o mesmo que os scripts de build usam. Ele
procura no `PATH`, em `~/Dev/godot-<versao>` e em `/Applications`,
instala o [GUT](https://github.com/bitwes/Gut) em `addons/gut` na primeira
execução (o addon não é versionado) e reimporta os recursos quando a engine
ou a versão do GUT mudam. O mesmo comando roda no GitHub Actions a cada push
e pull request — veja `.github/workflows/ci.yml`.

---

## 🛠️ Tecnologias e Compilação

- **Engine Principal:** Godot 4.7.2 (Mobile/Desktop) com suporte a exportação Android (`build_apk.sh`), iOS, Web e Desktop.
- **Configuração de Export:** Versionada em `export_presets.cfg` (preset `Android`, arquiteturas `arm64-v8a` + `armeabi-v7a`).
  O preset é propositalmente **não assinado** (`package/signed=false`) e não contém keystore, alias nem senha —
  isso permite builds reproduzíveis por terceiros (F-Droid). A assinatura é feita à parte pelo `build_apk.sh`,
  usando uma keystore mantida **fora do repositório** (`KEYSTORE_PATH`, padrão `~/keys/playtable-release.keystore`)
  e a senha via variável de ambiente `KEYSTORE_PASSWORD`.

---

Feito com 💙 para jogadores e desenvolvedores de software livre.
