extends Control

## O sorteio visto de uma vez: o globo solta as bolas e elas marcam o cartão de
## 80 números. Aqui não se toca em número nenhum, por isso o cartão inteiro cabe
## sem rolar. Só mostra o recibo: quem sorteia é o motor.
const PAPER := Color("f3e6c8")
const PAPER_LINE := Color("c9b48a")
const INK := Color("2b2233")
const PEN := Color("1a539c")
const BRASS := Color("c98f3c")
const STEP := 0.16
const FLIGHT := 0.38
const COLUMNS := 10
const ROWS := 8

signal landed(number: int)
signal finished

var picks: Array[int] = []
var drawn: Array[int] = []
var _queue: Array[int] = []
var _time := 0.0
var _mix := 0.0
var _sent := 0
var _running := false
var _card := Rect2()
var _globe := Vector2.ZERO
var _radius := 0.0
var _floor := 0.0


func _init() -> void:
	name = "KenoStage"
	size_flags_vertical = SIZE_EXPAND_FILL
	custom_minimum_size.y = 260
	set_process(false)
	resized.connect(_layout)


func set_floor(bottom: float) -> void:
	_floor = bottom
	_layout()


func show_result(chosen: Array[int], numbers: Array[int]) -> void:
	picks = chosen.duplicate()
	drawn = numbers.duplicate()
	_queue.clear()
	_running = false
	set_process(false)
	queue_redraw()


func run(chosen: Array[int], numbers: Array) -> void:
	show_result(chosen, [])
	_queue.assign(numbers)
	_time = -0.45
	_sent = 0
	_running = true
	set_process(true)


## Um toque mostra o cartão pronto.
func _gui_input(event: InputEvent) -> void:
	if _running and event is InputEventMouseButton and event.pressed:
		accept_event()
		_time = _queue.size() * STEP + FLIGHT


func _process(delta: float) -> void:
	_time += delta
	_mix += delta
	_sent = clampi(floori(_time / STEP) + 1, 0, _queue.size())
	while drawn.size() < _queue.size() and _time >= drawn.size() * STEP + FLIGHT:
		var number := _queue[drawn.size()]
		drawn.append(number)
		landed.emit(number)
	queue_redraw()
	if drawn.size() == _queue.size():
		_running = false
		set_process(false)
		finished.emit()


func _layout() -> void:
	var room := size
	if _floor > 0.0:
		room.y = minf(room.y, _floor)
	if room.x < 1.0 or room.y < 1.0:
		return
	if room.x > room.y * 1.15:
		# Deitado, o globo fica ao lado do cartão.
		var side := room.x * 0.27
		_radius = minf(side * 0.42, room.y * 0.30)
		_globe = Vector2(side * 0.48, room.y * 0.42)
		_card = Rect2(side, 8, room.x - side - 6, room.y - 18)
	else:
		var top := clampf(room.y * 0.32, 90.0, 300.0)
		_radius = top * 0.40
		_globe = Vector2(room.x * 0.5, top * 0.44)
		_card = Rect2(4, top, room.x - 8, room.y - top - 12)
	queue_redraw()


func _cell(number: int) -> Rect2:
	var inner := _card.grow(-12)
	var step := inner.size / Vector2(COLUMNS, ROWS)
	@warning_ignore("integer_division")
	return Rect2(inner.position + Vector2((number - 1) % COLUMNS, (number - 1) / COLUMNS) * step, step)


func _ball_radius() -> float:
	var step := _cell(1).size
	return minf(step.x, step.y) * 0.46


static func draw_ball(canvas: Control, at: Vector2, radius: float, text: String, hit := false) -> void:
	var body := Color("ffc650") if hit else Color("fdf8ec")
	canvas.draw_circle(at + Vector2(0, radius * 0.14), radius, Color(0, 0, 0, 0.34), true, -1, true)
	canvas.draw_circle(at, radius, body.darkened(0.30), true, -1, true)
	canvas.draw_circle(at - Vector2(0.05, 0.07) * radius, radius * 0.92, body, true, -1, true)
	if text.is_empty():
		canvas.draw_circle(at - Vector2(0.3, 0.36) * radius, radius * 0.2, Color.WHITE, true, -1, true)
		return
	if hit:
		canvas.draw_circle(at, radius * 0.93, INK, false, maxf(2.5, radius * 0.11), true)
	_number(canvas, at, text, radius * 1.02, INK)


static func _number(canvas: Control, at: Vector2, text: String, px: float, ink: Color) -> void:
	var font := canvas.get_theme_default_font()
	var extent := maxi(1, roundi(px))
	canvas.draw_string(font, at + Vector2(-60, extent * 0.36), text, HORIZONTAL_ALIGNMENT_CENTER, 120, extent, ink)


func _draw() -> void:
	if _card.size.x < 1.0:
		return
	_draw_card()
	_draw_globe()
	# As bolas em voo passam por cima do cartão.
	for i in range(drawn.size(), _sent):
		var t := clampf((_time - i * STEP) / FLIGHT, 0.0, 1.0)
		var from := _mouth()
		var to := _cell(_queue[i]).get_center()
		var at := from.lerp(to, t * t * (3.0 - 2.0 * t))
		at.y -= sin(PI * t) * _radius * 0.28
		draw_ball(self, at, _ball_radius() * (1.0 + 0.25 * sin(PI * t)), str(_queue[i]))


func _draw_card() -> void:
	var paper := StyleBoxFlat.new()
	paper.bg_color = PAPER
	paper.border_color = BRASS
	paper.set_border_width_all(3)
	paper.set_corner_radius_all(16)
	paper.shadow_color = Color(0, 0, 0, 0.42)
	paper.shadow_size = 8
	paper.shadow_offset = Vector2(0, 6)
	draw_style_box(paper, _card)
	var inner := _card.grow(-12)
	var step := inner.size / Vector2(COLUMNS, ROWS)
	for column in range(1, COLUMNS):
		var x := inner.position.x + column * step.x
		draw_line(Vector2(x, inner.position.y), Vector2(x, inner.end.y), PAPER_LINE, 1.0)
	for row in range(1, ROWS):
		var y := inner.position.y + row * step.y
		# A dobra separa 1 a 40 de 41 a 80, como no cartão impresso.
		draw_line(Vector2(inner.position.x, y), Vector2(inner.end.x, y),
			BRASS if row == 4 else PAPER_LINE, 3.0 if row == 4 else 1.0)
	var radius := _ball_radius()
	for number in range(1, 81):
		var at := _cell(number).get_center()
		var chosen := number in picks
		if number in drawn:
			draw_ball(self, at, radius, str(number), chosen)
			if chosen:
				_draw_tick(at + Vector2(0.74, -0.62) * radius, radius * 0.42)
			continue
		if chosen:
			draw_circle(at, radius * 0.94, Color(PEN, 0.16), true, -1, true)
			draw_circle(at, radius * 0.94, PEN, false, maxf(3.0, radius * 0.13), true)
		_number(self, at, str(number), radius * 0.98, PEN if chosen else INK)


func _draw_tick(at: Vector2, radius: float) -> void:
	draw_circle(at, radius, Color("0d6a4c"), true, -1, true)
	draw_polyline(PackedVector2Array([at + Vector2(-0.45, 0.02) * radius, at + Vector2(-0.1, 0.4) * radius,
		at + Vector2(0.5, -0.4) * radius]), Color.WHITE, maxf(2.0, radius * 0.26), true)


func _mouth() -> Vector2:
	return _globe + Vector2(0, _radius * 1.13)


func _draw_globe() -> void:
	var r := _radius
	var foot := _globe.y + r * 1.30
	draw_set_transform(Vector2(_globe.x, foot), 0.0, Vector2(1, 0.14))
	for i in 3:
		draw_circle(Vector2.ZERO, r * (1.02 - i * 0.08), Color(0, 0, 0, 0.2), true, -1, true)
	draw_set_transform(Vector2.ZERO)
	# Dois braços de latão seguram o eixo do globo.
	for side: float in [-1.0, 1.0]:
		var arm := PackedVector2Array([Vector2(_globe.x + side * r * 0.62, foot - r * 0.05),
			_globe + Vector2(side * 1.12, 0.62) * r, _globe + Vector2(side * 1.12, 0.0) * r])
		draw_polyline(arm, Color("5d3a17"), r * 0.13, true)
		draw_polyline(arm, BRASS, r * 0.075, true)
	var base := StyleBoxFlat.new()
	base.bg_color = Color("5d2f17")
	base.border_color = BRASS
	base.set_border_width_all(maxi(2, roundi(r * 0.03)))
	base.set_corner_radius_all(roundi(r * 0.07))
	draw_style_box(base, Rect2(_globe.x - r * 0.82, foot - r * 0.13, r * 1.64, r * 0.17))
	draw_circle(_globe, r, Color("0a1c38"), true, -1, true)
	_draw_loose_balls()
	# Vidro: grade fina, aro e um reflexo, sem encobrir as bolas.
	for k: float in [0.42, 0.80]:
		var ring := PackedVector2Array()
		for i in 49:
			ring.append(_globe + Vector2(cos(i * TAU / 48.0) * r * k, sin(i * TAU / 48.0) * r))
		draw_polyline(ring, Color(BRASS, 0.75), maxf(1.5, r * 0.018), true)
	draw_line(_globe - Vector2(r, 0), _globe + Vector2(r, 0), BRASS, maxf(2.0, r * 0.035), true)
	draw_circle(_globe, r, BRASS, false, r * 0.06, true)
	draw_arc(_globe, r * 0.86, PI * 1.10, PI * 1.36, 20, Color(1, 1, 1, 0.55), r * 0.05, true)
	for side: float in [-1.0, 1.0]:
		draw_circle(_globe + Vector2(side * 1.10, 0) * r, r * 0.10, Color("5d3a17"), true, -1, true)
		draw_circle(_globe + Vector2(side * 1.10, 0) * r, r * 0.075, Color("ffda88"), true, -1, true)
	# A manivela gira enquanto as bolas saem.
	var axle := _globe + Vector2(1.10, 0) * r
	var grip := axle + Vector2(0.17, 0).rotated(0.9) * r + Vector2(0, sin(_mix * 7.0) * 0.26) * r
	draw_line(axle, grip, BRASS, r * 0.06, true)
	draw_circle(grip, r * 0.08, Color("a31836"), true, -1, true)
	# Bocal por onde a bola sai.
	var mouth := StyleBoxFlat.new()
	mouth.bg_color = Color("120a10")
	mouth.border_color = BRASS
	mouth.set_border_width_all(maxi(2, roundi(r * 0.04)))
	mouth.set_corner_radius_all(roundi(r * 0.06))
	draw_style_box(mouth, Rect2(_globe + Vector2(-0.20, 0.92) * r, Vector2(0.40, 0.26) * r))


## Bolas sem número: o globo é cenário e não antecipa o que vai sair.
func _draw_loose_balls() -> void:
	var small := _radius * 0.13
	var stir := smoothstep(-0.45, -0.1, _time) if _running else 0.0
	var left := 30 - _sent / 2 if _running else 20
	var index := 0
	for row in 8:
		var y := _radius * 0.80 - row * small * 1.75
		var half := sqrt(maxf(0.0, pow(_radius * 0.84, 2) - y * y))
		var count := floori(half * 2.0 / (small * 2.05))
		for column in count:
			if index >= left:
				return
			var rest := Vector2((column - (count - 1) * 0.5) * small * 2.05, y)
			var phase := index * 2.399
			var loose := Vector2.from_angle(phase + _mix * (4.0 + index % 5)) \
				* _radius * 0.80 * sqrt(clampf((index + 0.5) / 30.0 + 0.10 * sin(_mix * 5.0 + phase), 0.0, 1.0))
			draw_ball(self, _globe + rest.lerp(loose, stir), small, "")
			index += 1
