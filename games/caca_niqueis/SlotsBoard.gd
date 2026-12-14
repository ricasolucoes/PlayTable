extends VBoxContainer

## A coordenada de cada rolo é expressa em passos de símbolo. O deslocamento
## sobrevive ao redimensionamento, inclusive enquanto houver um giro em curso.
const DARK := Color("#231325")
const GOLD := Color("#eeab3a")
const LIGHT := Color("#ffeaaf")
const RED := Color("#a31836")
const ART := "res://shared/casino/art/%s.png"

@export_range(0.5, 2.0, 0.1) var speed := 1.0
@export_range(0.15, 0.6, 0.05) var stop_gap := 0.32

var _config: Dictionary
var _symbols: Array[String] = []
var _icons: Array[Texture2D] = []
var _stage := Control.new()
var _overlay := Control.new()
var _reels: Array[Control] = []
var _phase: Array[float] = []
var _cabinet := Rect2()
var _window := Rect2()
var _row_height := 0.0
var _highlight := 0
var _animation: Tween


func setup(_host: Control, config: Dictionary) -> void:
	_config = config
	_symbols.assign(config.symbols)
	for symbol in _symbols:
		_icons.append(load(ART % symbol) as Texture2D)
	mouse_filter = MOUSE_FILTER_PASS
	custom_minimum_size.y = 340
	_stage.mouse_filter = MOUSE_FILTER_IGNORE
	_stage.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(_stage)
	_stage.draw.connect(_draw_case)
	for i in config.lines[0].size():
		var reel := Control.new()
		reel.name = "Reel%d" % (i + 1)
		reel.mouse_filter = MOUSE_FILTER_IGNORE
		reel.clip_contents = true
		reel.draw.connect(_draw_strip.bind(i))
		_reels.append(reel)
		_phase.append(float(i))
		_stage.add_child(reel)
	_overlay.mouse_filter = MOUSE_FILTER_IGNORE
	_stage.add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_overlay.draw.connect(_draw_payline)
	_stage.resized.connect(_layout)
	_layout()


func refresh() -> void:
	_overlay.queue_redraw()


func rules() -> Array[String]:
	var rows: Array[String] = [tr("SLOTS_RULES")]
	for i in _symbols.size():
		var title := tr("SLOTS_" + _symbols[i].to_upper())
		rows.append("%s  ·  %s  ·  %s     %d×" % [title, title, title, _config.triples[i]])
	rows.append("%s     %d×" % [tr("SLOTS_PAIR"), _config.pair])
	rows.append("%s     0×" % tr("SLOTS_OTHER"))
	return rows


func _index(phase: float) -> int:
	return posmod(roundi(phase), _symbols.size())


func displayed_symbols() -> Array[String]:
	var line: Array[String] = []
	for phase in _phase:
		line.append(_symbols[_index(phase)])
	return line


func present(receipt: Dictionary, motion: bool) -> void:
	var result: Dictionary = receipt.result
	_highlight = 0
	_overlay.queue_redraw()
	if motion:
		_animation = create_tween().set_parallel(true)
		for i in _reels.size():
			var target := _symbols.find(result.symbols[i])
			var steps := (2 + i) * _symbols.size() + posmod(target - _index(_phase[i]), _symbols.size())
			var duration := (1.0 + i * stop_gap) / speed
			_animation.tween_method(_move.bind(i), _phase[i], _phase[i] + steps, duration) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			_animation.tween_callback(WalletService.play_effect.bind("piece_place")).set_delay(duration)
		await _animation.finished
	var names := PackedStringArray()
	for i in _reels.size():
		var symbol: String = result.symbols[i]
		_move(float(_symbols.find(symbol)), i)
		names.append(tr("SLOTS_" + symbol.to_upper()))
	if result.multiplier > 0:
		_highlight = 3 if result.symbols[1] == result.symbols[2] else 2
	accessibility_description = "%s · %s · %d×" % [tr("SLOTS_LINE"), " · ".join(names), result.multiplier]
	_overlay.queue_redraw()


func _move(value: float, reel: int) -> void:
	_phase[reel] = value
	_reels[reel].queue_redraw()


func _exit_tree() -> void:
	if _animation and _animation.is_valid():
		_animation.kill()


func _layout() -> void:
	var width := minf(_stage.size.x * 0.99, _stage.size.y * 1.68)
	var height := minf(width * 0.92, _stage.size.y * 0.99)
	var dimensions := Vector2(width, height)
	_cabinet = Rect2((_stage.size - dimensions) * 0.5, dimensions)
	_window = _cabinet.grow_individual(-width * 0.055, -height * 0.15, -width * 0.055, -height * 0.12)
	var pitch := _window.size.x / _reels.size()
	_row_height = minf(_window.size.y * 0.54, pitch)
	for i in _reels.size():
		_reels[i].position = _window.position + Vector2(i * pitch, 0)
		_reels[i].size = Vector2(pitch, _window.size.y)
		_reels[i].queue_redraw()
	_stage.queue_redraw()
	_overlay.queue_redraw()


func _draw_case() -> void:
	var w := _cabinet.size.x
	if w < 1:
		return
	for layer in [[0.0, Color("#6f412b")], [0.004, LIGHT], [0.011, GOLD],
			[0.016, DARK], [0.021, Color("#711833")], [0.025, Color("#4c102a")]]:
		var style := StyleBoxFlat.new()
		style.bg_color = layer[1]
		style.set_corner_radius_all(roundi(w * (0.052 - float(layer[0]))))
		_stage.draw_style_box(style, _cabinet.grow(-w * layer[0]))
	var font := get_theme_default_font()
	var text_size := maxi(1, roundi(minf(w * 0.049, _cabinet.size.y * 0.078)))
	var title_pos := _cabinet.position + Vector2(0, _cabinet.size.y * 0.089 + text_size * 0.34)
	_stage.draw_string(font, title_pos, tr("SLOTS_LINE"), HORIZONTAL_ALIGNMENT_CENTER, w, text_size, LIGHT)
	_stage.draw_rect(_window.grow(w * 0.014), GOLD)
	_stage.draw_rect(_window.grow(w * 0.009), DARK)
	_stage.draw_rect(_window, Color("#fff6e0"))
	for i in 17:
		var lamp := _cabinet.position + Vector2(w * (0.08 + i * 0.0525), _cabinet.size.y * 0.932)
		_stage.draw_circle(lamp, w * 0.012, GOLD, true, -1, true)
		_stage.draw_circle(lamp, w * 0.008, LIGHT, true, -1, true)


func _draw_strip(i: int) -> void:
	var reel := _reels[i]
	var center := reel.size * 0.5
	var side := _row_height * 0.97
	var nearest := roundi(_phase[i])
	# O próprio rolo recorta a faixa. Os símbolos vizinhos dependem apenas
	# da ordem da tira, independentemente do retorno da rodada.
	for offset in range(-2, 3):
		var step := nearest + offset
		var y := (step - _phase[i]) * _row_height
		if absf(y) > center.y + side * 0.5:
			continue
		var rect := Rect2(center + Vector2(0, y) - Vector2.ONE * side * 0.5, Vector2.ONE * side)
		reel.draw_texture_rect(_icons[posmod(step, _icons.size())], rect, false)


func _draw_payline() -> void:
	if _row_height < 1:
		return
	var c := _window.get_center()
	var start := _window.position.x
	var end := _window.end.x
	var band := _row_height * 0.5
	var pitch := _reels[0].size.x
	for sign_y in [-1.0, 1.0]:
		var y: float = c.y + sign_y * band
		var edge: float = c.y + sign_y * _window.size.y * 0.5
		var shade := Rect2(Vector2(start, minf(y, edge)), Vector2(_window.size.x, absf(y - edge)))
		_overlay.draw_rect(shade, Color(DARK, 0.32))
		_overlay.draw_line(Vector2(start, y), Vector2(end, y), RED, 3, true)
	for i in range(1, _reels.size()):
		var x := start + i * pitch
		_overlay.draw_line(Vector2(x, _window.position.y), Vector2(x, _window.end.y), DARK, 7, true)
		_overlay.draw_line(Vector2(x, _window.position.y), Vector2(x, _window.end.y), GOLD, 3, true)
	for i in _highlight:
		var cell := Rect2(start + i * pitch, c.y - band, pitch, _row_height).grow(-7)
		_overlay.draw_rect(cell, GOLD, false, 8, true)
		_overlay.draw_rect(cell.grow(-5), DARK, false, 2, true)
	for direction in [-1.0, 1.0]:
		var p := Vector2(start if direction == 1.0 else end, c.y)
		var span := pitch * 0.105
		_overlay.draw_colored_polygon(PackedVector2Array([
			p + Vector2(-direction, -1) * span, p + Vector2(-direction, 1) * span,
			p + Vector2(direction * 1.3, 0) * span,
		]), RED)
