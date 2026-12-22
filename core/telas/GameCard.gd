extends RefCounted

## O cartão de jogo, o mesmo na tela inicial, nas categorias e no cassino:
## a capa inteira em cima e, embaixo, o nome e uma linha de contexto.

const TAP_BUTTON := preload("res://addons/jogos_core/input/jogos_tap_button.gd")
const CASINO_UI := preload("res://core/telas/CasinoUI.gd")
const COVER_SHADER := preload("res://shared/ui/rounded_cover.gdshader")
const UI := preload("res://core/telas/HubUI.gd")
const FILL := Color("211a1d")
const FILL_LIT := Color("30272b")
const MUTED := Color("bdb3ac")
const RADIUS := 18
const BAND := 96.0

## Corpos que o nome pode usar, do preferido ao piso de acessibilidade.
const TITLE_SIZES := [30, 28, 26]


## `art_height` é o mínimo da capa; em tela larga ela cresce junto com o cartão.
static func build(title: String, line: String, art: Texture2D, action: Callable,
		art_height := 184.0) -> Button:
	var card: Button = TAP_BUTTON.new()
	# Capa, faixa e texto ocupam o mesmo retângulo; só o botão recebe o toque.
	card.set_meta("allow_overlay", true)
	card.custom_minimum_size = Vector2(0, art_height + BAND)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.accessibility_name = "%s — %s" % [title, line] if line else title
	card.add_theme_font_size_override("font_size", UIKit.FONTE_MIUDA)
	UIKit.rolavel(card)
	card.add_theme_stylebox_override("normal", _plate(FILL))
	card.add_theme_stylebox_override("disabled", _plate(FILL))
	for state in ["hover", "pressed", "hover_pressed"]:
		card.add_theme_stylebox_override(state, _plate(FILL_LIT))

	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	column.add_theme_constant_override("separation", 0)
	card.add_child(column)

	var picture := TextureRect.new()
	picture.name = "Capa"
	picture.texture = art
	picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var paint := ShaderMaterial.new()
	paint.shader = COVER_SHADER
	paint.set_shader_parameter("corners", Vector4(RADIUS, RADIUS, 0, 0))
	picture.material = paint
	picture.draw.connect(func() -> void: paint.set_shader_parameter("extent", picture.size))
	column.add_child(picture)

	var band := MarginContainer.new()
	band.custom_minimum_size.y = BAND
	for side in ["margin_left", "margin_right"]:
		band.add_theme_constant_override(side, 14)
	column.add_child(band)
	var texts := UIKit.vbox(0)
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	band.add_child(texts)
	var name_label := UIKit.rotulo(title, TITLE_SIZES[0], TableStyle.CREAM)
	name_label.name = "Nome"
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.resized.connect(_fit_title.bind(name_label))
	texts.add_child(name_label)
	if line:
		var context := UIKit.rotulo(line, UIKit.FONTE_MIUDA, MUTED)
		context.name = "Contexto"
		context.clip_text = true
		context.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		texts.add_child(context)
	UI.focus_on_top(card, RADIUS)
	UIKit.ignorar_toque_dos_filhos(card)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# No telefone não existe passar o dedo por cima: o cartão escurece enquanto
	# está apertado para avisar que o toque pegou.
	card.button_down.connect(func() -> void: column.modulate = Color(0.78, 0.76, 0.74))
	card.button_up.connect(func() -> void: column.modulate = Color.WHITE)
	card.mouse_entered.connect(_zoom.bind(picture, 1.045))
	card.mouse_exited.connect(_zoom.bind(picture, 1.0))
	if action.is_valid():
		CASINO_UI.connect_action(card, action)
	return card


## O cartão de um jogo do catálogo. A capa vem depois, em segundo plano: abrir
## a tela não espera dezenas de imagens.
static func build_for(game: GameDefinition, line: String, action: Callable, art_height := 184.0) -> Button:
	var card := build(game.display_name(), line, null, action, art_height)
	var late := LateCover.new()
	late.path = art_path(game)
	late.picture = card.find_child("Capa", true, false)
	card.add_child(late)
	return card


## Pede a capa quando o cartão chega perto da tela e a mostra quando carrega.
## Até lá o cartão escuro com o nome já está no lugar e já responde ao toque.
class LateCover extends Node:
	const NEAR := 500.0
	var path := ""
	var picture: TextureRect
	var _asked := false

	func _ready() -> void:
		if path == "":
			queue_free()
		elif ResourceLoader.has_cached(path):
			picture.texture = load(path)
			queue_free()

	func _process(_delta: float) -> void:
		if not _asked:
			if picture.is_visible_in_tree() and picture.get_viewport_rect().grow(NEAR).intersects(picture.get_global_rect()):
				# Sem tela (testes), o renderizador de mentira não aceita textura
				# criada fora da thread principal.
				if DisplayServer.get_name() == "headless":
					picture.texture = load(path)
					queue_free()
				else:
					_asked = ResourceLoader.load_threaded_request(path) == OK
			return
		match ResourceLoader.load_threaded_get_status(path):
			ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				return
			ResourceLoader.THREAD_LOAD_LOADED:
				picture.texture = ResourceLoader.load_threaded_get(path)
				if not Quality3D.reduced_motion():
					picture.self_modulate.a = 0.0
					picture.create_tween().tween_property(picture, "self_modulate:a", 1.0, 0.18)
		queue_free()


## Selo pequeno no canto da capa: estrela de favorito ou cadeado de nível.
static func badge(card: Button, glyph: TableGlyph.Kind, color: Color) -> void:
	var mark := Panel.new()
	mark.name = "Selo"
	mark.add_theme_stylebox_override("panel", _plate(Color("141012e6"), 12))
	mark.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	mark.offset_left = -54
	mark.offset_right = -10
	mark.offset_top = 10
	mark.offset_bottom = 54
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.draw.connect(func() -> void: TableGlyph.draw(mark, glyph, Rect2(9, 9, 26, 26), color))
	card.add_child(mark)


static func _plate(fill: Color, radius := RADIUS) -> StyleBoxFlat:
	var out := StyleBoxFlat.new()
	out.bg_color = fill
	out.set_corner_radius_all(radius)
	return out


static func _zoom(picture: TextureRect, amount: float) -> void:
	if Quality3D.reduced_motion() or not picture.is_inside_tree():
		return
	var paint := picture.material as ShaderMaterial
	var from: Variant = paint.get_shader_parameter("zoom")
	picture.create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC).tween_method(
		func(value: float) -> void: paint.set_shader_parameter("zoom", value),
		1.0 if from == null else float(from), amount, 0.22)


static func _fit_title(label: Label) -> void:
	var font := label.get_theme_font("font")
	var chosen: int = TITLE_SIZES[-1]
	for px: int in TITLE_SIZES:
		if font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= label.size.x:
			chosen = px
			break
	if label.get_theme_font_size("font_size") != chosen:
		label.add_theme_font_size_override("font_size", chosen)


## A capa do jogo. O cassino guarda as artes quadradas em `shared/casino/art`.
static func art_of(game: GameDefinition) -> Texture2D:
	var path := art_path(game)
	return load(path) if path != "" else null


static func art_path(game: GameDefinition) -> String:
	var id := GameCatalog.game_id_of(game)
	for path: String in ["res://games/%s/intro.jpg" % id, "res://shared/casino/art/%s.png" % id]:
		if ResourceLoader.exists(path):
			return path
	return ""
