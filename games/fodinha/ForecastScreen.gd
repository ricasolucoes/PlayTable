extends "res://shared/social/CardScreen.gd"

## Fodinha em mesa cheia. A regra é toda do motor: esta tela lê a vista em
## `ForecastReading`, entrega o que mudou para `ForecastTable` animar e cuida da
## mão e dos botões.

const READING := preload("res://games/fodinha/ForecastReading.gd")
const TABLE := preload("res://games/fodinha/ForecastTable.gd")
const CARD := preload("res://shared/social/truco/TrucoCard.gd")
const TRUCO := preload("res://shared/social/TrucoScreen.gd")
const FELT := TableRoom.FELT_TEAL

var view: READING
var _table_view: TABLE
var _hand_box: Control
var _action_box: VBoxContainer
var _origin := Transform2D.IDENTITY
var _hand_poses: Array[Transform2D] = []
var _played := -1
var _fades := {}
var _old_msaa := Viewport.MSAA_DISABLED


func _start() -> void:
	_safe.hide()
	room.set_felt(FELT)
	_old_msaa = get_viewport().msaa_2d
	get_viewport().msaa_2d = Viewport.MSAA_4X
	_table_view = TABLE.new()
	_table_view.name = "Table"
	_table_view.phrase = _text
	_table_view.local = local_text
	_hand_box = Control.new()
	_hand_box.name = "Hand"
	_hand_box.mouse_filter = MOUSE_FILTER_IGNORE
	_action_box = UIKit.vbox(GAP)
	_action_box.name = "Actions"
	_action_box.alignment = BoxContainer.ALIGNMENT_CENTER
	for part: Control in [_table_view, _hand_box, _action_box]:
		add_child(part)
		move_child(part, top_bar.get_index())
	add_child(_drag)
	_drag.tap_group = self
	_drag.tapped.connect(act)
	_drag.moved.connect(func(_id: Variant, at: Vector2) -> void: _table_view.aiming = _is_on_table(at))
	_drag.dropped.connect(_drop_card)
	_drag.canceled.connect(func() -> void: _table_view.aiming = false)
	resized.connect(_layout)
	top_bar.layout_changed.connect(func(_metrics: MobileHudMetrics) -> void: _layout())
	_refresh("deal")


func _exit_tree() -> void:
	super._exit_tree()
	if _table_view:
		get_viewport().msaa_2d = _old_msaa


# ---------------------------------------------------------------- comandos

func act(action: String) -> bool:
	if action == "restart":
		restart()
		if net_active():
			return true
	elif not play(action):
		return false
	_redraw(action, true)
	return true


func _redraw(action: String, mine: bool) -> void:
	if action == "restart":
		top_bar.mark_win(false)
	if action.begins_with("play/"):
		AudioManager.play_card_flip()
	else:
		AudioManager.play_click()
	# A carta só sai da mão desenhada aqui quando a jogada foi daqui.
	_played = int(action.get_slice("/", 1)) if mine and action.begins_with("play/") else -1
	if _played >= 0 and _played < _hand_poses.size():
		_origin = _hand_poses[_played]
	_refresh(action)


func _is_on_table(at: Vector2) -> bool:
	var here := at - _table_view.global_position
	return Rect2(Vector2.ZERO, _table_view.size).has_point(here) and not _table_view.hand_zone().has_point(here)


## Soltar de volta sobre a mão desiste da jogada.
func _drop_card(action: String, at: Vector2) -> void:
	_table_view.aiming = false
	if rules_panel.is_open() or not _is_on_table(at):
		return
	var i := int(action.get_slice("/", 1))
	if i < _hand_poses.size():
		_hand_poses[i] = Transform2D(0.0, at - _table_view.global_position)
	act(action)


# ---------------------------------------------------------------- composição

func _table_area() -> Rect2:
	_recompute_mobile_hud_metrics()
	return mobile_hud_metrics.content_rect


func _arrange_room() -> void:
	if room == null or not is_inside_tree() or _table_view == null:
		return
	room.room_share = _table_view.room_share()
	room.arrange(_table_area())


## Sem a área mudar, refazer a tela só cortaria a distribuição.
func _layout() -> void:
	if _table_view and _table_area() != Rect2(_table_view.position, _table_view.size):
		super._layout()


func _refresh(action: String) -> void:
	if not is_inside_tree() or _table_view == null:
		return
	_drag.cancel()
	var area := _table_area()
	_wide = area.size.x > area.size.y * 1.15
	_table_view.position = area.position
	_table_view.arrange(area.size, _wide)
	_hand_box.position = area.position
	_hand_box.size = area.size
	_arrange_room()
	view = READING.new(state, view if action != "restart" else null)
	var moving := WalletService.animations_enabled() and action != "resize"
	var wait := _table_view.tell(view, action, _status_line(), _origin, moving)
	_table_view.accessibility_name = "%s. %s. %s" % [_text(state.rows[0].title), _text(state.rows[1].title), _text(state.status)]
	_build_hand(moving, wait)
	_build_actions(moving, wait)


## Uma frase por vez. O número da mão já está na placa do canto.
func _status_line() -> String:
	if view.phase in [READING.Phase.END_TRICK, READING.Phase.END_HAND]:
		return _text(state.message).replace("Vaza de Você.", "Você levou a vaza.")
	if view.phase == READING.Phase.GUESS and view.turn == 0 and _barred() >= 0:
		return _text(state.message)
	return _text(str(state.status).get_slice(" · ", 1) if view.phase == READING.Phase.GUESS \
		else str(state.status).substr(str(state.status).find(" · ") + 3))


## O palpite que fecharia a soma, quando você é o último a falar.
func _barred() -> int:
	if view.phase != READING.Phase.GUESS or view.turn != 0 or view.given() < 3:
		return -1
	for n in view.size() + 1:
		if not state.buttons.any(func(entry: Dictionary) -> bool: return entry.action == "guess/%d" % n):
			return n
	return -1


func _clear(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()


func _build_hand(moving: bool, wait: float) -> void:
	_clear(_hand_box)
	var before := _hand_poses.duplicate()
	_hand_poses.clear()
	var width := _table_view.hand_width()
	var count: int = state.hand.size()
	for i in count:
		var data: Dictionary = state.hand[i]
		var pose := _table_view.hand_pose(i, count)
		_hand_poses.append(pose)
		var tile := _hand_tile(data, width)
		tile.name = "Hand_%d" % i
		tile.position = pose.origin - tile.size * 0.5
		_hand_box.add_child(tile)
		var face: Control = CARD.new(data.face, width)
		tile.add_child(face)
		if tile is TRUCO.HandCard:
			tile.face = face
		var rest := Transform2D(pose.get_rotation(), tile.size * 0.5)
		face.place(rest)
		if not moving:
			continue
		var delays := _table_view.hand_delays
		if i < delays.size():
			# Sai do monte fechada e vira ao chegar.
			face.value = "?"
			face.place(Transform2D(0.0, _table_view.stock_pose().origin - tile.position).scaled_local(Vector2.ONE * 0.5))
			face.hide()
			face.fly(face.create_tween(), rest, delays[i], 0.32, 30.0, data.face)
		elif _played >= 0 and before.size() == count + 1:
			var from: Transform2D = before[i if i < _played else i + 1]
			from.origin -= tile.position
			face.place(from)
			face.fly(face.create_tween(), rest, 0.0, 0.20, 0.0)
	_played = -1
	_dim(_hand_box, moving, wait if view.phase != READING.Phase.GUESS else 0.0)


func _hand_tile(data: Dictionary, width: float) -> Control:
	var tile: Control
	if data.has("action"):
		var b := TRUCO.HandCard.new()
		b.button_mask = 0
		_drag.bind_source(b, data.action)
		SOCIAL_UI.connect_action(b, act.bind(data.action))
		b.set_meta("action", data.action)
		var ring := TableStyle.plate(Color.TRANSPARENT, TableStyle.GOLD, 12)
		ring.set_expand_margin_all(6)
		ring.shadow_size = 0
		for key in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(key, StyleBoxEmpty.new())
		b.add_theme_stylebox_override("focus", ring)
		b.mouse_entered.connect(_lift.bind(b, -12.0))
		b.mouse_exited.connect(_lift.bind(b, 0.0))
		tile = b
	else:
		tile = Control.new()
		tile.mouse_filter = MOUSE_FILTER_IGNORE
	tile.accessibility_name = data.face
	tile.size = CARD.extent(width)
	return tile


## A carta sob o ponteiro sobe um pouco. Não interrompe a que ainda está voando.
func _lift(tile: Control, offset: float) -> void:
	var rest: Vector2 = (tile.size - tile.face.size) * 0.5
	if absf(tile.face.position.x - rest.x) < 1.0 and tile.face.scale.is_equal_approx(Vector2.ONE):
		tile.face.position.y = rest.y + offset


## O que ainda não pode ser decidido aparece apagado até a mesa terminar.
func _dim(part: Control, moving: bool, wait: float) -> void:
	var last: Tween = _fades.get(part)
	if last:
		last.kill()
	part.modulate = Color.WHITE
	if moving and wait > 0.0:
		part.modulate = Color(1, 1, 1, 0.0) if part == _action_box else Color("c4bcb2")
		_fades[part] = part.create_tween()
		_fades[part].tween_property(part, "modulate", Color.WHITE, 0.15).set_delay(wait)


# ---------------------------------------------------------------- botões

func _build_actions(moving: bool, wait: float) -> void:
	_clear(_action_box)
	var guessing := view.phase == READING.Phase.GUESS
	var place := _table_view.zone("guess" if guessing else "command")
	_action_box.position = _table_view.position + place.position
	if guessing:
		_build_guesses(place.size.x)
	else:
		var commands: Array = state.buttons.duplicate()
		if state.over:
			commands.append({"action": "restart", "label": local_text("Jogar de novo", "Play again", "Jugar otra vez")})
		for entry: Dictionary in commands:
			var b := button(_text(entry.label), act.bind(entry.action), true)
			b.name = "Action_" + str(entry.action).validate_node_name()
			b.set_meta("action", entry.action)
			_action_box.add_child(b)
	_action_box.size = place.size
	_dim(_action_box, moving, wait)


## Um botão por número. O proibido aparece apagado no lugar dele.
func _build_guesses(width: float) -> void:
	if state.buttons.is_empty():
		return
	var count := view.size() + 1
	var columns := count if width >= count * (UIKit.TOQUE_MIN + GAP) else (2 if count == 4 else 3)
	var row: HBoxContainer
	for n in count:
		if n % columns == 0:
			row = UIKit.hbox(GAP)
			row.alignment = BoxContainer.ALIGNMENT_CENTER
			_action_box.add_child(row)
		var command := "guess/%d" % n
		var b := button(str(n), act.bind(command), true)
		b.name = "Action_" + command.validate_node_name()
		b.set_meta("action", command)
		b.accessibility_name = local_text("Palpite %d", "Bid %d", "Pronóstico %d") % n
		b.disabled = n == _barred()
		b.custom_minimum_size = Vector2(clampf(floorf((width + GAP) / columns) - GAP, UIKit.TOQUE_MIN, 120.0), UIKit.TOQUE_MIN)
		b.add_theme_font_size_override("font_size", 44)
		row.add_child(b)
