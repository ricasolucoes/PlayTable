class_name SudokuCell
extends Button

## Uma casa do papel. A pista é impressa (preta, grossa, de pé); o número de
## quem joga é escrito a lápis (azul, fino, inclinado).

signal cell_clicked(row: int, col: int)

const INK := Color("231a16")
const PENCIL := Color("1b4f9c")
const FAULT := Color("a8261b")
const PEER := Color(0.62, 0.44, 0.20, 0.25)
const TWIN := Color(0.93, 0.66, 0.18, 0.50)
const PICKED := Color("f8cd6a")
const WAVE := Color(0.96, 0.72, 0.22, 0.85)

var row: int
var col: int
var is_fixed: bool = false
var value: int = 0
var notes: Array = []

var conflict := false
var active := false
## Casa tocada, seja pista ou não: é dela que saem os realces.
var marked := false
## Mesma linha, coluna ou bloco da casa tocada.
var peer := false
## Número igual ao da casa tocada. Vale também para as notas.
var twin := 0

## 1 no instante em que o número é escrito, 0 quando assentou.
var _landing := 0.0
var _glow := 0.0
var _landing_tween: Tween
var _glow_tween: Tween

static var _printed: FontVariation
static var _written: FontVariation


func _ready() -> void:
	pressed.connect(_on_pressed)
	if _printed == null:
		_printed = FontVariation.new()
		_printed.base_font = get_theme_font("font")
		_printed.variation_embolden = 0.75
		_written = FontVariation.new()
		_written.base_font = get_theme_font("font")
		_written.variation_transform = Transform2D(Vector2(1, 0.22), Vector2(0, 1), Vector2.ZERO)
	for changed: Signal in [mouse_entered, mouse_exited, focus_entered, focus_exited]:
		changed.connect(queue_redraw)


static func written_font() -> Font:
	return _written


func setup(r: int, c: int) -> void:
	row = r
	col = c


func set_fixed_value(v: int) -> void:
	is_fixed = true
	value = v
	accessibility_name = str(v)
	highlight(false)


func set_user_value(v: int) -> void:
	if is_fixed:
		return
	disabled = false
	value = v
	accessibility_name = str(v) if v else ""
	queue_redraw()


func toggle_note(n: int) -> void:
	if is_fixed or value != 0:
		return
	if notes.has(n):
		notes.erase(n)
	else:
		notes.append(n)
	notes.sort()
	queue_redraw()


func highlight(selected: bool, is_error: bool = false) -> void:
	active = selected
	conflict = is_error
	queue_redraw()


func mark(is_marked: bool, is_peer: bool, twin_value: int) -> void:
	marked = is_marked
	peer = is_peer
	twin = twin_value
	queue_redraw()


## O número chega um pouco maior e assenta no papel.
func land() -> void:
	var time := Quality3D.duration(0.24, false)
	if time <= 0.0:
		return
	if _landing_tween:
		_landing_tween.kill()
	_set_landing(1.0)
	_landing_tween = create_tween()
	_landing_tween.tween_method(_set_landing, 1.0, 0.0, time).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Passagem da onda de linha, coluna ou bloco completo.
func ripple(delay: float) -> void:
	if _glow_tween:
		_glow_tween.kill()
	_set_glow(0.0)
	if Quality3D.reduced_motion():
		return
	_glow_tween = create_tween()
	_glow_tween.tween_interval(maxf(delay, 0.001))
	_glow_tween.tween_method(_set_glow, 0.0, 1.0, 0.11)
	_glow_tween.tween_method(_set_glow, 1.0, 0.0, 0.30).set_ease(Tween.EASE_OUT)


func still() -> void:
	for tween: Tween in [_landing_tween, _glow_tween]:
		if tween:
			tween.kill()
	_landing = 0.0
	_set_glow(0.0)


func _set_landing(amount: float) -> void:
	_landing = amount
	queue_redraw()


func _set_glow(amount: float) -> void:
	_glow = amount
	queue_redraw()


func _draw() -> void:
	var paper := Rect2(Vector2.ZERO, size).grow(-1)
	if active:
		draw_rect(paper, PICKED)
	elif value != 0 and value == twin:
		draw_rect(paper, TWIN)
	elif peer or is_hovered() and not disabled:
		draw_rect(paper, PEER)
	if conflict:
		_draw_fault(paper)
	if _glow > 0.0:
		draw_rect(paper, Color(WAVE, WAVE.a * _glow))
	if marked or has_focus():
		draw_rect(paper.grow(-1.5), INK, false, 4.0 if active else 2.5)
	if value != 0:
		_draw_value()
	elif not notes.is_empty():
		_draw_notes()


## Erro se lê sem cor: hachura no papel e risco ondulado sob o número.
func _draw_fault(paper: Rect2) -> void:
	draw_rect(paper, Color(FAULT, 0.16))
	var step := size.x / 5.0
	for i in range(1, 10):
		var at := step * i
		var from := Vector2(minf(at, size.x), maxf(0.0, at - size.x))
		draw_line(from.clamp(paper.position, paper.end), Vector2(from.y, from.x).clamp(paper.position, paper.end),
			Color(FAULT, 0.28), 1.5, true)
	var wave := PackedVector2Array()
	for i in 13:
		wave.append(Vector2(size.x * (0.22 + 0.56 * i / 12.0), size.y * 0.885 + (size.y * 0.032 if i % 2 else -size.y * 0.032)))
	draw_polyline(wave, FAULT, 3.0, true)


func _draw_value() -> void:
	var font: Font = _printed if is_fixed else _written
	var body := int(size.y * 0.66)
	var color := FAULT if conflict else (INK if is_fixed else PENCIL)
	var glyph := font.get_string_size(str(value), HORIZONTAL_ALIGNMENT_LEFT, -1, body)
	var grow := Vector2.ONE * (1.0 + 0.45 * _landing + 0.12 * _glow)
	draw_set_transform(size * 0.5, 0.0, grow)
	draw_string(font, Vector2(-glyph.x * 0.5, body * 0.36), str(value), HORIZONTAL_ALIGNMENT_LEFT, -1, body,
		Color(color, 1.0 - 0.5 * clampf(_landing, 0.0, 1.0)))
	draw_set_transform(Vector2.ZERO)


func _draw_notes() -> void:
	var inner := size - Vector2.ONE * 6.0
	var step := inner / 3.0
	var body := int(step.y * 1.06)
	for n: int in notes:
		var center := Vector2.ONE * 3.0 + (Vector2((n - 1) % 3, floori((n - 1) / 3.0)) + Vector2.ONE * 0.5) * step
		if n == twin:
			draw_rect(Rect2(center - step * 0.5, step), TWIN)
		draw_string(_written, center + Vector2(-step.x * 0.5, body * 0.36), str(n),
			HORIZONTAL_ALIGNMENT_CENTER, step.x, body, PENCIL)


func _on_pressed() -> void:
	cell_clicked.emit(row, col)
