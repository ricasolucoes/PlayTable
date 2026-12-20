class_name SudokuGame
extends BaseGame

const CELL_SCENE := preload("res://games/sudoku/SudokuCell.tscn")

@onready var main_grid = $BoardContainer/MainGrid
@onready var num_pad = $NumberPad
@onready var btn_notes = $Actions/BtnNotes
@onready var shell: GameShell = $GameShell

var cells_2d := [] # 9x9 Array of SudokuCell
var solution_grid := []
var notes_mode := false
var selected_cell: SudokuCell = null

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
	btn_notes.add_theme_font_size_override("font_size", 21)
	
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

## Casa quadrada do tamanho que a faixa de conteudo permite. Sem isto cada
## botao media o proprio texto: casa preenchida saia mais alta que casa vazia,
## e cada bloco 3x3 crescia a linha pela casa mais alta dele -- a grade
## entortava.
const SEP_CASA := 2
const SEP_BLOCO := 6

func _ajustar_tabuleiro() -> void:
	var area: Vector2 = $BoardContainer.size
	if area.x <= 0.0 or area.y <= 0.0:
		return
	var wide := area.x >= 890 and area.x > area.y
	var panel := clampf(area.x * 0.31, 274, 380)
	var board_width := area.x - panel - 16 if wide else area.x
	var key_height := clampf(floorf((area.y - 192) / 5), 66, 88) if wide else (74.0 if area.y < 900 else 88.0)
	var notes_height := 68.0 if area.y < 900 else 88.0
	num_pad.columns = 2 if wide else 5
	for key in num_pad.get_children():
		key.custom_minimum_size = Vector2(80, key_height)
		key.add_theme_font_size_override("font_size", 17 if key.get_index() == 9 else 29)
	btn_notes.custom_minimum_size = Vector2(150, notes_height)
	var pad_height := (key_height + 8) * (5 if wide else 2) - 8
	var header := 88.0 if wide else 48.0
	var board_height := area.y if wide else area.y - header - notes_height - pad_height - 24
	var casa := clampf(floorf((minf(board_width, board_height) - 24) / 9), 32, 96)
	for linha in cells_2d:
		for cell: SudokuCell in linha:
			cell.custom_minimum_size = Vector2(casa, casa)
			cell.clip_text = true
			cell.add_theme_font_size_override("font_size", int(casa * 0.59))
	var total := casa * 9 + SEP_BLOCO * 2 + SEP_CASA * 6
	var left := (board_width - total) / 2
	if wide:
		left = maxf(0, board_width - total - 16) / 2
	var top := (board_height - total) / 2 + (0.0 if wide else header)
	_place(main_grid, Rect2(left, top, total, total))
	var x := left + total + 32 if wide else 0.0
	var width := panel if wide else area.x
	var y := maxf(0, (area.y - header - notes_height - pad_height - 8) / 2) if wide else 0.0
	for label in [shell.level_label, status_label]:
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
		label.clip_text = true
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 18 if wide else 20)
	_place(shell.level_label, Rect2(x, y, width if wide else width * 0.4, 40))
	_place(status_label, Rect2(x if wide else width * 0.4, y + 40 if wide else y, width if wide else width * 0.6, 40))
	y = y + header if wide else area.y - pad_height - notes_height - 8
	_place(btn_notes.get_parent(), Rect2(x, y, width, notes_height))
	_place(num_pad, Rect2(x, y + notes_height + 8, width, pad_height))

func _place(control: Control, rect: Rect2) -> void:
	control.size = rect.size
	control.position = rect.position.round()

func _setup_numpad() -> void:
	for i in range(1, 10):
		var btn = Button.new()
		btn.text = str(i)
		btn.custom_minimum_size = Vector2(88, 88)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 32)
		btn.pressed.connect(_on_numpad_pressed.bind(i))
		num_pad.add_child(btn)
		
	var btn_clear = Button.new()
	btn_clear.text = "X"
	btn_clear.custom_minimum_size = Vector2(88, 88)
	btn_clear.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_clear.add_theme_font_size_override("font_size", 32)
	btn_clear.add_theme_color_override("font_color", Color(0.9, 0.3, 0.3))
	btn_clear.pressed.connect(_on_numpad_pressed.bind(0))
	num_pad.add_child(btn_clear)

func _start_new_game() -> void:
	btn_restart.hide()
	notes_mode = false
	btn_notes.button_pressed = false
	btn_notes.text = "SUDOKU_NOTES_OFF"
	_select_cell(null)
	game_over = false
	
	# Determina nível atual pelo DifficultyManager se existir
	var level = 1
	if DifficultyManager != null:
		level = DifficultyManager.get_level(game_id)
		shell.set_level(difficulty_suffix())
		
	var data = SudokuGenerator.generate_board(level)
	var puzzle = data["puzzle"]
	solution_grid = data["solution"]
	
	for r in range(9):
		for c in range(9):
			var cell = cells_2d[r][c]
			var val = puzzle[r][c]
			cell.notes.clear()
			cell.is_fixed = false
			if val != 0:
				cell.set_fixed_value(val)
			else:
				cell.set_user_value(0)
			cell.highlight(false)

	set_status("SUDOKU_PLAYING")
	shell.timer.reset()
	shell.timer.start()

func _on_cell_clicked(r: int, c: int) -> void:
	if game_over:
		return
	var cell: SudokuCell = cells_2d[r][c]
	_select_cell(null if cell.is_fixed else cell)
	if cell.is_fixed:
		set_status("SUDOKU_FIXED")
	else:
		_refresh_status()

func _select_cell(cell: SudokuCell) -> void:
	if selected_cell != null:
		selected_cell.highlight(false, _has_conflict(selected_cell.row, selected_cell.col, selected_cell.value))
	selected_cell = cell
	for key in num_pad.get_children():
		key.disabled = cell == null
	_update_clear()
	if selected_cell != null:
		selected_cell.highlight(true, _has_conflict(selected_cell.row, selected_cell.col, selected_cell.value))

func _on_btn_notes_toggled(button_pressed: bool) -> void:
	notes_mode = button_pressed
	_update_clear()
	if notes_mode:
		btn_notes.text = "SUDOKU_NOTES_ON"
	else:
		btn_notes.text = "SUDOKU_NOTES_OFF"

func _on_numpad_pressed(num: int) -> void:
	if game_over or selected_cell == null or selected_cell.is_fixed:
		return
		
	if notes_mode and num != 0:
		selected_cell.toggle_note(num)
	else:
		if num == 0 and selected_cell.value == 0:
			selected_cell.notes.clear()
		selected_cell.set_user_value(num)
		_update_clear()
		_check_conflicts()
		if _check_win():
			_do_win()

func _check_conflicts() -> void:
	for r in range(9):
		for c in range(9):
			var cell = cells_2d[r][c]
			cell.highlight(cell == selected_cell, _has_conflict(r, c, cell.value))
	_refresh_status()

func _update_clear() -> void:
	var clear_notes := notes_mode and selected_cell != null and selected_cell.value == 0
	num_pad.get_child(9).text = "SUDOKU_CLEAR_NOTES" if clear_notes else "X"

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		shell.set_level(difficulty_suffix())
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
	_select_cell(null)
	shell.timer.stop()
	finish_game("SUDOKU_WIN", true, {"time": shell.timer.get_time()})
