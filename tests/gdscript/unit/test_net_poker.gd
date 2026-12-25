extends GutTest

## Hold'em em rede: a mesma mesa em todos os aparelhos, girada só no desenho.

const GAME := preload("res://games/poker/PokerGame.tscn")
const Rules := preload("res://games/poker/HoldemRules.gd")

var _motion: bool


func before_each() -> void:
	_motion = Quality3D.reduced_motion()
	Quality3D.set_reduced_motion(true)


func after_each() -> void:
	NetworkManager.leave()
	Quality3D.set_reduced_motion(_motion)


func _open(seat: int, people: int) -> Node:
	NetworkManager._test_activate("poker", seat, people)
	var scene: Node = GAME.instantiate()
	add_child_autofree(scene)
	return scene


## Leva a mesa até a vez de alguém, sem deixar o relógio jogar pela máquina.
func _settle(holdem: Control) -> void:
	holdem.set_process(false)
	for i in 40:
		if holdem.felt.dealing:
			holdem.felt._process(1.0)
	holdem._countdown = 0.0


func _act(seat: int, action: Dictionary) -> Dictionary:
	return {"t": "act", "seat": seat, "a": action}


func _hands(holdem: Control) -> Array:
	return holdem.game.seats.map(func(seat: RefCounted) -> Array:
		return seat.hand.map(func(card: Card) -> String: return card.id))


func test_a_mesa_e_a_mesma_e_so_o_desenho_gira() -> void:
	var first: Control = _open(1, 3).holdem
	var hands := _hands(first)
	var button: int = first.game.button
	var second: Control = _open(3, 3).holdem
	assert_eq(_hands(second), hands)
	assert_eq(second.game.button, button)
	assert_eq(second.me, 2)
	assert_eq(second.felt.seat_at(0), 2, "quem joga aqui fica embaixo")
	assert_eq(second.felt.seat_name(0), "Teste 1")
	assert_eq(second.felt.seat_name(4), "Raul", "cadeira vazia é da máquina")
	assert_false(second.deal.visible, "a próxima mão vem sozinha")


## Botão na 2, blinds na 3 e na 4: a cadeira 0 abre a primeira mão.
func test_manda_a_propria_jogada_e_recusa_fora_da_vez() -> void:
	var holdem: Control = _open(1, 3).holdem
	assert_true(holdem.felt.dealing)
	assert_true(NetworkManager._table == null or holdem.busy(), "ocupada enquanto distribui")
	_settle(holdem)
	assert_eq(holdem.game.actor, 0)
	NetworkManager._test_receive(_act(1, {"move": "call", "to": 0}), 2)
	assert_eq(holdem.game.seats[1].paid, 0, "fora da vez")
	NetworkManager._test_receive(_act(0, {"move": "fold", "to": 0}), 2)
	assert_eq(holdem.game.actor, 0, "ninguém joga pela minha cadeira")
	holdem.call_bet.pressed.emit()
	assert_eq(NetworkManager.sent_moves.size(), 1)
	assert_eq(NetworkManager.sent_moves[0]["a"]["move"], "call")
	assert_eq(holdem.game.actor, 1)


func test_confere_a_aposta_que_chega() -> void:
	var holdem: Control = _open(2, 3).holdem
	_settle(holdem)
	assert_false(holdem.busy(), "espera a pessoa da cadeira 0")
	for bad in [{}, {"move": 1, "to": 4}, {"move": "raise"}, {"move": "raise", "to": 4.0},
			{"move": "raise", "to": "4"}, {"move": "raise", "to": 3}, {"move": "raise", "to": 101},
			{"move": "raise", "to": -5}, {"move": "outra", "to": 0}, {"next": 2}]:
		NetworkManager._test_receive(_act(0, bad), 1)
		assert_eq(holdem.game.actor, 0, str(bad))
		assert_eq(holdem.game.seats[0].stack, Rules.START, str(bad))
	NetworkManager._test_receive(_act(0, {"move": "raise", "to": 10}), 3)
	assert_eq(holdem.game.actor, 0, "remetente errado")
	NetworkManager._test_receive(_act(0, {"move": "raise", "to": 10}), 1)
	assert_eq(holdem.game.seats[0].bet, 10)
	assert_eq(holdem.game.actor, 1)


func test_quem_sai_vira_maquina_e_a_proxima_mao_e_do_anfitriao() -> void:
	var holdem: Control = _open(2, 3).holdem
	_settle(holdem)
	NetworkManager.host_seat = 2
	NetworkManager.player_left.emit(1)
	assert_true(holdem.chairs.ai_runs_here(0), "a cadeira que ficou vaga joga daqui")
	assert_eq(holdem.felt.seat_name(0), "Yumi")
	holdem._process(0.1)
	assert_eq(NetworkManager.sent_moves[0]["seat"], 0)
	# Todos desistem até sobrar um: a mão fecha sem mostrar as cartas.
	while holdem.game.actor >= 0:
		holdem.game.act(holdem.game.actor, "fold")
	holdem.game.advance()
	assert_false(holdem.game.showdown)
	holdem._pause = 1.0
	holdem._process(0.5)
	assert_eq(holdem.game.number, 1)
	holdem._process(0.6)
	assert_eq(holdem.game.number, 2)
	assert_eq(NetworkManager.sent_moves[-1]["a"], {"next": 2})


func test_so_o_anfitriao_chama_a_proxima_mao() -> void:
	var holdem: Control = _open(2, 3).holdem
	_settle(holdem)
	while holdem.game.actor >= 0:
		holdem.game.act(holdem.game.actor, "fold")
	holdem.game.advance()
	holdem._waiting = false
	holdem._process(60.0)
	assert_eq(holdem.game.number, 1, "aqui só espera")
	NetworkManager._test_receive(_act(2, {"next": 2}), 3)
	NetworkManager._test_receive(_act(0, {"next": 3}), 1)
	assert_eq(holdem.game.number, 1)
	NetworkManager._test_receive(_act(0, {"next": 2}), 1)
	assert_eq(holdem.game.number, 2)


func test_fim_na_decima_mao_com_empate_e_mesa_local_intacta() -> void:
	var scene := _open(2, 3)
	var holdem: Control = scene.holdem
	var stacks := [150, 150, 100, 50, 50]
	for i in 5:
		holdem.game.seats[i].stack = stacks[i]
	holdem.game.winners = [0] as Array[int]
	holdem.game.finished = true
	holdem.game.number = 9
	assert_false(holdem.game.table_over())
	holdem.game.number = 10
	assert_true(holdem.game.table_over())
	assert_eq(holdem.game.leaders(), [0, 1])
	holdem._process(1.0)
	assert_true(scene.game_over)
	assert_false(scene.net_busy())
	NetworkManager.leave()
	scene.restart_game()
	assert_false(holdem.online)
	assert_eq(holdem.game.seats[0].stack, Rules.START)
	assert_eq(holdem.game.number, 0)
	assert_true(holdem.deal.visible)


func test_uma_pessoa_quebrada_nao_encerra_a_partida_em_rede() -> void:
	var game := Rules.new()
	game.limit = 10
	game.seats[0].stack = 0
	game.seats[1].stack = 200
	assert_false(game.table_over())
	game.seats[1].stack = Rules.START * Rules.COUNT
	assert_true(game.table_over())


## O relógio do anfitrião pode estar adiantado: a mão seguinte não atropela o
## resultado que ainda está na tela daqui.
func test_a_mao_seguinte_espera_a_pausa_do_resultado() -> void:
	var scene := _open(2, 2)
	var holdem: Control = scene.holdem
	_settle(holdem)
	holdem.game.finished = true
	holdem.felt.dealing = false
	holdem._waiting = false
	holdem._pause = 1.0
	assert_true(scene.net_busy(), "mostrando quem ganhou")
	holdem._pause = 0.0
	assert_false(scene.net_busy())
