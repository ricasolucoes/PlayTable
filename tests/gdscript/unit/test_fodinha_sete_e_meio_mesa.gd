extends GutTest

## A mesa lê números do texto do motor. Estes casos fixam essa leitura.
const READING := preload("res://games/fodinha/ForecastReading.gd")
const SEVEN := preload("res://games/sete_e_meio/SevenTable.gd")


func _state(change := {}) -> Dictionary:
	var state := {
		"names": ["Você", "Ana 2", "Léo", "Yumi"], "turn": 0, "over": false,
		"score": "Erros · Você 1 · Ana 2 0 · Léo 12 · Yumi 3",
		"status": "Mão 3/9 · Vaza 2 de 3 · Sua vez", "message": "",
		"rows": [
			{"title": "Vira 3♦  ·  Manilha 4", "cards": []},
			{"title": "Léo → Yumi", "cards": [{"face": "4♦"}, {"face": "3♣"}]},
			{"title": "Você 0/1 · Ana 2 1/0 · Léo 0/2 · Yumi 0/1", "cards": []},
		],
		"hand": [{"face": "A♠"}, {"face": "4♣"}], "buttons": [],
	}
	state.merge(change, true)
	return state


func test_fodinha_le_erros_palpites_e_cartas_de_cada_lugar() -> void:
	var view := READING.new(_state())
	assert_eq(view.round_number, 3)
	assert_eq(view.size(), 3)
	assert_eq(view.errors, [1, 0, 12, 3] as Array[int])
	assert_eq(view.won, [0, 1, 0, 0] as Array[int])
	assert_eq(view.guesses, [1, 0, 2, 1] as Array[int])
	assert_eq(view.bid_total(), 4)
	assert_eq(view.phase, READING.Phase.PLAY)
	assert_eq(view.leader, 2)
	assert_eq([view.held(0), view.held(1), view.held(2), view.held(3)], [2, 2, 1, 1])


func test_fodinha_sabe_quem_abriu_enquanto_faltam_palpites() -> void:
	var state := _state({"status": "Mão 3/9 · Quantas vazas vai ganhar?"})
	state.rows[1] = {"title": "Yumi abre a vaza", "cards": []}
	state.rows[2].title = "Você 0/– · Ana 2 0/– · Léo 0/– · Yumi 0/1"
	var view := READING.new(state)
	assert_eq(view.phase, READING.Phase.GUESS)
	assert_eq(view.given(), 1)
	assert_eq(view.leader, 3)


func test_fodinha_marca_a_manilha_e_respeita_o_empate_do_motor() -> void:
	var closed := {"turn": null, "status": "Mão 3/9 · Fim da vaza", "message": "Vaza de Você.",
		"buttons": [{"action": "next", "label": "Próxima vaza"}]}
	var state := _state(closed)
	state.rows[1] = {"title": "Léo → Yumi → Você → Ana 2",
		"cards": [{"face": "4♦"}, {"face": "3♣"}, {"face": "4♣"}, {"face": "2♠"}]}
	assert_eq(READING.new(state).trick_winner(), 0)
	state.message = "Empate. Ninguém leva a vaza."
	assert_eq(READING.new(state).trick_winner(), -1)


func test_sete_e_meio_soma_em_meios_pontos() -> void:
	assert_eq(SEVEN.half_points(["7♥", "J♠"]), 15)
	assert_eq(SEVEN.half_points(["A♦", "K♣", "Q♣"]), 4)
	assert_eq(SEVEN.half_points(["?"]), -1)


## Jogar enquanto a mesa ainda conta os palpites não pode perder a carta.
func test_fodinha_aceita_a_carta_antes_de_a_animacao_acabar() -> void:
	for i in 12:
		var screen: Control = load("res://games/fodinha/Game.tscn").instantiate()
		add_child(screen)
		await wait_process_frames(6)
		assert_true(screen.act("guess/0"))
		await wait_process_frames(1)
		assert_true(screen.act("play/0"), str(screen.state))
		assert_eq(screen.view.phase, READING.Phase.END_HAND)
		await wait_process_frames(10)
		assert_true(screen.state.hand.is_empty())
		assert_eq(screen.get_node("Hand").get_child_count(), 0)
		screen.free()
