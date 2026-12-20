extends Button

const Table := preload("res://games/roleta_americana/RouletteTable.gd")
var value: int
var selected := false


func _init(amount: int) -> void:
	# PieceDrag decide entre rolar, tocar e arrastar. O botão mantém o teclado.
	button_mask = 0
	value = amount
	name = "Chip%d" % amount
	tooltip_text = tr("ROULETTE_CHIP") % WalletService.format_coins(value)
	accessibility_name = tooltip_text
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for style in ["normal", "pressed", "hover", "disabled", "focus", "hover_pressed"]:
		add_theme_stylebox_override(style, StyleBoxEmpty.new())
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


func drag_preview() -> Control:
	var chip = get_script().new(value)
	chip.name = "DraggedChip"
	chip.selected = true
	return chip


func update_state(chosen: int, remaining: int) -> void:
	disabled = remaining < value
	selected = chosen == value and not disabled
	modulate.a = 0.38 if disabled else 1.0
	accessibility_description = tr("ROULETTE_CHOSEN") if selected else ""
	queue_redraw()


func _draw() -> void:
	var radius := minf(size.x, size.y) * 0.48
	if has_focus() and not selected:
		draw_rect(Rect2(Vector2.ONE, size - Vector2.ONE * 2), Color.WHITE, false, 2.0)
	var label := str(value) if value < 1000 else "%dK" % (value / 1000)
	Table.draw_chip(self, size / 2, radius if selected else radius * 0.92,
		Table.CHIP_COLORS[value], label, selected)
	if selected:
		var badge := size / 2 + Vector2(radius * 0.68, -radius * 0.68)
		draw_circle(badge, 11, UIKit.OURO)
		draw_polyline(PackedVector2Array([badge + Vector2(-6, 0), badge + Vector2(-1, 5),
			badge + Vector2(6, -5)]), Color("#142633"), 3.0, true)
