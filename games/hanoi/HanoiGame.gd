class_name HanoiGame
extends BaseGame

## HanoiGame: Torres de Hanói 3D imersivo com física visual suave,
## seleção de 3 a 8 discos, solver automático demonstrativo, histórico de desfazer,
## sistema de 3 estrelas e integração total com o ecossistema PlayTable.

const Rules = preload("res://games/hanoi/HanoiRules.gd")

const PEG_SPACING: float = 1.9
const DISK_HEIGHT: float = 0.18
const BASE_Y: float = 0.12
const LIFT_Y: float = 2.4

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
var picker: DragPicker3D = null

## Disco que está sendo arrastado, e de onde ele saiu.
var _drag_node: Node3D = null
var _drag_peg: int = -1

@onready var board_root: Node3D = $BoardRoot
@onready var pegs_root: Node3D = $PegsRoot
@onready var disks_root: Node3D = $DisksRoot
@onready var halos_root: Node3D = $HalosRoot

var _manual_pegs: Array[Array]
var _resume_clock := false
var _stars := Label.new()
var _motion: Tween
var _advance: Tween

@onready var btn_undo: Button = $UI/Actions/BtnUndo
@onready var btn_hint: Button = $UI/Actions/BtnHint
@onready var btn_auto_solve: Button = $UI/Actions/BtnAutoSolve
@onready var diff_buttons_container: HBoxContainer = $UI/VBoxContainer/DifficultyBar/Buttons

func _ready() -> void:
	env_3d = $TabletopEnvironment3D
	status_label = shell.status_label
	# O reiniciar desta cena e o da barra de acoes, sempre a vista. O botao do
	# GameShell nasce em y=223, debaixo da barra de dificuldade (234 a 322), e
	# quando `finish_game()` o mostrava ele ficava atras dos botoes de disco:
	# visivel pela metade e sem receber toque nenhum.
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
	var pins: HBoxContainer = $UI/PegTouchArea
	var actions: HBoxContainer = $UI/Actions
	actions.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	pins.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	var side_by_side := vp.x >= 940 and vp.x > vp.y
	btn_auto_solve.add_theme_font_size_override("font_size", 26)
	for i in pins.get_child_count():
		var btn := pins.get_child(i) as Button
		var caption := tr("HANOI_BTN_PEG_" + ["A", "B", "C"][i])
		btn.text = caption.get_slice("\n", 0) if side_by_side else caption
		btn.accessibility_name = caption.replace("\n", " ")
		btn.add_theme_font_size_override("font_size", 26 if side_by_side else 28)
	var width := vp.x - 24.0
	var split := minf(floorf(width * 0.49), width - actions.get_combined_minimum_size().x - 10)
	var height := maxf(96, pins.get_combined_minimum_size().y)
	actions.size = Vector2(width - split - 10 if side_by_side else width, 96)
	actions.position = Vector2(split + 22 if side_by_side else 12, vp.y - 108)
	pins.size = Vector2(split if side_by_side else width, height)
	pins.position = Vector2(12, vp.y - height - (12 if side_by_side else 116))
	var bands := super()
	return Vector2(bands.x, vp.y - pins.position.y + HUD_GAP)


func _setup_3d_tabletop() -> void:
	for c in board_root.get_children(): c.queue_free()
	for c in pegs_root.get_children(): c.queue_free()
	for c in halos_root.get_children(): c.queue_free()
	
	# Base de Madeira Nobre Chanfrada
	var base_mesh: ArrayMesh = MeshBuilder3D.board_slab(6.2, 2.6, 0.22)
	var base_instance := MeshInstance3D.new()
	base_instance.mesh = base_mesh
	base_instance.position = Vector3(0.0, 0.0, 0.0)
	base_instance.material_override = MaterialFactory3D.get_wood_walnut()
	board_root.add_child(base_instance)
	
	# Moldura externa em Mogno
	var rim_mesh: ArrayMesh = MeshBuilder3D.board_slab(6.4, 2.8, 0.08)
	var rim_instance := MeshInstance3D.new()
	rim_instance.mesh = rim_mesh
	rim_instance.position = Vector3(0.0, -0.09, 0.0)
	rim_instance.material_override = MaterialFactory3D.get_wood_mahogany()
	board_root.add_child(rim_instance)
	
	# 3 Pinos Verticais e Anéis de Estação
	for i in range(3):
		var peg_pos := _get_peg_base_pos(i)
		
		# Anel / Prato metálico da estação na base
		var plate := MeshInstance3D.new()
		var plate_cyl := CylinderMesh.new()
		plate_cyl.top_radius = 0.78
		plate_cyl.bottom_radius = 0.82
		plate_cyl.height = 0.03
		plate_cyl.radial_segments = 36
		plate.mesh = plate_cyl
		plate.position = Vector3(peg_pos.x, 0.115, peg_pos.z)
		plate.material_override = MaterialFactory3D.get_gold()
		board_root.add_child(plate)
		
		# Fuso / Haste vertical de Ouro polido
		var spindle := MeshInstance3D.new()
		var spindle_cyl := CylinderMesh.new()
		spindle_cyl.top_radius = 0.075
		spindle_cyl.bottom_radius = 0.078
		spindle_cyl.height = 1.95
		spindle_cyl.radial_segments = 24
		spindle.mesh = spindle_cyl
		spindle.position = Vector3(peg_pos.x, 1.08, peg_pos.z)
		spindle.material_override = MaterialFactory3D.get_gold()
		pegs_root.add_child(spindle)
		
		# Ponteira superior esférica
		var cap := MeshInstance3D.new()
		var cap_sphere := SphereMesh.new()
		cap_sphere.radius = 0.10
		cap_sphere.height = 0.20
		cap.mesh = cap_sphere
		cap.position = Vector3(peg_pos.x, 2.05, peg_pos.z)
		cap.material_override = MaterialFactory3D.get_gold()
		pegs_root.add_child(cap)

	# Anel de estacao em volta do prato de cada pino (dica e selecao).
	halos = CellHalo3D.new()
	halos_root.add_child(halos)
	halos.setup(3, 0.92)
	var alvos: Array = []
	for i in range(3):
		var peg_pos := _get_peg_base_pos(i)
		alvos.append(Vector3(peg_pos.x, 0.125 - CellHalo3D.ALTURA, peg_pos.z))
	halos.set_targets(alvos)
		
	# Enquadra a câmera na área do jogo
	# Sem tema proprio a cena herda o `casino_green`, mesa de carteado, cujo teto de
	# inclinacao de camera e 56 graus para a face da carta nao achatar. Isto aqui e
	# tabuleiro: em retrato quem manda e a largura, a camera quer deitar mais para
	# aproveitar a altura que sobra, e batia nesse teto. Os outros temas herdam os
	# 74 graus do padrao.
	var tema := GameTheme3D.parlour_walnut()
	# A Torre de Hanoi e o unico jogo da casa cujo conteudo e VERTICAL: o que se
	# le e a ordem dos discos empilhados, e de cima os discos se escondem uns
	# atras dos outros. Com a HUD alta desta cena a camera queria deitar ate o
	# teto de 74 graus e a torre virava tres circulos concentricos. Teto proprio,
	# baixo, e o que mantem a pilha a vista.
	tema.camera_tilt = 34.0
	tema.camera_max_tilt = 42.0
	env_3d.apply_theme(tema)

	fit_table(Vector2(6.8, 7.0), Vector3(0, 1.15, 0))

	picker = DragPicker3D.new()
	add_child(picker)
	picker.attach(env_3d, BASE_Y)
	picker.target_tapped.connect(func(id: Variant) -> void: _on_peg_pressed(int(id)))
	picker.drag_started.connect(_on_disco_pego)
	picker.drag_moved.connect(_on_disco_movido)
	picker.drag_ended.connect(_on_disco_solto)
	_refazer_alvos_de_toque()


func _setup_difficulty_buttons() -> void:
	for child in diff_buttons_container.get_children():
		child.queue_free()
		
	for d in range(Rules.MIN_DISKS, Rules.MAX_DISKS + 1):
		var btn := Button.new()
		btn.text = str(d)
		btn.tooltip_text = tr("HANOI_DISC_COUNT") % d
		btn.custom_minimum_size = Vector2(88, 88)
		btn.clip_text = true
		btn.focus_mode = Control.FOCUS_NONE
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(_on_difficulty_selected.bind(d))
		diff_buttons_container.add_child(btn)
	_stars.add_theme_font_size_override("font_size", 26)
	_stars.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_stars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	diff_buttons_container.add_child(_stars)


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
	move_history.clear()
	move_count = 0
	shell.timer.reset()
	_hide_all_halos()
	
	disk_count = discos_do_degrau(DifficultyManager.get_level(game_id))
	pegs = Rules.create_initial_pegs(disk_count)
	_build_3d_disks()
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
		var disk_node := _create_disk_node(d, disk_count)
		disks_root.add_child(disk_node)
		disk_nodes[d] = disk_node
		
	_sync_disks_position_instant()


func _create_disk_node(disk_size: int, total_disks: int) -> Node3D:
	var root := Node3D.new()
	root.name = "Disk_%d" % disk_size
	
	# Raio proporcional ao tamanho do disco
	var r_min: float = 0.32
	var r_max: float = 0.82
	var t: float = float(disk_size - 1) / float(maxi(total_disks - 1, 1))
	var radius: float = lerpf(r_min, r_max, t)
	
	# Malha chanfrada de disco nobre via MeshBuilder3D
	var mesh_inst := MeshInstance3D.new()
	var mesh: ArrayMesh = MeshBuilder3D.disc_token(radius, DISK_HEIGHT)
	mesh_inst.mesh = mesh
	mesh_inst.position = Vector3(0.0, DISK_HEIGHT * 0.5, 0.0)
	mesh_inst.material_override = _get_disk_material(disk_size)
	root.add_child(mesh_inst)
	
	# Orifício / Anel central em latão dourado para o fuso
	var hole_ring := MeshInstance3D.new()
	var hole_cyl := CylinderMesh.new()
	hole_cyl.top_radius = 0.11
	hole_cyl.bottom_radius = 0.11
	hole_cyl.height = DISK_HEIGHT + 0.01
	hole_cyl.radial_segments = 24
	hole_ring.mesh = hole_cyl
	hole_ring.position = Vector3(0.0, DISK_HEIGHT * 0.5, 0.0)
	hole_ring.material_override = MaterialFactory3D.get_gold()
	root.add_child(hole_ring)
	
	# Orifício interno em obsidiana (ilusão de furo profundo)
	var hole_inner := MeshInstance3D.new()
	var inner_cyl := CylinderMesh.new()
	inner_cyl.top_radius = 0.088
	inner_cyl.bottom_radius = 0.088
	inner_cyl.height = DISK_HEIGHT + 0.02
	inner_cyl.radial_segments = 24
	hole_inner.mesh = inner_cyl
	hole_inner.position = Vector3(0.0, DISK_HEIGHT * 0.5, 0.0)
	hole_inner.material_override = MaterialFactory3D.get_obsidian()
	root.add_child(hole_inner)
	
	# Sombra de contato suave na base do disco
	var shadow := MeshInstance3D.new()
	var shadow_plane := PlaneMesh.new()
	shadow_plane.size = Vector2(radius * 2.2, radius * 2.2)
	shadow.mesh = shadow_plane
	shadow.position = Vector3(0.0, 0.005, 0.0)
	shadow.material_override = MaterialFactory3D.get_contact_shadow()
	root.add_child(shadow)
	
	return root


func _get_disk_material(size: int) -> StandardMaterial3D:
	match size:
		1: return MaterialFactory3D.get_gemstone(Color(0.92, 0.16, 0.22)) # Rubi Carmesim
		2: return MaterialFactory3D.get_gemstone(Color(0.98, 0.58, 0.10)) # Topázio Âmbar
		3: return MaterialFactory3D.get_gold()                           # Ouro Nobre
		4: return MaterialFactory3D.get_gemstone(Color(0.12, 0.82, 0.38)) # Esmeralda
		5: return MaterialFactory3D.get_gemstone(Color(0.12, 0.76, 0.80)) # Turquesa
		6: return MaterialFactory3D.get_gemstone(Color(0.16, 0.38, 0.95)) # Safira
		7: return MaterialFactory3D.get_gemstone(Color(0.72, 0.22, 0.90)) # Ametista
		8: return MaterialFactory3D.get_obsidian()                        # Obsidiana Imperial
		_: return MaterialFactory3D.get_gemstone(Color(0.85, 0.40, 0.20))


func _get_peg_base_pos(peg_idx: int) -> Vector3:
	var x_offset: float = (float(peg_idx) - 1.0) * PEG_SPACING
	return Vector3(x_offset, 0.0, 0.0)


func _get_disk_stack_pos(peg_idx: int, stack_index: int) -> Vector3:
	var base := _get_peg_base_pos(peg_idx)
	var y: float = BASE_Y + (float(stack_index) * DISK_HEIGHT)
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
		_show_peg_halo(peg_idx, Tokens3D.COLOR_SELECTED)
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
		disk_node.position.y = LIFT_Y
		return

	var tw := _begin_motion().set_parallel(true)
	tw.tween_property(disk_node, "position:y", LIFT_Y, 0.22)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(disk_node, "rotation_degrees:y", disk_node.rotation_degrees.y + 20.0, 0.22)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _animate_disk_lower(disk_node: Node3D, peg_idx: int, stack_idx: int) -> void:
	if not disk_node: return
	var target_pos := _get_disk_stack_pos(peg_idx, stack_idx)
	if AppSettings.reduced_motion():
		disk_node.position = target_pos
		return
	
	var tw := _begin_motion().set_parallel(true)
	tw.tween_property(disk_node, "position", target_pos, 0.20)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(disk_node, "rotation_degrees:y", 0.0, 0.20)


func _execute_move_with_animation(from_peg: int, to_peg: int, disk_node: Node3D,
		is_undo: bool = false, custom_duration: float = 0.35) -> void:
	is_animating = true
	var res: Dictionary = Rules.execute_move(pegs, from_peg, to_peg)
	
	if not is_undo and not is_auto_solving:
		move_history.append(res)
		move_count += 1
	_update_ui_stats()
	
	var target_stack_idx: int = pegs[to_peg].size() - 1
	var target_pos := _get_disk_stack_pos(to_peg, target_stack_idx)
	if AppSettings.reduced_motion():
		disk_node.position = target_pos
		_move_finished()
		return
	var peak_pos := Vector3((_get_peg_base_pos(from_peg).x + _get_peg_base_pos(to_peg).x) * 0.5, LIFT_Y + 0.3, 0.0)
	var above_target := Vector3(target_pos.x, LIFT_Y, target_pos.z)
	
	var tw := _begin_motion()
	# 1. Arco horizontal de translação no ar
	tw.tween_property(disk_node, "position", peak_pos, custom_duration * 0.45)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(disk_node, "position", above_target, custom_duration * 0.45)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	# 2. Deslizar verticalmente pelo pino com amortecimento elástico
	tw.tween_property(disk_node, "position", target_pos, custom_duration * 0.45)\
		.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		
	tw.tween_callback(_move_finished)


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
	var target_base := _get_peg_base_pos(to_peg)
	var return_stack_idx: int = pegs[from_peg].size() - 1
	var return_pos := _get_disk_stack_pos(from_peg, return_stack_idx)
	
	var tw := _begin_motion()
	tw.tween_property(disk_node, "position:x", target_base.x * 0.5 + disk_node.position.x * 0.5, 0.14)
	tw.tween_property(disk_node, "position:x", disk_node.position.x + 0.15, 0.05)
	tw.tween_property(disk_node, "position:x", disk_node.position.x - 0.15, 0.05)
	tw.tween_property(disk_node, "position:x", disk_node.position.x + 0.10, 0.05)
	tw.tween_property(disk_node, "position", return_pos, 0.22)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		
	tw.tween_callback(func():
		selected_peg = -1
		selected_disk_node = null
		is_animating = false
	)


# ---------------------------------------------------------------------------
# Recursos Auxiliares: Desfazer, Dica e Solver
# ---------------------------------------------------------------------------

func _on_btn_undo_pressed() -> void:
	if is_animating or is_auto_solving or game_over or move_history.is_empty():
		return
	play_click()
	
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
		
		if AppSettings.reduced_motion():
			disk_node.position = target_pos
			set_status(tr("HANOI_UNDONE"))
			return
		is_animating = true
		var tw := _begin_motion()
		tw.tween_property(disk_node, "position:y", LIFT_Y, 0.15)\
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(disk_node, "position", Vector3(target_pos.x, LIFT_Y, target_pos.z), 0.18)
		tw.tween_property(disk_node, "position", target_pos, 0.16)\
			.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		tw.tween_callback(func():
			_play_place_sound()
			is_animating = false
		)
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
	
	_show_peg_halo(f, Tokens3D.COLOR_SELECTED)
	_show_peg_halo(t, Tokens3D.COLOR_VALID)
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
	btn_auto_solve.text = tr("HANOI_BTN_STOP")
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
	
	_execute_move_with_animation(f, t, disk_node, false, 0.28)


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


## Jogadas e cronometro na barra de cima. O minimo e as estrelas ficam nos
## cartoes: sao a nota da partida, nao o placar dela.
func _pintar_placar() -> void:
	_stars.text = _get_stars_string(Rules.calculate_stars(move_count, disk_count))
	set_counters([
		{"value": "%d/%d" % [move_count, Rules.get_optimal_moves(disk_count)], "label": "SCORE_PLAYS"},
		{"value": _format_time(shell.timer.get_time()), "label": "SCORE_TIME"},
	])



func _format_time(seconds: float) -> String:
	var s: int = int(seconds)
	var m: int = s / 60
	var rem_s: int = s % 60
	return "%02d:%02d" % [m, rem_s]


func _get_stars_string(stars: int) -> String:
	match stars:
		3: return "⭐⭐⭐"
		2: return "⭐⭐☆"
		1: return "⭐☆☆"
		_: return "☆☆☆"


func _show_peg_halo(peg_idx: int, color: Color) -> void:
	if halos:
		halos.light(peg_idx, color)


func _hide_all_halos() -> void:
	if halos:
		halos.clear()


func _highlight_active_difficulty_button() -> void:
	for btn in diff_buttons_container.get_children():
		if not btn is Button: continue
		var is_active: bool = btn.text == str(disk_count)
		btn.modulate = Color(1.0, 1.0, 1.0, 1.0) if is_active else Color(0.7, 0.7, 0.7, 0.7)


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
## O alvo fica na altura do TOPO da pilha, e não na base: é lá que está o disco
## que se pode mover, e mirar na base faria o dedo passar longe numa torre alta.
func _refazer_alvos_de_toque() -> void:
	if picker == null or pegs.size() < 3:
		return
	var alvos: Dictionary = {}
	for i in range(3):
		var pilha: Array = pegs[i]
		var altura: float = BASE_Y + DISK_HEIGHT * float(maxi(pilha.size(), 1))
		var base: Vector3 = _get_peg_base_pos(i)
		alvos[i] = Vector3(base.x, altura, base.z)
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
	_show_peg_halo(peg, Tokens3D.COLOR_SELECTED)


func _on_disco_movido(_from_id: Variant, over: Variant, world: Vector3) -> void:
	if _drag_node == null:
		return
	# Acompanha o dedo sem tween: tween aqui atrasaria o disco em relação ao
	# ponto tocado, e o gesto pareceria emperrado.
	_drag_node.position = Vector3(world.x, BASE_Y + LIFT_Y * 0.5, world.z)
	_hide_all_halos()
	_show_peg_halo(_drag_peg, Tokens3D.COLOR_SELECTED)

	if over != null and int(over) != _drag_peg:
		var destino: int = int(over)
		var pode: bool = Rules.can_move_disk(pegs, _drag_peg, destino)
		_show_peg_halo(destino, Tokens3D.COLOR_VALID if pode else Tokens3D.COLOR_INVALID)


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
