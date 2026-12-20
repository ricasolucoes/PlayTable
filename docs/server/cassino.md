# Cassino do PlayTable

O módulo roda em builds internas de depuração com a extensão nativa. Os clássicos continuam disponíveis sem internet e sem a extensão. As moedas PlayTable não têm valor monetário. Não há loja, empréstimo, resgate, troca, transferência nem pagamento.

## Teste rápido

Use o Godot da versão em `.godot-version`, Rust estável recente, Cargo e Python 3. O teste de rede cria seis instalações temporárias por jogo, usa a interface de loopback e encerra os processos ao terminar. Cada instância termina três partidas de Jogo da Velha e aceita o aviso. Na Roleta, todas colocam 10 PT na casa 00. Em Dragão x Tigre, cada cliente coloca 1 PT em um dos três resultados. As seis instalações devem ver a mesma rodada e o mesmo número ou par de cartas, com um débito por carteira. Para também renderizar a página do Gestão contra o servidor de Roleta, use o caminho do checkout do RicaGames com as dependências Composer instaladas.

```sh
scripts/build_casino.sh
cargo test --manifest-path rust/Cargo.toml --locked --features server
tests/run_gut.sh
python3 tests/run_casino_rounds.py
PLAYTABLE_GESTAO_DIR="$PWD/../RicaGames" python3 tests/run_casino_network.py
```

O teste da página usa autenticação em memória e desativa o acesso ao banco. O teste de rede também roda sem `PLAYTABLE_GESTAO_DIR`. Os testes automatizados fazem parte de `.github/workflows/ci.yml` no PlayTable. No RicaGames, rode `vendor/bin/phpunit tests/Feature/PlayTableCasinoTest.php`. Para compilar as bibliotecas móveis, configure o NDK e o cargo-ndk, os alvos Rust armv7 e arm64 Android e aarch64-apple-ios e execute `scripts/build_casino.sh android ios` no macOS com Xcode.

## Lobby, apostas e probabilidades

Depois de ganhar 10 moedas nos clássicos e aceitar o aviso, abra **Cassino**. Os seis jogos aceitam apostas inteiras a partir de 1 PT. O saldo leva às movimentações e **Histórico** mostra as participações. Desfazer, limpar ou repetir uma seleção de cartas não altera o saldo. Nas duas mesas com relógio, as fichas que permanecem na mesa no fechamento entram automaticamente na rodada.

Em **?**, a aba de chances separa lucro, perda e saldo inalterado pelo resultado líquido. Uma devolução parcial conta como perda. As distribuições vêm do [motor](../../rust/src/engines/odds.rs). Na roleta e nas cartas, quando há várias posições, a primeira seção considera a seleção completa no momento de abrir a ajuda. No Keno, o bilhete com a quantidade de números marcados aparece primeiro. A aba **Como jogar** traz regras e versões. A ajuda não pausa a mesa.

| Jogo | Seleção e resultado | Retorno total |
| --- | --- | --- |
| Keno | Marque de 1 a 10 dezenas ou escolha uma quantidade para a seleção aleatória. Confira 20 números distintos entre 1 e 80. | A [tabela do motor](../../rust/src/engines/keno.rs) inclui a ficha. A [conferência matemática](../keno.md) cobre todas as 65 combinações. |
| Baccarat | Punto Banco. Jogador, Banqueiro e Empate aceitam fichas simultâneas. | 2×, 1,95× e 9×. Empate devolve as fichas dos dois lados. Uma ficha de 1 PT no Banqueiro vencedor retorna 1,95 PT. |
| Caça-níqueis | Três rolos independentes e cinco símbolos uniformes. Só a linha central conta. | Trincas de 7, diamantes, sinos, cerejas e limões retornam 40×, 16×, 12×, 8× e 4×. Apenas os dois primeiros iguais retornam 2×. Os outros resultados pagam zero. Retorno médio de 120/125, ou 96%. |
| Roda da Fortuna | Doze setores equiprováveis. O índice do recibo começa em zero e o número mostrado na tela começa em um. | Cinco setores de 0×, dois de 0,5×, dois de 1×, dois de 2× e um de 4×. Retorno médio de 11/12, cerca de 91,67%. |
| Dragão x Tigre | Uma carta por lado, ás baixo, rei alto e naipes sem desempate. | 2× no lado vencedor ou 9× na posição Empate. No empate, cada lado devolve metade da seleção. Uma ficha de 1 PT no Dragão retorna 0,50 PT. |

Os dois jogos de cartas usam uma sapata nova de oito baralhos por rodada. Cada retirada escolhe uma carta física uniforme dentre as restantes. No Baccarat, o ás vale 1, as cartas de 2 a 9 valem o número e as demais valem zero. Vale o último dígito da soma. Um natural de 8 ou 9 termina a distribuição. O Jogador compra de 0 a 5. Se parar, o Banqueiro compra de 0 a 5. Se o Jogador comprar, o Banqueiro segue a tabela.

| Total do Banqueiro | Valores da terceira carta do Jogador que levam à compra |
| --- | --- |
| 0 a 2 | Todos |
| 3 | Todos exceto 8 |
| 4 | 2 a 7 |
| 5 | 4 a 7 |
| 6 | 6 ou 7 |
| 7 | Nenhum |

## Mesas com relógio

Em **Dragão x Tigre**, o servidor recebe as seleções até o segundo 17. No **No más**, fecha as apostas e grava o par de cartas antes de liquidar a primeira carteira. Todas as pessoas na mesa veem as mesmas cartas, inclusive espectadores. O resultado aparece no segundo 20 e outra rodada começa no segundo 24, sem repetir fichas. Sem servidor configurado, o motor local conduz o mesmo ciclo.

Os comandos de mesa usam `game: "dragon_tiger"` para essa modalidade. A omissão seleciona a Roleta. Cada lista de mesas é filtrada pelo jogo. Antes do fechamento, `room.deal` é nulo. Depois, contém as mãos, os valores e o vencedor em Dragão x Tigre. O servidor recusa novas partidas avulsas de Dragão x Tigre via `play` e preserva a consulta de recibos antigos.

### Roleta Americana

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

As quatro modalidades individuais usam o mesmo comando no adaptador local e no campo `play` da ação HTTP `play`. Exemplo de uma seleção válida quando a revisão corrente é 16 e a carteira tem ao menos 1 PT.

```json
{
  "action": "play",
  "play": {
    "game": "baccarat",
    "request_id": "12cd923039cc658a6199db51194987af",
    "revision": 16,
    "rules_version": 1,
    "paytable_version": 1,
    "bets": { "banker": 1 },
    "picks": []
  }
}
```

O identificador é novo para cada confirmação e permanece o mesmo em uma retransmissão. O perfil vem da instalação autenticada. A confirmação valida revisão, versões, posições, valores inteiros, teto do maior pagamento possível e saldo. O motor sorteia com a fonte aleatória do sistema e amostragem por rejeição. O jogo recebe o recibo depois da gravação atômica do débito, retorno e resultado. O servidor recusa outra rodada enquanto houver fichas pendentes em qualquer mesa. A consulta de uma rodada já confirmada continua permitida.

O saldo disponível para fichas é `balance`. A carteira guarda os centésimos em `fraction` e os libera assim que completam um PT, mesmo entre jogos. Os campos `payout` e `net` representam a variação em moedas inteiras. Para obter o retorno exato da rodada em centésimos, use `100 * payout + fraction_after - fraction_before`. Para o líquido, substitua `payout` por `net`. Os campos fracionários de recibos antigos valem zero.

O recibo contém identificador de perfil pseudônimo, jogo, chave de idempotência, seleção, resultado, valor usado, retorno total, líquido, saldo final, versões, estado e instantes de criação e conclusão em segundos Unix. Os campos históricos da Roleta continuam legíveis. A abertura do diário reconstrói em memória os campos novos dos recibos legados e os índices de idempotência e das últimas oito rodadas por jogo. A consulta global continua paginada em blocos de 20. O campo `simulations` nas métricas traz participações, fichas utilizadas e retornos por modalidade. As posições e os tipos da Roleta permanecem separados.

Em caso de perda da resposta, o cliente em execução retransmite o mesmo pedido. Ao reiniciar, confira o histórico da carteira. Uma partida confirmada não depende de concluir a animação. Se a verificação de integridade falhar, preserve o diretório inteiro e reabra o perfil antes de tentar jogar. O teste `tests/run_casino_rounds.py` interrompe a primeira resposta após a gravação, confere a retransmissão, conclui as quatro modalidades individuais com 1 PT e volta a consultar o primeiro recibo depois de reiniciar o serviço.

### Como cadastrar outro jogo

Implemente o contrato `Engine` e acrescente a entrada em `rust/src/engines/mod.rs`. Informe a configuração, versões e maior retorno possível, valide a seleção e separe sorteio e cálculo. Registre a cena no `GameCatalog.get_casino_games()`, acrescente a capa com o mesmo identificador em `shared/casino/art` e localize o título, a descrição e o resumo do histórico. O lobby usa o catálogo e a configuração nativa para exibir as opções. As cenas de confirmação única usam `shared/casino/CasinoGame.gd` com um tabuleiro próprio. Jogos que dependam de decisões posteriores à distribuição precisarão modelar também essas etapas.

### Mesa, carteira e administração

- `POST /api/v1/casino/sync` usa Bearer por instalação. `state` retorna a carteira e páginas de 20 itens. `notice` confirma a versão. `join`, `watch`, `set` e `leave` administram a mesa. Uma edição contém `table`, `round`, `edit` e o mapa completo `bets`. O servidor recusa alterações tardias e versões ultrapassadas. Reenviar a mesma seleção não soma fichas. Não existe comando de giro, valor de crédito, ajuste livre ou resultado fornecido pelo jogador.
- O diário nativo serve de fila para fatos de partidas autenticados por HMAC e numerados em sequência. O servidor recalcula o crédito e rejeita mensagens sem assinatura válida, fora da ordem ou com campos extras. A chave local é específica da instalação. Uma segunda instalação não deve reutilizar a mesma identidade para gerar partidas.
- `GET /api/v1/casino/metrics` exige o token administrativo separado. O RicaGames faz a leitura no servidor, sem redirecionamento e sem compartilhar o segredo com o navegador. A página `PlayTable → Cassino` em `/admin/playtable-cassino` atualiza a cada 15 s enquanto visível. Inclui presença, acessos, duração, inatividade, pico, desbloqueios, aceites, origens de moedas, totais por jogo, rodadas, participações, modalidades, posições, resultados, horários UTC e comandos rejeitados. Cada giro conta uma vez por mesa. Cada carteira com fichas conta uma participação. As rejeições contam desde o início do serviço.
- `rust/src/ledger.rs` grava eventos em arquivo com encadeamento HMAC, trava exclusiva, sincronização em disco e substituição atômica da cabeça assinada. Uma falha de integridade bloqueia gravações. Um evento da carteira contém o débito e eventual retorno. O diário da mesa registra o resultado antes da primeira carteira, com a chave de mesa e rodada. A recuperação conclui as carteiras faltantes antes de aceitar novos comandos. Não há migration ou escrita no banco do RicaGames.

## Limites de publicação

No Brasil, a categoria D.7.2 do [Guia de Segurança por Design do MJSP](https://www.gov.br/mj/pt-br/assuntos/sua-protecao/sedigi/publicacoes/guia-de-seguranca-por-design.pdf/%40%40download/file#page=42) associa a simulação de jogos de azar a uma tendência de classificação de 18 anos. Isso abrange cassinos virtuais com moedas fictícias. A [Apple](https://developer.apple.com/help/app-store-connect/reference/app-information/age-ratings-values-and-definitions/) associa simulação frequente a 18+ na tabela global atual, com variações por território e versão do sistema. A [política Families do Google Play](https://support.google.com/googleplay/android-developer/answer/9893335?hl=en) considera a simulação inadequada para crianças. Essas referências orientam a avaliação do pacote final. A classificação oficial e os controles efetivos de idade continuam pendentes.

O serviço atende um processo escritor por diretório. A recuperação lê o diário completo. Para operação em escala é preciso dimensionar retenção, cópias de segurança, memória, disponibilidade e credenciais. A assinatura identifica uma instalação provisionada, mas quem controla o aparelho e extrai a chave pode forjar fatos dos clássicos. A proteção local também não impede restaurar uma cópia completa do diretório. A distribuição pública exige uma decisão sobre validação de partidas em servidor ou atestação de dispositivo, autenticação dos provedores de identidade e tratamento de dados.

A categoria depende da extensão nativa. Os workflows rodam o GUT com a biblioteca do runner e compilam os binários de distribuição antes da exportação. Valide o pacote final em aparelhos físicos.

O aceite do aviso não verifica idade. Antes de habilitar distribuição, revisar a classificação em cada território, os controles etários, a política de privacidade e os metadados das lojas com os responsáveis jurídicos e de publicação. Consultar as [classificações da Apple](https://developer.apple.com/help/app-store-connect/reference/app-information/age-ratings-values-and-definitions/), os [requisitos de classificação](https://support.google.com/googleplay/android-developer/answer/9859655) e a [política de famílias](https://support.google.com/googleplay/android-developer/answer/9893335?hl=en) do Google Play, as [orientações do MJSP sobre jogos e aplicativos](https://www.gov.br/mj/pt-br/assuntos/seus-direitos/classificacao-1/paginas-classificacao-indicativa/jogos-e-apps) e o [art. 9º da Lei 15.211/2025](https://www.planalto.gov.br/ccivil_03/_ato2023-2026/2025/lei/l15211.htm).

Para a 0.11.0, execute os fluxos manualmente no mesmo commit verificado. No Android, selecione `artifact`, valide o AAB assinado e envie o pacote pelo Play Console. No iOS, selecione `testflight` e deixe `submit_for_review` desmarcado. As tags `v*` e `ios-v*` disparam publicações automáticas. O [roteiro de App Review](../app-store-connect/physical-device-qa.md) se aplica a um envio posterior para a App Store.
