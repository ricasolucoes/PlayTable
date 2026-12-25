extends BaseGame

## Connect Four board game implementation.

const Layout := preload("res://games/quatro_em_linha/ConnectFourLayout.gd")
const Disc := preload("res://games/quatro_em_linha/Disc.gd")
const Marks := preload("res://games/quatro_em_linha/RackMarks.gd")
const RIVALS := ["", "Yumi", "Léo", "Clara", "Raul"]

## Quanto a ficha erguida sobe acima da boca do painel: solta no ar quando há
## altura, ou apoiada na boca quando a altura é o que limita o painel.
const LIFT_HIGH := 44.0
const LIFT_LOW := 6.0

## As dimensoes vem das regras: ConnectFourBoard declarava as suas e o jogo
## tambem, tres copias de ROWS/COLS que precisavam concordar por acidente.
const COLS = ConnectFourRules.COLS
const ROWS = ConnectFourRules.ROWS
const CELL_SIZE = Layout.CELL_SIZE

## Estado da partida. As jogadas passam por ConnectFourRules, que e o que a
## suite exercita -- antes havia um ConnectFourBoard com a mesma logica escrita
## de novo sobre um Array de Arrays.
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

## A ficha erguida de quem joga e a sombra dela na casa onde vai parar.
var _held := Disc.new()
var _ghost := Disc.new()
var _aim := COLS / 2
var _pointing := false
var _drag := Vector2.ZERO
var _lift := LIFT_HIGH
var _slide: Tween
## A pessoa do outro lado aparece por trás do painel, sem a placa do nome.
var _rival_cropped := false
## Onde a placa de estado e a de resultado se apoiam: centro, largura e base.
var _dock := Vector3(360, 696, 1268)

@onready var pieces_layer: Node2D = $BoardArea/Well/PiecesLayer
@onready var seat: TableSeat = $Rival/Seat
@onready var marks: Marks = $BoardArea/Marks
@onready var col_buttons_container: HBoxContainer = $BoardArea/ColButtons
@onready var win_modal: ColorRect = $WinModal
@onready var win_modal_title: Label = $WinModal/Panel/Box/WinTitle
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
	return Layout.cell_center(row, 0).y


func _ready() -> void:
	status_label = $StatusCard/StatusLabel
	board = Grid2D.new(ROWS, COLS, 0)
	if top_bar != null and not top_bar.mode_pressed.is_connected(_on_top_bar_mode_pressed):
		top_bar.mode_pressed.connect(_on_top_bar_mode_pressed)
	ai_level = DifficultyManager.get_level(game_id)
	_ler_modo_de_rede()
	
	use_room()
	_dress()
	# Exibe a recompensa com o resultado, depois do destaque da linha.
	win_modal.visibility_changed.connect(func():
		$StatusCard.modulate.a = 0.0 if win_modal.visible else 1.0
		if win_modal.visible:
			$RewardToast.show()
	)
	_setup_column_buttons()
	$BoardArea.set_anchors_preset(Control.PRESET_TOP_LEFT)
	$BoardArea.size = Vector2(COLS, ROWS) * CELL_SIZE
	$VBoxContainer.item_rect_changed.connect(_fit_board)
	$StatusCard.resized.connect(_fit_board)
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

## O estilo da mesa nas placas da cena e as duas fichas que não são jogada.
func _dress() -> void:
	var plate := TableStyle.plate()
	plate.content_margin_left = 22
	plate.content_margin_right = 22
	plate.content_margin_top = 8
	plate.content_margin_bottom = 8
	$StatusCard.add_theme_stylebox_override("panel", plate)
	status_label.add_theme_color_override("font_color", TableStyle.GOLD)
	var result := plate.duplicate() as StyleBoxFlat
	result.border_color = TableStyle.GOLD
	result.set_content_margin_all(12)
	$WinModal/Panel.add_theme_stylebox_override("panel", result)
	win_modal_title.add_theme_color_override("font_color", TableStyle.GOLD)
	TableStyle.style_button($WinModal/Panel/Box/BtnPlayAgain, true)
	for disc: Disc in [_ghost, _held]:
		disc.hide()
		$BoardArea/Well.add_child(disc)
		disc.position = pieces_layer.position
	_ghost.modulate.a = 0.30
	var glance := Timer.new()
	glance.wait_time = 5.5
	glance.autostart = true
	glance.timeout.connect(_glance)
	add_child(glance)


## Enquanto a pessoa pensa, o adversário olha a mesa de vez em quando.
func _glance() -> void:
	if seat.visible and not game_over and not seat.active and not seat.motion.moving() \
			and WalletService.animations_enabled():
		seat.play(TableSeat.Kind.WATCH)


## Enquadra painel, adversário e placa na área que a HUD deixa. O painel é
## medido primeiro e fica com o máximo; o adversário usa o que sobra.
func _fit_board() -> void:
	if not is_inside_tree() or status_label == null:
		return
	var area := get_mobile_hud_metrics().content_rect
	if area.size.x <= 0.0 or area.size.y <= 0.0:
		return
	var rack := Layout.RACK
	var card: Control = $StatusCard
	var side := area.size.x > area.size.y and area.size.x >= 840
	var column := clampf(area.size.x * 0.27, 210, 360) if side else 0.0
	var footer := 8.0 if side else maxf(card.size.y, 52.0) + 32.0
	var wide := (area.size.x - column) * 0.985 / rack.size.x
	var tall := area.size.y - footer
	# Do alto da ficha erguida até o alto do painel.
	var lane_low := Layout.DISC_RADIUS + LIFT_LOW + Layout.MOUTH - rack.position.y
	var lane_high := Layout.DISC_RADIUS + LIFT_HIGH + Layout.MOUTH - rack.position.y
	var factor := maxf(0.1, minf(wide, tall / (rack.size.y + lane_low)))
	var spare := tall - (rack.size.y + lane_high) * factor
	var cropped := not side and spare < 200.0
	if cropped != _rival_cropped:
		_rival_cropped = cropped
		_update_turn_ui.call_deferred()
	var lift := LIFT_LOW if side or cropped else LIFT_HIGH
	if lift != _lift:
		_lift = lift
		_place_held(false)
	if not side:
		# Havendo altura, o pé reserva a placa de resultado inteira. O que ainda
		# sobrar é repartido, para o painel não colar embaixo em tela muito alta.
		footer += clampf(spare - 260.0, 0.0, 40.0) + maxf(0.0, spare - 390.0) * 0.5
	var panel: Control = $BoardArea
	panel.scale = Vector2.ONE * factor
	var left := area.position.x + column + (area.size.x - column - rack.size.x * factor) * 0.5
	if side:
		left = maxf(area.position.x + column, area.get_center().x - rack.size.x * factor * 0.5)
	var top := area.end.y - footer - rack.size.y * factor
	panel.position = (Vector2(left, top) - rack.position * factor).round()
	var lane := lane_low if _lift == LIFT_LOW else lane_high
	$BoardArea/Lane.position.y = rack.position.y - lane
	$BoardArea/Lane.size = Vector2(COLS * CELL_SIZE, lane - rack.position.y)
	_place_rival(area, Rect2(area.position.x, area.position.y, column, area.size.y - card.size.y - 24.0) if side
		else Rect2(area.position, Vector2(area.size.x, top - lane * factor - area.position.y)), top, side)
	_dock = Vector3(area.position.x + column * 0.5 if side else area.get_center().x,
		(column if side else minf(area.size.x, 720.0)) - 24.0, area.end.y - 12.0)
	$WinModal/Panel/Box.vertical = side
	_rest_on_dock($WinModal/Panel, _dock.y)
	_fit_card()


func _place_rival(area: Rect2, free: Rect2, rack_top: float, side: bool) -> void:
	var box: Control = $Rival
	var share := 0.30
	if side:
		var extent := Vector2(minf(free.size.x - 24.0, 300.0), 0)
		extent.y = minf(extent.x + TableSeat.PLATE * 0.62, free.size.y - 16.0)
		box.position = free.position + Vector2((free.size.x - extent.x) * 0.5, (free.size.y - extent.y) * 0.42)
		box.size = extent
		seat.position = Vector2.ZERO
		seat.size = extent
	elif _rival_cropped:
		# Sem altura para a placa, os ombros somem atrás do painel.
		var height := rack_top - area.position.y
		var bust := height / 0.74
		box.position = Vector2(area.position.x, area.position.y)
		box.size = Vector2(area.size.x, height)
		seat.size = Vector2(bust, bust + TableSeat.PLATE * 0.62)
		seat.position = Vector2((area.size.x - bust) * 0.5, 4.0)
		share = height * 0.86 / area.size.y
	else:
		var height := minf(free.size.y - 6.0, 340.0)
		var width := height - TableSeat.PLATE * 0.62
		box.position = Vector2(area.get_center().x - width * 0.5, free.end.y - height)
		box.size = Vector2(width, height)
		seat.position = Vector2.ZERO
		seat.size = box.size
		share = (free.end.y - area.position.y) / area.size.y
	if room != null:
		room.room_share = clampf(share, 0.12, 0.36)


## A placa fica justa na frase e só quebra a linha quando a tela não dá.
func _fit_card() -> void:
	var font := status_label.get_theme_font("font")
	var need := font.get_string_size(status_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		status_label.get_theme_font_size("font_size")).x + 48.0
	# Com a quebra ligada o rótulo guarda a altura da largura antiga, e a placa
	# saía com uma linha a mais.
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if need > _dock.y else TextServer.AUTOWRAP_OFF
	_rest_on_dock($StatusCard, minf(need, _dock.y))


## Apoia a placa na base e deixa a altura crescer para cima com o texto. O
## resultado entra no lugar do estado: a linha que venceu continua à vista.
func _rest_on_dock(plate: Control, width: float) -> void:
	plate.set_anchors_preset(Control.PRESET_TOP_LEFT)
	plate.grow_vertical = Control.GROW_DIRECTION_BEGIN
	plate.offset_left = roundf(_dock.x - width * 0.5)
	plate.offset_right = plate.offset_left + ceilf(width)
	plate.offset_top = _dock.z
	plate.offset_bottom = _dock.z


## Deitado, a base do painel encosta no pé da tela: o descanso de couro da mesa
## sai do quadro para ela pisar no feltro.
func _arrange_room() -> void:
	super()
	if room == null or not is_inside_tree():
		return
	var extent := get_viewport_rect().size
	if extent.x > extent.y:
		var area := get_mobile_hud_metrics().content_rect
		area.end.y = extent.y * 1.10
		room.arrange(area)


func set_status(text: String) -> void:
	super(text)
	_fit_card()


# ------------------------------------------------------------- ficha erguida

## O lado que este aparelho joga agora, ou 0 quando a vez é de outro.
func _my_side() -> int:
	if game_over or is_animating:
		return 0
	if em_rede and not NetworkManager.is_my_turn(_lado_da_vez()):
		return 0
	if vs_ai and not is_player_turn:
		return 0
	return _lado_da_vez()


func _place_held(animated: bool) -> void:
	var spot := pieces_layer.position + Vector2((_aim + 0.5) * CELL_SIZE, Layout.MOUTH - _lift)
	if _slide != null:
		_slide.kill()
	_held.modulate.a = 1.0
	if animated and _held.visible and WalletService.animations_enabled():
		_slide = _held.create_tween()
		_slide.tween_property(_held, "position", spot, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		_held.position = spot


## Mostra a ficha de `side` sobre a coluna apontada, descendo da mão.
func _raise_disc(side: int) -> void:
	var fresh := side > 0 and (not _held.visible or _held.player != side)
	_held.visible = side > 0
	if side > 0:
		_held.player = side
	_place_held(false)
	if fresh and WalletService.animations_enabled():
		var spot := _held.position
		_held.position.y -= 26.0
		_held.modulate.a = 0.0
		_slide = _held.create_tween().set_parallel()
		_slide.tween_property(_held, "position", spot, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_slide.tween_property(_held, "modulate:a", 1.0, 0.12)
	_sync_ghost()


func _sync_ghost() -> void:
	var side := _my_side()
	_ghost.visible = _pointing and side > 0 and ConnectFourRules.can_drop(board, _aim)
	if not _ghost.visible:
		return
	var row := ROWS - 1
	while board.get_cell(row, _aim) != 0:
		row -= 1
	_ghost.player = side
	_ghost.position = pieces_layer.position + Layout.cell_center(row, _aim)


func _point_at(col: int, touching := true) -> void:
	_pointing = touching
	if col != _aim and _my_side() > 0:
		_aim = col
		_place_held(true)
	_sync_ghost()


func _setup_column_buttons() -> void:
	for child in col_buttons_container.get_children():
		child.queue_free()

	for c in range(COLS):
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(CELL_SIZE, ROWS * CELL_SIZE)
		btn.button_down.connect(_on_col_down.bind(c))
		btn.button_up.connect(_on_col_up.bind(c))
		btn.mouse_entered.connect(_point_at.bind(c))
		btn.mouse_exited.connect(_point_at.bind(c, false))
		btn.gui_input.connect(_on_col_input.bind(c))
		btn.flat = true
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(_on_col_pressed.bind(c))
		col_buttons_container.add_child(btn)
	$BoardArea/Lane.gui_input.connect(_on_lane_input)
	$BoardArea/Lane.mouse_exited.connect(func(): _point_at(_aim, false))


func _on_col_down(col: int) -> void:
	_drag = Layout.cell_center(0, col)
	_point_at(col)


## O dedo pode correr de uma coluna para outra antes de soltar. O botão segura
## o ponteiro, então a posição chega sempre na origem de onde ele desceu.
func _on_col_input(event: InputEvent, col: int) -> void:
	if event is InputEventMouse:
		_follow(event.position + Vector2(col * CELL_SIZE, 0), event.button_mask & MOUSE_BUTTON_MASK_LEFT)


## Soltar na própria coluna já é o `pressed` do botão; aqui só entra a troca.
func _on_col_up(col: int) -> void:
	var target := _column_at(_drag)
	_pointing = false
	if target >= 0 and target != col:
		_on_col_pressed(target)
	else:
		_sync_ghost()


func _on_lane_input(event: InputEvent) -> void:
	if not event is InputEventMouse:
		return
	var at: Vector2 = event.position + $BoardArea/Lane.position
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_drag = at
		if event.pressed:
			_point_at(clampi(floori(at.x / CELL_SIZE), 0, COLS - 1))
		else:
			_pointing = false
			if _column_at(at) >= 0:
				_on_col_pressed(_column_at(at))
	else:
		_follow(at, true)


func _follow(at: Vector2, dragging: bool) -> void:
	_drag = at
	var col := _column_at(at)
	if dragging and col >= 0:
		_point_at(col)


## Coluna sob o ponto, ou -1 quando o dedo saiu do painel para desistir.
func _column_at(at: Vector2) -> int:
	var reach := Rect2(0, $BoardArea/Lane.position.y, COLS * CELL_SIZE, 0)
	reach.end.y = Layout.RACK.end.y
	return clampi(floori(at.x / CELL_SIZE), 0, COLS - 1) if reach.grow(CELL_SIZE * 0.5).has_point(at) else -1


func _refuse_column(col: int) -> void:
	_aim = col
	_place_held(false)
	if not WalletService.animations_enabled():
		return
	var x := _held.position.x
	_slide = _held.create_tween()
	for offset in [9.0, -7.0, 4.0, 0.0]:
		_slide.tween_property(_held, "position:x", x + offset, 0.05)


func _on_col_pressed(col: int) -> void:
	if game_over or is_animating or (vs_ai and not is_player_turn):
		return
	if em_rede and not NetworkManager.is_my_turn(_lado_da_vez()):
		return
	if not ConnectFourRules.can_drop(board, col):
		_refuse_column(col)
		set_status(tr("CONNECT4_COLUMN_FULL") % (col + 1))
		return
		
	# No modo local, os dois jogadores usam as mesmas colunas e o lado ativo
	# define a cor da ficha que cai.
	var player_id := 1 if vs_ai or is_player_turn else 2
	if em_rede:
		net_send({"col": col})
	_make_move(col, player_id)


## A jogada do outro aparelho espera a ficha atual terminar de cair.
func net_busy() -> bool:
	return is_animating


## A coluna escolhida pelo outro aparelho.
func _on_net_move(payload: Dictionary) -> void:
	if not em_rede or game_over or is_animating:
		return
	var col := int(payload.get("col", -1))
	if col < 0 or col >= COLS or not ConnectFourRules.can_drop(board, col):
		return
	var lado := _lado_da_vez()
	if lado != NetworkManager.remote_side():
		return
	_make_move(col, lado)

func _make_move(col: int, player_id: int) -> void:
	var round_id := _round_serial
	var row := ConnectFourRules.drop_piece(board, col, player_id)
	if row < 0:
		return
	is_animating = true
	_aim = col
	_pointing = false
	_place_held(false)
	_held.hide()
	_ghost.hide()

	var piece := Disc.new(player_id)
	pieces_layer.add_child(piece)
	var target := Layout.cell_center(row, col)
	piece.position = Vector2(target.x, Layout.MOUTH - _lift)
	piece_instances[Vector2i(row, col)] = piece
	
	var win_cells := ConnectFourRules.get_winning_cells(board, row, col, player_id)
	var has_won := win_cells.size() >= 4
	var is_board_full := ConnectFourRules.is_full(board)
	
	var landed := func():
		# A sala pode ter acabado com a ficha no ar.
		if not _same_round(round_id) or game_over:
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
					await get_tree().create_timer(0.25).timeout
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
		piece.drop_to(target.y, landed)
	else:
		piece.position.y = target.y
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
		# A ficha dela aparece sobre a coluna antes de cair, para dar tempo de ver.
		_aim = ai_col
		_raise_disc(2)
		seat.play(TableSeat.Kind.CHECK)
		await get_tree().create_timer(Quality3D.duration(0.34)).timeout
		if not _same_round(round_id) or game_over or not vs_ai or is_player_turn:
			return
		_make_move(ai_col, 2)
	else:
		is_player_turn = true
		_update_turn_ui()

func _handle_game_won(winner_id: int, win_cells: Array[Vector2i]) -> void:
	game_over = true
	_free_footer()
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
		win_modal_title.text = _plain(tr("WIN_TITLE") if vs_ai else tr("CONNECT4_WIN_PLAYER") % 1)
	else:
		score_p2 += 1
		win_modal_title.text = tr("NET_OPPONENT_WINS") % seat.title if vs_ai else _plain(tr("CONNECT4_WIN_PLAYER") % 2)
	if em_rede:
		win_modal_title.text = _plain(tr("WIN_TITLE")) if venceu else tr("NET_OPPONENT_WINS") % net_opponent_name()
	_set_score_ui()
	if AudioManager:
		if venceu or (not em_rede and not vs_ai):
			AudioManager.play_win()
		else:
			AudioManager.play_lose()
		
	var animated := WalletService.animations_enabled()
	for cell in piece_instances:
		if not cell in win_cells:
			piece_instances[cell].fade_back(0.35 if animated else 0.0)
	marks.show_line(win_cells, animated)
	_close_table(-1 if venceu else 1)


## O aviso de conquista cobre o rodapé quando o jogo usa o cartão comum, e aqui
## o rodapé é do resultado. Em rede o cartão fica: é ele que avisa a saída.
func _free_footer() -> void:
	uses_result_panel = em_rede


## O adversário reage e a placa de estado dá lugar ao resultado.
func _close_table(rival_outcome: int) -> void:
	_raise_disc(0)
	marks.set_turn(0)
	set_status(win_modal_title.text)
	seat.active = false
	if seat.visible:
		seat.react(rival_outcome, 0.15)
	reveal_result_modal(win_modal, 1.0)


## Os textos comuns de resultado começam com um emoji, que aqui não entra.
func _plain(text: String) -> String:
	return text.substr(text.find(" ") + 1) if text.unicode_at(0) > 0x2BFF else text

func _handle_game_draw() -> void:
	game_over = true
	_free_footer()
	$RewardToast.hide()
	report_match_result(false, {
		"draw": true,
		"time": Time.get_ticks_msec() / 1000.0 - _started_at,
		"mode": _modo(),
	})
	win_modal_title.text = tr("DRAW_TITLE")
	if AudioManager: AudioManager.play_draw()
	_close_table(0)

func _update_turn_ui() -> void:
	if game_over:
		return
	_set_score_ui()
	_seat_rival()
	var lado := _lado_da_vez()
	marks.set_turn(lado)
	_raise_disc(_my_side())
	# Sem a placa do adversário na tela, o degrau vai junto com a vez.
	var degrau := "  ·  " + _level_text() if _rival_cropped else ""
	if em_rede:
		var minha := NetworkManager.is_my_turn(lado)
		seat.active = not minha
		set_status(tr("NET_YOUR_TURN") if minha else tr("NET_THEIR_TURN") % net_opponent_name())
		return
	seat.active = vs_ai and not is_player_turn
	if not vs_ai:
		set_status(tr("CONNECT4_PLAYER_TURN") % lado)
	elif is_player_turn:
		set_status(tr("CONNECT4_YOUR_TURN") + degrau)
	else:
		set_status(tr("HE_THINKING") % seat.title)


## Quem senta do outro lado. Contra a máquina o adversário muda com o degrau;
## em rede é a pessoa da sala, e o retrato sai do nome para ser sempre o mesmo.
func _seat_rival() -> void:
	seat.visible = vs_ai or em_rede
	if em_rede:
		seat.persona = (1 + absi(net_opponent_name().hash()) % 4) as TableSeat.Persona
		seat.title = net_opponent_name()
		seat.caption = ""
	elif vs_ai:
		var who := clampi(1 + (ai_level - 1) * 4 / DifficultyManager.MAX_LEVEL, 1, 4)
		seat.persona = who as TableSeat.Persona
		seat.title = RIVALS[who]
		seat.caption = _level_text()


func _level_text() -> String:
	return "%s %d/%d" % [tr(DifficultyManager.tier_name(ai_level)), ai_level, DifficultyManager.MAX_LEVEL]


## O placar fica gravado na travessa do painel, ao lado da ficha de cada um.
## Na barra ele cortava o nome do jogo.
func _set_score_ui() -> void:
	marks.set_scores(score_p1, score_p2)

func _start_new_game() -> void:
	win_modal.visible = false
	$RewardToast.show()
	uses_result_panel = true
	marks.clear_line()
	seat.winner = false
	if seat.motion.kind != TableSeat.Kind.REST:
		seat.play(TableSeat.Kind.REST)
	board.fill(0)
	for child: Disc in pieces_layer.get_children():
		if WalletService.animations_enabled():
			child.fall_out(Layout.RACK.end.y + Layout.DISC_RADIUS, 0.02 * floorf(child.position.x / CELL_SIZE))
		else:
			child.queue_free()
	piece_instances.clear()
	game_over = false
	is_animating = false
	is_player_turn = true
	ai_level = DifficultyManager.get_level(game_id)
	_ler_modo_de_rede()
	if em_rede and NetworkManager.round_number > 1:
		# As cores trocam de dono na revanche, e o placar acompanha a pessoa.
		var placar := score_p1
		score_p1 = score_p2
		score_p2 = placar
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


func net_waiting_me() -> bool:
	return _my_side() != 0
