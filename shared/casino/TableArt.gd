extends RefCounted

## O que a mesa de cartas do cassino desenha à mão: a crupiê com a bandeja e as
## pilhas de ficha. As poses e o ponto de soltura são os mesmos do Hold'em.
const Chips := preload("res://games/roleta_americana/RouletteTable.gd")
const DEALER := preload("res://shared/assets/poker/crupie.png")

## Fração do gesto em que a carta sai da mão.
const RELEASE := 0.46
const POSES := [0, 1, 2, 3, 4, 5, 5, 4, 1, 0]

## Mão que lança e bandeja, em lados da figura, a partir do meio do alto.
const HAND := Vector2(-0.22, 0.84)
const TRAY := Vector2(0.036, 0.969)
const HELD_CARD := 0.102
const LAYERS := 6


static func pose_at(progress: float) -> int:
	return POSES[clampi(floori(progress * 10.0), 0, POSES.size() - 1)]


## Trecho de voo dentro do gesto: 0 na mão, 1 no feltro.
static func flight_at(progress: float) -> float:
	return clampf((progress - RELEASE) / (1.0 - RELEASE), 0.0, 1.0)


static func draw_dealer(canvas: Control, top: Vector2, side: float, pose: int) -> void:
	var cell := DEALER.get_size() / Vector2(3, 2)
	@warning_ignore("integer_division")
	var source := Rect2(Vector2(pose % 3, pose / 3) * cell, cell)
	canvas.draw_texture_rect_region(DEALER, Rect2(top - Vector2(side * 0.5, 0), Vector2.ONE * side), source)
	# A bandeja cobre a cintura e deixa livre a mão que lança a carta.
	var tray := top + TRAY * side
	var extent := Vector2(0.57, 0.077) * side
	var frame := Rect2(tray - extent * 0.5, extent)
	canvas.draw_rect(frame, Color("421b0b"))
	for i in 8:
		_column(canvas, tray + Vector2((i - 3.5) * 0.068, 0.006) * side, side * 0.034, i)
	canvas.draw_rect(frame, Color("ffc870"), false, 2.0)


static func _column(canvas: Control, at: Vector2, radius: float, tone: int) -> void:
	var color: Color = TableStyle.CHIPS[tone % TableStyle.CHIPS.size()]
	for layer in 3:
		canvas.draw_set_transform(at - Vector2(0, layer * radius * 0.24), 0, Vector2(1, 0.6))
		canvas.draw_circle(Vector2(0, radius * 0.12), radius, color.darkened(0.62), true, -1, true)
		canvas.draw_circle(Vector2.ZERO, radius, color, true, -1, true)
		for i in 8:
			var spoke := Vector2.UP.rotated(i * PI / 4.0 + 0.24 * layer)
			canvas.draw_line(spoke * radius * 0.72, spoke * radius, TableStyle.CREAM, radius * 0.26, true)
	canvas.draw_circle(Vector2.ZERO, radius * 0.6, TableStyle.GOLD, false, 1.2, true)
	canvas.draw_set_transform(Vector2.ZERO)


## Pilha vista de cima, com o total na ficha do topo. O valor vem em centavos
## porque o retorno do Banqueiro não é inteiro.
static func draw_pile(canvas: Control, center: Vector2, radius: float, cents: int) -> void:
	var colors: Array[Color] = []
	@warning_ignore("integer_division")
	var rest := maxi(1, cents / 100)
	var values := Chips.CHIP_COLORS.keys()
	values.reverse()
	for value: int in values:
		while rest >= value and colors.size() < LAYERS:
			colors.append(Chips.CHIP_COLORS[value])
			rest -= value
	var step := radius * 0.15
	canvas.draw_circle(center + Vector2(0, radius * 0.16), radius * 1.05, Color(0, 0, 0, 0.36), true, -1, true)
	for i in colors.size():
		var at := center - Vector2(0, i * step)
		canvas.draw_circle(at + Vector2(0, step * 0.55), radius * 0.943, colors[i].darkened(0.55), true, -1, true)
		Chips.draw_chip(canvas, at, radius, colors[i], _label(cents) if i == colors.size() - 1 else "", false)


static func _label(cents: int) -> String:
	if cents % 100:
		return WalletService.format_cents(cents)
	@warning_ignore("integer_division")
	var coins := cents / 100
	@warning_ignore("integer_division")
	return str(coins) if coins < 10000 else "%dK" % (coins / 1000)
