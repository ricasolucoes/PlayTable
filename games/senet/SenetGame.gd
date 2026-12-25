extends BaseGame

## Senet, com as regras aqui e a caixa, as varetas e as animações em `SenetBoard`.

const Box := preload("res://games/senet/SenetBoard.gd")
const PIECE_RADIUS := 0.34
const MIN_TILT := 60.0

var board = {} # Map int (1..30) -> int (0, 1, 2)
var player_borne_off: int = 0
var ai_borne_off: int = 0
var current_throw: int = 0
var has_extra_throw: bool = false
var can_throw: bool = true
var is_player_turn: bool = true
var valid_moves: Array = []
var pieces_3d: Dictionary = {}
@onready var _picker := DragPicker3D.new()
var _last_path: Array = []
var _held: Node3D

## Degrau de 1 a 10 do DifficultyManager. Vira a chance de a IA largar a
## avaliacao e sortear a jogada.
var ai_level: int = DifficultyManager.DEFAULT_LEVEL

## Dois no mesmo aparelho: as pecas de obsidiana deixam de ser da maquina. Cada
## um lanca os proprios bastonetes na sua vez -- o mesmo botao, o mesmo gesto.
var vs_ai: bool = true

## Partida com outro aparelho. Quem abriu a sala joga de ouro e começa.
var em_rede: bool = false

## As pecas deste aparelho em rede: ouro (1) ou obsidiana (2).
var _meu_lado: int = 1

@onready var board_3d: Box = $Board3D
@onready var pieces_root: Node3D = $PiecesRoot
@onready var btn_cast_sticks: Button = $UI/SticksArea/BtnCastSticks
@onready var rival_seat: TableSeat = $UI/Rival
@onready var state_box: VBoxContainer = $UI/Estado
@onready var plate: PanelContainer = $UI/Estado/Placa
@onready var level_label: Label = $UI/Estado/Placa/Linhas/LevelLabel
@onready var timer: GameTimer = $GameTimer

func _ready() -> void:
	env_3d = $TabletopEnvironment3D
	status_label = $UI/Estado/Placa/Linhas/StatusLabel
	btn_restart = $UI/Estado/BtnRestart
	btn_restart.pressed.connect(_on_restart_pressed)
	btn_cast_sticks.pressed.connect(_on_btn_cast_sticks_pressed)
	TableStyle.style_button(btn_cast_sticks, true)
	ai_level = DifficultyManager.get_level(game_id)
	if top_bar != null:
		top_bar.oferecer_modo(vs_ai)
		top_bar.mode_pressed.connect(_on_modo_trocado)
	var theme_3d := GameTheme3D.parlour_walnut()
	theme_3d.room_wood = &""
	theme_3d.room_felt = TableRoom.FELT_NAVY
	env_3d.apply_theme(theme_3d)
	board_3d.setup_board()
	board_3d.settled.connect(_on_settled)
	add_child(_picker)
	_picker.attach(env_3d, Box.TILE_TOP)
	_picker.gui_input.connect(_preview)
	_picker.target_tapped.connect(_on_square_clicked)
	_picker.drag_started.connect(_lift_piece)
	_picker.drag_moved.connect(_move_piece)
	_picker.drag_ended.connect(_drop_piece)
	_style_plate()
	get_viewport().size_changed.connect(_arrange_table)
	_arrange_table()
	_start_new_game()


func _arrange_table() -> void:
	var size := get_viewport_rect().size
	var wide := size.x > size.y
	var turned := board_3d.upright == wide
	board_3d.set_upright(not wide)
	var area := get_mobile_hud_metrics().content_rect
	var rect := board_3d.table_rect()
	if wide:
		var column := clampf(area.size.x * 0.18, 170.0, 260.0)
		_place(rival_seat, Rect2(area.position + Vector2(10.0, 8.0),
			Vector2(column, minf(area.size.y * 0.6, column + 34.0))), 0.5)
		_place(state_box, Rect2(area.end.x - column - 14.0, area.position.y + 12.0, column + 4.0, 0.0), 0.5)
		var center := rect.get_center()
		fit_table(Vector2(rect.size.x * area.size.x / (area.size.x - column * 2.0 - 40.0), rect.size.y),
			Vector3(center.x, 0.0, center.y))
		room.room_share = 0.12
	else:
		var tall := clampf(area.size.y * 0.14, 140.0, 220.0)
		var seat := Rect2(area.position + Vector2(24.0, 4.0), Vector2(maxf(170.0, tall - 34.0), tall))
		_place(rival_seat, seat, 0.0)
		_place(state_box, Rect2(seat.end.x + 16.0, seat.position.y + tall * 0.24, area.end.x - seat.end.x - 40.0, 0.0), 0.0)
		_frame_deep(rect, minf(area.end.y, size.y - _bottom_band_height()) - seat.end.y - HUD_GAP * 2.0)
		room.room_share = clampf(tall / (size.y - area.position.y) / 0.9, 0.12, 0.34)
	if turned and not board.is_empty():
		_sync_pieces_3d()
		# Refazer a mesa encerra o lance no ar sem avisar; sem isto o toque ficava preso.
		_on_settled()


## A câmera mede só a borda de perto e supõe o conteúdo simétrico em volta do
## foco; numa mesa funda a borda distante encolhe e sobrava faixa vazia lá
## atrás. O foco vai para longe de quem joga até as duas bordas encostarem.
func _frame_deep(rect: Rect2, room_px: float) -> void:
	var screen := get_viewport_rect().size
	var half_v := tan(deg_to_rad(Tokens3D.CAM_FOV) * 0.5)
	var band := half_v * room_px / screen.y
	var width := rect.size.x * 0.5 * Tokens3D.CAM_MARGIN / (half_v * screen.x / screen.y)
	var tilt := env_3d.theme.camera_max_tilt
	while tilt > MIN_TILT and rect.size.y * 0.5 * (sin(deg_to_rad(tilt)) - band * cos(deg_to_rad(tilt))) > band * width:
		tilt -= 0.5
	var near := rect.size.y * 0.5 * (1.0 - band / tan(deg_to_rad(tilt)))
	var depth := maxf(near * 2.0 / Tokens3D.CAM_MARGIN, board_3d.content_size().y)
	fit_table(Vector2(rect.size.x, depth), Vector3(rect.get_center().x, 0.0, rect.end.y - near), tilt)


## A âncora diz ao enquadramento o que o bloco ocupa: 0 reserva o topo, e no meio
## ele fica ao lado do tabuleiro sem tirar altura.
func _place(control: Control, rect: Rect2, anchor: float) -> void:
	control.anchor_left = 0.0
	control.anchor_right = 0.0
	control.anchor_top = anchor
	control.anchor_bottom = anchor
	var base := get_viewport_rect().size.y * anchor
	control.offset_left = rect.position.x
	control.offset_right = rect.end.x
	control.offset_top = rect.position.y - base
	control.offset_bottom = rect.end.y - base


func _style_plate() -> void:
	var style := TableStyle.plate()
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 8
	style.content_margin_bottom = 10
	plate.add_theme_stylebox_override("panel", style)
	level_label.add_theme_color_override("font_color", TableStyle.GOLD)
	status_label.add_theme_color_override("font_color", TableStyle.CREAM)
	for label: Label in [level_label, status_label]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	plate.size_flags_horizontal = Control.SIZE_FILL
	btn_restart.custom_minimum_size.x = 0.0
	btn_restart.size_flags_horizontal = Control.SIZE_FILL
	btn_restart.add_theme_font_size_override("font_size", 26)
	TableStyle.style_button(btn_restart as Button, true)
	# O botão ocupa o lugar da placa, para o fim da partida não mexer na mesa.
	btn_restart.visibility_changed.connect(func() -> void: plate.visible = not btn_restart.visible)


## Um rosto por faixa da escada; em rede e a dois, o nome de quem está do outro lado.
func _seat_rival() -> void:
	rival_seat.persona = (1 + (ai_level - 1) * 4 / DifficultyManager.MAX_LEVEL) as TableSeat.Persona
	rival_seat.play(TableSeat.Kind.REST)
	rival_seat.winner = false
	if em_rede:
		rival_seat.title = net_opponent_name()
	elif vs_ai:
		rival_seat.title = ["Yumi", "Léo", "Clara", "Raul"][rival_seat.persona - 1]
	else:
		rival_seat.title = tr("SCORE_PLAYER_2").capitalize()


func _rebirth() -> int:
	var square := 15
	while square > 1 and board[square] != 0:
		square -= 1
	return square


func _route_text(origin: int, dest: int) -> String:
	if dest == 27:
		return "%d → ≈27 → %d" % [origin, _rebirth()]
	if dest == 31:
		return "%d → 31  ✓  %d/5" % [origin, 1 + (player_borne_off if is_player_turn else ai_borne_off)]
	return "%d %s %d" % [origin, "→" if board[dest] == 0 else "↔", dest]


func _preview(event: InputEvent) -> void:
	if game_over or can_throw or not _picker.enabled or not _vez_humana() or valid_moves.is_empty():
		return
	if event is InputEventScreenTouch or event is InputEventMouseButton:
		_light_moves(_picker.target_at(event.position) if event.pressed else null)


## Sem dedo na mesa: de onde se sai em âmbar, aonde se chega em verde. Com o dedo
## numa peça, só o caminho dela.
func _light_moves(held: Variant = null) -> void:
	var cells := {}
	if not game_over and not can_throw and _vez_humana() and _picker.enabled:
		for move in valid_moves:
			if held != null and move.from != held:
				continue
			cells[move.from] = Box.LAST if held != null else Box.OPEN
			cells[move.to] = Box.WATER if move.to == 27 else Box.TARGET
			if held != null and move.to == 27:
				cells[_rebirth()] = Box.TARGET
	if cells.is_empty() and valid_moves.is_empty():
		for square in _last_path:
			cells[square] = Box.LAST
	board_3d.light(cells)


func _on_settled() -> void:
	_picker.enabled = true
	_light_moves()


func _lift_piece(square: int) -> void:
	if not game_over and _vez_humana() and not can_throw:
		for move in valid_moves:
			if move.from == square:
				_held = pieces_3d[square]
				return
	_picker.cancel_drag()


func _move_piece(_square: int, _target: Variant, world: Vector3) -> void:
	if _held and world.is_finite():
		_held.global_position = world + Vector3.UP * 0.2


func _drop_piece(square: int, target: Variant) -> void:
	if not _held:
		return
	_held = null
	board_3d.snap()
	_light_moves()
	for move in valid_moves:
		if move.from == square and move.to == target:
			_on_square_clicked(square)
			return

func _get_square_number(r: int, c: int) -> int:
	if r == 0:
		return c + 1
	elif r == 1:
		return 20 - c
	return 21 + c

func _get_square_row_col(sq_num: int) -> Vector2i:
	if sq_num <= 10:
		return Vector2i(0, sq_num - 1)
	elif sq_num <= 20:
		return Vector2i(1, 20 - sq_num)
	else:
		return Vector2i(2, sq_num - 21)

func _start_new_game() -> void:
	_last_path.clear()
	_picker.cancel_drag()
	_picker.enabled = true
	_held = null
	game_over = false
	is_player_turn = true
	can_throw = true
	current_throw = 0
	has_extra_throw = false
	player_borne_off = 0
	ai_borne_off = 0
	valid_moves.clear()
	ai_level = DifficultyManager.get_level(game_id)
	btn_restart.hide()
	em_rede = net_active()
	_meu_lado = net_side() if em_rede else 1
	if top_bar != null:
		if em_rede:
			top_bar.esconder_modo()
		else:
			top_bar.oferecer_modo(vs_ai)

	board.clear()
	for i in range(1, 31):
		board[i] = 0
		
	# Peças iniciais intercaladas (5 peças cada)
	for i in range(1, 11):
		board[i] = 1 if i % 2 == 1 else 2
		
	_seat_rival()
	board_3d.snap()
	board_3d.clear_throw()
	set_status(tr("SENET_YOUR_TURN") if vs_ai and not em_rede else _frase_da_vez())
	btn_cast_sticks.disabled = not _vez_humana()
	_sync_pieces_3d()
	timer.reset()
	timer.start()

## Refaz a mesa a partir de `board`, sem animar.
func _sync_pieces_3d() -> void:
	board_3d.forget_pieces()
	for p in pieces_root.get_children(): p.queue_free()
	pieces_3d.clear()
	for sq in range(1, 31):
		if board[sq] != 0:
			pieces_3d[sq] = _new_piece(board[sq], _square_point(sq))
	for side in [1, 2]:
		for i in (player_borne_off if side == 1 else ai_borne_off):
			_new_piece(side, board_3d.tray(side, i))
	_refresh_table()


func _new_piece(side: int, at: Vector3) -> Token3D:
	var piece: Token3D = preload("res://shared/3d/Token3D.tscn").instantiate()
	piece.token_type = "pawn"
	piece.token_radius = PIECE_RADIUS
	piece.position = at
	piece.set_meta("side", side)
	pieces_root.add_child(piece)
	piece.mesh_instance.mesh = Box.piece_mesh(side, PIECE_RADIUS)
	piece.apply_visual_material(Box.piece_material(side))
	board_3d.home(piece, at)
	return piece


func _square_point(sq: int) -> Vector3:
	var rc := _get_square_row_col(sq)
	return board_3d.get_cell_position_3d(rc.x, rc.y, 0.0)


## Alvos do toque, destaques e placar conforme `board`.
func _refresh_table() -> void:
	var targets := {31: _square_point(31)}
	for sq in range(1, 31):
		var base := _square_point(sq)
		targets[sq] = base
		if board[sq] != 0:
			var height := PIECE_RADIUS * (2.6 if board[sq] == 1 else 1.6)
			targets[sq] = [base, base + Vector3.UP * height * 0.5, base + Vector3.UP * height]
	_picker.set_targets(targets)
	_light_moves()
	rival_seat.active = not game_over and not is_player_turn if not em_rede else not _vez_humana()

	if em_rede:
		var fora := [player_borne_off, ai_borne_off]
		set_duel_score("%d/5" % fora[_meu_lado - 1], "%d/5" % fora[2 - _meu_lado],
			"SCORE_YOU", net_opponent_name())
		level_label.text = tr("NET_MODE_LABEL") % net_opponent_name()
	elif vs_ai:
		set_duel_score("%d/5" % player_borne_off, "%d/5" % ai_borne_off)
		level_label.text = DifficultyManager.label_for(game_id)
	else:
		set_duel_score("%d/5" % player_borne_off, "%d/5" % ai_borne_off,
			"SCORE_PLAYER_1", "SCORE_PLAYER_2")
		level_label.text = tr("MODE_LABEL") % tr("MODE_TWO_PLAYERS")

func _on_btn_cast_sticks_pressed() -> void:
	if not can_throw or game_over or (em_rede and not _vez_humana()): return
	var lance := _cast_sticks()
	if em_rede:
		net_send({"sticks": lance["faces"]})
	_lancar(lance)


func _on_net_move(payload: Dictionary) -> void:
	if not em_rede or game_over or _vez_humana():
		return
	if can_throw:
		var faces: Variant = payload.get("sticks")
		if faces is int and faces >= 0 and faces <= 15:
			_lancar(_ler_varetas(faces))
		return
	# Com o lance na mesa, a casa de origem ja diz a jogada inteira.
	var origem: Variant = payload.get("from")
	if not origem is int:
		return
	for m in valid_moves:
		if m["from"] == origem:
			_execute_move(_lado(), m["from"], m["to"])
			return


## O lance sem jogada fica na mesa um instante antes de a vez passar.
func net_busy() -> bool:
	return em_rede and not game_over and not can_throw and valid_moves.is_empty()


func _lancar(throw_res: Dictionary) -> void:
	var round_id := _round_serial
	can_throw = false
	_last_path.clear()
	btn_cast_sticks.disabled = true

	current_throw = throw_res["value"]
	has_extra_throw = throw_res["extra"]
	
	board_3d.throw_sticks(throw_res["faces"], current_throw)
	_picker.enabled = false
	
	if em_rede or _vez_humana():
		valid_moves = _get_valid_moves(_lado(), current_throw)
		if valid_moves.is_empty():
			set_status(tr("NO_MOVES_WITH") % current_throw)
			await get_tree().create_timer(board_3d.settle_left() + 0.9).timeout
			if not _same_round(round_id) or game_over:
				return
			_handle_end_of_turn()
		elif _vez_humana():
			var escolha := tr("BACKGAMMON_PICK_CHECKER")
			if not vs_ai and not em_rede:
				escolha = "%s — %s" % [tr("TURN_PLAYER") % _lado(), escolha]
			set_status(escolha)
		_light_moves()
	else:
		board_3d.light({})
		await get_tree().create_timer(board_3d.settle_left() + 0.35).timeout
		if not _same_round(round_id) or game_over:
			return
		_play_ai_move()

## De quem sao as pecas que o toque move agora: ouro (1) ou obsidiana (2).
## Contra a maquina so o ouro e da pessoa; na mesa compartilhada, os dois sao.
func _lado() -> int:
	return 1 if is_player_turn else 2


## Verdadeiro quando quem joga agora esta com o aparelho na mao.
func _vez_humana() -> bool:
	if em_rede:
		return _lado() == _meu_lado
	return is_player_turn or not vs_ai


func _frase_da_vez() -> String:
	if em_rede:
		return tr("NET_YOUR_TURN") if _vez_humana() else tr("NET_THEIR_TURN") % net_opponent_name()
	return tr("TURN_PLAYER") % _lado()


## O jogador trocou o modo: a partida recomeca.
func _on_modo_trocado(novo_vs_ai: bool) -> void:
	vs_ai = novo_vs_ai
	restart_game()


func _cast_sticks() -> Dictionary:
	return _ler_varetas(randi_range(0, 15))


## O lance das quatro varetas. `faces` tem um bit para cada face clara, e e o
## que viaja em rede: qualquer valor de 0 a 15 e um lance possivel.
func _ler_varetas(faces: int) -> Dictionary:
	var white_count: int = 0
	var disp: String = ""
	for i in range(4):
		if faces & (1 << i):
			white_count += 1
			disp += "○"
		else:
			disp += "●"
	var val := 5 if white_count == 0 else white_count
	var extra := (val == 1 or val == 4 or val == 5)
	return {"value": val, "extra": extra, "display": disp, "faces": faces}

func _get_valid_moves(player_id: int, steps: int) -> Array:
	var opponent := 2 if player_id == 1 else 1
	var moves: Array = []
	for sq in range(1, 31):
		if board[sq] == player_id:
			var target := sq + steps
			if target == 31: # Retirada do tabuleiro
				moves.append({"from": sq, "to": 31})
			elif target < 31:
				if board[target] == 0:
					moves.append({"from": sq, "to": target})
				elif board[target] == opponent:
					# Não pode capturar se protegido por peça adjacente
					var protected: bool = false
					if target > 1 and board[target - 1] == opponent: protected = true
					if target < 30 and board[target + 1] == opponent: protected = true
					if not protected:
						moves.append({"from": sq, "to": target})
	return moves

func _on_square_clicked(sq_num: int) -> void:
	if game_over or not _vez_humana() or can_throw: return
	
	for m in valid_moves:
		if m["from"] == sq_num:
			if em_rede:
				net_send({"from": sq_num})
			_execute_move(_lado(), m["from"], m["to"])
			return

func _execute_move(player_id: int, from_sq: int, to_sq: int) -> void:
	var opponent := 2 if player_id == 1 else 1
	_last_path = [from_sq, to_sq]
	board_3d.snap()
	var mover: Token3D = pieces_3d.get(from_sq)
	var swapped: Token3D = pieces_3d.get(to_sq)
	var final_sq := to_sq
	if to_sq == 31:
		board[from_sq] = 0
		if player_id == 1: player_borne_off += 1
		else: ai_borne_off += 1
	else:
		if board[to_sq] == opponent:
			board[from_sq] = opponent
			board[to_sq] = player_id
		else:
			board[from_sq] = 0
			board[to_sq] = player_id
			
		# Casa da Água (27) afoga e manda para o Renascimento (15)
		if to_sq == 27:
			board[to_sq] = 0
			var rebirth := _rebirth()
			_last_path.append(rebirth)
			board[rebirth] = player_id
			final_sq = rebirth

	valid_moves.clear()
	_show_walk(player_id, from_sq, to_sq, final_sq, mover, swapped)
	
	if player_borne_off >= 5:
		_end_game(1)
		return
	elif ai_borne_off >= 5:
		_end_game(2)
		return
		
	_handle_end_of_turn()

## Leva as peças de um estado a outro. Se a mesa não estava como o tabuleiro
## dizia, refaz sem animar.
func _show_walk(side: int, from_sq: int, to_sq: int, final_sq: int, mover: Token3D, swapped: Token3D) -> void:
	pieces_3d.erase(from_sq)
	pieces_3d.erase(to_sq)
	if swapped:
		pieces_3d[from_sq] = swapped
	if final_sq != 31:
		pieces_3d[final_sq] = mover
	if mover == null or not _pieces_match():
		_sync_pieces_3d()
		return
	var goal := board_3d.tray(side, (player_borne_off if side == 1 else ai_borne_off) - 1) if final_sq == 31 else _square_point(final_sq)
	board_3d.home(mover, goal)
	if swapped:
		board_3d.home(swapped, _square_point(from_sq))
	var path: Array = []
	for sq in range(from_sq + 1, to_sq + 1):
		path.append(_square_point(sq))
	board_3d.walk(mover, path, final_sq != to_sq, swapped, _square_point(from_sq))
	_refresh_table()
	_react(side, to_sq, swapped != null)


func _pieces_match() -> bool:
	for sq in range(1, 31):
		var piece: Token3D = pieces_3d.get(sq)
		if (0 if piece == null else int(piece.get_meta("side"))) != board[sq]:
			return false
	return true


func _react(side: int, to_sq: int, swap: bool) -> void:
	var dele := side == (3 - _meu_lado if em_rede else 2)
	var good := swap or to_sq == 31
	if to_sq == 27:
		rival_seat.play(TableSeat.Kind.LOSS if dele else TableSeat.Kind.WIN, board_3d.settle_left() * 0.5)
	elif dele:
		rival_seat.play(TableSeat.Kind.WIN if good else TableSeat.Kind.CHECK)
	elif swap:
		rival_seat.play(TableSeat.Kind.LOSS, board_3d.settle_left() * 0.5)


## O cartão espera a última peça chegar.
func _apresentar_resultado(message: String, player_won: bool, draw: bool, dupla: bool = false) -> void:
	btn_restart.hide()
	btn_cast_sticks.disabled = true
	rival_seat.active = false
	rival_seat.react(0 if draw else (-1 if player_won else 1), board_3d.settle_left())
	var round_id := _round_serial
	var show := func() -> void:
		if _same_round(round_id) and game_over and not result_panel.is_showing():
			_mostrar_cartao(message, player_won, draw, dupla)
	create_tween().tween_callback(show).set_delay(board_3d.settle_left() + 0.2)


func _mostrar_cartao(message: String, player_won: bool, draw: bool, dupla: bool) -> void:
	super._apresentar_resultado(message, player_won, draw, dupla)


func _handle_end_of_turn() -> void:
	var round_id := _round_serial
	valid_moves.clear()
	if has_extra_throw:
		var message := tr("UNO_YOUR_TURN_AGAIN") if _vez_humana() else tr("UNO_AI_TURN_AGAIN")
		if em_rede and not _vez_humana():
			message = _frase_da_vez()
		elif not vs_ai and not em_rede:
			message = "%s · %s" % [tr("TURN_PLAYER") % _lado(), tr("UNO_YOUR_TURN_AGAIN")]
		set_status(message)
		can_throw = true
		if _vez_humana():
			btn_cast_sticks.disabled = false
		elif not em_rede:
			await get_tree().create_timer(maxf(0.7, board_3d.settle_left() + 0.3)).timeout
			if not _same_round(round_id):
				return
			_on_btn_cast_sticks_pressed()
	else:
		is_player_turn = not is_player_turn
		can_throw = true
		rival_seat.active = not is_player_turn if not em_rede else not _vez_humana()
		# Mesa compartilhada: quem esta com o aparelho muda, o botao continua
		# ligado, e o status diz de quem e a vez.
		if em_rede or not vs_ai:
			set_status(_frase_da_vez())
			btn_cast_sticks.disabled = not _vez_humana()
		elif is_player_turn:
			set_status(tr("SENET_YOUR_TURN"))
			btn_cast_sticks.disabled = false
		else:
			set_status(tr("AI_TURN_SHORT"))
			btn_cast_sticks.disabled = true
			await get_tree().create_timer(maxf(0.7, board_3d.settle_left() + 0.3)).timeout
			if not _same_round(round_id):
				return
			_on_btn_cast_sticks_pressed()

func _play_ai_move() -> void:
	var round_id := _round_serial
	var chosen := SenetAI.choose_move(SenetAI.achatar(board), 2, current_throw,
		ai_borne_off, player_borne_off, ai_level)
	if chosen.is_empty():
		set_status(tr("SENET_AI_NO_MOVES"))
		await get_tree().create_timer(0.8).timeout
		if not _same_round(round_id):
			return
		_handle_end_of_turn()
		return

	_execute_move(2, chosen["from"], chosen["to"])

func _end_game(winner: int) -> void:
	timer.stop()
	var extra := {
		"time": timer.get_time(),
		"score_player": player_borne_off,
		"score_ai": ai_borne_off,
		"winner": winner
	}
	if em_rede:
		var venci := winner == _meu_lado
		var placar := " · %d/5 × %d/5" % ([player_borne_off, ai_borne_off] if _meu_lado == 1 else [ai_borne_off, player_borne_off])
		finish_game((tr("RESULT_YOU_WIN") if venci else tr("NET_OPPONENT_WINS") % net_opponent_name()) + placar,
			venci, {"mode": "online"})
	elif not vs_ai:
		# Os dois estao na mesma mesa: o cartao anuncia o lado, nao "voce".
		extra["mode"] = "versus"
		finish_game((tr("PLAYER_WINS") % winner) + " · %d/5 × %d/5" % [player_borne_off, ai_borne_off], winner == 1, extra)
	elif winner == 1:
		finish_game(tr("SENET_WIN"), true, extra)
	else:
		finish_game(tr("SENET_LOSE"), false, extra)


func net_waiting_me() -> bool:
	return _vez_humana()
