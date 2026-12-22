extends RefCounted

## O motor manda a mesa em frases prontas para ler. Aqui a vista vira cadeira,
## carta e número. Um campo próprio do motor, quando existe, vale mais que o texto.

enum Phase { PLAY, OFFER, SPECIAL, END_TRICK, END_HAND, OVER }

const RANKS := ["4", "5", "6", "7", "Q", "J", "K", "A", "2", "3"]
const SUITS := ["♦", "♠", "♥", "♣"]
const TIE := -1

var phase := Phase.PLAY
## Índice 0 é você, 2 é quem joga com você.
var names: Array[String] = ["", "", "", ""]
var score: Array[int] = [0, 0]
var value := 0
## Degraus do valor da mão nesta modalidade.
var steps: Array[int] = [1, 3, 6, 9, 12]
var vira := ""
var trump := ""
## No Mineiro, as quatro manilhas da maior para a menor.
var fixed_trumps: Array[String] = []
var leader := 0
var plays: Array[String] = []
## Quem levou cada vaza da mão: 0 a sua dupla, 1 a outra, TIE se amarrou.
var tricks: Array[int] = []
## Cadeira que recolheu cada vaza. A mesa preenche, o motor só informa a dupla.
var takers: Array[int] = []
var partner_hand: Array[String] = []
var hand_size := 0
var blind := false
## Quem está com a vez, quando o motor informa.
var turn := -1
var caller := -1
var asked := 0
var message := ""
var order_text := ""
## Resultado da partida, quando o motor já o informa.
var won: Variant = null
var tied := false


func _init(state: Dictionary) -> void:
	message = state.message
	var rows: Array = state.rows
	_read_names(state)
	var hint: String = rows[0].title
	var turned := _find("Vira (\\S+)\\s+·\\s+Manilha (\\S+)", hint)
	if turned:
		vira = turned.get_string(1)
		trump = turned.get_string(2)
	else:
		steps = [2, 4, 6, 10, 12]
		for hit in RegEx.create_from_string("\\w+[♦♠♥♣]").search_all(hint):
			fixed_trumps.append(hit.get_string())
	var tally := _find("(\\d+) × (\\d+).*Vale (\\d+)", state.score)
	if tally:
		score = [int(tally.get_string(1)), int(tally.get_string(2))]
		value = int(tally.get_string(3))
	order_text = rows[1].title
	for card: Dictionary in rows[1].cards:
		plays.append(str(card.face))
	leader = maxi(0, names.find(order_text.get_slice(" → ", 0).trim_suffix(" abre a vaza")))
	for row: Dictionary in rows.slice(2):
		if row.cards.is_empty():
			for word: String in str(row.title).split(" · ").slice(1):
				tricks.append({"Nós": 0, "Elas": 1}.get(word, TIE))
		else:
			for card: Dictionary in row.cards:
				partner_hand.append(str(card.face))
	var hand: Array = state.hand
	hand_size = hand.size()
	blind = hand_size > 0 and hand[0].face == "?"
	turn = int(state.get("turn")) if state.get("turn") != null else -1
	won = state.get("won")
	tied = state.get("draw", false) == true
	_read_phase(state)


func _read_names(state: Dictionary) -> void:
	var given: Array = state.get("names", [])
	if given.size() >= 4:
		names.assign(given)
		return
	# A primeira frase das regras apresenta as duplas em qualquer momento.
	var pairs := _find("^(.+?) e (.+?) contra (.+?) e (.+?)\\.", state.rules)
	if pairs:
		names = [pairs.get_string(1), pairs.get_string(3), pairs.get_string(2), pairs.get_string(4)]


func _read_phase(state: Dictionary) -> void:
	var commands := {}
	for entry: Dictionary in state.buttons:
		commands[entry.action] = true
	var request := _find("^(.+) pediu (\\d+)", state.status)
	if state.over:
		phase = Phase.OVER
	elif str(state.status).begins_with("Mão de "):
		phase = Phase.SPECIAL
		var worth := _find("vale (\\d+)", message)
		asked = int(worth.get_string(1)) if worth else steps[1]
	elif request:
		phase = Phase.OFFER
		caller = names.find(request.get_string(1))
		asked = int(request.get_string(2))
	elif commands.has("next"):
		phase = Phase.END_HAND if str(state.status).begins_with("Fim da mão") else Phase.END_TRICK


static func _find(pattern: String, text: String) -> RegExMatch:
	return RegEx.create_from_string(pattern).search(text)


func seat_of(play: int) -> int:
	return (leader + play) % 4


func level() -> int:
	return maxi(0, steps.find(value))


## Vazas já recolhidas. A última ainda está aberta no centro.
func gathered() -> int:
	return tricks.size() - (1 if plays.size() == 4 else 0)


func held(seat: int) -> int:
	if seat == 0:
		return hand_size
	var turn := posmod(seat - leader, 4)
	return maxi(0, 3 - gathered() - (1 if turn < plays.size() else 0))


## Só para marcar a carta que ganhou. Quem decide a vaza é o motor, inclusive
## o empate, que vem no placar das vazas.
func best_play() -> int:
	if plays.size() < 4 or tricks.is_empty() or tricks[-1] == TIE:
		return -1
	var best := -1
	for i in plays.size():
		if seat_of(i) % 2 == tricks[-1] and (best < 0 or _strength(plays[i]) > _strength(plays[best])):
			best = i
	return best


func trick_winner() -> int:
	var best := best_play()
	return seat_of(best) if best >= 0 else -1


func _strength(face: String) -> int:
	if fixed_trumps.has(face):
		return 20 - fixed_trumps.find(face)
	if face.left(-1) == trump:
		return 10 + SUITS.find(face.right(1))
	return RANKS.find(face.left(-1))


## Dupla que pontuou nesta mão, ou TIE enquanto ninguém pontuou.
func hand_winner() -> int:
	if (phase != Phase.END_HAND and phase != Phase.OVER) or tied:
		return TIE
	if phase == Phase.OVER and won is bool:
		return 0 if won else 1
	if message.contains("Sua dupla +"):
		return 0
	return 1 if _find("\\+\\d+\\.$", message) else TIE


func they_folded() -> bool:
	return message.begins_with("Elas correram")


func they_took_special() -> bool:
	return message.ends_with(" aceitaram jogar.")


## Falta uma mão para uma das duplas. Nessa mão ninguém pede aumento.
func leads_to_special() -> bool:
	return score.has(12 - steps[0])
