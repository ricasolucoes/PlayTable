extends RefCounted

## A mesa de 21 com várias pessoas: uma mão por cadeira, todas contra a mesma
## banca, pedindo carta uma de cada vez na ordem das cadeiras.
##
## Não conhece a cena nem a rede. Com o mesmo baralho e as mesmas jogadas,
## todos os aparelhos chegam à mesma mesa.

var deck: Deck
var hands: Array[CardHand] = []
var dealer := CardHand.new()

## A cadeira que decide agora, ou -1 quando só falta a banca.
var turn := 0

var _stopped: Array[bool] = []


## Um baralho basta: seis mãos que param no estouro somam no máximo 180 dos 340
## pontos que ele tem.
func _init(people: int, p_deck: Deck) -> void:
	deck = p_deck
	for i in people:
		hands.append(CardHand.new())
		_stopped.append(false)
	for lap in 2:
		for hand in hands:
			hand.add(deck.draw())
		dealer.add(deck.draw())
	_settle_turn()


func score(seat: int) -> int:
	return BlackjackRules.calculate_hand_value(hands[seat].get_all())


## Dá uma carta à cadeira da vez. Nulo se a vez não é dela.
func hit(seat: int) -> Card:
	if turn < 0 or seat != turn:
		return null
	var card := deck.draw()
	hands[seat].add(card)
	_settle_turn()
	return card


func stand(seat: int) -> bool:
	if turn < 0 or seat != turn:
		return false
	_stopped[seat] = true
	_settle_turn()
	return true


## A vez anda até quem ainda tem o que decidir. Com 21 não há o que pedir, e o
## natural da banca encerra a rodada antes da primeira carta.
func _settle_turn() -> void:
	if BlackjackRules.is_blackjack(dealer.get_all()):
		turn = -1
		return
	while turn < hands.size() and (_stopped[turn] or score(turn) >= 21):
		turn += 1
	if turn == hands.size():
		turn = -1


## A banca só compra se alguém ainda depende do total dela: quem estourou já
## perdeu, e quem tem natural já ganhou.
func dealer_draws() -> bool:
	if turn >= 0 or not BlackjackRules.should_dealer_hit(dealer.get_all()):
		return false
	for hand in hands:
		var cards := hand.get_all()
		if not BlackjackRules.is_busted(cards) and not BlackjackRules.is_blackjack(cards):
			return true
	return false


func dealer_hit() -> Card:
	if not dealer_draws():
		return null
	var card := deck.draw()
	dealer.add(card)
	return card


## O resultado da cadeira contra a banca, no formato de `BlackjackRules`.
func result(seat: int) -> Dictionary:
	return BlackjackRules.evaluate_match(hands[seat].get_all(), dealer.get_all())


## A situação da cadeira como chave de tradução, ou vazia para quem espera a
## vez. `final` troca "parou" pelo resultado, e só vale com a banca aberta.
func state_key(seat: int, final: bool) -> String:
	if BlackjackRules.is_busted(hands[seat].get_all()):
		return "BLACKJACK_SEAT_BUST"
	if final:
		return {"player": "BLACKJACK_SEAT_WIN", "dealer": "BLACKJACK_SEAT_LOSE",
			"draw": "BLACKJACK_SEAT_PUSH"}[result(seat)["winner"]]
	if BlackjackRules.is_blackjack(hands[seat].get_all()):
		return "BLACKJACK_SEAT_NATURAL"
	if seat == turn:
		return "BLACKJACK_SEAT_PLAYING"
	return "BLACKJACK_SEAT_STAND" if _stopped[seat] or score(seat) == 21 else ""
