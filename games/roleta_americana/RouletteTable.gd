extends Control

## One set of coordinates drives the felt, pointer input and chip placement.
signal bet_selected(id: String)
signal bet_moved(from: String, to: String)

const Wheel := preload("res://games/roleta_americana/RouletteWheel.gd")
const FELT := Color("#075C39")
const LINE := Color("#f1e6c4")
const LAYERS := 5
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
## Fichas ainda no ar, por posição, e posições que a banca já acertou.
var _airborne := {}
var _settled := {}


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
	if winner.is_empty():
		_settled.clear()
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


func hold(id: String, amount: int) -> void:
	_airborne[id] = _airborne.get(id, 0) + amount
	queue_redraw()


func release(id: String, amount: int) -> void:
	_airborne[id] = maxi(0, _airborne.get(id, 0) - amount)
	queue_redraw()


func settle(id: String) -> void:
	_settled[id] = true
	queue_redraw()


func chip_radius() -> float:
	return minf(_unit.x, _unit.y) * 0.36


static func covers(id: String, pocket: String) -> bool:
	if id.left(1).is_valid_int():
		return pocket in id.split("-")
	if pocket in ["0", "00"]:
		return false
	var n := int(pocket)
	match id:
		"red", "black": return Wheel.color_key(pocket) == id
		"odd": return n % 2 == 1
		"even": return n % 2 == 0
		"low": return n <= 18
		"high": return n > 18
	if id.begins_with("dozen"):
		return ceili(n / 12.0) == int(id.right(1))
	return posmod(n - 1, 3) + 1 == int(id.right(1))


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
	var hovered := _down if _down and not _moving else _hover
	var thick := maxf(2.0, _unit.x * 0.045)
	for id: String in _cells:
		var rect: Rect2 = _cells[id]
		var named := id in ["red", "black"]
		if id.is_valid_int() or (named and _colors):
			var tone := Wheel.color_of(id) if id.is_valid_int() else (Wheel.RED if id == "red" else Wheel.BLACK)
			draw_rect(rect, tone.darkened(0.10))
			# Tinta no pano: a borda de cima pega a luz do salão.
			draw_rect(Rect2(rect.position, Vector2(rect.size.x, rect.size.y * 0.5)), Color(1, 1, 1, 0.035))
		else:
			draw_rect(rect, Color(0.0, 0.10, 0.06, 0.34))
		var label := id
		if id.begins_with("column"):
			label = "2:1"
		elif not id.is_valid_int():
			label = description(id)
		var center := rect.get_center()
		var covered := _shown(id) > 0
		if covered:
			center.y -= rect.size.y * 0.25
		if named and not _colors:
			var half := minf(rect.size.x, rect.size.y) * 0.21
			draw_colored_polygon(PackedVector2Array([center + Vector2.UP * half,
				center + Vector2.RIGHT * half, center + Vector2.DOWN * half,
				center + Vector2.LEFT * half]), Color("#ff504d") if id == "red" else Color("#0e0e0e"))
			continue
		var font_size := minf(rect.size.y * (0.38 if covered else 0.54), _unit.x * 0.70)
		if not id.is_valid_int():
			font_size = minf(font_size, rect.size.y * (0.36 if covered else 0.44))
		_centered_text(self, label, center, font_size, rect.size.x * 0.96, Wheel.IVORY)
	# As linhas vêm depois das casas para que nenhuma casa cubra a vizinha.
	for id: String in _cells:
		draw_rect(_cells[id], LINE, false, thick)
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
		var value := _shown(id)
		if value > 0:
			var radius := _chip_radius(id) * (1.32 if _cells.has(id) else 1.75)
			_draw_pile(_point if _moving and id == _down else _chip_center(id), radius, value)


func _shown(id: String) -> int:
	return 0 if _settled.has(id) else _bets.get(id, 0) - _airborne.get(id, 0)


## Pilha com as fichas que somam a aposta; a de cima traz o total.
func _draw_pile(center: Vector2, radius: float, value: int) -> void:
	var colors: Array[Color] = []
	var rest := value
	var values := CHIP_COLORS.keys()
	values.reverse()
	for amount: int in values:
		while rest >= amount and colors.size() < LAYERS:
			colors.append(CHIP_COLORS[amount])
			rest -= amount
	var step := radius * 0.17
	draw_circle(center + Vector2(radius * 0.10, radius * 0.20), radius * 1.05, Color(0, 0, 0, 0.42), true, -1, true)
	for i in colors.size():
		var at := center - Vector2(0, i * step)
		draw_circle(at + Vector2(0, step * 0.8), radius * 0.95, colors[i].darkened(0.55), true, -1, true)
		draw_chip(self, at, radius, colors[i], "", false)
	# Total maior que o da ficha avulsa: no pano ela tem metade do tamanho.
	_centered_text(self, str(value), center - Vector2(0, (colors.size() - 1) * step),
		radius * 1.12, radius * 1.22, colors.back().darkened(0.30))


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
