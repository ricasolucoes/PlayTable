extends RefCounted

## A mesa de 2 a 4 cadeiras sem a cena: mãos, monte, descarte, sentido e vez.
##
## É a partida em rede. Todos os aparelhos guardam a mesa inteira e chegam à
## mesma com o mesmo gerador e os mesmos lances na mesma ordem; por isso nenhum
## sorteio daqui usa `shuffle()` da coleção, que tira do gerador global.
##
## Um lance é `play()` ou `draw()`. Curinga e cor escolhida entram juntos: enquanto
## a pessoa pensa na cor a mesa ainda não mudou para ninguém.

const CARDS_EACH := 7
const COLORS: Array[int] = [
	Card.ColorType.RED, Card.ColorType.BLUE, Card.ColorType.GREEN, Card.ColorType.YELLOW,
]

var hands: Array[CardHand] = []
var draw_pile: Deck
var discard_pile := CardPile.new()
var active_color: int = Card.ColorType.RED
var turn: int = 0
var direction: int = 1

## A cadeira que ficou sem cartas, ou -1.
var winner: int = -1
## Ninguém tem o que jogar nem o que comprar.
var stuck: bool = false

var _rng: RandomNumberGenerator


func _init(seats: int, rng: RandomNumberGenerator) -> void:
	_rng = rng
	draw_pile = Deck.create_uno_deck()
	_shuffle()
	for i in seats:
		hands.append(CardHand.new())
	for i in CARDS_EACH:
		for hand in hands:
			hand.add(draw_pile.draw())
	# A mesa abre com uma cor definida, nunca com curinga.
	var first := draw_pile.draw()
	while first.color_type == Card.ColorType.WILD:
		draw_pile.push_front(first)
		_shuffle()
		first = draw_pile.draw()
	discard_pile.push(first)
	active_color = first.color_type


## A cadeira que joga `steps` vezes depois da atual, no sentido da mesa. Com
## duas cadeiras, pular uma volta à mesma.
func after(steps: int = 1) -> int:
	return posmod(turn + direction * steps, hands.size())


## `color` só importa no curinga.
func can_play(seat: int, idx: int, color: int) -> bool:
	if over() or seat != turn:
		return false
	var card := hands[seat].get_card(idx)
	if not UnoRules.can_play_card(card, discard_pile.peek(), active_color):
		return false
	return card.color_type != Card.ColorType.WILD or color in COLORS


## Baixa a carta e passa a vez. Devolve o que a mesa mostra: `{"card", "victim",
## "drew"}`, com a cadeira que comprou ou perdeu a vez (-1 se nenhuma) e quantas
## cartas entraram na mão dela.
func play(seat: int, idx: int, color: int) -> Dictionary:
	var card := hands[seat].remove_at(idx)
	discard_pile.push(card)
	active_color = color if card.color_type == Card.ColorType.WILD else int(card.color_type)
	var out := {"card": card, "victim": -1, "drew": 0}
	if hands[seat].is_empty():
		winner = seat
		return out
	var steps := 1
	match card.special_type:
		Card.SpecialType.SKIP:
			steps = 2
		Card.SpecialType.REVERSE:
			direction = -direction
			# Com duas cadeiras não há sentido a trocar: vale por pular.
			if hands.size() == 2:
				steps = 2
		Card.SpecialType.DRAW_TWO, Card.SpecialType.WILD_DRAW_FOUR:
			steps = 2
			out["drew"] = _give(after(), 2 if card.special_type == Card.SpecialType.DRAW_TWO else 4)
	if steps == 2:
		out["victim"] = after()
	turn = after(steps)
	return out


## Compra uma carta e passa a vez, tenha servido ou não. Devolve quantas vieram:
## zero quando monte e descarte acabaram.
func draw(seat: int) -> int:
	var got := _give(seat, 1)
	if got == 0 and not hands.any(_has_play):
		stuck = true
		return 0
	turn = after()
	return got


func over() -> bool:
	return winner >= 0 or stuck


func _has_play(hand: CardHand) -> bool:
	return not UnoRules.get_playable_cards(hand.cards, active_color, discard_pile.peek()).is_empty()


func _give(seat: int, amount: int) -> int:
	var got := 0
	for i in amount:
		if draw_pile.is_empty():
			_recycle()
		var card := draw_pile.draw()
		if card == null:
			break
		hands[seat].add(card)
		got += 1
	return got


## O descarte volta ao monte, menos a carta de cima.
func _recycle() -> void:
	var top := discard_pile.pop()
	for card in discard_pile.cards:
		draw_pile.add_card(card)
	discard_pile.clear()
	discard_pile.push(top)
	_shuffle()


func _shuffle() -> void:
	MatchSync.shuffle_with(draw_pile.cards, _rng)
