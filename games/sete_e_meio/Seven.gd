extends "res://shared/social/CardScreen.gd"

## Sete e Meio contra a crupiê. A regra é toda do motor: esta tela entrega a
## vista para `SevenTable` contar e cuida dos botões.

const TABLE := preload("res://games/sete_e_meio/SevenTable.gd")
const FOOTER := 112.0
## O vinho da sala vira rosa sob a luz do centro. Este é mais terroso.
const FELT := Color("5c1b1e")

var _revealed := false
var _table_view: TABLE
var _action_box: HBoxContainer
var _fade: Tween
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
	_action_box = UIKit.hbox(GAP)
	_action_box.name = "Actions"
	for part: Control in [_table_view, _action_box]:
		add_child(part)
		move_child(part, top_bar.get_index())
	add_child(_drag)
	resized.connect(_layout)
	top_bar.layout_changed.connect(func(_metrics: MobileHudMetrics) -> void: _layout())
	_refresh("deal")


func _exit_tree() -> void:
	super._exit_tree()
	if _table_view:
		get_viewport().msaa_2d = _old_msaa


func _text(value: String) -> String:
	var translated := super._text(value)
	return translated.replace(",5", ".5") if TranslationServer.get_locale().begins_with("en") else translated


func act(action: String) -> bool:
	if action == "restart":
		restart()
		if net_active():
			return true
	elif not play(action):
		return false
	_redraw(action, true)
	return true


func _redraw(action: String, _mine: bool) -> void:
	if action == "restart":
		top_bar.mark_win(false)
	AudioManager.play_click()
	_refresh(action)


func _table_area() -> Rect2:
	_recompute_mobile_hud_metrics()
	var area := mobile_hud_metrics.content_rect
	if not _is_wide(area):
		area.size.y -= FOOTER
	return area


## Deitado, os botões ficam sob a sua régua e a mesa usa a altura toda.
func _is_wide(area: Rect2) -> bool:
	return area.size.x > area.size.y * 1.15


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
	_revealed = state.rows[0].cards[0].face != "?"
	var area := _table_area()
	_wide = _is_wide(mobile_hud_metrics.content_rect)
	_table_view.position = area.position
	_table_view.arrange(area.size, _wide)
	_arrange_room()
	var moving := WalletService.animations_enabled() and action != "resize"
	var wait := _table_view.tell(state, action, _status_line(), moving)
	_table_view.accessibility_name = "%s. %s. %s" % [_text(state.rows[0].title), _text(state.rows[-1].title), _text(state.status)]
	_build_actions(area, moving, wait)


## O motivo do ponto no fim da mão. Antes disso, quanto vale cada figura.
func _status_line() -> String:
	if state.over:
		return "%s  %s" % [_text(state.status), _text(state.message)] if state.names.size() == 1 else _text(state.status)
	if _revealed:
		return _text(state.message)
	if state.get("turn") != null and int(state.turn) != 0:
		return _text(state.status)
	return local_text("Meta 7,5 · J, Q e K valem 0,5", "Target 7.5 · J, Q and K count as 0.5", "Meta 7,5 · J, Q y K valen 0,5")


func _build_actions(area: Rect2, moving: bool, wait: float) -> void:
	for child in _action_box.get_children():
		_action_box.remove_child(child)
		child.queue_free()
	var commands: Array = state.buttons.duplicate()
	if state.over:
		commands.append({"action": "restart", "label": local_text("Jogar de novo", "Play again", "Jugar otra vez")})
	var waiting := commands.is_empty()
	if waiting:
		commands = [{"action": "draw", "label": "Comprar"}, {"action": "stand", "label": "Parar"}]
	for entry: Dictionary in commands:
		var command: String = entry.action
		var b := button(_text(entry.label), act.bind(command), command != "stand")
		b.name = "Action_" + command.validate_node_name()
		b.set_meta("action", command)
		b.custom_minimum_size.y = 94
		b.disabled = waiting
		_action_box.add_child(UIKit.expandir(b))
	var width := minf(area.size.x - 48.0, 672.0)
	_action_box.position = Vector2(area.get_center().x - width * 0.5, area.end.y + 8.0)
	if _wide:
		var center := _table_view.point(Vector2(330, 556)) + area.position
		width = minf(520.0, area.size.x * 0.44)
		_action_box.position = center - Vector2(width, 94) * 0.5
	_action_box.size = Vector2(width, 94)
	if _fade:
		_fade.kill()
	_action_box.modulate = Color.WHITE
	if moving and wait > 0.0:
		_action_box.modulate = Color(1, 1, 1, 0.35)
		_fade = _action_box.create_tween()
		_fade.tween_property(_action_box, "modulate", Color.WHITE, 0.15).set_delay(wait)


func _input(event: InputEvent) -> void:
	# Descartar já no início mesmo quando a soltura vier após os 300 ms.
	if not _revealed or not (event is InputEventScreenTouch or event is InputEventMouseButton):
		return
	if event.pressed and Time.get_ticks_msec() - int(get_meta(&"last_tap_ms", -300)) < 300:
		var previous: Vector2 = get_meta(&"last_tap_point", Vector2.INF)
		if previous.distance_to(event.position) < JogosTapButton.ZONA_MORTA:
			get_viewport().set_input_as_handled()
