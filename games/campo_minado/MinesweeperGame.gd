extends BaseGame

## Campo Minado 3D: bandeja de madeira com teclas que afundam, bandeiras que
## fincam e minas no fundo.

const Tray := preload("res://games/campo_minado/MinefieldTray.gd")

## Altura dos algarismos: rente ao fundo, a tecla fechada os cobre.
const NUMBER_Y := Tray.FLOOR + 0.004

## Pausa entre o fim da última mina revelada e o cartão de resultado.
const RESULT_PAUSE := 0.35

var grid_data: Grid2D
var first_click: bool = true
var is_flag_mode: bool = false
var game_won: bool = false

var tiles_3d: Dictionary = {}
var flags_3d: Dictionary = {}

## Quantas minas esta partida tem, e o tamanho do campo. Os tres saem do degrau
## da escada do DifficultyManager (`MinesweeperRules.DEGRAUS`): o Campo Minado
## nao tem adversario, entao campo e densidade sao a dificuldade.
var total_minas: int = MinesweeperRules.TOTAL_MINES
var linhas: int = MinesweeperRules.ROWS
var colunas: int = MinesweeperRules.COLS

## Lado da casa. Fixo: quem enquadra o campo maior e a camera, por `fit_table`.
const CELL := 0.75

## O Board3D nasce com a grade padrao dele (8x8 de nogueira) antes de esta cena
## pedir a dela: a primeira partida sempre remonta.
var _campo_montado: bool = false

@onready var game_shell: GameShell = $GameShell
@onready var game_timer: GameTimer = game_shell.timer
@onready var board_3d: Board3D = $Board3D
@onready var flags_root: Node3D = $FlagsRoot
@onready var btn_mode: Button = $UI/Controls/Mode/BtnMode
@onready var btn_flag: Button = $UI/Controls/Mode/BtnFlag
@onready var mode_box: BoxContainer = $UI/Controls/Mode
@onready var btn_reset: Button = $UI/Controls/BtnReset
@onready var btn_zoom: Button = $UI/Controls/Zoom

const NO_CELL := Vector2i(-1, -1)

## Segurar a casa por este tempo marca a bandeira sem esperar o dedo subir.
const HOLD_TIME := 0.35

## Quanto o toque simples espera por um segundo antes de abrir a casa.
const DOUBLE_TAP_TIME := 0.25

var _pressed_cell := NO_CELL

## Casa tocada uma vez, ainda sem saber se vem o segundo toque.
var _tapped_cell := NO_CELL
var _second_tap := false
var _hold_timer: Timer
var _tap_timer: Timer

## Cor de cada contagem, na convencao do Campo Minado desde sempre.
##
## Esta tabela existia no arquivo e nao era lida por ninguem: os numeros nunca
## chegavam a ser desenhados. A casa com uma mina em volta e a casa com tres
## recebiam o mesmo tom, e sem a contagem nao ha o que deduzir -- o jogo nao
## tinha como ser jogado.
const NUMBER_COLORS = [
	Color(0, 0, 0, 0),
	Color(0.2, 0.6, 1.0),   # 1 Azul
	Color(0.2, 0.85, 0.3),  # 2 Verde
	Color(0.95, 0.25, 0.2), # 3 Vermelho
	Color(0.6, 0.2, 0.9),   # 4 Roxo
	Color(0.9, 0.5, 0.1),   # 5 Laranja
	Color(0.1, 0.8, 0.8),   # 6 Ciano
	Color(0.1, 0.1, 0.1),   # 7 Preto
	Color(0.6, 0.6, 0.6)    # 8 Cinza
]

## Numeros ja na mesa, por casa (so no caminho de `Label3D`).
var numbers_3d: Dictionary = {}
var numbers_root: Node3D = null

## Os algarismos como decalques de um atlas so, quando `numeros.png` existe em
## `shared/assets/campo_minado/` (gerado por `tools/gen_art.py`). Sem o
## arquivo, cada casa ganha um `Label3D` -- legivel, so que um no por casa.
var numbers_grid: DecalGrid3D = null

## Minas reveladas no fim da partida e as marcas de erro.
var mines_root: Node3D = null

var tray: Tray

## De onde a onda sai: a última casa tocada.
var _origin := Vector2i.ZERO

## Quando a encenação do fim termina, contado a partir do fim da partida.
var _ending := 0.0

func _ready() -> void:
	env_3d = $TabletopEnvironment3D
	status_label = game_shell.status_label
	btn_restart = $UI/Controls/BtnRestart
	game_timer.time_changed.connect(func(_sec: int): _pintar_placar())
	# O toque entra pelo proprio tabuleiro: a casa tocada e a casa desenhada.
	# A grade 2D de botoes que ficava aqui era plana e ancorada no centro da
	# tela, e nao coincidia com o tabuleiro em perspectiva.
	board_3d.cell_clicked.connect(_begin_press)
	board_3d.cell_released.connect(_release_press)
	get_window().focus_exited.connect(_cancel_press)
	_hold_timer = _one_shot(HOLD_TIME, _on_hold)
	_tap_timer = _one_shot(DOUBLE_TAP_TIME, _open_tapped)
	$GameShell/ActionRail.hide()
	$GameShell/ActionRail.set_meta("collapse_when_hidden", true)
	env_3d.camera.margin = 1.025
	_add_review.call_deferred()

	# De cima a pique o relevo das teclas some; o teto deixa a parede delas à
	# vista sem encolher o campo em retrato, onde quem manda é a largura.
	var theme_3d := GameTheme3D.parlour_walnut()
	theme_3d.room_wood = &""
	theme_3d.room_felt = TableRoom.FELT_WINE
	theme_3d.camera_tilt = 62.0
	theme_3d.camera_max_tilt = 76.0
	env_3d.apply_theme(theme_3d)
	_style_controls()

	tray = Tray.new()
	tray.name = "Tray"
	add_child(tray)

	numbers_root = Node3D.new()
	numbers_root.name = "NumbersRoot"
	add_child(numbers_root)
	mines_root = Node3D.new()
	mines_root.name = "MinesRoot"
	add_child(mines_root)
	_load_art()

	_start_new_game()


## Monta (ou remonta) o campo no tamanho do degrau e reenquadra a camera.
##
## O Board3D e reconstruido so quando o tamanho muda: trocar de degrau entre
## duas partidas e o unico caminho ate aqui, e o custo e o de uma cena nova.
func _montar_campo(p_linhas: int, p_colunas: int) -> void:
	linhas = p_linhas
	colunas = p_colunas
	_campo_montado = true
	board_3d.setup_board(linhas, colunas, CELL, "slate_grid")
	tray.build(board_3d)
	if numbers_grid != null:
		numbers_grid.queue_free()
		numbers_grid = null
		_load_art()


## Sem o atlas, `_mostrar_numero` cai no `Label3D`.
func _load_art() -> void:
	var tira: Texture2D = AssetCatalog.get_game_art("campo_minado", "numeros")
	if tira != null:
		numbers_grid = DecalGrid3D.new()
		numbers_grid.name = "NumbersGrid"
		add_child(numbers_grid)
		numbers_grid.setup(tira, 4, 2, board_3d.cell_size * 0.80, linhas * colunas)
		_ink_numbers(numbers_grid.material_override as ShaderMaterial)


## O 6, o 7 e o 8 do atlas são claros e somem sobre o fundo claro da bandeja:
## aqui ganham o tom escuro da convenção, sem mexer na arte.
func _ink_numbers(material: ShaderMaterial) -> void:
	var shader := Shader.new()
	shader.code = DecalGrid3D.CODIGO.replace("ALBEDO = c.rgb;", """
	vec3 ink = vec3(1.0);
	if (offset.y > 0.5) {
		ink = offset.x < 0.5 ? vec3(0.86, 0.72, 0.6) : offset.x < 1.5 ? vec3(0.0, 0.50, 0.52)
			: offset.x < 2.5 ? vec3(0.17, 0.13, 0.12) : vec3(0.52, 0.50, 0.52);
	}
	ALBEDO = c.rgb * ink;""")
	material.shader = shader


func _start_new_game() -> void:
	var degrau := DifficultyManager.get_level(game_id)
	total_minas = MinesweeperRules.minas_do_degrau(degrau)
	var dims := MinesweeperRules.dimensoes_do_degrau(degrau)
	if not _campo_montado or dims.x != linhas or dims.y != colunas:
		_montar_campo(dims.x, dims.y)
	_zoom = 0
	mode_box.show()
	_frame_field()
	first_click = true
	game_over = false
	game_won = false
	game_timer.reset()
	game_timer.stop()
	_pintar_placar()
	_cancel_press()
	_tap_timer.stop()
	_tapped_cell = NO_CELL
	btn_restart.hide()
	btn_reset.show()
	_ending = 0.0
	is_flag_mode = false
	_update_mode()
	game_shell.set_level(DifficultyManager.label_for(game_id))
	game_shell.level_label.show()
	set_status(tr("MINESWEEPER_START"))

	for f in flags_root.get_children(): f.queue_free()
	flags_3d.clear()

	if numbers_root:
		for n in numbers_root.get_children(): n.queue_free()
	numbers_3d.clear()
	if numbers_grid:
		numbers_grid.clear()
	if mines_root:
		for m in mines_root.get_children(): m.queue_free()
	
	board_3d.clear_states()
	tray.reset(true)

	grid_data = MinesweeperRules.create_empty_grid(linhas, colunas)
	_update_header_mines()

func _update_header_mines() -> void:
	_pintar_placar()


## As minas que faltam marcar e o cronometro, na barra de cima. Eram "💣 10" e
## "⏱️ 000" numa faixa propria: emoji que nenhum idioma le e numero de 22 px.
func _pintar_placar() -> void:
	var marked := 0
	if grid_data != null:
		marked = MinesweeperRules.count_flagged(grid_data)
	set_counters([
		{"value": "%d/%d" % [marked, total_minas], "label": "MINES_FLAGS"},
		{"value": "%03d" % game_timer.get_time(), "label": "SCORE_TIME"},
	])

func _on_cell_clicked(r: int, c: int) -> void:
	if game_over or game_won: return
	var cell: Dictionary = grid_data.get_cell(r, c)
	_origin = Vector2i(r, c)

	if is_flag_mode:
		_toggle_flag(r, c)
		return

	if cell["is_flagged"]:
		set_status(tr("MINES_BLOCKED"))
		return
	
	if first_click:
		first_click = false
		MinesweeperRules.generate_mines(grid_data, r, c, total_minas)
		game_timer.start()
		
	if cell["is_mine"]:
		_trigger_game_over(r, c)
		return
		
	MinesweeperRules.reveal_cell(grid_data, r, c)
	if AudioManager:
		AudioManager.play_piece_place()
	_sync_revealed_3d()
	_progress()
	_check_win_condition()

func _toggle_flag(r: int, c: int) -> void:
	var cell: Dictionary = grid_data.get_cell(r, c)
	if game_over or game_won or cell["is_revealed"]:
		return
	_origin = Vector2i(r, c)
	cell["is_flagged"] = not cell["is_flagged"]
	if AudioManager:
		AudioManager.play_flag()
	_update_flag_3d(r, c, cell["is_flagged"])
	_update_header_mines()
	_progress()
	_check_win_condition()


func _update_flag_3d(r: int, c: int, is_flagged: bool, wait := 0.0) -> void:
	var pos := Vector2i(r, c)
	if is_flagged:
		if not flags_3d.has(pos):
			flags_3d[pos] = tray.plant_flag(flags_root, r, c, wait)
	elif flags_3d.has(pos):
		tray.pull_flag(flags_3d[pos])
		flags_3d.erase(pos)

## Poe na mesa o que o tabuleiro ja revelou: o tom da casa aberta e, onde ha
## minas em volta, o algarismo.
##
## Casa aberta agora e `REVEALED`. Antes a casa vazia recebia `LAST_MOVE`, que
## ganha o anel de aviso: o alastramento do primeiro clique abre dezenas delas
## de uma vez, e a tela enchia de aneis acesos que nao queriam dizer nada.
## `HIGHLIGHT` na casa numerada tinha o problema oposto -- destacava sem
## informar, porque o numero nunca era desenhado.
func _sync_revealed_3d() -> void:
	for r in range(grid_data.rows):
		for c in range(grid_data.cols):
			var cell: Dictionary = grid_data.get_cell(r, c)
			if not cell["is_revealed"]:
				continue
			board_3d.stage_cell_state(r, c, Board3D.CellState.REVEALED)
			_mostrar_numero(r, c, int(cell["adjacent_mines"]))
			tray.open(r, c, tray.ripple(_origin, Vector2i(r, c)))
	board_3d.commit_states()


## Desenha (ou apaga) o algarismo de uma casa aberta.
##
## O algarismo fica no fundo e aparece quando a tecla afunda. Casa com zero minas em volta nao
## mostra nada -- e o que separa visualmente a regiao limpa do resto.
func _mostrar_numero(r: int, c: int, count: int) -> void:
	var pos := Vector2i(r, c)
	if numbers_grid != null:
		if count <= 0:
			numbers_grid.remove(pos)
		elif not numbers_grid.has(pos):
			# A tira e "1 2 3 4 5 6 7 8": a celula do algarismo n e n - 1.
			numbers_grid.place(pos,
				board_3d.get_cell_position_3d(r, c, NUMBER_Y),
				clampi(count, 1, 8) - 1)
		return
	if count <= 0:
		if numbers_3d.has(pos):
			numbers_3d[pos].queue_free()
			numbers_3d.erase(pos)
		return
	if numbers_3d.has(pos):
		return
	var rotulo := Label3D.new()
	rotulo.text = str(count)
	rotulo.font_size = 96
	rotulo.pixel_size = 0.0045
	rotulo.outline_size = 20
	rotulo.outline_modulate = Color(0.04, 0.05, 0.07, 0.9)
	rotulo.modulate = NUMBER_COLORS[clampi(count, 1, NUMBER_COLORS.size() - 1)]
	rotulo.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	rotulo.no_depth_test = false
	rotulo.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	rotulo.position = board_3d.get_cell_position_3d(r, c, NUMBER_Y)
	numbers_root.add_child(rotulo)
	numbers_3d[pos] = rotulo

func _trigger_game_over(hit_r: int, hit_c: int) -> void:
	game_timer.stop()
	_end_controls()
	var hit := Vector2i(hit_r, hit_c)
	tray.mark_hit(hit_r, hit_c)
	# A mina tocada estoura primeiro; as outras aparecem em onda a partir dela.
	for r in range(grid_data.rows):
		for c in range(grid_data.cols):
			var cell: Dictionary = grid_data.get_cell(r, c)
			var pos := Vector2i(r, c)
			var wait := 0.0 if pos == hit else 0.25 + tray.ripple(hit, pos) * 1.4
			if cell["is_flagged"]:
				if not cell["is_mine"]:
					_ending = maxf(_ending, wait)
					_mark_error(r, c, "×", wait)
			elif cell["is_mine"]:
				_ending = maxf(_ending, wait)
				tray.open(r, c, wait)
				tray.show_mine(mines_root, r, c, wait)
	board_3d.set_cell_state(hit_r, hit_c, Board3D.CellState.INVALID)
	if not Quality3D.reduced_motion():
		Explosion3D.burst(mines_root, board_3d.get_cell_position_3d(hit_r, hit_c, Tray.TOP),
			Vector3(CELL, CELL * 0.5, CELL) * 0.5)
	finish_game(tr("MINESWEEPER_BOOM"), false, {"time": float(game_timer.get_time())})


func _check_win_condition() -> void:
	if MinesweeperRules.check_win(grid_data):
		game_won = true
		game_timer.stop()
		_end_controls()
		_flag_remaining()
		# O tempo e o que o Campo Minado tem de recorde: alimenta o placar
		# LB_MINESWEEPER_TIME e a conquista de vitoria rapida.
		finish_game(tr("MINESWEEPER_WIN") % game_timer.get_time(), true,
			{"time": float(game_timer.get_time())})


## Campo limpo: as minas que faltavam marcar ganham bandeira, em onda.
func _flag_remaining() -> void:
	for r in range(grid_data.rows):
		for c in range(grid_data.cols):
			var cell: Dictionary = grid_data.get_cell(r, c)
			if cell["is_mine"] and not cell["is_flagged"]:
				cell["is_flagged"] = true
				var wait := 0.2 + tray.ripple(_origin, Vector2i(r, c)) * 1.4
				_ending = maxf(_ending, wait)
				_update_flag_3d(r, c, true, wait)
	_pintar_placar()


## O cartão espera a última mina ou bandeira aparecer.
func _apresentar_resultado(message: String, player_won: bool, draw: bool, dupla: bool = false) -> void:
	btn_restart.show()
	var wait := maxf(0.0, _ending + RESULT_PAUSE + Tray.SINK_TIME - ResultPanel.ATRASO)
	if wait <= 0.0:
		super._apresentar_resultado(message, player_won, draw, dupla)
		return
	var round_id := _round_serial
	await get_tree().create_timer(wait).timeout
	if _same_round(round_id) and game_over:
		super._apresentar_resultado(message, player_won, draw, dupla)

func _on_btn_mode_pressed() -> void:
	_open_tapped()
	if game_over: return
	is_flag_mode = not is_flag_mode
	_update_mode()


func _choose_mode(flag: bool) -> void:
	if flag != is_flag_mode:
		_on_btn_mode_pressed()


## Pá e bandeira lado a lado, com a ferramenta na mão em âmbar.
func _update_mode() -> void:
	TableStyle.style_button(btn_mode, not is_flag_mode)
	TableStyle.style_button(btn_flag, is_flag_mode)
	for button: Button in [btn_mode, btn_flag]:
		button.add_theme_font_size_override("font_size", 28)
		for state in ["normal", "hover", "focus", "pressed"]:
			(button.get_theme_stylebox(state) as StyleBoxFlat).content_margin_left = 62


func _style_controls() -> void:
	TableStyle.style_button(btn_reset)
	TableStyle.style_button(btn_zoom)
	TableStyle.style_button(btn_restart as Button, true)
	TableGlyph.apply(btn_reset, TableGlyph.Kind.RESTART, tr("BTN_RESET"))
	btn_mode.draw.connect(_draw_tool.bind(btn_mode, TableGlyph.Kind.SHOVEL))
	btn_flag.draw.connect(_draw_tool.bind(btn_flag, TableGlyph.Kind.FLAG))
	$UI/ZoomHeader.color = TableStyle.ROOM
	$UI/ZoomFooter.color = TableStyle.ROOM


func _draw_tool(button: Button, kind: TableGlyph.Kind) -> void:
	TableGlyph.draw(button, kind, Rect2(18.0, button.size.y * 0.5 - 19.0, 38.0, 38.0),
		button.get_theme_color("font_color"))

func _on_btn_smiley_pressed() -> void:
	if not game_over and (not first_click or not flags_3d.is_empty()):
		_confirm_restart(restart_game)
		return
	restart_game()

func _progress() -> void:
	if first_click:
		set_status(tr("MINESWEEPER_START"))
	else:
		set_status(tr("MINES_PROGRESS") % [board_3d.revealed_count(), linhas * colunas - total_minas])

func _one_shot(time: float, action: Callable) -> Timer:
	var timer := Timer.new()
	timer.one_shot = true
	timer.wait_time = time
	timer.timeout.connect(action)
	add_child(timer)
	return timer


func _begin_press(r: int, c: int) -> void:
	_cancel_press()
	var second := _tapped_cell == Vector2i(r, c)
	if second:
		_tap_timer.stop()
		_tapped_cell = NO_CELL
	else:
		# Tocar em outra casa não é toque duplo: a anterior abre já.
		_open_tapped()
	if game_over or grid_data.get_cell(r, c)["is_revealed"]:
		return
	_second_tap = second
	_pressed_cell = Vector2i(r, c)
	_hold_timer.start()
	board_3d.set_cell_state(r, c, Board3D.CellState.SELECTED)
	if not grid_data.get_cell(r, c)["is_flagged"]:
		tray.press(r, c, true)

func _cancel_press() -> void:
	_hold_timer.stop()
	_second_tap = false
	if _pressed_cell.x >= 0:
		board_3d.set_cell_state(_pressed_cell.x, _pressed_cell.y, Board3D.CellState.NORMAL)
		tray.press(_pressed_cell.x, _pressed_cell.y, false)
		_pressed_cell = NO_CELL

func _release_press(r: int, c: int) -> void:
	var same := _pressed_cell == Vector2i(r, c)
	var second := _second_tap
	_cancel_press()
	if not same:
		return
	if is_flag_mode or second:
		_toggle_flag(r, c)
		return
	_tapped_cell = Vector2i(r, c)
	_tap_timer.start()
	# A tecla fica presa durante a espera: o toque já respondeu.
	if not grid_data.get_cell(r, c)["is_flagged"]:
		tray.press(r, c, true)


func _on_hold() -> void:
	var cell := _pressed_cell
	_cancel_press()
	if cell != NO_CELL:
		_toggle_flag(cell.x, cell.y)
		WalletService.vibrate()


func _open_tapped() -> void:
	_tap_timer.stop()
	var cell := _tapped_cell
	_tapped_cell = NO_CELL
	if cell != NO_CELL:
		_on_cell_clicked(cell.x, cell.y)


func _input(event: InputEvent) -> void:
	if _pressed_cell.x < 0:
		return
	if event is InputEventScreenTouch and event.canceled:
		_cancel_press()
	elif event is InputEventMouseMotion or event is InputEventMouseButton:
		var camera := get_viewport().get_camera_3d()
		var point = Plane(Vector3.UP, Tray.TOP).intersects_ray(
			camera.project_ray_origin(event.position), camera.project_ray_normal(event.position))
		if point == null or board_3d.world_to_cell(point) != _pressed_cell:
			_cancel_press()

func _end_controls() -> void:
	mode_box.hide()
	btn_reset.hide()
	btn_zoom.hide()
	game_shell.level_label.hide()
	_zoom = 0
	_frame_field()
	_arrange_room()

func _add_review() -> void:
	if result_panel:
		var review := UIKit.botao(tr("MINES_REVIEW"), UIKit.FONTE_CORPO)
		review.name = "ReviewField"
		UIKit.conectar_toque(review, result_panel.dismiss)
		result_panel._btn_menu.get_parent().get_parent().add_child(review)

## Bandeira fincada onde não havia mina: a marca cobre a flâmula.
func _mark_error(r: int, c: int, symbol: String, wait := 0.0) -> void:
	board_3d.set_cell_state(r, c, Board3D.CellState.INVALID)
	var mark := Label3D.new()
	mark.text = symbol
	mark.font_size = 160
	mark.pixel_size = 0.006
	mark.outline_size = 36
	mark.outline_modulate = TableStyle.DARK
	mark.modulate = TableStyle.CREAM
	mark.rotation_degrees.x = -70
	mark.position = board_3d.get_cell_position_3d(r, c, Tray.TOP + 0.55)
	mines_root.add_child(mark)
	if wait > 0.0 and not Quality3D.reduced_motion():
		mark.hide()
		mark.create_tween().tween_callback(mark.show).set_delay(wait)

## Coluna da placa de estado em paisagem.
const PLATE_COLUMN := 260.0


# Em paisagem os controles ficam de um lado do campo e a placa do outro.
func _layout_mobile_bands() -> void:
	var controls: BoxContainer = $UI/Controls
	var viewport_size := get_viewport_rect().size
	controls.vertical = viewport_size.x > viewport_size.y
	$UI/Controls/Mode.vertical = controls.vertical
	super._layout_mobile_bands()
	var lines: Control = $GameShell/VBoxContainer
	for line: Label in lines.find_children("*", "Label", false):
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if controls.vertical else TextServer.AUTOWRAP_OFF
	if controls.vertical and mobile_hud_metrics:
		var top := mobile_hud_metrics.chrome_rect.end.y
		controls.size = controls.get_combined_minimum_size()
		controls.position = Vector2(viewport_size.x - controls.size.x - 16,
			top + (viewport_size.y - top - controls.size.y) * 0.5)
		lines.position = Vector2(24.0, top + 28.0)
		lines.size = Vector2(PLATE_COLUMN - 24.0, 0.0)


## Em paisagem não há faixa no rodapé: o tampo desce até o fim da tela.
func _arrange_room() -> void:
	super._arrange_room()
	if room != null and is_inside_tree() and $UI/Controls.vertical:
		var area := get_mobile_hud_metrics().content_rect
		area.end.y = get_viewport_rect().size.y
		room.arrange(area)

func measure_hud_bands() -> Vector2:
	$UI/ZoomHeader.hide()
	$UI/ZoomFooter.hide()
	var bands := super.measure_hud_bands()
	if $UI/Controls.vertical and mobile_hud_metrics:
		bands = Vector2(mobile_hud_metrics.chrome_rect.end.y + HUD_GAP, HUD_GAP + 12.0)
	if _zoom:
		var area := get_viewport_rect().size
		$UI/ZoomHeader.size = Vector2(area.x, bands.x)
		$UI/ZoomHeader.show()
		$UI/ZoomFooter.position.y = area.y - bands.y
		$UI/ZoomFooter.size = Vector2(area.x, bands.y)
		$UI/ZoomFooter.show()
	return bands

var _zoom := 0

func _zoom_next() -> void:
	_zoom = (_zoom + 1) % 3
	_frame_field()

func _frame_field() -> void:
	var field := board_3d.content_size()
	var center := Vector3.ZERO
	btn_zoom.text = ["+", "↓", "-"][_zoom]
	if _zoom:
		center.z = field.y * (-0.21 if _zoom == 1 else 0.21)
		field.y *= 0.58
	fit_table(field, center)

# Reservar as duas colunas mantém o campo no centro também na ampliação.
func _apply_fit() -> void:
	if env_3d == null or _fit_size == Vector2.ZERO:
		return
	var bands := measure_hud_bands()
	var area := get_viewport_rect().size
	var frame := _fit_size
	if $UI/Controls.vertical:
		var reserved := maxf($UI/Controls.size.x, PLATE_COLUMN) + 32.0
		frame.x *= area.x / maxf(area.x - reserved * 2.0, 1.0)
	# Em retrato, o campo que a largura já limita não ganha nada com a ampliação.
	var by_width: bool = not $UI/Controls.vertical and \
		_fit_size.y * sin(deg_to_rad(env_3d.theme.camera_tilt)) / (area.y - bands.x - bands.y) <= _fit_size.x / area.x
	if mode_box.visible:
		btn_zoom.visible = _zoom > 0 or not by_width
		room.room_share = 0.22 if by_width or $UI/Controls.vertical else 0.12
		_arrange_room()
	env_3d.set_safe_area(bands.x, bands.y)
	env_3d.frame_content(frame, _fit_center, _fit_max_tilt)
