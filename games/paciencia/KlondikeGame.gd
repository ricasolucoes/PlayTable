extends BaseGame

## KlondikeGame: Paciência Klondike 3D com Empilhamento Físico de Cartas, Cascatas e Fundações

const FOUNDATION_SUITS = [Card.Suit.SPADES, Card.Suit.HEARTS, Card.Suit.DIAMONDS, Card.Suit.CLUBS]
const SUIT_ICONS = ["♠", "♥", "♦", "♣"]

var stock: CardPile
var waste: CardPile
var foundations: Array[CardPile] = []
var tableau: Array[CardPile] = []

var selected_source: String = ""
var selected_card_idx: int = -1
var moves_count: int = 0

@onready var cards_root: Node3D = $CardsRoot
@onready var _picker := preload("res://shared/cards/SolitaireTable.gd").new()
var history: Array[Dictionary] = []
var btn_undo: Button
var btn_hint: Button

@onready var btn_stock: Button = $UI/TopRow/StockArea/BtnStock
@onready var btn_waste: Button = $UI/TopRow/StockArea/BtnWaste
@onready var foundation_buttons = [
	$UI/TopRow/Foundations/BtnF0,
	$UI/TopRow/Foundations/BtnF1,
	$UI/TopRow/Foundations/BtnF2,
	$UI/TopRow/Foundations/BtnF3
]
@onready var tableau_buttons = [
	$UI/Tableau/Col0,
	$UI/Tableau/Col1,
	$UI/Tableau/Col2,
	$UI/Tableau/Col3,
	$UI/Tableau/Col4,
	$UI/Tableau/Col5,
	$UI/Tableau/Col6
]

func _ready() -> void:
	var shell = $UI/GameShell
	shell.restart_requested.connect(_on_btn_restart_pressed)
	status_label = shell.status_label
	btn_restart = shell.btn_restart
	menu_scene_path = MENU_CARTAS
	env_3d = $TabletopEnvironment3D
	$UI/Tableau.hide()
	$UI/TopRow.set_meta("collapse_when_hidden", true)
	$UI/TopRow.hide()
	shell.level_label.hide()
	status_label.custom_minimum_size.y = 40
	status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var actions := UIKit.hbox(16)
	shell.get_node("ActionRail").add_child(actions)
	btn_undo = UIKit.botao("")
	btn_hint = UIKit.botao("")
	TableGlyph.apply(btn_undo, TableGlyph.Kind.UNDO, tr("SPIDER_UNDO_BUTTON"))
	TableGlyph.apply(btn_hint, TableGlyph.Kind.HINT, tr("SPIDER_HINT_BUTTON"))
	for button: Button in [btn_undo, btn_hint]:
		button.custom_minimum_size.x = 160
		TableStyle.style_button(button)
		actions.add_child(button)
	btn_undo.pressed.connect(_on_undo_pressed)
	btn_hint.pressed.connect(_on_hint_pressed)
	fit_table(Vector2(5.3, 1.0), Vector3.ZERO, 88)
	stock = CardPile.new()
	waste = CardPile.new()
	foundations.clear()
	for i in range(4): foundations.append(CardPile.new())
	tableau.clear()
	for i in range(7): tableau.append(CardPile.new())
	
	btn_stock.pressed.connect(_on_stock_pressed)
	btn_waste.pressed.connect(_on_waste_pressed)
	add_child(_picker)
	_picker.on_felt(self)
	_picker.attach(env_3d)
	_picker.move_requested.connect(_move_between_piles)
	_picker.lifting.connect(_select_pile)
	_picker.bind_projected("stock", btn_stock)
	_picker.bind_projected("waste", btn_waste)
	for i in range(4):
		foundation_buttons[i].pressed.connect(_on_foundation_pressed.bind(i))
		_picker.bind_projected("foundation_%d" % i, foundation_buttons[i])
	for i in range(7):
		tableau_buttons[i].pressed.connect(_on_tableau_col_pressed.bind(i))
		_picker.bind_projected(i, tableau_buttons[i])
		
	_start_new_game()

func _start_new_game() -> void:
	history.clear()
	btn_restart.hide()
	moves_count = 0
	game_over = false
	selected_source = ""
	selected_card_idx = -1
	
	var deck := Deck.create_standard_52()
	deck.shuffle()
	if AudioManager:
		AudioManager.play_shuffle()
	
	stock.clear()
	waste.clear()
	for f in foundations: f.clear()
	for col in tableau: col.clear()
	
	for c in range(7):
		for r in range(c + 1):
			var card := deck.draw()
			card.is_face_up = (r == c)
			tableau[c].push(card)
			
	while not deck.is_empty():
		var card := deck.draw()
		card.is_face_up = false
		stock.push(card)
		
	_picker.deal_next = true
	_update_ui()
	set_status(tr("KLONDIKE_TAP"))

func set_status(text: String) -> void:
	super(text)
	_picker.fit_line(status_label)


func _sync_3d_table() -> void:
	_picker.display(cards_root, tableau, stock, waste, foundations)


func _move_between_piles(_source: Variant, destination: Variant) -> void:
	if game_over or rules_panel.is_open() or selected_source.is_empty():
		return
	if destination is int:
		_on_tableau_col_pressed(destination)
	else:
		_on_foundation_pressed(destination.get_slice("_", 1).to_int())


func _update_ui() -> void:
	_sync_3d_table()
	_picker.mark()
	set_counter(moves_count, "SCORE_MOVES")
	btn_undo.disabled = history.is_empty()
	btn_stock.accessibility_name = tr("KLONDIKE_STOCK_COUNT") % stock.size()
	btn_stock.disabled = stock.is_empty() and waste.is_empty()
	btn_waste.disabled = waste.is_empty()
	btn_waste.accessibility_name = tr("KLONDIKE_WASTE") if waste.is_empty() else waste.peek().get_short_name()
	for i in foundations.size():
		foundation_buttons[i].accessibility_name = SUIT_ICONS[i] if foundations[i].is_empty() else foundations[i].peek().get_short_name()
	for i in tableau.size():
		var top := tableau[i].peek()
		tableau_buttons[i].accessibility_name = tr("KLONDIKE_COL_EMPTY") % (i + 1) if not top else \
			tr("KLONDIKE_COL_CARD") % [i + 1, top.get_display_value(), top.get_suit_symbol()]


func _push_history() -> void:
	var state := {"stock": stock.to_dict(), "waste": waste.to_dict(), "columns": [], "bases": []}
	for column in tableau:
		state.columns.append(column.to_dict())
	for base in foundations:
		state.bases.append(base.to_dict())
	history.append(state)
	if history.size() > 100:
		history.pop_front()


func _on_undo_pressed() -> void:
	if history.is_empty() or game_over:
		return
	var state: Dictionary = history.pop_back()
	stock = CardPile.from_dict(state.stock)
	waste = CardPile.from_dict(state.waste)
	for i in tableau.size():
		tableau[i] = CardPile.from_dict(state.columns[i])
	for i in foundations.size():
		foundations[i] = CardPile.from_dict(state.bases[i])
	moves_count -= 1
	_clear_selection_and_update()
	set_status(tr("SPIDER_UNDO"))


func _on_stock_pressed() -> void:
	if game_over or (stock.is_empty() and waste.is_empty()): return
	_push_history()
	selected_source = ""
	selected_card_idx = -1
	
	if stock.is_empty():
		while not waste.is_empty():
			var c := waste.pop()
			c.is_face_up = false
			stock.push(c)
		set_status(tr("KLONDIKE_STOCK_RESET"))
	else:
		var card := stock.pop()
		card.is_face_up = true
		waste.push(card)
		set_status(tr("KLONDIKE_CARD_TURNED"))
		
	moves_count += 1
	_update_ui()

func _on_waste_pressed() -> void:
	if selected_source == "waste":
		_deselect()
	else:
		_select_pile("waste", -1)


func _pile_for(id: Variant) -> CardPile:
	return tableau[id] if id is int else waste


func _source_id() -> Variant:
	if selected_source == "waste":
		return "waste"
	return selected_source.get_slice("_", 1).to_int()


func _destinations(id: Variant, row: int) -> Array:
	var source := _pile_for(id)
	var first := source.get_card(row)
	var targets := []
	if not first or not first.is_face_up:
		return targets
	if row == source.size() - 1:
		var f := KlondikeRules.find_auto_foundation_index(first, foundations, FOUNDATION_SUITS)
		if f >= 0:
			targets.append("foundation_%d" % f)
	for col in tableau.size():
		if not is_same(id, col) and KlondikeRules.can_place_on_tableau(first, tableau[col]):
			targets.append(col)
	return targets


func _select_pile(id: Variant, row: int) -> void:
	if game_over or rules_panel.is_open():
		return
	var source := _pile_for(id)
	if source.is_empty():
		return
	if row < 0 or not id is int:
		row = source.size() - 1
	if not KlondikeRules.can_move_run(source, row):
		return
	selected_card_idx = row
	selected_source = "tableau_%d" % id if id is int else "waste"
	var first := source.get_card(row)
	_picker.mark(id, row, _destinations(id, row))
	if id is int:
		var message := tr("KLONDIKE_PICKED_COL") % [first.get_display_value(), first.get_suit_symbol(), id + 1]
		set_status(message + _run_count(source.size() - row))
	else:
		set_status(tr("KLONDIKE_PICKED_WASTE") % [first.get_display_value(), first.get_suit_symbol()])


func _run_count(count: int) -> String:
	return " (×%d)" % count if count > 1 else ""


func _on_hint_pressed() -> void:
	if game_over:
		return
	# Mostra a própria jogada, dando preferência a abrir cartas fechadas.
	var fallback := []
	for id in range(tableau.size()) + ["waste"]:
		var source := _pile_for(id)
		for row in range(source.size() - 1, -1, -1):
			if not KlondikeRules.can_move_run(source, row):
				break
			var legal := _destinations(id, row)
			if id is int and row == 0:
				legal = legal.filter(func(dest): return dest is String or not tableau[dest].is_empty())
			if not legal.is_empty():
				if legal[0] is String or (row > 0 and not source.get_card(row - 1).is_face_up):
					_show_hint(id, row, legal[0])
					return
				if fallback.is_empty():
					fallback = [id, row, legal[0]]
			if id is String:
				break
	if not fallback.is_empty():
		_show_hint(fallback[0], fallback[1], fallback[2])
	else:
		_deselect()
		if not btn_stock.disabled:
			_picker.mark(null, -1, ["stock"])
			var direction := [tr("KLONDIKE_STOCK"), tr("KLONDIKE_WASTE")]
			if stock.is_empty():
				direction.reverse()
			set_status(" → ".join(direction))
		else:
			set_status(tr("SPIDER_HINT_NONE"))


func _show_hint(id: Variant, row: int, destination: Variant) -> void:
	_select_pile(id, row)
	_picker.mark(id, row, [destination])
	var card := _pile_for(id).get_card(row)
	var to := card.get_suit_symbol()
	if destination is int:
		var top := tableau[destination].peek()
		to = top.get_short_name() if top else tr("KLONDIKE_COL_EMPTY").replace("\n", " ") % (destination + 1)
	set_status("%s%s   →   %s" % [card.get_short_name(), _run_count(_pile_for(id).size() - row), to])


func _on_foundation_pressed(f_idx: int) -> void:
	if game_over or selected_source.is_empty():
		return
	_commit_move("foundation_%d" % f_idx, foundations[f_idx])


func _on_tableau_col_pressed(col_idx: int) -> void:
	if game_over:
		return
	if selected_source.is_empty():
		_select_pile(col_idx, _picker.pressed_row)
	elif is_same(_source_id(), col_idx):
		if _picker.pressed_row >= 0 and selected_card_idx != _picker.pressed_row:
			_select_pile(col_idx, _picker.pressed_row)
		else:
			_deselect()
	else:
		_commit_move(col_idx, tableau[col_idx])


func _commit_move(id: Variant, target: CardPile) -> void:
	var origin: Variant = _source_id()
	var source := _pile_for(origin)
	if id not in _destinations(origin, selected_card_idx):
		if id is int:
			set_status(tr("RULES_PACIENCIA_S1_2") if target.is_empty() else tr("KLONDIKE_BAD_MOVE"))
		else:
			set_status(tr("KLONDIKE_BAD_FOUNDATION"))
		return
	_push_history()
	var moved := source.get_card(selected_card_idx).get_short_name() + _run_count(source.size() - selected_card_idx)
	target.push_many(source.slice_from(selected_card_idx))
	if not source.is_empty():
		source.peek().is_face_up = true
	moves_count += 1
	_clear_selection_and_update()
	var destination := tr("SPIDER_COL_EMPTY").get_slice("\n", 0) % (id + 1) if id is int else tr("KLONDIKE_TO_FOUNDATION")
	set_status("✓ %s → %s" % [moved, destination])
	_check_win()


func _deselect() -> void:
	selected_source = ""
	selected_card_idx = -1
	_picker.mark()
	set_status(tr("KLONDIKE_UNPICKED"))


func _clear_selection_and_update() -> void:
	selected_source = ""
	selected_card_idx = -1
	_update_ui()


func _check_win() -> void:
	var total_found: int = 0
	for f in foundations: total_found += f.size()
	if total_found == 52:
		finish_game(tr("KLONDIKE_WIN"), true)
		_picker.celebrate(cards_root, tableau, stock, waste, foundations)
