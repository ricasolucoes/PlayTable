extends BaseGame

## SenetGame: Senet 3D do Antigo Egito com Tabuleiro Entalhado 3x10 e Peças Conoidais em Ouro/Obsidiana

const SPECIAL_SQUARES = {
	15: {"name": "Renascimento", "symbol": "☥"},
	26: {"name": "Beleza", "symbol": "𓄤"},
	27: {"name": "Água (Nilo)", "symbol": "𓈗"},
	28: {"name": "Três Juízes", "symbol": "𓊹"},
	29: {"name": "Hórus", "symbol": "𓁹"},
	30: {"name": "Rá", "symbol": "𓇳"}
}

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
@onready var _exit_ring := CellHalo3D.new()
var _held: Node3D
var _start_pos: Vector3

## Degrau de 1 a 10 do DifficultyManager. Vira a chance de a IA largar a
## avaliacao e sortear a jogada.
var ai_level: int = DifficultyManager.DEFAULT_LEVEL

## Dois no mesmo aparelho: as pecas de obsidiana deixam de ser da maquina. Cada
## um lanca os proprios bastonetes na sua vez -- o mesmo botao, o mesmo gesto.
var vs_ai: bool = true

@onready var board_3d: Board3D = $Board3D
@onready var pieces_root: Node3D = $PiecesRoot
@onready var shell: GameShell = $UI/GameShell
@onready var btn_cast_sticks: Button = $UI/SticksArea/BtnCastSticks
@onready var sticks_label: Label = $UI/SticksArea/SticksLabel

func _ready() -> void:
	env_3d = $TabletopEnvironment3D
	status_label = shell.status_label
	btn_restart = shell.btn_restart
	shell.restart_requested.connect(_on_restart_pressed)
	btn_cast_sticks.pressed.connect(_on_btn_cast_sticks_pressed)
	ai_level = DifficultyManager.get_level(game_id)
	if top_bar != null:
		top_bar.oferecer_modo(vs_ai)
		top_bar.mode_pressed.connect(_on_modo_trocado)
	board_3d.setup_board(3, 10, 0.65, "wood_checkered")
	add_child(_picker)
	_picker.attach(env_3d)
	add_child(_exit_ring)
	_exit_ring.setup(1, board_3d.cell_size * 0.35)
	_picker.target_tapped.connect(_on_square_clicked)
	_picker.drag_started.connect(_lift_piece)
	_picker.drag_moved.connect(_move_piece)
	_picker.drag_ended.connect(_drop_piece)
	fit_table(board_3d.content_size() + Vector2(board_3d.cell_size, 0), Vector3.RIGHT * board_3d.cell_size * 0.5)
	_start_new_game()

func _lift_piece(square: int) -> void:
	if not game_over and _vez_humana() and not can_throw:
		for move in valid_moves:
			if move.from == square:
				_held = pieces_3d[square]
				_start_pos = _held.global_position
				if move.to == 31:
					_exit_ring.light(0, Tokens3D.COLOR_VALID)
				return
	_picker.cancel_drag()


func _move_piece(_square: int, _target: Variant, world: Vector3) -> void:
	if _held and world.is_finite():
		_held.global_position = world + Vector3.UP * 0.2


func _drop_piece(square: int, target: Variant) -> void:
	if not _held:
		return
	_held.global_position = _start_pos
	_held = null
	_exit_ring.clear()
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
	_picker.cancel_drag()
	_exit_ring.clear()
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
	
	board.clear()
	for i in range(1, 31):
		board[i] = 0
		
	# Peças iniciais intercaladas (5 peças cada)
	for i in range(1, 11):
		board[i] = 1 if i % 2 == 1 else 2
		
	sticks_label.text = tr("SENET_CAST_HINT")
	set_status(tr("SENET_YOUR_TURN"))
	btn_cast_sticks.disabled = false
	_sync_pieces_3d()
	shell.timer.reset()
	shell.timer.start()

func _sync_pieces_3d() -> void:
	for p in pieces_root.get_children(): p.queue_free()
	pieces_3d.clear()
	board_3d.clear_states()
	var targets := {}
	var exit := _get_square_row_col(31)
	targets[31] = board_3d.to_global(board_3d.get_cell_position_3d(exit.x, exit.y, 0.12))
	_exit_ring.move_target(0, targets[31])

	for sq in range(1, 31):
		var val = board[sq]
		var rc := _get_square_row_col(sq)
		var base := board_3d.to_global(board_3d.get_cell_position_3d(rc.x, rc.y, 0.12))
		targets[sq] = base

		if val != 0:
			var piece := preload("res://shared/3d/Token3D.tscn").instantiate()
			piece.token_type = "pawn"
			piece.material_name = "gold" if val == 1 else "obsidian"
			piece.position = board_3d.get_cell_position_3d(rc.x, rc.y, 0.12)
			pieces_root.add_child(piece)
			pieces_3d[sq] = piece
			var height: float = piece.token_radius * 2.6
			targets[sq] = [base, base + Vector3.UP * height * 0.5, base + Vector3.UP * height]
	_picker.set_targets(targets)
			
	if vs_ai:
		set_duel_score("%d/5" % player_borne_off, "%d/5" % ai_borne_off)
		shell.set_level(DifficultyManager.label_for(game_id))
	else:
		set_duel_score("%d/5" % player_borne_off, "%d/5" % ai_borne_off,
			"SCORE_PLAYER_1", "SCORE_PLAYER_2")
		shell.set_level(tr("MODE_LABEL") % tr("MODE_TWO_PLAYERS"))

func _on_btn_cast_sticks_pressed() -> void:
	var round_id := _round_serial
	if not can_throw or game_over: return
	can_throw = false
	btn_cast_sticks.disabled = true
	
	var throw_res := _cast_sticks()
	current_throw = throw_res["value"]
	has_extra_throw = throw_res["extra"]
	
	sticks_label.text = tr("SENET_STICKS") % [throw_res["display"], current_throw]
	
	if _vez_humana():
		valid_moves = _get_valid_moves(_lado(), current_throw)
		if valid_moves.is_empty():
			set_status(tr("NO_MOVES_WITH") % current_throw)
			await get_tree().create_timer(0.9).timeout
			if not _same_round(round_id):
				return
			_handle_end_of_turn()
		else:
			var escolha := tr("SENET_PICK_PIECE") % current_throw
			if not vs_ai:
				escolha = "%s — %s" % [tr("TURN_PLAYER") % _lado(), escolha]
			set_status(escolha)
			var origens: Array = []
			for m in valid_moves:
				origens.append(_get_square_row_col(m["from"]))
			board_3d.set_cells_state(origens, Board3D.CellState.VALID)
	else:
		_play_ai_move()

## De quem sao as pecas que o toque move agora: ouro (1) ou obsidiana (2).
## Contra a maquina so o ouro e da pessoa; na mesa compartilhada, os dois sao.
func _lado() -> int:
	return 1 if is_player_turn else 2


## Verdadeiro quando quem joga agora esta com o aparelho na mao.
func _vez_humana() -> bool:
	return is_player_turn or not vs_ai


## O jogador trocou o modo: a partida recomeca.
func _on_modo_trocado(novo_vs_ai: bool) -> void:
	vs_ai = novo_vs_ai
	restart_game()


func _cast_sticks() -> Dictionary:
	var white_count: int = 0
	var disp: String = ""
	for i in range(4):
		if randf() > 0.5:
			white_count += 1
			disp += "⚪"
		else:
			disp += "⚫"
	var val := 5 if white_count == 0 else white_count
	var extra := (val == 1 or val == 4 or val == 5)
	return {"value": val, "extra": extra, "display": disp}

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
			_execute_move(_lado(), m["from"], m["to"])
			return

func _execute_move(player_id: int, from_sq: int, to_sq: int) -> void:
	var opponent := 2 if player_id == 1 else 1
	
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
			var rebirth := 15
			while board[rebirth] != 0 and rebirth > 1:
				rebirth -= 1
			board[rebirth] = player_id
			
	_sync_pieces_3d()
	
	if player_borne_off >= 5:
		_end_game(1)
		return
	elif ai_borne_off >= 5:
		_end_game(2)
		return
		
	_handle_end_of_turn()

func _handle_end_of_turn() -> void:
	var round_id := _round_serial
	if has_extra_throw:
		status_label.text += " Jogada extra concedida!"
		can_throw = true
		if _vez_humana():
			btn_cast_sticks.disabled = false
		else:
			await get_tree().create_timer(0.7).timeout
			if not _same_round(round_id):
				return
			_on_btn_cast_sticks_pressed()
	else:
		is_player_turn = not is_player_turn
		can_throw = true
		# Mesa compartilhada: quem esta com o aparelho muda, o botao continua
		# ligado, e o status diz de quem e a vez.
		if not vs_ai:
			set_status(tr("TURN_PLAYER") % _lado())
			btn_cast_sticks.disabled = false
		elif is_player_turn:
			set_status(tr("SENET_YOUR_TURN"))
			btn_cast_sticks.disabled = false
		else:
			set_status(tr("AI_TURN_SHORT"))
			btn_cast_sticks.disabled = true
			await get_tree().create_timer(0.7).timeout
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
	shell.timer.stop()
	var extra := {
		"time": shell.timer.get_time(),
		"score_player": player_borne_off,
		"score_ai": ai_borne_off,
		"winner": winner
	}
	if not vs_ai:
		# Os dois estao na mesma mesa: o cartao anuncia o lado, nao "voce".
		extra["mode"] = "versus"
		finish_game(tr("PLAYER_WINS") % winner, winner == 1, extra)
	elif winner == 1:
		finish_game(tr("SENET_WIN"), true, extra)
	else:
		finish_game(tr("SENET_LOSE"), false, extra)
