class_name MatchSync
extends RefCounted

## Cola entre um jogo de N assentos e o `NetworkManager`.
##
## O sorteio não viaja: a sala entrega a mesma semente a todos no começo de
## cada rodada (`NetworkManager.round_seed`), e cada aparelho embaralha com o
## MESMO `RandomNumberGenerator` (`shuffle()` daqui, nunca o `Array.shuffle()`
## da engine). Todos chegam à mesma distribuição sem ninguém mandar baralho.
##
## O que viaja é a jogada, `{"t": "act", "seat": i, "a": {...}}`; `a` é do jogo.
## A máquina não é determinista, então as jogadas dela também viajam, calculadas
## só no aparelho do anfitrião (`SeatTable.ai_runs_here`).
##
## Uso, no `_start_new_game()` do jogo:
##
##     table = SeatTable.for_game(self, 4)
##     sync = MatchSync.new(self, table)
##     sync.start()
##     _deal()
##
## em `_on_net_move(payload)`:
##
##     var act := sync.accept(payload)
##     if not act.is_empty():
##         _apply(act["seat"], act["a"])
##
## e em `_on_net_player_left(seat)`:
##
##     table.seat_left(seat - 1)
##     ...e, se a vez era dessa cadeira, a máquina joga.
##
## Fora da rede tudo isto é inerte: `start()` sorteia aqui mesmo e `send()` não
## manda nada.

var game: BaseGame
var table: SeatTable
var seed: int = 0
var rng := RandomNumberGenerator.new()

var _stopped: bool = false


func _init(p_game: BaseGame, p_table: SeatTable) -> void:
	game = p_game
	table = p_table


## Abre a rodada com o sorteio dela.
func start() -> void:
	_stopped = false
	seed = NetworkManager.round_seed if game.net_active() else maxi(1, randi())
	rng = RandomNumberGenerator.new()
	rng.seed = seed


## Encerra o sincronizador: nada mais entra nem sai.
func stop() -> void:
	_stopped = true


## Manda a jogada da cadeira `seat`. Só sai se a cadeira é produzida aqui: a
## pessoa daqui ou a máquina que este aparelho calcula.
func send(seat: int, action: Dictionary) -> void:
	if _stopped or not table.online() or not table.acts_here(seat):
		return
	game.net_send({"t": "act", "seat": seat, "a": action})


## Interpreta o que chegou de outro aparelho. Devolve `{"seat", "a"}` ou `{}`
## para o que não vale: jogada de uma cadeira daqui, ou de alguém jogando pela
## cadeira de outra pessoa.
func accept(payload: Dictionary) -> Dictionary:
	if _stopped or payload.get("t") != "act":
		return {}
	if not payload.get("seat") is int:
		return {}
	var seat: int = payload["seat"]
	var action: Variant = payload.get("a")
	if seat < 0 or seat >= table.count or not action is Dictionary \
			or not table.may_act(NetworkManager.move_sender, seat):
		return {}
	return {"seat": seat, "a": action}


## Embaralha `arr` com o gerador da rodada -- o mesmo em todos os aparelhos.
func shuffle(arr: Array) -> void:
	shuffle_with(arr, rng)


## Embaralha uma coleção de cartas (`Deck`, `CardHand`, `CardPile`).
func shuffle_cards(collection: CardCollection) -> void:
	shuffle_with(collection.cards, rng)


## Fisher-Yates com um gerador dado. `Array.shuffle()` usa o gerador global e
## por isso não serve: dois aparelhos com a mesma semente sairiam diferentes.
static func shuffle_with(arr: Array, generator: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := generator.randi_range(0, i)
		var tmp: Variant = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
