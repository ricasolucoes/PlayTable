# Jogos sociais do cassino

As doze entradas usam o desbloqueio e o aviso do módulo. O placar vale apenas para a partida. Nenhuma dessas modalidades chama a API de consumo de PT ou envia um resultado clássico para crédito.

## Dados do Blefe

O treino local usa a mesma regra em Rust da mesa online, com dois oponentes automáticos. Para jogar online, a instalação usa a sessão existente de `CasinoConnection`. O cliente precisa da versão do `casino-server` com suporte a `bluff`. Atualize o serviço antes de distribuir o cliente. O treino continua disponível sem o serviço.

A mesa é mantida em memória. Reiniciar o serviço encerra essas partidas. Não há alteração do formato do diário ou do saldo. A primeira mesa em espera recebe as próximas instalações. Com duas a cinco pessoas, qualquer participante pode começar. A sexta vaga inicia a partida automaticamente.

O servidor processa `POST /api/v1/casino/sync` com a mesma autenticação e o mesmo controle de acesso das outras mesas. Para entrar, envie o seguinte corpo.

```json
{"action":"bluff","bluff":{"action":"join","id":0,"version":0}}
```

O objeto `bluff` da resposta contém o número da mesa em `id`, a versão, o assento em `me`, o total de pessoas e os assentos assumidos por robôs. Depois da primeira rolagem, inclui a rodada, a vez, o tempo restante em milissegundos e os copos. Cada assento recebe a quantidade de dados de todos e os valores apenas do próprio copo. Ao desafiar, todos recebem os valores dos copos até a próxima rolagem.

As demais mensagens repetem `id` e `version` da última resposta.

| Comando | Efeito |
| --- | --- |
| `watch` | Atualiza o estado e confirma presença. |
| `start` | Inicia a partida com pelo menos duas pessoas. |
| `bid/2/5` | Declara que existem pelo menos dois dados de face cinco. |
| `doubt` | Confere a declaração anterior, inclusive se a quantidade for exata. |
| `leave` | Libera a vaga na espera ou entrega o assento a um robô durante a partida. |

Uma declaração precisa aumentar a quantidade ou, mantendo a quantidade, aumentar a face. Nenhuma face é curinga. Uma ação repetida, fora da vez ou com versão antiga recebe o estado atual sem executar outra jogada. A vez dura 20 segundos. Esgotado o prazo, um robô joga com as informações daquele assento. Após 40 segundos sem presença, o robô assume em definitivo. A conferência dura 5 segundos. O perdedor perde um dado e começa se ainda tiver algum. Vence quem ficar com o último copo ativo.

## Outras modalidades

| Modalidade | Formato |
| --- | --- |
| Onde está o Ás? | Cinco rodadas individuais com velocidade crescente e alternativa de movimento reduzido. |
| Purrinha | Um participante e dois robôs. Os palpites são únicos por rodada. |
| Truco Paulista e Mineiro | Duplas com parceiro e dois adversários automáticos. Manilhas pela vira no Paulista e fixas no Mineiro. |
| Buraco / Canastra | Buraco aberto em duplas com parceiro e dois adversários automáticos, mortos e canastras. |
| Cacheta | Quatro lugares com três robôs, curinga e disputa até três pontos. |
| Pife | Uma mão sem curingas, com três adversários automáticos. |
| Fodinha | Nove mãos, de uma a cinco cartas e de volta a uma. Vence a menor soma de erros. |
| Sete e Meio | Partida contra a banca até três vitórias. |
| Batalha de Dados | Seis rodadas, três escolhas secretas por rodada. As faces repetidas se anulam. |
| Stop / Adedonha | De duas a seis pessoas no mesmo aparelho. São três rodadas de quatro categorias, com 45 segundos por pessoa e revisão em grupo. |

## Verificação em desenvolvimento

```sh
cargo test --locked --manifest-path rust/Cargo.toml --features server
cargo build --locked --manifest-path rust/Cargo.toml --features server --bin casino-server
scripts/build_casino.sh
python3 tests/run_bluff_network.py
tests/run_gut.sh -gconfig= -gtest=res://tests/gdscript/integration/test_bluff.gd,res://tests/gdscript/integration/test_social_cards.gd,res://tests/gdscript/integration/test_party_games.gd,res://tests/gdscript/integration/test_casino_games.gd -gexit
```

O teste de rede usa uma porta local livre e seis perfis temporários. Compara os dados privados com a revelação, confere o perdedor e a rodada seguinte e valida o saldo individual e agregado. Para uma conferência móvel, use instalações de QA distintas, conectadas à mesma instância de teste. Confirme a contagem privada dos dois lados, desafie a declaração do outro aparelho e compare a revelação e os saldos nas duas telas.
