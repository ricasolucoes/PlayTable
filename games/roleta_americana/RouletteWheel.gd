extends Control

## O movimento é uma função do relógio da mesa. Não produz um resultado.

const ORDER := [
	"0", "28", "9", "26", "30", "11", "7", "20", "32", "17", "5", "22", "34",
	"15", "3", "24", "36", "13", "1", "00", "27", "10", "25", "29", "12",
	"8", "19", "31", "18", "6", "21", "33", "16", "4", "23", "35", "14", "2",
]
const STEP := TAU / 38.0
const GOLD := Color("#D4AF37")
const IVORY := Color("#F5F5F5")
const RED := Color("#C62828")
const BLACK := Color("#171717")
const GREEN := Color("#078147")
const BRASS := Color("#f5d585")

## Raio da pista, do alto do defletor e do fundo das casas, em fração do aro.
const TRACK := 0.918
const DEFLECTOR := 0.853
const SEAT := 0.572
const DEFLECTORS := 8
const LIGHT := Vector2(-0.55, -0.84)
## Voo livre em voltas por segundo, medido em relação ao rotor.
const SPIN := 1.55
const DRAG := 0.0286
## Segundos entre o fim das apostas e a bola tocar as casas; o resto são quiques.
const TOUCH := 2.15
const ARRIVAL := 0.35
## Quiques entre as casas: duração, casas puladas e altura.
const HOPS := [[0.36, 2.0, 0.085], [0.25, 1.0, 0.036], [0.16, 0.0, 0.012]]

## 1 mostra a roda de cima, como no menu. Menor que 1 deita a roda na mesa.
var tilt := 1.0:
	set(value):
		tilt = value
		_place_layers()
var _rotor := 0.0
var _ball := 0.0
var _radius := SEAT
var _height := 0.0
var _plane := Node2D.new()
var _disc := Node2D.new()
var _top := Node2D.new()
var _pocket := ""
var _visible_ball := true


static func color_key(number: String) -> String:
	if number == "0" or number == "00":
		return "green"
	return "red" if int(number) in [1, 3, 5, 7, 9, 12, 14, 16, 18, 19, 21, 23, 25, 27, 30, 32, 34, 36] else "black"


static func color_of(number: String) -> Color:
	match color_key(number):
		"red": return RED
		"green": return GREEN
	return BLACK


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Só o rotor gira e só o que está por cima se redesenha a cada quadro.
	add_child(_plane)
	_plane.add_child(_disc)
	add_child(_top)
	_disc.draw.connect(_draw_disc)
	_top.draw.connect(_draw_top)
	resized.connect(_place_layers)


func _reach() -> float:
	if tilt >= 1.0:
		return minf(size.x, size.y) * 0.485
	return minf(size.x * 0.485, size.y / (tilt * 2.06 + _wall()))


func _wall() -> float:
	return 0.20 * sqrt(maxf(0.0, 1.0 - tilt * tilt))


func _center() -> Vector2:
	return size * 0.5 - Vector2(0, _reach() * _wall() * 0.5)


func _place_layers() -> void:
	_plane.position = _center()
	_plane.scale = Vector2(1, tilt)
	_top.position = _center()
	_disc.queue_redraw()
	_top.queue_redraw()
	queue_redraw()


func render_time(ms: int, number: String, animate: bool) -> void:
	var landed := ms >= 20000 and not number.is_empty()
	var shown := number if landed else ""
	if not animate and _pocket == shown and _visible_ball == landed and _rotor == 0:
		return
	_pocket = shown
	_rotor = TAU * ms / 6000.0 if animate else 0.0
	_visible_ball = landed or (animate and ms >= 10000)
	var flight := (ms - 10000) / 1000.0
	var relative := -TAU * (SPIN * flight - DRAG * flight * flight)
	_radius = TRACK
	_height = 0.0
	if not number.is_empty() and ms >= 17000:
		var target := ORDER.find(number) * STEP
		if landed:
			relative = target
			_radius = SEAT
		else:
			relative = _settle(flight - 7.0, target)
	_ball = _rotor + relative
	_disc.rotation = _rotor
	_top.queue_redraw()


## Ângulo em relação ao rotor, do fim das apostas até a casa já sorteada. Também
## ajusta o raio e a altura da bola.
func _settle(time: float, target: float) -> float:
	var skipped := 0.0
	for hop: Array in HOPS:
		skipped += hop[1]
	var entry := target + skipped * STEP
	if time < TOUCH:
		var hit := _deflector_time(entry)
		var bounce := hit + 0.26
		if time > bounce:
			var fall := (time - bounce) / (TOUCH - bounce)
			_radius = lerpf(DEFLECTOR, SEAT, fall * fall)
		elif time > hit:
			var arc := (time - hit) / 0.26
			_height = 0.09 * 4.0 * arc * (1.0 - arc)
			_radius = DEFLECTOR + 0.045 * 4.0 * arc * (1.0 - arc)
		else:
			_radius = lerpf(TRACK, DEFLECTOR, pow(clampf((time - hit + 0.45) / 0.45, 0, 1), 2))
		return _slowing(time, entry)
	_radius = SEAT
	var left := time - TOUCH
	for hop: Array in HOPS:
		var u := clampf(left / hop[0], 0.0, 1.0)
		entry -= hop[1] * STEP * u
		if u < 1.0:
			_height = hop[2] * 4.0 * u * (1.0 - u)
			_radius += _height * 0.7
			break
		left -= hop[0]
	return entry


## Curva de Hermite: entra com a velocidade do voo livre e chega quase parada.
func _slowing(time: float, entry: float) -> float:
	var start := -TAU * (SPIN * 7.0 - DRAG * 49.0)
	var speed := -TAU * (SPIN - DRAG * 14.0) * TOUCH
	var last := -TAU * ARRIVAL * TOUCH
	var distance := TAU * 1.1 + fposmod(start - entry - TAU * 1.1, TAU)
	var t := time / TOUCH
	var t2 := t * t
	var t3 := t2 * t
	return start + (t3 - 2.0 * t2 + t) * speed - (3.0 * t2 - 2.0 * t3) * distance + (t3 - t2) * last


## O quique só convence se houver um defletor onde a bola bate.
func _deflector_time(entry: float) -> float:
	var arc := TAU / DEFLECTORS
	var time := 1.1
	var before := floorf((_slowing(time, entry) + TAU * (17.0 + time) / 6.0) / arc)
	while time < 1.6:
		time += 0.01
		if floorf((_slowing(time, entry) + TAU * (17.0 + time) / 6.0) / arc) != before:
			return time
	return 1.35


## Anel com luz vinda do alto à esquerda. `relief` positivo é uma borda
## convexa; negativo, uma parede que desce para o centro.
func _ring(canvas: CanvasItem, inner: float, outer: float, inside: Color, outside: Color, relief: float) -> void:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for i in 97:
		var spoke := Vector2.from_angle(i * TAU / 96.0)
		var glow := spoke.dot(LIGHT) * relief
		for edge: Array in [[inner, inside], [outer, outside]]:
			var tone: Color = edge[1]
			points.append(spoke * edge[0])
			colors.append(tone.lightened(glow) if glow > 0.0 else tone.darkened(-glow))
		if i:
			var k := i * 2
			indices.append_array([k - 2, k - 1, k, k - 1, k + 1, k])
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), indices, points, colors)


func _draw() -> void:
	var r := _reach()
	if r < 2.0:
		return
	var c := _center()
	var flat := Vector2(1, tilt)
	var edge := maxf(1.0, r * 0.006)
	var drop := r * _wall()
	draw_set_transform(c + Vector2(0, drop + r * 0.03), 0, flat)
	draw_circle(Vector2.ZERO, r * 1.03, Color(0, 0, 0, 0.22), true, -1, true)
	draw_circle(Vector2.ZERO, r * 1.01, Color(0, 0, 0, 0.34), true, -1, true)
	if drop > 1.0:
		for i in 9:
			draw_set_transform(c + Vector2(0, drop * (1.0 - i / 8.0)), 0, flat)
			draw_circle(Vector2.ZERO, r, Color("2a120a").lerp(Color("5b2a15"), i / 8.0), true, -1, true)
	draw_set_transform(c, 0, flat)
	draw_circle(Vector2.ZERO, r, Color("6d3318"), true, -1, true)
	_ring(self, r * 0.965, r * 0.996, Color("a4592c"), Color("5f2a13"), 0.42)
	_ring(self, r * 0.945, r * 0.965, Color("5f2a13"), Color("a4592c"), 0.30)
	_ring(self, r * 0.888, r * 0.945, Color("4a2415"), Color("24100a"), -0.34)
	_ring(self, r * 0.796, r * 0.888, Color("5a2b17"), Color("8a4a28"), -0.38)
	draw_arc(Vector2.ZERO, r * 0.945, 0, TAU, 128, GOLD, edge * 1.6, true)
	draw_arc(Vector2.ZERO, r * 0.888, 0, TAU, 128, Color(BRASS, 0.55), edge, true)
	for i in DEFLECTORS:
		var spoke := Vector2.UP.rotated(i * TAU / DEFLECTORS)
		var across := spoke.orthogonal()
		# Alternados, deitados e em pé, como na roda de verdade.
		var long := 0.040 if i % 2 else 0.021
		var wide := 0.021 if i % 2 else 0.046
		var at := spoke * r * 0.842
		for part: Array in [[Vector2(0.006, 0.010), Color(0, 0, 0, 0.45), 1.12], [Vector2.ZERO, GOLD, 1.0], [Vector2.ZERO, Color("fff0bd"), 0.5]]:
			var mid: Vector2 = at + part[0] * r
			draw_colored_polygon(PackedVector2Array([mid + spoke * long * r * part[2], mid + across * wide * r * part[2],
				mid - spoke * long * r * part[2], mid - across * wide * r * part[2]]), part[1])
	if tilt >= 1.0:
		draw_colored_polygon(PackedVector2Array([Vector2(-0.065, -1.01) * r,
			Vector2(0.065, -1.01) * r, Vector2(0, -0.875) * r]), BRASS)
	draw_set_transform(Vector2.ZERO)


func _draw_disc() -> void:
	var r := _reach()
	if r < 2.0:
		return
	var thin := maxf(1.0, r * 0.006)
	var font := get_theme_default_font()
	var px := maxi(1, roundi(r * 0.094))
	_disc.draw_circle(Vector2.ZERO, r * 0.80, GOLD.darkened(0.25), true, -1, true)
	for i in ORDER.size():
		var tone := color_of(ORDER[i])
		var a := Vector2.UP.rotated((i - 0.5) * STEP)
		var b := Vector2.UP.rotated((i + 0.5) * STEP)
		for band: Array in [[0.648, 0.788, tone], [0.500, 0.648, tone.darkened(0.34)]]:
			_disc.draw_colored_polygon(PackedVector2Array([a * r * band[0], a * r * band[1],
				Vector2.UP.rotated(i * STEP) * r * band[1], b * r * band[1], b * r * band[0]]), band[2])
		if r >= 94:
			_disc.draw_set_transform(Vector2.ZERO, i * STEP)
			var base := -r * 0.718 + (font.get_ascent(px) - font.get_descent(px)) * 0.5
			_disc.draw_string(font, Vector2(-r * 0.09, base), ORDER[i], HORIZONTAL_ALIGNMENT_CENTER, r * 0.18, px, IVORY)
			_disc.draw_set_transform(Vector2.ZERO)
	for i in ORDER.size():
		var fret := Vector2.UP.rotated((i + 0.5) * STEP)
		_disc.draw_line(fret * r * 0.648, fret * r * 0.788, Color(BRASS, 0.75), thin * 0.7, true)
		_disc.draw_line(fret * r * 0.500, fret * r * 0.648, BRASS, thin * 1.7, true)
	for line: Array in [[0.788, 1.6], [0.648, 1.2]]:
		_disc.draw_arc(Vector2.ZERO, r * line[0], 0, TAU, 128, BRASS, thin * line[1], true)


## O que não gira com o rotor: sombra da borda, cone, torre e bola.
func _draw_top() -> void:
	var r := _reach()
	if r < 2.0:
		return
	var flat := Vector2(1, tilt)
	var rise := sqrt(maxf(0.0, 1.0 - tilt * tilt))
	var thin := maxf(1.0, r * 0.006)
	_top.draw_set_transform(Vector2.ZERO, 0, flat)
	# A borda alta faz sombra nas casas do lado da luz.
	_ring(_top, r * 0.60, r * 0.79, Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.30), 0.0)
	_ring(_top, r * 0.30, r * 0.50, Color("9a552b"), Color("4c2214"), 0.40)
	_ring(_top, 0.0, r * 0.30, Color("9a552b"), Color("9a552b"), 0.0)
	_top.draw_arc(Vector2.ZERO, r * 0.50, 0, TAU, 128, BRASS, thin * 1.8, true)
	_top.draw_arc(Vector2.ZERO, r * 0.385, 0, TAU, 96, Color(BRASS, 0.5), thin, true)
	if _visible_ball and _ball_behind():
		_draw_ball(r, flat, rise)
	var base := Vector2.ZERO
	var tall := r * 0.26 * rise
	for i in 7:
		var step := i / 6.0
		_top.draw_set_transform(base - Vector2(0, tall * step), 0, flat)
		_top.draw_circle(Vector2.ZERO, r * lerpf(0.262, 0.20, step), GOLD.darkened(0.55 - 0.35 * step), true, -1, true)
	var head := base - Vector2(0, tall)
	for i in 4:
		var spoke := Vector2.UP.rotated(_rotor + i * PI / 2.0 + PI / 4.0) * flat
		var tip := head + spoke * r * 0.375
		_top.draw_set_transform(Vector2.ZERO)
		_top.draw_line(head, tip, GOLD.darkened(0.30), r * 0.040, true)
		_top.draw_line(head - Vector2(0, r * 0.006), tip - Vector2(0, r * 0.006), BRASS, r * 0.016, true)
		_top.draw_circle(tip, r * 0.044, GOLD.darkened(0.25), true, -1, true)
		_top.draw_circle(tip + LIGHT * r * 0.008, r * 0.034, GOLD, true, -1, true)
		_top.draw_circle(tip + LIGHT * r * 0.018, r * 0.013, Color("fff0bd"), true, -1, true)
	_top.draw_set_transform(head, 0, flat)
	_top.draw_circle(Vector2.ZERO, r * 0.232, GOLD.darkened(0.45), true, -1, true)
	_ring(_top, r * 0.17, r * 0.226, GOLD, GOLD, 0.5)
	if _pocket:
		_top.draw_circle(Vector2.ZERO, r * 0.190, color_of(_pocket), true, -1, true)
		_top.draw_arc(Vector2.ZERO, r * 0.190, 0, TAU, 64, BRASS, thin, true)
		_top.draw_set_transform(head)
		var font := get_theme_default_font()
		var px := maxi(1, roundi(r * 0.235))
		_top.draw_string(font, Vector2(-r * 0.24, (font.get_ascent(px) - font.get_descent(px)) * 0.5), _pocket,
			HORIZONTAL_ALIGNMENT_CENTER, 0.48 * r, px, IVORY)
		_top.draw_set_transform(Vector2.ZERO, 0, flat)
		_top.draw_arc(Vector2.ZERO, r * 0.794, _ball - PI / 2.0 - STEP / 2.0, _ball - PI / 2.0 + STEP / 2.0,
			10, Color.WHITE, r * 0.022, true)
	else:
		_ring(_top, r * 0.07, r * 0.18, BRASS, GOLD.darkened(0.15), 0.34)
		_top.draw_circle(Vector2.ZERO, r * 0.072, BRASS, true, -1, true)
		_top.draw_circle(LIGHT * r * 0.022, r * 0.034, Color("fff6db"), true, -1, true)
	if _visible_ball and not _ball_behind():
		_draw_ball(r, flat, rise)
	_top.draw_set_transform(Vector2.ZERO)


func _ball_behind() -> bool:
	return cos(_ball) > 0.0


func _draw_ball(r: float, flat: Vector2, rise: float) -> void:
	var floor_at := Vector2.UP.rotated(_ball) * flat * r * _radius
	var ball := floor_at - Vector2(0, (_height * rise + 0.012) * r)
	_top.draw_set_transform(floor_at + Vector2(0.012, 0.018) * r * (1.0 + _height * 14.0), 0, flat)
	_top.draw_circle(Vector2.ZERO, r * 0.043, Color(0, 0, 0, 0.55 - _height * 2.5), true, -1, true)
	_top.draw_set_transform(Vector2.ZERO)
	var big := r * 0.042 * (1.0 + _height)
	_top.draw_circle(ball, big, Color("b3ab95"), true, -1, true)
	_top.draw_circle(ball + LIGHT * big * 0.16, big * 0.82, IVORY, true, -1, true)
	_top.draw_circle(ball + LIGHT * big * 0.38, big * 0.36, Color.WHITE, true, -1, true)
