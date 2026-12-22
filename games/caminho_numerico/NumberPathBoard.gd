class_name NumberPathBoard
extends Control

## Visualização e controle de entrada do tabuleiro de Caminho Numérico.
##
## Delega a validação de movimentos e o estado para `NumberPathModel` e o desenho
## para `NumberPathTable`; aqui fica só a entrada, por toque ou arrasto.

const Model := preload("res://games/caminho_numerico/NumberPathModel.gd")
const Table := preload("res://games/caminho_numerico/NumberPathTable.gd")

signal level_completed
signal path_updated(path: Array[Vector2i])
signal mistake_made(cell: Vector2i)

var model: NumberPathModel = null

var margin: float = 16.0

## A prancha 3D que mostra o modelo. Sem ela o tabuleiro continua jogável, com
## as casas medidas no próprio retângulo.
var table: Table = null:
	set(value):
		table = value
		if table and model:
			table.build(model)

var _active_touch_index: int = -1
var _is_mouse_down: bool = false
var _pointer_cell := Vector2i(-1, -1)

## Casa para onde a dica manda voltar.
var return_cell := Vector2i(-1, -1):
	set(value):
		return_cell = value
		if table and value != Vector2i(-1, -1):
			table.mark(value, Color("fff6db"))


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		_let_go()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	if model == null:
		model = Model.new()
	_connect_model_signals()


func _exit_tree() -> void:
	_active_touch_index = -1
	_is_mouse_down = false


func _let_go() -> void:
	_active_touch_index = -1
	_is_mouse_down = false
	if table:
		table.release()


func _connect_model_signals() -> void:
	if model == null:
		return
	if not model.path_changed.is_connected(_on_model_path_changed):
		model.path_changed.connect(_on_model_path_changed)
	if not model.completed.is_connected(_on_model_completed):
		model.completed.connect(_on_model_completed)
	if not model.mistake_occurred.is_connected(_on_model_mistake):
		model.mistake_occurred.connect(_on_model_mistake)


func setup_puzzle(w: int, h: int, puzzle_data_or_clues: Variant) -> void:
	if model == null:
		model = Model.new()
	_connect_model_signals()

	var data: Dictionary = {}
	if puzzle_data_or_clues is Dictionary:
		var d: Dictionary = puzzle_data_or_clues as Dictionary
		if d.has("clues") or d.has("obstacles") or d.has("bridges") or d.has("stars") or d.has("portals"):
			data = d
		else:
			data = {
				"width": w,
				"height": h,
				"clues": d,
				"solution": [],
			}
	else:
		data = {
			"width": w,
			"height": h,
			"clues": {},
			"solution": [],
		}

	model.setup_puzzle(data)
	_let_go()
	if table:
		table.build(model)


func _on_model_path_changed(new_path: Array[Vector2i]) -> void:
	return_cell = Vector2i(-1, -1)
	if table and table.model == model:
		table.sync()
	path_updated.emit(new_path)


func _on_model_completed() -> void:
	_let_go()
	if table:
		table.celebrate()
	level_completed.emit()


func _on_model_mistake(cell: Vector2i, _reason: String) -> void:
	return_cell = Vector2i(-1, -1)
	if table:
		table.refuse(cell)
	mistake_made.emit(cell)


# =============================================================================
# ENTRADA DO USUÁRIO & TOUCH / DRAG
# =============================================================================

func lock_input() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_let_go()
	_pointer_cell = Vector2i(-1, -1)


func _gui_input(event: InputEvent) -> void:
	if mouse_filter == Control.MOUSE_FILTER_IGNORE:
		return
	if model == null or model.is_completed:
		return
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		return

	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.is_pressed():
			if _active_touch_index == -1 and not _is_mouse_down:
				_active_touch_index = st.index
				_pointer_cell = _pos_to_cell(st.position)
				_handle_tap_cell(_pointer_cell)
		else:
			if st.index == _active_touch_index:
				if not st.canceled:
					_drag_pointer(st.position)
				_let_go()
		accept_event()

	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and _active_touch_index < 0:
			if mb.is_pressed():
				_is_mouse_down = true
				_pointer_cell = _pos_to_cell(mb.position)
				_handle_tap_cell(_pointer_cell)
			elif _is_mouse_down:
				if not mb.canceled:
					_drag_pointer(mb.position)
				_let_go()
			accept_event()

	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _active_touch_index:
			_drag_pointer(sd.position)
		accept_event()

	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _is_mouse_down:
			_drag_pointer(mm.position)
			accept_event()


func _drag_pointer(point: Vector2) -> void:
	var cell := _pos_to_cell(point)
	if cell != _pointer_cell:
		_pointer_cell = cell
		_handle_drag_to_cell(cell)
	if table:
		table.pull_to(get_global_transform_with_canvas() * point)


func _handle_tap_cell(cell: Vector2i) -> void:
	if cell == Vector2i(-1, -1) or not model.is_valid_cell(cell):
		return

	if model.player_path.is_empty():
		if cell == model.start_cell:
			model.extend_to(cell)
		return

	var last_cell: Vector2i = model.player_path.back()
	if cell == last_cell:
		return

	if model.player_path.has(cell):
		# Se for uma ponte já visitada que ainda pode ser cruzada na outra direção
		if model.bridges.has(cell) and model.can_extend_to(cell):
			model.extend_to(cell)
		else:
			model.truncate_to(cell)
	else:
		model.extend_to(cell)


func _handle_drag_to_cell(cell: Vector2i) -> void:
	if cell == Vector2i(-1, -1) or not model.is_valid_cell(cell):
		return

	if model.player_path.is_empty():
		if cell == model.start_cell:
			model.extend_to(cell)
		return

	var last_cell: Vector2i = model.player_path.back()
	if cell == last_cell:
		return

	if model.player_path.has(cell):
		# Se for uma ponte e o movimento ortogonal for uma nova travessia válida
		if model.bridges.has(cell) and model.can_extend_to(cell):
			model.extend_to(cell)
		else:
			model.truncate_to(cell)
	elif model.is_adjacent(cell, last_cell) or model.portals.get(last_cell) == cell:
		model.extend_to(cell)
	elif cell.x == last_cell.x or cell.y == last_cell.y:
		# Em baixa taxa de quadros, dois eventos podem estar várias casas separados.
		# Valida cada casa e interrompe ao encontrar um obstáculo ou teleporte.
		var step := (cell - last_cell).sign()
		while last_cell != cell and not model.is_completed:
			last_cell += step
			if not model.extend_to(last_cell) or model.player_path.back() != last_cell:
				break


# =============================================================================
# COORDENADAS E GEOMETRIA
# =============================================================================

func _pos_to_cell(pos: Vector2) -> Vector2i:
	if model == null or model.grid_w <= 0 or model.grid_h <= 0:
		return Vector2i(-1, -1)
	if table:
		return table.cell_at(get_global_transform_with_canvas() * pos)

	var w_avail: float = size.x - margin * 2.0
	var h_avail: float = size.y - margin * 2.0
	if w_avail <= 0.0 or h_avail <= 0.0:
		return Vector2i(-1, -1)

	var min_dim: float = minf(w_avail / float(model.grid_w), h_avail / float(model.grid_h))
	if min_dim <= 0.0:
		return Vector2i(-1, -1)

	var board_w: float = min_dim * float(model.grid_w)
	var board_h: float = min_dim * float(model.grid_h)
	var offset_x: float = (size.x - board_w) / 2.0
	var offset_y: float = (size.y - board_h) / 2.0

	if pos.x < offset_x or pos.x >= offset_x + board_w or pos.y < offset_y or pos.y >= offset_y + board_h:
		return Vector2i(-1, -1)

	var x: int = int((pos.x - offset_x) / min_dim)
	var y: int = int((pos.y - offset_y) / min_dim)
	if x < 0 or x >= model.grid_w or y < 0 or y >= model.grid_h:
		return Vector2i(-1, -1)

	return Vector2i(x, y)


func _cell_to_center(cell: Vector2i, offset_x: float, offset_y: float, c_size: float) -> Vector2:
	return Vector2(offset_x + float(cell.x) * c_size + c_size * 0.5, offset_y + float(cell.y) * c_size + c_size * 0.5)


func _get_cell_center_pos(cell: Vector2i) -> Vector2:
	if model == null or model.grid_w <= 0 or model.grid_h <= 0:
		return Vector2.ZERO
	if table and is_inside_tree() and get_viewport().get_camera_3d():
		return get_global_transform_with_canvas().affine_inverse() \
			* get_viewport().get_camera_3d().unproject_position(table.cell_center(cell))
	var w_avail: float = size.x - margin * 2.0
	var h_avail: float = size.y - margin * 2.0
	var c_size: float = minf(w_avail / float(model.grid_w), h_avail / float(model.grid_h))
	var board_w: float = c_size * float(model.grid_w)
	var board_h: float = c_size * float(model.grid_h)
	var offset_x: float = (size.x - board_w) / 2.0
	var offset_y: float = (size.y - board_h) / 2.0
	return _cell_to_center(cell, offset_x, offset_y, c_size)
