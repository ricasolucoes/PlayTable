extends BaseGame

## Reversi 3D: tabuleiro de feltro com os discos saindo do suporte de cada lado.

const Disc := preload("res://games/reversi/ReversiDisc.gd")
const DISC_SCENE := preload("res://games/reversi/ReversiDisc.tscn")
const Table := preload("res://games/reversi/ReversiTable.gd")

## Altura de apoio dos discos: o topo da casa.
const FLOOR := Tokens3D.TILE_THICKNESS + 0.002

## Atraso de cada anel de distância na cascata de viradas.
const RIPPLE := 0.06

## Quantos discos virados de uma vez fazem o adversário reagir.
const BIG_TURN := 6

## Duração da arrumação que mostra a contagem no fim.
const COUNT_TIME := 1.1

## Menor inclinação aceita para caber tudo: abaixo disso as casas achatam.
const MIN_TILT := 56.0

var grid_data: Grid2D
var is_player_turn: bool = true
var pieces_3d: Dictionary = {}

## Partida em rede: as pretas sao de quem abriu a sala, as brancas de quem
## entrou. `is_player_turn` continua sendo "a vez deste aparelho"; a jogada do
## outro chega por `_on_net_move` e passa pelo mesmo `_aplicar_jogada`.
var em_rede: bool = false

## Degrau de 1 a 10 do DifficultyManager. Vira orcamento de busca da IA.
var ai_level: int = DifficultyManager.DEFAULT_LEVEL

## Dois no mesmo aparelho: as brancas deixam de ser da maquina e passam a ser
## da pessoa ao lado. O tabuleiro e o mesmo, e quem esta jogando agora se le
## nas casas acesas -- so as do lado da vez acendem.
var vs_ai: bool = true

## Na mesa compartilhada, o lado que o toque controla agora. Fora dela nao
## significa nada: contra a maquina quem toca e sempre as pretas, e em rede
## quem manda e o assento da sala.
var _lado_local: int = 1
var _pressed_cell := Vector2i(-1, -1)

@onready var board_3d: Board3D = $Board3D
@onready var pieces_root: Node3D = $PiecesRoot
@onready var rival_seat: TableSeat = $UI/Rival
@onready var state_box: VBoxContainer = $UI/Estado
@onready var plate: PanelContainer = $UI/Estado/Placa
@onready var level_label: Label = $UI/Estado/Placa/Linhas/LevelLabel

var table: Table
var _count_tween: Tween

## Discos erguidos enquanto o dedo mostra o que a jogada viraria.
var _lifted: Array[Disc] = []

## Instante, em segundos, em que a última jogada termina de se mexer.
var _settled_at := 0.0

func _ready() -> void:
	env_3d = $TabletopEnvironment3D
	status_label = $UI/Estado/Placa/Linhas/StatusLabel
	btn_restart = $UI/Estado/BtnRestart
	ai_level = DifficultyManager.get_level(game_id)
	board_3d.setup_board(8, 8, 0.75, "reversi_green")
	table = Table.new()
	add_child(table)
	table.build(board_3d.content_size().x, board_3d.cell_size)
	# A moldura com suportes toma o lugar da genérica; a medida é a mesma.
	board_3d.frame_mesh.hide()
	# O toque entra pelo proprio tabuleiro: a casa tocada e a casa desenhada.
	board_3d.cell_clicked.connect(_preview_cell)
	board_3d.cell_released.connect(_release_cell)
	board_3d.picker.mouse_exited.connect(_cancel_preview)
	get_window().focus_exited.connect(_cancel_preview)
	# O tema é de tabuleiro: o padrão da cena, `casino_green`, trava a inclinação
	# da câmera em 56 graus para a face da carta não achatar. O tampo é feltro
	# vinho porque a moldura de mogno some sobre a nogueira.
	var theme_3d := GameTheme3D.parlour_walnut()
	theme_3d.room_wood = &""
	theme_3d.room_felt = TableRoom.FELT_WINE
	env_3d.apply_theme(theme_3d)

	if top_bar != null:
		top_bar.oferecer_modo(vs_ai)
		top_bar.mode_pressed.connect(_on_modo_trocado)

	_style_plate()
	get_viewport().size_changed.connect(_arrange_table)
	_arrange_table()
	_start_new_game()

func _start_new_game() -> void:
	_kill_tween(_count_tween)
	_pressed_cell = Vector2i(-1, -1)
	_settled_at = 0.0
	game_over = false
	em_rede = net_active()
	_lado_local = 1
	if top_bar != null:
		# Com dois aparelhos na mesa nao ha modo para escolher.
		if em_rede:
			top_bar.esconder_modo()
		else:
			top_bar.oferecer_modo(vs_ai)
	# As pretas abrem. Em rede, o convidado (brancas) espera a primeira jogada.
	is_player_turn = _meu() == 1
	btn_restart.hide()
	level_label.show()

	ai_level = DifficultyManager.get_level(game_id)
	grid_data = ReversiRules.create_initial_board()
	_seat_rival()
	_sync_pieces_3d()
	if em_rede and not is_player_turn:
		set_status(tr("NET_THEIR_TURN") % net_opponent_name())
	elif not vs_ai:
		set_status(_turn_text())
	else:
		set_status(tr("REVERSI_YOUR_TURN"))


## O lado que este aparelho controla agora: o assento da sala em rede, o lado
## da vez na mesa compartilhada, e sempre as pretas contra a maquina.
func _meu() -> int:
	if em_rede:
		return NetworkManager.local_side()
	return 1 if vs_ai else _lado_local


func _rival() -> int:
	return 3 - _meu()


func _sync_pieces_3d() -> void:
	for p in pieces_root.get_children(): p.queue_free()
	pieces_3d.clear()
	_lifted.clear()
	table.clear_last()

	var black_count: int = 0
	var white_count: int = 0
	board_3d.clear_states()
	for r in range(8):
		for c in range(8):
			var val: int = grid_data.get_cell(r, c)
			if val != 0:
				var piece := _new_disc(val)
				piece.position = board_3d.get_cell_position_3d(r, c, FLOOR)
				pieces_3d[Vector2i(r, c)] = piece

				if val == 1: black_count += 1
				else: white_count += 1

	# As pretas abrem, então são delas os lances ímpares já feitos.
	var played := maxi(0, black_count + white_count - 4)
	table.set_stock(Table.PER_SIDE - ceili(played / 2.0), Table.PER_SIDE - floori(played / 2.0), _meu())
	_pintar_placar(black_count, white_count)
	_highlight_valid_moves()


func _new_disc(side: int) -> Disc:
	var disc: Disc = DISC_SCENE.instantiate()
	disc.face = side
	pieces_root.add_child(disc)
	return disc


## Acende as casas onde o jogador pode pousar uma peca, em lote. Durante a
## cascata os anéis esperam: a mesa mostra primeiro o que a jogada mudou.
func _highlight_valid_moves() -> void:
	board_3d.clear_states()
	table.hide_moves()
	rival_seat.active = not game_over and _rival_to_move()
	if not is_player_turn or game_over:
		return
	var spots: Array[Vector3] = []
	for cell in ReversiRules.get_valid_moves(grid_data, _meu()):
		spots.append(board_3d.get_cell_position_3d(cell.x, cell.y, FLOOR))
	table.show_moves(spots, _settle_left())


func _rival_to_move() -> bool:
	return _lado_local == 2 if not vs_ai and not em_rede else not is_player_turn


func _turn_text() -> String:
	var turn := tr("NET_YOUR_TURN") if em_rede else tr("TURN_PLAYER") % _lado_local
	if vs_ai and not em_rede:
		return tr("REVERSI_YOUR_TURN")
	return turn + " • " + tr("REVERSI_BLACK" if _meu() == 1 else "REVERSI_WHITE")


func _preview_cell(r: int, c: int) -> void:
	_cancel_preview()
	if game_over or not is_player_turn:
		return
	_pressed_cell = Vector2i(r, c)
	var flipped := ReversiRules.get_flipped_pieces(grid_data, _pressed_cell, _meu())
	if flipped.is_empty():
		return
	board_3d.set_cell_state(r, c, Board3D.CellState.SELECTED)
	for f in flipped:
		var disc: Disc = pieces_3d.get(f)
		if disc:
			disc.set_lift(Tokens3D.LIFT_DRAG)
			_lifted.append(disc)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_cancel_preview()


func _cancel_preview() -> void:
	if _pressed_cell.x >= 0:
		_pressed_cell = Vector2i(-1, -1)
		for disc in _lifted:
			if is_instance_valid(disc):
				disc.set_lift(0.0)
		_lifted.clear()
		_highlight_valid_moves()


func _release_cell(r: int, c: int) -> void:
	var same_cell := _pressed_cell == Vector2i(r, c)
	_cancel_preview()
	if same_cell:
		_on_cell_clicked(r, c)


func _on_cell_clicked(r: int, c: int) -> void:
	if game_over or not is_player_turn: return
	
	var pos := Vector2i(r, c)
	var eu := _meu()
	var flipped := ReversiRules.get_flipped_pieces(grid_data, pos, eu)
	if flipped.size() == 0:
		# Recusar calado e o que faz o jogo parecer quebrado: quem nao conhece a
		# regra do flanqueio conclui que o toque nao esta chegando.
		level_label.text = _turn_text()
		set_status(tr("REVERSI_INVALID"))
		if AudioManager:
			AudioManager.play_error()
		return
	
	if em_rede:
		net_send({"r": r, "c": c})
	_aplicar_jogada(pos, eu)
	_after_player_move()


## A jogada do outro aparelho. So na vez dele, e so se for legal aqui tambem.
func _on_net_move(payload: Dictionary) -> void:
	if not em_rede or game_over or is_player_turn:
		return
	var pos := Vector2i(int(payload.get("r", -1)), int(payload.get("c", -1)))
	if not grid_data.is_valid(pos.x, pos.y) or int(grid_data.get_cell(pos.x, pos.y)) != 0:
		return
	var rival := _rival()
	if ReversiRules.get_flipped_pieces(grid_data, pos, rival).size() == 0:
		return
	_aplicar_jogada(pos, rival)
	_after_remote_move()


## Pousa o disco de `player` em `pos` e vira os flanqueados. E o mesmo caminho
## para a pessoa, a IA e o outro aparelho: a mesa nao sabe quem jogou.
func _aplicar_jogada(pos: Vector2i, player: int) -> void:
	var flipped := ReversiRules.get_flipped_pieces(grid_data, pos, player)
	var target := board_3d.get_cell_position_3d(pos.x, pos.y, FLOOR)
	grid_data.set_cell(pos.x, pos.y, player)
	var disc := _new_disc(player)
	pieces_3d[pos] = disc
	table.clear_last()
	var landing := disc.arrive(table.take(player), target, _on_disc_landed.bind(target, flipped.size()))
	var last := landing + Disc.ROCK
	for f in flipped:
		grid_data.set_cell(f.x, f.y, player)
		var turned: Disc = pieces_3d.get(f)
		if turned:
			# A cascata sai do disco jogado: cada anel de distância vira depois.
			var way := f - pos
			var wait := landing + maxi(absi(way.x), absi(way.y)) * RIPPLE if landing > 0.0 else 0.0
			turned.turn_to(player, Vector3(way.y, 0.0, way.x), wait)
			last = maxf(last, wait + Disc.TURN)
	_settled_at = _now() + Quality3D.duration(last)
	_react_to_move(player, flipped.size())
	_update_scores()


func _on_disc_landed(target: Vector3, flips: int) -> void:
	table.mark_last(target + Vector3.UP * Disc.HEIGHT, Quality3D.duration(Disc.ROCK))
	# O som separa a peca que pousa das que viram.
	if AudioManager:
		AudioManager.play_piece_place()
		if flips > 0:
			AudioManager.play_capture()


## Depois da jogada do outro aparelho: minha vez se tenho jogada; senao ele
## joga de novo, e os dois lados chegam a mesma conclusao pelo mesmo tabuleiro.
func _after_remote_move() -> void:
	var minhas := ReversiRules.get_valid_moves(grid_data, _meu())
	var dele := ReversiRules.get_valid_moves(grid_data, _rival())
	if minhas.size() == 0 and dele.size() == 0:
		_end_game()
		return
	if minhas.size() > 0:
		is_player_turn = true
		set_status(_turn_text())
	else:
		is_player_turn = false
		set_status(tr("NET_YOU_PASS") % net_opponent_name())
	_highlight_valid_moves()

func _update_scores() -> void:
	var black_count: int = 0
	var white_count: int = 0
	for r in range(8):
		for c in range(8):
			var v: int = grid_data.get_cell(r, c)
			if v == 1: black_count += 1
			elif v == 2: white_count += 1
	_pintar_placar(black_count, white_count)


## Os discos vao para a barra de cima, iguais aos dos outros dezoito jogos. O
## degrau fica na tela: o numero da dificuldade existia e mexia no XP sem o
## jogador nunca ver em que degrau estava jogando.
func _pintar_placar(pretas: int, brancas: int) -> void:
	if em_rede:
		var meu := pretas if _meu() == 1 else brancas
		var dele := brancas if _meu() == 1 else pretas
		set_duel_score(meu, dele, "NET_YOU", "NET_OPPONENT")
		level_label.text = tr("NET_MODE_LABEL") % net_opponent_name()
		return
	if not vs_ai:
		# Sem maquina na mesa, "voce" e "IA" nao dizem nada: o placar e das cores.
		set_duel_score(pretas, brancas, "REVERSI_BLACK", "REVERSI_WHITE")
		level_label.text = tr("MODE_LABEL") % tr("MODE_TWO_PLAYERS")
		return
	set_duel_score(pretas, brancas)
	level_label.text = DifficultyManager.label_for(game_id)

func _after_player_move() -> void:
	var round_id := _round_serial
	var rival_moves := ReversiRules.get_valid_moves(grid_data, _rival())
	var player_moves := ReversiRules.get_valid_moves(grid_data, _meu())
	
	if rival_moves.size() == 0 and player_moves.size() == 0:
		_end_game()
		return
		
	# Mesa compartilhada: o tabuleiro passa para o outro lado sem sair do
	# aparelho. `is_player_turn` continua verdadeiro porque quem joga agora
	# tambem esta aqui -- o que muda e de quem sao as casas que acendem.
	if not vs_ai and not em_rede:
		if rival_moves.size() > 0:
			_lado_local = _rival()
			set_status(_turn_text())
		else:
			set_status(tr("PLAYER_PASSES") % _rival())
		_highlight_valid_moves()
		return

	if rival_moves.size() > 0:
		is_player_turn = false
		if em_rede:
			set_status(tr("NET_THEIR_TURN") % net_opponent_name())
			_highlight_valid_moves()
			return
		set_status(tr("REVERSI_AI_TURN"))
		_highlight_valid_moves()
		await get_tree().create_timer(maxf(0.6, _settle_left())).timeout
		if not _ai_turn_active(round_id):
			return
		_play_ai_turn()
	else:
		is_player_turn = true
		set_status(tr("NET_THEY_PASS") % net_opponent_name() if em_rede else tr("REVERSI_AI_NO_MOVES"))
		_highlight_valid_moves()

## Pensa fora da linha principal, durante a pausa de encenacao que ja existia.
##
## No degrau 10 a busca chega a meio segundo no computador e mais num telefone.
## A tarefa recebe uma copia plana do tabuleiro, nunca a cena: a cena pode ser
## fechada com a busca ainda rodando.
func _pensar_jogada_ia() -> Vector2i:
	var saida: Array = []
	var tarefa := WorkerThreadPool.add_task(
		ReversiAI.pensar_em_tarefa.bind(ReversiAI.achatar(grid_data), 2, ai_level, saida))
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
	if saida.is_empty() or int(saida[0]) < 0:
		return Vector2i(-1, -1)
	var idx := int(saida[0])
	return Vector2i(idx / ReversiRules.COLS, idx % ReversiRules.COLS)


func _ai_turn_active(round_id: int) -> bool:
	return _same_round(round_id) and vs_ai and not em_rede and not game_over and not is_player_turn


func _play_ai_turn() -> void:
	var round_id := _round_serial
	var ai_move: Vector2i = await _pensar_jogada_ia()
	if not _ai_turn_active(round_id):
		return
	if ai_move != Vector2i(-1, -1):
		_aplicar_jogada(ai_move, 2)
	_update_scores()
	
	var player_moves := ReversiRules.get_valid_moves(grid_data, 1)
	var ai_moves := ReversiRules.get_valid_moves(grid_data, 2)
	
	if player_moves.size() == 0 and ai_moves.size() == 0:
		_end_game()
		return
		
	if player_moves.size() > 0:
		is_player_turn = true
		set_status(tr("REVERSI_YOUR_TURN"))
		_highlight_valid_moves()
	else:
		set_status(tr("REVERSI_YOU_NO_MOVES"))
		await get_tree().create_timer(maxf(0.6, _settle_left())).timeout
		if not _ai_turn_active(round_id):
			return
		_play_ai_turn()

## O jogador trocou o modo: a partida recomeca, porque metade de um Reversi
## contra a maquina nao vira meia partida entre duas pessoas.
func _on_modo_trocado(novo_vs_ai: bool) -> void:
	vs_ai = novo_vs_ai
	restart_game()


func _end_game() -> void:
	# get_winner devolve {"winner", "black", "white"}, nao o id do vencedor.
	var result := ReversiRules.get_winner(grid_data)
	var winner: int = result["winner"]
	var score := "\n%s %d × %d %s" % [tr("REVERSI_BLACK"), result.black, result.white, tr("REVERSI_WHITE")]
	if not vs_ai and not em_rede:
		# Os dois estao na mesma mesa: o cartao anuncia o lado, nao "voce".
		if winner == 0:
			finish_game(tr("DRAW_TITLE") + score, false, {"draw": true, "mode": "versus"})
		else:
			finish_game(tr("PLAYER_WINS") % winner + score, winner == 1, {"mode": "versus"})
		return
	if winner == _meu():
		finish_game(tr("RESULT_YOU_WIN") + score, true, {"mode": "online" if em_rede else "ai"})
	elif winner == _rival():
		var msg := tr("NET_OPPONENT_WINS") % net_opponent_name() if em_rede else tr("RESULT_AI_WINS")
		finish_game(msg + score, false, {"mode": "online" if em_rede else "ai"})
	else:
		finish_game(tr("DRAW_TITLE") + score, false, {"draw": true, "mode": "online" if em_rede else "ai"})


# ------------------------------------------------------------------ mesa

func _style_plate() -> void:
	var style := TableStyle.plate()
	style.content_margin_left = 22
	style.content_margin_right = 22
	style.content_margin_top = 8
	style.content_margin_bottom = 10
	plate.add_theme_stylebox_override("panel", style)
	level_label.add_theme_color_override("font_color", TableStyle.GOLD)
	status_label.add_theme_color_override("font_color", TableStyle.CREAM)
	TableStyle.style_button(btn_restart as Button, true)
	# O botão ocupa o lugar da placa, para o fim da partida não mexer na mesa.
	btn_restart.visibility_changed.connect(func() -> void: plate.visible = not btn_restart.visible)
	result_panel.dismissed.connect(_on_result_dismissed)


## Distribui salão, suportes e placa conforme a tela. O tabuleiro vem primeiro:
## os suportes só aparecem quando cabem sem diminuí-lo.
func _arrange_table() -> void:
	var area := get_mobile_hud_metrics().content_rect
	var board := board_3d.content_size()
	var content := board
	var wide := area.size.x > area.size.y
	var unit := area.size.x / (board.x * Tokens3D.CAM_MARGIN)
	var plate_space := 118.0
	var deep := (board.y + Table.RACK * 2.0) * unit * 0.86
	var spare := area.size.y - deep - plate_space
	var racks := wide or spare >= 180.0
	var column := clampf((area.size.x - area.size.y * 1.30) * 0.5 - 16.0, 180.0, 280.0)
	var seat := Rect2()
	if wide:
		content.x += Table.RACK * 2.0
		seat.size = Vector2(column, minf(area.size.y * 0.46, column + 34.0))
		seat.position = area.position + Vector2(16.0, 12.0)
		_place(state_box, Rect2(area.end.x - column - 46.0, seat.position.y, column + 30.0, 0.0), 0.5)
	elif racks:
		content.y += Table.RACK * 2.0
		seat.size.y = minf(spare * 0.87, 360.0)
		seat.size.x = maxf(170.0, seat.size.y - 34.0)
		seat.position = Vector2(area.get_center().x - seat.size.x * 0.5, area.position.y + 6.0)
		_place(state_box, Rect2(area.position.x + 24.0, area.end.y - 12.0, area.size.x - 48.0, 0.0), 1.0)
	else:
		seat.size.y = clampf(area.size.y - board.y * unit * 0.92 - 24.0, 150.0, 260.0)
		seat.size.x = maxf(170.0, seat.size.y - 34.0)
		seat.position = area.position + Vector2(24.0, 6.0)
		_place(state_box, Rect2(seat.end.x + 16.0, seat.position.y + seat.size.y * 0.32,
			area.end.x - seat.end.x - 40.0, 0.0), 0.0)
	_place(rival_seat, seat, 0.5 if wide else 0.0)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wide or not racks else TextServer.AUTOWRAP_OFF
	level_label.autowrap_mode = status_label.autowrap_mode
	plate.size_flags_horizontal = Control.SIZE_FILL if wide or not racks else Control.SIZE_SHRINK_CENTER
	btn_restart.custom_minimum_size.x = minf(360.0, state_box.offset_right - state_box.offset_left)
	btn_restart.add_theme_font_size_override("font_size", 26 if wide else 32)
	table.arrange(wide, racks)
	if wide:
		fit_table(content)
	else:
		_frame_deep(content, area.end.y - seat.end.y - (plate_space if racks else 0.0) - HUD_GAP * 2.0)
	var floor_height := get_viewport_rect().size.y - area.position.y
	room.room_share = 0.30 if wide else clampf((seat.end.y - area.position.y) / (floor_height * 0.90), 0.12, 0.34)


## Enquadra tabuleiro e suportes sem desperdício. A câmera mede só a borda de
## perto e supõe o conteúdo simétrico em volta do foco; num conjunto fundo a
## borda distante encolhe e sobrava uma faixa vazia lá atrás. Levar o foco para
## longe de quem joga faz as duas bordas encostarem.
func _frame_deep(content: Vector2, room_px: float) -> void:
	var screen := get_viewport_rect().size
	var half_v := tan(deg_to_rad(Tokens3D.CAM_FOV) * 0.5)
	var band := half_v * room_px / screen.y
	var width := content.x * 0.5 * Tokens3D.CAM_MARGIN / (half_v * screen.x / screen.y)
	var tilt := env_3d.theme.camera_max_tilt
	while tilt > MIN_TILT and content.y * 0.5 * (sin(deg_to_rad(tilt)) - band * cos(deg_to_rad(tilt))) > band * width:
		tilt -= 0.5
	var near := content.y * 0.5 * (1.0 - band / tan(deg_to_rad(tilt)))
	var depth := near * 2.0 / Tokens3D.CAM_MARGIN
	if table.has_racks():
		depth = maxf(depth, board_3d.content_size().y)
	# Sem suportes a largura é que limita: 1,5% afasta os cantos da borda em 3:4.
	var span := content.x * (1.0 if table.has_racks() else 1.015)
	fit_table(Vector2(span, depth), Vector3(0.0, 0.0, content.y * 0.5 - near), tilt)


## A âncora diz ao enquadramento o que o bloco ocupa: 0 reserva o topo, 1 o
## rodapé, e no meio ele fica ao lado do tabuleiro sem tirar altura.
func _place(control: Control, rect: Rect2, anchor: float) -> void:
	control.anchor_left = 0.0
	control.anchor_right = 0.0
	control.anchor_top = anchor
	control.anchor_bottom = anchor
	control.grow_vertical = Control.GROW_DIRECTION_BEGIN if anchor == 1.0 else Control.GROW_DIRECTION_END
	var base := get_viewport_rect().size.y * anchor
	control.offset_left = rect.position.x
	control.offset_right = rect.end.x
	control.offset_top = rect.position.y - base
	control.offset_bottom = rect.end.y - base


# ------------------------------------------------------------- adversário

## Um rosto por faixa da escada; na rede e a dois, o assento leva o nome de
## quem está do outro lado.
func _seat_rival() -> void:
	rival_seat.persona = (1 + (ai_level - 1) * 4 / DifficultyManager.MAX_LEVEL) as TableSeat.Persona
	rival_seat.winner = false
	rival_seat.active = false
	rival_seat.play(TableSeat.Kind.REST)
	if em_rede:
		rival_seat.title = net_opponent_name()
	elif vs_ai:
		rival_seat.title = ["Yumi", "Léo", "Clara", "Raul"][rival_seat.persona - 1]
	else:
		rival_seat.title = tr("SCORE_PLAYER_2").capitalize()
	rival_seat.caption = tr("REVERSI_WHITE" if _meu() == 1 or not vs_ai else "REVERSI_BLACK")


## Pousa o próprio disco com um gesto, comemora a jogada grande e sente a que
## levou muitos discos seus.
func _react_to_move(player: int, flips: int) -> void:
	var rival := 2 if not vs_ai and not em_rede else _rival()
	if player == rival:
		rival_seat.play(TableSeat.Kind.WIN if flips >= BIG_TURN else TableSeat.Kind.CHECK)
	elif flips >= BIG_TURN:
		rival_seat.play(TableSeat.Kind.LOSS, Disc.FLIGHT + Disc.FALL)


# ------------------------------------------------------------ fim de partida

## O cartão espera a última cascata e a contagem na mesa: os discos se arrumam
## por cor, os daqui a partir da borda próxima, e a diferença fica à vista.
func _apresentar_resultado(message: String, player_won: bool, draw: bool, dupla: bool = false) -> void:
	btn_restart.hide()
	level_label.hide()
	_highlight_valid_moves()
	var near := 1 if dupla else _meu()
	var result := ReversiRules.count_scores(grid_data)
	var margin: int = (result["black"] - result["white"]) * (1 if near == 1 else -1)
	_kill_tween(_count_tween)
	_count_tween = create_tween()
	_count_tween.tween_interval(_settle_left() + 0.25)
	_count_tween.tween_callback(_count_up.bind(near, signi(margin)))
	_count_tween.tween_interval(maxf(0.0, COUNT_TIME - ResultPanel.ATRASO))
	_count_tween.tween_callback(_show_result.bind(_round_serial, message, player_won, draw, dupla))


func _show_result(round_id: int, message: String, player_won: bool, draw: bool, dupla: bool) -> void:
	if _same_round(round_id) and game_over and not result_panel.is_showing():
		super._apresentar_resultado(message, player_won, draw, dupla)


func _count_up(near: int, outcome: int) -> void:
	rival_seat.react(-outcome)
	table.clear_last()
	var placed := {1: 0, 2: 0}
	for r in range(8):
		for c in range(8):
			var disc: Disc = pieces_3d.get(Vector2i(r, c))
			if disc == null:
				continue
			var i: int = placed[disc.face]
			placed[disc.face] += 1
			var row := 7 - i / 8 if disc.face == near else i / 8
			disc.glide_to(board_3d.get_cell_position_3d(row, i % 8, FLOOR), i * 0.012, 0.42,
				0.30 if disc.face == near else 0.75)


## Fechou o cartão para olhar a mesa: volta a posição em que a partida acabou.
func _on_result_dismissed() -> void:
	if not game_over:
		return
	btn_restart.show()
	for cell: Vector2i in pieces_3d:
		var disc: Disc = pieces_3d[cell]
		var home := board_3d.get_cell_position_3d(cell.x, cell.y, FLOOR)
		if not disc.position.is_equal_approx(home):
			disc.glide_to(home, 0.0, 0.42)


# --------------------------------------------------------------- auxiliares

func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _settle_left() -> float:
	return maxf(0.0, _settled_at - _now())


func _kill_tween(tween: Tween) -> void:
	if tween != null and tween.is_valid():
		tween.kill()


func net_waiting_me() -> bool:
	return is_player_turn
