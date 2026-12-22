extends "res://shared/social/party/PartyScreen.gd"

## Três mãos fechadas em volta da mesa. Depois do último palpite elas abrem uma
## a uma e a soma corre até o total.
const HAND := preload("res://games/purrinha/Hand.gd")
const REVEAL_SECONDS := 1.0
## Pele e manga de cada retrato do elenco; a primeira é a sua.
const LOOKS := [
	[Color("dcaa82"), Color("3a3f4c")], [Color("f0c6a4"), Color("5e2440")], [Color("a06a48"), Color("27304f")],
	[Color("f0c09c"), Color("174a37")], [Color("dfa680"), Color("5c2528")],
]

var _names: Array[String] = []
var _seats: Array[TableSeat] = []
var _hands: Array = []
var _tags: Array = []
var _sum: Tag
var _me: Tag
var _message: Label
var _panel: PanelContainer
var _choices: GridContainer
var _next_box: Control
## A última cena desenhada, para animar só o que mudou.
var _scene := ""


## Uma placa pequena: título em cima, número embaixo.
class Tag extends "res://shared/social/truco/TrucoPlates.gd".Plate:
	var title := ""
	var value := ""
	var foot := ""
	var ink := TableStyle.CREAM
	var rim := TableStyle.BRASS

	func show_value(next: String) -> void:
		if next != value and value != "":
			pulse()
		value = next
		accessibility_name = "%s %s %s" % [title, value, foot]
		queue_redraw()

	func _draw() -> void:
		draw_style_box(TableStyle.plate(TableStyle.NIGHT, rim, 14), Rect2(Vector2.ZERO, size))
		var px := clampf(size.y * 0.22, 20, 26)
		var room := size.x - 14
		PLATES.Ink.line(self, title, size * Vector2(0.5, 0.21), room, px, TableStyle.MUTED)
		PLATES.Ink.line(self, value, size * Vector2(0.5, 0.52 if foot else 0.64), room, size.y * (0.40 if foot else 0.50), ink)
		if foot:
			PLATES.Ink.line(self, foot, size * Vector2(0.5, 0.84), room, px, TableStyle.GOLD)


## Os palitos que a escolha esconde, deitados no botão.
class Bundle extends Control:
	var count := 0
	var faded := false

	func _init() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var tall := size.y * 0.42
		var wide := maxf(6.0, tall * 0.11)
		for i in count:
			var x := size.x * 0.5 + (i - (count - 1) * 0.5) * wide * 2.9
			var y := size.y * 0.32 - tall * 0.5
			draw_line(Vector2(x, y + tall), Vector2(x, y + wide), Color("ecc078"), wide, true)
			draw_circle(Vector2(x, y + wide * 0.6), wide * 0.85, Color("c0342a"), true, -1, true)


func rules() -> String:
	return local_text(
		"Cada participante começa com três palitos. Esconda de zero até o que resta na sua mão. Na sua vez, diga o total escondido pelas três pessoas. Os palpites não podem se repetir. Quem acerta descarta um palito. A primeira pessoa a zerar vence. A ordem dos palpites muda a cada rodada.",
		"Each player starts with three sticks. Hide any number of yours, including zero. On your turn guess the total hidden by all three players. Guesses must be unique. A correct guess discards one stick. First to zero wins. The starting player rotates.",
		"Cada participante tiene tres palitos. Esconde de cero a los que te queden. En tu turno, adivina el total que esconden las tres personas. No se pueden repetir los números. Quien acierta descarta un palito. Gana quien llegue a cero. El turno inicial rota."
	)


func _start() -> void:
	_names.assign(people())
	_make_board()
	var cast := _personas(_names.slice(1))
	for i in 3:
		_seats.append(null if i == 0 else _new_seat(_names[i], cast[i - 1]))
		if i:
			_add(_seats[i])
	for i in 3:
		var look: Array = LOOKS[0 if i == 0 else int(cast[i - 1])]
		_hands.append(_add(HAND.new(1.0 if i == 0 else -1.0, look[0], look[1])))
		_tags.append(_add(Tag.new()))
	_sum = _add(Tag.new())
	_sum.name = "Sum"
	_me = _add(Tag.new())
	_message = _add(_status_plate())
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", ART.band())
	_add(_panel)
	_choices = GridContainer.new()
	_choices.add_theme_constant_override("h_separation", 8)
	_choices.add_theme_constant_override("v_separation", 8)
	_panel.add_child(_choices)
	_next_box = _add(UIKit.vbox(0))
	_next_box.mouse_filter = MOUSE_FILTER_IGNORE
	_place()
	_render()


## Adversários no alto com a mão à frente, a sua embaixo, a soma no centro.
func _place() -> void:
	if _next_box == null or _board.size.x < 1.0:
		return
	var area := _board.size
	var controls: Rect2
	if _is_wide():
		var side := clampf(area.x * 0.36, 392.0, 440.0)
		var left := area.x - side - 20.0
		var chair := clampf(left * 0.23, 112.0, 180.0)
		var top := minf(area.y * 0.50, chair + 70.0)
		var fist := minf(left * 0.27, top)
		for i in [1, 2]:
			var x := 0.0 if i == 1 else left - chair
			_sit(_seats[i], Rect2(x, 0, chair, top))
			var hand_x := chair + 2 if i == 1 else left - chair - fist - 2
			put(_hands[i], Rect2(hand_x, top - fist + 22, fist, fist))
			put(_tags[i], Rect2(x + (chair - 130) * 0.5, top + 12, 130, 84))
		var low := area.y - top - 24.0
		put(_hands[0], Rect2(left * 0.5 - low * 0.55, top + 24, low * 1.1, low))
		put(_sum, Rect2(0, area.y - 120, clampf(left * 0.26, 136, 200), 120))
		put(_me, Rect2(left - 130, area.y - 74, 130, 74))
		put(_tags[0], Rect2(left - 130, area.y - 166, 130, 84))
		controls = Rect2(area.x - side, 96, side, area.y - 96)
		put(_message, Rect2(area.x - side, 0, side, 84))
	else:
		controls = Rect2(0, area.y - 222, area.x, 222)
		put(_message, Rect2(0, area.y - 222 - 88, area.x, 78))
		var free := area.y - 222.0 - 98.0
		var top := free * 0.33
		var middle := free * 0.31
		var low := free - top - middle
		var chair := minf(area.x * 0.31, top - TableSeat.PLATE * 0.62)
		for i in [1, 2]:
			_sit(_seats[i], Rect2(0.0 if i == 1 else area.x - chair, 0, chair, top))
			put(_tags[i], Rect2(chair + 8 if i == 1 else area.x - chair - 116, top - 88, 108, 84))
			var wide := area.x * 0.37
			put(_hands[i], Rect2(0.0 if i == 1 else area.x - wide, top - 2, wide, middle + 44))
		put(_hands[0], Rect2(area.x * 0.24, top + middle - 34, area.x * 0.52, low + 54))
		var tall := clampf(middle * 0.62, 96.0, 150.0)
		put(_sum, Rect2(area.x * 0.37, top + (middle - tall) * 0.5, area.x * 0.26, tall))
		put(_me, Rect2(0, free - 86, area.x * 0.27, 78))
		put(_tags[0], Rect2(area.x * 0.73, free - 92, area.x * 0.27, 84))
	put(_panel, controls)
	put(_next_box, Rect2(controls.position + Vector2(0, (controls.size.y - 94) * (0.0 if _is_wide() else 0.5)), Vector2(controls.size.x, 94)))
	_columns()


func _columns() -> void:
	var count := _choices.get_child_count()
	if _is_wide():
		_choices.columns = 2 if count <= 4 else 3
	else:
		_choices.columns = clampi(count, 1, 5)


func _redraw(_action: String, _mine: bool) -> void:
	WalletService.play_effect("piece_place" if state.revealed else "click")
	_render()


func _render() -> void:
	_names.assign(people())
	for box in [_choices, _next_box]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
	var hiding: bool = state.own == null
	var scene := "%d/%s" % [state.round, "open" if state.revealed else "hide" if hiding else "guess"]
	var fresh := scene != _scene
	var moving := fresh and _scene != "" and _animated()
	_scene = scene
	for i in 3:
		_player(i, moving)
	_panel.visible = not state.revealed
	if state.revealed:
		_show_total(moving, fresh)
		return
	_sum.title = local_text("Rodada", "Round", "Ronda")
	_sum.foot = ""
	_sum.ink = TableStyle.GOLD
	_sum.show_value(str(int(state.round)))
	# Quem já escondeu espera os outros; quem não está na vez espera falarem.
	var my_turn: bool = hiding or state.turn == 0
	_message.text = (local_text("Quantos palitos vai esconder?", "How many sticks will you hide?",
		"¿Cuántos palitos vas a esconder?") + "\n" + local_text("Primeiro palpite de %s", "First guess by %s",
		"Primer turno de %s") % _names[int(state.first)]) if hiding else local_text(
			"Você escondeu %d\nTotal possível de %d a %d", "You hid %d\nPossible total from %d to %d",
			"Escondiste %d\nTotal posible de %d a %d") % [state.own, state.own, state.own + state.left[1] + state.left[2]]
	if not my_turn:
		_message.text = local_text("Você escondeu %d", "You hid %d", "Escondiste %d") % state.own + "\n" + (
			tr("NET_THEIR_TURN") % _names[int(state.turn)] if state.turn != null else
			local_text("Esperando os outros esconderem", "Waiting for the others to hide", "Esperando a que los demás escondan"))
	var count := int(state.left[0]) + 1 if hiding else int(state.left[0] + state.left[1] + state.left[2]) + 1
	for n in count:
		var action := "hide" if hiding else "guess"
		var possible: bool = hiding or (n >= state.own and n <= state.own + state.left[1] + state.left[2])
		var pick := button(str(n), _act.bind("%s/%d" % [action, n]))
		pick.custom_minimum_size.y = UIKit.TOQUE_MIN
		pick.size_flags_vertical = SIZE_EXPAND_FILL
		pick.name = "%s%d" % [action, n]
		pick.disabled = not my_turn or state.guesses.has(n) or state.guesses.has(float(n))
		pick.add_theme_font_size_override("font_size", 38)
		if not possible:
			pick.modulate = Color(1, 1, 1, 0.55)
		_choices.add_child(UIKit.expandir(pick))
		if hiding and n > 0:
			var bundle := Bundle.new()
			bundle.count = n
			pick.add_child(bundle)
			bundle.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
			for key in ["normal", "hover", "pressed"]:
				var style := pick.get_theme_stylebox(key).duplicate() as StyleBoxFlat
				style.content_margin_top = 70
				pick.add_theme_stylebox_override(key, style)
	_columns()


func _player(i: int, moving: bool) -> void:
	var left := local_text("%d palitos", "%d sticks", "%d palitos") % state.left[i]
	if int(state.left[i]) == 1:
		left = local_text("1 palito", "1 stick", "1 palito")
	var won: bool = state.revealed and state.winner == i
	if i:
		_seats[i].title = _names[i]
		_seats[i].caption = left
		_seats[i].active = state.turn == i and not state.revealed
		if not state.revealed:
			_seats[i].winner = false
	else:
		_me.title = _names[0]
		_me.ink = TableStyle.GOLD
		_me.show_value(left)
	var tag: Tag = _tags[i]
	tag.visible = state.guesses[i] != null
	tag.title = local_text("Palpite", "Guess", "Número")
	tag.rim = TableStyle.GREEN if won else TableStyle.BRASS
	tag.ink = TableStyle.GREEN if won else TableStyle.CREAM
	tag.show_value("–" if state.guesses[i] == null else str(int(state.guesses[i])))
	# Antes de esconder, a mão aberta mostra os palitos que a pessoa ainda tem.
	if state.revealed:
		_hands[i].turn_to(1.0, int(state.hidden[i]), moving, _order(i) * 0.24)
	elif state.ready[i]:
		_hands[i].turn_to(0.0, 0, moving)
	else:
		_hands[i].turn_to(1.0, int(state.left[i]), moving)
	_hands[i].accessibility_name = _names[i] + (" %d" % state.hidden[i] if state.revealed else "")


## As mãos abrem na ordem dos palpites.
func _order(i: int) -> int:
	return (i - int(state.first) + 3) % 3


func _show_total(moving: bool, fresh: bool) -> void:
	_sum.title = local_text("Soma", "Sum", "Suma")
	_sum.ink = TableStyle.CREAM
	var total := int(state.total)
	if moving:
		var running := _sum.create_tween()
		var so_far := 0
		var parts := PackedStringArray()
		_sum.foot = " "
		_sum.show_value("0")
		for step in 3:
			var i := (int(state.first) + step) % 3
			so_far += int(state.hidden[i])
			parts.append(str(int(state.hidden[i])))
			running.tween_interval(0.30 if step == 0 else 0.24)
			running.tween_callback(_count.bind(so_far, " + ".join(parts)))
	else:
		_sum.foot = " + ".join(range(3).map(func(step: int) -> String:
			return str(int(state.hidden[(int(state.first) + step) % 3]))))
		_sum.show_value(str(total))
	if fresh:
		for i in [1, 2]:
			_seats[i].react(1 if state.winner == i else (0 if state.winner == null else -1), 0.75 if moving else 0.0)
	_message.text = local_text("Total de palitos: %d", "Total sticks: %d", "Total de palitos: %d") % total + "\n"
	if state.winner == null:
		_message.text += local_text("Ninguém acertou", "No correct guess", "Nadie acertó")
	else:
		_message.text += _names[int(state.winner)] + "  ·  " + (
			local_text("Vitória!", "Winner!", "¡Victoria!") if state.finished else
			local_text("Acerto!  −1 palito", "Correct!  −1 stick", "¡Acierto!  −1 palito"))
	if moving:
		_message.modulate.a = 0.0
		_message.create_tween().tween_property(_message, "modulate:a", 1.0, 0.15).set_delay(0.85)
	else:
		_message.modulate.a = 1.0
	var caption := local_text("Jogar de novo", "Play again", "Jugar de nuevo") if state.finished else (
		local_text("Próxima rodada", "Next round", "Siguiente ronda"))
	var next := button(caption, _act.bind("next"), true)
	next.name = "Next"
	_next_box.add_child(next)
	if moving:
		next.disabled = true
		next.create_tween().tween_property(next, "disabled", false, 0.0).set_delay(REVEAL_SECONDS)


func _count(value: int, line: String) -> void:
	_sum.foot = line
	_sum.show_value(str(value))
	_sum.pulse()


func _act(action: String) -> void:
	if state.finished:
		restart()
	elif not play(action):
		return
	WalletService.play_effect("piece_place" if state.revealed else "click")
	_render()
