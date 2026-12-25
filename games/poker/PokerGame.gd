extends BaseGame

## Texas Hold'em contra quatro adversários. A mesa desenha e conduz a mão; a
## cena liga a mesa à barra, ao placar e ao resultado.
const Holdem := preload("res://games/poker/HoldemTable.gd")

var holdem := Holdem.new()
var _from_casino := false
## Sem rede só se joga contra a máquina; o cartão de queda lê isto.
var vs_ai: bool = true


## O Hold'em abre por Cartas e pelo Cassino; o Voltar leva para onde se veio.
func on_scene_args(args: Dictionary) -> void:
	_from_casino = args.get("from_casino", false)


func _ready() -> void:
	menu_scene_path = MENU_CASSINO if _from_casino else MENU_CARTAS
	holdem.started.connect(_start_holdem)
	holdem.changed.connect(_sync_holdem)
	holdem.completed.connect(_finish_holdem)
	holdem.controls_resized.connect(_fit_controls)
	add_child(holdem)
	move_child(holdem, top_bar.get_index())
	get_viewport().size_changed.connect(_schedule_refit)
	_schedule_refit()
	if net_active():
		_start_new_game()
		begin_match("online")


## Só a rede abre partida por aqui; contra a máquina, quem dá as cartas é o botão
## da mesa. Ao sair da rede, volta a mesa local como estava.
func _start_new_game() -> void:
	game_over = false
	if net_active():
		holdem.start_online(self)
		result_panel.sticky = true
	else:
		holdem.leave_online()


func net_busy() -> bool:
	return holdem.busy()


func _on_net_move(payload: Dictionary) -> void:
	if not game_over:
		holdem.receive(payload)


func _on_net_player_left(seat: int) -> void:
	holdem.player_left(seat - 1)


func _on_net_peer_left() -> void:
	if holdem.online:
		holdem.close_online()
	super._on_net_peer_left()


func _apply_fit() -> void:
	_recompute_mobile_hud_metrics()
	holdem.arrange(mobile_hud_metrics)


## O painel de valor pede mais altura, e a mesa encolhe para não ficar coberta.
func _fit_controls() -> void:
	$Controls.custom_minimum_size.y = holdem.controls_height()
	_apply_fit()


func _start_holdem() -> void:
	if _result_reported:
		_begin_round()
	begin_match("ai")
	top_bar.mark_win(false)


func _sync_holdem(stack: int) -> void:
	set_counter(stack, "SCORE_CHIPS")


func _finish_holdem(won: bool, details: Dictionary) -> void:
	report_match_result(won, details)
	top_bar.mark_win(won)


## A mesa para enquanto as regras cobrem a mão. Em rede os outros seguem jogando.
func show_rules() -> void:
	if not net_active():
		holdem.process_mode = Node.PROCESS_MODE_DISABLED
	super.show_rules()


func _on_rules_closed(automatic: bool) -> void:
	holdem.process_mode = Node.PROCESS_MODE_INHERIT
	super._on_rules_closed(automatic)


func voltar_do_aparelho() -> bool:
	if holdem._raising and not rules_panel.is_open():
		holdem._cancel_amount()
		return true
	return super.voltar_do_aparelho()


func net_waiting_me() -> bool:
	return holdem._can_act()
