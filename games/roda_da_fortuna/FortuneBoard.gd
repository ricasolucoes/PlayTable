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

## Três pinos por setor: nenhum fica sob o ponteiro quando a roda para no meio.
const PEGS := 3
const FLAP := 0.62
const LIGHT_FROM := Vector2(-0.5, -0.866)

var _stand := Control.new()
var _rotor := Control.new()
var _cover := Control.new()
var _stage := Control.new()
var _hub := Vector2.ZERO
var _radius := 0.0
var _floor := 0.0
var _flap := 0.0
var _last_peg := 0
var _click_ms := 0
var _host: Control
var _segments: Array = []
var _step := 0.0
var _landed := false
var _animation: Tween


func setup(host: Control, config: Dictionary) -> void:
	_host = host
	_segments = config.segments
	_step = TAU / _segments.size()
	custom_minimum_size.y = 320
	mouse_filter = MOUSE_FILTER_PASS
	_rotor.name = "Rotor"
	_cover.name = "Pointer"
	_stage.mouse_filter = MOUSE_FILTER_IGNORE
	_stage.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(_stage)
	for layer: Control in [_stand, _rotor, _cover]:
		layer.mouse_filter = MOUSE_FILTER_IGNORE
		_stage.add_child(layer)
		layer.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_stage.resized.connect(_center)
	_stand.draw.connect(_draw_stand)
	_rotor.draw.connect(_draw_rotor)
	_cover.draw.connect(_draw_cover)
	_center()


## A tela diz onde o feltro acaba: é ali que o pé da roda se apoia.
func set_frame(_salon: float, _crown: float, bottom: float) -> void:
	if not is_equal_approx(_floor, bottom):
		_floor = bottom
		_center()


## O ponteiro sobe acima do aro e o pé desce abaixo dele. Os dois contam na altura.
func _center() -> void:
	var room := _stage.size
	if _floor > 0.0:
		room.y = minf(room.y, _floor)
	_radius = maxf(0.0, minf(room.x * 0.485, room.y / 2.58))
	var spare := room.y - _radius * 2.58
	_hub = Vector2(room.x * 0.5, spare * 0.6 + _radius * 1.13)
	_rotor.pivot_offset = _hub
	for layer: Control in [_stand, _rotor, _cover]:
		layer.queue_redraw()


func refresh() -> void:
	# A faixa das últimas rodadas guarda o lugar para a mesa não encolher na primeira.
	_host._recent.visible = true
	_host._recent.modulate.a = 0.0 if _host._last.is_empty() else 1.0
	_rotor.queue_redraw()


func format_results(recent: Label, message: Label, summaries: PackedStringArray, last: Dictionary) -> void:
	# Duas duplas cabem na lateral mesmo com setores de dois dígitos e 0,5×.
	if not _host._wide:
		recent.text = tr("CASINO_RECENT") % "   ·   ".join(summaries.slice(0, 3))
	elif summaries.size() > 2:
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
		var finish := start + 3.0 * TAU + fposmod(target - start, TAU)
		# O atrito tira velocidade por igual. No fim falta força para passar o
		# pino seguinte, a lingueta segura e a roda volta ao meio do setor.
		var push := _step / PEGS * 0.5
		_last_peg = _peg(start)
		_animation = create_tween()
		_animation.tween_method(_turn, start, finish + push, 3.3) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_animation.tween_method(_turn, finish + push, finish, 0.32) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		await _animation.finished
		WalletService.play_effect("piece_place")
	# Reduz voltas acumuladas sem mudar a orientação na tela.
	_rotor.rotation = target
	_flap = 0.0
	_landed = true
	accessibility_description = _multiplier(receipt.result.half_units)
	_cover.queue_redraw()


func _exit_tree() -> void:
	if _animation and _animation.is_valid():
		_animation.kill()


func _peg(angle: float) -> int:
	return floori(angle * PEGS / _step + 0.5)


## A lingueta acompanha o pino que a empurra e estala de volta quando ele passa.
func _turn(angle: float) -> void:
	var spacing := _step / PEGS
	var moved := absf(angle - _rotor.rotation)
	_rotor.rotation = angle
	var q := fposmod(angle / spacing + 0.65, 1.0)
	if moved > spacing * 0.45:
		# Rápida demais para voltar entre dois pinos: fica dobrada, vibrando.
		_flap = FLAP * (0.72 + 0.2 * q)
	elif q < 0.5:
		_flap = FLAP * q * 2.0
	else:
		_flap = FLAP * clampf(1.0 - (q - 0.5) / 0.12, 0.0, 1.0)
	var peg := _peg(angle)
	if peg != _last_peg:
		_last_peg = peg
		var now := Time.get_ticks_msec()
		if now - _click_ms >= 80:
			_click_ms = now
			WalletService.play_effect("piece_place")
	_cover.queue_redraw()


func _box(canvas: Control, rect: Rect2, fill: Color, radius: float, rim := Color.TRANSPARENT, width := 0) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(roundi(radius))
	style.border_color = rim
	style.set_border_width_all(width)
	canvas.draw_style_box(style, rect)


func _draw_stand() -> void:
	var r := _radius
	if r < 1:
		return
	var foot := _hub.y + r * 1.33
	# Sombra de contato no feltro, sob o pé.
	for i in 4:
		_stand.draw_set_transform(Vector2(_hub.x, foot + r * 0.055), 0.0, Vector2(1, 0.12))
		_stand.draw_circle(Vector2.ZERO, r * (0.86 - i * 0.055), Color(0, 0, 0, 0.15), true, -1, true)
	_stand.draw_set_transform(Vector2.ZERO)
	for side: float in [-1.0, 1.0]:
		var leg := PackedVector2Array([
			_hub + Vector2(side * 0.02, 0) * r, _hub + Vector2(side * 0.17, 0) * r,
			Vector2(_hub.x + side * r * 0.56, foot - r * 0.08), Vector2(_hub.x + side * r * 0.36, foot - r * 0.08)])
		_stand.draw_colored_polygon(leg, Color("4a2413"))
		_stand.draw_line(leg[1], leg[2], Color("a86a35"), r * 0.02, true)
		_stand.draw_line(leg[0], leg[3], Color("2a120a"), r * 0.02, true)
	_box(_stand, Rect2(_hub.x - r * 0.72, foot - r * 0.03, r * 1.44, r * 0.10), Color("2a120a"), r * 0.03)
	_box(_stand, Rect2(_hub.x - r * 0.72, foot - r * 0.05, r * 1.44, r * 0.085), Color("6b3719"), r * 0.03)
	_box(_stand, Rect2(_hub.x - r * 0.64, foot - r * 0.115, r * 1.28, r * 0.075), Color("4a2413"), r * 0.025)
	_stand.draw_line(Vector2(_hub.x - r * 0.62, foot - r * 0.045), Vector2(_hub.x + r * 0.62, foot - r * 0.045), GOLD, r * 0.014, true)
	# A roda fica à frente do suporte e faz sombra nele.
	for i in 3:
		_stand.draw_circle(_hub + Vector2(0.012, 0.05) * r, r * (1.045 - i * 0.015), Color(0, 0, 0, 0.17), true, -1, true)


func _draw_rotor() -> void:
	var c := _hub
	var r := _radius
	if r < 1:
		return
	var font := get_theme_default_font()
	var color_enabled := WalletService.show_colors()
	for ring in [[1.0, Color("2a120a")], [0.99, Color("5d2f17")], [0.872, Color("8a5524")], [0.862, DARK]]:
		_rotor.draw_circle(c, r * ring[0], ring[1], true, -1, true)
	for i in _segments.size():
		var units: int = _segments[i]
		var angle := i * _step
		var edge := angle - _step * 0.5
		var fill: Color = COLORS[units] if color_enabled else Color("#25334d")
		# O setor escurece perto do aro e do eixo, como um prato rebaixado.
		for band in [[0.848, fill.darkened(0.34)], [0.822, fill.darkened(0.12)], [0.796, fill], [0.36, fill.darkened(0.22)]]:
			var points := PackedVector2Array([c])
			for j in 13:
				points.append(c + Vector2.UP.rotated(edge + _step * j / 12.0) * (r * band[0]))
			_rotor.draw_colored_polygon(points, band[1])
		var spoke := Vector2.UP.rotated(edge)
		_rotor.draw_line(c, c + spoke * r * 0.85, Color("6d431c"), r * 0.02, true)
		_rotor.draw_line(c, c + spoke * r * 0.85, GOLD, r * 0.010, true)
		for j in PEGS:
			var peg := c + Vector2.UP.rotated(edge + _step * j / PEGS) * (r * 0.93)
			_rotor.draw_circle(peg, r * 0.0215, Color("2a120a"), true, -1, true)
			_rotor.draw_circle(peg, r * 0.0175, GOLD, true, -1, true)
			_rotor.draw_circle(peg, r * 0.009, LIGHT, true, -1, true)
		var ink := DARK if units == 8 and color_enabled else Color.WHITE
		var font_size := maxi(1, roundi(r * (0.142 if units == 1 else 0.172)))
		_rotor.draw_set_transform(c, angle)
		_rotor.draw_string(font, Vector2(-0.22, -0.585) * r, _multiplier(units),
			HORIZONTAL_ALIGNMENT_CENTER, r * 0.44, font_size, ink)
		_rotor.draw_set_transform(Vector2.ZERO)
	_rotor.draw_circle(c, r * 0.235, Color("6d431c"), true, -1, true)
	_rotor.draw_circle(c, r * 0.222, Color("5d2f17"), true, -1, true)
	for i in 6:
		var bolt := c + Vector2.UP.rotated(i * TAU / 6.0) * r * 0.178
		_rotor.draw_circle(bolt, r * 0.021, Color("2a120a"), true, -1, true)
		_rotor.draw_circle(bolt, r * 0.015, GOLD, true, -1, true)


## A luz não gira com a roda: o brilho do metal fica nesta camada parada.
func _metal_ring(c: Vector2, radius: float, width: float) -> void:
	var points := PackedVector2Array()
	var tones := PackedColorArray()
	for i in 97:
		var out := Vector2.RIGHT.rotated(i * TAU / 96.0)
		var lit := out.dot(LIGHT_FROM) * 0.5 + 0.5
		points.append(c + out * radius)
		tones.append(Color("6d431c").lerp(GOLD, minf(1.0, lit * 1.5)).lerp(LIGHT, maxf(0.0, lit * 3.0 - 2.1)))
	_cover.draw_polyline_colors(points, tones, width, true)


func _draw_cover() -> void:
	var c := _hub
	var r := _radius
	if r < 1:
		return
	_metal_ring(c, r * 0.99, r * 0.022)
	_metal_ring(c, r * 0.862, r * 0.018)
	if _landed:
		var frame := PackedVector2Array()
		for j in 13:
			frame.append(c + Vector2.UP.rotated(_step * (j / 12.0 - 0.5)) * (r * 0.835))
		for j in 13:
			frame.append(c + Vector2.UP.rotated(_step * (0.5 - j / 12.0)) * (r * 0.262))
		frame.append(frame[0])
		_cover.draw_polyline(frame, DARK, r * 0.034, true)
		_cover.draw_polyline(frame, Color.WHITE, r * 0.019, true)
	# Eixo de latão, com a face virada para a luz.
	_cover.draw_circle(c + Vector2(0.008, 0.016) * r, r * 0.128, Color(0, 0, 0, 0.4), true, -1, true)
	for step in [[0.0, 0.122, "6d431c"], [0.006, 0.112, "b57d33"], [0.018, 0.088, "ebad47"], [0.034, 0.052, "f8d488"]]:
		_cover.draw_circle(c + LIGHT_FROM * r * step[0], r * step[1], Color(step[2]), true, -1, true)
	# Suporte e lingueta. A ponta entra entre os pinos, sempre em doze horas.
	var pivot := c + Vector2.UP * r * 1.075
	_box(_cover, Rect2(pivot + Vector2(-0.105, -0.05) * r, Vector2(0.21, 0.085) * r), Color("4a2413"), r * 0.025, GOLD, maxi(2, roundi(r * 0.010)))
	for layer in [[0.056, 0.225, DARK, Vector2(0.008, 0.012)], [0.056, 0.225, DARK, Vector2.ZERO], [0.042, 0.202, Color("f2e3c4"), Vector2.ZERO]]:
		_cover.draw_set_transform(pivot + layer[3] * r, -_flap)
		_cover.draw_colored_polygon(PackedVector2Array([Vector2(-layer[0], 0) * r, Vector2(layer[0], 0) * r,
			Vector2(0.012, layer[1]) * r, Vector2(-0.012, layer[1]) * r]), layer[2])
	_cover.draw_set_transform(Vector2.ZERO)
	_cover.draw_circle(pivot, r * 0.052, DARK, true, -1, true)
	_cover.draw_circle(pivot, r * 0.042, GOLD, true, -1, true)
	_cover.draw_circle(pivot + LIGHT_FROM * r * 0.012, r * 0.018, LIGHT, true, -1, true)
