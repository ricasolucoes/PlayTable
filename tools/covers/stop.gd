extends "res://tools/covers/cover_recipe.gd"

## A prancheta sobre a mesa, com a ficha da letra e o lápis.

const Pieces := preload("res://games/stop/StopPieces.gd")


func compose() -> void:
	await open("res://games/stop/Game.tscn")
	game.body.hide()
	full_room(0.26)
	var layer := CanvasLayer.new()
	add_child(layer)
	var sheet := Pieces.Sheet.new()
	layer.add_child(sheet)
	sheet.size = Vector2(800, 520)
	sheet.position = Vector2(240, 130)
	sheet.pivot_offset = sheet.size * 0.5
	sheet.rotation = -0.05
	var ink := Control.new()
	sheet.add_child(ink)
	ink.draw.connect(_write.bind(ink))
	var chip := Pieces.LetterChip.new(330)
	layer.add_child(chip)
	chip.letter = "S"
	chip.size = chip.custom_minimum_size
	chip.position = Vector2(640, 385) - chip.size * 0.5
	var pencil := Control.new()
	layer.add_child(pencil)
	pencil.draw.connect(func() -> void:
		Pieces.draw_pencil(pencil, Vector2(830, 560), Vector2(1120, 330), 34))
	await wait(4)


## Quatro colunas com rabiscos a caneta e a conferência.
func _write(ink: Control) -> void:
	var step := ink.size.x / 4.0
	for column in 4:
		if column > 0:
			ink.draw_line(Vector2(step * column, 0), Vector2(step * column, ink.size.y), Color(Pieces.PENCIL, 0.8), 3)
		for row in 4:
			var points := PackedVector2Array()
			var from := Vector2(step * column + 18, 40 + row * 108)
			for i in 40:
				var t := i / 39.0
				points.append(from + Vector2(t * step * (0.55 + 0.07 * ((column + row) % 3)),
					sin(t * 31.0 + column) * 13.0 * (0.6 + 0.4 * sin(t * 9.0 + row))))
			ink.draw_polyline(points, Pieces.INK, 5, true)
