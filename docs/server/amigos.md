# Amigos

Recurso opcional, **desligado por padrão** (`features.friends` em `core/configs/liveops_config.json`). Para testar: `PLAYTABLE_FRIENDS=1`.

| Parte | Onde | Guarda |
|---|---|---|
| Conta, pedidos, bloqueios | RicaGames, `FriendController` | tabelas `players`, `friendships`, `player_blocks` |
| Online e convites | `rust/rooms/src/friends.rs` | só memória, 50 s e 2 min |
| Aplicativo | `core/services/FriendsService.gd`, `core/telas/FriendsPanel.gd` | o segredo da conta, no aparelho |

A conta nasce quando a pessoa toca em ativar. O nome é sorteado no servidor e a amizade começa por código: não há texto livre nem busca por nome. O apelido do perfil não sai do aparelho.

## Chamadas

`Authorization: Bearer <segredo>` em todas, menos na primeira. Toda mudança devolve a situação inteira.

| Chamada | Para quê |
|---|---|
| `POST /api/v1/players` | cria a conta e devolve o segredo uma única vez |
| `GET`, `PATCH`, `DELETE /api/v1/players/me` | ler, trocar avatar ou nome, apagar |
| `POST /api/v1/friends` `{"code"}` | pedir; se a outra pessoa já pediu, vira amizade |
| `POST /api/v1/friends/{id}/accept`, `DELETE /api/v1/friends/{id}` | aceitar; recusar, cancelar ou desfazer |
| `PUT`, `DELETE /api/v1/blocks/{id}` | bloquear e desbloquear |
| `POST /api/v2/friends` | presença, a cada 15 s, e convite para uma sala |

A última vai para o servidor de salas com o `ticket` da situação: a lista de amigos assinada com HMAC-SHA256, válida por 15 min. Só aparece online, e só convida, quem está na lista dos dois lados.

## Para publicar

1. Aplicar a migration do RicaGames no banco de produção.
2. Pôr o mesmo `FRIENDS_SECRET` (32 bytes aleatórios) no `.env` do RicaGames e em `/etc/playtable-rooms.env`.
3. Publicar o `playtable-rooms` novo e o `location` do Nginx. Reiniciar encerra as partidas em andamento. O `PROTOCOL` das salas não mudou.
4. Conferir se o Laravel enxerga o endereço real do jogador atrás do proxy: criar conta tem limite de 30 por hora por endereço.
5. Atualizar a política de privacidade, a ficha da App Store e o questionário do Google Play: passa a existir conta e interação entre pessoas, inclusive para o público infantil.
6. Ligar `features.friends` e gerar os pacotes.
