extends BaseGame

## Dominó: a corrente serpenteia na mesa 3D e a mão fica apoiada na borda dela.

const Chain := preload("res://games/domino/DominoChain.gd")
const Piece := preload("res://games/domino/DominoPiece.gd")
const HandTile := preload("res://games/domino/HandTile.gd")
const Props := preload("res://games/domino/DominoProps.gd")

const FLIGHT := 0.36
const HAND_TILE := Vector2(92, 190)

var boneyard: Array[Dictionary] = []
var player_hand: Array[Dictionary] = []
var ai_hand: Array[Dictionary] = []
var board_chain: Array[Dictionary] = []

var left_end: int = -1
var right_end: int = -1

var is_player_turn: bool = true
var consecutive_passes: int = 0
## Sem rede só se joga contra a máquina; o cartão de queda lê isto.
var vs_ai: bool = true
var selected_tile_idx: int = -1

## Degrau de 1 a 10 do DifficultyManager. Vira a chance de a IA largar a
## avaliacao e sortear a pedra.
var ai_level: int = DifficultyManager.DEFAULT_LEVEL

## O que a IA aprendeu do jogador: cada vez que ele compra ou passa, ele diz
## que nao tem as duas pontas da mesa.
var ai_memoria: Dictionary = {}

## Partida com outros aparelhos: uma cadeira por pessoa que começou. A regra
## mora em `DominoTable`; aqui `player_hand`, `board_chain`, `boneyard`, as
## pontas e `is_player_turn` passam a ser o que a pessoa deste aparelho vê dela.
const DominoTable := preload("res://games/domino/DominoTable.gd")
var em_rede: bool = false
var table: SeatTable = null
var sync: MatchSync = null
var mesa: DominoTable = null

## Só o último pedido à máquina vale: a saída de alguém pede de novo.
var _pedido_da_maquina: int = 0

## A fileira de adversários quando a partida é em rede; `null` fora dela.
var _outros: HBoxContainer = null

## Os assentos, na ordem em que jogam depois da pessoa daqui.
var _seat_row := HBoxContainer.new()
var _seats: Array[TableSeat] = []
var _props := Props.new()
var _pile_button := Button.new()

## Quantas pedras entraram pela esquerda: diz onde a abertura ficou na corrente.
var _left_count := 0
## De onde a pedra recém-jogada sai, em coordenadas do mundo, e a espera dela.
var _launch := Vector3.INF
var _launch_wait := 0.0
var _drop_point := Vector2.INF
var _slots: Array = []

@onready var shell: GameShell = $GameShell
@onready var table_tiles_root: Node3D = $TableTilesRoot

## A marca de cada ponta livre: a meia pedra que encaixa ali.
var end_halos: CellHalo3D = null
@onready var _ends := DragPicker3D.new()
@onready var _drag := preload("res://shared/ui/PieceDrag.gd").new()
var _round := 0
var _last_side := ""
@onready var _title: Label = $UI/PlayerArea/HandVBox/HandTitle
@onready var _state_box: Control = $GameShell/VBoxContainer
@onready var _actions: Control = $UI/Actions
@onready var _player_area: Control = $UI/PlayerArea
@onready var hand_scroll: ScrollContainer = $UI/PlayerArea/HandVBox/HandScroll
@onready var player_hand_container: HBoxContainer = hand_scroll.get_node("HandContainer")
@onready var btn_draw: Button = $UI/Actions/BtnDraw
@onready var btn_pass: Button = $UI/Actions/BtnPass
@onready var btn_play_left: Button = $UI/Actions/BtnPlayLeft
@onready var btn_play_right: Button = $UI/Actions/BtnPlayRight

func _ready() -> void:
	env_3d = $TabletopEnvironment3D
	status_label = shell.status_label
	btn_restart = shell.btn_restart
	$GameShell/ActionRail.set_meta("collapse_when_hidden", true)
	$GameShell/ActionRail.hide()
	status_label.resized.connect(_schedule_refit)
	hand_scroll.get_h_scroll_bar().value_changed.connect(_hand_title)
	hand_scroll.get_h_scroll_bar().changed.connect(_hand_title)
	hand_scroll.resized.connect(_resize_hand, CONNECT_DEFERRED)
	shell.restart_requested.connect(_on_btn_restart_pressed)
	menu_scene_path = MENU_TABULEIRO
	end_halos = CellHalo3D.new()
	add_child(end_halos)
	end_halos.setup_frames(2, Vector2.ONE * (Chain.WID + 0.04))
	add_child(_props)
	_seat_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_seat_row.mouse_filter = MOUSE_FILTER_IGNORE
	$UI.add_child(_seat_row)
	_pile_button.flat = true
	_pile_button.focus_mode = FOCUS_NONE
	_pile_button.accessibility_name = tr("DOMINO_BTN_DRAW")
	_pile_button.pressed.connect(_on_btn_draw_pressed)
	_pile_button.anchor_top = 0.5
	_pile_button.anchor_bottom = 0.5
	$UI.add_child(_pile_button)
	for button: Button in [btn_draw, btn_pass, btn_play_left, btn_play_right]:
		TableStyle.style_button(button, true)
	add_child(_ends)
	_ends.attach(env_3d)
	_ends.target_tapped.connect(_play_player_tile)
	add_child(_drag)
	_drag.tapped.connect(_on_player_tile_selected)
	_drag.moved.connect(_on_tile_moved)
	_drag.dropped.connect(_on_tile_dropped)
	_drag.canceled.connect(_cancel_selection)
	_start_new_game()

func _start_new_game() -> void:
	_round += 1
	_last_side = ""
	_left_count = 0
	_launch = Vector3.INF
	_launch_wait = 0.0
	_drag.cancel()
	_ends.cancel_drag()
	hand_scroll.scroll_horizontal = 0
	game_over = false
	consecutive_passes = 0
	selected_tile_idx = -1
	ai_level = DifficultyManager.get_level(game_id)
	ai_memoria = DominoAI.nova_memoria()
	btn_restart.hide()
	btn_play_left.hide()
	btn_play_right.hide()
	_pedido_da_maquina += 1
	em_rede = net_active()
	if em_rede:
		_net_comecar()
		return
	_outros = null
	_sentar(1)

	boneyard = DominoRules.generate_boneyard_28()
	boneyard.shuffle()
	
	player_hand.clear()
	ai_hand.clear()
	for i in range(7):
		player_hand.append(boneyard.pop_back())
		ai_hand.append(boneyard.pop_back())
		
	board_chain.clear()
	var starting_tile := {}
	var starting_player: int = 0
	for double_val in range(6, -1, -1):
		for p_idx in range(player_hand.size()):
			var t := player_hand[p_idx]
			if t["a"] == double_val and t["b"] == double_val:
				starting_tile = player_hand.pop_at(p_idx)
				starting_player = 1
				break
		if starting_tile.size() > 0: break
		
		for ai_idx in range(ai_hand.size()):
			var t := ai_hand[ai_idx]
			if t["a"] == double_val and t["b"] == double_val:
				starting_tile = ai_hand.pop_at(ai_idx)
				starting_player = 2
				break
		if starting_tile.size() > 0: break
		
	if starting_tile.size() == 0:
		starting_tile = player_hand.pop_back()
		starting_player = 1
		
	board_chain.append(starting_tile)
	left_end = starting_tile["a"]
	right_end = starting_tile["b"]
	is_player_turn = starting_player == 2
	
	_render_table_tiles_3d()
	_update_ui()
	
	if starting_player == 1:
		set_status(tr("DOMINO_YOU_OPEN") % [starting_tile["a"], starting_tile["b"]])
		_schedule_ai()
	else:
		set_status(tr("DOMINO_AI_OPENS") % [starting_tile["a"], starting_tile["b"]])


func _schedule_ai() -> void:
	var round_id := _round
	await get_tree().create_timer(0.8).timeout
	if round_id == _round and not game_over and not is_player_turn:
		_play_ai_turn()

## Refaz a corrente. Cada pedra nasce no lugar definitivo e só o corpo da recém
## jogada viaja, então o toque já encontra a mesa pronta durante o voo.
func _render_table_tiles_3d() -> void:
	for c in table_tiles_root.get_children():
		c.free()
	end_halos.clear()
	if board_chain.is_empty():
		return
	var plan := Chain.layout(board_chain, _left_count, _chain_limit())
	var spots: Array[Dictionary] = plan["spots"]
	var last := -1
	if _last_side != "":
		last = 0 if _last_side == "left" else spots.size() - 1
	for i in spots.size():
		var node := Node3D.new()
		node.position = spots[i]["pos"]
		table_tiles_root.add_child(node)
		var body := Piece.build(board_chain[i], spots[i]["yaw"], i == last)
		body.rotation.y = spots[i]["yaw"]
		node.add_child(body)
		if i == last and _launch.is_finite():
			_fly(node, body)
	_launch = Vector3.INF
	_launch_wait = 0.0

	# Em degraus, para a câmera não respirar a cada pedra. Em pé, a folga no fundo
	# é o lugar dos botões, que aparecem sobre o tampo sem reservar faixa.
	var box: Rect2 = plan["box"]
	var span := Vector2(maxf(2.5, ceilf(box.size.x / 0.25) * 0.25),
		box.size.y + (0.1 if _wide() else 0.6))
	if _side_columns():
		span.x *= get_viewport_rect().size.x / (get_viewport_rect().size.x - _column() * 2.0)
	fit_table(span, Chain._flat(box.get_center() - Vector2(0, 0.0 if _wide() else 0.22)), 68.0)

	# A marca, a face livre e o centro da pedra são o mesmo destino.
	var targets := {}
	_slots = plan["ends"]
	for i in 2:
		var center: Vector3 = spots[0 if i == 0 else -1]["pos"] + Vector3.UP * Piece.THICK
		var ring := table_tiles_root.to_global(_slots[i])
		end_halos.move_target(i, ring)
		var points := [ring, ring.lerp(center, 0.5)]
		if board_chain.size() > 1 or left_end == right_end:
			points.append(center)
		if board_chain.size() == 1 and left_end == right_end:
			# Na abertura a bucha inteira é jogável, inclusive o meio.
			for offset in [-0.30, -0.15, 0.0, 0.15, 0.30]:
				points.append(center + Vector3(-0.09 if i == 0 else 0.09, 0, offset))
		targets["left" if i == 0 else "right"] = points
	_ends.set_targets(targets)
	_highlight_ends()


## A pedra desliza de quem jogou até a ponta, em arco baixo, e assenta com som.
func _fly(node: Node3D, body: Node3D) -> void:
	var out: bool = player_hand.is_empty() or _alguem_bateu()
	if Quality3D.reduced_motion():
		AudioManager.play_piece_place()
		return
	var from := node.to_local(_launch)
	var turn := body.rotation.y
	body.position = from
	var trip := body.create_tween()
	if _launch_wait > 0.0:
		trip.tween_interval(_launch_wait)
	trip.tween_method(func(t: float) -> void:
		body.position = from.lerp(Vector3.ZERO, t) + Vector3(0, sin(t * PI) * (0.9 if out else 0.35), 0)
		body.rotation.y = turn * t
		body.scale = Vector3.ONE * lerpf(0.8, 1.0, t), 0.0, 1.0, FLIGHT) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	trip.tween_callback(AudioManager.play_piece_place)
	if out:
		trip.tween_callback(_knock.bind(node.get_index()))


## A batida: a última pedra cai com força e a corrente salta a partir dela.
func _knock(from: int) -> void:
	for node in table_tiles_root.get_children():
		if node.get_index() == from:
			continue
		var body: Node3D = node.get_child(0)
		var hop := body.create_tween()
		hop.tween_interval(absi(node.get_index() - from) * 0.022 + 0.001)
		hop.tween_property(body, "position:y", 0.13, 0.07).set_ease(Tween.EASE_OUT)
		hop.tween_property(body, "position:y", 0.0, 0.11).set_ease(Tween.EASE_IN)


func _alguem_bateu() -> bool:
	return _maos_dos_outros().any(func(hand: Array) -> bool: return hand.is_empty())


# ----------------------------------------------------------------------- mesa

func _wide() -> bool:
	return get_viewport_rect().size.x > get_viewport_rect().size.y


## Deitado e contra um só, assento e placa ficam ao lado da corrente.
func _side_columns() -> bool:
	return _wide() and _seats.size() == 1


func _column() -> float:
	return get_viewport_rect().size.x * 0.22


func _chain_limit() -> float:
	return 3.4 if _wide() else 1.85


func _maos_dos_outros() -> Array:
	if not em_rede:
		return [ai_hand]
	return range(1, table.count).map(func(i: int) -> Array:
		return mesa.hands[(table.local_index() + i) % table.count])


func _sentar(quantos: int) -> void:
	for old in _seats:
		_seat_row.remove_child(old)
		old.queue_free()
	_seats.clear()
	for i in quantos:
		var seat := TableSeat.new()
		seat.persona = (1 + ((ai_level - 1) * 4 / DifficultyManager.MAX_LEVEL + i) % 4) as TableSeat.Persona
		seat.title = ["Yumi", "Léo", "Clara", "Raul"][seat.persona - 1]
		_seat_row.add_child(seat)
		_seats.append(seat)
	_layout_mobile_bands()


func _bottom_band_height() -> float:
	return _mobile_band_height(_player_area) + 24.0 if _player_area != null else super()


func _game_header_end() -> float:
	return 0.0 if _side_columns() else super()


func _layout_mobile_bands() -> void:
	super()
	if _seats.is_empty() or mobile_hud_metrics == null:
		return
	var screen := get_viewport_rect().size
	var top := mobile_hud_metrics.content_rect.position.y
	var seat_size := Vector2(150, 176)
	_title.visible = not _wide()
	if _side_columns():
		seat_size = Vector2(180, 210)
		_place(_seat_row, Rect2(Vector2(20, top + 8), seat_size), 0.5)
		_place(_state_box, Rect2(screen.x - _column() - 40, top + 16, _column() + 24, 0), 0.5)
	elif _seats.size() == 1:
		seat_size = Vector2(196, 230)
		_place(_seat_row, Rect2(Vector2(24, top + 4), seat_size), 0.0)
		_place(_state_box, Rect2(240, top + 72, screen.x - 264, 0), 0.0)
	elif _wide():
		_place(_seat_row, Rect2(20, top + 4, screen.x * 0.5, seat_size.y), 0.0)
		_place(_state_box, Rect2(screen.x * 0.55, top + 30, screen.x * 0.45 - 20, 0), 0.0)
	else:
		_place(_seat_row, Rect2(12, top + 4, screen.x - 24, seat_size.y), 0.0)
		_place(_state_box, Rect2(24, top + seat_size.y + 78, screen.x - 48, 0), 0.0)
	_seat_row.add_theme_constant_override("separation", roundi((screen.x - 24) * 0.08))
	for seat in _seats:
		seat.custom_minimum_size = seat_size
	_player_area.set_anchors_preset(PRESET_TOP_LEFT)
	_actions.set_anchors_preset(PRESET_TOP_LEFT)
	if _wide():
		var bottom := screen.y - 12.0
		var tall := _mobile_band_height(_player_area)
		_player_area.position = Vector2(300, bottom - tall)
		_player_area.size = Vector2(screen.x - 600, tall)
		_actions.position = Vector2(screen.x - 292, bottom - tall * 0.5 - 44)
		_actions.size = Vector2(280, 88)
	else:
		_actions.position = Vector2(12, _player_area.position.y - 96)
		_actions.size = Vector2(screen.x - 24, 88)


func _place(control: Control, rect: Rect2, anchor: float) -> void:
	control.anchor_left = 0.0
	control.anchor_right = 0.0
	control.anchor_top = anchor
	control.anchor_bottom = anchor
	control.grow_vertical = Control.GROW_DIRECTION_END
	var base := get_viewport_rect().size.y * anchor
	control.offset_left = rect.position.x
	control.offset_right = rect.end.x
	control.offset_top = rect.position.y - base
	control.offset_bottom = rect.end.y - base


## O tampo desce até o fim da tela: a mão se apoia na borda dele.
func _arrange_room() -> void:
	if room == null or not is_inside_tree():
		return
	var area := get_mobile_hud_metrics().content_rect
	area.end.y = get_viewport_rect().size.y
	if not _seats.is_empty():
		var seat_end := _seat_row.get_global_rect().end.y
		room.room_share = 0.20 if _side_columns() else clampf((seat_end - area.position.y) / (area.size.y * 0.90), 0.12, 0.34)
	room.arrange(area)


func _apply_fit() -> void:
	super()
	if env_3d != null and _fit_size != Vector2.ZERO and not _seats.is_empty():
		_place_props()


## As pedras do adversário e o monte moram num ponto da tela, não do mundo: a
## câmera se afasta com a corrente e eles continuam do mesmo tamanho.
func _place_props() -> void:
	_ends.refresh_projection()
	var hands := _maos_dos_outros()
	_props.show_hands(hands, game_over)
	_props.show_pile(boneyard.size())
	var screen := get_viewport_rect().size
	var row_y := _seat_row.get_global_rect().end.y + 36.0
	for i in mini(hands.size(), _seats.size()):
		var count := maxi(7, hands[i].size())
		var room_px := 236.0 if _seats.size() == 1 else minf(210.0, screen.x / _seats.size() - 24.0)
		var middle := Vector2(_seats[i].get_global_rect().get_center().x, row_y)
		if _seats.size() == 1:
			middle.x = maxf(middle.x, room_px * 0.5 + 34.0)
		_put(_props.racks[i], middle, room_px, count)
	var pile_px := 250.0
	var at := Vector2(screen.x - pile_px * 0.5 - 28.0, row_y)
	if _side_columns():
		at.y = maxf(_state_box.get_global_rect().end.y + 56.0, row_y)
	elif _seats.size() > 1:
		at = Vector2(screen.x - pile_px * 0.5 - 20.0, _state_box.get_global_rect().end.y + 40.0)
	_put(_props.pile, at, pile_px, Props.PER_LAYER)
	_pile_button.visible = not boneyard.is_empty()
	_pile_button.size = Vector2(pile_px, 88)
	_pile_button.position = at - _pile_button.size * 0.5


func _put(node: Node3D, at: Vector2, width: float, units: float) -> void:
	var half := Vector2(width * 0.5, 0)
	_props.seat(node, _ends.world_at(at), _ends.world_at(at - half).distance_to(_ends.world_at(at + half)), units)


func _fits(idx: int, side: String) -> bool:
	if game_over or not is_player_turn or idx < 0 or idx >= player_hand.size():
		return false
	if side not in ["left", "right"]:
		return false
	var tile := player_hand[idx]
	var value := left_end if side == "left" else right_end
	return tile.a == value or tile.b == value


func _highlight_ends(idx := -1, hovered: Variant = null) -> void:
	if idx == -1:
		idx = selected_tile_idx
	for i in 2:
		var side := "left" if i == 0 else "right"
		var color := Color(TableStyle.GOLD, 0.45) if is_player_turn and not game_over else Color.TRANSPARENT
		if idx >= 0:
			color = Color.TRANSPARENT
			if _fits(idx, side):
				color = Tokens3D.COLOR_SELECTED if hovered == side else Tokens3D.COLOR_VALID
		end_halos.light(i, color)


func _on_tile_moved(idx: int, point: Vector2) -> void:
	_highlight_ends(idx, _ends.target_at(point))
	_hand_title(0, idx)


func _on_tile_dropped(idx: int, point: Vector2) -> void:
	var side: Variant = _ends.target_at(point)
	if side != null and _fits(idx, side) and not rules_panel.is_open():
		selected_tile_idx = idx
		_drop_point = point
		_play_player_tile(side)
	else:
		_cancel_selection()


func _cancel_selection() -> void:
	selected_tile_idx = -1
	for view in player_hand_container.get_children():
		view.selected = false
	_highlight_ends()
	_update_action_buttons()


## As setas dizem que a mão continua para o lado; com tudo à vista não há nada.
func _hand_title(_offset := 0.0, _idx := -1) -> void:
	var bar := hand_scroll.get_h_scroll_bar()
	var before := bar.value > 0
	var after := bar.value + bar.page < bar.max_value
	_title.text = "%s          %s" % ["‹" if before else " ", "›" if after else " "] if before or after else ""


func _resize_hand() -> void:
	await get_tree().process_frame
	if not is_inside_tree():
		return
	_hand_title()
	if selected_tile_idx >= 0:
		hand_scroll.ensure_control_visible(player_hand_container.get_child(selected_tile_idx))
		return
	for view in player_hand_container.get_children():
		if view.playable:
			hand_scroll.ensure_control_visible(view)
			break


func _update_ui(reveal_drawn := false) -> void:
	if em_rede:
		_net_pintar_adversarios()
	else:
		set_duel_score(player_hand.size(), ai_hand.size(), "SCORE_YOURS", "SCORE_AI_CARDS")
		shell.set_level("  ·  ".join([tr("DOMINO_BONEYARD") % boneyard.size(),
			"%d/10" % ai_level]))
		_seats[0].caption = "× %d" % ai_hand.size()
		_seats[0].active = not is_player_turn and not game_over
	
	if not em_rede:
		_place_props()
	_drag.cancel()
	# A pedra que já estava na mão parte da altura em que estava.
	var heights := {}
	for old in player_hand_container.get_children():
		if not old.is_queued_for_deletion():
			heights[Vector2i(old.value_a, old.value_b)] = old.lift
	for c in player_hand_container.get_children():
		c.hide()
		c.queue_free()

	var playable: Array[Control] = []
	for i in range(player_hand.size()):
		var tile: Dictionary = player_hand[i]
		var view := HandTile.new()
		view.custom_minimum_size = HAND_TILE
		view.setup(tile["a"], tile["b"])
		var fits := not game_over and is_player_turn and DominoRules.can_play_tile(tile, left_end, right_end)
		if is_player_turn and not game_over:
			_drag.bind_source(view, i, hand_scroll)
		if fits:
			playable.append(view)
		else:
			view.mouse_filter = Control.MOUSE_FILTER_PASS
		player_hand_container.add_child(view)
		view.show_state(fits, i == selected_tile_idx, heights.get(Vector2i(tile["a"], tile["b"]), 0.0))

	if game_over:
		var hands := _maos_dos_outros()
		for i in _seats.size():
			_seats[i].caption = "%d %s" % [DominoRules.calculate_hand_points(hands[i]), tr("SCORE_POINTS")]
	_highlight_ends()
	_update_action_buttons()
	if reveal_drawn or not playable.is_empty():
		_reveal_tile(player_hand_container.get_child(-1) if reveal_drawn else playable.front(), playable)


func _reveal_tile(tile: Control, playable: Array[Control]) -> void:
	# A largura e os limites da barra só existem depois do layout da mão.
	await get_tree().process_frame
	if not is_instance_valid(tile) or tile.is_queued_for_deletion():
		return
	for option in playable:
		if hand_scroll.get_global_rect().encloses(option.get_global_rect()):
			return
	hand_scroll.ensure_control_visible(tile)

func _update_action_buttons() -> void:
	_hand_title()
	btn_play_left.text = "%s · %d" % [tr("DOMINO_SIDE_LEFT").capitalize(), left_end]
	btn_play_right.text = "%s · %d" % [tr("DOMINO_SIDE_RIGHT").capitalize(), right_end]
	if game_over or not is_player_turn:
		btn_draw.hide()
		btn_pass.hide()
		btn_play_left.hide()
		btn_play_right.hide()
		return
		
	if selected_tile_idx >= 0 and selected_tile_idx < player_hand.size():
		var tile := player_hand[selected_tile_idx]
		var can_left = (tile["a"] == left_end or tile["b"] == left_end)
		var can_right = (tile["a"] == right_end or tile["b"] == right_end)
		
		btn_play_left.visible = can_left
		btn_play_right.visible = can_right
		btn_draw.hide()
		btn_pass.hide()
	else:
		btn_play_left.hide()
		btn_play_right.hide()
		var has_moves := DominoRules.has_any_valid_move(player_hand, left_end, right_end)
		if has_moves:
			btn_draw.hide()
			btn_pass.hide()
		else:
			if boneyard.size() > 0:
				btn_draw.show()
				btn_pass.hide()
			else:
				btn_draw.hide()
				btn_pass.show()

func _on_player_tile_selected(idx: int) -> void:
	if not _fits(idx, "left") and not _fits(idx, "right"):
		if is_player_turn and not game_over:
			var hint := tr("DOMINO_NEED") % [left_end, right_end]
			if left_end == right_end:
				hint = tr("DOMINO_NEED_ONE") % left_end
			if btn_draw.visible or btn_pass.visible:
				hint += "  " + tr("DOMINO_BTN_DRAW" if btn_draw.visible else "DOMINO_BTN_PASS")
			set_status(hint)
		return
	selected_tile_idx = idx if selected_tile_idx != idx else -1
	hand_scroll.ensure_control_visible(player_hand_container.get_child(idx))
	for view in player_hand_container.get_children():
		view.selected = view.get_index() == selected_tile_idx
	_highlight_ends()
	_update_action_buttons()

func _on_btn_play_left_pressed() -> void:
	_play_player_tile("left")

func _on_btn_play_right_pressed() -> void:
	_play_player_tile("right")

## Encosta a pedra na ponta `side` da corrente e atualiza aquela ponta.
##
## Quem decide se a pedra vira e `DominoRules.orient_tile_for_side`. O jogador e
## a IA tinham cada um a sua copia inline dessa conta, e a regra que a suite
## exercitava nao era chamada por nenhum dos dois.
func assentar_pedra(tile: Dictionary, side: String) -> void:
	_last_side = side
	if side == "left":
		_left_count += 1
	var r := DominoRules.orient_tile_for_side(tile, side, left_end, right_end)
	if side == "left":
		board_chain.push_front(r["oriented_tile"])
	else:
		board_chain.push_back(r["oriented_tile"])
	left_end = r["new_left_end"]
	right_end = r["new_right_end"]


func _play_player_tile(side: String) -> void:
	if not _fits(selected_tile_idx, side):
		return
	if em_rede:
		_net_jogar({"tile": selected_tile_idx, "side": side})
		return
	is_player_turn = false
	_launch_from_hand()
	var tile = player_hand.pop_at(selected_tile_idx)
	selected_tile_idx = -1
	consecutive_passes = 0
	
	assentar_pedra(tile, side)
	_render_table_tiles_3d()
	_update_ui()
	
	if player_hand.size() == 0:
		_end_game(tr("DOMINO_YOU_WIN"), true)
		return
		
	set_status(tr("AI_TURN_SHORT"))
	_schedule_ai()

func _launch_from_hand() -> void:
	var view: Control = player_hand_container.get_child(selected_tile_idx)
	_launch = _ends.world_at(_drop_point if _drop_point.is_finite() else view.get_global_rect().get_center())
	_drop_point = Vector2.INF


## A pedra sai da ponta da fileira do adversário `i`, depois das `bought` compras.
func _launch_from_seat(i: int, bought := 0) -> void:
	if i < _props.racks.size():
		_launch = _props.racks[i].global_position + Vector3(0, 0.3, 0)
	_launch_wait = bought * 0.10 + (0.25 if bought > 0 else 0.0)
	_seats[i].play(TableSeat.Kind.CHECK)


## O caminho das compras, do monte até quem comprou. -1 é a pessoa daqui.
func _show_draws(i: int, count: int) -> void:
	if count == 0:
		return
	AudioManager.play_card_flip()
	var to := _ends.world_at(_player_area.get_global_rect().get_center()) if i < 0 \
		else _props.racks[i].global_position
	for k in count:
		_props.deal(to, k * 0.10)


func _on_btn_draw_pressed() -> void:
	if not is_player_turn or game_over or DominoRules.has_any_valid_move(player_hand, left_end, right_end):
		return
	if em_rede:
		_net_jogar({"draw": true})
		return
	if boneyard.size() > 0:
		# O botao so aparece quando o jogador nao tem jogada: comprar denuncia
		# que ele nao tem nenhuma das duas pontas.
		DominoAI.registrar_falta(ai_memoria, left_end, right_end)
		var drawn = boneyard.pop_back()
		player_hand.append(drawn)
		_show_draws(-1, 1)
		set_status(tr("DOMINO_YOU_DREW"))
		_update_ui(true)

func _on_btn_pass_pressed() -> void:
	if not is_player_turn or game_over or not boneyard.is_empty() \
			or DominoRules.has_any_valid_move(player_hand, left_end, right_end):
		return
	if em_rede:
		_net_jogar({"pass": true})
		return
	DominoAI.registrar_falta(ai_memoria, left_end, right_end)
	consecutive_passes += 1
	set_status(tr("DOMINO_YOU_PASSED"))
	if consecutive_passes >= 2:
		_check_board_lock()
		return
	is_player_turn = false
	_update_action_buttons()
	_schedule_ai()

## O turno da IA.
##
## A compra segue a mesma regra que o jogador ja seguia: quem nao tem jogada
## compra ate ter uma, e so passa com o monte vazio. Antes a IA comprava UMA
## pedra e passava a vez mesmo quando a pedra comprada encaixava, enquanto o
## jogador podia comprar quantas quisesse sem gastar turno -- a regra valia
## para um lado so.
func _play_ai_turn() -> void:
	var before := boneyard.size()
	while not DominoRules.has_any_valid_move(ai_hand, left_end, right_end) \
			and boneyard.size() > 0:
		ai_hand.append(boneyard.pop_back())
	var bought := before - boneyard.size()
	_show_draws(0, bought)
	var prefix := tr("DOMINO_AI_BUY") % bought if bought > 0 else ""

	var ai_play := DominoAI.escolher(ai_hand, left_end, right_end, ai_memoria, ai_level)
	if ai_play.size() > 0:
		var t_idx = ai_play["tile_index"]
		var side = ai_play["side"]
		var tile = ai_hand.pop_at(t_idx)
		consecutive_passes = 0
		
		_launch_from_seat(0, bought)
		assentar_pedra(tile, side)
		_render_table_tiles_3d()
		set_status(prefix + tr("DOMINO_AI_MOVE") % [tile.a, tile.b,
			tr("DOMINO_SIDE_LEFT" if side == "left" else "DOMINO_SIDE_RIGHT")])
		
		if ai_hand.size() == 0:
			_end_game(tr("DOMINO_AI_WIN"), false)
			return
	else:
		# Chegou aqui com o monte vazio e sem jogada: so resta passar.
		consecutive_passes += 1
		set_status(prefix + tr("DOMINO_AI_PASSED"))
		if consecutive_passes >= 2:
			_check_board_lock()
			return
				
	is_player_turn = true
	_update_ui()

func _check_board_lock() -> void:
	var p_pts := DominoRules.calculate_hand_points(player_hand)
	var ai_pts := DominoRules.calculate_hand_points(ai_hand)
	if p_pts < ai_pts:
		_end_game(tr("DOMINO_LOCK_YOU_WIN") % [p_pts, ai_pts], true)
	elif ai_pts < p_pts:
		_end_game(tr("DOMINO_LOCK_AI_WIN") % [ai_pts, p_pts], false)
	else:
		_end_game(tr("DOMINO_LOCK_DRAW") % p_pts, false, true)

func _end_game(msg: String, is_player_win: bool, is_draw: bool = false, extra: Dictionary = {}) -> void:
	finish_game(msg, is_player_win, extra.merged({"draw": is_draw}))
	btn_restart.hide()
	_update_ui()


## O cartão espera a batida e a contagem: cada mão que sobrou deita com os pontos
## à vista e o assento diz quanto ela vale.
func _apresentar_resultado(message: String, player_won: bool, draw: bool, dupla: bool = false) -> void:
	var round_id := _round
	var hands := _maos_dos_outros()
	for i in mini(hands.size(), _seats.size()):
		var won: bool = hands[i].is_empty() or (not player_won and not draw and hands.size() == 1)
		if em_rede:
			won = (table.local_index() + 1 + i) % table.count in mesa.winners
		_seats[i].react(0 if draw and won else (1 if won else -1), FLIGHT)
	await get_tree().create_timer(Quality3D.duration(1.5)).timeout
	if round_id == _round and game_over and not result_panel.is_showing():
		super._apresentar_resultado(message, player_won, draw, dupla)


# ------------------------------------------------------------ partida em rede
#
# Um lance é `{"tile": índice na mão, "side": "left"/"right"}`, `{"draw": true}`
# ou `{"pass": true}`. As mãos têm a mesma ordem em todos os aparelhos.

func _net_comecar() -> void:
	table = SeatTable.for_game(self, net_seats())
	sync = MatchSync.new(self, table)
	sync.start()
	mesa = DominoTable.new(table.count, sync.rng)
	player_hand = mesa.hands[table.local_index()]
	ai_hand = []
	boneyard = mesa.boneyard
	board_chain = mesa.chain
	_net_montar_adversarios()
	var abriu: Dictionary = mesa.chain[0]
	_net_mostrar("%s: %d–%d" % [table.display_name(mesa.opener, self), abriu["a"], abriu["b"]], true)


## A jogada produzida aqui, da pessoa ou da máquina: sai pela rede e entra na
## mesa pelo mesmo caminho das que chegam.
func _net_jogar(lance: Dictionary) -> void:
	sync.send(mesa.turn, lance)
	_net_aplicar(mesa.turn, lance)


func _on_net_move(payload: Dictionary) -> void:
	if not em_rede:
		return
	var act := sync.accept(payload)
	if not act.is_empty():
		_net_aplicar(act["seat"], act["a"])


## Fora da vez, pedra que não existe ou não encaixa, compra ou passe de quem tem
## jogada: nada muda.
func _net_aplicar(seat: int, lance: Dictionary) -> void:
	if game_over or seat != mesa.turn:
		return
	var nome := table.display_name(seat, self)
	var idx: Variant = lance.get("tile")
	var lado: Variant = lance.get("side")
	var compra: Variant = lance.get("draw")
	var passe: Variant = lance.get("pass")
	if idx is int and lado is String and mesa.can_play(seat, idx, lado):
		if table.is_local(seat):
			selected_tile_idx = idx
			_launch_from_hand()
		else:
			_launch_from_seat((seat - table.local_index() + table.count) % table.count - 1)
		var pedra := mesa.play(seat, idx, lado)
		_last_side = lado
		if lado == "left":
			_left_count += 1
		_net_mostrar("%s: %d–%d" % [nome, pedra["a"], pedra["b"]], true)
	elif compra is bool and compra and mesa.can_draw(seat):
		_show_draws((seat - table.local_index() + table.count) % table.count - 1, 1)
		mesa.draw(seat)
		_net_mostrar("%s +1" % nome, false, table.is_local(seat))
	elif passe is bool and passe and mesa.can_pass(seat):
		mesa.pass_turn(seat)
		_net_mostrar(tr("DOMINO_YOU_PASSED") if table.is_local(seat) else tr("NET_THEY_PASS") % nome)


## Traz a mesa para a tela e, se ela acabou, fecha a partida.
func _net_mostrar(lance: String, encaixou := false, comprei := false) -> void:
	left_end = mesa.left_end
	right_end = mesa.right_end
	is_player_turn = not mesa.over() and table.is_local(mesa.turn)
	selected_tile_idx = -1
	if encaixou:
		_render_table_tiles_3d()
	_update_ui(comprei)
	if mesa.over():
		_net_fim()
		return
	set_status("%s · %s" % [lance, tr("NET_YOUR_TURN") if is_player_turn
		else tr("NET_THEIR_TURN") % table.display_name(mesa.turn, self)])
	# Quem compra várias seguidas não faz a mesa esperar cada uma.
	_net_chamar_maquina(0.8 if encaixou or mesa.passes > 0 else 0.35)


## Trancada, ganha quem tem menos pontos; empatados no menor, empate entre eles e
## derrota dos outros.
func _net_fim() -> void:
	var eu := table.local_index()
	var ganhei := eu in mesa.winners
	var online := {"mode": "online"}
	if ganhei and mesa.winners.size() > 1:
		_end_game(tr("DOMINO_LOCK_DRAW") % mesa.points(eu), false, true, online)
	elif not ganhei:
		var nomes := ", ".join(mesa.winners.map(
			func(i: int) -> String: return table.display_name(i, self)))
		var pontos := " (%d x %d)" % [mesa.points(mesa.winners[0]), mesa.points(eu)] if mesa.blocked else ""
		_end_game(tr("NET_OPPONENT_WINS") % nomes + pontos, false, false, online)
	elif mesa.blocked:
		var outros := range(table.count).filter(func(i: int) -> bool: return i != eu)
		_end_game(tr("DOMINO_LOCK_YOU_WIN") % [mesa.points(eu), outros.map(mesa.points).min()], true, false, online)
	else:
		_end_game(tr("RESULT_YOU_WIN"), true, false, online)


## A máquina só pensa no aparelho do anfitrião; nos outros a jogada dela chega
## pela rede.
func _net_chamar_maquina(espera := 0.8) -> void:
	_pedido_da_maquina += 1
	if game_over or not table.ai_runs_here(mesa.turn):
		return
	var pedido := _pedido_da_maquina
	await get_tree().create_timer(espera).timeout
	if pedido != _pedido_da_maquina or game_over or not is_inside_tree():
		return
	var lance := DominoAI.escolher(mesa.hands[mesa.turn], left_end, right_end,
		mesa.memories[table.next(mesa.turn)], ai_level)
	if not lance.is_empty():
		_net_jogar({"tile": lance["tile_index"], "side": lance["side"]})
	else:
		_net_jogar({"pass": true} if boneyard.is_empty() else {"draw": true})


func _on_net_player_left(seat: int) -> void:
	if not em_rede:
		return
	table.seat_left(seat - 1)
	if game_over:
		return
	set_status(tr("NET_AI_TOOK_OVER") % net_name(seat))
	_net_pintar_adversarios()
	_net_chamar_maquina()


func _on_net_peer_left() -> void:
	super()
	if em_rede:
		_update_action_buttons()


func _net_montar_adversarios() -> void:
	_outros = _seat_row
	_sentar(table.count - 1)


## Na ordem em que jogam depois da pessoa daqui.
func _net_pintar_adversarios() -> void:
	var eu := table.local_index()
	var perto := table.next(eu)
	for i in _seats.size():
		var seat := (eu + 1 + i) % table.count
		if mesa.hands[seat].size() < mesa.hands[perto].size():
			perto = seat
		_seats[i].title = _nome_curto(seat)
		_seats[i].caption = "× %d" % mesa.hands[seat].size()
		_seats[i].active = seat == mesa.turn and not mesa.over()
	_place_props()
	set_duel_score(player_hand.size(), mesa.hands[perto].size(), "SCORE_YOURS", _nome_curto(perto))
	shell.set_level(tr("DOMINO_BONEYARD") % boneyard.size())


func _nome_curto(seat: int) -> String:
	var nome := table.display_name(seat, self)
	return nome if nome.length() <= 12 else nome.left(11) + "…"


func net_waiting_me() -> bool:
	return is_player_turn
