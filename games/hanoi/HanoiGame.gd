class_name HanoiGame
extends BaseGame

## HanoiGame: Torres de Hanói 3D imersivo com física visual suave,
## seleção de 3 a 8 discos, solver automático demonstrativo, histórico de desfazer,
## sistema de 3 estrelas e integração total com o ecossistema PlayTable.

const Rules = preload("res://games/hanoi/HanoiRules.gd")

const HanoiSet := preload("res://games/hanoi/HanoiSet.gd")
const HanoiPicker := preload("res://games/hanoi/HanoiPicker.gd")

## Quase de frente: o que se lê aqui é a ordem dos discos empilhados.
const CAMERA_TILT := 24.0
const MOVE_TIME := 0.46

## Quantos discos a torre tem. Sai do degrau da escada do DifficultyManager, e
## nao de um campo proprio: antes o jogo voltava sempre para 3 discos -- o mais
## facil -- ao reabrir a cena, enquanto a escada subia em paralelo mexendo so
## no XP. Torre de Hanoi nao tem adversario; o numero de discos e a unica
## alavanca de dificuldade que ela tem, entao e ela que a escada move.
var disk_count: int = 3
var pegs: Array[Array] = []
var disk_nodes: Dictionary = {}

## Os tres aneis de estacao: o mesmo anel do Board3D e do Mancala, num
## MultiMesh so. Eram tres toros proprios com `get_state_overlay()`, que
## cacheia por cor -- cada tom novo criava um material.
var halos: CellHalo3D = null

var selected_peg: int = -1
var selected_disk_node: Node3D = null
var is_animating: bool = false
var move_history: Array[Dictionary] = []

var move_count: int = 0

var is_auto_solving: bool = false
var _used_auto_solver: bool = false
var auto_solution_steps: Array[Dictionary] = []
var auto_step_index: int = 0

@onready var shell: GameShell = $GameShell

## Toque e arrasto sobre os três pinos, projetados da própria mesa 3D. Antes só
## havia os três botões: dois toques eram o único jeito de mover um disco, e
## pegar a peça com o dedo é o gesto que a pessoa tenta primeiro.
var picker: HanoiPicker = null

## Disco que está sendo arrastado, e de onde ele saiu.
var _drag_node: Node3D = null
var _drag_peg: int = -1

@onready var board_root: Node3D = $BoardRoot
@onready var pegs_root: Node3D = $PegsRoot
@onready var disks_root: Node3D = $DisksRoot
@onready var halos_root: Node3D = $HalosRoot

var _manual_pegs: Array[Array]
var _resume_clock := false
var _motion: Tween
var _advance: Tween

@onready var btn_undo: Button = $UI/Actions/BtnUndo
@onready var btn_hint: Button = $UI/Actions/BtnHint
@onready var btn_auto_solve: Button = $UI/Actions/BtnAutoSolve
@onready var btn_size: Button = $UI/Actions/BtnSize
@onready var size_panel: PanelContainer = $UI/SizePanel
@onready var diff_buttons_container: HBoxContainer = $UI/SizePanel/Buttons
@onready var peg_buttons: Control = $UI/TouchPegs

var _craft := HanoiSet.new()
var _wide := false
var _ghosts: Array[MeshInstance3D] = []

func _ready() -> void:
	env_3d = $TabletopEnvironment3D
	status_label = shell.status_label
	# O reiniciar desta cena e o da barra de acoes, sempre a vista.
	btn_restart = $UI/Actions/BtnRestart
	shell.restart_requested.connect(_stop_demo_or_restart)
	menu_scene_path = BaseGame.MENU_TABULEIRO
	
	_setup_difficulty_buttons()
	_setup_3d_tabletop()
	_start_new_game()
	
	shell.timer.time_changed.connect(func(_sec: int): _update_time_display())


# ---------------------------------------------------------------------------
# Configuração 3D do Tabuleiro, Pinos e Discos
# ---------------------------------------------------------------------------

func measure_hud_bands() -> Vector2:
	var vp := get_viewport_rect().size
	var actions: HBoxContainer = $UI/Actions
	var width := minf(vp.x - 24.0, 900.0)
	actions.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	actions.size = Vector2(width, 96)
	actions.position = Vector2((vp.x - width) * 0.5, vp.y - 108)
	size_panel.size = size_panel.get_combined_minimum_size()
	size_panel.position = Vector2((vp.x - size_panel.size.x) * 0.5, actions.position.y - size_panel.size.y - 12)
	var bands := super()
	return Vector2(bands.x, vp.y - actions.position.y + HUD_GAP)


## A câmera comum enquadra uma área deitada, e a torre é alta. A distância sai
## daqui: a menor em que a base e o disco erguido cabem na faixa livre.
func _apply_fit() -> void:
	var vp := get_viewport_rect().size
	if env_3d == null or vp.y <= 0.0:
		return
	if _wide != (vp.x > vp.y):
		_build_board()
		_build_3d_disks()
	var bands := measure_hud_bands()
	var camera := env_3d.camera
	var half_v := tan(deg_to_rad(camera.fov) * 0.5)
	var half_h := half_v * vp.x / vp.y
	var free := maxf(vp.y - bands.x - bands.y, vp.y * 0.35) / vp.y
	var tilt := deg_to_rad(CAMERA_TILT)
	var area := _craft.size()
	var top := _craft.lift_y() + _craft.disk_height(disk_count) + 0.1
	var corners := [Vector2(0.0, area.y * 0.5), Vector2(0.0, -area.y * 0.5),
		Vector2(top, _craft.disk_radius * 0.5), Vector2(top, -_craft.disk_radius * 0.5)]
	var focus := top * 0.5
	var distance := 5.0
	while distance < 60.0:
		var low := INF
		var high := -INF
		var near := INF
		for corner: Vector2 in corners:
			var y := corner.x - focus
			var depth := distance - y * sin(tilt) - corner.y * cos(tilt)
			var up := (y * cos(tilt) - corner.y * sin(tilt)) / depth
			low = minf(low, up)
			high = maxf(high, up)
			near = minf(near, depth)
		if near > 0.5 and area.x * 0.5 / near <= half_h * 0.98 and high - low <= 2.0 * half_v * free * 0.98:
			focus += (high + low) * 0.5 * distance / cos(tilt)
			break
		distance += 0.05
	var reach := 0.5 * camera.margin * cos(tilt)
	_fit_size = Vector2(2.0 * (distance - reach) * half_h / camera.margin, 1.0)
	_fit_center = Vector3(0, focus, 0)
	_fit_max_tilt = CAMERA_TILT
	super()
	_place_peg_buttons.call_deferred()


## Botões sem desenho sobre os pinos: o dedo passa direto para a mesa, e o
## teclado e o leitor de tela continuam alcançando cada pino.
func _place_peg_buttons() -> void:
	var camera := env_3d.camera
	for i in 3:
		var button := peg_buttons.get_child(i) as Button
		var x := _get_peg_base_pos(i).x
		var half := _craft.disk_radius
		var top_left := camera.unproject_position(Vector3(x - half, _craft.lift_y(), 0))
		var bottom_right := camera.unproject_position(Vector3(x + half, 0.0, half))
		button.position = top_left
		button.size = bottom_right - top_left


func _setup_3d_tabletop() -> void:
	var tema := GameTheme3D.parlour_walnut()
	tema.room_wood = &""
	tema.room_felt = TableRoom.FELT_GREEN
	tema.camera_tilt = CAMERA_TILT
	tema.camera_max_tilt = CAMERA_TILT
	env_3d.apply_theme(tema)

	picker = HanoiPicker.new()
	_build_board()
	add_child(picker)
	picker.attach(env_3d)
	picker.target_tapped.connect(func(id: Variant) -> void: _on_peg_pressed(int(id)))
	picker.drag_started.connect(_on_disco_pego)
	picker.drag_moved.connect(_on_disco_movido)
	picker.drag_ended.connect(_on_disco_solto)
	fit_table(Vector2(6.8, 1.0))
	room.room_share = 0.30


func _build_board() -> void:
	var vp := get_viewport_rect().size
	_wide = vp.x > vp.y
	_craft.measure(_wide)
	for root in [board_root, pegs_root, halos_root]:
		for child in root.get_children():
			child.queue_free()
	_craft.build_base(board_root)
	_ghosts.clear()
	for i in 3:
		_craft.build_peg(pegs_root, _get_peg_base_pos(i).x)
		var ghost := _craft.build_ghost()
		halos_root.add_child(ghost)
		_ghosts.append(ghost)

	# Anel de estacao em volta do prato de cada pino (dica e selecao).
	halos = CellHalo3D.new()
	halos_root.add_child(halos)
	halos.setup(3, _craft.disk_radius + 0.13)
	var alvos: Array = []
	for i in range(3):
		alvos.append(_get_peg_base_pos(i) + Vector3.UP * (HanoiSet.BASE_Y + 0.01 - CellHalo3D.ALTURA))
	halos.set_targets(alvos)
	_refazer_alvos_de_toque()


func _setup_difficulty_buttons() -> void:
	for child in diff_buttons_container.get_children():
		child.queue_free()
		
	for d in range(Rules.MIN_DISKS, Rules.MAX_DISKS + 1):
		var btn := Button.new()
		btn.text = str(d)
		btn.tooltip_text = tr("HANOI_DISC_COUNT") % d
		btn.custom_minimum_size = Vector2(88, 88)
		btn.pressed.connect(_on_difficulty_selected.bind(d))
		diff_buttons_container.add_child(btn)
	size_panel.add_theme_stylebox_override("panel", _panel_style())
	for button: Button in [btn_undo, btn_hint, btn_auto_solve, btn_size, btn_restart]:
		TableStyle.style_button(button)
		button.add_theme_font_size_override("font_size", 26)
	TableGlyph.apply(btn_undo, TableGlyph.Kind.UNDO, tr("BTN_UNDO"))
	TableGlyph.apply(btn_hint, TableGlyph.Kind.HINT, tr("BTN_HINT_ICON"))
	TableGlyph.apply(btn_restart as Button, TableGlyph.Kind.RESTART, tr("BTN_RESET"))
	btn_size.pressed.connect(_toggle_size_panel)
	for i in 3:
		var peg := peg_buttons.get_child(i) as Button
		peg.pressed.connect(_on_peg_pressed.bind(i))
		var frame := StyleBoxFlat.new()
		frame.draw_center = false
		frame.set_border_width_all(4)
		frame.set_corner_radius_all(16)
		frame.border_color = TableStyle.GOLD
		peg.add_theme_stylebox_override("focus", frame)
		for state in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
			peg.add_theme_stylebox_override(state, StyleBoxEmpty.new())


func _toggle_size_panel() -> void:
	play_click()
	size_panel.visible = not size_panel.visible


func _panel_style() -> StyleBoxFlat:
	var style := TableStyle.plate()
	style.set_content_margin_all(12)
	return style


## Quantos discos cada degrau da escada vale: um disco a mais por degrau, da
## torre de 3 (degrau 1) a de 8 (degrau 6 em diante).
##
## Era uma reta esticada pelos dez degraus, e metade das vitorias nao mudava
## nada: subir do degrau 3 para o 4 dava a mesma torre de 4 discos, e o cartao
## de fim de partida prometia "proximo nivel" para a pessoa encontrar o mesmo
## jogo. Cada vitoria agora dobra a torre; do degrau 6 ao 10 so o XP cresce.
static func discos_do_degrau(level: int) -> int:
	var lvl := clampi(level, DifficultyManager.MIN_LEVEL, DifficultyManager.MAX_LEVEL)
	return clampi(Rules.MIN_DISKS + (lvl - DifficultyManager.MIN_LEVEL), Rules.MIN_DISKS, Rules.MAX_DISKS)


## O degrau mais baixo que vale este numero de discos. E o inverso de
## `discos_do_degrau()`, para o botao poder empurrar a escada.
static func degrau_dos_discos(discos: int) -> int:
	for nivel in range(DifficultyManager.MIN_LEVEL, DifficultyManager.MAX_LEVEL + 1):
		if discos_do_degrau(nivel) >= discos:
			return nivel
	return DifficultyManager.MAX_LEVEL


## O botao de discos empurra a escada, e a escada e quem grava. Antes o numero
## escolhido morria ao fechar a cena.
func _on_difficulty_selected(new_disk_count: int) -> void:
	size_panel.hide()
	if new_disk_count == disk_count or is_animating or is_auto_solving:
		return
	if not game_over and not move_history.is_empty() and not _used_auto_solver:
		_confirm_restart(_change_disks.bind(new_disk_count))
		return
	_change_disks(new_disk_count)


func _change_disks(new_disk_count: int) -> void:
	_cancel_auto_solver()
	DifficultyManager.set_level(game_id, degrau_dos_discos(new_disk_count))
	restart_game()


# ---------------------------------------------------------------------------
# Ciclo da Partida
# ---------------------------------------------------------------------------

func _stop_demo_or_restart() -> void:
	if is_auto_solving:
		_cancel_auto_solver()
		return
	_on_btn_restart_pressed()


func _start_new_game() -> void:
	_cancel_auto_solver()
	if _motion: _motion.kill()
	_drag_node = null
	_drag_peg = -1
	picker.cancel_drag()
	game_over = false
	is_animating = false
	is_auto_solving = false
	_used_auto_solver = false
	selected_peg = -1
	selected_disk_node = null
	size_panel.hide()
	move_history.clear()
	move_count = 0
	shell.timer.reset()
	_hide_all_halos()
	
	disk_count = discos_do_degrau(DifficultyManager.get_level(game_id))
	pegs = Rules.create_initial_pegs(disk_count)
	_build_3d_disks()
	_apply_fit()
	_update_ui_stats()
	_highlight_active_difficulty_button()
	
	set_status(tr("HANOI_START"))
	
	var bus := _get_event_bus()
	if bus:
		bus.emit_game_started("hanoi")
		if bus.has_signal("match_started"):
			bus.match_started.emit("hanoi", "%d_disks" % disk_count)

func _build_3d_disks() -> void:
	for c in disks_root.get_children(): c.queue_free()
	disk_nodes.clear()
	
	for d in range(1, disk_count + 1):
		var disk_node := _craft.build_disk(d, disk_count)
		disks_root.add_child(disk_node)
		disk_nodes[d] = disk_node
		
	_sync_disks_position_instant()


func _get_peg_base_pos(peg_idx: int) -> Vector3:
	var x_offset: float = (float(peg_idx) - 1.0) * _craft.spacing
	return Vector3(x_offset, 0.0, 0.0)


func _get_disk_stack_pos(peg_idx: int, stack_index: int) -> Vector3:
	var base := _get_peg_base_pos(peg_idx)
	var y: float = HanoiSet.BASE_Y + 0.01 + float(stack_index) * _craft.disk_height(disk_count)
	return Vector3(base.x, y, base.z)


func _sync_disks_position_instant() -> void:
	for peg_idx in range(3):
		var peg_array: Array = pegs[peg_idx]
		for stack_idx in range(peg_array.size()):
			var disk_val: int = peg_array[stack_idx]
			var node: Node3D = disk_nodes.get(disk_val)
			if node:
				node.position = _get_disk_stack_pos(peg_idx, stack_idx)
				node.rotation_degrees = Vector3.ZERO


# ---------------------------------------------------------------------------
# Interação e Movimentação 3D
# ---------------------------------------------------------------------------

func _on_peg_pressed(peg_idx: int) -> void:
	if game_over or is_animating or is_auto_solving:
		return
	size_panel.hide()
	if not shell.timer.active:
		shell.timer.start()
		
	_hide_all_halos()
	
	# Se nenhum pino estiver selecionado -> Seleciona o pino de origem
	if selected_peg == -1:
		if pegs[peg_idx].is_empty():
			set_status(tr("HANOI_PEG_EMPTY") % _get_peg_name(peg_idx))
			_play_error_buzz()
			return
			
		selected_peg = peg_idx
		var top_disk_size: int = Rules.get_top_disk(pegs[peg_idx])
		selected_disk_node = disk_nodes.get(top_disk_size)
		_animate_disk_lift(selected_disk_node, peg_idx)
		_show_destinations(peg_idx)
		set_status(tr("HANOI_DISK_LIFTED") % top_disk_size)
		return
		
	# Se o mesmo pino for tocado novamente -> Pousa o disco de volta
	if selected_peg == peg_idx:
		var current_peg: int = selected_peg
		selected_peg = -1
		var node: Node3D = selected_disk_node
		selected_disk_node = null
		_animate_disk_lower(node, current_peg, pegs[current_peg].size() - 1)
		set_status(tr("HANOI_DISK_KEPT") % _get_peg_name(current_peg))
		return
		
	# Pino de destino selecionado -> Valida e move
	var from_peg: int = selected_peg
	var to_peg: int = peg_idx
	
	if Rules.can_move_disk(pegs, from_peg, to_peg):
		selected_peg = -1
		var moving_node: Node3D = selected_disk_node
		selected_disk_node = null
		_execute_move_with_animation(from_peg, to_peg, moving_node)
	else:
		var moving_disk: int = Rules.get_top_disk(pegs[from_peg])
		var target_disk: int = Rules.get_top_disk(pegs[to_peg])
		set_status(tr("HANOI_INVALID") % [moving_disk, target_disk])
		_play_error_buzz()
		_animate_invalid_move(selected_disk_node, from_peg, to_peg)


func _begin_motion() -> Tween:
	if _motion: _motion.kill()
	_motion = create_tween()
	return _motion


func _animate_disk_lift(disk_node: Node3D, _peg_idx: int) -> void:
	_sync_disks_position_instant()
	if not disk_node: return
	_play_place_sound()
	if AppSettings.reduced_motion():
		disk_node.position.y = _craft.lift_y()
		return
	_begin_motion().tween_property(disk_node, "position:y", _craft.lift_y(), 0.22)\
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _animate_disk_lower(disk_node: Node3D, peg_idx: int, stack_idx: int) -> void:
	if not disk_node: return
	_fly(disk_node, _get_disk_stack_pos(peg_idx, stack_idx), 0.34, _play_place_sound)


## O caminho inteiro de um disco: sobe pelo pino, cruza em arco e desce
## encaixado no outro. Cada trecho só existe se ainda faltar percorrê-lo.
func _fly(node: Node3D, target: Vector3, duration: float, done: Callable) -> void:
	if AppSettings.reduced_motion():
		if _motion: _motion.kill()
		node.position = target
		done.call()
		return
	var tween := _begin_motion()
	var from := node.position
	if absf(from.x - target.x) > 0.02 or absf(from.z) > 0.02:
		var lift := _craft.lift_y()
		if from.y < lift - 0.05:
			from.y = lift
			tween.tween_property(node, "position", from, duration * 0.28)\
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		var over := Vector3(target.x, lift, 0)
		var peak := (from + over) * 0.5 + Vector3.UP * 0.5
		tween.tween_method(func(t: float) -> void:
			node.position = from.lerp(peak, t).lerp(peak.lerp(over, t), t), 0.0, 1.0, duration * 0.42)\
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(node, "position", target, duration * 0.30)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(done)


func _execute_move_with_animation(from_peg: int, to_peg: int, disk_node: Node3D,
		is_undo: bool = false, custom_duration: float = MOVE_TIME) -> void:
	is_animating = true
	var res: Dictionary = Rules.execute_move(pegs, from_peg, to_peg)
	
	if not is_undo and not is_auto_solving:
		move_history.append(res)
		move_count += 1
	_update_ui_stats()
	_fly(disk_node, _get_disk_stack_pos(to_peg, pegs[to_peg].size() - 1), custom_duration, _move_finished)


func _move_finished() -> void:
	_play_place_sound()
	is_animating = false
	if is_auto_solving:
		_advance = create_tween()
		_advance.tween_interval(0.45 if AppSettings.reduced_motion() else 0.12)
		_advance.tween_callback(_run_next_auto_step)
		return
	set_status(tr("HANOI_START"))
	_check_game_over()


func _animate_invalid_move(disk_node: Node3D, from_peg: int, to_peg: int) -> void:
	if not disk_node: return
	is_animating = true
	
	if AppSettings.reduced_motion():
		_sync_disks_position_instant()
		selected_peg = -1
		selected_disk_node = null
		is_animating = false
		return
	var return_pos := _get_disk_stack_pos(from_peg, pegs[from_peg].size() - 1)
	var home := Vector3(return_pos.x, _craft.lift_y(), 0)
	var reach := lerpf(home.x, _get_peg_base_pos(to_peg).x, 0.45)
	_show_peg_halo(to_peg, Tokens3D.COLOR_INVALID)
	var tw := _begin_motion()
	tw.tween_property(disk_node, "position", Vector3(reach, home.y, 0), 0.13).set_ease(Tween.EASE_OUT)
	for shake in [0.12, -0.12, 0.0]:
		tw.tween_property(disk_node, "position:x", reach + shake, 0.05)
	tw.tween_property(disk_node, "position", home, 0.12)
	tw.tween_property(disk_node, "position", return_pos, 0.14)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		selected_peg = -1
		selected_disk_node = null
		is_animating = false
		_hide_all_halos()
		_play_place_sound()
	)


# ---------------------------------------------------------------------------
# Recursos Auxiliares: Desfazer, Dica e Solver
# ---------------------------------------------------------------------------

func _on_btn_undo_pressed() -> void:
	if is_animating or is_auto_solving or game_over or move_history.is_empty():
		return
	play_click()
	_hide_all_halos()
	if selected_peg != -1 and selected_disk_node:
		var curr_peg: int = selected_peg
		selected_peg = -1
		var node: Node3D = selected_disk_node
		selected_disk_node = null
		_animate_disk_lower(node, curr_peg, pegs[curr_peg].size() - 1)
		return
		
	var last_move: Dictionary = move_history.pop_back()
	var from_peg: int = last_move["from"]
	var to_peg: int = last_move["to"]
	var disk_val: int = last_move["disk"]
	
	var disk_node: Node3D = disk_nodes.get(disk_val)
	if disk_node:
		Rules.undo_move(pegs, last_move)
		move_count = maxi(0, move_count - 1)
		_update_ui_stats()
		
		var target_stack_idx: int = pegs[from_peg].size() - 1
		var target_pos := _get_disk_stack_pos(from_peg, target_stack_idx)
		
		is_animating = true
		_fly(disk_node, target_pos, MOVE_TIME, func() -> void:
			_play_place_sound()
			is_animating = false)
		set_status(tr("HANOI_UNDONE"))


func _on_btn_hint_pressed() -> void:
	if is_animating or is_auto_solving or game_over:
		return
	play_click()
	
	var hint: Dictionary = Rules.get_next_hint(pegs, disk_count, Rules.PEG_DESTINO)
	if hint.is_empty():
		set_status(tr("HANOI_NO_HINT"))
		return
		
	var f: int = hint["from"]
	var t: int = hint["to"]
	var disk_val: int = Rules.get_top_disk(pegs[f])
	
	_hide_all_halos()
	_show_peg_halo(f, Tokens3D.COLOR_SELECTED)
	_show_peg_halo(t, Tokens3D.COLOR_VALID)
	_show_ghost(t, disk_val)
	set_status(tr("HANOI_HINT") % [disk_val, _get_peg_name(f), _get_peg_name(t)])


func _on_btn_auto_solve_pressed() -> void:
	if is_auto_solving:
		_cancel_auto_solver()
		return
	if is_animating or game_over or _drag_node:
		return
	play_click()
	_start_demo()


func _start_demo() -> void:
	if _motion: _motion.kill()
	_resume_clock = shell.timer.active
	shell.timer.stop()
	_manual_pegs = pegs
	pegs = Rules.clone_pegs(pegs)
	selected_peg = -1
	selected_disk_node = null
	_hide_all_halos()
	_sync_disks_position_instant()
	is_auto_solving = true
	_used_auto_solver = true
	size_panel.hide()
	btn_auto_solve.text = tr("HANOI_BTN_STOP").trim_prefix("⏹ ")
	auto_solution_steps.clear()
	_plan_demo(disk_count, Rules.PEG_DESTINO)
	auto_step_index = 0
	set_status(tr("HANOI_AUTO_RUNNING") % auto_solution_steps.size())
	_run_next_auto_step()


func _run_next_auto_step() -> void:
	if not is_auto_solving or game_over:
		return
	if auto_step_index >= auto_solution_steps.size():
		_cancel_auto_solver()
		return
		
	var step: Dictionary = auto_solution_steps[auto_step_index]
	auto_step_index += 1
	var f: int = step["from"]
	var t: int = step["to"]
	
	var disk_val: int = Rules.get_top_disk(pegs[f])
	var disk_node: Node3D = disk_nodes.get(disk_val)
	
	_execute_move_with_animation(f, t, disk_node, false, 0.40)


# O maior disco só precisa se mover se ainda estiver fora do destino.
func _plan_demo(disk: int, target: int) -> void:
	if disk == 0: return
	for source in range(3):
		if not pegs[source].has(disk): continue
		if source == target:
			_plan_demo(disk - 1, target)
		else:
			var spare := 3 - source - target
			_plan_demo(disk - 1, spare)
			auto_solution_steps.append({"from": source, "to": target})
			if disk > 1:
				auto_solution_steps.append_array(Rules.generate_optimal_solution(disk - 1, spare, target, source))
		return


func _cancel_auto_solver() -> void:
	if not is_auto_solving: return
	if _advance: _advance.kill()
	if _motion: _motion.kill()
	is_animating = false
	is_auto_solving = false
	_used_auto_solver = false
	if _manual_pegs.is_empty(): return
	pegs = _manual_pegs
	_manual_pegs = []
	_sync_disks_position_instant()
	_update_ui_stats()
	if _resume_clock: shell.timer.start()
	btn_auto_solve.text = tr("HANOI_BTN_AUTO")
	set_status(tr("HANOI_START"))


func _check_game_over() -> void:
	if Rules.is_won(pegs, disk_count, Rules.PEG_DESTINO):
		_handle_game_won()


func _handle_game_won() -> void:
	game_over = true
	shell.timer.stop()
	_hide_all_halos()

	# A demonstracao automatica resolve a torre, mas nao e vitoria de ninguem:
	# contava XP, subia a escada e disparava o cartao de "proximo nivel".
	if _used_auto_solver or is_auto_solving:
		_cancel_auto_solver()
		set_status(tr("HANOI_AUTO_DONE"))
		return
	
	var optimal: int = Rules.get_optimal_moves(disk_count)
	var stars: int = Rules.calculate_stars(move_count, disk_count)
	var is_perfect: bool = (move_count == optimal)
	
	var base_xp: int = disk_count * 100
	var stars_bonus: int = stars * 50
	var perfect_bonus: int = 200 if is_perfect else 0
	var total_xp: int = base_xp + stars_bonus + perfect_bonus
	
	# A Torre publica fatos, nao conquistas: quem decide o que vira conquista e
	# o catalogo em core/configs/achievements.json. Antes daqui saiam tres ids
	# ("ACH_HANOI_3_PERFECT" e companhia) que nao existiam em catalogo nenhum.
	var fatos: Array[String] = []
	if is_perfect and disk_count >= 3:
		fatos.append("hanoi_perfect_3")
	if disk_count >= 5:
		fatos.append("hanoi_5")
	if disk_count >= 7:
		fatos.append("hanoi_7")

	var profile := _get_player_profile()
	if profile:
		profile.increment_stat("hanoi_wins")
		var best_moves: int = profile.get_stat("hanoi_best_moves_%d" % disk_count, 99999)
		if move_count < best_moves:
			profile.stats["hanoi_best_moves_%d" % disk_count] = move_count
		var best_stars: int = profile.get_stat("hanoi_stars_%d" % disk_count, 0)
		if stars > best_stars:
			profile.stats["hanoi_stars_%d" % disk_count] = stars
		profile.save_profile()
		
	var audio := _get_audio_mgr()
	if audio:
		audio.play_win()
		
	finish_game(tr("HANOI_WIN") % disk_count, true, {
		"assisted": _used_auto_solver,
		"flags": fatos,
		"xp": total_xp,
		"perfect": is_perfect,
		"disks": disk_count,
		"moves": move_count,
		"optimal_moves": optimal,
		"stars": stars,
		"time": shell.timer.get_time(),
	})


# ---------------------------------------------------------------------------
# Auxiliares Visuais e de Texto
# ---------------------------------------------------------------------------

func _get_peg_name(peg_idx: int) -> String:
	match peg_idx:
		0: return tr("HANOI_PEG_A")
		1: return tr("HANOI_PEG_B")
		2: return tr("HANOI_PEG_C")
		_: return "Desconhecido"


## Reprojeta os alvos de toque junto com o placar: as duas coisas mudam pela
## mesma razao -- uma jogada aconteceu.
func _update_ui_stats() -> void:
	_refazer_alvos_de_toque()
	_pintar_placar()


func _update_time_display() -> void:
	_pintar_placar()


## Jogadas e cronometro na barra de cima. As estrelas ficam no cartao de
## resultado: sao a nota da partida, nao o placar dela.
func _pintar_placar() -> void:
	btn_size.text = tr("HANOI_DISC_COUNT") % disk_count
	for i in 3:
		peg_buttons.get_child(i).accessibility_name = "%s, %s" % [
			tr("HANOI_BTN_PEG_" + "ABC"[i]).replace("\n", " "), tr("HANOI_DISC_COUNT") % pegs[i].size()]
	set_counters([
		{"value": "%d/%d" % [move_count, Rules.get_optimal_moves(disk_count)], "label": "SCORE_PLAYS"},
		{"value": _format_time(shell.timer.get_time()), "label": "SCORE_TIME"},
	])



func _format_time(seconds: float) -> String:
	var s: int = int(seconds)
	var m: int = s / 60
	var rem_s: int = s % 60
	return "%02d:%02d" % [m, rem_s]


func _show_peg_halo(peg_idx: int, color: Color) -> void:
	if halos:
		halos.light(peg_idx, color)


func _hide_all_halos() -> void:
	if halos:
		halos.clear()
	for ghost in _ghosts:
		ghost.hide()


## Com o disco no ar, os três pinos respondem: o que aceita mostra a silhueta
## do disco no lugar do pouso; o que recusa fica só com o anel vermelho.
func _show_destinations(from_peg: int) -> void:
	_hide_all_halos()
	_show_peg_halo(from_peg, Tokens3D.COLOR_SELECTED)
	for i in 3:
		if i == from_peg:
			continue
		var fits := Rules.can_move_disk(pegs, from_peg, i)
		_show_peg_halo(i, Tokens3D.COLOR_VALID if fits else Tokens3D.COLOR_INVALID)
		if fits:
			_show_ghost(i, Rules.get_top_disk(pegs[from_peg]))


func _show_ghost(peg_idx: int, disk: int) -> void:
	var radius := _craft.radius_of(disk, disk_count)
	var ghost := _ghosts[peg_idx]
	ghost.position = _get_disk_stack_pos(peg_idx, pegs[peg_idx].size()) + Vector3.UP * _craft.disk_height(disk_count) * 0.5
	ghost.scale = Vector3(radius, _craft.disk_height(disk_count) * 0.96, radius)
	ghost.show()


func _highlight_active_difficulty_button() -> void:
	for btn in diff_buttons_container.get_children():
		if not btn is Button: continue
		TableStyle.style_button(btn, btn.text == str(disk_count))


func _play_error_buzz() -> void:
	var audio := _get_audio_mgr()
	if audio:
		audio.play_draw()


func _play_place_sound() -> void:
	var audio := _get_audio_mgr()
	if audio:
		audio.play_piece_place()


func _get_event_bus() -> Node:
	return get_node_or_null("/root/GameEventBus")


func _get_player_profile() -> Node:
	return get_node_or_null("/root/PlayerProfile")


func _get_audio_mgr() -> Node:
	return get_node_or_null("/root/AudioManager")


# ---------------------------------------------------------------------------
# Arrastar disco
# ---------------------------------------------------------------------------

## Onde o dedo pega e solta em cada pino.
##
## O pino inteiro aceita o dedo, com o topo da pilha como primeira amostra: é
## onde está o disco que se pode mover.
func _refazer_alvos_de_toque() -> void:
	if picker == null or pegs.size() < 3:
		return
	var alvos: Dictionary = {}
	for i in range(3):
		var base := _get_peg_base_pos(i)
		var stack := maxf(float(pegs[i].size()) - 0.5, 0.3) * _craft.disk_height(disk_count)
		var samples: Array = [base + Vector3.UP * (HanoiSet.BASE_Y + stack)]
		var y := 0.2
		while y < _craft.lift_y() + 0.8:
			samples.append(base + Vector3.UP * y)
			y += 0.5
		alvos[i] = samples
	picker.set_targets(alvos)


func _on_disco_pego(id: Variant) -> void:
	if game_over or is_animating or is_auto_solving:
		picker.cancel_drag()
		return
	var peg: int = int(id)
	var pilha_peg: Array = pegs[peg]
	if pilha_peg.is_empty():
		set_status(tr("HANOI_PEG_EMPTY") % _get_peg_name(peg))
		_play_error_buzz()
		picker.cancel_drag()
		return

	size_panel.hide()
	# Sair de um disco já erguido por toque deixaria dois discos no ar.
	if selected_peg != -1:
		_on_peg_pressed(selected_peg)

	if not shell.timer.active:
		shell.timer.start()

	if _motion: _motion.kill()
	_sync_disks_position_instant()
	_drag_peg = peg
	_drag_node = disk_nodes.get(Rules.get_top_disk(pilha_peg))
	_play_place_sound()
	_show_destinations(peg)


func _on_disco_movido(_from_id: Variant, _over: Variant, world: Vector3) -> void:
	if _drag_node == null or not world.is_finite():
		return
	# Segue o dedo sem tween, que atrasaria o disco. Junto do pino ele desliza
	# pela haste; fora dela só anda por cima das ponteiras.
	var home := _get_disk_stack_pos(_drag_peg, pegs[_drag_peg].size() - 1)
	var lift := _craft.lift_y()
	if world.y < lift and absf(world.x - home.x) < 0.45:
		_drag_node.position = Vector3(home.x, maxf(world.y, home.y), 0)
		return
	var limit := _craft.spacing + 0.3
	_drag_node.position = Vector3(clampf(world.x, -limit, limit), clampf(world.y, lift, lift + 0.5), 0)


func _on_disco_solto(from_id: Variant, to: Variant) -> void:
	var node: Node3D = _drag_node
	var origem: int = _drag_peg if _drag_peg >= 0 else int(from_id)
	_drag_node = null
	_drag_peg = -1
	_hide_all_halos()
	if node == null:
		return

	var destino: int = int(to) if to != null else origem
	if destino != origem and Rules.can_move_disk(pegs, origem, destino):
		_execute_move_with_animation(origem, destino, node)
		return

	if destino != origem:
		var movendo: int = int(Rules.get_top_disk(pegs[origem]))
		var alvo: int = int(Rules.get_top_disk(pegs[destino]))
		set_status(tr("HANOI_INVALID") % [movendo, alvo])
		_play_error_buzz()

	# Solto fora, ou em pino que não aceita: o disco volta para onde estava.
	var pilha_origem: Array = pegs[origem]
	_animate_disk_lower(node, origem, pilha_origem.size() - 1)
