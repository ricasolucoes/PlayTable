extends Control

signal started
signal changed(stack: int)
signal completed(won: bool, details: Dictionary)

const Rules := preload("res://games/poker/HoldemRules.gd")
const Bot := preload("res://games/poker/HoldemAI.gd")
const Felt := preload("res://games/poker/HoldemFelt.gd")
const UI := preload("res://core/telas/CasinoUI.gd")
## A partida em rede acaba nesta mão, se ninguém levar tudo antes.
const NET_HANDS := 10
## Segundos com o resultado da mão na mesa antes da próxima.
const NET_PAUSE := 4.0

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
## Cadeira de quem está no aparelho. Fora da rede, sempre a 0.
var me := 0
var online := false
var chairs: SeatTable
var sync: MatchSync
var _owner: BaseGame
var _local: Rules
var _pause := 0.0
var _closed := false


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
	TableStyle.style_button(button, primary)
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
	if online or not visible or not game.finished:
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


# ------------------------------------------------------------ partida em rede

## A mesa é a mesma em todos os aparelhos, cadeira por cadeira; só o desenho
## gira. A mesa contra a máquina fica guardada e volta quando a rede acaba.
func start_online(owner_game: BaseGame) -> void:
	if not online:
		_local = game
	online = true
	_owner = owner_game
	chairs = SeatTable.for_game(owner_game, Rules.COUNT)
	sync = MatchSync.new(owner_game, chairs)
	sync.start()
	me = chairs.local_index()
	game = Rules.new()
	game.limit = NET_HANDS
	felt.game = game
	felt.me = me
	felt.clear()
	_closed = false
	_name_people()
	_deal_online()


func leave_online() -> void:
	if not online:
		return
	close_online()
	online = false
	me = 0
	game = _local
	felt.game = game
	felt.me = 0
	felt.people = {}
	felt.clear()
	_sync()


## Nada mais entra nem sai: a partida acabou ou a conexão caiu.
func close_online() -> void:
	_closed = true
	_waiting = false
	_raising = false
	sync.stop()
	_sync()


func _name_people() -> void:
	felt.people = {}
	for i in Rules.COUNT:
		if chairs.is_remote(i):
			felt.people[i] = _owner.net_name(i + 1)


func _deal_online() -> void:
	_raising = false
	_waiting = false
	_countdown = 0.0
	_initial = game.seats[me].stack
	game.start_hand(sync.rng)
	AudioManager.play_shuffle()
	felt.distribute()
	_sync()


## Enquanto a mesa distribui, vira a rua ou mostra a última ação, a próxima
## jogada espera na fila.
func busy() -> bool:
	return online and not _closed and (felt.dealing or (not game.finished and game.actor < 0)
		or (_waiting and _countdown > 0))


func receive(payload: Dictionary) -> void:
	if not online or _closed or busy() or not payload.get("seat") is int:
		return
	var act := sync.accept(payload)
	if act.is_empty():
		return
	var seat: int = act["seat"]
	var action: Dictionary = act["a"]
	if action.has("next"):
		# Só quem abriu a sala chama a próxima mão, e uma vez por mão.
		if seat == chairs.host and action["next"] is int and action["next"] == game.number + 1 \
				and game.finished and not game.table_over():
			_deal_online()
		return
	var move: Variant = action.get("move")
	var target: Variant = action.get("to")
	if move is String and target is int and game.act(seat, move, target):
		_after_action(seat)


func player_left(seat: int) -> void:
	if not online or _closed:
		return
	chairs.seat_left(seat)
	_name_people()
	_sync()


func _between_hands(delta: float) -> void:
	_pause -= delta
	if _pause > 0:
		return
	if game.table_over():
		_finish_online()
	elif chairs.is_host() or not chairs.online():
		sync.send(me, {"next": game.number + 1})
		_deal_online()


func _finish_online() -> void:
	close_online()
	var top := game.leaders()
	var draw := top.size() > 1
	var won := not draw and top[0] == me
	var message := tr("RESULT_YOU_WIN")
	if draw:
		message = "%s   %s" % [tr("DRAW_TITLE"), ", ".join(top.map(felt.seat_name))]
	elif not won:
		message = tr("NET_OPPONENT_WINS") % felt.seat_name(top[0])
	felt.message = message
	felt.queue_redraw()
	_owner.finish_game(message, won,
		{"mode": "online", "draw": draw and top.has(me), "score": game.seats[me].stack})


func _can_act() -> bool:
	return visible and not _closed and not game.finished and game.actor == me and not felt.dealing and not _waiting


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
	var target := int(slider.value)
	if not game.act(me, move, target):
		return
	if online:
		sync.send(me, {"move": move, "to": target})
	_raising = false
	_after_action(me)


func _after_action(i: int) -> void:
	felt.show_action(i)
	_next()


func _next() -> void:
	_waiting = game.actor != me
	_countdown = 0.44 if game.actor < 0 else 0.71
	if game.seats[me].folded:
		_countdown *= 0.4
	_countdown = maxf(Quality3D.duration(_countdown), felt.turn_started())
	_sync()


func _process(delta: float) -> void:
	if online and not _closed and game.finished:
		_between_hands(delta)
		return
	if not _waiting or not visible:
		return
	_countdown -= delta
	if _countdown > 0:
		return
	# Outra pessoa, ou a máquina calculada em outro aparelho: a jogada vem pela rede.
	if online and game.actor >= 0 and not chairs.ai_runs_here(game.actor):
		return
	_waiting = false
	if game.actor >= 0:
		var i := game.actor
		var choice := bot.decide(i, game.seats[i].hand, game.board, game.options(), DifficultyManager.get_level("poker"))
		if game.act(i, choice.move, choice.target) and online:
			sync.send(i, {"move": choice.move, "to": choice.target})
		_after_action(i)
	elif game.advance():
		if game.finished:
			_finish()
		else:
			felt.distribute()
		_sync()


func _finish() -> void:
	felt.show_result()
	if online:
		_pause = NET_PAUSE
		return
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
		if game.seats[me].stack == Rules.START * Rules.COUNT:
			return tr("HE_DONE")
		var first := game.winners[0]
		var result := tr("HE_UNCALLED")
		if game.showdown:
			result = tr(Rules.Rank.name_key(game.seats[first].score))
		if game.winners.size() == 1:
			return "%s   +%d   ·   %s" % [felt.seat_name(first), game.seats[first].prize, result]
		var names := PackedStringArray()
		var split := true
		for i in game.winners:
			names.append("%s +%d" % [felt.seat_name(i), game.seats[i].prize])
			if game.seats[i].score != game.seats[first].score:
				split = false
		return "%s   ·   %s" % [tr("HE_SPLIT" if split else "HE_SIDE"), "   ".join(names)]
	if felt.dealing or game.actor < 0:
		var dealing := tr("POKER_DEALING")
		return "%s   ·   %d/%d" % [dealing, game.number, game.limit] if online else dealing
	if game.actor != me:
		return tr("NET_THEIR_TURN" if online else "HE_THINKING") % felt.seat_name(game.actor)
	var text := tr("NET_YOUR_TURN" if online else "HE_TURN")
	if game.board.size() >= 3:
		text += "   ·   " + tr(Rules.Rank.name_key(Rules.Rank.score(game.seats[me].hand + game.board)))
	return text


func _sync() -> void:
	row.visible = not _raising
	raise_row.visible = _raising
	deal.visible = game.finished and not online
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
			call_bet.text = tr("HE_ALL_IN_AMOUNT") % legal.cost if legal.cost == game.seats[me].stack else tr("HE_CALL") % legal.cost
	felt.message = _message()
	felt.queue_redraw()
	changed.emit(game.seats[me].stack)
