extends BaseGame

## Connect Four board game implementation.

const PIECE_SCENE = preload("res://shared/ui/Piece2D.tscn")

## As dimensoes vem das regras: ConnectFourBoard declarava as suas e o jogo
## tambem, tres copias de ROWS/COLS que precisavam concordar por acidente.
const COLS = ConnectFourRules.COLS
const ROWS = ConnectFourRules.ROWS
const CELL_SIZE = ConnectFourLayout.CELL_SIZE
const PIECE_RADIUS = ConnectFourLayout.HOLE_RADIUS

## Estado da partida. As jogadas passam por ConnectFourRules, que e o que a
## suite exercita -- antes havia um ConnectFourBoard com a mesma logica escrita
## de novo sobre um Array de Arrays.
var _full_column := -1
var _aim := -1
var board: Grid2D = null
var is_player_turn: bool = true
var vs_ai: bool = true
var is_animating: bool = false

## Partida em rede: vermelho e quem abriu a sala, amarelo e quem entrou. Cada
## aparelho toca so na propria vez; a coluna do outro chega por `_on_net_move`.
var em_rede: bool = false

## Degrau de 1 a 10 do DifficultyManager. Vira orcamento de busca da IA.
var ai_level: int = DifficultyManager.DEFAULT_LEVEL
var score_p1: int = 0
var score_p2: int = 0
var piece_instances := {}  ## Vector2i(linha, coluna) -> no da ficha

## Instante em que a partida comecou, para o tempo entrar no resultado.
var _started_at: float = 0.0

@onready var pieces_layer: Node2D = $BoardArea/PiecesLayer
@onready var board_back: Control = $BoardArea/BoardBack
@onready var board_front: Control = $BoardArea/BoardFront
@onready var col_buttons_container: HBoxContainer = $BoardArea/ColButtons
@onready var win_modal: ColorRect = $WinModal
@onready var win_modal_title: Label = $WinModal/Panel/VBox/WinTitle
@onready var win_modal_sub: Label = $WinModal/Panel/VBox/WinSub
@onready var btn_mode_toggle: Button = $VBoxContainer/TopBar/BtnModeToggle

## Centro vertical da linha `row` na area de desenho.
##
## `drop_piece` preenche do indice ROWS-1 para o 0, entao a linha ROWS-1 e o
## fundo da coluna. No desenho o y cresce para baixo, ou seja o fundo tambem e o
## maior y: linha logica e linha visual sao a mesma, sem inversao. Havia um
## `(ROWS - 1) - row` aqui, apoiado num comentario que dizia o contrario, e ele
## desenhava a primeira ficha de cada coluna no topo com a pilha crescendo para
## baixo.
func cell_center_y(row: int) -> float:
	return row * CELL_SIZE + (CELL_SIZE * 0.5)


func _ready() -> void:
	status_label = $VBoxContainer/StatusCard/StatusLabel
	board = Grid2D.new(ROWS, COLS, 0)
	if top_bar != null and not top_bar.mode_pressed.is_connected(_on_top_bar_mode_pressed):
		top_bar.mode_pressed.connect(_on_top_bar_mode_pressed)
	ai_level = DifficultyManager.get_level(game_id)
	_ler_modo_de_rede()
	
	_setup_board_visuals()
	# Exibe a recompensa com o resultado, depois do destaque da linha.
	win_modal.visibility_changed.connect(func():
		if win_modal.visible:
			$RewardToast.show()
	)
	_setup_column_buttons()
	$BoardArea.set_anchors_preset(Control.PRESET_TOP_LEFT)
	$BoardArea.size = Vector2(COLS, ROWS) * CELL_SIZE
	board_front.draw.connect(_draw_marker)
	$VBoxContainer.item_rect_changed.connect(_fit_board)
	$VBoxContainer/StatusCard.resized.connect(_fit_board)
	_fit_board.call_deferred()
	btn_mode_toggle.pressed.connect(_on_mode_toggle_pressed)
	_update_mode_button()
	_update_turn_ui()
	win_modal.visible = false
	$RewardToast.show()
	_started_at = Time.get_ticks_msec() / 1000.0
	begin_match(_modo())


func _ler_modo_de_rede() -> void:
	em_rede = net_active()
	if em_rede:
		vs_ai = false
	if btn_mode_toggle:
		btn_mode_toggle.visible = false
	if top_bar != null:
		if em_rede:
			top_bar.esconder_modo()
		else:
			top_bar.oferecer_modo(vs_ai)


func _modo() -> String:
	if em_rede:
		return "online"
	return "ai" if vs_ai else "versus"


func _lado_da_vez() -> int:
	return 1 if is_player_turn else 2

func _setup_board_visuals() -> void:
	board_back.queue_redraw()
	board_front.queue_redraw()

func _fit_board() -> void:
	var area: Rect2 = $VBoxContainer.get_rect().intersection(Rect2(Vector2.ZERO, size))
	if mobile_hud_metrics != null:
		area = area.intersection(mobile_hud_metrics.content_rect)
	var card: Control = $VBoxContainer/StatusCard
	var side := area.size.x > area.size.y and area.size.x >= 840
	card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if side else Control.SIZE_FILL
	card.custom_minimum_size.x = clampf(area.size.x * 0.26, 210, 340) if side else 0.0
	if side:
		area.position.x += card.custom_minimum_size.x + 12
		area.size.x -= card.custom_minimum_size.x + 12
	else:
		area.position.y += card.size.y + 12
		area.size.y -= card.size.y + 12
	var panel: Control = $BoardArea
	var factor := minf(area.size.x / (panel.size.x + 36), area.size.y / (panel.size.y + 58))
	panel.scale = Vector2.ONE * maxf(0.1, factor)
	panel.position = (area.get_center() - panel.size * panel.scale / 2).round()


func _draw_marker() -> void:
	var col := _aim if _aim >= 0 else _full_column
	if col < 0:
		return
	var point := Vector2((col + 0.5) * CELL_SIZE, 4)
	var color := Color.WHITE if _aim >= 0 else Color.ORANGE
	board_front.draw_colored_polygon(PackedVector2Array([
		point, point + Vector2(-15, -24), point + Vector2(15, -24)]), color)


func _set_aim(col: int) -> void:
	_aim = col if not game_over and not is_animating and (not vs_ai or is_player_turn) else -1
	board_front.queue_redraw()


func _setup_column_buttons() -> void:
	for child in col_buttons_container.get_children():
		child.queue_free()
		
	for c in range(COLS):
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(CELL_SIZE, ROWS * CELL_SIZE)
		btn.button_down.connect(_set_aim.bind(c))
		btn.button_up.connect(_set_aim.bind(-1))
		btn.flat = true
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(_on_col_pressed.bind(c))
		col_buttons_container.add_child(btn)

func _on_col_pressed(col: int) -> void:
	if game_over or is_animating or (vs_ai and not is_player_turn):
		return
	if em_rede and not NetworkManager.is_my_turn(_lado_da_vez()):
		return
	if not ConnectFourRules.can_drop(board, col):
		_full_column = col
		board_front.queue_redraw()
		set_status(tr("CONNECT4_COLUMN_FULL") % (col + 1))
		return
		
	# No modo local, os dois jogadores usam as mesmas colunas e o lado ativo
	# define a cor da ficha que cai.
	var player_id := 1 if vs_ai or is_player_turn else 2
	if em_rede:
		net_send({"col": col})
	_make_move(col, player_id)


## A coluna escolhida pelo outro aparelho.
func _on_net_move(payload: Dictionary) -> void:
	if not em_rede or game_over or is_animating:
		return
	var col := int(payload.get("col", -1))
	if col < 0 or col >= COLS or not ConnectFourRules.can_drop(board, col):
		return
	var lado := _lado_da_vez()
	if lado != NetworkManager.remote_seat():
		return
	_make_move(col, lado)

func _make_move(col: int, player_id: int) -> void:
	var round_id := _round_serial
	var row := ConnectFourRules.drop_piece(board, col, player_id)
	if row < 0:
		return
	is_animating = true
	if _full_column >= 0:
		_full_column = -1
		_update_turn_ui()
	_set_aim(-1)
		
	var piece := PIECE_SCENE.instantiate()
	piece.is_red = (player_id == 1)
	piece.radius = PIECE_RADIUS
	pieces_layer.add_child(piece)
	var mark := Label.new()
	mark.text = str(player_id)
	mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mark.add_theme_font_size_override("font_size", 26)
	mark.add_theme_color_override("font_color", Color.WHITE if player_id == 1 else Color.BLACK)
	mark.add_theme_color_override("font_outline_color", Color.DARK_RED if player_id == 1 else Color.GOLD)
	mark.add_theme_constant_override("outline_size", 4)
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.size = Vector2(48, 48)
	mark.position = -mark.size / 2
	piece.add_child(mark)
	
	var center_x := col * CELL_SIZE + (CELL_SIZE * 0.5)
	var spawn_y := -60.0
	var target_y := cell_center_y(row)
	
	piece.position = Vector2(center_x, spawn_y)
	piece_instances[Vector2i(row, col)] = piece
	
	var win_cells := ConnectFourRules.get_winning_cells(board, row, col, player_id)
	var has_won := win_cells.size() >= 4
	var is_board_full := ConnectFourRules.is_full(board)
	
	var landed := func():
		if not _same_round(round_id):
			return
		is_animating = false
		if has_won:
			_handle_game_won(player_id, win_cells)
		elif is_board_full:
			_handle_game_draw()
		else:
			if player_id == 1:
				if vs_ai:
					is_player_turn = false
					_update_turn_ui()
					await get_tree().create_timer(0.4).timeout
					if not _same_round(round_id):
						return
					_do_ai_turn()
				else:
					is_player_turn = false
					_update_turn_ui()
			else:
				is_player_turn = true
				_update_turn_ui()
	if WalletService.animations_enabled():
		piece.drop_to(target_y, landed)
	else:
		piece.position.y = target_y
		AudioManager.play_chip_drop()
		# Preserve a trava contra toques consecutivos sem animar a queda.
		piece.create_tween().tween_callback(landed).set_delay(0.18)

## Pensa fora da linha principal, durante a pausa de encenacao que ja existia.
##
## No degrau 10 a busca chega a meio segundo no computador e mais num telefone.
## A tarefa recebe uma copia plana do tabuleiro, nunca a cena: a cena pode ser
## fechada com a busca ainda rodando.
func _do_ai_turn() -> void:
	var round_id := _round_serial
	if game_over or not vs_ai or is_player_turn or em_rede:
		return

	var plano := ConnectFourAI.achatar(board)
	var saida: Array = []
	var tarefa := WorkerThreadPool.add_task(
		ConnectFourAI.pensar_em_tarefa.bind(plano[0], plano[1], 2, ai_level, saida))
	# A arvore fica guardada antes do laco: quando o jogador sai da cena com a
	# busca em andamento, `get_tree()` passa a devolver `null` no quadro
	# seguinte, e `await null.process_frame` estoura. A tarefa nao segura
	# referencia para a cena, entao esperar por ela aqui e seguro.
	var arvore := get_tree()
	while not WorkerThreadPool.is_task_completed(tarefa):
		if arvore == null:
			break
		await arvore.process_frame
	WorkerThreadPool.wait_for_task_completion(tarefa)
	if not _same_round(round_id):
		return

	if game_over or not vs_ai or is_player_turn or em_rede:
		return

	var ai_col: int = int(saida[0]) if not saida.is_empty() else -1
	if ai_col != -1:
		_make_move(ai_col, 2)
	else:
		is_player_turn = true
		_update_turn_ui()

func _handle_game_won(winner_id: int, win_cells: Array[Vector2i]) -> void:
	game_over = true
	$RewardToast.hide()

	# O 4 em Linha terminava direto no modal e nunca publicava a partida: nem a
	# vitoria nem a derrota chegavam na gamificacao. `close_call` marca a
	# partida decidida com o tabuleiro quase cheio, que e a conquista "Por um
	# triz".
	var venceu := winner_id == 1
	if em_rede:
		venceu = NetworkManager.is_my_turn(winner_id)
	report_match_result(venceu, {
		"time": Time.get_ticks_msec() / 1000.0 - _started_at,
		"close_call": _pecas_no_tabuleiro() >= COLS * ROWS - 3,
		"winner": winner_id,
		"mode": _modo(),
	})

	if winner_id == 1:
		score_p1 += 1
		win_modal_title.text = tr("WIN_TITLE") if vs_ai else tr("CONNECT4_WIN_PLAYER") % 1
		win_modal_sub.text = tr("CONNECT4_WIN_DESC") if vs_ai else tr("CONNECT4_WIN_PLAYER_DESC") % 1
	else:
		score_p2 += 1
		win_modal_title.text = tr("CONNECT4_LOSE") if vs_ai else tr("CONNECT4_WIN_PLAYER") % 2
		win_modal_sub.text = tr("CONNECT4_LOSE_DESC") if vs_ai else tr("CONNECT4_WIN_PLAYER_DESC") % 2
	if em_rede:
		win_modal_title.text = tr("WIN_TITLE") if venceu else tr("NET_OPPONENT_WINS") % net_opponent_name()
		win_modal_sub.text = tr("CONNECT4_WIN_DESC") if venceu else tr("CONNECT4_LOSE_DESC")
	_set_score_ui()
	if AudioManager:
		if venceu or (not em_rede and not vs_ai):
			AudioManager.play_win()
		else:
			AudioManager.play_lose()
		
	# Highlight winning pieces
	for cell in win_cells:
		if piece_instances.has(cell):
			piece_instances[cell].set_winning(true)
			if not WalletService.animations_enabled():
				piece_instances[cell].set_process(false)
			
	reveal_result_modal(win_modal, 0.8)

func _handle_game_draw() -> void:
	game_over = true
	$RewardToast.hide()
	report_match_result(false, {
		"draw": true,
		"time": Time.get_ticks_msec() / 1000.0 - _started_at,
		"mode": _modo(),
	})
	win_modal_title.text = tr("DRAW_TITLE")
	win_modal_sub.text = tr("CONNECT4_DRAW_DESC")
	if AudioManager: AudioManager.play_draw()
	reveal_result_modal(win_modal, 0.8)

func _update_turn_ui() -> void:
	if game_over:
		return
	_set_score_ui()
	if em_rede:
		var minha := NetworkManager.is_my_turn(_lado_da_vez())
		set_active_side(minha)
		set_status(tr("NET_YOUR_TURN") if minha else tr("NET_THEIR_TURN") % net_opponent_name())
		return
	set_active_side(is_player_turn)
	if not vs_ai:
		set_status(tr("CONNECT4_PLAYER_TURN") % (1 if is_player_turn else 2))
	elif is_player_turn:
		set_status(tr("CONNECT4_YOUR_TURN") + difficulty_suffix())
	else:
		set_status(tr("CONNECT4_AI_TURN"))


func _set_score_ui() -> void:
	if em_rede:
		var meu := score_p1 if NetworkManager.local_seat == 1 else score_p2
		var dele := score_p2 if NetworkManager.local_seat == 1 else score_p1
		set_duel_score(meu, dele, "NET_YOU", "NET_OPPONENT")
	elif vs_ai:
		set_duel_score(score_p1, score_p2)
	else:
		set_duel_score(score_p1, score_p2, "SCORE_PLAYER_1", "SCORE_PLAYER_2")

func _start_new_game() -> void:
	win_modal.visible = false
	$RewardToast.show()
	_full_column = -1
	_set_aim(-1)
	board.fill(0)
	for child in pieces_layer.get_children():
		child.queue_free()
	piece_instances.clear()
	game_over = false
	is_animating = false
	is_player_turn = true
	ai_level = DifficultyManager.get_level(game_id)
	_ler_modo_de_rede()
	_update_mode_button()
	_started_at = Time.get_ticks_msec() / 1000.0
	begin_match(_modo())
	_update_turn_ui()


## Quantas fichas ja cairam. Usado para reconhecer a partida decidida no fim.
func _pecas_no_tabuleiro() -> int:
	return piece_instances.size()


func _on_mode_toggle_pressed() -> void:
	play_click()
	vs_ai = not vs_ai
	_update_mode_button()
	restart_game()


func _on_top_bar_mode_pressed(novo_vs_ai: bool) -> void:
	play_click()
	vs_ai = novo_vs_ai
	_update_mode_button()
	restart_game()


func _update_mode_button() -> void:
	if btn_mode_toggle:
		btn_mode_toggle.visible = false
	if top_bar != null and not em_rede:
		top_bar.oferecer_modo(vs_ai)
