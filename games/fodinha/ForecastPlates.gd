extends RefCounted

## Placas da Fodinha: contagem de cada jogador e os números da mão.

const PENDING := -1


## Um anel por vaza prometida. A vaza ganha enche o anel; a que passa do
## palpite vira um X, para não depender só da cor.
class Tally extends "res://shared/social/truco/TrucoPlates.gd".Plate:
	var title := ""
	var note := ""
	var won := 0
	var guess := PENDING
	var active := false

	## Placa larga: o aumento padrão sairia da tela.
	func pulse() -> void:
		super.pulse()
		if scale.x > 1.0:
			scale = Vector2.ONE * 1.04

	func tell(next_won: int, next_guess: int) -> void:
		var changed := next_won != won or next_guess != guess
		won = next_won
		guess = next_guess
		queue_redraw()
		if changed and guess != PENDING:
			pulse()

	func _draw() -> void:
		draw_style_box(TableStyle.plate(Color("603025") if active else TableStyle.NIGHT,
			TableStyle.GOLD if active else TableStyle.BRASS, 12), Rect2(Vector2.ZERO, size))
		var ink := truco_ink()
		var px := clampf(size.y * 0.5, 22, 32)
		var left := 0.0
		var right := size.x
		if title:
			# A sua placa também leva o nome e os erros, que nas outras ficam no assento.
			var share := size.x * 0.30
			ink.line(self, title, Vector2(share * 0.5 + 6, size.y * 0.5), share - 12, px, TableStyle.CREAM)
			ink.line(self, note, Vector2(size.x - share * 0.5 - 6, size.y * 0.5), share - 12, px, TableStyle.GOLD)
			left = share
			right = size.x - share
		if guess == PENDING:
			ink.line(self, "–", Vector2((left + right) * 0.5, size.y * 0.5), 40, px, TableStyle.MUTED)
			return
		var numbers := px * 1.9
		var count := maxi(won, guess)
		var step := minf(px * 0.86, (right - left - numbers - 14) / maxf(1.0, count))
		var start := (left + right - numbers - count * step) * 0.5
		for i in count:
			_pip(Vector2(start + (i + 0.5) * step, size.y * 0.5), step * 0.38, i)
		ink.line(self, "%d/%d" % [won, guess], Vector2(start + count * step + numbers * 0.5, size.y * 0.5), numbers, px,
			TableStyle.RED if won > guess else (TableStyle.GREEN if won == guess else TableStyle.CREAM))

	func truco_ink() -> GDScript:
		return preload("res://shared/social/truco/TrucoPlates.gd").Ink

	func _pip(at: Vector2, radius: float, i: int) -> void:
		if i >= guess:
			var arm := Vector2.ONE * radius * 0.72
			draw_line(at - arm, at + arm, TableStyle.RED, radius * 0.42, true)
			draw_line(at + arm * Vector2(1, -1), at + arm * Vector2(-1, 1), TableStyle.RED, radius * 0.42, true)
			return
		draw_circle(at, radius, Color("00000070"))
		if i < won:
			draw_circle(at, radius, TableStyle.GOLD, true, -1, true)
		else:
			draw_circle(at, radius, TableStyle.GOLD, false, 2.5, true)


class Number extends "res://shared/social/truco/TrucoPlates.gd".Plate:
	var title := ""
	var number := ""

	func tell(next: String) -> void:
		var changed := number != next and not number.is_empty()
		number = next
		accessibility_name = "%s %s" % [title, number]
		queue_redraw()
		if changed:
			pulse()

	func _draw() -> void:
		var ink := preload("res://shared/social/truco/TrucoPlates.gd").Ink
		draw_style_box(TableStyle.plate(), Rect2(Vector2.ZERO, size))
		ink.line(self, title, size * Vector2(0.5, 0.28), size.x - 20, maxf(22, size.y * 0.23), TableStyle.MUTED)
		ink.line(self, number, size * Vector2(0.5, 0.67), size.x - 20, size.y * 0.42, TableStyle.GOLD)
