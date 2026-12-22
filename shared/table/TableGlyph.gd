class_name TableGlyph
extends RefCounted

## Ícones de botão desenhados em traço. Emoji muda de desenho em cada aparelho,
## some no iPhone e não acompanha a cor do botão.

enum Kind { HINT, UNDO, RESTART, PLAY, MACHINE, PEOPLE, FLAG, SHOVEL, CROWN,
	HOME, GRID, GLOBE, PERSON, STAR, STAR_FULL, SEARCH, CLOSE, BACK, NEXT, CHECK,
	LOCK, EDIT, WIFI, FILTER, COPY, SOUND, MUSIC }

## Lado da caixa em que os traços são descritos.
const BOX := 24.0


## Troca o texto do botão por um ícone. O nome continua para leitor de tela.
static func apply(button: Button, kind: Kind, label: String) -> void:
	button.text = ""
	button.accessibility_name = label
	button.tooltip_text = label
	if button.has_meta(&"glyph"):
		button.set_meta(&"glyph", kind)
	else:
		button.set_meta(&"glyph", kind)
		button.draw.connect(_paint.bind(button))
	button.queue_redraw()


static func _paint(button: Button) -> void:
	var side := minf(minf(button.size.x, button.size.y) * 0.46, 46.0)
	var color := button.get_theme_color("font_disabled_color" if button.disabled else "font_color")
	draw(button, button.get_meta(&"glyph"), Rect2((button.size - Vector2.ONE * side) * 0.5, Vector2.ONE * side), color)


static func draw(canvas: CanvasItem, kind: Kind, area: Rect2, color: Color) -> void:
	var unit := area.size.x / BOX
	var width := 2.3 * unit
	var at := func(x: float, y: float) -> Vector2: return area.position + Vector2(x, y) * unit
	var line := func(points: Array) -> void:
		var path := PackedVector2Array()
		for p: Vector2 in points:
			path.append(at.call(p.x, p.y))
		canvas.draw_polyline(path, color, width, true)
	match kind:
		Kind.HINT:
			canvas.draw_arc(at.call(12, 9.5), 6.8 * unit, deg_to_rad(125), deg_to_rad(415), 28, color, width, true)
			line.call([Vector2(8.1, 15.1), Vector2(9.2, 18), Vector2(14.8, 18), Vector2(15.9, 15.1)])
			line.call([Vector2(10, 21.4), Vector2(14, 21.4)])
		Kind.UNDO:
			canvas.draw_arc(at.call(12.5, 13.5), 7.2 * unit, deg_to_rad(-140), deg_to_rad(100), 28, color, width, true)
			line.call([Vector2(6.6, 3.6), Vector2(6.6, 9.4), Vector2(12.4, 9.4)])
		Kind.RESTART:
			canvas.draw_arc(at.call(12, 12.5), 7.8 * unit, deg_to_rad(-50), deg_to_rad(230), 32, color, width, true)
			line.call([Vector2(17.4, 1.8), Vector2(17.4, 7), Vector2(12.2, 7)])
		Kind.PLAY:
			canvas.draw_colored_polygon(PackedVector2Array([at.call(8, 5), at.call(19, 12), at.call(8, 19)]), color)
		Kind.MACHINE:
			line.call([Vector2(4.5, 8.5), Vector2(19.5, 8.5), Vector2(19.5, 20), Vector2(4.5, 20), Vector2(4.5, 7.4)])
			line.call([Vector2(12, 3.6), Vector2(12, 8)])
			canvas.draw_circle(at.call(12, 3), 1.7 * unit, color, true, -1, true)
			for x in [9.0, 15.0]:
				canvas.draw_circle(at.call(x, 13), 1.7 * unit, color, true, -1, true)
			line.call([Vector2(9.4, 16.9), Vector2(14.6, 16.9)])
		Kind.PEOPLE:
			for x in [7.6, 16.4]:
				canvas.draw_circle(at.call(x, 8), 3.3 * unit, color, false, width, true)
				canvas.draw_arc(at.call(x, 20.4), 5.6 * unit, deg_to_rad(195), deg_to_rad(345), 18, color, width, true)
		Kind.FLAG:
			line.call([Vector2(6.5, 21.5), Vector2(6.5, 3)])
			canvas.draw_colored_polygon(PackedVector2Array([at.call(7.6, 3.4), at.call(19, 7.8), at.call(7.6, 12.6)]), color)
		Kind.SHOVEL:
			line.call([Vector2(19.5, 4.5), Vector2(11, 13)])
			line.call([Vector2(17, 2.6), Vector2(21.4, 7)])
			canvas.draw_colored_polygon(PackedVector2Array([at.call(8.6, 10.4), at.call(13.6, 15.4), at.call(8.6, 20.6), at.call(3.2, 20.8), at.call(3.4, 15.4)]), color)
		Kind.CROWN:
			canvas.draw_colored_polygon(PackedVector2Array([at.call(3.5, 7), at.call(8, 12), at.call(12, 4.5), at.call(16, 12), at.call(20.5, 7), at.call(18.6, 18), at.call(5.4, 18)]), color)
			line.call([Vector2(5.4, 21), Vector2(18.6, 21)])
		Kind.HOME:
			line.call([Vector2(3, 11.5), Vector2(12, 3.8), Vector2(21, 11.5)])
			line.call([Vector2(5.6, 10), Vector2(5.6, 20), Vector2(18.4, 20), Vector2(18.4, 10)])
			line.call([Vector2(10, 20), Vector2(10, 14.4), Vector2(14, 14.4), Vector2(14, 20)])
		Kind.GRID:
			for x in [4.0, 13.6]:
				for y in [4.0, 13.6]:
					canvas.draw_rect(Rect2(at.call(x, y), Vector2(6.4, 6.4) * unit), color, false, width, true)
		Kind.GLOBE:
			canvas.draw_circle(at.call(12, 12), 8.8 * unit, color, false, width, true)
			line.call([Vector2(3.2, 12), Vector2(20.8, 12)])
			for side: float in [-1.0, 1.0]:
				var meridian := []
				for i in 13:
					var angle := lerpf(-PI / 2, PI / 2, i / 12.0)
					meridian.append(Vector2(12 + side * 4.0 * cos(angle), 12 + 8.8 * sin(angle)))
				line.call(meridian)
		Kind.PERSON:
			canvas.draw_circle(at.call(12, 8), 4.2 * unit, color, false, width, true)
			canvas.draw_arc(at.call(12, 22), 7.8 * unit, deg_to_rad(194), deg_to_rad(346), 24, color, width, true)
		Kind.STAR, Kind.STAR_FULL:
			var tips := []
			for i in 11:
				var reach := 9.6 if i % 2 == 0 else 4.3
				tips.append(Vector2(12, 12.8) + Vector2.from_angle(-PI / 2 + i * PI / 5) * reach)
			if kind == Kind.STAR_FULL:
				var filled := PackedVector2Array()
				for tip: Vector2 in tips.slice(0, 10):
					filled.append(at.call(tip.x, tip.y))
				canvas.draw_colored_polygon(filled, color)
			line.call(tips)
		Kind.SEARCH:
			canvas.draw_circle(at.call(10.4, 10.4), 6.4 * unit, color, false, width, true)
			line.call([Vector2(15.2, 15.2), Vector2(20.8, 20.8)])
		Kind.CLOSE:
			line.call([Vector2(5.5, 5.5), Vector2(18.5, 18.5)])
			line.call([Vector2(18.5, 5.5), Vector2(5.5, 18.5)])
		Kind.BACK:
			line.call([Vector2(14.8, 4.8), Vector2(7.6, 12), Vector2(14.8, 19.2)])
		Kind.NEXT:
			line.call([Vector2(9.2, 4.8), Vector2(16.4, 12), Vector2(9.2, 19.2)])
		Kind.CHECK:
			line.call([Vector2(4.4, 12.6), Vector2(9.8, 18), Vector2(19.8, 6.6)])
		Kind.LOCK:
			line.call([Vector2(5, 11), Vector2(19, 11), Vector2(19, 20.4), Vector2(5, 20.4), Vector2(5, 10)])
			canvas.draw_arc(at.call(12, 8.6), 4.4 * unit, PI, TAU, 18, color, width, true)
			line.call([Vector2(7.6, 8.6), Vector2(7.6, 11)])
			line.call([Vector2(16.4, 8.6), Vector2(16.4, 11)])
		Kind.EDIT:
			line.call([Vector2(4.4, 19.6), Vector2(5.4, 15), Vector2(16.2, 4.2), Vector2(19.8, 7.8), Vector2(9, 18.6), Vector2(4.4, 19.6)])
			line.call([Vector2(13.6, 6.8), Vector2(17.2, 10.4)])
		Kind.WIFI:
			for reach: float in [6.0, 11.0]:
				canvas.draw_arc(at.call(12, 18.4), reach * unit, deg_to_rad(222), deg_to_rad(318), 20, color, width, true)
			canvas.draw_circle(at.call(12, 18), 1.7 * unit, color, true, -1, true)
		Kind.FILTER:
			for row: Array in [[6.0, 15.4], [12.0, 8.6], [18.0, 13.4]]:
				line.call([Vector2(3.4, row[0]), Vector2(20.6, row[0])])
				canvas.draw_circle(at.call(row[1], row[0]), 2.5 * unit, color, true, -1, true)
		Kind.COPY:
			line.call([Vector2(8.4, 8.4), Vector2(20, 8.4), Vector2(20, 20.4), Vector2(8.4, 20.4), Vector2(8.4, 7.4)])
			line.call([Vector2(4, 15.6), Vector2(4, 3.6), Vector2(15.6, 3.6)])
		Kind.SOUND:
			line.call([Vector2(3.6, 9.4), Vector2(7.4, 9.4), Vector2(12, 5), Vector2(12, 19), Vector2(7.4, 14.6), Vector2(3.6, 14.6), Vector2(3.6, 8.6)])
			for reach: float in [4.0, 8.0]:
				canvas.draw_arc(at.call(12.4, 12), reach * unit, deg_to_rad(-48), deg_to_rad(48), 14, color, width, true)
		Kind.MUSIC:
			line.call([Vector2(9, 17.6), Vector2(9, 5.4), Vector2(19, 3.6), Vector2(19, 15.6)])
			canvas.draw_circle(at.call(6.6, 17.8), 2.6 * unit, color, true, -1, true)
			canvas.draw_circle(at.call(16.6, 15.8), 2.6 * unit, color, true, -1, true)
