extends Node

## Um gesto por mesa. A GUI mantém a captura no controle de origem mesmo
## quando o ponteiro já saiu da mão ou da faixa de fichas.
signal tapped(id: Variant)
signal moved(id: Variant, point: Vector2)
signal dropped(id: Variant, point: Vector2)
signal canceled()

const THRESHOLD := 12.0
var preview_above := false
var tap_group: Node
var _source: Control
var _pointer := -1
var _origin: Vector2
var _preview: Control
var _strip: ScrollContainer
var _scroll_start := 0
var _scrolling := false
var _alpha := 1.0


func bind_source(control: Control, id: Variant, strip: ScrollContainer = null) -> void:
	control.gui_input.connect(_input_from.bind(control, id, strip))
	control.tree_exiting.connect(_on_source_exit.bind(control))


func _on_source_exit(control: Control) -> void:
	if control == _source:
		cancel()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED,
			NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		cancel()


func _input_from(event: InputEvent, control: Control, id: Variant, strip: ScrollContainer) -> void:
	if event is InputEventMouseButton and event.button_index != MOUSE_BUTTON_LEFT:
		return
	var touch := event is InputEventScreenTouch or event is InputEventScreenDrag
	if not touch and not (event is InputEventMouseButton or event is InputEventMouseMotion):
		return
	if not touch and event.device == InputEvent.DEVICE_ID_EMULATION:
		control.accept_event()
		return
	var pointer: int = event.index if touch else -1
	var point: Vector2 = control.get_global_transform_with_canvas() * event.position
	var button := event is InputEventMouseButton or event is InputEventScreenTouch
	if button and event.pressed and not event.canceled and _source == null:
		_source = control
		_alpha = control.modulate.a
		_pointer = pointer
		_origin = point
		_strip = strip
		_scroll_start = strip.scroll_horizontal if strip else 0
	if _source == null:
		return
	control.accept_event()
	if control != _source or pointer != _pointer:
		return
	if button and event.canceled:
		cancel()
		return
	if button and event.pressed:
		return
	if _preview or _scrolling or point.distance_to(_origin) >= THRESHOLD:
		_move(id, point)
	if button:
		var dragged := _preview != null
		var tap := not _scrolling and Rect2(Vector2.ZERO, control.size).has_point(event.position)
		_clear()
		if control is BaseButton and control.disabled:
			canceled.emit()
		elif dragged:
			dropped.emit(id, point)
		elif tap and JogosTapButton.accept_tap(tap_group, point):
			tapped.emit(id)


func _move(id: Variant, point: Vector2) -> void:
	var delta := point - _origin
	# Seguir a faixa rola a mão. Sair dela em direção à mesa leva a
	# peça original, inclusive num gesto diagonal para a outra ponta.
	if _strip and not _preview and _strip.get_h_scroll_bar().max_value > _strip.size.x \
			and _strip.get_global_rect().has_point(point) and absf(delta.x) > absf(delta.y):
		_scrolling = true
		_strip.scroll_horizontal = _scroll_start - roundi(delta.x)
		return
	if _source is BaseButton and _source.disabled:
		return
	if not _preview:
		if _scrolling:
			_strip.scroll_horizontal = _scroll_start
			_scrolling = false
		_preview = _source.drag_preview() if _source.has_method("drag_preview") \
			else _source.duplicate(Node.DUPLICATE_SCRIPTS)
		_preview.set_meta("alvo_projetado", true)
		get_parent().add_child(_preview)
		_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_preview.focus_mode = Control.FOCUS_NONE
		_preview.size = _source.size
		_preview.z_index = 100
		_source.modulate.a = _alpha * 0.35
	var offset := _preview.size * 0.5
	if preview_above:
		offset.y = _preview.size.y + 12.0
	_preview.global_position = point - offset
	moved.emit(id, point)


func cancel() -> void:
	if _source:
		_clear()
		canceled.emit()


func _clear() -> void:
	if _preview:
		_preview.hide()
		_preview.queue_free()
		_preview = null
		_source.modulate.a = _alpha
	_source = null
	_strip = null
	_scrolling = false
