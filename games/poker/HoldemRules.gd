extends RefCounted

## Texas Hold'em sem limite. Fichas locais da mesa, sem vínculo com a carteira.
const Rank := preload("res://games/poker/HoldemRank.gd")
const START := 100
const BB := 2
const COUNT := 5
const STREETS := ["HE_PREFLOP", "Flop", "Turn", "River"]


class Seat:
	var stack := START
	var hand: Array[Card] = []
	var folded := false
	var paid := 0
	var bet := 0
	var acted_at := -1
	var action := ""
	var score := -1
	var prize := 0

	func reset() -> void:
		hand.clear()
		folded = stack == 0
		paid = 0
		bet = 0
		acted_at = -1
		action = ""
		score = -1
		prize = 0

	func pay(amount: int) -> void:
		var taken := mini(stack, amount)
		bet += taken
		paid += taken
		stack -= taken


var seats: Array[Seat] = []
var board: Array[Card] = []
var order: Array[int] = []
var deck: Deck
var button := 1
var small := -1
var big := -1
var actor := -1
var street := 0
var price := 0
var last_raise := BB
var number := 0
## Mãos até o fim da partida. Zero joga até alguém quebrar a mesa ou a cadeira 0
## ficar sem fichas, como na mesa contra a máquina.
var limit := 0
var finished := true
var showdown := false
var winners: Array[int] = []


func _init() -> void:
	for i in COUNT:
		seats.append(Seat.new())


func pot() -> int:
	var total := 0
	for seat in seats:
		total += seat.paid
	return total


func contenders() -> int:
	var n := 0
	for seat in seats:
		if not seat.folded:
			n += 1
	return n


func table_over() -> bool:
	if limit > 0:
		return finished and (number >= limit or leaders().size() == 1 and seats[leaders()[0]].stack == START * COUNT)
	return finished and (seats[0].stack == 0 or seats[0].stack == START * COUNT)


## Quem tem mais fichas, na ordem das cadeiras.
func leaders() -> Array[int]:
	var top: Array[int] = []
	for i in COUNT:
		if top.is_empty() or seats[i].stack > seats[top[0]].stack:
			top = [i]
		elif seats[i].stack == seats[top[0]].stack:
			top.append(i)
	return top


## `rng` é o sorteio da sala: com ele, todos os aparelhos dão as mesmas cartas.
func start_hand(rng: RandomNumberGenerator = null) -> bool:
	if not finished or table_over():
		return false
	number += 1
	finished = false
	showdown = false
	winners.clear()
	board.clear()
	order.clear()
	street = 0
	last_raise = BB
	price = BB
	deck = Deck.create_standard_52(true)
	if rng != null:
		MatchSync.shuffle_with(deck.cards, rng)
	else:
		deck.shuffle()
	for seat in seats:
		seat.reset()
	button = (button + 1) % COUNT
	while seats[button].folded:
		button = (button + 1) % COUNT
	for offset in range(1, COUNT + 1):
		var i := (button + offset) % COUNT
		if not seats[i].folded:
			order.append(i)
	for pass_index in 2:
		for i in order:
			seats[i].hand.append(deck.draw())
	# No mano a mano o botão paga o small blind e age primeiro no pré-flop.
	small = button if order.size() == 2 else order[0]
	big = order[0] if order.size() == 2 else order[1]
	seats[small].pay(1)
	seats[big].pay(BB)
	seats[small].action = "SB"
	seats[big].action = "BB"
	_find_actor(big)
	return true


func _able() -> int:
	var n := 0
	for seat in seats:
		if not seat.folded and seat.stack > 0:
			n += 1
	return n


func _find_actor(after: int) -> void:
	actor = -1
	if contenders() == 1:
		return
	var able := _able()
	# Se um blind entrou em all-in curto e só resta um jogador com fichas,
	# ninguém pode cobrar dele mais do que o oponente efetivamente colocou.
	if able == 1:
		price = 0
		for seat in seats:
			if not seat.folded:
				price = maxi(price, seat.bet)
	for step in range(1, COUNT + 1):
		var i := (after + step) % COUNT
		var seat := seats[i]
		if seat.folded or seat.stack == 0:
			continue
		if seat.bet < price or (seat.acted_at == -1 and able > 1):
			actor = i
			return


## O bot recebe apenas as informações que também estariam na tela.
func options() -> Dictionary:
	if actor < 0:
		return {}
	var seat := seats[actor]
	var maximum := seat.bet + seat.stack
	var reopen := seat.acted_at < 0 or price - seat.acted_at >= last_raise
	return {
		"cost": mini(price - seat.bet, seat.stack),
		"price": price,
		"minimum": mini(price + last_raise, maximum),
		"maximum": maximum,
		"raise": maximum > price and reopen and _able() > 1,
		"pot": pot(),
		"rivals": contenders() - 1,
	}


## Aumento sempre informa o total da rua, não o adicional.
func act(index: int, move: String, target := 0) -> bool:
	if index < 0 or index != actor or finished:
		return false
	var seat := seats[index]
	var legal := options()
	match move:
		"fold":
			seat.folded = true
			seat.action = "HE_FOLDED"
		"call":
			seat.pay(legal.cost)
			seat.action = "HE_CALLED" if legal.cost > 0 else "HE_CHECKED"
		"raise":
			if not legal.raise or target < legal.minimum or target > legal.maximum:
				return false
			seat.action = "HE_RAISED" if price else "HE_BET"
			seat.pay(target - seat.bet)
			last_raise = maxi(last_raise, target - price)
			price = target
		_:
			return false
	seat.acted_at = price
	if seat.stack == 0:
		seat.action = "All-in"
	_find_actor(index)
	return true


## Cada avanço é explícito para que a crupiê termine uma rua antes da próxima.
func advance() -> bool:
	if finished or actor >= 0:
		return false
	if contenders() == 1 or street == 3:
		_settle()
		return true
	street += 1
	price = 0
	last_raise = BB
	for seat in seats:
		seat.bet = 0
		seat.acted_at = -1
		if not seat.folded:
			seat.action = "" if seat.stack else "All-in"
	deck.draw() # Queima uma carta antes do flop, turn e river.
	board.append_array(deck.draw_many(3 if street == 1 else 1))
	_find_actor(button)
	return true


## Um corte por contribuição distinta cria os potes paralelos. O excedente
## sem cobertura volta a quem o apostou. Sobras de divisão seguem o botão.
func _settle() -> void:
	finished = true
	actor = -1
	showdown = contenders() > 1
	# Não anuncie a parte não coberta de um aumento como prêmio.
	var bets: Array[int] = []
	for seat in seats:
		bets.append(seat.paid)
	bets.sort()
	var covered := bets[-2]
	var levels: Array[int] = []
	for seat in seats:
		if seat.paid > covered:
			var change := seat.paid - covered
			seat.stack += change
			seat.paid -= change
			seat.bet = maxi(0, seat.bet - change)
		if showdown and not seat.folded:
			seat.score = Rank.score(board + seat.hand)
		if seat.paid > 0 and not levels.has(seat.paid):
			levels.append(seat.paid)
	levels.sort()
	var previous := 0
	for level in levels:
		var contributors: Array[int] = []
		var best: Array[int] = []
		var high := -1
		for i in order:
			var seat := seats[i]
			if seat.paid < level:
				continue
			contributors.append(i)
			if seat.folded or seat.score < high:
				continue
			if seat.score > high:
				best.clear()
				high = seat.score
			best.append(i)
		var amount := (level - previous) * contributors.size()
		previous = level
		@warning_ignore("integer_division")
		var share := amount / best.size()
		for k in best.size():
			var i := best[k]
			var awarded := share + (1 if k < amount % best.size() else 0)
			seats[i].stack += awarded
			seats[i].prize += awarded
			if not winners.has(i):
				winners.append(i)
