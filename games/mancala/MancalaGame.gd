extends BaseGame

## Mancala (Kalah) numa prancha talhada. As regras moram em `MancalaAI`; a mesa e
## as animações, em `MancalaTable`.

const Table := preload("res://games/mancala/MancalaTable.gd")

var pits: Array = []
var is_player_turn: bool = true

## Degrau de 1 a 10 do DifficultyManager. Vira orcamento de busca da IA.
var ai_level: int = DifficultyManager.DEFAULT_LEVEL

## Dois no mesmo aparelho: as seis covas de cima deixam de ser da maquina e
## passam a ser da pessoa do outro lado da mesa. O tabuleiro ja e simetrico --
## o que faltava era o toque e o anel chegarem la.
var vs_ai: bool = true

## Partida com outro aparelho. Quem abriu a sala tem as covas 0..5 e começa.
var em_rede: bool = false

## O lado deste aparelho em rede. O tabuleiro vira para ele ficar embaixo.
var _meu_lado: int = 0

## O lado da vez na mesa compartilhada e em rede: 0 e quem tem as covas 0..5,
## 1 e quem tem as 7..12. Contra a maquina e sempre 0.
var _lado_local: int = 0
var _summary := ""
var _last_move: Array = []
var _previewing := false

## As doze covas que se semeiam, na ordem dos aneis. As duas Kalahs (6 e 13)
## ficam de fora: ninguem semeia a partir do proprio deposito.
const COVAS := [0, 1, 2, 3, 4, 5, 7, 8, 9, 10, 11, 12]

@onready var board_root: Node3D = $BoardRoot
@onready var rival_seat: TableSeat = $UI/Rival
@onready var state_box: VBoxContainer = $UI/Estado
@onready var plate: PanelContainer = $UI/Estado/Placa
@onready var level_label: Label = $UI/Estado/Placa/Linhas/LevelLabel

var table: Table

## O toque nas seis covas do jogador, projetado da propria mesa. Era uma fileira
## de seis botoes no pe da tela -- uma grade 2D ancorada sobre um tabuleiro 3D,
## que nunca coincide com ele, e que com o tabuleiro de pe nem faria sentido.
var picker: DragPicker3D = null

## Quantas sementes ha em cada cova, escrito na mesa ao lado dela. Era o texto
## do botao; a cova de cima nem tinha numero.
var count_labels: Array[Label3D] = []

## Em retrato o tabuleiro fica DE PE. As covas do jogador descem pela coluna da
## esquerda, a Kalah dele e a de baixo (perto de quem joga), as da IA sobem pela
## coluna da direita e a Kalah da IA e a de cima. E a mesma semeadura
## anti-horaria de sempre, vista de pe.
const PIT_POSITIONS_3D = {
	0: Vector3(-0.93, Table.TOP, -2.30),
	1: Vector3(-0.93, Table.TOP, -1.38),
	2: Vector3(-0.93, Table.TOP, -0.46),
	3: Vector3(-0.93, Table.TOP, 0.46),
	4: Vector3(-0.93, Table.TOP, 1.38),
	5: Vector3(-0.93, Table.TOP, 2.30),
	6: Vector3(0.0, Table.TOP, 3.31),
	7: Vector3(0.93, Table.TOP, 2.30),
	8: Vector3(0.93, Table.TOP, 1.38),
	9: Vector3(0.93, Table.TOP, 0.46),
	10: Vector3(0.93, Table.TOP, -0.46),
	11: Vector3(0.93, Table.TOP, -1.38),
	12: Vector3(0.93, Table.TOP, -2.30),
	13: Vector3(0.0, Table.TOP, -3.31)
}

const BOARD := Vector2(5.0, 9.0)
const MIN_TILT := 58.0

func _ready() -> void:
	env_3d = $TabletopEnvironment3D
	status_label = $UI/Estado/Placa/Linhas/StatusLabel
	btn_restart = $UI/Estado/BtnRestart
	ai_level = DifficultyManager.get_level(game_id)
	table = Table.new()
	board_root.add_child(table)
	table.build(PIT_POSITIONS_3D)
	table.settled.connect(_update_ui)
	count_labels = table.count_labels
	_setup_picker()
	if top_bar != null:
		top_bar.oferecer_modo(vs_ai)
		top_bar.mode_pressed.connect(_on_modo_trocado)
	# O padrao da cena e mesa de carteado, com teto de 56 graus de inclinacao;
	# tabuleiro em retrato pede a camera mais de cima.
	var theme_3d := GameTheme3D.parlour_walnut()
	theme_3d.room_wood = &""
	theme_3d.room_felt = TableRoom.FELT_TEAL
	env_3d.apply_theme(theme_3d)
	_style_plate()
	get_viewport().size_changed.connect(_layout_board)
	_layout_board()
	_start_new_game()


## Semear e um toque; o `DragPicker3D` entra pelo alvo mais proximo dentro do
## raio, e nao pela casa exatamente sob o dedo. Um dedo que tremeu ao soltar
## sobre a mesma cova continua sendo um toque.
func _setup_picker() -> void:
	picker = DragPicker3D.new()
	add_child(picker)
	picker.attach(env_3d, Table.TOP)
	picker.gui_input.connect(_preview)
	picker.target_tapped.connect(func(id: Variant) -> void: _on_player_pit_clicked(int(id)))
	picker.drag_ended.connect(func(de: Variant, ate: Variant) -> void:
		if ate != null and ate == de:
			_on_player_pit_clicked(int(de))
		else:
			_show_move(_last_move))


func _layout_board() -> void:
	var size := get_viewport().get_visible_rect().size
	var wide := size.x > size.y
	board_root.rotation.y = (PI / 2 if wide else 0.0) + PI * _meu_lado
	table.face_viewer(board_root.rotation.y)
	table.own_side(_meu_lado)
	var area := get_mobile_hud_metrics().content_rect
	if wide:
		var column := clampf(area.size.x * 0.17, 170.0, 260.0)
		_place(rival_seat, Rect2(area.position + Vector2(10.0, 8.0),
			Vector2(column, minf(area.size.y * 0.5, column + 34.0))), 0.5)
		_place(state_box, Rect2(area.end.x - column - 14.0, area.position.y + 12.0, column + 4.0, 0.0), 0.5)
		fit_table(Vector2(BOARD.y * area.size.x / (area.size.x - column * 1.5), BOARD.x))
	else:
		var tall := clampf(area.size.y * 0.19, 140.0, 240.0)
		var seat := Rect2(area.position + Vector2(24.0, 4.0), Vector2(maxf(170.0, tall - 34.0), tall))
		_place(rival_seat, seat, 0.0)
		_place(state_box, Rect2(seat.end.x + 16.0, seat.position.y + tall * 0.24, area.end.x - seat.end.x - 40.0, 0.0), 0.0)
		_frame_deep(BOARD, area.end.y - seat.end.y - HUD_GAP * 2.0)
		room.room_share = clampf(tall / (size.y - area.position.y) / 0.9, 0.12, 0.34)
	if wide:
		room.room_share = 0.30
	var targets := {}
	for i in COVAS:
		targets[i] = [board_root.to_global(PIT_POSITIONS_3D[i]), count_labels[i].global_position]
	picker.set_targets(targets)


## A câmera mede só a borda de perto e supõe o conteúdo simétrico em volta do
## foco; num tabuleiro fundo a borda distante encolhe e sobrava faixa vazia lá
## atrás. O foco vai para longe de quem joga até as duas bordas encostarem.
func _frame_deep(content: Vector2, room_px: float) -> void:
	var screen := get_viewport_rect().size
	var half_v := tan(deg_to_rad(Tokens3D.CAM_FOV) * 0.5)
	var band := half_v * room_px / screen.y
	var width := content.x * 0.5 * Tokens3D.CAM_MARGIN / (half_v * screen.x / screen.y)
	var tilt := env_3d.theme.camera_max_tilt
	while tilt > MIN_TILT and content.y * 0.5 * (sin(deg_to_rad(tilt)) - band * cos(deg_to_rad(tilt))) > band * width:
		tilt -= 0.5
	var near := content.y * 0.5 * (1.0 - band / tan(deg_to_rad(tilt)))
	fit_table(Vector2(content.x, near * 2.0 / Tokens3D.CAM_MARGIN), Vector3(0.0, 0.0, content.y * 0.5 - near), tilt)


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


func _move_path(origin: int) -> Array:
	var end := origin
	var skip := 13 if origin < 6 else 6
	for seed in pits[origin]:
		end = (end + 1) % 14
		if end == skip:
			end = (end + 1) % 14
	return [origin, end]


func _show_move(path: Array, previewing := false) -> void:
	_previewing = previewing and not path.is_empty()
	_paint_rings(path)


## O aro aceso diz quais covas são de quem joga; com o dedo na cova, só ela e a
## chegada ficam acesas.
func _paint_rings(path: Array) -> void:
	for i in 14:
		var color := Table.RING_IDLE
		if not _previewing and picker.enabled and i in COVAS and _dono_da_cova(i) == _lado() and pits[i] > 0:
			color = Table.RING_OPEN
		table.paint_ring(i, color)
	if path.is_empty():
		return
	if _previewing:
		table.paint_ring(path[0], Table.RING_FROM)
		table.paint_ring(path[1], Table.RING_TO)
	elif not picker.enabled:
		table.paint_ring(path[1], Table.RING_FROM)


func _preview(event: InputEvent) -> void:
	if not picker.enabled or not (event is InputEventScreenTouch or event is InputEventMouseButton):
		return
	if event is InputEventMouseButton and (event.button_index != MOUSE_BUTTON_LEFT or event.device == InputEvent.DEVICE_ID_EMULATION):
		return
	if event.canceled:
		_show_move(_last_move)
	elif event.pressed:
		var id: Variant = picker.target_at(event.position)
		if id != null and _dono_da_cova(id) == _lado() and pits[id] > 0:
			_show_move(_move_path(id), true)


## De quem sao as covas que o toque semeia agora.
func _lado() -> int:
	return _lado_local if em_rede or not vs_ai else 0


func _frase_da_vez() -> String:
	if em_rede:
		return tr("NET_YOUR_TURN") if is_player_turn else tr("NET_THEIR_TURN") % net_opponent_name()
	return tr("TURN_PLAYER") % (_lado() + 1)


## A cova pertence ao lado? As de 0 a 5 sao do primeiro, as de 7 a 12 do segundo.
static func _dono_da_cova(cova: int) -> int:
	return 0 if cova <= 5 else 1


## Quantas sementes o lado ja guardou.
func _kalah(lado: int) -> int:
	return pits[MancalaAI.KALAH_JOGADOR if lado == 0 else MancalaAI.KALAH_IA]


## O jogador trocou o modo: a partida recomeca.
func _on_modo_trocado(novo_vs_ai: bool) -> void:
	vs_ai = novo_vs_ai
	restart_game()


func _start_new_game() -> void:
	picker.cancel_drag()
	_summary = ""
	_last_move = []
	game_over = false
	em_rede = net_active()
	var lado := net_side() - 1 if em_rede else 0
	if lado != _meu_lado:
		_meu_lado = lado
		_layout_board()
	is_player_turn = _meu_lado == 0
	_lado_local = 0
	btn_restart.hide()
	if top_bar != null:
		if em_rede:
			top_bar.esconder_modo()
		else:
			top_bar.oferecer_modo(vs_ai)

	ai_level = DifficultyManager.get_level(game_id)
	pits.clear()
	for i in range(14):
		pits.append(0 if (i == 6 or i == 13) else 4)
		
	_seat_rival()
	set_status(tr("MANCALA_YOUR_TURN_LONG") if vs_ai and not em_rede else _frase_da_vez())
	table.set_seeds(pits)
	_update_ui()

func _update_ui() -> void:
	# Enquanto as sementes andam, o placar espera por elas.
	var settled := table.settle_left() <= 0.0
	if em_rede:
		if settled:
			set_duel_score(_kalah(_meu_lado), _kalah(1 - _meu_lado), "SCORE_YOU", net_opponent_name())
		level_label.text = _summary if _summary else tr("NET_MODE_LABEL") % net_opponent_name()
	elif vs_ai:
		if settled:
			set_duel_score(pits[6], pits[13])
		level_label.text = _summary if _summary else DifficultyManager.label_for(game_id)
	else:
		if settled:
			set_duel_score(pits[6], pits[13], "SCORE_PLAYER_1", "SCORE_PLAYER_2")
		level_label.text = _summary if _summary else tr("MANCALA_RING")
	rival_seat.active = not game_over and (not is_player_turn or (not em_rede and _lado() == 1))
	picker.enabled = is_player_turn and not game_over and settled
	_show_move(_last_move)

## Semeia a cova do jogador. A regra e a mesma que a busca da IA usa: semear,
## pular a Kalah do adversario, turno extra e captura moram todos em
## `MancalaAI.semear()`. Enquanto a cena tinha a propria copia -- uma para cada
## lado, alias -- nada garantia que a IA estivesse buscando sobre o jogo que a
## cena de fato jogava.
func _on_player_pit_clicked(pit_idx: int) -> void:
	if game_over or not is_player_turn or pit_idx not in COVAS: return
	# A cova tem de ser de quem joga agora. Contra a maquina isso quer dizer as
	# seis de baixo; na mesa compartilhada, as do lado da vez.
	var lado := _lado()
	if _dono_da_cova(pit_idx) != lado or pits[pit_idx] == 0:
		set_status(tr("MANCALA_RING") if _dono_da_cova(pit_idx) != lado else tr("MANCALA_EMPTY"))
		return

	if em_rede:
		net_send({"pit": pit_idx})
	_jogar(pit_idx)


func _on_net_move(payload: Dictionary) -> void:
	if not em_rede or game_over or is_player_turn:
		return
	var cova: Variant = payload.get("pit")
	if cova is int and cova in COVAS and _dono_da_cova(cova) == _lado() and pits[cova] > 0:
		_jogar(cova)


## O lance de uma pessoa, deste aparelho ou do outro.
func _jogar(pit_idx: int) -> void:
	var round_id := _round_serial
	var ganhou := _semear(pit_idx, _lado())
	if _check_game_over(): return

	if ganhou["extra"]:
		set_status(tr("MANCALA_FREE_TURN") if is_player_turn else _frase_da_vez())
		_update_ui()
		return

	# Mesa compartilhada: a vez atravessa o tabuleiro e os aneis mudam de lado.
	if em_rede or not vs_ai:
		_lado_local = 1 - _lado_local
		if em_rede:
			is_player_turn = _lado_local == _meu_lado
		set_status(_frase_da_vez())
		_update_ui()
		return

	is_player_turn = false
	set_status(tr("AI_TURN_SHORT"))
	_update_ui()
	await get_tree().create_timer(maxf(0.7, table.settle_left() + 0.35)).timeout
	if not _ai_active(round_id):
		return
	_play_ai_turn()


## Aplica a semeadura e redesenha. Devolve `{extra, capturou}` -- quantas gemas
## a captura levou, para a cena ter o que dizer.
func _semear(cova: int, lado: int) -> Dictionary:
	var kalah := MancalaAI.KALAH_JOGADOR if lado == 0 else MancalaAI.KALAH_IA
	var plano := MancalaAI.achatar(pits)
	_last_move = _move_path(cova)
	var antes := pits.duplicate()
	var before := plano[kalah]
	var deposits := (cova % 7 + int(pits[cova]) + 7) / 13
	var extra := MancalaAI.semear(plano, cova, lado)
	for i in range(14):
		pits[i] = plano[i]

	# O depósito também pode receber sementes durante voltas completas.
	var end: int = _last_move[1]
	var capturou := 0
	if end in COVAS and plano[end] == 0:
		capturou = plano[kalah] - before - deposits
	_summary = ""
	if capturou:
		var actor := tr("SCORE_PLAYER_1" if lado == 0 else "SCORE_PLAYER_2").capitalize()
		if em_rede:
			actor = net_name(lado + 1)
		elif vs_ai and lado == 1:
			actor = tr("SCORE_AI").to_upper()
		elif vs_ai:
			actor = tr("SCORE_YOU").capitalize()
		_summary = tr("MANCALA_CAPTURE") % [actor, capturou]

	table.sow(antes, pits, cova, _stops(cova, antes[cova]), [end, 12 - end] if capturou else [], kalah)
	if extra:
		table.cheer(kalah)
	_react(lado, extra, capturou)
	_update_ui()
	return {"extra": extra, "capturou": capturou}


## As covas em que cada semente cai, na ordem.
func _stops(origin: int, seeds: int) -> Array:
	var stops: Array = []
	var at := origin
	while stops.size() < seeds:
		at = (at + 1) % 14
		if at != (13 if origin < 6 else 6):
			stops.append(at)
	return stops


func _react(lado: int, extra: bool, capturou: int) -> void:
	var dele := lado == (1 - _meu_lado if em_rede else 1)
	if dele:
		rival_seat.play(TableSeat.Kind.WIN if capturou or extra else TableSeat.Kind.CHECK)
	elif capturou:
		rival_seat.play(TableSeat.Kind.LOSS, table.settle_left() * 0.6)


## O cartão espera as sementes chegarem aos depósitos.
func _apresentar_resultado(message: String, player_won: bool, draw: bool, dupla: bool = false) -> void:
	btn_restart.hide()
	rival_seat.active = false
	rival_seat.react(0 if draw else (-1 if player_won else 1), table.settle_left())
	var round_id := _round_serial
	var show := func() -> void:
		if _same_round(round_id) and game_over and not result_panel.is_showing():
			_mostrar_cartao(message, player_won, draw, dupla)
	create_tween().tween_callback(show).set_delay(table.settle_left() + 0.2)


func _mostrar_cartao(message: String, player_won: bool, draw: bool, dupla: bool) -> void:
	super._apresentar_resultado(message, player_won, draw, dupla)

## Pensa fora da linha principal, durante a pausa de encenacao que ja existia.
func _ai_active(round_id: int) -> bool:
	return _same_round(round_id) and vs_ai and not is_player_turn and not game_over


func _play_ai_turn() -> void:
	var round_id := _round_serial
	var plano := MancalaAI.achatar(pits)
	var saida: Array = []
	var tarefa := WorkerThreadPool.add_task(
		MancalaAI.pensar_em_tarefa.bind(plano, 1, ai_level, saida))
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
	if not _ai_active(round_id):
		return

	var cova: int = int(saida[0]) if not saida.is_empty() else -1
	if cova < 0:
		_check_game_over()
		return

	var ganhou := _semear(cova, 1)
	if _check_game_over(): return

	if ganhou["extra"]:
		set_status(tr("MANCALA_AI_FREE_TURN"))
		await get_tree().create_timer(maxf(0.7, table.settle_left() + 0.25)).timeout
		if not _ai_active(round_id):
			return
		_play_ai_turn()
		return
		
	is_player_turn = true
	set_status(tr("MANCALA_YOUR_TURN"))
	_update_ui()

func _check_game_over() -> bool:
	var player_empty: bool = true
	for i in range(6):
		if pits[i] > 0: player_empty = false; break
		
	var ai_empty: bool = true
	for i in range(7, 13):
		if pits[i] > 0: ai_empty = false; break
		
	if player_empty or ai_empty:
		# Coleta sementes restantes
		for i in range(6): pits[6] += pits[i]; pits[i] = 0
		for i in range(7, 13): pits[13] += pits[i]; pits[i] = 0
		table.sweep(pits)
		_update_ui()

		if em_rede:
			var minhas := _kalah(_meu_lado)
			var dele := _kalah(1 - _meu_lado)
			if minhas == dele:
				finish_game(tr("RESULT_DRAW_SCORE") % [minhas, dele], false, {"draw": true, "mode": "online"})
			else:
				var frase := tr("RESULT_YOU_WIN") if minhas > dele else tr("NET_OPPONENT_WINS") % net_opponent_name()
				finish_game(frase + " · %d × %d" % [minhas, dele], minhas > dele, {"mode": "online"})
			return true
		if not vs_ai:
			# Os dois estao na mesma mesa: o cartao anuncia o lado, nao "voce".
			if pits[6] > pits[13]:
				finish_game(tr("PLAYER_WINS") % 1 + " · %d × %d" % [pits[6], pits[13]], true, {"mode": "versus"})
			elif pits[13] > pits[6]:
				finish_game(tr("PLAYER_WINS") % 2 + " · %d × %d" % [pits[6], pits[13]], false, {"mode": "versus"})
			else:
				finish_game(tr("RESULT_DRAW_SCORE") % [pits[6], pits[13]], false, {"draw": true, "mode": "versus"})
			return true
		if pits[6] > pits[13]:
			finish_game(tr("RESULT_YOU_WIN_SCORE") % [pits[6], pits[13]], true)
		elif pits[13] > pits[6]:
			finish_game(tr("RESULT_AI_WINS_SCORE") % [pits[13], pits[6]])
		else:
			finish_game(tr("RESULT_DRAW_SCORE") % [pits[6], pits[13]], false, {"draw": true})
		return true
	return false


func net_waiting_me() -> bool:
	return is_player_turn
