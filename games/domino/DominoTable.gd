extends RefCounted

## A mesa de 2 a 4 cadeiras sem a cena: mãos, monte, corrente, vez e fim.
##
## É a partida em rede. Todos os aparelhos guardam a mesa inteira e chegam à
## mesma com o mesmo gerador e os mesmos lances na mesma ordem.
##
## Um lance é `play()`, `draw()` ou `pass_turn()`, sempre depois do `can_` dele.
## Comprar não gasta a vez; passar só vale sem jogada e com o monte vazio, que
## com quatro cadeiras é desde o começo.

const TILES_EACH := 7

## Uma mão (`Array[Dictionary]`) por cadeira.
var hands: Array[Array] = []
var boneyard: Array[Dictionary] = []
var chain: Array[Dictionary] = []
var left_end: int = -1
var right_end: int = -1

var turn: int = 0
## Quem abriu a corrente com a bucha mais alta.
var opener: int = 0
var passes: int = 0

## Quem bateu, ou quem tem menos pontos na mesa trancada. Dois ou mais nomes são
## empate: não há desempate por ordem de cadeira.
var winners: Array[int] = []
var blocked: bool = false

## Os números que cada cadeira já mostrou não ter, para a máquina.
var memories: Array[Dictionary] = []


func _init(seats: int, rng: RandomNumberGenerator) -> void:
	boneyard = DominoRules.generate_boneyard_28()
	MatchSync.shuffle_with(boneyard, rng)
	for i in seats:
		var hand: Array[Dictionary] = []
		for j in TILES_EACH:
			hand.append(boneyard.pop_back())
		hands.append(hand)
		memories.append(DominoAI.nova_memoria())
	_open()


## A bucha mais alta das mãos abre a mesa. Sem bucha nenhuma, a primeira cadeira
## abre com a última pedra, como na mesa contra a máquina.
func _open() -> void:
	var tile := {}
	for double in range(6, -1, -1):
		for seat in hands.size():
			var idx := hands[seat].find_custom(
				func(t: Dictionary) -> bool: return t["a"] == double and t["b"] == double)
			if tile.is_empty() and idx >= 0:
				opener = seat
				tile = hands[seat].pop_at(idx)
	if tile.is_empty():
		tile = hands[0].pop_back()
	chain.append(tile)
	left_end = tile["a"]
	right_end = tile["b"]
	turn = _next(opener)


func can_play(seat: int, idx: int, side: String) -> bool:
	if not _may_act(seat) or idx < 0 or idx >= hands[seat].size() or side not in ["left", "right"]:
		return false
	var tile: Dictionary = hands[seat][idx]
	var end := left_end if side == "left" else right_end
	return tile["a"] == end or tile["b"] == end


## Encosta a pedra e devolve como ela saiu da mão.
func play(seat: int, idx: int, side: String) -> Dictionary:
	var tile: Dictionary = hands[seat].pop_at(idx)
	var turned := DominoRules.orient_tile_for_side(tile, side, left_end, right_end)
	if side == "left":
		chain.push_front(turned["oriented_tile"])
	else:
		chain.push_back(turned["oriented_tile"])
	left_end = turned["new_left_end"]
	right_end = turned["new_right_end"]
	passes = 0
	if hands[seat].is_empty():
		winners = [seat]
	else:
		turn = _next(seat)
	return tile


func can_draw(seat: int) -> bool:
	return _may_act(seat) and not boneyard.is_empty() \
		and not DominoRules.has_any_valid_move(hands[seat], left_end, right_end)


func draw(seat: int) -> void:
	DominoAI.registrar_falta(memories[seat], left_end, right_end)
	hands[seat].append(boneyard.pop_back())


func can_pass(seat: int) -> bool:
	return _may_act(seat) and boneyard.is_empty() \
		and not DominoRules.has_any_valid_move(hands[seat], left_end, right_end)


func pass_turn(seat: int) -> void:
	DominoAI.registrar_falta(memories[seat], left_end, right_end)
	passes += 1
	turn = _next(seat)
	if passes < hands.size():
		return
	blocked = true
	var least: int = range(hands.size()).map(points).min()
	for i in hands.size():
		if points(i) == least:
			winners.append(i)


func points(seat: int) -> int:
	return DominoRules.calculate_hand_points(hands[seat])


func over() -> bool:
	return not winners.is_empty()


func _may_act(seat: int) -> bool:
	return not over() and seat == turn


func _next(seat: int) -> int:
	return (seat + 1) % hands.size()
