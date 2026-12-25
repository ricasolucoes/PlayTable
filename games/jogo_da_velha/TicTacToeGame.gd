extends BaseGame

## Tic-Tac-Toe game implementation.

const Board := preload("res://games/jogo_da_velha/TicTacToeBoardVisual.gd")
const Piece := preload("res://games/jogo_da_velha/TicTacToePiece.gd")

## Quem senta do outro lado conforme a escada sobe.
const RIVALS := [
	[TableSeat.Persona.LEO, "Léo"], [TableSeat.Persona.CLARA, "Clara"],
	[TableSeat.Persona.YUMI, "Yumi"], [TableSeat.Persona.RAUL, "Raul"],
]

## Tempo do adversário para olhar a mesa antes de jogar.
const AI_PAUSE := 0.62

## A mão do adversário encosta na mesa neste ponto do gesto.
const HAND_DELAY := 0.10


## A caixa inteira responde ao toque, e cada toque vai para a casa mais próxima.
class CellPicker extends DragPicker3D:
	func target_at(point: Vector2) -> Variant:
		var camera := _camera()
		if camera == null:
			return null
		var outline := PackedVector2Array()
		for corner in Board.corners():
			outline.append(camera.unproject_position(corner))
		if not Geometry2D.is_point_in_polygon(point, outline):
			return null
		var best: Variant = null
		for idx in _screen:
			if best == null or point.distance_squared_to(screen_of(idx)) < point.distance_squared_to(screen_of(best)):
				best = idx
		return best


## Estado da partida. As regras moram em TicTacToeRules, que a suite ja
## exercitava enquanto a cena rodava a propria copia delas.
var board: Grid2D = Grid2D.new(3, 3, 0)
var vs_ai: bool = true
var is_player_turn: bool = true

## Partida em rede: X e quem abriu a sala, O e quem entrou. A mesma mesa que
## os dois jogadores locais usam, so que cada aparelho toca so na propria vez
## e a jogada do outro chega por `_on_net_move`.
var em_rede: bool = false
var score_x: int = 0
var score_o: int = 0
var _score_mode := ""
var _notice_id := 0
var piece_nodes: Array[Node3D] = []
var seat := TableSeat.new()
var picker := CellPicker.new()

## O retângulo da tela que sobra para a caixa, medido da HUD.
var _stage := Rect2()
## Altura do salão, em pixels, para a mesa começar logo acima da caixa.
var _salon := 0.0

## Degrau de 1 a 10 do DifficultyManager, o mesmo dos outros jogos. Quem move
## a escada e o `report_match_result()` do BaseGame; aqui so se le.
var ai_level: int = DifficultyManager.DEFAULT_LEVEL

@onready var board_view: Board = $Board
@onready var pieces_root: Node3D = $Pieces
@onready var btn_mode_toggle: Button = $UI/TopActions/BtnModeToggle
@onready var shell: GameShell = $GameShell

func _ready() -> void:
	env_3d = $TabletopEnvironment3D
	status_label = shell.status_label
	btn_restart = shell.btn_restart
	shell.restart_requested.connect(_on_restart_pressed)
	if top_bar != null and not top_bar.mode_pressed.is_connected(_on_top_bar_mode_pressed):
		top_bar.mode_pressed.connect(_on_top_bar_mode_pressed)
	ai_level = DifficultyManager.get_level(game_id)
	_ler_modo_de_rede()
	_score_mode = _modo()
	_setup_cells()
	_setup_table()
	_update_mode_button()
	_update_level_label()
	_update_turn_ui()
	_maybe_ai_opens()
	begin_match(_modo())


## Entra em rede quando o NetworkManager ja esta em partida deste jogo. Sai da
## rede -- e volta ao duelo local -- quando o outro lado se foi.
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


## O lado que joga agora, 1 (X) ou 2 (O).
func _lado_da_vez() -> int:
	return 1 if is_player_turn else 2


func _update_level_label() -> void:
	shell.level_label.visible = vs_ai or em_rede


## A mesa: feltro azul sob a caixa avermelhada, e o latão refletindo o salão.
func _setup_table() -> void:
	var theme_3d := GameTheme3D.new()
	theme_3d.room_felt = TableRoom.FELT_NAVY
	theme_3d.key_color = Color(1.0, 0.94, 0.84)
	theme_3d.key_energy = 1.2
	# A luz vem do fundo, à esquerda: a sombra cai para o lado de quem joga.
	theme_3d.key_angle_deg = Vector2(-46.0, -148.0)
	theme_3d.fill_energy = 0.18
	theme_3d.rim_energy = 0.35
	theme_3d.ambient_energy = 0.55
	theme_3d.camera_tilt = 56.0
	env_3d.apply_theme(theme_3d)
	# Rasante, ela riscava de branco a borda de perto das casas da esquerda.
	env_3d.rim_light.light_specular = 0.15
	seat.name = "Seat"
	add_child(seat)
	move_child(seat, shell.get_index())
	_update_seat()
	add_child(picker)
	picker.attach(env_3d, Board.TOP)
	var cells := {}
	for i in 9:
		cells[i] = Board.cell_center(i)
	picker.set_targets(cells)
	picker.target_tapped.connect(_on_cell_pressed)
	# O dedo que escorrega dentro da mesma casa ainda é um toque nela.
	picker.drag_ended.connect(func(from: Variant, to: Variant) -> void:
		if from == to:
			_on_cell_pressed(from))
	fit_table(Vector2.ONE * Board.SPAN, Vector3.ZERO, 80.0)
	env_3d.world_env.environment.sky = Board.studio_sky()


func _update_seat() -> void:
	seat.visible = vs_ai and not em_rede
	if not seat.visible:
		return
	var rival: Array = RIVALS[clampi(floori((ai_level - 1) / 2.5), 0, RIVALS.size() - 1)]
	seat.persona = rival[0]
	seat.title = "%s · O" % rival[1]


## Salão com o adversário em cima, a caixa na largura da tela e a placa embaixo.
## Em tela baixa a placa sobe para o lado dele; deitada, os dois viram coluna.
func _layout_mobile_bands() -> void:
	super._layout_mobile_bands()
	if mobile_hud_metrics == null or not is_node_ready():
		return
	var area := mobile_hud_metrics.content_rect
	var foot := mobile_hud_metrics.bottom_rect
	var plate := $GameShell/VBoxContainer as Control
	var plate_height := plate.get_combined_minimum_size().y + 14.0
	if size.x > size.y * 1.15:
		var column := minf(area.size.x * 0.28, 420.0)
		var tall := clampf(area.size.y * 0.56, 190.0, 380.0)
		seat.size = Vector2(minf(tall - TableSeat.PLATE * 0.62, column - 24.0), tall)
		seat.position = area.position + Vector2((column - seat.size.x) * 0.5, 6.0)
		plate.size.x = column - 24.0
		plate.position = Vector2(area.position.x + 12.0,
			seat.position.y + tall + 26.0 if seat.visible else area.position.y + area.size.y * 0.4)
		var actions := $GameShell/ActionRail as Control
		actions.position.x = area.position.x + 12.0
		actions.size.x = column - 24.0
		_salon = area.size.y * 0.18
		var top := area.position.y + _salon * 0.9 + 4.0
		_stage = Rect2(area.position.x + column, top, area.size.x - column * 2.0, foot.end.y - 14.0 - top)
		return
	# De quase cima, a caixa pede pouco menos que a própria largura em altura.
	var spare := area.size.y - plate_height - 14.0 - area.size.x * 0.97
	if spare >= 190.0:
		_salon = clampf(spare, 0.0, (area.size.y + foot.size.y) * 0.30)
		var rim := area.position.y + _salon * 0.9
		var tall := minf(rim + 30.0 - area.position.y, 360.0)
		seat.size = Vector2(tall - TableSeat.PLATE * 0.62, tall)
		seat.position = Vector2(area.get_center().x - seat.size.x * 0.5, rim + 30.0 - tall)
		plate.position.y = area.end.y - plate_height + 7.0
		var top := rim + (34.0 if seat.visible else 12.0)
		_stage = Rect2(area.position.x, top, area.size.x, plate.position.y - 16.0 - top)
		return
	var head := clampf(spare + plate_height, 150.0, 210.0) if seat.visible else plate_height + 12.0
	seat.size = Vector2(head - TableSeat.PLATE * 0.62 + 24.0, head)
	seat.position = area.position + Vector2(14.0, 2.0)
	if seat.visible:
		plate.position.x = seat.position.x + seat.size.x + 18.0
		plate.size.x = area.end.x - 14.0 - plate.position.x
	plate.position.y = area.position.y + (head - plate_height) * 0.5 + 7.0
	_salon = head
	_stage = Rect2(area.position.x, area.position.y + head + 6.0, area.size.x, area.size.y - head - 6.0)


func measure_hud_bands() -> Vector2:
	_recompute_mobile_hud_metrics()
	if not _stage.has_area():
		return super.measure_hud_bands()
	return Vector2(_stage.position.y, get_viewport_rect().size.y - _stage.end.y)


func _apply_fit() -> void:
	super._apply_fit()
	if env_3d == null or not _stage.has_area():
		return
	# Desloca a lente, não a câmera: ao lado do adversário a caixa segue de frente.
	var view := get_viewport_rect().size
	var camera := env_3d.camera
	var lens := 2.0 * camera.near * tan(deg_to_rad(camera.fov) * 0.5)
	if absf(_stage.get_center().x - view.x * 0.5) < 2.0:
		camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	else:
		camera.set_frustum(lens, Vector2((view.x * 0.5 - _stage.get_center().x) / view.y * lens, 0.0),
			camera.near, camera.far)
	picker.refresh_projection()


## O tampo desce até o fim da tela: o botão de nova partida fica sobre a mesa, e
## a caixa não muda de lugar quando ele aparece.
func _has_bottom_controls() -> bool:
	return false


func _arrange_room() -> void:
	super._arrange_room()
	if room != null and _salon > 0.0:
		var top := mobile_hud_metrics.content_rect.position.y
		room.room_share = _salon / maxf(get_viewport_rect().size.y - top, 1.0)


## Do degrau 8 em diante quem abre a partida e a IA.
##
## Jogo da velha e resolvido: contra minimax perfeito quem abre no maximo
## empata. Enquanto o jogador abria sempre, ele nao podia perder -- e a escada
## travava no topo para sempre, porque so a derrota faz descer.
func _maybe_ai_opens() -> void:
	var round_id := _round_serial
	if not vs_ai or game_over or not TicTacToeRules.ai_opens(ai_level):
		return
	is_player_turn = false
	_update_turn_ui()
	set_status(tr("DIFF_AI_OPENS"))
	await get_tree().create_timer(AI_PAUSE).timeout
	if not _same_round(round_id):
		return
	if is_inside_tree():
		_do_ai_turn()


func _setup_cells() -> void:
	for i in 9:
		var piece := Piece.new()
		piece.position = Board.cell_center(i)
		pieces_root.add_child(piece)
		piece_nodes.append(piece)


## O lado de quem segura o aparelho. No duelo local é o do X.
func _near_side() -> int:
	return NetworkManager.local_side() if em_rede else 1


## A mão de cada lado, em coordenadas da mesa: a de cá fica na borda de baixo e
## a de lá no retrato do adversário ou na borda de cima.
func _hand(player_id: int) -> Vector3:
	if player_id == _near_side():
		return Vector3(0.0, 0.9, 3.2)
	if not seat.visible:
		return Vector3(0.0, 0.9, -3.0)
	var camera := env_3d.camera
	var middle := camera.unproject_position(Board.cell_center(4))
	var unit := camera.unproject_position(Board.cell_center(5)).distance_to(middle)
	var reach := (seat.hand_point() - middle) / maxf(unit, 1.0)
	return Vector3(reach.x, 0.9, reach.y)


func _on_cell_pressed(idx: int) -> void:
	if game_over or (vs_ai and not is_player_turn):
		return
		
	# No modo local, a mesma mesa recebe os toques dos dois jogadores. O lado
	# ativo é determinado pela vez; contra a IA, o humano continua sendo o X.
	var player_id := 1 if vs_ai or is_player_turn else 2
	# Em rede, este aparelho so joga pelo proprio assento.
	if em_rede and not NetworkManager.is_my_turn(player_id):
		return
	if board.cells[idx] != 0:
		piece_nodes[idx].nudge()
		_notice_id += 1
		var notice := _notice_id
		set_status(tr("TICTACTOE_OCCUPIED"))
		await get_tree().create_timer(0.8).timeout
		if is_inside_tree() and notice == _notice_id:
			_update_turn_ui()
		return
	if em_rede:
		net_send({"idx": idx})
	_place_move(idx, player_id)


## A jogada do outro aparelho. So vale se for a vez dele e a casa estiver livre.
func _on_net_move(payload: Dictionary) -> void:
	if not em_rede or game_over:
		return
	var idx := int(payload.get("idx", -1))
	if idx < 0 or idx >= 9 or board.cells[idx] != 0:
		return
	var lado := _lado_da_vez()
	if lado != NetworkManager.remote_side():
		return
	_place_move(idx, lado)

func _place_move(idx: int, player_id: int) -> void:
	_notice_id += 1
	var round_id := _round_serial
	board.cells[idx] = player_id
	var piece := piece_nodes[idx]
	piece.piece_type = piece.PieceType.X_PIECE if player_id == 1 else piece.PieceType.O_PIECE
	var from_seat := seat.visible and player_id == 2
	if from_seat:
		seat.play(TableSeat.Kind.CHECK)
	piece.play_spawn_animation(_hand(player_id), HAND_DELAY if from_seat else 0.0)

	var win_combo := TicTacToeRules.get_winning_combo(board, player_id)
	if win_combo.size() > 0:
		_handle_game_won(player_id, win_combo)
		return
		
	if TicTacToeRules.is_draw(board):
		_handle_game_draw()
		return
		
	if player_id == 1:
		if vs_ai:
			is_player_turn = false
			_update_turn_ui()
			await get_tree().create_timer(AI_PAUSE).timeout
			if not _same_round(round_id):
				return
			_do_ai_turn()
		else:
			is_player_turn = false
			_update_turn_ui()
	else:
		is_player_turn = true
		_update_turn_ui()

func _do_ai_turn() -> void:
	if game_over or not vs_ai or em_rede or is_player_turn:
		return
		
	var move := TicTacToeRules.get_move(board, 2, ai_level)
	if move != -1:
		_place_move(move, 2)
	else:
		is_player_turn = true
		_update_turn_ui()

func _handle_game_won(winner_id: int, combo: Array[int]) -> void:
	game_over = true
	
	# A vareta sai quando a última peça assenta e cada peça sobe na passagem dela.
	var landing := 0.0 if Quality3D.reduced_motion() else Piece.FLIGHT - 0.06
	board_view.strike(combo[0], combo[2], landing)
	for i in 3:
		piece_nodes[combo[i]].set_winning(true, landing + 0.08 + 0.11 * i)
	seat.active = false
	seat.react(1 if winner_id == 2 else -1, landing)

	var msg := ""
	if winner_id == 1:
		score_x += 1
		msg = tr("RESULT_YOU_WIN") if vs_ai else tr("TICTACTOE_WIN_PLAYER") % 1
	else:
		score_o += 1
		msg = tr("NET_OPPONENT_WINS") % _rival_name() if vs_ai else tr("TICTACTOE_WIN_PLAYER") % 2
	_pintar_placar()

	var venceu := winner_id == 1
	if em_rede:
		venceu = NetworkManager.is_my_turn(winner_id)
		msg = tr("RESULT_YOU_WIN") if venceu else tr("NET_OPPONENT_WINS") % net_opponent_name()
	# O troféu e o confete já estão na mesa; a frase vai sem emoji.
	msg = msg.trim_prefix("🏆 ").trim_prefix("🎉 ")
	if AudioManager and (venceu or _modo() == "versus"):
		AudioManager.play_win()
	finish_game(msg, venceu, {"ai_level": ai_level, "draw": false, "mode": _modo()})

func _handle_game_draw() -> void:
	game_over = true
	if AudioManager: AudioManager.play_draw()
	var landing := 0.0 if Quality3D.reduced_motion() else Piece.FLIGHT
	for piece in piece_nodes:
		piece.rock(landing + 0.06 * Vector2(piece.position.x, piece.position.z).length())
	seat.active = false
	seat.react(0, landing)
	finish_game(tr("DRAW_TITLE"), false, {"ai_level": ai_level, "draw": true, "mode": _modo()})

func _rival_name() -> String:
	return seat.title.get_slice(" · ", 0)


## O placar da barra: em rede, o meu numero e o do meu assento.
func _pintar_placar() -> void:
	if em_rede:
		var meu := score_x if NetworkManager.local_side() == 1 else score_o
		var dele := score_o if NetworkManager.local_side() == 1 else score_x
		var x := NetworkManager.local_side() == 1
		set_duel_score(meu, dele, tr("NET_YOU") + (" · X" if x else " · O"), tr("NET_OPPONENT") + (" · O" if x else " · X"))
	elif vs_ai:
		set_duel_score(score_x, score_o)
	else:
		set_duel_score(score_x, score_o, "X", "O")


func _update_turn_ui() -> void:
	if game_over: return
	_pintar_placar()
	var symbol := " · X" if is_player_turn else " · O"
	
	if em_rede:
		var minha := NetworkManager.is_my_turn(_lado_da_vez())
		set_active_side(minha)
		shell.set_level(tr("NET_MODE_LABEL") % net_opponent_name())
		set_status((tr("NET_YOUR_TURN") if minha else tr("NET_THEIR_TURN") % net_opponent_name()) + symbol)
		return

	set_active_side(is_player_turn)
	seat.active = seat.visible and not is_player_turn
	shell.set_level(DifficultyManager.label_for(game_id) if vs_ai else "")
	
	if not vs_ai:
		set_status(tr("TICTACTOE_PLAYER_TURN") % _lado_da_vez() + symbol)
	elif is_player_turn:
		set_status(tr("NET_YOUR_TURN") + symbol)
	else:
		set_status(tr("NET_THEIR_TURN") % _rival_name() + symbol)

func _start_new_game() -> void:
	_notice_id += 1
	for player in AudioManager.sfx_players:
		if player.playing and AudioManager._cached_sounds.find_key(player.stream) in ["win", "lose", "draw"]:
			player.stop()
	ai_level = DifficultyManager.get_level(game_id)
	_ler_modo_de_rede()
	if _score_mode != _modo():
		score_x = 0
		score_o = 0
		_score_mode = _modo()
	elif em_rede and NetworkManager.round_number > 1:
		# X e O trocam de dono na revanche, e o placar acompanha a pessoa.
		var placar := score_x
		score_x = score_o
		score_o = placar
	_update_level_label()
	_update_mode_button()
	board.fill(0)
	game_over = false
	is_player_turn = true
	board_view.clear_strike()
	for piece in piece_nodes:
		piece.leave(_hand(1 if piece.piece_type == Piece.PieceType.X_PIECE else 2))
	seat.winner = false
	seat.play(TableSeat.Kind.REST)
	_update_seat()
	_recompute_mobile_hud_metrics()
	_apply_fit()
	_update_turn_ui()
	_maybe_ai_opens()
	begin_match(_modo())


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


func net_waiting_me() -> bool:
	return NetworkManager.is_my_turn(_lado_da_vez())
