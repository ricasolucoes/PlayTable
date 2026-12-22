extends RefCounted

## Peças das telas fora da partida: início, catálogo, perfil e salas.
##
## O fundo é escuro e quase neutro para a capa dos jogos ser a cor da tela. O
## âmbar aparece em dois lugares só: na ação principal e no que está ativo.
## Superfície não tem contorno; quem contorna é o foco e a seleção.

const CASINO_UI := preload("res://core/telas/CasinoUI.gd")
const COVER_SHADER := preload("res://shared/ui/rounded_cover.gdshader")

const BACK := Color("141012")
const SURFACE := Color("211a1d")
const RAISED := Color("30272b")
const PRESSED := Color("3d3237")
const LINE := Color("3a3034")
const ACCENT := TableStyle.AMBER
const TEXT := TableStyle.CREAM
const MUTED := Color("bdb3ac")

const RADIUS := 20
const RADIUS_SMALL := 14
const GAP := 16

## Título de tela, título de seção e número em destaque.
const FONT_PAGE := 40
const FONT_SECTION := 32
const FONT_NUMBER := 38

enum Look { PLAIN, PRIMARY, QUIET }

## A partir daqui a navegação vai para a lateral e a tela ganha colunas.
const WIDE := 1200.0


# ---------------------------------------------------------------- superfícies

static func box(color: Color, radius := RADIUS, pad := 0.0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(pad)
	return style


static func ring(style: StyleBoxFlat, color: Color, width := 3) -> StyleBoxFlat:
	var out := style.duplicate() as StyleBoxFlat
	out.border_color = color
	out.set_border_width_all(width)
	return out


static func surface(pad := 20.0, color := SURFACE) -> PanelContainer:
	var panel := PanelContainer.new()
	# Em STOP o painel engoliria o arrasto que rola a tela.
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_theme_stylebox_override("panel", box(color, RADIUS, pad))
	return panel


static func label(text: String, px := UIKit.FONTE_CORPO, color := TEXT) -> Label:
	var out := UIKit.rotulo(text, px, color)
	out.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	return out


static func trimmed(text: String, px := UIKit.FONTE_CORPO, color := TEXT) -> Label:
	var out := label(text, px, color)
	out.clip_text = true
	out.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return out


static func paragraph(text: String, px := UIKit.FONTE_MIUDA, color := MUTED) -> Label:
	var out := label(text, px, color)
	out.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return out


## Título de seção com um recado curto à direita.
static func section(title: String, note := "") -> HBoxContainer:
	var row := UIKit.hbox(12)
	row.add_child(trimmed(title, FONT_SECTION))
	if note != "":
		var aside := label(note, UIKit.FONTE_MIUDA, MUTED)
		aside.size_flags_vertical = Control.SIZE_SHRINK_END
		row.add_child(aside)
	return row


static func grid(columns: int, gap := GAP) -> GridContainer:
	var out := GridContainer.new()
	out.columns = maxi(1, columns)
	out.mouse_filter = Control.MOUSE_FILTER_PASS
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out.add_theme_constant_override("h_separation", gap)
	out.add_theme_constant_override("v_separation", gap)
	return out


static func clear(host: Node) -> void:
	for child in host.get_children():
		host.remove_child(child)
		child.queue_free()


static func empty(text: String) -> PanelContainer:
	var panel := surface(28)
	var line := paragraph(text, UIKit.FONTE_CORPO)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(line)
	return panel


# --------------------------------------------------------------------- botões

## Toque, mouse, teclado e leitor de tela passam pelo mesmo caminho.
static func connect_action(button: Button, action: Callable) -> void:
	CASINO_UI.connect_action(button, func() -> void:
		if AudioManager:
			AudioManager.play_click()
		action.call())


static func style(button: Button, look := Look.PLAIN, radius := RADIUS_SMALL + 2) -> void:
	var rest := {Look.PLAIN: RAISED, Look.PRIMARY: ACCENT, Look.QUIET: Color(RAISED, 0.0)}[look] as Color
	var ink := TableStyle.DARK if look == Look.PRIMARY else TEXT
	var normal := box(rest, radius)
	normal.content_margin_left = 22
	normal.content_margin_right = 22
	normal.content_margin_top = 10
	normal.content_margin_bottom = 10
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = rest.lightened(0.10) if look != Look.QUIET else Color(RAISED, 0.7)
	var down := normal.duplicate() as StyleBoxFlat
	down.bg_color = rest.darkened(0.14) if look == Look.PRIMARY else PRESSED
	var off := normal.duplicate() as StyleBoxFlat
	off.bg_color = SURFACE
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", down)
	button.add_theme_stylebox_override("hover_pressed", down)
	button.add_theme_stylebox_override("disabled", off)
	button.add_theme_stylebox_override("focus", focus_ring(radius))
	for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, ink)
	button.add_theme_color_override("font_disabled_color", Color("8f8680"))
	for state in ["font_shadow_color", "font_outline_color"]:
		button.add_theme_color_override(state, Color.TRANSPARENT)


## O foco é desenhado por cima do estado do botão, só o contorno.
static func focus_ring(radius: int) -> StyleBoxFlat:
	var out := ring(box(Color.TRANSPARENT, radius), TEXT)
	out.draw_center = false
	return out


## Contorno de foco por cima do conteúdo. O estilo `focus` do botão é pintado
## atrás dos filhos, e a capa o esconderia.
static func focus_on_top(host: Button, radius := RADIUS) -> void:
	host.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var edge := Control.new()
	edge.name = "Foco"
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	edge.set_anchors_preset(Control.PRESET_FULL_RECT)
	var shape := focus_ring(radius)
	edge.draw.connect(func() -> void:
		# O foco que veio de um toque não se mostra; o do teclado, sim.
		if host.has_focus(true):
			edge.draw_style_box(shape, Rect2(Vector2.ZERO, edge.size)))
	host.draw.connect(edge.queue_redraw)
	host.add_child(edge)


static func button(text: String, action: Callable, look := Look.PLAIN) -> Button:
	var out := UIKit.botao(text)
	style(out, look)
	if action.is_valid():
		connect_action(out, action)
	return out


## Botão quadrado só com ícone. O nome vai para o leitor de tela.
static func icon_button(glyph: TableGlyph.Kind, text: String, action: Callable, look := Look.PLAIN) -> Button:
	var out := button("", action, look)
	TableGlyph.apply(out, glyph, text)
	return out


static func icon(glyph: TableGlyph.Kind, side := 34.0, color := MUTED) -> Control:
	var out := Control.new()
	out.custom_minimum_size = Vector2(side, side)
	out.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.draw.connect(func() -> void:
		TableGlyph.draw(out, glyph, Rect2((out.size - Vector2.ONE * side) * 0.5, Vector2.ONE * side), color))
	return out


## Superfície inteira que é um botão. O conteúdo vai em `slot(botão)`.
static func pressable(action: Callable, pad := 16.0, color := SURFACE) -> Button:
	var out := UIKit.botao("", UIKit.FONTE_MIUDA)
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Conteúdo e botão ocupam o mesmo retângulo de propósito.
	out.set_meta("allow_overlay", true)
	out.add_theme_stylebox_override("normal", box(color))
	out.add_theme_stylebox_override("hover", box(color.lightened(0.05)))
	out.add_theme_stylebox_override("pressed", box(color.lightened(0.09)))
	out.add_theme_stylebox_override("hover_pressed", box(color.lightened(0.09)))
	out.add_theme_stylebox_override("disabled", box(color))
	var slot := MarginContainer.new()
	slot.name = "Slot"
	slot.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		slot.add_theme_constant_override(side, int(pad))
	out.add_child(slot)
	focus_on_top(out)
	# `Button` não mede os filhos: a altura acompanha o conteúdo por aqui.
	slot.minimum_size_changed.connect(func() -> void:
		out.custom_minimum_size.y = maxf(UIKit.TOQUE_MIN, slot.get_combined_minimum_size().y))
	if action.is_valid():
		connect_action(out, action)
	return out


## Coloca o conteúdo de um `pressable` e tira os filhos do caminho do toque.
static func fill(host: Button, content: Control, spoken := "") -> void:
	var slot := host.get_node("Slot") as MarginContainer
	slot.add_child(content)
	host.accessibility_name = spoken
	UIKit.ignorar_toque_dos_filhos(host)
	host.custom_minimum_size.y = maxf(UIKit.TOQUE_MIN, slot.get_combined_minimum_size().y)


## Fileira de opções em que uma está valendo: abas, categorias, lugares.
## `options` é uma lista de `[id, texto]`; `prefix` vira o nome dos nós.
static func choices(options: Array, current: Variant, action: Callable, prefix := "Opcao", stretch := true) -> HBoxContainer:
	var row := UIKit.hbox(8)
	for option: Array in options:
		var item := button(option[1], action.bind(option[0]), Look.QUIET)
		item.name = prefix + str(option[0])
		item.toggle_mode = true
		for state in ["normal", "hover", "pressed", "hover_pressed"]:
			var pad := item.get_theme_stylebox(state).duplicate() as StyleBoxFlat
			pad.content_margin_left = 9
			pad.content_margin_right = 9
			if state.contains("pressed"):
				pad.bg_color = RAISED
				pad.border_color = ACCENT
				pad.border_width_bottom = 5
			item.add_theme_stylebox_override(state, pad)
		item.add_theme_color_override("font_color", MUTED)
		item.set_meta(&"choice", option[0])
		if stretch:
			item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(item)
	select(row, current)
	return row


static func select(row: Node, current: Variant) -> void:
	for item in row.get_children():
		if item is Button and item.has_meta(&"choice"):
			var on: bool = item.get_meta(&"choice") == current
			(item as Button).set_pressed_no_signal(on)
			if on and row.get_parent() is ScrollContainer:
				row.get_parent().ensure_control_visible.call_deferred(item)


## Trilho para uma fileira de opções: ocupa a largura toda e, no idioma em que
## os nomes não cabem, corre de lado com o dedo.
static func strip(row: HBoxContainer) -> ScrollContainer:
	var out := UIKit.rolagem(false, true)
	out.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	out.custom_minimum_size.y = UIKit.TOQUE_MIN
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out.add_child(row)
	return out


static func field(node_name: String, hint: String, submitted: Callable = Callable()) -> LineEdit:
	var out := LineEdit.new()
	out.name = node_name
	out.placeholder_text = hint
	out.accessibility_name = hint
	out.custom_minimum_size.y = UIKit.TOQUE_MIN
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out.add_theme_font_size_override("font_size", UIKit.FONTE_CORPO)
	out.add_theme_color_override("font_color", TEXT)
	out.add_theme_color_override("font_placeholder_color", Color("a0968f"))
	out.add_theme_color_override("caret_color", ACCENT)
	var normal := box(BACK, RADIUS_SMALL)
	normal.content_margin_left = 20
	normal.content_margin_right = 20
	normal.border_color = LINE
	normal.set_border_width_all(2)
	out.add_theme_stylebox_override("normal", normal)
	out.add_theme_stylebox_override("focus", focus_ring(RADIUS_SMALL))
	if submitted.is_valid():
		out.text_submitted.connect(func(_text: String) -> void: submitted.call())
	return out


# ---------------------------------------------------------------------- capas

## Imagem que cobre o retângulo, com os cantos pedidos.
static func cover(texture: Texture2D, corners := Vector4.ONE * RADIUS_SMALL) -> TextureRect:
	var out := TextureRect.new()
	out.texture = texture
	out.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	out.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	out.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paint := ShaderMaterial.new()
	paint.shader = COVER_SHADER
	paint.set_shader_parameter("corners", corners)
	out.material = paint
	# No desenho, e não no `resized`: esse não sai para quem é medido fora da árvore.
	out.draw.connect(func() -> void: paint.set_shader_parameter("extent", out.size))
	return out


static func thumb(texture: Texture2D, extent := Vector2(128, 72)) -> TextureRect:
	var out := cover(texture)
	out.custom_minimum_size = extent
	out.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return out


# ------------------------------------------------------------------- números

static func tile(value: String, caption: String) -> PanelContainer:
	var panel := surface(16)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var column := UIKit.vbox(0)
	panel.add_child(column)
	column.add_child(trimmed(value, FONT_NUMBER))
	column.add_child(trimmed(caption, UIKit.FONTE_MIUDA, MUTED))
	return panel


## Número e legenda na mesma linha, para um conjunto de estatísticas.
static func fact(value: String, caption: String) -> PanelContainer:
	var panel := surface(16)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := UIKit.hbox(12)
	panel.add_child(row)
	row.add_child(label(value, 34))
	var text := trimmed(caption, UIKit.FONTE_MIUDA, MUTED)
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(text)
	return panel


static func bar(value: int, total: int, color := ACCENT, height := 10.0) -> ProgressBar:
	var out := UIKit.barra(value, total, color, height)
	out.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	(out.get_theme_stylebox("background") as StyleBoxFlat).bg_color = LINE
	return out


## "1 partida", "12 partidas": o plural não sai de um "%d partidas" só.
static func counted(one: String, many: String, amount: int) -> String:
	return TranslationServer.translate(one) if amount == 1 \
		else String(TranslationServer.translate(many)) % amount


static func columns_for(width: float, smallest: float, gap := GAP, most := 6) -> int:
	return clampi(floori((width + gap) / (smallest + gap)), 1, most)


# ------------------------------------------------------------------ movimento

## O conteúdo novo entra clareando. Com movimento reduzido, já aparece pronto.
static func fade_in(target: CanvasItem, seconds := 0.18) -> void:
	if Quality3D.reduced_motion() or not target.is_inside_tree():
		return
	target.modulate.a = 0.0
	target.create_tween().tween_property(target, "modulate:a", 1.0, seconds)
