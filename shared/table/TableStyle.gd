class_name TableStyle
extends RefCounted

## A linguagem visual da mesa: placas escuras com filete de latão, botão
## principal âmbar e texto creme. Nasceu no Poker e vale para todos os jogos.

const GOLD := Color("ffda88")
const CREAM := Color("fff6db")
const DARK := Color("22151a")
const NIGHT := Color("181019ef")
const BRASS := Color("a57946")
const AMBER := Color("f6bc52")
const GREEN := Color("74ffbc")
const RED := Color("ff8f7d")
const MUTED := Color("bcb4ac")
const ROOM := Color("120d10")
const BUTTON := Color("27181bef")

## As quatro cores de ficha, na ordem das pilhas.
const CHIPS := [Color("b22730"), Color("1a539c"), Color("20836a"), Color("502387")]


static func plate(fill: Color = NIGHT, rim: Color = BRASS, radius := 16) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = rim
	style.set_border_width_all(2)
	style.set_corner_radius_all(radius)
	style.shadow_color = Color(0, 0, 0, 0.42)
	style.shadow_size = 5
	style.shadow_offset = Vector2(0, 3)
	return style


static func style_button(button: Button, primary := false) -> void:
	var normal := plate(AMBER if primary else BUTTON, GOLD if primary else BRASS, 20)
	normal.border_width_bottom = 5
	normal.content_margin_left = 9
	normal.content_margin_right = 9
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = normal.bg_color.lightened(0.10)
	hover.border_color = CREAM
	var down := normal.duplicate() as StyleBoxFlat
	down.bg_color = normal.bg_color.darkened(0.17)
	down.border_width_bottom = 2
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("focus", hover)
	button.add_theme_stylebox_override("pressed", down)
	button.add_theme_stylebox_override("disabled", plate(Color("241e20"), Color("4d4132")))
	for state in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color"]:
		button.add_theme_color_override(state, DARK if primary else CREAM)
	button.add_theme_color_override("font_disabled_color", Color("b2a696"))
	button.add_theme_font_size_override("font_size", 32 if primary else 28)
