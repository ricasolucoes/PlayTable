extends RefCounted

## A vista do motor vira cadeira, palpite e carta. Índice 0 é você e a ordem
## segue a mesa: você, direita, frente, esquerda.

const TRUCO := preload("res://shared/social/truco/TrucoReading.gd")

enum Phase { GUESS, PLAY, END_TRICK, END_HAND, OVER }

const SIZES := [1, 2, 3, 4, 5, 4, 3, 2, 1]
const PENDING := -1

var phase := Phase.PLAY
var names: Array[String] = []
var errors: Array[int] = [0, 0, 0, 0]
var won: Array[int] = [0, 0, 0, 0]
var guesses: Array[int] = [PENDING, PENDING, PENDING, PENDING]
var round_number := 1
var hand_size := 0
var vira := ""
var trump := ""
var leader := 0
var turn := -1
var plays: Array[String] = []
var message := ""


## `before` desempata nomes repetidos em rede quando ninguém está com a vez.
func _init(state: Dictionary, before: RefCounted = null) -> void:
	names.assign(state.names)
	message = state.message
	hand_size = state.hand.size()
	var tally: PackedStringArray = str(state.rows[2].title).split(" · ")
	var marks: PackedStringArray = str(state.score).split(" · ")
	for i in 4:
		errors[i] = int(marks[marks.size() - 4 + i].get_slice(" ", marks[marks.size() - 4 + i].get_slice_count(" ") - 1))
		var last := tally[tally.size() - 4 + i]
		last = last.get_slice(" ", last.get_slice_count(" ") - 1)
		won[i] = int(last.get_slice("/", 0))
		var guess := last.get_slice("/", 1)
		guesses[i] = int(guess) if guess.is_valid_int() else PENDING
	round_number = clampi(int(str(state.status).trim_prefix("Mão ").get_slice("/", 0)), 1, SIZES.size())
	var turned := RegEx.create_from_string("Vira (\\S+)\\s+·\\s+Manilha (\\S+)").search(state.rows[0].title)
	if turned:
		vira = turned.get_string(1)
		trump = turned.get_string(2)
	for card: Dictionary in state.rows[1].cards:
		plays.append(str(card.face))
	turn = int(state.turn) if state.get("turn") != null else -1
	_read_phase(state)
	if turn >= 0:
		leader = posmod(turn - (given() if phase == Phase.GUESS else plays.size()), 4)
	elif before != null:
		leader = before.leader
	else:
		leader = maxi(0, names.find(str(state.rows[1].title).get_slice(" → ", 0)))


func _read_phase(state: Dictionary) -> void:
	if state.over:
		phase = Phase.OVER
	elif state.buttons.any(func(entry: Dictionary) -> bool: return entry.action == "next"):
		phase = Phase.END_HAND if str(state.status).ends_with("Fim da mão") else Phase.END_TRICK
	elif guesses.has(PENDING):
		phase = Phase.GUESS


func size() -> int:
	return SIZES[round_number - 1]


func given() -> int:
	return 4 - guesses.count(PENDING)


func bid_total() -> int:
	var sum := 0
	for guess in guesses:
		sum += maxi(0, guess)
	return sum


func seat_of(order: int) -> int:
	return (leader + order) % 4


func played(seat: int) -> bool:
	return posmod(seat - leader, 4) < plays.size()


func held(seat: int) -> int:
	return hand_size + int(played(0)) - int(played(seat))


## Só para marcar a carta. Quem decide a vaza é o motor, inclusive o empate.
func best_play() -> int:
	if plays.size() < 4 or message.begins_with("Empate"):
		return -1
	var best := 0
	for i in range(1, 4):
		if _strength(plays[i]) > _strength(plays[best]):
			best = i
	return best


func trick_winner() -> int:
	var best := best_play()
	return seat_of(best) if best >= 0 else -1


func _strength(face: String) -> int:
	if face.left(-1) == trump:
		return 10 + TRUCO.SUITS.find(face.right(1))
	return TRUCO.RANKS.find(face.left(-1))


func leads(seat: int) -> bool:
	return errors[seat] == errors.min()


func missed(seat: int) -> int:
	return absi(won[seat] - guesses[seat])
