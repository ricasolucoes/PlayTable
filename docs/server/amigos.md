# Amigos

Recurso opcional, ligado por `features.friends` em `core/configs/liveops_config.json` desde a 0.12.0. `PLAYTABLE_FRIENDS=0` ou `1` força o estado em teste.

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

## Publicação

Servidores no ar desde 2026-12-22: migration aplicada, `playtable-rooms` novo e as regras do Nginx de `deploy/rooms/`. O `FRIENDS_SECRET` está no `.env` do RicaGames e em `/etc/playtable-rooms.env`; os dois precisam ser iguais. O `.env` pertence ao grupo `www-data`: `sed -i` troca o grupo e derruba o site.

O Nginx passa o endereço real em `/api/v1/players`, `/friends` e `/blocks`, porque criar conta tem limite de 30 por hora por endereço.

Antes de promover para produção, conferir à mão, porque nenhum script preenche:

1. Play Console: Segurança dos dados (conta, IDs, interações no app, exclusão), classificação etária e público-alvo.
2. App Store Connect: privacidade do app e classificação etária.
3. A política em `https://ricasolucoes.com.br/privacidade/`, igual a `PRIVACY_POLICY.md`.

Para desligar no servidor, esvazie o segredo nos dois lugares e reinicie as salas sem partidas em andamento: a presença responde 503, e a lista de amigos continua.
