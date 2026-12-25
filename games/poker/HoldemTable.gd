extends Control

signal started
signal changed(stack: int)
signal completed(won: bool, details: Dictionary)
## O painel de valor abriu ou fechou: a faixa de baixo muda de altura.
signal controls_resized

const Rules := preload("res://games/poker/HoldemRules.gd")
const Bot := preload("res://games/poker/HoldemAI.gd")
const Felt := preload("res://games/poker/HoldemFelt.gd")
const UI := preload("res://core/telas/CasinoUI.gd")
## A partida em rede acaba nesta mão, se ninguém levar tudo antes.
const NET_HANDS := 10
## Segundos com o resultado da mão na mesa antes da próxima.
const NET_PAUSE := 4.0
const LINE := 88.0
const GAP := 10.0
## Segundos segurando − ou + até o valor começar a correr.
const HOLD := 0.4

var game := Rules.new()
var felt := Felt.new()
var bot := Bot.new()
var row := UIKit.hbox(12)
var raise_row := UIKit.vbox(roundi(GAP))
var presets: Array[Button] = []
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
var _amounts: Array[int] = []
var _dragging := false
var _held: Button
var _hold_time := 0.0
var _hold_steps := 0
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
	var shortcuts := UIKit.hbox(8)
	var ruler := UIKit.hbox(8)
	raise_row.add_child(shortcuts)
	raise_row.add_child(ruler)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	for line in [row, raise_row]:
		add_child(line)
	deal = _button(row, "Deal", "", _start, 348, true)
	fold = _button(row, "Fold", tr("HE_FOLD"), _play.bind("fold"), 160)
	call_bet = _button(row, "Call", "", _play.bind("call"), 212, true)
	raise_bet = _button(row, "Raise", "", _choose_amount, 292)
	confirm = _button(row, "Confirm", "", _play.bind("raise"), 292, true)
	confirm.add_theme_font_size_override("font_size", 28)
	# Os dois ocupam o mesmo lugar: um toque duplo em Apostar não pode confirmar.
	raise_bet.tap_group = row
	confirm.tap_group = row
	UIKit.expandir(_button(shortcuts, "Cancel", tr("HE_CANCEL"), _cancel_amount, LINE))
	for i in 3:
		presets.append(_button(shortcuts, "Preset%d" % i, "", _pick.bind(i), LINE))
	all_in = _button(shortcuts, "AllIn", "", func(): slider.value = slider.max_value, LINE)
	for button in presets + [all_in]:
		UIKit.expandir(button)
	minus = _button(ruler, "Minus", "−", _step.bind(-1), LINE)
	UIKit.expandir(slider)
	slider.custom_minimum_size = Vector2(LINE, LINE)
	_style_slider()
	slider.step = 1
	slider.accessibility_name = tr("HE_RAISE")
	slider.value_changed.connect(_amount_changed)
	slider.drag_started.connect(func(): _dragging = true)
	slider.drag_ended.connect(func(_changed: bool): _dragging = false)
	ruler.add_child(slider)
	plus = _button(ruler, "Plus", "+", _step.bind(1), LINE)
	for button in [minus, plus]:
		button.button_down.connect(_hold.bind(button))
		button.button_up.connect(_hold.bind(null))
		button.add_theme_font_size_override("font_size", 40)
	_sync()


func _button(line: HBoxContainer, id: String, title: String, action: Callable,
		width: float, primary := false) -> Button:
	var button := UIKit.botao(title)
	button.name = id
	button.custom_minimum_size.x = width
	TableStyle.style_button(button, primary)
	if line != row:
		button.add_theme_font_size_override("font_size", 24)
	UI.connect_action(button, action)
	line.add_child(button)
	return button


## Trilho e pino do tamanho do dedo; os do tema padrão somem no telefone.
func _style_slider() -> void:
	for part in ["slider", "grabber_area", "grabber_area_highlight"]:
		var track := StyleBoxFlat.new()
		track.bg_color = Color("3a2a2c") if part == "slider" else TableStyle.BRASS
		track.set_corner_radius_all(7)
		track.content_margin_top = 7
		track.content_margin_bottom = 7
		slider.add_theme_stylebox_override(part, track)
	var disc := Gradient.new()
	disc.set_color(0, TableStyle.GOLD)
	disc.set_color(1, Color(TableStyle.GOLD, 0))
	disc.set_offset(0, 0.93)
	var pin := GradientTexture2D.new()
	pin.gradient = disc
	pin.fill = GradientTexture2D.FILL_RADIAL
	pin.fill_from = Vector2(0.5, 0.5)
	pin.fill_to = Vector2(1, 0.5)
	pin.width = 48
	pin.height = 48
	for state in ["grabber", "grabber_highlight", "grabber_disabled"]:
		slider.add_theme_icon_override(state, pin)


func arrange(metrics: MobileHudMetrics) -> void:
	var body := metrics.content_rect
	felt.position = body.position
	felt.size = body.size
	var foot := metrics.bottom_rect.grow(-12)
	row.position = Vector2(foot.position.x, foot.end.y - LINE)
	row.size = Vector2(foot.size.x, LINE)
	var width := minf(foot.size.x, 860)
	raise_row.position = Vector2(foot.get_center().x - width * 0.5, foot.position.y)
	raise_row.size = Vector2(width, LINE * 2 + GAP)


## Altura que os comandos pedem à faixa de baixo.
func controls_height() -> float:
	return LINE * 3 + GAP * 2 if _raising else LINE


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
	_pause = 0.0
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


## Enquanto a mesa distribui, vira a rua, mostra a última ação ou o resultado da
## mão, o que chega espera na fila: o relógio do anfitrião não apressa este.
func busy() -> bool:
	return online and not _closed and (felt.dealing or (not game.finished and game.actor < 0)
		or (_waiting and _countdown > 0) or (game.finished and _pause > 0))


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
	_dragging = false
	# O Range recusa um máximo abaixo do mínimo que ficou da aposta anterior.
	slider.min_value = 0
	slider.max_value = legal.maximum
	slider.min_value = legal.minimum
	var opening := _suggest(legal)
	slider.value = opening
	_raising = true
	_amount_changed(slider.value)
	_sync()


## Valores dos atalhos e o de abertura: 3× a aposta antes do flop, meio pote depois.
func _suggest(legal: Dictionary) -> int:
	var preflop := game.board.is_empty()
	var opening: int = legal.minimum
	_amounts.clear()
	for i in presets.size():
		var amount: int
		var title: String
		if preflop:
			amount = legal.price * (i + 2)
			title = "%d×" % (i + 2)
		else:
			# Num aumento, o pote já conta o que falta pagar.
			amount = legal.price + roundi((legal.pot + legal.cost) * [1.0 / 3.0, 0.5, 1.0][i])
			title = tr("HE_POT") if i == 2 else "%s %s" % [["⅓", "½"][i], tr("HE_POT").to_lower()]
		var fits: bool = amount >= legal.minimum and amount < legal.maximum and not _amounts.has(amount)
		if fits and i == 1:
			opening = amount
		_amounts.append(amount if fits else -1)
		presets[i].visible = fits
		presets[i].text = "%s\n%d" % [title, amount]
		presets[i].accessibility_name = "%s, %d" % [title, amount]
	all_in.text = "%s\n%d" % [tr("HE_ALL_IN"), legal.maximum]
	all_in.accessibility_name = tr("HE_ALL_IN_AMOUNT") % legal.maximum
	return opening


func _pick(i: int) -> void:
	slider.value = _amounts[i]


func _step(direction: int) -> void:
	# Quem segurou já andou; soltar o botão não soma mais um passo.
	if _hold_steps > 0:
		_hold_steps = 0
		return
	slider.value += direction * Rules.BB


func _hold(button: Button) -> void:
	_held = button
	_hold_time = 0.0
	if button != null:
		_hold_steps = 0


func _repeat_step(delta: float) -> void:
	if _held == null:
		return
	if not _raising or _held.disabled:
		_held = null
		return
	_hold_time += delta
	while _hold_time >= HOLD:
		_hold_time -= 0.1 if _hold_steps < 8 else 0.04
		_hold_steps += 1
		slider.value += Rules.BB if _held == plus else -Rules.BB


## Arrastando, o valor encaixa no atalho mais próximo.
func _snapped(amount: int) -> int:
	var reach := maxi(1, roundi((slider.max_value - slider.min_value) * 0.025))
	var best := amount
	for target in _amounts + [int(slider.max_value)]:
		if target >= 0 and absi(target - amount) <= reach:
			reach = absi(target - amount)
			best = target
	return best


func _amount_changed(amount: float) -> void:
	if not _raising:
		return
	if _dragging:
		var target := _snapped(int(amount))
		if target != int(amount):
			slider.value = target
			return
	var total := int(amount)
	if total == int(slider.max_value):
		confirm.text = tr("HE_ALL_IN_AMOUNT") % total
	elif game.price:
		confirm.text = "%s\n%s" % [tr("HE_RAISE"), tr("HE_TO") % total]
	else:
		confirm.text = "%s %d" % [tr("HE_BET_VERB"), total]
	confirm.accessibility_name = confirm.text.replace("\n", ", ")
	minus.disabled = amount == slider.min_value
	plus.disabled = amount == slider.max_value
	for i in presets.size():
		_mark(presets[i], _amounts[i] == total)
	_mark(all_in, plus.disabled)
	felt.message = _message()
	felt.queue_redraw()


func _mark(button: Button, on: bool) -> void:
	var style := TableStyle.plate(Color("603025") if on else TableStyle.BUTTON,
		TableStyle.GOLD if on else TableStyle.BRASS, 20)
	style.border_width_bottom = 5
	button.add_theme_stylebox_override("normal", style)


func _cancel_amount() -> void:
	_raising = false
	_sync()


func _play(move: String) -> void:
	if not _can_act() or (move == "raise" and not _raising):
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
	_repeat_step(delta)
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
	if _raising:
		# Fichas de agora e as que sobram se este valor for confirmado.
		var seat := game.seats[me]
		return "%s   ·   %s  %d → %d" % [text, tr("SCORE_CHIPS"), seat.stack,
			seat.stack + seat.bet - int(slider.value)]
	if game.board.size() >= 3:
		text += "   ·   " + tr(Rules.Rank.name_key(Rules.Rank.score(game.seats[me].hand + game.board)))
	return text


func _sync() -> void:
	var resized := raise_row.visible != _raising
	raise_row.visible = _raising
	deal.visible = game.finished and not online
	deal.text = tr("HE_NEW" if game.table_over() else ("HE_NEXT" if game.number else "POKER_BTN_DEAL"))
	for button in [fold, call_bet, raise_bet]:
		button.visible = not game.finished
		button.disabled = not _can_act()
	raise_bet.visible = raise_bet.visible and not _raising
	confirm.visible = _raising
	if resized:
		# Só um botão em destaque por vez.
		TableStyle.style_button(call_bet, not _raising)
		controls_resized.emit()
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
