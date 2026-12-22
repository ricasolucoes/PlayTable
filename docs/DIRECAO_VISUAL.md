# Direção visual das mesas

A referência é o Texas Hold'em (`games/poker/`). Todo jogo parece uma mesa do mesmo clube: salão ao fundo, tampo iluminado, peças com peso e adversários presentes.

## Peças prontas

| Para | Use |
|---|---|
| Salão e tampo atrás do jogo | `BaseGame.use_room(cor)`. Jogo 3D já recebe o do tema em `fit_table()` (`GameTheme3D.room_felt` ou `room_wood`) |
| Quanto do salão aparece | `room.room_share` (0,12 a 0,30) |
| Adversário com retrato e gestos | `TableSeat`: `persona`, `title`, `caption`, `active`, `winner`, `dimmed`, `play(kind)`, `react(resultado)` |
| Placa de texto e botão | `TableStyle.plate()` e `TableStyle.style_button(botao, principal)` |
| Cores | `TableStyle.GOLD`, `CREAM`, `AMBER`, `GREEN`, `RED`, `MUTED`, `CHIPS` |
| Cartas 2D | `CardArt2D.draw_table_face()` e `draw_back()` |
| Ficha | `RouletteTable.draw_chip()` |
| Movimento reduzido | `Quality3D.reduced_motion()` e `Quality3D.duration()` |

## Regras

1. O jogo ocupa a tela. Sobra acima do tabuleiro vira salão, nunca fundo vazio.
2. O tabuleiro apoia no tampo: sombra de contato, sem flutuar.
3. Um botão principal âmbar por momento. Os outros são escuros com filete de latão.
4. Uma placa de estado, com uma frase. Dificuldade e contadores não competem com ela.
5. Sem emoji como ícone, gradiente decorativo, brilho, cartão dentro de cartão ou texto promocional.
6. Animação mostra o que mudou: de onde a peça saiu, onde caiu e de quem é a vez. Entre 0,15 e 0,5 s, interrompível, e respeita o movimento reduzido.
7. Adversário reage: olha na vez dele, comemora, lamenta.
8. Nome do jogo inteiro na barra. Texto com no mínimo 26 px em 720 de largura e toque com no mínimo 88 px.

## Conferência

```bash
tools/shots.sh <pasta> 720x1280 60 damas=res://games/damas/CheckersGame.tscn
tools/shots.sh <pasta> 1280x720 60 "damas=res://games/damas/CheckersGame.tscn@metodo|arg,wait|40"
tools/test_only.sh test_checkers
tools/cover.sh damas
```

As três ferramentas usam a mesma fila: até três Godots rodam por vez. A capa do jogo sai de `tools/covers/<id>.gd`.

## Telas fora da partida

Início, catálogo, perfil, salas e cassino usam `core/telas/HubUI.gd`. O fundo é escuro e liso para a capa dos jogos ser a cor da tela.

| Para | Use |
|---|---|
| Moldura com navegação e área que rola | `HubPage.gd`: `top`, `body`, `wide`, `layout_changed` |
| Página do jogo, filtro, escolha | `HubSheet.gd`: `content`, `footer`, `open(tela)`; o Voltar chama `dismiss(tela)` |
| Cartão de jogo | `GameCard.build_for(jogo, linha, ação)`, com a capa em segundo plano |
| Botão | `HubUI.button(texto, ação, Look.PRIMARY)`; ícone em `icon_button()` |
| Abas e opções | `HubUI.choices()`, dentro de `HubUI.strip()` quando o texto pode não caber |
| Avatar com moldura | `AvatarBadge.of_player(lado)` |

1. O âmbar marca a ação principal e o que está ativo. Um botão principal por vez.
2. Superfície não tem contorno. Contorno é foco de teclado ou item em uso.
3. A partir de 1200 de largura lógica (`HubUI.WIDE`) a navegação vai para a lateral e a tela ganha colunas.
4. Só aparece dado que existe. Sem servidor ou sem partidas, a tela diz isso.
5. Confira em português, inglês e espanhol: `tools/test_only.sh test_hub`.
