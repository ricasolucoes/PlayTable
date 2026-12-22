class_name SudokuGame
extends BaseGame

const CELL_SCENE := preload("res://games/sudoku/SudokuCell.tscn")
const Paper := preload("res://games/sudoku/SudokuPaper.gd")
const Key := preload("res://games/sudoku/SudokuKey.gd")

@onready var main_grid = $BoardContainer/MainGrid
@onready var num_pad = $NumberPad
@onready var btn_notes = $Actions/BtnNotes
@onready var shell: GameShell = $GameShell

var cells_2d := [] # 9x9 Array of SudokuCell
var solution_grid := []
var notes_mode := false
var selected_cell: SudokuCell = null
## Última casa tocada, inclusive pista: dela saem os realces.
var marked_cell: SudokuCell = null
var paper := Paper.new()
var plate := Panel.new()

func _ready() -> void:
	status_label = shell.status_label
	btn_restart = shell.btn_restart
	shell.restart_requested.connect(_on_restart_pressed)
	register_mobile_band($BoardContainer, &"content", 8.0)
	# O Sudoku distribui cabeçalho e teclado dentro da área segura da grade.
	for rail in [$GameShell/VBoxContainer, $GameShell/ActionRail]:
		rail.set_meta("collapse_when_hidden", true)
		rail.hide()
	for item in [shell.level_label, status_label, btn_notes.get_parent(), num_pad]:
		item.reparent($BoardContainer, false)
		item.set_anchors_preset(Control.PRESET_TOP_LEFT)
	btn_notes.setup(Key.Kind.PENCIL)
	plate.add_theme_stylebox_override("panel", TableStyle.plate())
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for back: Control in [plate, paper]:
		$BoardContainer.add_child(back)
		$BoardContainer.move_child(back, 0)
	use_room(TableRoom.FELT_TEAL)
	shell.timer.time_changed.connect(_show_time)
	_setup_board_ui()
	_setup_numpad()
	$BoardContainer.resized.connect(_ajustar_tabuleiro)
	_ajustar_tabuleiro.call_deferred()
	_start_new_game()
	begin_match()

func _setup_board_ui() -> void:
	cells_2d.clear()
	for r in range(9):
		var row := []
		for c in range(9):
			row.append(null)
		cells_2d.append(row)
		
	var blocks := []
	for i in range(9):
		var b = GridContainer.new()
		b.columns = 3
		b.add_theme_constant_override("h_separation", SEP_CASA)
		b.add_theme_constant_override("v_separation", SEP_CASA)
		main_grid.add_child(b)
		blocks.append(b)
		
	for r in range(9):
		for c in range(9):
			var cell = CELL_SCENE.instantiate() as SudokuCell
			cell.setup(r, c)
			cell.cell_clicked.connect(_on_cell_clicked)
			var block_idx = (r / 3) * 3 + (c / 3)
			blocks[block_idx].add_child(cell)
			cells_2d[r][c] = cell

## As casas se encostam: quem separa são as linhas da prancha.
const SEP_CASA := 0
const SEP_BLOCO := 5
const MOLDURA := 14.0
const PLACA := 84.0
const FOLGA := 14.0
const TECLA_GAP := 8.0


## Em retrato: salão, placa, prancha e teclado, com a prancha na largura da
## tela. Deitado: prancha à esquerda, placa e teclado na coluna da direita.
func _ajustar_tabuleiro() -> void:
	var area: Vector2 = $BoardContainer.size
	if area.x <= 0.0 or area.y <= 0.0:
		return
	var wide := area.x > area.y * 1.05
	var panel := clampf(area.x * 0.31, 274, 400) if wide else minf(area.x, 760.0)
	var spare := area.y - PLACA - FOLGA * 2.0
	var key_height := clampf((spare - TECLA_GAP * 3.0) / 4.0, 66, 104)
	if not wide:
		key_height = clampf((spare - area.x - TECLA_GAP) / 2.0, 88, 116)
	var pad_height := key_height * 4.0 + TECLA_GAP * 3.0 if wide else key_height * 2.0 + TECLA_GAP
	var room_for := Vector2(area.x - panel - 24.0, area.y) if wide else Vector2(area.x, spare - pad_height)
	var border := MOLDURA + SEP_BLOCO
	var casa := clampf(floorf((minf(room_for.x, room_for.y) - border * 2.0 - SEP_BLOCO * 2) / 9.0), 32, 104)
	for linha in cells_2d:
		for cell: SudokuCell in linha:
			cell.custom_minimum_size = Vector2(casa, casa)
	var total := casa * 9 + SEP_BLOCO * 2
	var side := total + border * 2.0
	var x := 0.0
	var board := Vector2.ZERO
	var plate_top := 0.0
	var pad_top := 0.0
	if wide:
		var left := (area.x - side - 24.0 - panel) * 0.5
		board = Vector2(left, (area.y - side) * 0.5)
		x = left + side + 24.0
		plate_top = maxf(0.0, (area.y - PLACA - FOLGA - pad_height) * 0.5)
		pad_top = plate_top + PLACA + FOLGA
	else:
		x = (area.x - panel) * 0.5
		pad_top = area.y - pad_height
		# A sobra vai toda para cima, onde aparece o salão.
		board = Vector2((area.x - side) * 0.5, pad_top - FOLGA - side)
		plate_top = maxf(0.0, (board.y - PLACA) * 0.5)
	board = board.round()
	_place(main_grid, Rect2(board + Vector2.ONE * border, Vector2.ONE * total))
	paper.arrange(Rect2(board + Vector2.ONE * border, Vector2.ONE * total), casa, SEP_BLOCO, MOLDURA)

	var plate_width := minf(panel, 480.0)
	var plate_left := x + (panel - plate_width) * 0.5
	_place(plate, Rect2(plate_left, plate_top, plate_width, PLACA))
	for label: Label in [shell.level_label, status_label]:
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
		label.clip_text = true
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_constant_override("outline_size", 0)
		label.add_theme_font_size_override("font_size", 26 if plate_width >= 360.0 else 20)
	_place(status_label, Rect2(plate_left + 10, plate_top + 5, plate_width - 20, 38))
	_place(shell.level_label, Rect2(plate_left + 10, plate_top + 41, plate_width - 20, 36))

	num_pad.columns = 3 if wide else 5
	var notes_width := (panel - TECLA_GAP * 2.0) / 3.0 * 2.0 + TECLA_GAP if wide else 112.0
	var pad_width := panel if wide else panel - notes_width - TECLA_GAP
	for key in num_pad.get_children():
		key.custom_minimum_size = Vector2(80, key_height)
	btn_notes.custom_minimum_size = Vector2(88, 88 if not wide else 66)
	_place(num_pad, Rect2(x, pad_top, pad_width, pad_height))
	var notes_rect := Rect2(x + pad_width + TECLA_GAP, pad_top, notes_width, pad_height)
	if wide:
		notes_rect = Rect2(x + panel - notes_width, pad_top + pad_height - key_height, notes_width, key_height)
	_place(btn_notes.get_parent(), notes_rect)
	btn_notes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if room:
		room.room_share = 0.12 if wide else clampf((board.y + 40.0) / area.y, 0.12, 0.30)


func _place(control: Control, rect: Rect2) -> void:
	control.size = rect.size
	control.position = rect.position.round()

func _setup_numpad() -> void:
	for i in range(1, 11):
		var key := Key.new()
		key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		num_pad.add_child(key)
		if i == 10:
			key.setup(Key.Kind.ERASER)
			key.pressed.connect(_on_numpad_pressed.bind(0))
		else:
			key.setup(Key.Kind.NUMBER, i)
			key.pressed.connect(_on_numpad_pressed.bind(i))


## Quantos faltam de cada número, contando o que já está no papel.
func _refresh_keys() -> void:
	var placed := []
	placed.resize(10)
	placed.fill(0)
	for linha in cells_2d:
		for cell: SudokuCell in linha:
			placed[cell.value] += 1
	for i in 9:
		num_pad.get_child(i).refresh(9 - placed[i + 1], notes_mode)


func _show_time(seconds: int) -> void:
	set_counter("%02d:%02d" % [floori(seconds / 60.0), seconds % 60], "SCORE_TIME")


func _show_level() -> void:
	shell.set_level(difficulty_suffix().trim_prefix("  •  "))


func _start_new_game() -> void:
	btn_restart.hide()
	notes_mode = false
	btn_notes.button_pressed = false
	_on_btn_notes_toggled(false)
	_select_cell(null)
	game_over = false
	
	# Determina nível atual pelo DifficultyManager se existir
	var level = 1
	if DifficultyManager != null:
		level = DifficultyManager.get_level(game_id)
		_show_level()
		
	var data = SudokuGenerator.generate_board(level)
	var puzzle = data["puzzle"]
	solution_grid = data["solution"]
	
	for r in range(9):
		for c in range(9):
			var cell = cells_2d[r][c]
			var val = puzzle[r][c]
			cell.still()
			cell.notes.clear()
			cell.is_fixed = false
			if val != 0:
				cell.set_fixed_value(val)
			else:
				cell.set_user_value(0)
			cell.highlight(false)
	_refresh_keys()

	set_status("SUDOKU_PLAYING")
	shell.timer.reset()
	shell.timer.start()

func _on_cell_clicked(r: int, c: int) -> void:
	if game_over:
		return
	var cell: SudokuCell = cells_2d[r][c]
	_select_cell(null if cell.is_fixed else cell)
	_mark_from(cell)
	if cell.is_fixed:
		set_status("SUDOKU_FIXED")
	else:
		_refresh_status()

func _select_cell(cell: SudokuCell) -> void:
	if selected_cell != null:
		selected_cell.highlight(false, _has_conflict(selected_cell.row, selected_cell.col, selected_cell.value))
	selected_cell = cell
	_mark_from(cell)
	for key in num_pad.get_children():
		key.disabled = cell == null
	_update_clear()
	if selected_cell != null:
		selected_cell.highlight(true, _has_conflict(selected_cell.row, selected_cell.col, selected_cell.value))

## Realça a linha, a coluna, o bloco e os números iguais aos da casa tocada.
func _mark_from(origin: SudokuCell) -> void:
	marked_cell = origin
	for linha in cells_2d:
		for cell: SudokuCell in linha:
			if origin == null:
				cell.mark(false, false, 0)
				continue
			var same_box := cell.row / 3 == origin.row / 3 and cell.col / 3 == origin.col / 3
			cell.mark(cell == origin, cell.row == origin.row or cell.col == origin.col or same_box, origin.value)


func _on_btn_notes_toggled(button_pressed: bool) -> void:
	notes_mode = button_pressed
	_update_clear()
	TableStyle.style_button(btn_notes, notes_mode)
	if notes_mode:
		# Ligado é o estado do botão, não o dedo em cima: fica com a cor cheia.
		btn_notes.add_theme_stylebox_override("pressed", btn_notes.get_theme_stylebox("normal"))
	btn_notes.accessibility_name = tr("SUDOKU_NOTES_ON" if notes_mode else "SUDOKU_NOTES_OFF")
	btn_notes.queue_redraw()
	_refresh_keys()

func _on_numpad_pressed(num: int) -> void:
	if game_over or selected_cell == null or selected_cell.is_fixed:
		return
		
	if notes_mode and num != 0:
		selected_cell.toggle_note(num)
	else:
		if num == 0 and selected_cell.value == 0:
			selected_cell.notes.clear()
		var changed := selected_cell.value != num
		selected_cell.set_user_value(num)
		_mark_from(selected_cell)
		_update_clear()
		_refresh_keys()
		_check_conflicts()
		if _check_win():
			_do_win()
		elif changed and num != 0:
			_show_placement(selected_cell)


func _show_placement(cell: SudokuCell) -> void:
	cell.land()
	var finished := _finished_cells(cell)
	for other: SudokuCell in finished:
		other.ripple(0.10 + 0.035 * maxi(absi(other.row - cell.row), absi(other.col - cell.col)))
	if AudioManager == null:
		return
	if cell.conflict:
		AudioManager.play_error()
	elif finished.is_empty():
		AudioManager.play_piece_place()
	else:
		AudioManager.play_card_match()


## Casas da linha, da coluna e do bloco que esta jogada acabou de completar.
func _finished_cells(cell: SudokuCell) -> Array:
	var units := [[], [], []]
	for linha in cells_2d:
		for other: SudokuCell in linha:
			if other.row == cell.row:
				units[0].append(other)
			if other.col == cell.col:
				units[1].append(other)
			if other.row / 3 == cell.row / 3 and other.col / 3 == cell.col / 3:
				units[2].append(other)
	var finished := []
	for unit: Array in units:
		var digits := {}
		for other: SudokuCell in unit:
			if other.value:
				digits[other.value] = true
		if digits.size() == 9:
			for other: SudokuCell in unit:
				if not finished.has(other):
					finished.append(other)
	return finished


func _check_conflicts() -> void:
	for r in range(9):
		for c in range(9):
			var cell = cells_2d[r][c]
			cell.highlight(cell == selected_cell, _has_conflict(r, c, cell.value))
	_refresh_status()

func _update_clear() -> void:
	var clear_notes := notes_mode and selected_cell != null and selected_cell.value == 0
	num_pad.get_child(9).accessibility_name = tr("SUDOKU_CLEAR_NOTES").replace("\n", " ") if clear_notes else "X"

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_show_level()
		if not game_over:
			_refresh_status()

func _refresh_status() -> void:
	var cell := selected_cell
	if cell == null:
		return
	if not cell.conflict:
		set_status("SUDOKU_PLAYING")
		return
	for i in 9:
		if i != cell.col and cells_2d[cell.row][i].value == cell.value:
			set_status(tr("SUDOKU_ROW") % [cell.value, cell.row + 1])
			return
		if i != cell.row and cells_2d[i][cell.col].value == cell.value:
			set_status(tr("SUDOKU_COL") % [cell.value, cell.col + 1])
			return
	set_status(tr("SUDOKU_BOX") % [cell.value, cell.row / 3 * 3 + cell.col / 3 + 1])

func _has_conflict(row: int, col: int, val: int) -> bool:
	if val == 0:
		return false
	for i in range(9):
		if i != col and cells_2d[row][i].value == val: return true
		if i != row and cells_2d[i][col].value == val: return true
		
	var br = (row / 3) * 3
	var bc = (col / 3) * 3
	for r in range(3):
		for c in range(3):
			var rr = br + r
			var cc = bc + c
			if (rr != row or cc != col) and cells_2d[rr][cc].value == val:
				return true
	return false

func _check_win() -> bool:
	for r in range(9):
		for c in range(9):
			if cells_2d[r][c].value != solution_grid[r][c]:
				return false
	return true

func _do_win() -> void:
	var last := selected_cell
	_select_cell(null)
	for linha in cells_2d:
		for cell: SudokuCell in linha:
			var away := Vector2(cell.row - last.row, cell.col - last.col).length() if last else float(cell.row + cell.col)
			cell.ripple(0.06 * away)
	if AudioManager:
		AudioManager.play_win()
	shell.timer.stop()
	finish_game("SUDOKU_WIN", true, {"time": shell.timer.get_time()})
