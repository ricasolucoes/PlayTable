# Cassino do PlayTable

O módulo roda em builds internas de depuração com a extensão nativa. Os clássicos continuam disponíveis sem internet e sem a extensão. As moedas PlayTable não têm valor monetário. Não há loja, empréstimo, resgate, troca, transferência nem pagamento.

## Teste rápido

Use o Godot da versão em `.godot-version`, Rust estável recente, Cargo e Python 3. O teste de rede cria seis instalações temporárias, usa a interface de loopback e encerra os processos ao terminar. Cada instância termina três partidas de Jogo da Velha, aceita o aviso e coloca uma ficha de 10 na casa 00. As seis devem obter o mesmo identificador e número, com um débito em cada carteira. Para também renderizar a página do Gestão contra esse servidor, use o caminho do checkout do RicaGames com as dependências Composer instaladas.

```sh
scripts/build_casino.sh
cargo test --manifest-path rust/Cargo.toml --locked --features server
tests/run_gut.sh
PLAYTABLE_GESTAO_DIR="$PWD/../RicaGames" python3 tests/run_casino_network.py
```

O teste da página usa autenticação em memória e desativa o acesso ao banco. O teste de rede também roda sem `PLAYTABLE_GESTAO_DIR`. Os testes automatizados fazem parte de `.github/workflows/ci.yml` no PlayTable. No RicaGames, rode `vendor/bin/phpunit tests/Feature/PlayTableCasinoTest.php`. Para compilar as bibliotecas móveis, configure o NDK e o cargo-ndk, os alvos Rust armv7 e arm64 Android e aarch64-apple-ios e execute `scripts/build_casino.sh android ios` no macOS com Xcode.

## Uma rodada

| Tempo do servidor | Ação |
| --- | --- |
| 0 a 10 s | A roda gira. As fichas podem ser inseridas, retiradas ou repetidas explicitamente. |
| 10 a 17 s | A bola viaja em sentido contrário. A seleção permanece aberta. |
| 17 s | No más. O servidor encerra as edições no instante em que a bola completa 70% do voo. Grava um único sorteio e liquida as seleções recebidas. |
| 17 a 20 s | A bola desacelera e entra na casa sorteada. |
| 20 a 24 s | Resultado destacado. O ciclo seguinte começa com a seleção vazia. |

Um jogador sem fichas só observa. O histórico lateral mostra os últimos resultados da mesa. O painel de histórico traz as participações e o resultado líquido da carteira. Um jogador pode abrir as configurações, consultar regras ou sair a qualquer momento. A saída recebida antes do fechamento retira a seleção. Uma desconexão preserva a última seleção recebida. Para retirar as fichas com certeza, use Limpar e espere a confirmação antes do fechamento. O servidor decide pelo horário de recebimento. A interface bloqueia edições com relógio desatualizado.

Uma mesa recebe até seis perfis. O ingresso automático prioriza mesas com até três ocupantes. Quando todas as mesas abertas atingem pelo menos quatro, o serviço oferece a próxima e a cria ao primeiro ingresso. A lista permite escolher os lugares cinco e seis. A sessão ociosa perde o lugar após 12 s, preservando as fichas até a liquidação. Mesas vazias são retiradas. Cada perfil ocupa um lugar por vez.

O motor em `rust/src/roulette.rs` descreve 38 resultados como strings e 161 posições. Os multiplicadores são brutos. Uma ficha de 10 em pleno vencedor devolve 360. Os resultados `0` e `00` são distintos, verdes e não vencem apostas externas. O gerador descarta bytes a partir de 228 para deixar seis valores equiprováveis por casa. A animação apenas representa a decisão do motor ou do servidor.

## Carteira e jogos

`WalletService` é a ponte do Godot. `BaseGame._begin_round()` abre uma partida e `report_match_result()` a fecha uma única vez. O serviço confere a origem, o ciclo de vida da cena e os campos. O barramento continua atendendo XP, conquistas e missões. Reiniciar ou sair sem concluir não concede moeda. Partidas assistidas marcadas pelo jogo também são descartadas.

A política `REWARDS` em `rust/src/economy.rs` define 1 por conclusão, 3 por vitória, 2 por fase vencida, 2 por objetivo, 5 por recorde anterior superado, 5 por conquista e 1 a cada 100 pontos, com o restante acumulado. As fichas do Poker e as penalidades de Copas não entram como pontos. Novos clássicos devem constar no catálogo, herdar o fluxo de partida e fornecer fatos do resultado. Novos simuladores entram em `get_casino_games()` e usam o serviço central para registrar movimentações.

Ao chegar a 10, o desbloqueio fica gravado sem custo. A aceitação guarda a data e a versão `NOTICE`. Ao revisar o conteúdo do aviso, incremente essa versão em ambos os lados. As preferências da interface e do aparelho ficam em `SaveManager`. O saldo não usa o merge por máximo da nuvem de recordes.

## Modos de operação

Sem `PLAYTABLE_CASINO_URL`, o perfil local em `user://` mantém seu diário ao lado do save. Há uma mesa individual. A carteira local não se mistura com a de rede nem envia estatísticas ao Gestão.

Para a mesa compartilhada interna, compile `cargo build --manifest-path rust/Cargo.toml --locked --features server --bin casino-server`. O processo `rust/target/debug/casino-server` atende em `127.0.0.1` na porta `PLAYTABLE_PORT` (8076 por padrão). Use um diretório privado fora da raiz pública em `PLAYTABLE_STATE`, permissões 0700 e arquivos 0600. Gere cada credencial com o subcomando `device` em ambiente protegido, sem registrar a saída em logs.

| Destino | Configuração |
| --- | --- |
| Servidor | `devices.json` em `PLAYTABLE_STATE` é um objeto que associa cada `id` gerado ao respectivo `device_key`. Defina `PLAYTABLE_METRICS_TOKEN` separado, com 32 bytes aleatórios em hexadecimal minúsculo. |
| Instalação do Godot | `PLAYTABLE_CASINO_URL` com a origem HTTPS sem barra final, `PLAYTABLE_TOKEN` com o `token` e `PLAYTABLE_DEVICE_KEY` com o `device_key` da instalação. O modo de teste também aceita `http://127.0.0.1:8076`. |
| RicaGames | `PLAYTABLE_METRICS_TOKEN` igual ao do serviço. `PLAYTABLE_METRICS_URL` aponta por padrão para `http://127.0.0.1:8076/api/v1/casino/metrics`. Em ambiente não local, `RICAGAMES_ADMIN_IDS` deve conter, separados por vírgula, apenas IDs de administradores autorizados a todo o painel Filament. A lista vazia mantém o acesso fechado. |

Mantenha o endpoint de métricas privado. Publique apenas a rota de sincronização sob HTTPS no proxy interno. Limite a taxa por origem também no proxy. Não grave os segredos no aplicativo, no repositório, em URLs ou em logs. O serviço carrega as credenciais na inicialização. Mantenha as identidades com rodadas pendentes até a liquidação e preserve os diários, chaves e cabeças assinadas juntos nos backups.

## Contrato e integridade

- `POST /api/v1/casino/sync` usa Bearer por instalação. `state` retorna a carteira e páginas de 20 itens. `notice` confirma a versão. `join`, `watch`, `set` e `leave` administram a mesa. Uma edição contém `table`, `round`, `edit` e o mapa completo `bets`. O servidor recusa alterações tardias e versões ultrapassadas. Reenviar a mesma seleção não soma fichas. Não existe comando de giro, valor de crédito, ajuste livre ou resultado fornecido pelo jogador.
- O diário nativo serve de fila para fatos de partidas autenticados por HMAC e numerados em sequência. O servidor recalcula o crédito e rejeita mensagens sem assinatura válida, fora da ordem ou com campos extras. A chave local é específica da instalação. Uma segunda instalação não deve reutilizar a mesma identidade para gerar partidas.
- `GET /api/v1/casino/metrics` exige o token administrativo separado. O RicaGames faz a leitura no servidor, sem redirecionamento e sem compartilhar o segredo com o navegador. A página `PlayTable → Cassino` em `/admin/playtable-cassino` atualiza a cada 15 s enquanto visível. Inclui presença, acessos, duração, inatividade, pico, desbloqueios, aceites, origens de moedas, totais por jogo, rodadas, participações, modalidades, posições, resultados, horários UTC e comandos rejeitados. Cada giro conta uma vez por mesa. Cada carteira com fichas conta uma participação. As rejeições contam desde o início do serviço.
- `rust/src/ledger.rs` grava eventos em arquivo com encadeamento HMAC, trava exclusiva, sincronização em disco e substituição atômica da cabeça assinada. Uma falha de integridade bloqueia gravações. Um evento da carteira contém o débito e eventual retorno. O diário da mesa registra o resultado antes da primeira carteira, com a chave de mesa e rodada. A recuperação conclui as carteiras faltantes antes de aceitar novos comandos. Não há migration ou escrita no banco do RicaGames.

## Limites de publicação

O serviço atende um processo escritor por diretório. A recuperação lê o diário completo. Para operação em escala é preciso dimensionar retenção, cópias de segurança, memória, disponibilidade e credenciais. A assinatura identifica uma instalação provisionada, mas quem controla o aparelho e extrai a chave pode forjar fatos dos clássicos. A proteção local também não impede restaurar uma cópia completa do diretório. A distribuição pública exige uma decisão sobre validação de partidas em servidor ou atestação de dispositivo, autenticação dos provedores de identidade e tratamento de dados.

A categoria depende de `OS.is_debug_build()` e do descritor de depuração gerado. A publicação permanece desabilitada. O aceite do aviso não verifica idade. Antes de habilitar distribuição, revisar a classificação em cada território, os controles etários, a política de privacidade e os metadados das lojas com os responsáveis jurídicos e de publicação. Consultar as [classificações da Apple](https://developer.apple.com/help/app-store-connect/reference/app-information/age-ratings-values-and-definitions/), a [política de famílias do Google Play](https://support.google.com/googleplay/android-developer/answer/9893335?hl=en), as [orientações do MJSP sobre jogos e aplicativos](https://www.gov.br/mj/pt-br/assuntos/seus-direitos/classificacao-1/paginas-classificacao-indicativa/jogos-e-apps) e o [art. 9º da Lei 15.211/2025](https://www.planalto.gov.br/ccivil_03/_ato2023-2026/2025/lei/l15211.htm). Este guia não declara conformidade jurídica.
