extends RefCounted

## Placas do Sete e Meio: pontos da partida e a régua da soma.

const GOAL := 3
## Em meios pontos, como o motor conta.
const LIMIT := 15


## Quem é, e um disco por ponto feito.
class Points extends "res://shared/social/truco/TrucoPlates.gd".Plate:
	var title := ""
	var points := 0
	var ink := TableStyle.GOLD

	func tell(next: int) -> void:
		var changed := next > points
		points = next
		accessibility_name = "%s %d" % [title, points]
		queue_redraw()
		if changed:
			pulse()

	func _draw() -> void:
		var pen := preload("res://shared/social/truco/TrucoPlates.gd").Ink
		draw_style_box(TableStyle.plate(), Rect2(Vector2.ZERO, size))
		pen.line(self, title, size * Vector2(0.5, 0.29), size.x - 20, maxf(22, size.y * 0.25), TableStyle.CREAM)
		var radius := size.y * 0.13
		for i in GOAL:
			var at := size * Vector2(0.5, 0.68) + Vector2((i - 1) * radius * 2.8, 0)
			draw_circle(at, radius, Color("00000070"))
			if i < points:
				draw_circle(at, radius, ink, true, -1, true)
			else:
				draw_circle(at, radius, TableStyle.BRASS, false, 2.0, true)


## A soma à esquerda e a régua até 7½: uma casa por ponto, com o meio ponto no
## fim. O que ainda está vazio é o que falta.
class Gauge extends "res://shared/social/truco/TrucoPlates.gd".Plate:
	var title := ""
	var number := ""
	var half_points := -1
	var winner := false:
		set(next):
			winner = next
			queue_redraw()

	## Placa larga: o aumento padrão sairia da tela.
	func pulse() -> void:
		super.pulse()
		if scale.x > 1.0:
			scale = Vector2.ONE * 1.04

	func tell(next: int, text: String) -> void:
		var changed := next != half_points and next >= 0 and half_points >= 0
		half_points = next
		number = text
		accessibility_name = "%s %s" % [title, number]
		queue_redraw()
		if changed:
			pulse()

	func _draw() -> void:
		var pen := preload("res://shared/social/truco/TrucoPlates.gd").Ink
		var bust := half_points > LIMIT
		var tint := TableStyle.RED if bust else (TableStyle.GREEN if winner or half_points == LIMIT else TableStyle.GOLD)
		draw_style_box(TableStyle.plate(TableStyle.NIGHT, tint if bust or winner else TableStyle.BRASS, 14), Rect2(Vector2.ZERO, size))
		var middle := size.y * 0.5
		var head := size.x * 0.24
		pen.line(self, title, Vector2(head * 0.5 + 8, middle), head - 8, clampf(size.y * 0.42, 22, 28), TableStyle.CREAM)
		var figure := size.x * 0.15
		pen.line(self, number, Vector2(head + figure * 0.5 + 6, middle), figure, size.y * 0.66, tint)
		var start := head + figure + 18
		var unit := (size.x - start - 18) / (LIMIT * 0.5)
		var tall := size.y * 0.40
		for i in 8:
			var cell := Rect2(start + i * unit + 2, middle - tall * 0.5, (unit if i < 7 else unit * 0.5) - 4, tall)
			draw_rect(cell, Color("00000080"))
			var filled := clampf(half_points * 0.5 - i, 0.0, 1.0 if i < 7 else 0.5) / (1.0 if i < 7 else 0.5)
			if filled > 0.0:
				draw_rect(Rect2(cell.position, cell.size * Vector2(filled, 1)), tint)
			draw_rect(cell, tint if i == 7 else TableStyle.BRASS, false, 2.0)
		if bust:
			# Passou: um corte atravessa o fim da régua, além da cor.
			var edge := start + LIMIT * 0.5 * unit
			for shift: float in [0.0, 14.0]:
				draw_line(Vector2(edge - 20 - shift, middle + tall * 0.85), Vector2(edge - 4 - shift, middle - tall * 0.85), TableStyle.NIGHT, 8.0, true)
				draw_line(Vector2(edge - 20 - shift, middle + tall * 0.85), Vector2(edge - 4 - shift, middle - tall * 0.85), TableStyle.CREAM, 3.0, true)
