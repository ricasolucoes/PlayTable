extends RefCounted

## Uma categoria e cinco valores de desempate em ordem de importância.
## Comparar os inteiros compara a melhor mão, inclusive quando a mesa joga.
const NAMES := [
	"POKER_HAND_HIGH_CARD", "HE_PAIR", "POKER_HAND_TWO_PAIR", "POKER_HAND_THREE_KIND",
	"POKER_HAND_STRAIGHT", "POKER_HAND_FLUSH", "POKER_HAND_FULL_HOUSE",
	"POKER_HAND_FOUR_KIND", "POKER_HAND_STRAIGHT_FLUSH", "POKER_HAND_ROYAL_FLUSH",
]


static func name_key(score: int) -> String:
	return NAMES[score >> 20]


static func _straight(mask: int) -> int:
	if mask & (1 << 14):
		mask |= 2 # Ás baixo
	for value in range(14, 4, -1):
		if ((mask >> (value - 4)) & 31) == 31:
			return value
	return 0


static func _top(mask: int, count: int) -> int:
	var result := 0
	for value in range(14, 1, -1):
		if mask & (1 << value):
			result = (result << 4) | value
			count -= 1
			if count == 0:
				break
	return result


static func score(cards: Array) -> int:
	if cards.size() < 5 or cards.size() > 7:
		return -1
	var suits := [0, 0, 0, 0, 0]
	var totals := [0, 0, 0, 0, 0]
	var values := 0
	var pairs := 0
	var trips := 0
	var four := 0
	for card: Card in cards:
		var bit := 1 << card.value
		suits[card.suit] |= bit
		totals[card.suit] += 1
		if trips & bit:
			four = card.value
		trips |= pairs & bit
		pairs |= values & bit
		values |= bit
	var flush := 0
	for suit in range(1, 5):
		if totals[suit] >= 5:
			flush = suits[suit]
			var high := _straight(flush)
			if high > 0:
				return ((9 if high == 14 else 8) << 20) | high
	if four:
		return (7 << 20) | (four << 4) | _top(values ^ (1 << four), 1)
	var trip := _top(trips, 1)
	if trip and pairs != (1 << trip):
		return (6 << 20) | (trip << 4) | _top(pairs ^ (1 << trip), 1)
	if flush:
		return (5 << 20) | _top(flush, 5)
	var run := _straight(values)
	if run:
		return (4 << 20) | run
	if trip:
		return (3 << 20) | (trip << 8) | _top(values ^ (1 << trip), 2)
	if pairs:
		var pair := _top(pairs, 1)
		var rest := values ^ (1 << pair)
		var second := _top(pairs ^ (1 << pair), 1)
		if second:
			return (2 << 20) | (pair << 8) | (second << 4) | _top(rest ^ (1 << second), 1)
		return (1 << 20) | (pair << 12) | _top(rest, 3)
	return _top(values, 5)
