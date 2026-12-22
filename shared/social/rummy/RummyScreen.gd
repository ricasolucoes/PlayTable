extends "res://shared/social/CardScreen.gd"

## Buraco, Cacheta e Pife em volta da mesma mesa. A regra é toda do motor. Esta
## tela cuida da mão, dos toques e dos botões; `RummyTable` desenha o resto.

const TABLE := preload("res://shared/social/rummy/RummyTable.gd")
const CARD := preload("res://shared/social/rummy/RummyCard.gd")
const LIFT := 22.0

var _table_view: TABLE
var _pile_box: Control
var _hand_box: Control
var _status_box: Control
var _action_box: Control
var _status: Label
var _history: Button
var _moves: Array[String] = []
## Face da mão e pose dela na mesa, para o voo da próxima jogada.
var _poses: Array[Dictionary] = []
var _mine := true
var _area := Rect2()
var _dropped := {}
var _shown := {}
var _old_msaa := Viewport.MSAA_DISABLED


## O alvo cobre só a parte visível da carta. O papel é maior e gira dentro dele.
class HandCard extends Button:
	var face: Control

	func drag_preview() -> Control:
		var holder := Control.new()
		var card := CARD.new(face.value, face.size.x)
		holder.add_child(card)
		holder.resized.connect(func() -> void: card.position = (holder.size - card.size) * 0.5)
		return holder


class PileButton extends Button:
	var value := "?"
	var width := 100.0

	func drag_preview() -> Control:
		var holder := Control.new()
		var card := CARD.new(value, width)
		holder.add_child(card)
		holder.resized.connect(func() -> void: card.position = (holder.size - card.size) * 0.5)
		return holder


func _start() -> void:
	_safe.hide()
	# Carta inclinada sem suavização mostra degraus na borda.
	_old_msaa = get_viewport().msaa_2d
	get_viewport().msaa_2d = Viewport.MSAA_4X
	body.reparent(self, false)
	body.size_flags_horizontal = SIZE_FILL
	body.mouse_filter = MOUSE_FILTER_IGNORE
	_table_view = TABLE.new()
	_table_view.name = "Table"
	_table_view.phrase = _text
	_table_view.local = local_text
	_table_view.open = game_id == "buraco"
	_table_view.size_flags_vertical = SIZE_EXPAND_FILL
	body.add_child(_table_view)
	_pile_box = _layer("Piles")
	_status_box = _layer("StatusRow")
	_hand_box = _layer("Hand")
	_action_box = _layer("Actions")
	_controls = body
	for part: Control in [body, _pile_box, _status_box, _hand_box, _action_box]:
		move_child(part, top_bar.get_index())
	_status = label("", 27)
	_status.name = "Status"
	# Sem isto a altura mínima segue a quebra de linha da largura anterior.
	_status.clip_text = true
	_status.add_theme_stylebox_override("normal", TableStyle.plate())
	_status.add_theme_color_override("font_color", TableStyle.GOLD)
	var header := top_bar.get_node("Linha")
	_history = button("", func() -> void: show_text(local_text("Histórico", "History", "Historial"), "\n\n".join(_moves)))
	_history.name = "History"
	_history.add_theme_font_size_override("font_size", 23)
	header.add_child(_history)
	header.move_child(_history, header.get_child_count() - 2)
	add_child(_drag)
	_drag.tap_group = self
	_drag.tapped.connect(act)
	_drag.moved.connect(_aim)
	_drag.dropped.connect(_drop_card)
	_drag.canceled.connect(_table_view.aim.bind(""))
	resized.connect(_layout)
	top_bar.layout_changed.connect(func(_metrics: MobileHudMetrics) -> void: _layout())
	_refresh("deal")


func _layer(title: String) -> Control:
	var box := Control.new()
	box.name = title
	box.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(box)
	return box


func _exit_tree() -> void:
	super._exit_tree()
	if _table_view:
		get_viewport().msaa_2d = _old_msaa


func _available(command: String) -> bool:
	return state.buttons.any(func(entry: Dictionary) -> bool: return entry.action == command)


# ---------------------------------------------------------------- comandos

func _redraw(action: String, mine: bool) -> void:
	_mine = mine
	super._redraw(action, mine)
	_mine = true


func _at(point: Vector2) -> Vector2:
	return point - _table_view.global_position


func _aim(action: String, point: Vector2) -> void:
	var command := "" if action in ["draw", "take"] else _table_view.target_at(_at(point))
	if command != "discard" and not _available(command):
		command = ""
	_table_view.aim(command)


## Preserva grupos já marcados. Descartar exige uma única carta, e a que não
## encaixar continua marcada para outra tentativa.
func _drop_card(action: String, point: Vector2) -> void:
	_table_view.aim("")
	if rules_panel.is_open():
		return
	if action in ["draw", "take"]:
		if _table_view.zone("hand").has_point(_at(point)):
			act(action)
		return
	var goal := _table_view.target_at(_at(point))
	if goal.is_empty():
		return
	var selected := false
	for card: Dictionary in state.hand:
		if card.get("selected", false):
			if card.get("action", "") != action:
				if goal == "discard" or not _is_selected(action):
					return
			selected = true
	if goal == "lay" and not _available("lay"):
		return
	if not selected and not play(action):
		return
	for i in state.hand.size():
		if state.hand[i].get("action", "") == action:
			_dropped = {state.hand[i].face: Transform2D(0.0, _at(point))}
	if not act(goal) and not selected:
		_refresh(action)
	_dropped = {}


func _is_selected(action: String) -> bool:
	return state.hand.any(func(c: Dictionary) -> bool: return c.get("action", "") == action and c.get("selected", false))


# ---------------------------------------------------------------- composição

func _table_area() -> Rect2:
	_recompute_mobile_hud_metrics()
	return mobile_hud_metrics.content_rect


func _arrange_room() -> void:
	if room == null or not is_inside_tree() or _table_view == null:
		return
	room.room_share = _table_view.room_share()
	room.arrange(_table_area())


## A barra avisa mudança de leiaute mais de uma vez ao abrir. Sem a área mudar,
## refazer a tela só cortaria a distribuição.
func _layout() -> void:
	if _table_view and _table_area() != _area:
		super._layout()


func _refresh(action: String) -> void:
	if not is_inside_tree() or _table_view == null:
		return
	_drag.cancel()
	var area := _table_area()
	_area = area
	_wide = area.size.x > area.size.y * 1.15
	body.position = area.position
	body.size = area.size
	for box: Control in [_pile_box, _status_box, _hand_box, _action_box]:
		box.position = area.position
		box.size = area.size
	_table_view.arrange(area.size, _wide)
	_arrange_room()
	var local := action in ["resize", "clear", "page", "hint", "sort"] or action.begins_with("card:")
	var moving := WalletService.animations_enabled() and not Quality3D.reduced_motion() and not local
	_update_history(action)
	var origins := {}
	if _mine:
		for pose in _poses:
			origins[pose.face] = pose.at
		origins.merge(_dropped, true)
	_table_view.tell(state, _shown, action, origins, moving)
	_table_view.accessibility_name = _text(state.score).replace("\n", ". ")
	_build_piles()
	_build_status()
	_build_hand(action, moving)
	_build_actions()
	# Em seleção, dois toques no mesmo ponto devem marcar e desmarcar.
	_drag.tap_group = null if _available("hint") else self
	_shown = state.duplicate(true)


func _update_history(action: String) -> void:
	if action in ["deal", "restart", "next"]:
		_moves.clear()
	_history.visible = not state.message.is_empty()
	if state.message.is_empty():
		return
	var last := ""
	for sentence: String in state.message.split(". ", false):
		last = _text(sentence.trim_suffix(".") + ".")
		if last not in _moves:
			_moves.append(last)
	_history.text = last + "  ›"
	_history.accessibility_name = local_text("Histórico", "History", "Historial") + " · " + last


func _clear(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		if child != _status:
			child.queue_free()


func _ring(color: Color) -> StyleBoxFlat:
	var ring := TableStyle.plate(Color.TRANSPARENT, color, 12)
	ring.set_border_width_all(4)
	ring.set_expand_margin_all(4)
	ring.shadow_size = 0
	return ring


func _bind(b: Button, command: String) -> void:
	b.button_mask = 0
	_drag.bind_source(b, command)
	SOCIAL_UI.connect_action(b, act.bind(command))
	b.set_meta("action", command)


# ---------------------------------------------------------------- monte e mão

func _build_piles() -> void:
	_clear(_pile_box)
	if game_id != "buraco" and state.rows.size() > 1:
		return
	var cards: Array = state.rows[0].cards
	_pile_tile("Stock", "draw", "?", _table_view.stock_rect())
	_pile_tile("DiscardPile", "take", cards[-1].face if not cards.is_empty() else "?", _table_view.discard_rect())


func _pile_tile(title: String, command: String, value: String, rect: Rect2) -> void:
	var tile: Control
	if _available(command):
		var b := PileButton.new()
		b.value = value
		b.width = _table_view.card_width()
		_bind(b, command)
		b.add_theme_stylebox_override("normal", _ring(TableStyle.GOLD))
		for key in ["hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(key, _ring(TableStyle.CREAM))
		tile = b
		for entry: Dictionary in state.buttons:
			if entry.action == command:
				tile.accessibility_name = _text(entry.label)
	else:
		tile = Control.new()
		tile.mouse_filter = MOUSE_FILTER_IGNORE
		tile.accessibility_name = _text("Monte ").strip_edges() if title == "Stock" else _text("Descarte") + " " + value
	tile.name = title
	var extent := Vector2(maxf(rect.size.x, UIKit.TOQUE_MIN), maxf(rect.size.y, UIKit.TOQUE_MIN))
	tile.position = rect.get_center() - extent * 0.5
	tile.size = extent
	_pile_box.add_child(tile)


## A mão some quando as suas cartas já estão abertas na mesa.
func _hand_open() -> bool:
	return game_id != "buraco" and _table_view.winner() == 0


## A carta que acabou de entrar, comparando as faces.
func _new_cards(action: String) -> Array[int]:
	var list: Array[int] = []
	if not _mine or action not in ["draw", "take"]:
		return list
	var old: Array = _shown.hand.map(func(c: Dictionary) -> String: return c.face)
	for i in state.hand.size():
		if state.hand[i].face in old:
			old.erase(state.hand[i].face)
		else:
			list.append(i)
	return list


func _build_hand(action: String, moving: bool) -> void:
	var before := _poses.duplicate()
	var fresh := _new_cards(action)
	_clear(_hand_box)
	_poses.clear()
	var zone := _table_view.zone("hand")
	_hand_box.position = _table_view_origin() + zone.position
	_hand_box.size = zone.size
	var total: int = state.hand.size()
	if total == 0 or _hand_open():
		return
	var pages := ceili(float(total) / PER_PAGE)
	if fresh.size() == 1:
		_page = floori(float(fresh[0]) / PER_PAGE)
	_page = clampi(_page, 0, pages - 1)
	var cards: Array = state.hand.slice(_page * PER_PAGE, (_page + 1) * PER_PAGE)
	var count := cards.size()
	var room := Rect2(Vector2.ZERO, zone.size)
	var touch := UIKit.TOQUE_MIN
	if pages > 1:
		_build_pager(pages, room)
		room = room.grow_individual(-touch - 6, 0, -touch - 6, 0)
	var rows := 1 if count * touch <= room.size.x * 0.98 else 2
	if rows == 2 and ceili(count * 0.5) * touch > room.size.x:
		rows = 3
	var columns := ceili(float(count) / rows)
	var width := minf(room.size.x / (1.0 + (maxi(columns, 5) - 1) * 0.94), (room.size.y - LIFT) / (CARD.RATIO + 0.84 * (rows - 1)))
	width = minf(minf(width, 176.0), (room.size.y - LIFT - touch * (rows - 1)) / CARD.RATIO)
	var stride := clampf(width + 4.0, touch, maxf(touch, (room.size.x - width) / maxi(1, columns - 1)))
	var extent := CARD.extent(width)
	var fall := clampf((room.size.y - LIFT - extent.y) / maxi(1, rows - 1), touch, extent.y + 6.0)
	var top := room.position.y + LIFT + maxf(0.0, room.size.y - LIFT - extent.y - fall * (rows - 1)) * 0.5
	for i in count:
		var line := floori(float(i) / columns)
		var in_line := mini(columns, count - line * columns)
		var slot := i % columns
		var side := (slot - (in_line - 1) * 0.5) / maxf(1.0, (columns - 1) * 0.5)
		var left := room.get_center().x - ((in_line - 1) * stride + width) * 0.5 + slot * stride
		var target := Rect2(left, top + line * fall, width if slot == in_line - 1 else minf(width, stride), extent.y if line == rows - 1 else minf(extent.y, fall))
		var tile := _hand_tile(cards[i])
		tile.name = "Hand_%d" % (_page * PER_PAGE + i)
		tile.position = target.position
		tile.size = Vector2(maxf(target.size.x, touch), maxf(target.size.y, touch))
		_hand_box.add_child(tile)
		var face := CARD.new(cards[i].face, width)
		face.show_behind_parent = false
		tile.add_child(face)
		if tile is HandCard:
			tile.face = face
		var chosen: bool = cards[i].get("selected", false)
		face.marked = chosen
		var rest := Transform2D(side * 0.022, extent * 0.5 + Vector2(0, side * side * 6.0 - (LIFT if chosen else 0.0)))
		face.place(rest)
		var home := zone.position + tile.position
		_poses.append({"face": cards[i].face, "at": Transform2D(rest.get_rotation(), home + rest.origin)})
		_move_in(face, rest, home, before, action, moving, i, fresh.has(_page * PER_PAGE + i), chosen)


func _table_view_origin() -> Vector2:
	return body.position


func _move_in(face: Control, rest: Transform2D, home: Vector2, before: Array, action: String, moving: bool, i: int, entering: bool, chosen: bool) -> void:
	var value: String = face.value
	if moving and action in ["deal", "restart", "next"]:
		face.value = "?"
		face.place(Transform2D(0.0, _table_view.stock_pose().origin - home))
		face.hide()
		face.fly(face.create_tween(), rest, 0.04 * i, 0.30, 20.0, value)
	elif moving and entering:
		var stock := action == "draw"
		face.value = "?" if stock else value
		var from := _table_view.stock_pose().origin if stock else _table_view.discard_rect().get_center()
		face.place(Transform2D(0.0, from - home))
		# Quem voa passa por cima das vizinhas até pousar.
		face.z_index = 2
		var tween := face.create_tween()
		face.fly(tween, rest, 0.0, 0.34, 26.0, value if stock else "")
		tween.tween_property(face, "z_index", 0, 0.0)
	elif WalletService.animations_enabled() and not Quality3D.reduced_motion() and action != "resize" and action != "page":
		# As outras se ajeitam a partir de onde estavam.
		for k in before.size():
			if before[k].face == value:
				var from: Transform2D = before[k].at
				from.origin -= home
				before.remove_at(k)
				if from.origin.distance_to(rest.origin) > 1.0:
					face.place(from)
					face.fly(face.create_tween(), rest, 0.0, 0.12 if chosen or action.begins_with("card:") else 0.20, 0.0)
				return


func _hand_tile(data: Dictionary) -> Control:
	var tile: Control
	var selected: bool = data.get("selected", false)
	if data.has("action"):
		var b := HandCard.new()
		_bind(b, data.action)
		b.set_meta("selected", selected)
		for key in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(key, StyleBoxEmpty.new())
		b.add_theme_stylebox_override("focus", _ring(TableStyle.GOLD))
		tile = b
	else:
		tile = Control.new()
		tile.mouse_filter = MOUSE_FILTER_IGNORE
	tile.accessibility_name = data.face + (local_text(" selecionada", " selected", " seleccionada") if selected else "")
	return tile


func _build_pager(pages: int, room: Rect2) -> void:
	for step in [-1, 1]:
		var b := button("‹" if step < 0 else "›", _go_to.bind((_page + step + pages) % pages))
		b.name = "PreviousCards" if step < 0 else "NextCards"
		b.accessibility_name = local_text("Cartas anteriores", "Previous cards", "Cartas anteriores") if step < 0 \
			else local_text("Próximas cartas", "Next cards", "Siguientes cartas")
		b.text += "\n%d/%d" % [_page + 1, pages]
		_slim(b)
		b.size = Vector2(UIKit.TOQUE_MIN, minf(room.size.y - LIFT, 150))
		b.position = Vector2(0.0 if step < 0 else room.size.x - UIKit.TOQUE_MIN, LIFT + (room.size.y - LIFT - b.size.y) * 0.5)
		_hand_box.add_child(b)


# ---------------------------------------------------------------- estado e botões

## Uma placa só, com ordenar e dica dos lados.
func _build_status() -> void:
	_clear(_status_box)
	var zone := _table_view.zone("status")
	var left := zone.position.x
	var right := zone.end.x
	for entry: Dictionary in state.buttons:
		if entry.action not in ["sort", "hint"]:
			continue
		var b := button(_text(entry.label).replace(" ", "\n"), act.bind(entry.action))
		b.name = "Action_" + entry.action
		b.set_meta("action", entry.action)
		b.add_theme_font_size_override("font_size", 24)
		_slim(b)
		var wide_enough := 104.0 if entry.action == "sort" else UIKit.TOQUE_MIN
		if entry.action == "sort":
			b.position = Vector2(left, zone.position.y)
			left += wide_enough + GAP
		else:
			TableGlyph.apply(b, TableGlyph.Kind.HINT, _text(entry.label))
			right -= wide_enough + GAP
			b.position = Vector2(right + GAP, zone.position.y)
		_status_box.add_child(b)
		b.custom_minimum_size = Vector2.ONE * UIKit.TOQUE_MIN
		b.size = Vector2(wide_enough, UIKit.TOQUE_MIN)
	_status_box.add_child(_status)
	_say(_text(state.status), Rect2(left, zone.position.y, right - left, zone.size.y))


## Botão de altura fixa: a margem padrão não deixa caber duas linhas.
func _slim(b: Button) -> void:
	for key in ["normal", "hover", "pressed", "focus", "disabled"]:
		var style := b.get_theme_stylebox(key).duplicate() as StyleBox
		style.content_margin_top = 2
		style.content_margin_bottom = 2
		style.content_margin_left = 5
		style.content_margin_right = 5
		b.add_theme_stylebox_override(key, style)


func _say(text: String, rect := Rect2()) -> void:
	text = text.replace(" × ", "\u00a0×\u00a0")
	_status.text = text
	if rect.has_area():
		_status.custom_minimum_size = Vector2.ZERO
		_status.position = rect.position
		_status.size = rect.size
	var font := _status.get_theme_font("font")
	var px := 30
	while px > 18 and font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, _status.size.x - 24, px).y > UIKit.TOQUE_MIN - 10:
		px -= 1
	_status.add_theme_font_size_override("font_size", px)


func _caption(entry: Dictionary) -> String:
	return _text(entry.label)


## Uma fileira só. Com muitas opções, a letra diminui antes de o botão sair
## do lugar.
func _build_actions() -> void:
	_clear(_action_box)
	var commands: Array = state.buttons.filter(func(e: Dictionary) -> bool: return e.action not in ["sort", "hint"])
	if state.over:
		commands.append({"action": "restart", "label": local_text("Jogar de novo", "Play again", "Jugar otra vez")})
	if commands.is_empty():
		return
	var zone := _table_view.zone("actions")
	var free := zone.size.x - GAP * (commands.size() - 1)
	var font := _status.get_theme_font("font")
	var px := 31
	var widths: Array[float] = []
	var total := INF
	while total > free and px > 15:
		px -= 1
		widths.clear()
		total = 0.0
		for entry: Dictionary in commands:
			var need := maxf(UIKit.TOQUE_MIN, font.get_string_size(_caption(entry), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 28.0)
			widths.append(need)
			total += need
	var spare := maxf(0.0, free - total) / commands.size()
	if commands.size() == 1:
		spare = minf(spare, 348.0 - minf(348.0, widths[0]))
	var x := zone.position.x + (zone.size.x - total - spare * commands.size() - GAP * (commands.size() - 1)) * 0.5
	var main := ""
	for command in ["finish", "lay", "discard", "next", "restart", "draw"]:
		if commands.any(func(e: Dictionary) -> bool: return e.action == command):
			main = command
			break
	for i in commands.size():
		var command: String = commands[i].action
		var b := button(_caption(commands[i]), act.bind(command), command == main)
		b.name = "Action_" + command.validate_node_name()
		b.set_meta("action", command)
		b.add_theme_font_size_override("font_size", px)
		b.custom_minimum_size = Vector2(UIKit.TOQUE_MIN, UIKit.TOQUE_MIN)
		b.clip_text = true
		_slim(b)
		b.position = Vector2(x, zone.position.y)
		b.size = Vector2(widths[i] + spare, UIKit.TOQUE_MIN)
		_action_box.add_child(b)
		x += b.size.x + GAP
