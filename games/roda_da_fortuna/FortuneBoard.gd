extends VBoxContainer

## Os desenhos ficam em dois CanvasItems. Só a transformação do disco varia
## durante o giro, sem reconstruir os setores e os textos a cada quadro.
const COLORS := {
	0: Color("#a83242"), 1: Color("#48566b"), 2: Color("#194e95"),
	4: Color("#077052"), 8: Color("#ffc650"),
}
const GOLD := Color("#ebad47")
const LIGHT := Color("#fff1bc")
const DARK := Color("#25182b")

var _rotor := Control.new()
var _cover := Control.new()
var _segments: Array = []
var _step := 0.0
var _landed := false
var _animation: Tween


func setup(_host: Control, config: Dictionary) -> void:
	_segments = config.segments
	_step = TAU / _segments.size()
	custom_minimum_size.y = 320
	mouse_filter = MOUSE_FILTER_PASS
	_rotor.name = "Rotor"
	_cover.name = "Pointer"
	var stage := Control.new()
	stage.mouse_filter = MOUSE_FILTER_IGNORE
	stage.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(stage)
	for layer: Control in [_rotor, _cover]:
		layer.mouse_filter = MOUSE_FILTER_IGNORE
		stage.add_child(layer)
		layer.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_rotor.resized.connect(_center)
	_rotor.draw.connect(_draw_rotor)
	_cover.draw.connect(_draw_cover)
	_center()


func _center() -> void:
	_rotor.pivot_offset = _rotor.size * 0.5


func refresh() -> void:
	_rotor.queue_redraw()


func format_results(recent: Label, message: Label, summaries: PackedStringArray, last: Dictionary) -> void:
	# Duas duplas cabem na lateral mesmo com setores de dois dígitos e 0,5×.
	if summaries.size() > 2:
		recent.text = tr("CASINO_RECENT") % "   ·   ".join(summaries.slice(0, 2))
		recent.text += "\n" + "   ·   ".join(summaries.slice(2))
	if not last.is_empty() and not summaries.is_empty() and message.text.begins_with(summaries[0]):
		message.text = message.text.replace(summaries[0] + "  •  ", summaries[0] + "\n")


func _multiplier(units: int) -> String:
	if units == 1:
		return "0.5×" if TranslationServer.get_locale().begins_with("en") else "0,5×"
	return "%d×" % (units >> 1)


func rules() -> Array[String]:
	var rows: Array[String] = [tr("FORTUNE_RULES")]
	var counts := {}
	for units in _segments:
		counts[units] = counts.get(units, 0) + 1
	var values := counts.keys()
	values.sort()
	for units in values:
		var count := tr("FORTUNE_SECTORS") % [counts[units], _segments.size()]
		rows.append("%s   ·   %s" % [_multiplier(units), count])
	return rows


## Lê o ângulo efetivamente exibido. O motor nunca usa esta leitura para pagar.
func pointer_segment() -> int:
	return posmod(roundi(-_rotor.rotation / _step), _segments.size())


func present(receipt: Dictionary, motion: bool) -> void:
	var target: float = -int(receipt.result.segment) * _step
	_landed = false
	_cover.queue_redraw()
	if motion:
		var start := _rotor.rotation
		var finish := start + 4.0 * TAU + fposmod(target - start, TAU)
		_animation = create_tween()
		_animation.tween_property(_rotor, "rotation", finish, 2.6) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		await _animation.finished
		WalletService.play_effect("piece_place")
	# Reduz voltas acumuladas sem mudar a orientação na tela.
	_rotor.rotation = target
	_landed = true
	accessibility_description = _multiplier(receipt.result.half_units)
	_cover.queue_redraw()


func _exit_tree() -> void:
	if _animation and _animation.is_valid():
		_animation.kill()


func _draw_rotor() -> void:
	var c := _rotor.size * 0.5
	var r := minf(c.x, c.y) * 0.915
	if r < 1:
		return
	var font := get_theme_default_font()
	var color_enabled := WalletService.show_colors()
	for ring in [[1.0, GOLD], [0.984, LIGHT], [0.974, Color("#9d5c21")],
			[0.954, DARK], [0.908, GOLD], [0.893, LIGHT]]:
		_rotor.draw_circle(c, r * ring[0], ring[1], true, -1, true)
	for i in _segments.size():
		var units: int = _segments[i]
		var angle := i * _step
		var edge := angle - _step * 0.5
		var points := PackedVector2Array([c])
		for j in 13:
			points.append(c + Vector2.UP.rotated(edge + _step * j / 12.0) * (r * 0.882))
		var fill: Color = COLORS[units] if color_enabled else Color("#25334d")
		_rotor.draw_colored_polygon(points, fill)
		_rotor.draw_line(c, points[1], LIGHT, maxf(1, r * 0.008), true)
		for j in 3:
			var lamp := c + Vector2.UP.rotated(edge + _step * j / 3.0) * (r * 0.932)
			_rotor.draw_circle(lamp, r * 0.012, LIGHT if j == 0 else GOLD, true, -1, true)
		var ink := DARK if units == 8 and color_enabled else Color.WHITE
		var label := _multiplier(units)
		var font_size := roundi(r * (0.126 if units == 1 else 0.151))
		_rotor.draw_set_transform(c, angle)
		_rotor.draw_string(font, Vector2(-0.19, -0.59) * r, label,
			HORIZONTAL_ALIGNMENT_CENTER, r * 0.38, maxi(font_size, 1), ink)
		_rotor.draw_set_transform(Vector2.ZERO)


func _draw_cover() -> void:
	var c := _cover.size * 0.5
	var r := minf(c.x, c.y) * 0.915
	if r < 1:
		return
	if _landed:
		var edge := -PI / 2 - _step / 2
		_cover.draw_arc(c, r * 0.866, edge, edge + _step, 24, Color.WHITE, r * 0.025, true)
		for angle in [-_step * 0.5, _step * 0.5]:
			_cover.draw_line(c, c + Vector2.UP.rotated(angle) * (r * 0.866),
				Color.WHITE, r * 0.014, true)
	for ring in [[0.346, DARK], [0.333, GOLD], [0.313, LIGHT], [0.3, DARK]]:
		_cover.draw_circle(c, r * ring[0], ring[1], true, -1, true)
	var font := get_theme_default_font()
	_cover.draw_string(font, c + Vector2(-0.25, 0.072) * r, "PT",
		HORIZONTAL_ALIGNMENT_CENTER, r * 0.5, maxi(1, roundi(r * 0.22)), LIGHT)
	# A ponta está sempre em doze horas e nunca cobre o texto do setor.
	var top := c + Vector2.UP * r
	for scale_factor in [1.0, 0.84]:
		_cover.draw_colored_polygon(PackedVector2Array([
			top + Vector2(-0.104, -0.07) * r * scale_factor,
			top + Vector2(0.104, -0.07) * r * scale_factor,
			top + Vector2(0, 0.198) * r * scale_factor,
		]), DARK if scale_factor == 1.0 else GOLD)
	_cover.draw_circle(top, r * 0.034, DARK, true, -1, true)
	_cover.draw_circle(top, r * 0.021, LIGHT, true, -1, true)
