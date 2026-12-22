extends BaseGame

## Resta Um 3D: tabuleiro torneado com esferas de vidro e canaleta de capturas.

const Board := preload("res://games/solitario/PegBoard.gd")
const Marble := preload("res://games/solitario/PegMarble.gd")
const MARBLE_SCENE := preload("res://shared/3d/Token3D.tscn")

const MARBLE_RADIUS := 0.34

## Quanto a esfera afunda na cavidade.
const SINK := 0.10
const SELECT_LIFT := 0.30
const LEAP := 0.36

var grid_data: Grid2D
var selected_pos: Vector2i = Vector2i(-1, -1)
var valid_targets: Array[Dictionary] = []
var marbles_3d: Dictionary = {}

@onready var shell: GameShell = $GameShell
@onready var board_root: Node3D = $BoardRoot
@onready var marbles_root: Node3D = $MarblesRoot

const CELL_SIZE: float = 0.75

## Altura em que a esfera viaja enquanto esta sendo arrastada.
const DRAG_HEIGHT: float = 0.55

## Toque e arrasto sobre os 33 furos, projetados da propria mesa. O padrao
## nasceu aqui e virou `DragPicker3D`; esta cena e a primeira a voltar a usa-lo
## de fora, porque e a que prova que nada regrediu -- e a unica com arrasto
## coberto por teste desde o comeco.
class MarblePicker extends DragPicker3D:
	var pieces: Dictionary
	var dropping := false

	func target_at(point: Vector2) -> Variant:
		var cam := _camera()
		if dropping or is_dragging() or not cam:
			return super.target_at(point)
		var origin := cam.project_ray_origin(point)
		var ray := cam.project_ray_normal(point)
		var nearest := INF
		var hit: Variant = null
		for cell in pieces:
			var piece: Token3D = pieces[cell]
			var offset := piece.mesh_instance.global_position - origin
			var depth := offset.dot(ray)
			var radius := piece.token_radius * 0.86
			var chord := radius * radius - (offset - ray * depth).length_squared()
			if chord >= 0 and depth > 0 and depth - sqrt(chord) < nearest:
				nearest = depth - sqrt(chord)
				hit = cell
		return hit if hit != null else super.target_at(point)

	# DragPicker limpa a flag antes de consultar o destino final.
	func _end(point: Vector2) -> void:
		dropping = is_dragging()
		super._end(point)
		dropping = false

var picker: MarblePicker
var origin_marker := Node3D.new()

## Os aneis de destino: o mesmo anel do Board3D e do Mancala, num MultiMesh so.
## Antes as 33 cavidades trocavam de material a cada gesto.
var halos: CellHalo3D = null

## Indice de cada furo dentro do `halos`.
var _halo_index: Dictionary = {}

## Casa de onde o arrasto comecou, e o furo sob o dedo agora.
var _drag_from: Vector2i = Vector2i(-1, -1)
var _hover_target: Vector2i = Vector2i(-1, -1)

var board: Board

## Esferas na canaleta, por lado: 1 à direita, -1 à esquerda.
var _retired := {1: [], -1: []}


func _ready() -> void:
	env_3d = $TabletopEnvironment3D
	status_label = shell.status_label
	btn_restart = shell.btn_restart
	# Resta Um não tem dificuldade: a linha vazia só engordava a placa.
	shell.level_label.hide()
	shell.restart_requested.connect(_on_restart_pressed)
	var theme_3d := GameTheme3D.parlour_walnut()
	theme_3d.room_wood = &""
	theme_3d.room_felt = TableRoom.FELT_GREEN
	env_3d.apply_theme(theme_3d)
	_setup_3d_circular_board()

	# O disco inteiro entra no enquadramento, com o aro de latão.
	get_viewport().size_changed.connect(_arrange_table)
	_arrange_table()

	_setup_picker()
	_start_new_game()

## Em pé sobra altura: o foco recua para o disco descer ao meio do tampo.
func _arrange_table() -> void:
	var screen := get_viewport_rect().size
	var spare := clampf(screen.y / screen.x - 1.2, 0.0, 0.8)
	var disc := Board.OUTER * 2.0
	# Deitado, quem manda é a altura, e vista de cima ela projeta mais curta.
	var wide := screen.x > screen.y
	fit_table(Vector2(disc, disc * 0.92 if wide else disc),
		Vector3(0.0, 0.0, 0.32 if wide else -1.6 * spare))
	if room:
		room.room_share = lerpf(0.14, 0.26, minf(spare / 0.4, 1.0))


func _setup_3d_circular_board() -> void:
	var key: DirectionalLight3D = null
	for light: DirectionalLight3D in env_3d.find_children("*", "DirectionalLight3D", true, false):
		if key == null or light.light_energy > key.light_energy:
			key = light
	board = Board.new()
	board_root.add_child(board)
	board.build(CELL_SIZE, key.global_basis.z if key else Vector3(0.3, 0.9, 0.2))

	# Um anel por furo, pousado na boca da cavidade.
	var alvos: Array = []
	for r in range(7):
		for c in range(7):
			if PegSolitaireRules.is_valid_cell(r, c):
				_halo_index[Vector2i(r, c)] = alvos.size()
				alvos.append(_on_top(Vector2i(r, c)))
	halos = CellHalo3D.new()
	board_root.add_child(halos)
	halos.setup(alvos.size(), CELL_SIZE * 0.44)
	halos.set_targets(alvos)


## Onde a esfera se apoia: o fundo da cavidade.
func _get_cell_pos_3d(r: int, c: int) -> Vector3:
	return Vector3((c - 3) * CELL_SIZE, Board.TOP - SINK, (r - 3) * CELL_SIZE)


func _on_top(cell: Vector2i) -> Vector3:
	return _get_cell_pos_3d(cell.x, cell.y) + Vector3.UP * (SINK + 0.012)


func _start_new_game() -> void:
	game_over = false
	selected_pos = Vector2i(-1, -1)
	valid_targets.clear()
	_drag_from = Vector2i(-1, -1)
	_hover_target = Vector2i(-1, -1)
	if picker:
		picker.cancel_drag()
	btn_restart.hide()
	
	grid_data = PegSolitaireRules.create_initial_board()
	_sync_marbles_3d()
	_paint_targets()
	_update_ui()
	set_status(tr("PEG_START"))
	shell.timer.reset()
	shell.timer.start()

func _sync_marbles_3d() -> void:
	for m in marbles_root.get_children(): m.queue_free()
	marbles_3d.clear()
	_retired = {1: [], -1: []}

	for r in range(7):
		for c in range(7):
			if grid_data.get_cell(r, c) == 1:
				var marble := _new_marble()
				marble.position = _get_cell_pos_3d(r, c)
				marbles_3d[Vector2i(r, c)] = marble


func _new_marble() -> Marble:
	var marble := MARBLE_SCENE.instantiate()
	marble.set_script(Marble)
	marble.token_type = "sphere"
	marble.token_radius = MARBLE_RADIUS
	marble.visual_material = board.glass
	marbles_root.add_child(marble)
	# Cada esfera mostra as fitas de um ângulo; a sombra fica no tampo, não no fundo do furo.
	marble.mesh_instance.basis = Basis.from_euler(Vector3(randf(), randf(), randf()) * TAU)
	marble.contact_shadow.position.y = SINK + 0.006
	return marble


func _update_ui() -> void:
	var targets := {}
	for cell: Vector2i in _halo_index:
		var base := board_root.to_global(_get_cell_pos_3d(cell.x, cell.y))
		targets[cell] = base
	picker.set_targets(targets)
	var pegs_count := PegSolitaireRules.count_pegs(grid_data)
	var celulas: Array = [{"value": pegs_count, "label": "SCORE_PEGS"}]

	# O recorde de partidas anteriores fica ao lado do contador: sem ele nao ha
	# como saber se a partida de agora esta indo melhor ou pior que a melhor de
	# todas, que e o unico placar que o Resta Um tem.
	var melhor := int(PlayerProfile.get_stat("record_solitario", 0)) if PlayerProfile else 0
	if melhor > 0:
		celulas.append({"value": melhor, "label": "SCORE_RECORD"})
	set_counters(celulas)

# ---------------------------------------------------------------------------
# Toque e arrasto
# ---------------------------------------------------------------------------

## Cada furo e um alvo do picker, projetado pela propria camera; o toque vai
## para o furo mais PROXIMO, nao para o que estiver exatamente sob o dedo.
##
## Antes o toque entrava por uma grade 7x7 de botoes de 44 px ancorada no centro
## da tela. O tabuleiro e 3D em perspectiva e circular: a grade plana nao
## coincidia com os furos, e por isso era dificil acertar a esfera certa.
func _setup_picker() -> void:
	picker = MarblePicker.new()
	picker.pieces = marbles_3d
	board_root.add_child(origin_marker)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Tokens3D.COLOR_SELECTED
	var dash := BoxMesh.new()
	dash.size = Vector3(0.13, 0.012, 0.05)
	for i in range(4):
		var tick := MeshInstance3D.new()
		tick.mesh = dash
		tick.material_override = material
		tick.rotation.y = PI / 4 + i * PI / 2
		tick.position = tick.basis.z * 0.41
		origin_marker.add_child(tick)
	add_child(picker)
	picker.attach(env_3d, board_root.to_global(_get_cell_pos_3d(0, 0)).y)
	picker.target_tapped.connect(_on_furo_tocado)
	picker.drag_started.connect(_on_esfera_pega)
	picker.drag_moved.connect(_on_esfera_movida)
	picker.drag_ended.connect(_on_esfera_solta)


## Acende os furos onde a esfera escolhida pode cair, e acende mais forte o que
## esta debaixo do dedo. Sem isto o arrasto seria as cegas.
func _paint_targets() -> void:
	if halos == null:
		return
	origin_marker.visible = selected_pos.x >= 0
	if origin_marker.visible:
		origin_marker.position = _on_top(selected_pos)
	var destinos: Array = []
	for vt in valid_targets:
		destinos.append(_halo_index.get(vt["land"], -1))
	halos.light_only(destinos)
	if _hover_target.x >= 0 and _halo_index.has(_hover_target) \
			and _halo_index[_hover_target] in destinos:
		halos.light(_halo_index[_hover_target], Tokens3D.COLOR_SELECTED)


## Tocou e soltou sem arrastar: e o esquema de duas batidas.
func _on_furo_tocado(id: Variant) -> void:
	if game_over:
		return
	var pos: Vector2i = id

	# Toque num destino iluminado fecha o salto de duas batidas.
	if selected_pos.x >= 0:
		for vt in valid_targets:
			if vt["land"] == pos:
				_execute_jump(selected_pos, vt)
				return

	if grid_data.get_cell(pos.x, pos.y) != 1:
		_clear_selection()
		return
	_select(pos)


func _on_esfera_pega(id: Variant) -> void:
	var pos: Vector2i = id
	if game_over or grid_data.get_cell(pos.x, pos.y) != 1:
		picker.cancel_drag()
		return
	_select(pos)
	_drag_from = pos
	_hover_target = Vector2i(-1, -1)
	var marble: Token3D = marbles_3d.get(pos)
	if marble:
		marble.set_lift(DRAG_HEIGHT * 0.35)


## Enquanto o dedo anda, a esfera anda junto e o furo sob ela acende.
func _on_esfera_movida(_from_id: Variant, over: Variant, world: Vector3) -> void:
	var marble: Token3D = marbles_3d.get(_drag_from)
	if marble == null:
		return
	if world != Vector3.INF:
		var local: Vector3 = board_root.to_local(world)
		marble.position = Vector3(local.x, _get_cell_pos_3d(0, 0).y + DRAG_HEIGHT, local.z)

	var alvo: Vector2i = over if over != null else Vector2i(-1, -1)
	if alvo != _hover_target:
		_hover_target = alvo
		_paint_targets()


func _on_esfera_solta(_from_id: Variant, to: Variant) -> void:
	if _drag_from.x < 0:
		return
	var origem := _drag_from
	_drag_from = Vector2i(-1, -1)
	_hover_target = Vector2i(-1, -1)

	var marble: Token3D = marbles_3d.get(origem)
	var alvo: Vector2i = to if to != null else Vector2i(-1, -1)

	for vt in valid_targets:
		if vt["land"] == alvo:
			# A esfera já está na mão, sobre o furo: só desce.
			_execute_jump(origem, vt, 0.0, 0.16)
			return

	# Soltou fora de um destino: a esfera volta para o furo dela. A selecao
	# continua de pe para quem prefere jogar com duas batidas.
	if marble:
		marble.slide_to(_get_cell_pos_3d(origem.x, origem.y))
		marble.set_lift(0.0)
	if alvo != origem and not valid_targets.is_empty():
		set_status(tr("PEG_DROP"))
	_paint_targets()


func _select(pos: Vector2i) -> void:
	selected_pos = pos
	valid_targets = PegSolitaireRules.get_valid_moves_for_peg(grid_data, pos)
	for p in marbles_3d.keys():
		(marbles_3d[p] as Token3D).highlight(p == pos)
	if marbles_3d.has(pos):
		(marbles_3d[pos] as Token3D).set_lift(SELECT_LIFT)
	_paint_targets()
	if valid_targets.is_empty():
		set_status(tr("PEG_NO_JUMPS"))
	else:
		set_status(tr("PEG_DRAG_HINT"))


func _clear_selection() -> void:
	if not game_over:
		set_status(tr("PEG_START"))
	selected_pos = Vector2i(-1, -1)
	valid_targets.clear()
	for p in marbles_3d.keys():
		(marbles_3d[p] as Token3D).highlight(false)
	_paint_targets()

func _execute_jump(from_pos: Vector2i, target_dict: Dictionary, height := 0.75, duration := LEAP) -> void:
	var to_pos = target_dict["land"]
	var jumped_pos = target_dict["over"]
	
	grid_data.set_cell(from_pos.x, from_pos.y, 0)
	grid_data.set_cell(jumped_pos.x, jumped_pos.y, 0)
	grid_data.set_cell(to_pos.x, to_pos.y, 1)
	
	var moving_marble = marbles_3d.get(from_pos)
	if moving_marble:
		marbles_3d.erase(from_pos)
		marbles_3d[to_pos] = moving_marble
		moving_marble.leap(_get_cell_pos_3d(to_pos.x, to_pos.y), height, duration)
		moving_marble.highlight(false)
		
	var jumped_marble = marbles_3d.get(jumped_pos)
	if jumped_marble:
		_retire(jumped_marble, duration * 0.6)
		marbles_3d.erase(jumped_pos)
		
	selected_pos = Vector2i(-1, -1)
	valid_targets.clear()
	_paint_targets()
	_update_ui()

	if not PegSolitaireRules.has_any_valid_moves(grid_data):
		_end_game()
	else:
		set_status(tr("PEG_START"))

## A capturada vai para a canaleta do lado em que estava e rola até a fila.
func _retire(marble: Marble, wait: float) -> void:
	var side := 1 if marble.position.x > 0.01 or (absf(marble.position.x) <= 0.01
			and _retired[1].size() <= _retired[-1].size()) else -1
	if _retired[side].size() >= Board.SLOTS / 2:
		side = -side
	var slot := Board.slot_angle(side, _retired[side].size())
	var here := absf(atan2(marble.position.x, marble.position.z))
	_retired[side].append(marble)
	marble.retire(side * maxf(here, absf(slot)), slot, wait)


## Uma só no tabuleiro: ela salta alto e a canaleta inteira responde em onda.
## Poucas: um pulinho cada. Muitas: a mesa só para.
## Devolve quanto o cartão de resultado deve esperar.
func _react_to_end(remaining: int) -> float:
	if remaining > 4 or Quality3D.reduced_motion():
		return 0.0
	var perfect := remaining == 1
	var order: Array = marbles_3d.values()
	if perfect:
		for i in range(Board.SLOTS / 2):
			for side in [1, -1]:
				if i < _retired[side].size():
					order.append(_retired[side][i])
	for i in range(order.size()):
		var marble: Marble = order[i]
		var tween := marble.create_tween()
		tween.tween_interval(LEAP + 0.45 + (i * 0.025 if perfect else i * 0.10))
		tween.tween_callback(marble.hop.bind(0.9 if perfect and i == 0 else 0.22))
	return 1.5 if perfect else 0.7


func _end_game() -> void:
	shell.timer.stop()
	var remaining: int = PegSolitaireRules.count_pegs(grid_data)
	var fatos := {
		"pegs": remaining,
		"perfect": remaining == 1,
		"time": shell.timer.get_time()
	}
	if remaining == 1:
		finish_game(tr("PEG_WIN_PERFECT"), true, fatos)
	else:
		finish_game(tr("PEG_OVER") % remaining, false, fatos)


func _apresentar_resultado(message: String, won: bool, draw: bool, dupla: bool = false) -> void:
	if not uses_result_panel or not result_panel:
		return
	btn_restart.hide()
	var wait := _react_to_end(marbles_3d.size())
	if wait <= 0.0:
		_show_result(_round_serial, message, won, draw, dupla)
		return
	var tween := create_tween()
	tween.tween_interval(wait)
	tween.tween_callback(_show_result.bind(_round_serial, message, won, draw, dupla))


func _show_result(round_id: int, message: String, won: bool, draw: bool, dupla: bool) -> void:
	if not _same_round(round_id) or not game_over:
		return
	result_panel.present(won, draw, 0, 0, message, dupla)
	if not won:
		var titles := {"pt": "Sem saltos possíveis", "es": "Sin saltos posibles"}
		result_panel._titulo.text = titles.get(TranslationServer.get_locale().left(2), "No jumps left")
	var count := PegSolitaireRules.count_pegs(grid_data)
	var best := int(PlayerProfile.get_stat("record_solitario", 0))
	result_panel._degrau.text = "%s · %d" % [tr("SCORE_RECORD").capitalize(), mini(count, best) if best > 0 else count]
	result_panel._degrau.show()
	btn_restart.hide()
	result_panel.dismissed.connect(_restore_restart, CONNECT_ONE_SHOT)


func _restore_restart() -> void:
	if game_over:
		btn_restart.show()
