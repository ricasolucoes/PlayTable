extends RefCounted

const Rank := preload("res://games/poker/HoldemRank.gd")

## Perfis por assento. Variações de cautela, frequência de blefe e agressividade.
const CAUTION := [0.0, 0.05, -0.04, 0.01, 0.07]
## O assento 0 é da máquina quando quem abriu a sala sai.
const BLUFF := [0.05, 0.035, 0.105, 0.07, 0.025]
const ATTACK := [0.45, 0.37, 0.65, 0.53, 0.44]

var _rng := RandomNumberGenerator.new()
var _cards := Deck.create_standard_52(true).cards


func _init() -> void:
	_rng.randomize()


## Simula cartas desconhecidas sem consultar o baralho real nem as cartas
## fechadas de outro participante. Um empate conta a fração do pote que cabe ao bot.
func equity(hand: Array, board: Array, rivals: int, trials: int) -> float:
	var unseen: Array[Card] = []
	var known := {}
	for card: Card in hand + board:
		known[card.id] = true
	for card: Card in _cards:
		if not known.has(card.id):
			unseen.append(card)
	var wins := 0.0
	var missing := 5 - board.size()
	for sample in trials:
		for i in missing + 2 * rivals:
			var j := _rng.randi_range(i, unseen.size() - 1)
			var temp := unseen[i]
			unseen[i] = unseen[j]
			unseen[j] = temp
		var table := board.duplicate()
		for i in missing:
			table.append(unseen[i])
		var my_score := Rank.score(table + hand)
		var tied := 1
		for i in rivals:
			var index := missing + 2 * i
			var other := Rank.score(table + [unseen[index], unseen[index + 1]])
			if other > my_score:
				tied = 0
				break
			if other == my_score:
				tied += 1
		if tied:
			wins += 1.0 / tied
	return wins / trials


func decide(index: int, hand: Array, board: Array, legal: Dictionary, level: int) -> Dictionary:
	var skill := clampi(level, 1, 10)
	var chance := equity(hand, board, legal.rivals, 28 + 4 * skill)
	var noise := (11 - skill) * 0.009
	var estimate: float = chance + _rng.randf_range(-noise, noise) - CAUTION[index]
	var odds: float = float(legal.cost) / (legal.pot + legal.cost)
	var bluff: bool = _rng.randf() < BLUFF[index] and legal.cost <= maxf(2, legal.pot * 0.18)
	var strong: bool = estimate > 0.21 + 0.72 / (1.0 + legal.rivals)
	if legal.raise and (bluff or (strong and _rng.randf() < ATTACK[index])):
		var size := roundi((legal.pot + legal.cost) * _rng.randf_range(0.38, 0.85))
		return {"move": "raise", "target": clampi(legal.price + size, legal.minimum, legal.maximum)}
	var cheap: bool = legal.cost <= 2 and board.is_empty()
	if legal.cost > 0 and estimate + (0.22 if cheap else 0.045) < odds:
		return {"move": "fold", "target": 0}
	return {"move": "call", "target": 0}
