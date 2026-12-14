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

var _rotor := 0.0
var _ball := 0.0
var _radius := 0.625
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


func render_time(ms: int, number: String, animate: bool) -> void:
	var landed := ms >= 20000 and not number.is_empty()
	var shown := number if landed else ""
	if not animate and _pocket == shown and _visible_ball == landed and _rotor == 0:
		return
	_pocket = shown
	_rotor = TAU * ms / 6000.0 if animate else 0.0
	_visible_ball = landed or (animate and ms >= 10000)
	var flight := (ms - 10000) / 1000.0
	var relative := -TAU * 1.4 * flight
	_radius = 0.893
	if not number.is_empty() and ms >= 17000:
		var start := -TAU * 1.4 * 7.0
		var target := ORDER.find(number) * STEP
		var distance := TAU * 1.5 + fposmod(start - target - TAU * 1.5, TAU)
		var t := clampf((flight - 7.0) / 3.0, 0, 1)
		# Curva cúbica com velocidade inicial igual à de voo e final nula.
		relative = start - distance * smoothstep(0, 1, t) - TAU * 4.2 * t * pow(1 - t, 2)
		_radius -= 0.268 * smoothstep(0.28, 0.88, t)
		_radius += 0.035 * (1 - t) * absf(sin(t * 28)) * smoothstep(0.55, 0.8, t)
		if landed:
			relative = target
	_ball = _rotor + relative
	queue_redraw()


func _draw() -> void:
	var r := minf(size.x, size.y) * 0.485
	if r < 2.0:
		return
	var c := size * 0.5
	draw_circle(c + Vector2.DOWN * r * 0.025, r * 1.018, Color(0, 0, 0, 0.32), true, -1, true)
	# Brass rail, dark wood, then the stationary ball track.
	for layer in [[1.0, GOLD], [0.983, Color("#482213")], [0.966, Color("#8d4822")],
			[0.947, BRASS], [0.938, Color("#241814")], [0.919, Color("#42281c")],
			[0.868, Color("#190e0a")], [0.854, GOLD]]:
		draw_circle(c, r * layer[0], layer[1], true, -1, true)
	for i in 8:
		var p := c + Vector2.UP.rotated(i * TAU / 8.0) * (r * 0.891)
		draw_circle(p, r * 0.012, BRASS, true, -1, true)

	var font := get_theme_default_font()
	var point_size := maxi(1, roundi(r * 0.089))
	for i in ORDER.size():
		var angle := _rotor + i * STEP
		var a := Vector2.UP.rotated(angle - STEP / 2.0)
		var b := Vector2.UP.rotated(angle + STEP / 2.0)
		draw_colored_polygon(PackedVector2Array([
			c + a * (r * 0.558), c + a * (r * 0.846),
			c + b * (r * 0.846), c + b * (r * 0.558)
		]), color_of(ORDER[i]))
		draw_line(c + a * (r * 0.556), c + a * (r * 0.842), BRASS, maxf(1, r * 0.005), true)
		if r >= 94:
			draw_set_transform(c, angle)
			draw_string(font, Vector2(-r * 0.08, -r * 0.726), ORDER[i],
				HORIZONTAL_ALIGNMENT_CENTER, r * 0.16, point_size, IVORY)
			draw_set_transform(Vector2.ZERO)
	draw_arc(c, r * 0.686, 0, TAU, 128, BRASS, maxf(1, r * 0.006), true)
	for layer in [[0.562, BRASS], [0.542, Color("#371914")], [0.523, Color("#723119")],
			[0.495, Color("#4c2118")], [0.445, Color("#391913")], [0.387, Color("#2c1610")]]:
		draw_circle(c, r * layer[0], layer[1], true, -1, true)
	for i in 4:
		var p := c + Vector2.UP.rotated(_rotor + i * PI / 2.0 + PI / 4.0) * (r * 0.419)
		draw_line(c, p, GOLD, r * 0.034, true)
		draw_circle(p, r * 0.049, GOLD, true, -1, true)
		draw_circle(p - Vector2.ONE * r * 0.013, r * 0.026, BRASS, true, -1, true)
	draw_circle(c, r * 0.269, GOLD, true, -1, true)
	draw_circle(c, r * 0.248, color_of(_pocket) if _pocket else Color("#725018"), true, -1, true)
	if _pocket:
		draw_string(font, c + Vector2(-0.24, 0.092) * r, _pocket,
			HORIZONTAL_ALIGNMENT_CENTER, 0.48 * r, maxi(1, roundi(r * 0.269)), IVORY)
		draw_arc(c, r * 0.855, _ball - PI / 2.0 - STEP / 2.0, _ball - PI / 2.0 + STEP / 2.0,
			10, Color.WHITE, r * 0.022, true)
	else:
		draw_circle(c, r * 0.223, GOLD, true, -1, true)
		draw_circle(c - Vector2.ONE * r * 0.045, r * 0.14, BRASS, true, -1, true)
		draw_circle(c - Vector2.ONE * r * 0.09, r * 0.059, IVORY, true, -1, true)
	draw_colored_polygon(PackedVector2Array([c + Vector2(-0.065, -1.01) * r,
		c + Vector2(0.065, -1.01) * r, c + Vector2(0, -0.875) * r]), BRASS)
	if not _visible_ball:
		return
	var ball := c + Vector2.UP.rotated(_ball) * (r * _radius)
	draw_circle(ball + Vector2.ONE * r * 0.016, r * 0.054, Color(0, 0, 0, 0.61), true, -1, true)
	draw_circle(ball, r * 0.051, Color("#c6c2ac"), true, -1, true)
	draw_circle(ball - Vector2.ONE * r * 0.009, r * 0.043, IVORY, true, -1, true)
	draw_circle(ball - Vector2.ONE * r * 0.016, r * 0.022, Color.WHITE, true, -1, true)
