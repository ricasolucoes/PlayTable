extends BaseGame

## DominoGame: Dominó 3D com Pedras em Marfim Nobre, Rebites Dourados e Disposição na Mesa

## Medidas da pedra, em unidades de mundo. `LEN` corre ao longo da corrente.
const TILE_LEN := 0.82
const TILE_WID := 0.41
const TILE_THICK := 0.12

## Largura maxima de uma fileira antes de a corrente dobrar para a de baixo.
const ROW_MAX_X := 5.0

## Distancia entre fileiras da corrente.
const ROW_PITCH := 0.86

var boneyard: Array[Dictionary] = []
var player_hand: Array[Dictionary] = []
var ai_hand: Array[Dictionary] = []
var board_chain: Array[Dictionary] = []

var left_end: int = -1
var right_end: int = -1

var is_player_turn: bool = true
var consecutive_passes: int = 0
var selected_tile_idx: int = -1

## Degrau de 1 a 10 do DifficultyManager. Vira a chance de a IA largar a
## avaliacao e sortear a pedra.
var ai_level: int = DifficultyManager.DEFAULT_LEVEL

## O que a IA aprendeu do jogador: cada vez que ele compra ou passa, ele diz
## que nao tem as duas pontas da mesa.
var ai_memoria: Dictionary = {}

@onready var shell: GameShell = $GameShell
@onready var table_tiles_root: Node3D = $TableTilesRoot

## Os dois aneis nas pontas livres da corrente: o mesmo anel do Board3D. Eram
## dois discos com `get_glow()`, refeitos a cada pedra pousada.
var end_halos: CellHalo3D = null
@onready var _ends := DragPicker3D.new()
@onready var _drag := preload("res://shared/ui/PieceDrag.gd").new()
var _round := 0
var _last_side := ""
@onready var _title: Label = $UI/PlayerArea/HandVBox/HandTitle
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
	end_halos.setup(2, TILE_WID * 0.30)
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

## Desenha a corrente na mesa.
##
## A versao anterior punha as pedras em fila reta, todas com a mesma cara de
## retangulo de marfim: sem os pontos nao havia o que ler, e depois de umas dez
## jogadas a fila saia da tela pelos dois lados. Agora cada pedra tem os pontos
## gravados, a bucha entra atravessada como manda o jogo, e a corrente dobra
## para a fileira de baixo quando enche a largura da mesa. No fim a camera
## reenquadra o que existe -- a corrente cresce, o enquadramento cresce junto.
func _render_table_tiles_3d() -> void:
	for c in table_tiles_root.get_children():
		c.free()
	if end_halos:
		end_halos.clear()

	var rows := _layout_chain_rows()
	if rows.is_empty():
		return

	var widest := 0.0
	for row in rows:
		widest = maxf(widest, float(row["width"]))

	var total_depth := float(rows.size()) * ROW_PITCH
	var z0 := -total_depth * 0.5 + ROW_PITCH * 0.5

	for row_idx in rows.size():
		var row: Dictionary = rows[row_idx]
		var row_z: float = z0 + float(row_idx) * ROW_PITCH
		var x: float = -float(row["width"]) * 0.5
		for entry in (row["tiles"] as Array):
			var span := float(entry["span"])
			_spawn_table_tile(entry["tile"], Vector3(x + span * 0.5, 0.06, row_z),
				bool(entry["is_double"]), int(entry["end_mark"]), span)
			x += span

	# Enquadra o que a corrente ocupa agora, com folga para a proxima jogada.
	fit_table(Vector2(maxf(widest, 1.8) + 0.6, maxf(total_depth, 1.0) + 0.6))
	# O anel, a face livre e o centro da pedra são o mesmo destino.
	var targets := {}
	for i in 2:
		var tile := table_tiles_root.get_child(0 if i == 0 else -1) as Node3D
		var center := tile.global_position + Vector3.UP * TILE_THICK * 0.5
		var ring := end_halos.position_of(i)
		var points := [ring, ring.lerp(center, 0.5)]
		if board_chain.size() > 1 or left_end == right_end:
			points.append(center)
		if board_chain.size() == 1 and left_end == right_end:
			# Na abertura a bucha inteira é jogável, inclusive o meio.
			for offset in [-0.30, -0.15, 0.0, 0.15, 0.30]:
				points.append(center + Vector3(-0.09 if i == 0 else 0.09, 0, offset))
		targets["left" if i == 0 else "right"] = points
	_ends.set_targets(targets)


## Divide a corrente em fileiras que cabem na largura da mesa.
##
## Devolve `[{width: float, tiles: [{tile, span, is_double, end_mark}]}]`, onde
## `end_mark` e -1 na ponta esquerda, 1 na direita e 0 no meio.
func _layout_chain_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var current: Array = []
	var width := 0.0
	var last := board_chain.size() - 1

	for i in board_chain.size():
		var tile: Dictionary = board_chain[i]
		var is_double: bool = tile["a"] == tile["b"]
		# A bucha entra atravessada: ocupa a largura da pedra, nao o comprimento.
		var span: float = (TILE_WID if is_double else TILE_LEN) + 0.03
		if not current.is_empty() and width + span > ROW_MAX_X:
			rows.append({"width": width, "tiles": current})
			current = []
			width = 0.0
		var end_mark := 0
		if i == 0:
			end_mark = -1
		elif i == last:
			end_mark = 1
		current.append({"tile": tile, "span": span, "is_double": is_double, "end_mark": end_mark})
		width += span

	if not current.is_empty():
		rows.append({"width": width, "tiles": current})
	return rows


func _spawn_table_tile(tile: Dictionary, pos: Vector3, is_double: bool, end_mark: int,
		span: float) -> void:
	var node := Node3D.new()
	node.position = pos
	# A malha nasce comprida em Z. Pedra normal deita ao longo da corrente (X);
	# a bucha fica como nasceu, atravessada.
	node.rotation_degrees.y = 0.0 if is_double else 90.0

	var tile_mesh := MeshInstance3D.new()
	tile_mesh.mesh = MeshBuilder3D.create_domino_tile(TILE_LEN, TILE_WID, TILE_THICK)
	tile_mesh.material_override = MaterialFactory3D.get_ivory()
	if (_last_side == "left" and end_mark == -1) or (_last_side == "right" and end_mark == 1):
		tile_mesh.material_override = MaterialFactory3D.get_ivory().duplicate()
		tile_mesh.material_override.albedo_color = Color("#ffda83")
	node.add_child(tile_mesh)

	node.add_child(PipFactory3D.domino_divider(TILE_LEN, TILE_WID, TILE_THICK))
	node.add_child(PipFactory3D.domino_pips(tile["a"], tile["b"], TILE_LEN, TILE_WID, TILE_THICK))

	table_tiles_root.add_child(node)

	if board_chain.size() == 1:
		_mark_end(pos, -1, span)
		_mark_end(pos, 1, span)
	elif end_mark != 0:
		_mark_end(pos, end_mark, span)


## Anel dourado rente a mesa, encostado na ponta livre da corrente. E o que liga
## o rotulo "Pontas: [ 3 ] <-> [ 5 ]" a pedra de onde aquele numero saiu.
##
## O alvo e dado em coordenadas de mesa, e nao como filho da pedra: a pedra
## normal esta girada 90 graus e a bucha nao, entao um filho da pedra apontaria
## para lados diferentes nos dois casos. Em coordenadas de mesa a corrente
## sempre corre em X.
func _mark_end(tile_pos: Vector3, end_mark: int, span: float) -> void:
	if end_halos == null:
		return
	var indice: int = 0 if end_mark < 0 else 1
	var alvo: Vector3 = table_tiles_root.to_global(tile_pos
		+ Vector3(float(end_mark) * (span * 0.5 + TILE_WID * 0.30), -0.05 - CellHalo3D.ALTURA, 0.0))

	end_halos.move_target(indice, alvo)
	end_halos.light(indice, Tokens3D.COLOR_SELECTED)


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
		var color := Tokens3D.COLOR_SELECTED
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
		_play_player_tile(side)
	else:
		_cancel_selection()


func _cancel_selection() -> void:
	selected_tile_idx = -1
	for view in player_hand_container.get_children():
		view.selected = false
	_highlight_ends()
	_update_action_buttons()


func _hand_title(_offset := 0.0, idx := -1) -> void:
	var bar := hand_scroll.get_h_scroll_bar()
	var caption := tr("LABEL_YOUR_HAND")
	if idx < 0:
		idx = selected_tile_idx
	if idx >= 0 and idx < player_hand.size():
		caption += "  ·  %d–%d" % [player_hand[idx].a, player_hand[idx].b]
	if bar.value > 0:
		caption = "‹   " + caption
	if bar.value + bar.page < bar.max_value:
		caption += "   ›"
	_title.text = caption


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
	set_duel_score(player_hand.size(), ai_hand.size(), "SCORE_YOURS", "SCORE_AI_CARDS")
	shell.set_level("  ·  ".join([tr("DOMINO_BONEYARD") % boneyard.size(),
		"%d/10" % ai_level, tr("DOMINO_ENDS") % [left_end, right_end]]))
	
	# Mão do Jogador: pedras desenhadas, nao botoes com o texto "6/---/4".
	_drag.cancel()
	for c in player_hand_container.get_children():
		c.hide()
		c.queue_free()

	var playable: Array[Control] = []
	for i in range(player_hand.size()):
		var tile: Dictionary = player_hand[i]
		var view := DominoTile2D.new()
		view.custom_minimum_size = Vector2(88, 140)
		view.setup(tile["a"], tile["b"])
		view.selected = (i == selected_tile_idx)
		view.playable = not game_over and is_player_turn and DominoRules.can_play_tile(tile, left_end, right_end)
		if is_player_turn and not game_over:
			_drag.bind_source(view, i, hand_scroll)
		if view.playable:
			playable.append(view)
			var check := Line2D.new()
			check.points = [Vector2(35, 66), Vector2(42, 72), Vector2(54, 60)]
			check.width = 5
			check.default_color = Color("#126340")
			view.add_child(check)
		else:
			view.mouse_filter = Control.MOUSE_FILTER_PASS
		player_hand_container.add_child(view)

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
	is_player_turn = false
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

func _on_btn_draw_pressed() -> void:
	if not is_player_turn or game_over or DominoRules.has_any_valid_move(player_hand, left_end, right_end):
		return
	if boneyard.size() > 0:
		# O botao so aparece quando o jogador nao tem jogada: comprar denuncia
		# que ele nao tem nenhuma das duas pontas.
		DominoAI.registrar_falta(ai_memoria, left_end, right_end)
		var drawn = boneyard.pop_back()
		player_hand.append(drawn)
		set_status(tr("DOMINO_YOU_DREW"))
		_update_ui(true)

func _on_btn_pass_pressed() -> void:
	if not is_player_turn or game_over or not boneyard.is_empty() \
			or DominoRules.has_any_valid_move(player_hand, left_end, right_end):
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
	var prefix := tr("DOMINO_AI_BUY") % bought if bought > 0 else ""

	var ai_play := DominoAI.escolher(ai_hand, left_end, right_end, ai_memoria, ai_level)
	if ai_play.size() > 0:
		var t_idx = ai_play["tile_index"]
		var side = ai_play["side"]
		var tile = ai_hand.pop_at(t_idx)
		consecutive_passes = 0
		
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

func _end_game(msg: String, is_player_win: bool, is_draw: bool = false) -> void:
	finish_game(msg, is_player_win, {"draw": is_draw})
	btn_restart.hide()
	_update_ui()
