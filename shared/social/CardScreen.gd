extends "res://shared/social/SocialScreen.gd"

## Só o motor conhece as cartas dos adversários. A tela desenha a vista do
## jogador e encaminha o comando associado à carta física ou ao botão.
const GAP := 8
const PER_PAGE := 12
const CARD_TEXT := preload("res://shared/social/CardText.gd")

var _page := 0
var _controls: VBoxContainer
var _wide := false
var _table_scroll: ScrollContainer
var _meld_targets: Dictionary = {}
@onready var _drag := preload("res://shared/ui/PieceDrag.gd").new()


class CardButton extends Button:
	func drag_preview() -> Control:
		var face := Face.new()
		face.value = get_child(0).value
		return face


class Face extends Control:
	var value: String

	func _draw() -> void:
		var area := Rect2(Vector2.ZERO, size)
		if value == "?":
			CardArt2D.draw_back(self, area)
		elif size.x < 126.0:
			# Em duas fileiras o índice de canto ficaria ilegível. Usamos
			# o mesmo naipe vetorial e tinta da mesa com um índice central.
			var suit := CardArt2D.suit_code(value.right(1))
			var ink := CardArt2D.ink_for(suit)
			var paper := StyleBoxFlat.new()
			paper.bg_color = CardArt2D.FACE_BG
			paper.border_color = CardArt2D.FACE_EDGE
			paper.set_corner_radius_all(5)
			paper.set_border_width_all(2)
			draw_style_box(paper, area)
			var rank := value.left(-1)
			var px := maxi(1, roundi(size.x * 0.62))
			var baseline := Vector2(0, size.y * 0.47)
			draw_string_outline(ThemeDB.fallback_font, baseline, rank, HORIZONTAL_ALIGNMENT_CENTER, size.x, px, 1, ink)
			draw_string(ThemeDB.fallback_font, baseline, rank, HORIZONTAL_ALIGNMENT_CENTER, size.x, px, ink)
			CardArt2D.draw_suit(self, Rect2(size * Vector2(0.28, 0.56), size * Vector2(0.44, 0.31)), suit, ink)
		else:
			CardArt2D.draw_table_face(self, area, value.left(-1), value.right(1))


func _start() -> void:
	add_child(_drag)
	_drag.tap_group = self
	_drag.tapped.connect(act)
	_drag.dropped.connect(_drop_card)
	resized.connect(_layout)
	_refresh("deal")


func _drop_card(action: String, point: Vector2) -> void:
	if rules_panel.is_open():
		return
	if not body.get_parent().get_global_rect().has_point(point):
		return
	var hand := _controls.get_node_or_null("Hand") as Control
	if action in ["draw", "take"]:
		if hand and hand.get_global_rect().has_point(point):
			act(action)
		return
	if not _table_scroll.get_parent().get_global_rect().has_point(point):
		return
	if game_id in ["buraco", "cacheta", "pife"]:
		# Preserva grupos já marcados. Descartar exige uma única carta.
		var drop_action := ""
		if not _table_scroll.get_global_rect().has_point(point):
			return
		for target: Control in _meld_targets:
			if target.get_global_rect().has_point(point):
				drop_action = _meld_targets[target]
				if drop_action.is_empty():
					return
				break
		if drop_action.is_empty():
			return
		var selected := false
		for card: Dictionary in state.hand:
			if card.get("selected", false):
				if card.get("action", "") != action:
					return
				selected = true
		if not selected and not play(action):
			return
		# Se a carta não encaixar, mantenha a seleção e a vez do jogador.
		if not act(drop_action) and not selected:
			_refresh(action)
	else:
		act(action)


func _layout() -> void:
	_refresh.call_deferred("resize")


func act(action: String) -> bool:
	if action == "hint" and net_active():
		return false
	if action == "restart":
		restart()
		# Em rede isto só pede: a mesa nova chega por `_on_net_restart()`.
		if net_active():
			return true
	elif not play(action):
		return false
	if action in ["restart", "next", "sort", "discard"]:
		_page = 0
	elif action == "hint":
		for index in state.hand.size():
			if state.hand[index].get("selected", false):
				_page = floori(float(index) / PER_PAGE)
				break
	AudioManager.play_card_flip()
	_refresh(action)
	return true


func _redraw(action: String, mine: bool) -> void:
	if action in ["restart", "next"] or (mine and action.begins_with("discard")):
		_page = 0
	AudioManager.play_card_flip()
	_refresh(action)


func rules() -> String:
	return CARD_TEXT.rules(game_id, TranslationServer.get_locale().left(2), super.rules(), people())


func _text(value: String) -> String:
	return CARD_TEXT.display(value, TranslationServer.get_locale().left(2))


func _refresh(action: String) -> void:
	if not is_inside_tree():
		return
	_drag.cancel()
	var offset := 0
	if is_instance_valid(_table_scroll) and (action.begins_with("card:") or action in ["sort", "hint", "clear"]):
		offset = _table_scroll.scroll_vertical
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()
	# O espaço restante admite a barra da rolagem externa em paisagem.
	var width := size.x - _safe.get_theme_constant("margin_left") - _safe.get_theme_constant("margin_right") - 16
	_wide = width >= 880 and size.x > size.y
	var side_score := _wide and game_id in ["buraco", "cacheta", "pife"]
	var score := UIKit.cartao(false)
	score.name = "Score"
	score.add_child(label(_text(state.score), 27 if game_id == "buraco" or side_score else 30))
	if not side_score:
		body.add_child(score)
	var moving := WalletService.animations_enabled() and action not in ["resize", "clear", "page", "hint"] and not action.begins_with("card:")
	_controls = body
	var board_parent: Container = body
	var board_width := width
	if _wide:
		var row := UIKit.hbox(14)
		row.size_flags_vertical = SIZE_EXPAND_FILL
		body.add_child(row)
		board_parent = row
		if side_score:
			var overview := UIKit.vbox(8)
			overview.size_flags_horizontal = SIZE_EXPAND_FILL
			row.add_child(overview)
			overview.add_child(score)
			board_parent = overview
		_controls = UIKit.vbox(10)
		_controls.alignment = BoxContainer.ALIGNMENT_CENTER
		var min_width := 568 if game_id == "buraco" else 472
		width = maxi(min_width, floori(width * 0.50))
		board_width -= width + 14
		_controls.custom_minimum_size.x = width
	_table(board_parent, board_width, moving)
	if _wide:
		body.get_child(-1).add_child(_controls)
	if offset > 0:
		_table_scroll.set_deferred("scroll_vertical", offset)
	var status := label(_text(state.status), 27 if side_score else 32)
	status.name = "Status"
	status.add_theme_color_override("font_color", UIKit.OURO)
	_controls.add_child(status)
	_hand(width, moving)
	_actions(width)


func _table(parent: Container, width: float, moving: bool) -> void:
	var frame := UIKit.cartao(false)
	frame.name = "Table"
	frame.size_flags_vertical = SIZE_EXPAND_FILL
	var cloth := frame.get_theme_stylebox("panel") as StyleBoxFlat
	cloth.bg_color = Color("06382f82")
	cloth.border_color = Color("cca7619c")
	frame.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(frame)
	# Nas partidas longas as sequências baixadas rolam separadamente.
	# As ações e a mão continuam disponíveis enquanto se consulta a mesa.
	_table_scroll = UIKit.rolagem()
	_table_scroll.custom_minimum_size.y = 282
	frame.add_child(_table_scroll)
	var stack := UIKit.vbox(10)
	stack.size_flags_horizontal = SIZE_EXPAND_FILL
	stack.size_flags_vertical = SIZE_EXPAND_FILL
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	_table_scroll.add_child(stack)
	var area := width - 50
	_meld_targets.clear()
	var rows: Array = state.rows
	var rummy := game_id in ["buraco", "cacheta", "pife"]
	for i in rows.size():
		var row: Dictionary = rows[i]
		var caption := label(_text(row.title), 27)
		caption.add_theme_color_override("font_color", UIKit.OURO_FRACO)
		stack.add_child(caption)
		var cards: Array = row.get("cards", []).duplicate(true)
		if rummy and i == 0:
			var stock := {"face":"?"}
			for entry: Dictionary in state.buttons:
				if entry.action == "draw":
					stock.action = "draw"
					stock.label = entry.label
				elif entry.action == "take" and not cards.is_empty():
					cards[-1].action = "take"
					cards[-1].label = entry.label
			cards.push_front(stock)
		if not cards.is_empty():
			var compact := rows.size() > 2 and (rummy or _wide)
			var first := stack.get_child_count() - 1
			_lineup(stack, cards, area, 90.0 if compact else 160.0, false, moving)
			if rummy and i == 0 and cards.size() > 1:
				var pile := stack.get_child(-1).get_child(-1) as Control
				pile.name = "DiscardPile"
				_meld_targets[pile] = "discard"
			if game_id == "buraco" and i > 0:
				for j in range(first, stack.get_child_count()):
					_meld_targets[stack.get_child(j)] = row.get("drop_action", "")
	if not state.message.is_empty():
		stack.add_child(label(_text(state.message), 27))


func _hand(width: float, moving: bool) -> void:
	var cards: Array = state.hand
	if cards.is_empty():
		return
	var pages := ceili(float(cards.size()) / PER_PAGE)
	_page = clampi(_page, 0, pages - 1)
	var hand := UIKit.vbox(10)
	hand.name = "Hand"
	_controls.add_child(hand)
	if pages > 1:
		var pager := UIKit.hbox()
		var previous := button("‹", _go_to.bind((_page + pages - 1) % pages))
		previous.name = "PreviousCards"
		previous.accessibility_name = local_text("Cartas anteriores", "Previous cards", "Cartas anteriores")
		pager.add_child(previous)
		pager.add_child(label("%d %s  ·  %d / %d" % [cards.size(), local_text("cartas", "cards", "cartas"), _page + 1, pages], 27))
		var following := button("›", _go_to.bind((_page + 1) % pages))
		following.name = "NextCards"
		following.accessibility_name = local_text("Próximas cartas", "Next cards", "Siguientes cartas")
		pager.add_child(following)
		hand.add_child(pager)
	var limit := 205
	if _wide:
		limit = 88 if cards.size() > 5 else 148
	elif size.y < 1080:
		limit = 134
	_lineup(hand, cards.slice(_page * PER_PAGE, (_page + 1) * PER_PAGE), width, limit, true, moving)


func _go_to(page: int) -> void:
	_page = page
	_refresh("page")


func _lineup(parent: VBoxContainer, cards: Array, width: float, limit: float, hand: bool, moving: bool) -> void:
	# Dividir igualmente deixa 5+4, em vez de 7+2, para uma mão de nove.
	var max_columns := maxi(1, floori((width + GAP) / (UIKit.TOQUE_MIN + GAP)))
	var lines := ceili(float(cards.size()) / max_columns)
	var columns := ceili(float(cards.size()) / lines)
	var card_width := minf(floorf((width + GAP) / columns) - GAP, limit)
	var row: HBoxContainer
	for i in cards.size():
		if i % columns == 0:
			row = UIKit.hbox(GAP)
			row.alignment = BoxContainer.ALIGNMENT_CENTER
			parent.add_child(row)
		var tile := _card(cards[i], card_width, moving, i)
		if hand:
			tile.name = "Hand_%d" % (_page * PER_PAGE + i)
		elif cards[i].has("action"):
			tile.name = "Stock" if cards[i].action == "draw" else "DiscardPile"
		row.add_child(tile)


func _card(data: Dictionary, width: float, moving: bool, slot: int) -> Control:
	var command: String = data.get("action", "")
	var selected: bool = data.get("selected", false)
	var tile: Control
	if command.is_empty():
		tile = Control.new()
		tile.mouse_filter = MOUSE_FILTER_IGNORE
	else:
		var b := CardButton.new()
		b.button_mask = 0
		_drag.bind_source(b, command)
		SOCIAL_UI.connect_action(b, act.bind(command))
		b.set_meta("action", command)
		b.set_meta("selected", selected)
		var trim := StyleBoxFlat.new()
		trim.set_corner_radius_all(6)
		trim.bg_color = UIKit.OURO if selected else Color(0, 0, 0, 0.20)
		trim.shadow_size = 4
		trim.shadow_color = Color(0, 0, 0, 0.32)
		b.add_theme_stylebox_override("normal", trim)
		var highlight := trim.duplicate() as StyleBoxFlat
		highlight.bg_color = UIKit.OURO if selected else UIKit.COLOR_ACCENT
		for key in ["hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(key, highlight)
		tile = b
	tile.accessibility_name = data.face if data.face != "?" else local_text("Carta fechada", "Face down", "Boca abajo")
	if data.has("label"):
		tile.accessibility_name = _text(data.label)
	if selected:
		tile.accessibility_name += local_text(" selecionada", " selected", " seleccionada")
	tile.custom_minimum_size = Vector2(width, roundf(width * 1.40))
	var face := Face.new()
	face.value = data.face
	face.mouse_filter = MOUSE_FILTER_IGNORE
	face.size = tile.custom_minimum_size - Vector2(8, 8)
	face.pivot_offset = face.size * 0.5
	face.position = Vector2(4, 4)
	tile.add_child(face)
	if selected:
		tile.add_theme_stylebox_override("focus", tile.get_theme_stylebox("normal"))
		face.position.y = -6
	# As cartas que já aceitam toque aparecem no próprio alvo desde o
	# primeiro quadro. Só as cartas públicas sem ação entram em movimento.
	if moving and command.is_empty():
		face.ready.connect(_deal.bind(face, slot))
	return tile


func _deal(face: Face, slot: int) -> void:
	var end := face.position
	face.position += Vector2(-16, -32)
	face.rotation = -0.09
	face.modulate.a = 0.0
	var delay := 0.025 * mini(slot, 6)
	var tween := face.create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(face, "modulate:a", 1.0, 0.12).set_delay(delay)
	tween.tween_property(face, "position", end, 0.20).set_delay(delay)
	tween.tween_property(face, "rotation", 0.0, 0.20).set_delay(delay)


func _actions(width: float) -> void:
	var commands: Array = state.buttons.duplicate()
	if state.over:
		commands.append({"action":"restart", "label":local_text("Jogar de novo", "Play again", "Jugar otra vez")})
	if commands.is_empty():
		return
	var container := UIKit.vbox(GAP)
	container.name = "Actions"
	# Ao selecionar uma carta, Descartar e Desmarcar ocupam uma segunda
	# linha. Reservá-la desde a compra mantém a mão sob o dedo.
	if game_id in ["buraco", "cacheta", "pife"] and width < 960.0:
		for entry: Dictionary in commands:
			if entry.action == "hint":
				container.custom_minimum_size.y = 94.0 + GAP + UIKit.TOQUE_MIN
				container.alignment = BoxContainer.ALIGNMENT_END
				break
	if net_active():
		commands = commands.filter(func(entry: Dictionary) -> bool: return entry.action != "hint")
	_controls.add_child(container)
	var row: HBoxContainer
	var used := 0.0
	for entry: Dictionary in commands:
		var command: String = entry.action
		var primary := command in ["next", "draw", "restart", "discard", "finish", "lay", "raise"]
		var b := button(_text(entry.label), act.bind(command), primary)
		b.name = "Action_" + command.validate_node_name()
		b.set_meta("action", command)
		var minimum := b.get_combined_minimum_size().x
		if not command.begins_with("guess/"):
			minimum += 16
		b.custom_minimum_size.x = minimum
		if row == null or used + minimum > width:
			row = UIKit.hbox(GAP)
			container.add_child(row)
			used = 0.0
		row.add_child(UIKit.expandir(b))
		used += minimum + GAP
