extends Control

## A moldura das telas fora da partida: fundo, navegação e área que rola.
##
## No telefone a navegação fica embaixo, ao alcance do polegar. Em tela larga
## vai para a lateral, e o conteúdo é centrado numa largura legível. A tela
## escuta `layout_changed` e se remonta quando a largura muda de faixa.

signal layout_changed

const UI := preload("res://core/telas/HubUI.gd")
const Glyph := TableGlyph.Kind

const RAIL := 168.0
const BAR := 112.0
const SIDE := 24
const MAX_WIDTH := 1720.0

const PLACES := [
	["home", "HUB_HOME", Glyph.HOME, "res://core/telas/MainMenu.tscn"],
	["games", "HUB_GAMES", Glyph.GRID, "res://core/telas/MenuJogos.tscn"],
	["online", "HUB_ONLINE", Glyph.GLOBE, "res://core/telas/LobbyScreen.tscn"],
	["profile", "HUB_PROFILE", Glyph.PERSON, "res://core/telas/PerfilScreen.tscn"],
]

## Faixa fixa no alto e coluna que rola.
var top: VBoxContainer
var body: VBoxContainer
var scroll: ScrollContainer
var wide := false

var _active := ""
var _back := ColorRect.new()
var _area := VBoxContainer.new()
var _top_margin := MarginContainer.new()
var _body_margin := MarginContainer.new()
var _nav := Panel.new()
var _call := MarginContainer.new()
var _nav_box: BoxContainer
var _nav_visible := true
var _measured := Vector2.ZERO


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)
	_back.color = UI.BACK
	_back.mouse_filter = MOUSE_FILTER_IGNORE
	_back.set_anchors_preset(PRESET_FULL_RECT)
	add_child(_back)

	_area.add_theme_constant_override("separation", 0)
	_area.mouse_filter = MOUSE_FILTER_PASS
	_area.set_anchors_preset(PRESET_FULL_RECT)
	add_child(_area)
	_call.name = "Convite"
	_call.visible = false
	_area.add_child(_call)
	_top_margin.mouse_filter = MOUSE_FILTER_PASS
	_area.add_child(_top_margin)
	top = UIKit.vbox(14)
	_top_margin.add_child(top)
	top.child_order_changed.connect(_place.call_deferred)

	scroll = UIKit.rolagem()
	scroll.follow_focus = true
	_slim(scroll)
	_area.add_child(scroll)
	_body_margin.mouse_filter = MOUSE_FILTER_PASS
	_body_margin.size_flags_horizontal = SIZE_EXPAND_FILL
	_body_margin.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.add_child(_body_margin)
	body = UIKit.vbox(32)
	body.size_flags_horizontal = SIZE_EXPAND_FILL
	_body_margin.add_child(body)

	_nav.name = "Navegacao"
	add_child(_nav)


## `active` é o id do lugar em destaque; vazio não acende nenhum.
func setup(active: String) -> void:
	_active = active


func _ready() -> void:
	wide = size.x >= UI.WIDE
	_build_nav()
	_place()
	resized.connect(_place)
	FriendsService.changed.connect(_show_invite)
	NetworkManager.state_changed.connect(func(_state: int) -> void: _show_invite())
	_show_invite()


## Refaz a navegação e as margens: idioma novo ou faixa do alto que mudou.
func refresh() -> void:
	_build_nav()
	_place()


func set_nav_visible(value: bool) -> void:
	if value == _nav_visible:
		return
	_nav_visible = value
	_place()


## Largura do conteúdo, já sem margens nem navegação.
func content_width() -> float:
	return maxf(320.0, _area_rect().size.x - 2 * _side())


func _area_rect() -> Rect2:
	var cut := JogosSafeArea.insets(get_viewport())
	var left := cut.x + (RAIL if wide and _nav_visible else 0.0)
	var foot := cut.w + (BAR if not wide and _nav_visible else 0.0)
	return Rect2(left, cut.y, size.x - left - cut.z, size.y - cut.y - foot)


func _side() -> int:
	var spare := (_area_rect().size.x - MAX_WIDTH) / 2
	return maxi(48 if wide else SIDE, int(spare))


func _place() -> void:
	if not is_inside_tree() or size.x < 1.0:
		return
	var turned := (size.x >= UI.WIDE) != wide
	if turned:
		wide = not wide
		_build_nav()
	var area := _area_rect()
	_area.set_anchors_preset(PRESET_TOP_LEFT)
	_area.position = area.position
	_area.size = area.size
	for margin: MarginContainer in [_top_margin, _body_margin, _call]:
		margin.add_theme_constant_override("margin_left", _side())
		margin.add_theme_constant_override("margin_right", _side())
	_top_margin.add_theme_constant_override("margin_top", 20)
	_top_margin.add_theme_constant_override("margin_bottom", 16)
	_top_margin.visible = top.get_child_count() > 0
	_body_margin.add_theme_constant_override("margin_top", 4 if _top_margin.visible else 24)
	_body_margin.add_theme_constant_override("margin_bottom", 32)
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if wide \
		else ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_place_nav()
	# Só avisa depois da primeira medida: quem monta a tela já leu a largura.
	if _measured != Vector2.ZERO and (turned or absf(size.x - _measured.x) > 60.0):
		_measured = size
		layout_changed.emit()
	_measured = size


func _place_nav() -> void:
	_nav.visible = _nav_visible
	var cut := JogosSafeArea.insets(get_viewport())
	_nav.set_anchors_preset(PRESET_TOP_LEFT)
	if wide:
		_nav.position = Vector2.ZERO
		_nav.size = Vector2(RAIL + cut.x, size.y)
		_nav_box.position = Vector2(cut.x, cut.y + 24)
		_nav_box.size = Vector2(RAIL, 0)
	else:
		_nav.position = Vector2(0, size.y - BAR - cut.w)
		_nav.size = Vector2(size.x, BAR + cut.w)
		_nav_box.position = Vector2(8, 0)
		_nav_box.size = Vector2(size.x - 16, BAR)


## O convite de um amigo aparece em qualquer tela fora da partida.
func _show_invite() -> void:
	UI.clear(_call)
	_call.visible = not FriendsService.invites.is_empty() and NetworkManager.state in [
		NetworkManager.State.OFFLINE, NetworkManager.State.ONLINE_UNAVAILABLE]
	for item in _nav_box.get_children() if _nav_box != null else []:
		item.queue_redraw()
	if not _call.visible:
		return
	var entry: Dictionary = FriendsService.invites.back()
	var panel := UI.surface(16, UI.RAISED)
	var row := HFlowContainer.new()
	row.mouse_filter = MOUSE_FILTER_PASS
	row.add_theme_constant_override("h_separation", 12)
	row.add_theme_constant_override("v_separation", 12)
	panel.add_child(row)
	var text := UI.paragraph(tr("FRIENDS_CALLS") % [entry["handle"],
		GameCatalog.find_by_id(str(entry["game"])).display_name()], UIKit.FONTE_CORPO, UI.TEXT)
	text.custom_minimum_size.x = 300
	text.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(text)
	var later := UI.button(tr("FRIENDS_LATER"), FriendsService.dismiss.bind(entry), UI.Look.QUIET)
	later.name = "BtnAgoraNao"
	row.add_child(later)
	var go := UI.button(tr("NET_JOIN"), func() -> void:
		FriendsService.dismiss(entry)
		SceneManager.goto_scene(PLACES[2][3], {"args": {"join": str(entry["code"])}}), UI.Look.PRIMARY)
	go.name = "BtnAceitarConvite"
	row.add_child(go)
	_call.add_theme_constant_override("margin_top", 16)
	_call.add_child(panel)


func _build_nav() -> void:
	UI.clear(_nav)
	_nav.add_theme_stylebox_override("panel", UI.box(Color("1b1518"), 0))
	_nav_box = VBoxContainer.new() if wide else HBoxContainer.new()
	_nav_box.mouse_filter = MOUSE_FILTER_IGNORE
	_nav_box.add_theme_constant_override("separation", 8 if wide else 0)
	_nav.add_child(_nav_box)
	for place: Array in PLACES:
		_nav_box.add_child(_nav_item(place[0], tr(place[1]), place[2], place[3]))


func _nav_item(id: String, text: String, glyph: TableGlyph.Kind, scene: String) -> Button:
	var on := id == _active
	var item := UI.button("", _go.bind(id, scene), UI.Look.QUIET)
	item.name = "Nav_" + id
	item.accessibility_name = text
	item.size_flags_horizontal = SIZE_EXPAND_FILL
	item.custom_minimum_size = Vector2(UIKit.TOQUE_MIN, 124.0 if wide else BAR)
	item.set_meta("allow_overlay", true)
	var font := item.get_theme_font("font")
	item.draw.connect(func() -> void:
		var ink := UI.ACCENT if on else UI.MUTED
		var middle := item.size.x * 0.5
		TableGlyph.draw(item, glyph, Rect2(middle - 20, item.size.y * 0.5 - 40, 40, 40), ink)
		item.draw_string(font, Vector2(0, item.size.y * 0.5 + 33), text, HORIZONTAL_ALIGNMENT_CENTER,
			item.size.x, UIKit.FONTE_MIUDA, UI.TEXT if on else UI.MUTED)
		if id == "profile" and FriendsService.waiting() > 0:
			item.draw_circle(Vector2(middle + 22, item.size.y * 0.5 - 38), 9, TableStyle.RED, true, -1, true)
		if on and wide:
			item.draw_rect(Rect2(0, item.size.y * 0.22, 5, item.size.y * 0.56), UI.ACCENT)
		elif on:
			item.draw_rect(Rect2(middle - 32, 0, 64, 5), UI.ACCENT))
	return item


func _go(id: String, scene: String) -> void:
	if id == _active and SceneManager.current_path in ["", scene]:
		scroll.scroll_vertical = 0
		return
	SceneManager.goto_scene(scene)


## Barra de rolagem fina, na cor da tela.
static func _slim(target: ScrollContainer) -> void:
	var rail := target.get_v_scroll_bar()
	rail.custom_minimum_size.x = 8
	rail.add_theme_stylebox_override("scroll", UI.box(Color.TRANSPARENT, 4))
	for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
		rail.add_theme_stylebox_override(state, UI.box(UI.LINE if state == "grabber" else UI.MUTED, 4))
