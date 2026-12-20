extends Control

## One set of coordinates drives the felt, pointer input and chip placement.
signal bet_selected(id: String)
signal bet_moved(from: String, to: String)

const Wheel := preload("res://games/roleta_americana/RouletteWheel.gd")
const FELT := Color("#075C39")
const LINE := Color("#D7E0D1")
const OUTSIDE := ["low", "even", "red", "black", "odd", "high"]
const ZERO_EDGES := {
	"0-00": Vector2(-0.43, 1.5), "00-3": Vector2(0, 0.5),
	"00-2-3": Vector2(0, 1), "00-2": Vector2(0, 1.25),
	"0-00-2": Vector2(0, 1.5), "0-2": Vector2(0, 1.75),
	"0-1-2": Vector2(0, 2), "0-1": Vector2(0, 2.5),
	"0-00-1-2-3": Vector2(0, 3),
}
const CHIP_COLORS := {
	1: Color("#246A87"), 5: Color("#A44230"),
	10: Color("#80AB34"), 50: Color("#8846BD"), 100: Color("#E85D21"),
	500: Color("#C43E84"), 1000: Color("#277ACA"), 2000: Color("#DCA900"),
	5000: Color("#C62828"), 10000: Color("#119D97"),
}

var _cells := {}
var _edges := {}
var _bets := {}
var _options := {}
var _winner := ""
var _unit := Vector2.ONE
var _hover := ""
var _down := ""
var _finger := -1
var _start := Vector2.ZERO
var _moving := false
var _point := Vector2.ZERO
var _keyboard := ""
var _colors := true
var locked := false


func _ready() -> void:
	_options = WalletService.bet_options()
	accessibility_name = tr("ROULETTE_TABLE")
	accessibility_description = tr("ROULETTE_KEYS")
	mouse_filter = MOUSE_FILTER_PASS
	focus_mode = FOCUS_ALL
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	focus_exited.connect(func(): _keyboard = ""; queue_redraw())
	mouse_exited.connect(func(): _hover = ""; queue_redraw())
	resized.connect(_layout)
	_layout()


func set_state(bets: Dictionary, winner: String, busy: bool) -> void:
	_bets = bets
	_winner = winner
	_colors = WalletService.show_colors()
	locked = busy
	if busy:
		cancel()
		_keyboard = ""
	queue_redraw()


func _layout() -> void:
	var padding := Vector2.ONE * clampf(size.x * 0.01, 7, 18)
	_unit = (size - padding * 2) / Vector2(13.72, 5.0)
	var origin := padding + Vector2(0.86 * _unit.x, 0.0)
	_cells["00"] = Rect2(padding, _unit * Vector2(0.86, 1.5))
	_cells["0"] = Rect2(padding + _unit * Vector2(0, 1.5), _unit * Vector2(0.86, 1.5))
	for x in 12:
		for y in 3:
			_cells[str(3 * x + 3 - y)] = Rect2(origin + Vector2(x, y) * _unit, _unit)
	for i in 3:
		_cells["column%d" % (3 - i)] = Rect2(origin + Vector2(12, i) * _unit, _unit * Vector2(0.86, 1))
		_cells["dozen%d" % (i + 1)] = Rect2(origin + Vector2(4 * i, 3) * _unit, _unit * Vector2(4, 1))
	for i in OUTSIDE.size():
		_cells[OUTSIDE[i]] = Rect2(origin + Vector2(2 * i, 4) * _unit, _unit * Vector2(2, 1))
	# Only create intersections offered by the rules engine. The zero end
	# isn't rectangular, so it has its own nine anchor points.
	for id: String in _options:
		if ZERO_EDGES.has(id):
			_edges[id] = origin + _unit * ZERO_EDGES[id]
		elif id.contains("-"):
			var numbers := id.split("-")
			var pos := (bet_position(numbers[0]) + bet_position(numbers[-1])) / 2.0
			if numbers.size() in [3, 6]:
				pos.y = origin.y + _unit.y * 3
			_edges[id] = pos
	queue_redraw()


func bet_position(id: String) -> Vector2:
	if _cells.has(id):
		return (_cells[id] as Rect2).get_center()
	return _edges.get(id, Vector2.ZERO)


func _chip_center(id: String) -> Vector2:
	var center := bet_position(id)
	if _cells.has(id):
		center.y += (_cells[id] as Rect2).size.y * 0.20
	return center


func _chip_radius(id: String) -> float:
	if _cells.has(id):
		return minf((_cells[id] as Rect2).size.y * 0.247, _unit.x * 0.356)
	return minf(_unit.x, _unit.y) * 0.224


func bet_at(point: Vector2) -> String:
	# A última ficha desenhada é a que está por cima. Ao mover uma
	# ficha, seu destino volta a ser determinado pelo pano sob ela.
	var chips := _bets.keys()
	chips.reverse()
	for id: String in chips:
		if _moving and id == _down:
			continue
		if point.distance_to(_chip_center(id)) <= _chip_radius(id):
			return id
	var closest := ""
	var distance := pow(minf(_unit.x, _unit.y) * 0.206, 2)
	for id: String in _edges:
		var d := point.distance_squared_to(_edges[id])
		if d < distance:
			closest = id
			distance = d
	if not closest.is_empty():
		return closest
	for id: String in _cells:
		if (_cells[id] as Rect2).has_point(point):
			return id
	return ""


func _gui_input(event: InputEvent) -> void:
	if locked:
		return
	if event is InputEventKey and event.pressed:
		_key(event)
	elif event is InputEventScreenTouch:
		if event.pressed and _finger == -1 and _down.is_empty():
			_finger = event.index
			_press(event.position, true)
		elif not event.pressed and event.index == _finger:
			_finger = -1
			if event.canceled:
				cancel()
			else:
				_press(event.position, false)
	elif event is InputEventScreenDrag and event.index == _finger:
		_motion(event.position)
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.button_index == MOUSE_BUTTON_LEFT and _finger == -1:
			if event.canceled:
				cancel()
			else:
				_press(event.position, event.pressed)
	elif event is InputEventMouseMotion and _finger == -1 and event.device != InputEvent.DEVICE_ID_EMULATION:
		_motion(event.position)


func preview(id: String) -> void:
	if _hover != id:
		_hover = id
		tooltip_text = description(id)
		queue_redraw()


func _motion(point: Vector2) -> void:
	_point = point
	if _bets.has(_down) and _start.distance_to(point) >= 12.0:
		_moving = true
	preview(bet_at(point))
	if _moving:
		queue_redraw()


func _press(point: Vector2, pressed: bool) -> void:
	_keyboard = ""
	var id := bet_at(point)
	if pressed:
		_start = point
		_down = id
	else:
		if not _moving and _bets.has(_down):
			_motion(point)
		if _moving and id != "" and id != _down:
			bet_moved.emit(_down, id)
		elif not _moving and id != "" and _down == id:
			bet_selected.emit(id)
		cancel()
	queue_redraw()


func cancel() -> void:
	_down = ""
	_moving = false
	_finger = -1
	preview("")
	queue_redraw()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_SCROLL_BEGIN, NOTIFICATION_APPLICATION_PAUSED,
			NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		cancel()


func _key(event: InputEventKey) -> void:
	if event.is_action_pressed("ui_accept"):
		if _keyboard:
			bet_selected.emit(_keyboard)
		else:
			_keyboard = "1"
	else:
		var direction := Vector2.ZERO
		for action in ["ui_left", "ui_right", "ui_up", "ui_down"]:
			if event.is_action_pressed(action, true):
				direction = {"ui_left": Vector2.LEFT, "ui_right": Vector2.RIGHT,
					"ui_up": Vector2.UP, "ui_down": Vector2.DOWN}[action]
		if direction == Vector2.ZERO:
			return
		if _keyboard == "":
			_keyboard = "1"
		else:
			var best := INF
			var from := bet_position(_keyboard)
			for id: String in _cells:
				var shift := (bet_position(id) - from) / _unit
				if shift.dot(direction) <= 0.01:
					continue
				var score := shift.length() + absf(shift.cross(direction)) * 2
				if score < best:
					_keyboard = id
					best = score
	accept_event()
	accessibility_description = description(_keyboard)
	queue_redraw()


func description(id: String) -> String:
	if id == "":
		return ""
	if id.is_valid_int():
		return "%s · %s" % [id, tr("ROULETTE_" + Wheel.color_key(id).to_upper())] if _colors else id
	return position_label(id)


static func position_label(id: String) -> String:
	if id.is_valid_int():
		return id
	if id.contains("-"):
		return id.replace("-", " · ")
	if id.begins_with("column"):
		var first := int(id.right(1))
		return TranslationServer.translate("ROULETTE_COLUMN") % [first, first, first + 3, first + 33]
	if id.begins_with("dozen"):
		return TranslationServer.translate("ROULETTE_DOZEN") % int(id.right(1))
	if id == "low" or id == "high":
		return "1–18" if id == "low" else "19–36"
	return TranslationServer.translate("ROULETTE_" + id.to_upper())


func _draw() -> void:
	if _unit.x < 1.0 or _unit.y < 1.0:
		return
	var base := StyleBoxFlat.new()
	base.bg_color = FELT
	base.set_corner_radius_all(16)
	draw_style_box(base, Rect2(Vector2.ZERO, size))
	var hovered := _down if _down and not _moving else _hover
	for id: String in _cells:
		var rect: Rect2 = _cells[id]
		var color := Wheel.color_of(id) if id.is_valid_int() else FELT
		draw_rect(rect, color)
		draw_rect(rect, LINE, false, 2.0)
		var label := id
		if id.begins_with("column"):
			label = "2:1"
		elif not id.is_valid_int():
			label = description(id)
		var center := rect.get_center()
		if _bets.has(id):
			center.y -= rect.size.y * 0.228
		if id in ["red", "black"] and not (_colors and _bets.has(id)):
			var half := minf(rect.size.x, rect.size.y) * 0.21
			var diamond := center
			if _colors:
				diamond.y -= rect.size.y * 0.14
				center.y += rect.size.y * 0.21
				half *= 0.72
			draw_colored_polygon(PackedVector2Array([diamond + Vector2.UP * half,
				diamond + Vector2.RIGHT * half, diamond + Vector2.DOWN * half,
				diamond + Vector2.LEFT * half]), Color("#ff504d") if id == "red" else Color("#0e0e0e"))
			if not _colors:
				continue
		var font_size := minf(rect.size.y * (0.34 if _bets.has(id) else 0.46), _unit.x * 0.64)
		if not id.is_valid_int():
			font_size = minf(font_size, rect.size.y * 0.35)
		_centered_text(self, label, center, font_size, rect.size.x * 0.94, Wheel.IVORY)
	for id: String in [_winner, hovered, _keyboard]:
		if id == "":
			continue
		var tint := Wheel.GOLD if id == _winner else Color.WHITE
		for part in id.split("-"):
			var rect: Rect2 = _cells[part]
			draw_rect(rect.grow(-2.0), Color(tint, 0.17))
			draw_rect(rect.grow(-2.0), tint,  false, 4.0)
		if _edges.has(id):
			draw_circle(bet_position(id), _unit.x * 0.14, tint)
	for id: String in _bets:
		var pos := _chip_center(id)
		var radius := _chip_radius(id)
		var value: int = _bets[id]
		if _moving and id == _down:
			pos = _point
		draw_chip(self, pos, radius, CHIP_COLORS.get(value, Wheel.BLACK), str(value), true)


static func draw_chip(canvas: Control, center: Vector2, radius: float, color: Color,
		label: String, selected: bool) -> void:
	var r := radius * (0.92 if selected else 0.943)
	if selected:
		canvas.draw_circle(center, radius, Color("#f2cd66"), true, -1, true)
	canvas.draw_circle(center, r, color, true, -1, true)
	for i in 8:
		var spoke := Vector2.UP.rotated(i * TAU / 8.0 + PI / 8)
		canvas.draw_line(center + spoke * r * 0.69, center + spoke * r * 0.994, Wheel.IVORY, r * 0.315, true)
	canvas.draw_circle(center, r * 0.659, Color("#fffcf0"), true, -1, true)
	_centered_text(canvas, label, center, r * 0.78, r * 1.22, color.darkened(0.18))


static func _centered_text(canvas: Control, label: String, center: Vector2, font_size: float,
		width: float, color: Color) -> void:
	var font := canvas.get_theme_default_font()
	var px := maxi(1, roundi(font_size))
	var measured := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	if measured > width:
		px = maxi(1, floori(px * width / measured))
	var offset := Vector2(-width / 2, (font.get_ascent(px) - font.get_descent(px)) / 2)
	canvas.draw_string(font, center + offset, label, HORIZONTAL_ALIGNMENT_CENTER, width + 1, px, color)
