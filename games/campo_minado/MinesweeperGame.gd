extends BaseGame

## MinesweeperGame: Campo Minado 3D com Teclas Mecânicas Táteis, Pinos de Bandeira e Minas Explosivas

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
## pedir a de ardosia: a primeira partida sempre remonta.
var _campo_montado: bool = false

@onready var game_shell: GameShell = $GameShell
@onready var game_timer: GameTimer = game_shell.timer
@onready var board_3d: Board3D = $Board3D
@onready var flags_root: Node3D = $FlagsRoot
@onready var btn_mode: Button = $UI/Controls/BtnMode
@onready var btn_reset: Button = $UI/Controls/BtnReset
var _pressed_cell := Vector2i(-1, -1)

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

## Icones gerados da mina e da bandeira. `null` = peao de rubi e casa tingida.
var _mine_tex: Texture2D = null
var _flag_tex: Texture2D = null

## Minas reveladas no fim da partida (so quando ha `mina.png`).
var mines_root: Node3D = null

func _ready() -> void:
	env_3d = $TabletopEnvironment3D
	status_label = game_shell.status_label
	btn_restart = game_shell.btn_restart
	game_shell.restart_requested.connect(_on_btn_smiley_pressed)
	game_timer.time_changed.connect(func(_sec: int): _pintar_placar())
	# O toque entra pelo proprio tabuleiro: a casa tocada e a casa desenhada.
	# A grade 2D de botoes que ficava aqui era plana e ancorada no centro da
	# tela, e nao coincidia com o tabuleiro em perspectiva.
	board_3d.cell_clicked.connect(_begin_press)
	board_3d.cell_released.connect(_release_press)
	get_window().focus_exited.connect(_cancel_press)
	$GameShell/ActionRail.hide()
	$GameShell/ActionRail.set_meta("collapse_when_hidden", true)
	env_3d.camera.margin = 1.025
	_add_review.call_deferred()

	# Ardosia e um tabuleiro, nao mesa de carteado: sem tema proprio a cena herda
	# o `casino_green`, cujo teto de inclinacao de camera e 56 graus para a face
	# da carta nao achatar. Em retrato quem manda e a largura, e esse teto deixava
	# o tabuleiro menor do que a tela comporta.
	var stone := GameTheme3D.stone_gallery()
	stone.camera_tilt = 87.0
	stone.camera_max_tilt = 89.0
	env_3d.apply_theme(stone)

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
	if numbers_grid != null:
		numbers_grid.queue_free()
		numbers_grid = null
		_load_art()


## A arte do Gemini entra por aqui e so por aqui: cada peca tem o seu caminho
## procedural de reserva, e a cena nao muda quando o arquivo nao existe.
func _load_art() -> void:
	_mine_tex = AssetCatalog.get_game_art("campo_minado", "mina")
	_flag_tex = AssetCatalog.get_game_art("campo_minado", "bandeira")
	var tira: Texture2D = AssetCatalog.get_game_art("campo_minado", "numeros")
	if tira != null:
		numbers_grid = DecalGrid3D.new()
		numbers_grid.name = "NumbersGrid"
		add_child(numbers_grid)
		numbers_grid.setup(tira, 4, 2, board_3d.cell_size * 0.78, linhas * colunas)


## Um icone deitado sobre a casa: `Sprite3D` sem billboard, porque billboard
## ficaria de pe em relacao a camera inclinada e sairia da casa.
func _icone_deitado(tex: Texture2D, r: int, c: int, lado: float) -> Sprite3D:
	var sprite := Sprite3D.new()
	sprite.texture = tex
	sprite.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.shaded = false
	sprite.pixel_size = lado / float(maxi(tex.get_width(), 1))
	sprite.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	sprite.position = board_3d.get_cell_position_3d(r, c, Tokens3D.TILE_THICKNESS + 0.03)
	return sprite

func _start_new_game() -> void:
	var degrau := DifficultyManager.get_level(game_id)
	total_minas = MinesweeperRules.minas_do_degrau(degrau)
	var dims := MinesweeperRules.dimensoes_do_degrau(degrau)
	if not _campo_montado or dims.x != linhas or dims.y != colunas:
		_montar_campo(dims.x, dims.y)
	_zoom = 0
	_frame_field()
	first_click = true
	game_over = false
	game_won = false
	game_timer.reset()
	game_timer.stop()
	_pintar_placar()
	_cancel_press()
	btn_restart.hide()
	btn_reset.text = tr("BTN_RESET")
	btn_mode.show()
	is_flag_mode = false
	_update_mode()
	set_status(tr("MINESWEEPER_START") + difficulty_suffix())
	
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
	
	if is_flag_mode:
		if not cell["is_revealed"]:
			cell["is_flagged"] = not cell["is_flagged"]
			if AudioManager:
				AudioManager.play_flag()
			_update_flag_3d(r, c, cell["is_flagged"])
			_update_header_mines()
			_progress()
			_check_win_condition()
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

func _update_flag_3d(r: int, c: int, is_flagged: bool) -> void:
	var pos := Vector2i(r, c)
	if is_flagged:
		var flag: Node3D
		if _flag_tex != null:
			flag = _icone_deitado(_flag_tex, r, c, board_3d.cell_size * 0.82)
		else:
			flag = preload("res://shared/3d/Token3D.tscn").instantiate()
			flag.token_type = "pawn"
			flag.material_name = "ruby"
			flag.position = board_3d.get_cell_position_3d(r, c, 0.15)
		flags_root.add_child(flag)
		flags_3d[pos] = flag
	else:
		if flags_3d.has(pos):
			flags_3d[pos].queue_free()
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
	board_3d.commit_states()


## Desenha (ou apaga) o algarismo de uma casa aberta.
##
## `Label3D` deitado sobre a casa, com contorno preto: a leitura tem de sair a
## meio metro do rosto, num quadrado de ~63 px. Casa com zero minas em volta nao
## mostra nada -- e o que separa visualmente a regiao limpa do resto.
func _mostrar_numero(r: int, c: int, count: int) -> void:
	var pos := Vector2i(r, c)
	if numbers_grid != null:
		if count <= 0:
			numbers_grid.remove(pos)
		elif not numbers_grid.has(pos):
			# A tira e "1 2 3 4 5 6 7 8": a celula do algarismo n e n - 1.
			numbers_grid.place(pos,
				board_3d.get_cell_position_3d(r, c, Tokens3D.TILE_THICKNESS + 0.01),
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
	rotulo.position = board_3d.get_cell_position_3d(r, c, Tokens3D.TILE_THICKNESS + 0.03)
	numbers_root.add_child(rotulo)
	numbers_3d[pos] = rotulo

func _trigger_game_over(hit_r: int, hit_c: int) -> void:
	game_timer.stop()
	_end_controls()
	finish_game(tr("MINESWEEPER_BOOM"), false, {"time": float(game_timer.get_time())})
	
	for r in range(grid_data.rows):
		for c in range(grid_data.cols):
			var cell: Dictionary = grid_data.get_cell(r, c)
			if cell["is_flagged"]:
				if cell["is_mine"]:
					board_3d.set_cell_state(r, c, Board3D.CellState.VALID)
				else:
					_mark_error(r, c, "×")
			elif cell["is_mine"]:
				if r == hit_r and c == hit_c:
					_mark_error(r, c, "!")
				elif not _mine_tex:
					board_3d.set_cell_state(r, c, Board3D.CellState.HIGHLIGHT)
				# A mina em si so aparece quando a arte existe; sem ela a casa
				# tingida de vermelho ja diz onde estava.
				if _mine_tex != null and mines_root != null:
					mines_root.add_child(_icone_deitado(_mine_tex, r, c, board_3d.cell_size * 0.84))


func _check_win_condition() -> void:
	if MinesweeperRules.check_win(grid_data):
		game_won = true
		game_timer.stop()
		_end_controls()
		# O tempo e o que o Campo Minado tem de recorde: alimenta o placar
		# LB_MINESWEEPER_TIME e a conquista de vitoria rapida.
		finish_game(tr("MINESWEEPER_WIN") % game_timer.get_time(), true,
			{"time": float(game_timer.get_time())})

func _on_btn_mode_pressed() -> void:
	if game_over: return
	is_flag_mode = not is_flag_mode
	_update_mode()

func _update_mode() -> void:
	if is_flag_mode:
		btn_mode.text = tr("MINESWEEPER_MODE_FLAG")
		btn_mode.self_modulate = Color(0.95, 0.4, 0.4)
	else:
		btn_mode.text = tr("MINESWEEPER_MODE_DIG")
		btn_mode.self_modulate = Color(0.4, 0.7, 0.95)

func _on_btn_smiley_pressed() -> void:
	if not game_over and (not first_click or not flags_3d.is_empty()):
		_confirm_restart(restart_game)
		return
	restart_game()

func _progress() -> void:
	if first_click:
		set_status(tr("MINESWEEPER_START") + difficulty_suffix())
	else:
		set_status(tr("MINES_PROGRESS") % [board_3d.revealed_count(), linhas * colunas - total_minas])

func _begin_press(r: int, c: int) -> void:
	_cancel_press()
	if game_over or grid_data.get_cell(r, c)["is_revealed"]:
		return
	_pressed_cell = Vector2i(r, c)
	board_3d.set_cell_state(r, c, Board3D.CellState.SELECTED)

func _cancel_press() -> void:
	if _pressed_cell.x >= 0:
		board_3d.set_cell_state(_pressed_cell.x, _pressed_cell.y, Board3D.CellState.NORMAL)
		_pressed_cell = Vector2i(-1, -1)

func _release_press(r: int, c: int) -> void:
	var same := _pressed_cell == Vector2i(r, c)
	_cancel_press()
	if same and board_3d.is_valid_cell(r, c):
		_on_cell_clicked(r, c)

func _input(event: InputEvent) -> void:
	if _pressed_cell.x < 0:
		return
	if event is InputEventScreenTouch and event.canceled:
		_cancel_press()
	elif event is InputEventMouseMotion or event is InputEventMouseButton:
		var camera := get_viewport().get_camera_3d()
		var point = Plane(Vector3.UP, Tokens3D.TILE_THICKNESS).intersects_ray(
			camera.project_ray_origin(event.position), camera.project_ray_normal(event.position))
		if point == null or board_3d.world_to_cell(point) != _pressed_cell:
			_cancel_press()

func _end_controls() -> void:
	_zoom = 0
	_frame_field()
	btn_mode.hide()
	btn_reset.text = tr("BTN_RESTART")

func _add_review() -> void:
	if result_panel:
		var review := UIKit.botao(tr("MINES_REVIEW"), UIKit.FONTE_CORPO)
		review.name = "ReviewField"
		UIKit.conectar_toque(review, result_panel.dismiss)
		result_panel._btn_menu.get_parent().get_parent().add_child(review)

func _mark_error(r: int, c: int, symbol: String) -> void:
	board_3d.set_cell_state(r, c, Board3D.CellState.INVALID)
	var mark := Label3D.new()
	mark.text = symbol
	mark.font_size = 112
	mark.pixel_size = 0.006
	mark.outline_size = 24
	mark.modulate = Color.ORANGE_RED
	mark.rotation_degrees.x = -90
	mark.position = board_3d.get_cell_position_3d(r, c, Tokens3D.TILE_THICKNESS + 0.09)
	mines_root.add_child(mark)

# Em paisagem os controles ficam ao lado do campo vertical.
func _layout_mobile_bands() -> void:
	var controls: BoxContainer = $UI/Controls
	var viewport_size := get_viewport_rect().size
	controls.vertical = viewport_size.x > viewport_size.y
	super._layout_mobile_bands()
	if controls.vertical and mobile_hud_metrics:
		var top := mobile_hud_metrics.chrome_rect.end.y
		controls.size = controls.get_combined_minimum_size()
		controls.position = Vector2(viewport_size.x - controls.size.x - 16,
			top + (viewport_size.y - top - controls.size.y) * 0.5)

func measure_hud_bands() -> Vector2:
	$UI/ZoomHeader.hide()
	$UI/ZoomFooter.hide()
	var bands := super.measure_hud_bands()
	if $UI/Controls.vertical and mobile_hud_metrics:
		bands.y = HUD_GAP + 12.0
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
	$UI/Controls/Zoom.text = ["+", "↓", "-"][_zoom]
	if _zoom:
		center.z = field.y * (-0.21 if _zoom == 1 else 0.21)
		field.y *= 0.58
	fit_table(field, center)

# Deslocar o centro óptico libera a coluna de botões também na ampliação.
func _apply_fit() -> void:
	if env_3d == null or _fit_size == Vector2.ZERO:
		return
	var bands := measure_hud_bands()
	var area := get_viewport_rect().size
	var frame := _fit_size
	var center := _fit_center
	if $UI/Controls.vertical:
		var reserved: float = $UI/Controls.size.x + 32.0
		var width := maxf(area.x - reserved, 1.0)
		var scale_px := minf(width / frame.x, (area.y - bands.x - bands.y) / frame.y)
		center.x += reserved * env_3d.camera.margin / (2.0 * maxf(scale_px, 1.0))
		frame.x *= area.x / width
	env_3d.set_safe_area(bands.x, bands.y)
	env_3d.frame_content(frame, center, _fit_max_tilt)
