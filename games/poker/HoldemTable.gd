extends Control

signal started
signal changed(stack: int, can_switch: bool)
signal completed(won: bool, details: Dictionary)

const Rules := preload("res://games/poker/HoldemRules.gd")
const Bot := preload("res://games/poker/HoldemAI.gd")
const Felt := preload("res://games/poker/HoldemFelt.gd")
const UI := preload("res://core/telas/CasinoUI.gd")
const Hud := preload("res://games/poker/PokerHUD.gd")

var game := Rules.new()
var felt := Felt.new()
var bot := Bot.new()
var row := UIKit.hbox(12)
var raise_row := UIKit.hbox(8)
var slider := HSlider.new()
var deal: Button
var fold: Button
var call_bet: Button
var raise_bet: Button
var confirm: Button
var minus: Button
var plus: Button
var all_in: Button
var _countdown := 0.0
var _initial := 0
var _raising := false
var _waiting := false


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("120d10"))


func _ready() -> void:
	name = "Holdem"
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(felt)
	felt.game = game
	felt.dealt.connect(_next)
	for line in [row, raise_row]:
		line.alignment = BoxContainer.ALIGNMENT_CENTER
		add_child(line)
	deal = _button(row, "Deal", "", _start, 348, true)
	fold = _button(row, "Fold", tr("HE_FOLD"), _play.bind("fold"), 178)
	call_bet = _button(row, "Call", "", _play.bind("call"), 225, true)
	raise_bet = _button(row, "Raise", "", _choose_amount, 214)
	_button(raise_row, "Cancel", tr("HE_CANCEL"), _cancel_amount, 101)
	minus = _button(raise_row, "Minus", "−", func(): slider.value -= 1, 88)
	slider.custom_minimum_size = Vector2(92, 88)
	slider.step = 1
	slider.accessibility_name = tr("HE_RAISE")
	slider.value_changed.connect(_amount_changed)
	raise_row.add_child(slider)
	plus = _button(raise_row, "Plus", "+", func(): slider.value += 1, 88)
	all_in = _button(raise_row, "AllIn", tr("HE_ALL_IN"), func(): slider.value = slider.max_value, 96)
	confirm = _button(raise_row, "Confirm", "", _play.bind("raise"), 163, true)
	_sync()


func _button(line: HBoxContainer, id: String, title: String, action: Callable,
		width: float, primary := false) -> Button:
	var button := UIKit.botao(title)
	button.name = id
	button.custom_minimum_size.x = width
	Hud._style_button(button, primary)
	if line == raise_row:
		button.add_theme_font_size_override("font_size", 26)
	UI.connect_action(button, action)
	line.add_child(button)
	return button


func arrange(metrics: MobileHudMetrics) -> void:
	var body := metrics.content_rect
	felt.position = body.position
	felt.size = body.size
	var foot := metrics.bottom_rect.grow(-12)
	for line in [row, raise_row]:
		line.position = foot.position
		line.size = foot.size
	slider.custom_minimum_size.x = clampf(foot.size.x - 598, 88, 390)


func _start() -> void:
	if not visible or not game.finished:
		return
	if game.table_over():
		game = Rules.new()
		felt.game = game
	_initial = game.seats[0].stack
	if not game.start_hand():
		return
	started.emit()
	AudioManager.play_shuffle()
	felt.distribute()
	_sync()


func _can_act() -> bool:
	return visible and not game.finished and game.actor == 0 and not felt.dealing and not _waiting


func _choose_amount() -> void:
	if not _can_act():
		return
	var legal := game.options()
	if not legal.raise:
		return
	_raising = true
	slider.max_value = legal.maximum
	slider.min_value = legal.minimum
	slider.value = legal.minimum
	_amount_changed(slider.value)
	_sync()


func _amount_changed(amount: float) -> void:
	confirm.text = tr("HE_ALL_IN_AMOUNT") % int(amount) if amount == slider.max_value else tr("HE_TO") % int(amount)
	minus.disabled = amount == slider.min_value
	plus.disabled = amount == slider.max_value
	all_in.disabled = plus.disabled


func _cancel_amount() -> void:
	_raising = false
	_sync()


func _play(move: String) -> void:
	if not _can_act() or _raising != (move == "raise"):
		return
	if not game.act(0, move, int(slider.value)):
		return
	_raising = false
	_after_action(0)


func _after_action(i: int) -> void:
	if game.seats[i].action in ["HE_CHECKED", "HE_FOLDED"]:
		AudioManager.play_click()
	else:
		felt.send_chips(i)
		AudioManager.play_chip_drop()
	# Depois da última aposta ainda mostramos a jogada antes de limpar a rua.
	_next()


func _next() -> void:
	_waiting = game.actor != 0
	_countdown = 0.44 if game.actor < 0 else 0.71
	if game.seats[0].folded:
		_countdown *= 0.4
	_countdown = Quality3D.duration(_countdown)
	_sync()


func _process(delta: float) -> void:
	if not _waiting or not visible:
		return
	_countdown -= delta
	if _countdown > 0:
		return
	_waiting = false
	if game.actor >= 1:
		var i := game.actor
		var choice := bot.decide(i, game.seats[i].hand, game.board, game.options(), DifficultyManager.get_level("poker"))
		game.act(i, choice.move, choice.target)
		_after_action(i)
	elif game.advance():
		if game.finished:
			_finish()
		else:
			felt.distribute()
		_sync()


func _finish() -> void:
	var hero := game.seats[0]
	var won := hero.stack > _initial
	var hand := Rules.Rank.name_key(hero.score) if hero.score >= 0 else ""
	completed.emit(won, {
		"score": hero.stack, "mode": "ai", "hand": hand,
		"bet": hero.paid, "draw": not hero.folded and hero.stack == _initial,
		"perfect": won and hero.stack == Rules.START * Rules.COUNT,
	})
	if won:
		AudioManager.play_win()
	elif hero.stack < _initial:
		AudioManager.play_lose()


func _message() -> String:
	if game.number == 0:
		return tr("HE_READY")
	if game.finished:
		if game.seats[0].stack == Rules.START * Rules.COUNT:
			return tr("HE_DONE")
		var first := game.winners[0]
		var result := tr("HE_UNCALLED")
		if game.showdown:
			result = tr(Rules.Rank.name_key(game.seats[first].score))
		if game.winners.size() == 1:
			return "%s   +%d   ·   %s" % [tr(Felt.NAMES[first]), game.seats[first].prize, result]
		var names := PackedStringArray()
		var split := true
		for i in game.winners:
			names.append("%s +%d" % [tr(Felt.NAMES[i]), game.seats[i].prize])
			if game.seats[i].score != game.seats[first].score:
				split = false
		return "%s   ·   %s" % [tr("HE_SPLIT" if split else "HE_SIDE"), "   ".join(names)]
	if felt.dealing or game.actor < 0:
		return tr("POKER_DEALING")
	if game.actor != 0:
		return tr("HE_THINKING") % Felt.NAMES[game.actor]
	var text := tr("HE_TURN")
	if game.board.size() >= 3:
		text += "   ·   " + tr(Rules.Rank.name_key(Rules.Rank.score(game.seats[0].hand + game.board)))
	return text


func _sync() -> void:
	row.visible = not _raising
	raise_row.visible = _raising
	deal.visible = game.finished
	deal.text = tr("HE_NEW" if game.table_over() else ("HE_NEXT" if game.number else "POKER_BTN_DEAL"))
	for button in [fold, call_bet, raise_bet]:
		button.visible = not game.finished
		button.disabled = not _can_act()
	call_bet.text = tr("HE_CHECK")
	raise_bet.text = tr("HE_RAISE" if game.price else "HE_BET_VERB")
	if _can_act():
		var legal := game.options()
		raise_bet.disabled = not legal.raise
		if legal.cost > 0:
			call_bet.text = tr("HE_ALL_IN_AMOUNT") % legal.cost if legal.cost == game.seats[0].stack else tr("HE_CALL") % legal.cost
	felt.message = _message()
	felt.queue_redraw()
	changed.emit(game.seats[0].stack, game.finished)
