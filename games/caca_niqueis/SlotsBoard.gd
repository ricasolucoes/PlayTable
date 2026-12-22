extends VBoxContainer

## A coordenada de cada rolo é expressa em passos de símbolo. O deslocamento
## sobrevive ao redimensionamento, inclusive enquanto houver um giro em curso.
const DARK := Color("#231325")
const GOLD := Color("#eeab3a")
const LIGHT := Color("#ffeaaf")
const RED := Color("#a31836")
const ART := "res://shared/casino/art/%s.png"

@export_range(0.5, 2.0, 0.1) var speed := 1.0
@export_range(0.15, 0.8, 0.05) var stop_gap := 0.55

## Ângulo entre dois símbolos no cilindro e quanto o rolo passa antes de assentar.
const ARC := 0.60
const OVERSHOOT := 0.14
const WOOD := Color("#4c102a")

var _host: Control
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
var _floor := 0.0
var _landed := false
var _pull := 0.0
var _blur: Array[float] = []
var _lever := Control.new()
var _animation: Tween


func setup(host: Control, config: Dictionary) -> void:
	_host = host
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
		_blur.append(0.0)
		_stage.add_child(reel)
	_overlay.mouse_filter = MOUSE_FILTER_IGNORE
	_stage.add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_overlay.draw.connect(_draw_payline)
	_lever.mouse_filter = MOUSE_FILTER_IGNORE
	_stage.add_child(_lever)
	_lever.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_lever.draw.connect(_draw_lever)
	_stage.resized.connect(_layout)
	_layout()


## A tela diz onde o feltro acaba: é ali que a base da máquina se apoia.
func set_frame(_salon: float, _crown: float, bottom: float) -> void:
	if not is_equal_approx(_floor, bottom):
		_floor = bottom
		_layout()


func refresh() -> void:
	# A faixa das últimas rodadas guarda o lugar para a mesa não encolher na primeira.
	_host._recent.visible = true
	_host._recent.modulate.a = 0.0 if _host._last.is_empty() else 1.0
	_overlay.queue_redraw()


## Símbolos numa linha e valores na outra: o sinal nunca se separa do número.
func format_results(_recent: Label, message: Label, summaries: PackedStringArray, last: Dictionary) -> void:
	if not last.is_empty() and not summaries.is_empty() and message.text.begins_with(summaries[0]):
		message.text = message.text.replace(summaries[0] + "  •  ", summaries[0] + "\n")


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
	_landed = false
	_overlay.queue_redraw()
	if motion:
		_animation = create_tween().set_parallel(true)
		_animation.tween_method(_pull_to, 0.0, 1.0, 0.2) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		_animation.tween_method(_pull_to, 1.0, 0.0, 0.5).set_delay(0.28) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		for i in _reels.size():
			var target := _symbols.find(result.symbols[i])
			# A parada tem sempre o mesmo ritmo, qualquer que seja o resultado.
			var steps := (3 + 2 * i) * _symbols.size() + posmod(_index(_phase[i]) - target, _symbols.size())
			var finish := _phase[i] - steps
			var duration := (1.1 + i * stop_gap) / speed
			_animation.tween_method(_move.bind(i), _phase[i], finish - OVERSHOOT, duration) \
				.set_delay(0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			_animation.tween_method(_move.bind(i), finish - OVERSHOOT, finish, 0.18) \
				.set_delay(0.16 + duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			_animation.tween_callback(WalletService.play_effect.bind("piece_place")).set_delay(0.16 + duration)
		await _animation.finished
	var names := PackedStringArray()
	for i in _reels.size():
		var symbol: String = result.symbols[i]
		_move(float(_symbols.find(symbol)), i)
		_blur[i] = 0.0
		names.append(tr("SLOTS_" + symbol.to_upper()))
	_landed = true
	if result.multiplier > 0:
		_highlight = 3 if result.symbols[1] == result.symbols[2] else 2
	accessibility_description = "%s · %s · %d×" % [tr("SLOTS_LINE"), " · ".join(names), result.multiplier]
	_overlay.queue_redraw()


func _move(value: float, reel: int) -> void:
	_blur[reel] = minf(absf(value - _phase[reel]), 0.6)
	_phase[reel] = value
	_reels[reel].queue_redraw()


func _pull_to(value: float) -> void:
	_pull = value
	_lever.queue_redraw()


func _exit_tree() -> void:
	if _animation and _animation.is_valid():
		_animation.kill()


func _layout() -> void:
	var room := _stage.size
	if _floor > 0.0:
		room.y = minf(room.y, _floor)
	var width := maxf(0.0, minf(room.x * 0.84, room.y * 1.04))
	var height := minf(width * 1.42, room.y * 0.965)
	# A alavanca ocupa a direita: a máquina recua para o conjunto ficar no meio.
	_cabinet = Rect2((room.x - width * 1.13) * 0.5, (room.y * 0.985 - height) * 0.7, width, height)
	_window = Rect2(_cabinet.position + Vector2(width * 0.075, height * 0.165), Vector2(width * 0.85, height * 0.50))
	var pitch := _window.size.x / _reels.size()
	_row_height = minf(_window.size.y * 0.56, pitch)
	for i in _reels.size():
		_reels[i].position = _window.position + Vector2(i * pitch, 0)
		_reels[i].size = Vector2(pitch, _window.size.y)
		_reels[i].queue_redraw()
	_stage.queue_redraw()
	_overlay.queue_redraw()
	_lever.queue_redraw()


func _box(rect: Rect2, fill: Color, radius: float, rim := Color.TRANSPARENT, border := 0.0, top := -1.0) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(roundi(radius))
	if top >= 0.0:
		style.corner_radius_top_left = roundi(top)
		style.corner_radius_top_right = roundi(top)
	style.border_color = rim
	style.set_border_width_all(roundi(border))
	_stage.draw_style_box(style, rect)


## Gabinete de frente: letreiro, vidro dos rolos, console, bandeja e base.
func _draw_case() -> void:
	var w := _cabinet.size.x
	if w < 1:
		return
	var h := _cabinet.size.y
	var at := _cabinet.position
	var trim := maxf(2.0, w * 0.009)
	for i in 4:
		_stage.draw_set_transform(Vector2(at.x + w * 0.53, at.y + h * 0.985), 0.0, Vector2(1, 0.09))
		_stage.draw_circle(Vector2.ZERO, w * (0.62 - i * 0.03), Color(0, 0, 0, 0.17), true, -1, true)
	_stage.draw_set_transform(Vector2.ZERO)
	# Lateral direita, na sombra: dá espessura ao gabinete.
	_box(Rect2(at + Vector2(w * 0.10, h * 0.035), Vector2(w * 0.925, h * 0.92)), Color("#260814"), w * 0.05, Color("#6f412b"), 2, w * 0.13)
	_box(Rect2(at, Vector2(w, h * 0.95)), WOOD, w * 0.03, GOLD, trim, w * 0.13)
	_box(Rect2(at, Vector2(w, h * 0.95)).grow(-trim), Color.TRANSPARENT, w * 0.025, Color("#711833"), trim, w * 0.12)
	# Letreiro.
	var sign := Rect2(at + Vector2(w * 0.10, h * 0.035), Vector2(w * 0.80, h * 0.095))
	_box(sign, DARK, h * 0.03, GOLD, trim * 0.7)
	var font := get_theme_default_font()
	var px := maxi(1, roundi(minf(w * 0.056, h * 0.058)))
	_stage.draw_string(font, sign.position + Vector2(0, sign.size.y * 0.5 + px * 0.35), tr("SLOTS_LINE"),
		HORIZONTAL_ALIGNMENT_CENTER, sign.size.x, px, LIGHT)
	# Moldura funda do vidro.
	_box(_window.grow(w * 0.030), GOLD, w * 0.03)
	_box(_window.grow(w * 0.022), Color("#8a5524"), w * 0.024)
	_box(_window.grow(w * 0.012), DARK, w * 0.016)
	_stage.draw_rect(_window, Color("#fff6e0"))
	# Console inclinado, mais largo que o corpo, com os rebites de latão.
	var y := at.y + h * 0.705
	var deck := PackedVector2Array([Vector2(at.x + w * 0.02, y), Vector2(at.x + w * 0.98, y),
		Vector2(at.x + w * 1.025, y + h * 0.062), Vector2(at.x - w * 0.025, y + h * 0.062)])
	_stage.draw_colored_polygon(deck, Color("#8b2342"))
	_box(Rect2(at.x - w * 0.025, y + h * 0.060, w * 1.05, h * 0.026), Color("#3a0b1f"), w * 0.008)
	_stage.draw_line(deck[3], deck[2], GOLD, trim * 0.8, true)
	_stage.draw_line(deck[0], deck[1], Color("#c05a75"), trim * 0.4, true)
	for i in 9:
		var stud := Vector2(at.x + w * (0.10 + i * 0.10), y + h * 0.032)
		_stage.draw_circle(stud, w * 0.011, Color("#6f412b"), true, -1, true)
		_stage.draw_circle(stud, w * 0.008, GOLD, true, -1, true)
	# Bandeja de fichas.
	var tray := Rect2(at + Vector2(w * 0.20, h * 0.822), Vector2(w * 0.60, h * 0.085))
	_box(tray.grow(w * 0.012), GOLD, h * 0.03)
	_box(tray, Color("#160910"), h * 0.026)
	_box(Rect2(tray.position + Vector2(0, tray.size.y * 0.66), Vector2(tray.size.x, tray.size.y * 0.34)), Color("#8a5524"), h * 0.018)
	_stage.draw_line(tray.position + Vector2(w * 0.02, tray.size.y * 0.66), tray.position + Vector2(tray.size.x - w * 0.02, tray.size.y * 0.66), LIGHT, 2, true)
	# Base de madeira apoiada no feltro.
	_box(Rect2(at + Vector2(-w * 0.035, h * 0.945), Vector2(w * 1.07, h * 0.055)), Color("#2a120a"), w * 0.014)
	_box(Rect2(at + Vector2(-w * 0.035, h * 0.935), Vector2(w * 1.07, h * 0.042)), Color("#6b3719"), w * 0.014)
	_stage.draw_line(at + Vector2(-w * 0.02, h * 0.940), at + Vector2(w * 1.02, h * 0.940), GOLD, trim * 0.6, true)


## Alavanca na lateral. `_pull` vai de 0, em pé, a 1, embaixo.
func _draw_lever() -> void:
	var w := _cabinet.size.x
	if w < 1:
		return
	var pivot := _cabinet.position + Vector2(w * 1.055, _cabinet.size.y * 0.52)
	var reach := minf(w * 0.42, _cabinet.size.y * 0.33)
	var swing := lerpf(1.0, -0.62, _pull)
	# A haste vem na direção de quem olha no meio do curso: a bola cresce.
	var near := 1.0 - absf(swing)
	var knob := pivot + Vector2(w * (0.022 + 0.02 * near), -reach * swing)
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color("#6f412b")
	plate.border_color = GOLD
	plate.set_border_width_all(maxi(2, roundi(w * 0.006)))
	plate.set_corner_radius_all(roundi(w * 0.02))
	_lever.draw_style_box(plate, Rect2(pivot - Vector2(w * 0.036, w * 0.075), Vector2(w * 0.072, w * 0.15)))
	_lever.draw_line(pivot, knob, Color("#4f4a52"), w * 0.032, true)
	_lever.draw_line(pivot - Vector2(w * 0.004, 0), knob - Vector2(w * 0.004, 0), Color("#d9d3d6"), w * 0.013, true)
	_lever.draw_circle(pivot, w * 0.027, DARK, true, -1, true)
	_lever.draw_circle(pivot, w * 0.021, GOLD, true, -1, true)
	var ball := w * (0.047 + 0.009 * near)
	_lever.draw_circle(knob, ball, Color("#5c0a1c"), true, -1, true)
	_lever.draw_circle(knob - Vector2.ONE * ball * 0.08, ball * 0.88, RED, true, -1, true)
	_lever.draw_circle(knob - Vector2.ONE * ball * 0.34, ball * 0.24, Color("#f4a5b1"), true, -1, true)


func _draw_strip(i: int) -> void:
	var reel := _reels[i]
	var center := reel.size * 0.5
	var side := minf(_row_height, reel.size.x) * 0.93
	var nearest := roundi(_phase[i])
	var drum := _row_height / ARC
	# Em giro rápido o mesmo símbolo aparece em três posições do quadro.
	var ghosts := [0.0] if _blur[i] < 0.12 else [-0.35, 0.0, 0.35]
	# O próprio rolo recorta a faixa. Os símbolos vizinhos dependem apenas
	# da ordem da tira, independentemente do retorno da rodada.
	for offset in range(-2, 3):
		var step := nearest + offset
		for ghost: float in ghosts:
			var turn := (step - _phase[i] + ghost * _blur[i]) * ARC
			if absf(turn) > PI * 0.5:
				continue
			var extent := Vector2(side, side * cos(turn))
			var rect := Rect2(center + Vector2(0, drum * sin(turn)) - extent * 0.5, extent)
			reel.draw_texture_rect(_icons[posmod(step, _icons.size())], rect, false,
				Color(1, 1, 1, 1.0 if ghosts.size() == 1 else 0.42))
	# O cilindro escurece ao se afastar do meio.
	for k in 6:
		var high := reel.size.y * 0.5 * k / 6.0
		var low := reel.size.y * 0.5 * (k + 1) / 6.0
		var dark := Color(DARK, 0.74 * pow(1.0 - k / 6.0, 1.7))
		var pale := Color(DARK, 0.74 * pow(1.0 - (k + 1) / 6.0, 1.7))
		for flip in [false, true]:
			var y0 := reel.size.y - high if flip else high
			var y1 := reel.size.y - low if flip else low
			reel.draw_polygon(PackedVector2Array([Vector2(0, y0), Vector2(reel.size.x, y0),
				Vector2(reel.size.x, y1), Vector2(0, y1)]), PackedColorArray([dark, dark, pale, pale]))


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
		if _landed:
			_overlay.draw_line(Vector2(start, y), Vector2(end, y), DARK, 9, true)
			_overlay.draw_line(Vector2(start, y), Vector2(end, y), GOLD, 5, true)
		else:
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
