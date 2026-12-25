# Salas online (v2)

De 2 a 8 aparelhos na mesma mesa, no Wi-Fi ou pela internet. O contrato é um só, com duas implementações:

| | Onde roda | Código |
|---|---|---|
| Rede local | no aparelho de quem abriu a sala | `core/net/LanHub.gd` |
| Internet | servidor em Rust, só em memória, sem banco | `rust/rooms` |

`core/net/RoomLink.gd` é o cliente das duas. `core/net/NetworkManager.gd` é a porta que os jogos e a tela de sala usam. `tests/gdscript/unit/test_rooms.gd` passa as mesmas situações pelas duas implementações.

A sala ordena e entrega mensagens. As regras rodam nos aparelhos, que calculam a mesma partida a partir da mesma semente e das mesmas jogadas na mesma ordem. O servidor não conhece os jogos: jogo novo não pede servidor novo.

O que isso não protege: um aplicativo modificado pode ler as mãos dos outros, porque elas são calculadas em todos os aparelhos. Por isso nenhuma partida em rede aposta moedas. As mesas do cassino continuam no servidor próprio, que sorteia e liquida (`cassino.md`).

## Endereços

| Chamada | Para quê |
|---|---|
| `GET /api/v2/rooms?v=3` | salas públicas com vaga de todos os jogos, as mais novas primeiro, até 200; `&game=<id>` traz só as de um. Sem `v`, as da versão 2. `{"rooms":[{"code","game","host","players","cap"}]}` |
| `GET /api/v2/rooms/play` (WebSocket) | abrir, encontrar, jogar e voltar |
| `GET /health` | contagens, só para a máquina do servidor |

O servidor atende a versão atual e a anterior (`PROTOCOL` e `OLDEST_PROTOCOL` em `wire.rs`). Cada sala só recebe aparelhos da mesma versão, na entrada, na partida rápida e na lista. Assim uma atualização das lojas não tira ninguém do ar.

## Conversa

A primeira mensagem é texto, em até 10 s:

```json
{"op":"create","v":3,"game":"ludo","name":"Ana","seats":4,"min":2,"public":false}
{"op":"quick","v":3,"game":"ludo","name":"Ana","seats":4,"min":2}
{"op":"join","v":3,"code":"K7PQM","name":"Bia"}
{"op":"resume","v":3,"code":"K7PQM","token":"…","seen":41}
```

A sala responde com a visão de quem entrou e a repete a cada mudança antes do começo:

```json
{"op":"room","code":"K7PQM","game":"ludo","cap":4,"min":2,"public":false,"started":false,"seed":0,
 "seat":2,"token":"…","got":0,"host":1,"wait":null,"players":[{"name":"Ana","on":true,"gone":false}]}
```

* A partida começa quando a mesa enche ou quando o anfitrião manda `{"op":"start"}` com o mínimo presente. `started` vira `true` e `seed` traz o sorteio, igual para todos.
* Na partida rápida a mesa espera 20 s por mais gente depois do mínimo e começa sozinha. `wait` traz os segundos que faltam.
* `{"op":"seat","seat":3,"on":false}` avisa que alguém caiu ou voltou.
* `{"op":"leave"}` devolve o lugar na hora.

Depois do começo as jogadas são quadros binários:

```
sobe:  [para: u8] [n: u32 LE]   [carga]   0 = todos os outros, 255 = todos e eu
desce: [de:   u8] [seq: u32 LE] [carga]   0 = a própria sala, carga em JSON
```

A saída de alguém vem da sala dentro dessa mesma ordem, `{"op":"left","seat":2,"host":1}`: a máquina assume a cadeira no mesmo ponto da partida em todos os aparelhos.

## Quedas

O lugar fica guardado por 90 s na partida. Antes do começo são 5 min em sala por código, porque quem abriu sai do aplicativo para mandar o código, e 20 s em sala pública. Quem volta diz o último `seq` que recebeu; a sala devolve o que faltou e, em `got`, o último `n` que recebeu dele, para o aparelho reenviar o resto. Nada se perde nem se repete.

O histórico guarda até 2048 mensagens ou 256 KiB. Uma queda que passe disso encerra o lugar com `desync`.

Fechamento com código **1008** é definitivo e traz o motivo: `room_not_found`, `room_full`, `room_started`, `version`, `bad_request`, `rate`, `busy`, `desync`, `idle`, `host_left`. Qualquer outro fechamento é queda, e se volta com `resume`.

## Limites

Quadro de até 16 KiB. Por conexão, 30 mensagens por segundo com folga de 120. Por endereço, 256 conexões e 240 entradas por minuto. Sala sem começar vive 20 min; partida sem nenhuma jogada, 45 min.

## Pôr um jogo em rede

1. No catálogo, `.networked(mínimo, máximo, máquina)`. O terceiro valor diz se a máquina assume a cadeira de quem sai; sem isso a saída encerra a partida.
2. Em `_start_new_game()`, leia `net_active()`. Quem abriu a sala é o lugar 1. A cena já nasce em rede, e a revanche chama este método de novo em todos os aparelhos.
3. A jogada daqui sai por `net_send({...})` e a de fora entra por `_on_net_move(payload)`. As duas terminam no **mesmo** método que mexe na mesa. Confira a jogada recebida como se fosse de um desconhecido: de quem é a vez, se é legal, tipos e limites.
4. Sorteio nunca usa `randi()` nem `Array.shuffle()`. Use `MatchSync` (`sync.rng`, `sync.shuffle()`), que tem a mesma semente em todos. Dado rolado por uma pessoa pode viajar no `payload`.
5. Mais de duas cadeiras: `SeatTable` diz quem produz a jogada de cada uma e `MatchSync` confere quem mandou. A máquina é calculada só no anfitrião. Em `_on_net_player_left(seat)`, chame `table.seat_left(seat - 1)` e, se a vez era dessa cadeira, faça a máquina jogar.
6. Se a jogada anima antes de a mesa aceitar a próxima, sobrescreva `net_busy()` para devolver `true` nesse tempo. As jogadas que chegarem esperam na fila.
7. Várias pessoas agindo ao mesmo tempo: `NetworkManager.send_ordered()`, e só aplique quando a ação voltar.
8. Diga em `net_waiting_me()` quando a mesa espera a pessoa daqui: quem passa 3 minutos parado sai. Em mesa de duas pessoas use `net_side()`, que alterna quem abre, e não o lugar.
9. Em rede não há desfazer, dica, troca de modo nem ajuste de dificuldade no meio da partida. O resultado usa `{"mode": "online"}`.
10. Escreva `tests/net/<jogo>.gd` e rode `python3 tests/run_rooms_network.py <jogo>`, também com `--cut 2` e, se a máquina assume cadeiras, `--people 3 --quit 2`.

O exemplo de duas pessoas é `games/damas/CheckersGame.gd`.

## Servidor

```sh
cargo test --manifest-path rust/rooms/Cargo.toml --locked
cargo run --manifest-path rust/rooms/Cargo.toml
```

| Variável | Padrão | |
|---|---|---|
| `ROOMS_HOST`, `ROOMS_PORT` | `127.0.0.1`, `8092` | |
| `ROOMS_WORKERS` | `1` | mais de uma thread só em máquina com CPU sobrando |
| `ROOMS_TRUST_PROXY` | `0` | `1` atrás do Nginx, que preenche `X-Real-IP` |
| `ROOMS_MAX_ROOMS`, `ROOMS_MAX_LINKS` | `10000`, `20000` | |
| `ROOMS_LINKS_PER_IP`, `ROOMS_HELLOS_PER_MINUTE` | `256`, `240` | |

Reiniciar o serviço encerra as partidas em andamento, porque elas só existem em memória. A publicação está em `deploy/rooms/README.md`.

### Medida

Em 2026-12-22, num Mac em loopback, compilação de produção com uma thread: 2.000 aparelhos em 500 mesas de 4, 1.000 jogadas por segundo. O processo usou 24 MB e perto de 6% de um núcleo, e entregou as 15.000 jogadas. Do envio à chegada no último aparelho: mediana 0,7 ms, P95 72 ms. A máquina estava disputada por outros processos, o que pesa na cauda. Refaça no Linux de produção antes de dimensionar: `examples/load.rs`.
