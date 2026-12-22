extends CanvasLayer

## Informações projetadas nos limites reais dos mapas. Não recebe toques.
const Badge := preload("res://games/batalha_naval/ShipBadge.gd")
const ICE := TableStyle.CREAM
const CORAL := TableStyle.RED

## O estojo dos alvos: madeira por baixo da lista de navios.
var _case := Panel.new()
var _enemy: Label
var _ally: Label
var _targets: Label
var _outgoing: Label
var _incoming: Label
var _ships: Array[Badge] = []
var _results: Dictionary = {}


func _ready() -> void:
	layer = 0
	_case.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_case.add_theme_stylebox_override("panel", case_style())
	add_child(_case)
	_enemy = _label("BATTLESHIP_ENEMY_FLEET", TableStyle.GOLD)
	_ally = _label("BATTLESHIP_YOUR_FLEET", TableStyle.GOLD)
	_targets = _label("BATTLESHIP_TARGETS", TableStyle.GOLD)
	_outgoing = _label("", Color.WHITE)
	_incoming = _label("", Color.WHITE)
	for definition in BattleshipRules.SHIP_DEFS:
		var badge := Badge.new(definition, true)
		add_child(badge)
		_ships.append(badge)


func _label(key: String, color: Color) -> Label:
	var label := UIKit.rotulo(key, UIKit.FONTE_MIUDA, color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(label)
	return label


func reset() -> void:
	_results.clear()
	_incoming.text = ""
	_outgoing.text = ""
	for ship in _ships:
		ship.paint(ICE)


static func coordinate(pos: Vector2i) -> String:
	return String.chr(65 + pos.x) + str(pos.y + 1)


func record(outgoing: bool, pos: Vector2i, hit: bool, sunk: Dictionary) -> void:
	var label := _outgoing if outgoing else _incoming
	var result := tr("BATTLESHIP_HIT") if hit else tr("BATTLESHIP_MISS")
	if not sunk.is_empty():
		result = tr("BATTLESHIP_SUNK")
		if outgoing:
			for ship in _ships:
				if ship.ship["name"] == sunk["name"]:
					ship.paint(Color("86493d"), true)
	_results[label] = [coordinate(pos), result]
	_fit_result(label, _enemy if outgoing else _ally)
	label.add_theme_color_override("font_color", CORAL if hit else ICE)


func caption_height() -> float:
	return maxf(_enemy.get_combined_minimum_size().y, _ally.get_combined_minimum_size().y) + 18.0


func arrange(camera: Camera3D, radar: Board3D, fleet: Board3D, wide: bool) -> void:
	var attack := _bounds(camera, radar)
	var defense := _bounds(camera, fleet)
	_place_caption(_enemy, _outgoing, attack)
	_place_caption(_ally, _incoming, defense)
	var area := Rect2(defense.end.x + 26.0, defense.position.y,
		attack.end.x - defense.end.x - 26.0, defense.size.y)
	if wide and defense.size.x > attack.size.x * 0.8:
		area = Rect2(defense.end.x + 24.0, defense.position.y,
			attack.size.x * 0.57 - 24.0, defense.size.y)
	elif wide:
		area = Rect2(defense.position.x, defense.end.y + 50.0,
			defense.size.x, attack.end.y - defense.end.y - 50.0)
	_targets.position = area.position - Vector2(0, 45)
	_case.position = area.position
	_case.size = area.size
	area = area.grow(-8.0)
	var row := area.size.y / _ships.size()
	var columns := 3 if row < 32 else 1
	if columns > 1:
		row = area.size.y / 2
	var width := area.size.x / columns
	for i in _ships.size():
		_ships[i].position = area.position + Vector2(i % columns * width, floori(float(i) / columns) * row)
		_ships[i].size = Vector2(width, row)


func _bounds(camera: Camera3D, board: Board3D) -> Rect2:
	var edge := board.content_size().x * 0.5
	var start := camera.unproject_position(board.to_global(Vector3(-edge, 0, -edge)))
	var end := camera.unproject_position(board.to_global(Vector3(edge, 0, edge)))
	return Rect2(start, end - start)


func _place_caption(title: Label, result: Label, area: Rect2) -> void:
	# O Label pode manter a largura de uma tradução anterior mais longa.
	title.reset_size()
	title.position = area.position - Vector2(0, caption_height() - 8)
	result.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var offset := title.get_combined_minimum_size().x + 8.0
	result.position = title.position + Vector2(offset, 0)
	result.custom_minimum_size.x = maxf(0.0, area.size.x - offset)
	_fit_result(result, title)
	result.reset_size()


func _fit_result(label: Label, title: Label) -> void:
	if not _results.has(label):
		return
	var parts: Array = _results[label]
	var full := "%s · %s" % parts
	var font := title.get_theme_font("font")
	var width := font.get_string_size(full, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.FONTE_MIUDA).x
	label.text = full if width <= label.custom_minimum_size.x else parts[0]


static func case_style() -> StyleBoxFlat:
	var wood := TableStyle.plate(Color("2c1712"), TableStyle.BRASS, 14)
	wood.border_width_bottom = 5
	return wood


static func style(button: Button, fill: Color, border: Color, text: Color) -> void:
	for state in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
		var box := StyleBoxFlat.new()
		box.set_corner_radius_all(14)
		box.set_border_width_all(2)
		box.bg_color = fill
		box.border_color = border
		if state == "hover":
			box.bg_color = fill.lightened(0.1)
		elif state == "pressed" or state == "hover_pressed":
			box.bg_color = fill.darkened(0.2)
		elif state == "disabled":
			box.bg_color = Color("241e20")
			box.border_color = Color("4d4132")
		button.add_theme_stylebox_override(state, box)
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(key, text)
	button.add_theme_color_override("font_disabled_color", TableStyle.MUTED)
	button.add_theme_constant_override("outline_size", 0)
	button.add_theme_font_size_override("font_size", UIKit.FONTE_CORPO)
