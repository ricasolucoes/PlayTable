extends BaseGame

## As duas mesas preservam suas próprias fichas e compartilham a barra de jogo.
const Holdem := preload("res://games/poker/HoldemTable.gd")
const STEP := 5
const REFILL := 50
const UI := preload("res://core/telas/CasinoUI.gd")
const CARD_SCENE := preload("res://shared/3d/Card3D.tscn")
const CARD_SPACING_X := 0.76
const HAND_SIZE := Vector2(CARD_SPACING_X * 4 + Tokens3D.CARD_WIDTH, Tokens3D.CARD_LENGTH)

var deck: Deck
var player_hand := CardHand.new()
var held_cards: Array[bool] = [false, false, false, false, false]
var cards_3d: Array[Card3D] = []
var chips := 100
var current_bet := STEP
var game_phase := "bet"
var _hand_key := ""
var _repeat_locked := false
var _picker := DragPicker3D.new()
var holdem: Holdem

@onready var cards_root: Node3D = $CardsRoot
@onready var btn_action: Button = $UI/Controls/BtnAction
@onready var btn_bet_minus: Button = $UI/Controls/BtnBetMinus
@onready var btn_bet_plus: Button = $UI/Controls/BtnBetPlus
@onready var hud := $UI
@onready var room := $Backdrop/Room


func _ready() -> void:
	menu_scene_path = MENU_CARTAS
	env_3d = $TabletopEnvironment3D
	status_label = hud.status
	hud.style_chrome(top_bar)
	hud.sheet.visibility_changed.connect(_sync_reward_visibility)
	top_bar.game_title = tr("HE_VIDEO")
	UI.connect_action(hud.table_button, _show_holdem)
	hud.stake_selected.connect(_set_bet)
	(btn_action as JogosTapButton).tap_group = self
	UI.connect_action(btn_action, _on_btn_action_pressed)
	UI.connect_action(btn_bet_minus, _on_btn_bet_minus_pressed)
	UI.connect_action(btn_bet_plus, _on_btn_bet_plus_pressed)
	UI.connect_action(hud.prizes, _on_prizes_pressed)
	UI.connect_action(hud.hold, _on_hold_all_pressed)
	# Apenas o cenário fica no canvas de fundo. A luz, as cartas, as sombras
	# de contato e o picking continuam na mesma câmera 3D do PlayTable.
	env_3d.table_top.hide()
	env_3d.table_felt.hide()
	var environment := env_3d.world_env.environment.duplicate() as Environment
	environment.background_mode = Environment.BG_CANVAS
	environment.background_canvas_max_layer = $Backdrop.layer
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	environment.glow_enabled = false
	env_3d.world_env.environment = environment
	env_3d.camera.fov = 27.0
	env_3d.theme.camera_tilt = 74.0
	var targets := {}
	for i in 5:
		var card := CARD_SCENE.instantiate() as Card3D
		card.position = _card_slot(i)
		cards_root.add_child(card)
		cards_3d.append(card)
		# Topo, centro e base cobrem a face inteira e o marcador de retenção.
		var edge := Vector3.BACK * Tokens3D.CARD_LENGTH * 0.40
		targets[i] = [card.position, card.position - edge, card.position + edge]
	add_child(_picker)
	_picker.attach(env_3d, _card_slot(2).y)
	_picker.set_targets(targets)
	_picker.target_tapped.connect(func(i: int) -> void: _hold_range(i, i))
	_picker.drag_ended.connect(_hold_range)
	fit_table(HAND_SIZE, _card_slot(2), 77)
	_reset_to_bet_phase()


func _sync_reward_visibility() -> void:
	var toast := $RewardToast as RewardToast
	toast.visible = not hud.sheet.visible
	toast.process_mode = PROCESS_MODE_DISABLED if hud.sheet.visible else PROCESS_MODE_INHERIT


func _card_slot(i: int) -> Vector3:
	return Vector3((i - 2) * CARD_SPACING_X, 0.045, 0.0)


func measure_hud_bands() -> Vector2:
	_recompute_mobile_hud_metrics()
	var area := mobile_hud_metrics.content_rect
	var tray_end: float = room.arrange(area)
	var band: Vector2 = hud.arrange(mobile_hud_metrics, tray_end)
	var height := mobile_hud_metrics.viewport_size.y
	# CameraRig3D reserva pelo menos 35% da altura. Em paisagem a mão pode
	# precisar de menos que isso para caber entre os dois textos.
	_fit_size.y = HAND_SIZE.y * maxf(1.0, height * 0.35 / maxf(1, band.y - band.x))
	_fit_size.x = HAND_SIZE.x * mobile_hud_metrics.viewport_size.x / maxf(1, area.size.x)
	return Vector2(band.x, height - band.y)


func _apply_fit() -> void:
	if holdem and holdem.visible:
		_recompute_mobile_hud_metrics()
		_holdem_title()
		holdem.arrange(mobile_hud_metrics)
		return
	super._apply_fit()
	if is_instance_valid(hud) and cards_3d.size() == 5:
		hud.project_markers(env_3d.camera, cards_3d)


func _reset_to_bet_phase() -> void:
	if _result_reported:
		_begin_round()
	begin_match()
	game_phase = "bet"
	_hand_key = ""
	player_hand.clear()
	held_cards.fill(false)
	for card in cards_3d:
		card.setup("A", CardArt2D.SUIT_SPADE, false)
		card.select(false)
	hud.title.text = "♠  %s  ♠" % tr("POKER_HAND_JACKS_BETTER").to_upper()
	set_status(tr("POKER_ADJUST_BET"))
	top_bar.mark_win(false)
	_update_controls()


func _update_controls() -> void:
	var choosing := game_phase == "hold"
	var busy := game_phase == "deal" or game_phase == "draw"
	var can_bet := not busy and not choosing and chips >= STEP
	_picker.enabled = choosing
	if not choosing:
		_picker.cancel_drag()
	set_counter(chips, "SCORE_CHIPS")
	hud.set_stake(current_bet, chips, can_bet)
	btn_bet_minus.visible = not choosing
	btn_bet_plus.visible = not choosing
	btn_bet_minus.disabled = not can_bet or current_bet <= STEP
	btn_bet_plus.disabled = not can_bet or current_bet >= chips
	hud.hold.visible = choosing
	btn_action.disabled = busy or _repeat_locked
	# JogosTapButton decide no fim do gesto. Ignore também o início durante a trava.
	btn_action.mouse_filter = Control.MOUSE_FILTER_IGNORE if btn_action.disabled else Control.MOUSE_FILTER_PASS
	hud.prizes.disabled = busy
	hud.table_button.visible = not choosing and not busy
	match game_phase:
		"bet":
			btn_action.text = tr("POKER_BTN_DEAL")
		"hold":
			var count := held_cards.count(false)
			hud.hold.text = tr("POKER_RELEASE" if count == 0 else "POKER_HOLD_ALL")
			btn_action.text = tr("POKER_BTN_DRAW") % count if count > 0 else tr("POKER_CONFIRM")
		"result":
			btn_action.text = tr("POKER_REFILL")
			if chips >= STEP:
				btn_action.text = "%s · %d" % [tr("POKER_BTN_NEW_ROUND"), current_bet]
		_:
			btn_action.text = tr("POKER_DEALING")


func _on_btn_action_pressed() -> void:
	if btn_action.disabled or hud.sheet.visible or not hud.visible:
		return
	if game_phase == "result":
		if chips < STEP:
			chips = REFILL
			current_bet = STEP
			_reset_to_bet_phase()
			set_status(tr("POKER_FREE_REFILL"))
			return
		_reset_to_bet_phase()
	if game_phase == "bet":
		if current_bet < STEP or current_bet > chips:
			set_status(tr("POKER_NOT_ENOUGH_CHIPS"))
			return
		chips -= current_bet
		deck = Deck.create_standard_52(true)
		deck.shuffle()
		AudioManager.play_shuffle()
		player_hand.cards = deck.draw_many(5)
		_deal(false)
	elif game_phase == "hold":
		for i in 5:
			if not held_cards[i]:
				player_hand.cards[i] = deck.draw()
		_deal(true)


func _deal(exchange: bool) -> void:
	game_phase = "draw" if exchange else "deal"
	_update_controls()
	hud.title.text = tr("POKER_DEALING")
	status_label.text = ""
	var sequence := create_tween()
	for i in 5:
		hud.markers[i].hide()
		cards_3d[i].select(false)
		if held_cards[i]:
			continue
		var card := cards_3d[i]
		card.hide()
		var face := CardTable3D.face_of(player_hand.cards[i])
		card.setup(face[0], face[1], false)
		sequence.tween_callback(_send_card.bind(i))
		sequence.tween_interval(Quality3D.duration(0.065, false))
	if held_cards.has(false):
		sequence.tween_interval(Quality3D.duration(Tokens3D.DUR_NORMAL + Tokens3D.DUR_FAST))
	else:
		sequence.tween_interval(Quality3D.duration(Tokens3D.DUR_FAST))
	sequence.tween_callback(_finish_deal)


func _send_card(i: int) -> void:
	var card := cards_3d[i]
	card.show()
	if Quality3D.reduced_motion():
		card.position = _card_slot(i)
		card.flip(true, 0)
		return
	card.position = Vector3(0, 0.12, -1.05)
	card.rotation_degrees.y = -8
	card.scale = Vector3.ONE * 0.52
	card.deal_to(_card_slot(i), 0, Tokens3D.DUR_NORMAL)
	var reveal := create_tween()
	reveal.tween_property(card, "scale", Vector3.ONE, Tokens3D.DUR_NORMAL)
	reveal.tween_callback(card.flip.bind(true, Tokens3D.DUR_FAST))


func _finish_deal() -> void:
	if _result_reported:
		return
	hud.project_markers(env_3d.camera, cards_3d)
	var result := PokerEvaluator.evaluate(player_hand.get_all())
	_hand_key = result.name
	hud.title.text = tr(_hand_key)
	if result.mult > 0:
		hud.title.text += "   ·   %d×" % result.mult
	AudioManager.play_card_flip()
	if game_phase == "deal":
		game_phase = "hold"
		set_status(tr("POKER_HOLD_HINT"))
	else:
		_evaluate_poker_hand(result)
	_update_controls()


## Arrastar a partir de uma carta já marcada solta o intervalo. Soltar fora
## da mão cancela o gesto. Um toque simples altera só a carta de origem.
func _hold_range(first: int, last: Variant) -> void:
	if game_phase != "hold" or last == null or hud.sheet.visible or rules_panel.is_open():
		return
	var keep := not held_cards[first]
	for i in range(mini(first, last), maxi(first, last) + 1):
		_set_held(i, keep)
	play_click()
	_update_controls()


func _set_held(i: int, held: bool) -> void:
	held_cards[i] = held
	cards_3d[i].select(held)
	hud.markers[i].visible = held


func _on_hold_all_pressed() -> void:
	if game_phase != "hold" or hud.sheet.visible:
		return
	var hold_all := held_cards.has(false)
	for i in 5:
		_set_held(i, hold_all)
	play_click()
	_update_controls()


func _evaluate_poker_hand(result: Dictionary) -> void:
	game_phase = "result"
	held_cards.fill(false)
	var hand_name: String = result.name
	var mult: int = result.mult
	var win_amount := current_bet * mult

	# Cada mao e uma partida. O Poker nunca reportou nenhuma: nao dava XP, nao
	# contava para o placar de fichas e o Royal Flush -- a conquista mais cara
	# do catalogo -- era impossivel de tirar. `hand` leva o nome da mao para o
	# GamificationManager reconhecer o royal flush sem conhecer o poker.
	report_match_result(mult > 0, {
		"score": chips + win_amount,
		"hand": str(hand_name),
		"bet": current_bet,
		"perfect": mult >= 50,
	})

	chips += win_amount
	if mult > 1:
		set_status(tr("POKER_WIN") % win_amount)
		top_bar.mark_win(true)
		env_3d.celebrate_win()
		AudioManager.play_win()
	elif mult == 1:
		set_status(tr("POKER_RETURN_BET"))
		AudioManager.play_chip_drop()
	else:
		set_status("%s · %s %d" % [tr("POKER_NO_WIN"), tr("SCORE_BET"), current_bet])
		AudioManager.play_lose()
	# A próxima aposta nunca pode exceder o saldo depois de uma perda.
	if chips >= STEP:
		current_bet = mini(current_bet, chips)
		_repeat_locked = true
		get_tree().create_timer(0.35, false, false, true).timeout.connect(_unlock_repeat)


func _unlock_repeat() -> void:
	_repeat_locked = false
	if hud.visible:
		_update_controls()


func _set_bet(amount: int) -> void:
	if game_phase not in ["bet", "result"] or chips < STEP or hud.sheet.visible:
		return
	if amount == current_bet or amount < STEP or amount > chips or amount % STEP != 0:
		return
	if game_phase == "result":
		_reset_to_bet_phase()
	current_bet = amount
	AudioManager.play_chip_drop()
	_update_controls()


func _on_btn_bet_minus_pressed() -> void:
	_set_bet(current_bet - STEP)


func _on_btn_bet_plus_pressed() -> void:
	_set_bet(current_bet + STEP)


func _on_prizes_pressed() -> void:
	_picker.cancel_drag()
	play_click()
	if holdem and holdem.visible:
		if holdem.game.finished:
			_show_video()
		return
	hud.show_prizes(current_bet, _hand_key)


func _show_holdem() -> void:
	if game_phase not in ["bet", "result"] or not hud.visible or hud.sheet.visible:
		return
	play_click()
	hud.hide()
	cards_root.hide()
	room.hide()
	_picker.hide()
	top_bar.game_title = tr("HE_TITLE")
	top_bar.mark_win(false)
	hud.prizes.text = tr("HE_VIDEO")
	if not holdem:
		holdem = Holdem.new()
		holdem.started.connect(_start_holdem)
		holdem.changed.connect(_sync_holdem)
		holdem.completed.connect(_finish_holdem)
		add_child(holdem)
		move_child(holdem, top_bar.get_index())
	holdem.show()
	_sync_holdem(holdem.game.seats[0].stack, holdem.game.finished)
	_apply_fit()


func _start_holdem() -> void:
	if _result_reported:
		_begin_round()
	begin_match("ai")
	top_bar.mark_win(false)


func _sync_holdem(stack: int, can_switch: bool) -> void:
	hud.prizes.visible = can_switch
	_holdem_title()
	set_counter(stack, "SCORE_CHIPS")


func _holdem_title() -> void:
	var compact: bool = hud.prizes.visible and get_mobile_hud_metrics().content_rect.size.x < 820
	top_bar.game_title = tr("HE_SHORT_TITLE") if compact else tr("HE_TITLE")


func _finish_holdem(won: bool, details: Dictionary) -> void:
	report_match_result(won, details)
	top_bar.mark_win(won)


func _show_video() -> void:
	holdem.hide()
	hud.show()
	cards_root.show()
	room.show()
	_picker.show()
	top_bar.game_title = tr("HE_VIDEO")
	top_bar.mark_win(game_phase == "result" and PokerEvaluator.PAYOUTS.get(_hand_key, 0) > 1)
	hud.prizes.text = tr("POKER_PAYOUT_TABLE")
	if game_phase == "bet" and _result_reported:
		_begin_round()
		begin_match()
	_update_controls()
	_apply_fit()


func show_rules() -> void:
	if holdem and holdem.visible:
		holdem.process_mode = Node.PROCESS_MODE_DISABLED
	super.show_rules()


func _on_rules_closed(automatic: bool) -> void:
	if holdem:
		holdem.process_mode = Node.PROCESS_MODE_INHERIT
	super._on_rules_closed(automatic)


func voltar_do_aparelho() -> bool:
	if holdem and holdem.visible and holdem._raising and not rules_panel.is_open():
		holdem._cancel_amount()
		return true
	if hud.sheet.visible:
		hud.close_prizes()
		return true
	return super.voltar_do_aparelho()
