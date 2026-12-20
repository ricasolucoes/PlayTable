class_name PokerEvaluator
extends RefCounted

## Uma única tabela alimenta os prêmios exibidos e o pagamento da mão.
const PAYOUTS := {
	"POKER_HAND_ROYAL_FLUSH": 800,
	"POKER_HAND_STRAIGHT_FLUSH": 50,
	"POKER_HAND_FOUR_KIND": 25,
	"POKER_HAND_FULL_HOUSE": 9,
	"POKER_HAND_FLUSH": 6,
	"POKER_HAND_STRAIGHT": 4,
	"POKER_HAND_THREE_KIND": 3,
	"POKER_HAND_TWO_PAIR": 2,
	"POKER_HAND_JACKS_BETTER": 1,
}


static func _paying_hand(key: String, rank: int) -> Dictionary:
	return {"name": key, "mult": PAYOUTS[key], "rank": rank}


static func evaluate(cards: Array) -> Dictionary:
	return evaluate_hand(cards)

## `name` sai como CHAVE de traducao, e nao como o nome escrito: quem exibe
## chama `tr`, e quem compara (a conquista do Royal Flush, no
## GamificationManager) passa a comparar algo que nao muda de idioma.
static func evaluate_hand(cards: Array) -> Dictionary:
	if cards.size() != 5:
		return {"name": "POKER_HAND_INCOMPLETE", "mult": 0, "rank": 0}
		
	var vals: Array[int] = []
	var suits: Array[int] = []
	
	for c in cards:
		if c is Card:
			vals.append(c.value)
			suits.append(int(c.suit))
		elif c is Dictionary:
			vals.append(int(c.get("value", c.get("val", 0))))
			suits.append(int(c.get("suit", 0)))
		else:
			return {"name": "POKER_HAND_INCOMPLETE", "mult": 0, "rank": 0}

	vals.sort()
	
	# Checagem de Flush (todas do mesmo naipe)
	var is_flush := (suits[0] == suits[1] and suits[1] == suits[2] and suits[2] == suits[3] and suits[3] == suits[4])
	
	# Checagem de Straight (sequência)
	var is_straight: bool = false
	if (vals[4] - vals[0] == 4) and (vals[1] - vals[0] == 1) and (vals[2] - vals[1] == 1) and (vals[3] - vals[2] == 1):
		is_straight = true
	elif vals == [2, 3, 4, 5, 14]: # Straight com Ás baixo (A-2-3-4-5)
		is_straight = true
		
	# Contagem de frequências
	var freq: Dictionary = {}
	for v in vals:
		freq[v] = freq.get(v, 0) + 1
	var counts := freq.values()
	counts.sort()
	
	# 1. Royal Flush
	if is_flush and is_straight and vals[0] == 10 and vals[4] == 14:
		return _paying_hand("POKER_HAND_ROYAL_FLUSH", 10)
		
	# 2. Straight Flush
	if is_flush and is_straight:
		return _paying_hand("POKER_HAND_STRAIGHT_FLUSH", 9)
		
	# 3. Quadra
	if 4 in counts:
		return _paying_hand("POKER_HAND_FOUR_KIND", 8)
		
	# 4. Full House
	if counts == [2, 3]:
		return _paying_hand("POKER_HAND_FULL_HOUSE", 7)
		
	# 5. Flush
	if is_flush:
		return _paying_hand("POKER_HAND_FLUSH", 6)
		
	# 6. Sequência (Straight)
	if is_straight:
		return _paying_hand("POKER_HAND_STRAIGHT", 5)
		
	# 7. Trinca
	if 3 in counts:
		return _paying_hand("POKER_HAND_THREE_KIND", 4)
		
	# 8. Dois Pares
	if counts == [1, 2, 2]:
		return _paying_hand("POKER_HAND_TWO_PAIR", 3)
		
	# 9. Par de Valetes ou Maior (Jacks or Better: J=11, Q=12, K=13, A=14)
	if 2 in counts:
		for v in freq:
			if freq[v] == 2 and v >= 11:
				return _paying_hand("POKER_HAND_JACKS_BETTER", 2)
		return {"name": "POKER_HAND_LOW_PAIR", "mult": 0, "rank": 1}
		
	return {"name": "POKER_HAND_HIGH_CARD", "mult": 0, "rank": 0}
