extends BaseGame

## Os dois mapas usam a mesma orientação. O radar ganha a maior área
## de toque na batalha, e só a frota aparece durante a preparação.
const SeaBoard := preload("res://games/batalha_naval/SeaBoard.gd")
const NavalHUD := preload("res://games/batalha_naval/NavalHUD.gd")
const ShipBadge := preload("res://games/batalha_naval/ShipBadge.gd")
const NavalHull := preload("res://games/batalha_naval/NavalHull.gd")
const NavalAudio := preload("res://games/batalha_naval/NavalAudio.gd")
const NavalShot := preload("res://games/batalha_naval/NavalShot.gd")
const RADAR_CELL := 0.56
const FLEET_CELL := 0.40
const GRID := BattleshipRules.GRID_SIZE
const OFF := Vector2i(-1, -1)
const HULL_HEIGHT := 0.046
const TILT := 87.0

var player_grid: Grid2D
var ai_grid: Grid2D
var player_ships: Array = []
var ai_ships: Array = []
var is_player_turn: bool = true

## Em que ponto da partida estamos.
##
## Ate aqui nao havia ponto nenhum: `_start_new_game()` sorteava a frota do
## jogador junto com a da IA e a partida ja comecava com os cinco navios
## postos. Metade de uma batalha naval e esconder a frota onde o adversario nao
## procura -- sem a escolha, o jogador so aperta casas do mapa de cima.
##
## `ESPERANDO` so existe em rede: a frota daqui ja foi e a do outro ainda nao.
enum Fase { POSICIONANDO, BATALHA, ESPERANDO }
var fase: int = Fase.POSICIONANDO

## Partida com outro aparelho. Quem abriu a sala atira primeiro.
var em_rede: bool = false

## Sem rede so se joga contra a maquina. O cartao de quem ficou sozinho le isto
## para dizer o que vem depois.
var vs_ai: bool = true

## Um tiro esta no ar, ou o resultado dele ainda esta sendo mostrado.
var _tiro_em_curso: bool = false

## Qual navio de `BattleshipRules.SHIP_DEFS` esta na mao agora, e como ele deita.
var _navio_atual: int = 0
var _vertical: bool = false

## Preview da casa sob o dedo/ponteiro durante o posicionamento.
var _preview: Array = []

var _fantasma: NavalHull
var _fleet_ghost: Node3D

## O gesto de posicionar, do aperto ao soltar.
##
## Por um navio e um gesto de SOLTAR, e nao de apertar: e arrastando que se ve
## onde ele cai antes de largar. `_celula_aperto` guarda onde o dedo desceu e
## `_pegou_no_aperto` diz se aquele aperto recolheu um navio ja posto -- o par
## e o que separa o toque simples (recolhe e espera o segundo toque) do arrasto
## (recolhe, acompanha o dedo e larga onde ele subir).
var _celula_aperto := Vector2i(-1, -1)
var _pegou_no_aperto := false

## A ultima casa que o dedo/ponteiro visitou no mapa da frota.
##
## O Board3D so avisa quando a casa MUDA: depois de escolher outro navio -- pela
## ficha ou recolhendo um ja posto -- a previa some e so voltaria quando o dedo
## andasse para uma casa diferente. Guardando a casa, a previa do navio novo
## nasce onde o dedo ja esta.
var _ultima_casa := Vector2i(-1, -1)

var _hud := NavalHUD.new()
var _seat := TableSeat.new()
var _placa := PanelContainer.new()
var _lugar := Rect2()
var _faixas := Vector2.ZERO
var _conferencias := 0
var _wide := false
var _aiming := false
var _audio := NavalAudio.new()
var _grab_offset := Vector2i.ZERO
var _lifted: Dictionary = {}
var _pending_ship := -1
var _pending_vertical := false
var _blocked_mark := Label.new()
var _tray_index := -1
var _touch_index := -1
var _dragging_from_tray := false
var _response: Tween

@onready var setup_bar: VBoxContainer = $SetupBar
@onready var frota_bar: HBoxContainer = $SetupBar/Frota
@onready var btn_rotate: Button = $SetupBar/Botoes/BtnRotate
@onready var btn_random: Button = $SetupBar/Botoes/BtnRandom
@onready var btn_start: Button = $SetupBar/Botoes/BtnStart

## Uma ficha por navio de `SHIP_DEFS`, na ordem da lista. E o unico lugar onde
## o jogador ve a frota inteira de uma vez: o que ja esta na agua, o que esta
## na mao e o que falta -- e o tamanho de cada um, em quadradinhos, que e a
## informacao que ele realmente usa para escolher onde esconder.
var _fichas: Array[Button] = []
var _badges: Array[ShipBadge] = []

## Degrau de 1 a 10 do DifficultyManager. Vira a chance de a IA largar o mapa
## de densidade e sortear casa.
var ai_level: int = DifficultyManager.DEFAULT_LEVEL

## O que a IA sabe da frota do jogador -- so o que os proprios tiros contaram.
## Ela nunca le `player_grid`.
var ai_memoria: Dictionary = {}

@onready var radar_board: SeaBoard = $Board3D
@onready var fleet_board: SeaBoard = $FleetBoard
@onready var game_shell: GameShell = $GameShell
@onready var level_label: Label = game_shell.level_label

## Pinos e cascos de cada mapa, para limpar entre partidas.
var _radar_marks: Node3D
var _radar_wrecks: Node3D
var _fleet_marks: Node3D
var _fleet_hulls: Node3D
var _player_hull_nodes: Dictionary = {}   # indice do navio -> MeshInstance3D


func _ready() -> void:
	env_3d = $TabletopEnvironment3D
	status_label = game_shell.status_label
	btn_restart = game_shell.btn_restart
	game_shell.restart_requested.connect(_on_btn_restart_pressed)
	var sea_theme := GameTheme3D.steel_blue()
	sea_theme.camera_tilt = TILT
	sea_theme.camera_max_tilt = TILT
	sea_theme.glow_strength = 0.14
	sea_theme.room_felt = TableRoom.FELT_GREEN
	sea_theme.key_color = Color(1.0, 0.92, 0.79)
	sea_theme.fill_color = Color(0.94, 0.86, 0.76)
	sea_theme.ambient_color = Color(0.40, 0.35, 0.31)
	env_3d.apply_theme(sea_theme)
	env_3d.camera.fov = 20.0
	env_3d.camera.margin = 1.022
	# O cartão já oferece reinício. A barra só volta se ele for dispensado.
	var actions := game_shell.get_node("ActionRail")
	actions.set_meta("collapse_when_hidden", true)
	result_panel.dismissed.connect(func() -> void:
		if game_over:
			actions.show()
			_enquadrar_a_fase()
	)
	# A primeira medição da barra pode acontecer antes de a janela receber
	# a largura final. Reabre o espaço do título após o primeiro layout.
	var row := top_bar.get_node("Linha") as HBoxContainer
	row.add_theme_constant_override("separation", 8)
	row.get_node("BtnBack").custom_minimum_size.x = 124.0
	row.get_node("Placar").add_theme_constant_override("separation", 6)
	row.get_node("Titulo").show.call_deferred()
	_montar_cabecalho()
	radar_board.setup_board(GRID, GRID, RADAR_CELL, "ocean_radar")
	fleet_board.setup_board(GRID, GRID, FLEET_CELL, "ocean_radar")
	add_child(_hud)
	add_child(_audio)
	_blocked_mark.text = "×"
	_blocked_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blocked_mark.add_theme_color_override("font_outline_color", Color("901e19"))
	_blocked_mark.add_theme_constant_override("outline_size", 8)
	_blocked_mark.hide()
	add_child(_blocked_mark)
	_blocked_mark.set_anchors_preset(Control.PRESET_CENTER)
	env_3d.framing_changed.connect(_on_framed)
	get_viewport().size_changed.connect(_enquadrar_a_fase)

	_radar_marks = _child_root(radar_board, "Marks")
	_radar_wrecks = _child_root(radar_board, "Wrecks")
	_fleet_marks = _child_root(fleet_board, "Marks")
	_fleet_hulls = _child_root(fleet_board, "Hulls")
	_fleet_ghost = _child_root(fleet_board, "Ghost")

	_montar_fichas_da_frota()

	# Arrastar no radar corrige a mira antes de confirmar o disparo.
	radar_board.cell_clicked.connect(_begin_aim)
	radar_board.cell_hovered.connect(_aim)
	radar_board.cell_released.connect(_release_aim)
	radar_board.picker.mouse_exited.connect(func() -> void:
		if not _aiming:
			_clear_aim()
	)
	fleet_board.cell_clicked.connect(_on_fleet_cell_clicked)
	fleet_board.cell_hovered.connect(_on_fleet_cell_hovered)
	fleet_board.cell_released.connect(_on_fleet_cell_released)
	fleet_board.picker.mouse_exited.connect(func() -> void:
		if _celula_aperto == OFF and not _dragging_from_tray:
			_clear_preview()
	)
	get_window().focus_exited.connect(_cancel_gesture)
	_start_new_game()
	# A preparação já faz parte da partida. BaseGame anuncia cada reinício.
	begin_match("online" if em_rede else "solo")


## O adversário senta à esquerda, no salão, e a placa de estado fica ao lado
## dele. Os rótulos continuam os do GameShell; só mudam de moldura.
func _montar_cabecalho() -> void:
	_seat.name = "Rival"
	_seat.custom_minimum_size = Vector2.ZERO
	add_child(_seat)
	move_child(_seat, game_shell.get_index())
	_placa.name = "Estado"
	_placa.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := TableStyle.plate()
	style.set_content_margin_all(10)
	_placa.add_theme_stylebox_override("panel", style)
	add_child(_placa)
	move_child(_placa, game_shell.get_index())
	var linhas := VBoxContainer.new()
	linhas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	linhas.add_theme_constant_override("separation", 2)
	_placa.add_child(linhas)
	for label: Label in [level_label, status_label]:
		label.reparent(linhas, false)
		label.add_theme_constant_override("outline_size", 0)
		label.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	level_label.add_theme_color_override("font_color", TableStyle.GOLD)
	status_label.add_theme_color_override("font_color", TableStyle.CREAM)
	game_shell.get_node("VBoxContainer").hide()
	_placa.resized.connect(_centrar_placa)
	frota_bar.draw.connect(func() -> void:
		frota_bar.draw_style_box(NavalHUD.case_style(), Rect2(Vector2.ZERO, frota_bar.size).grow(7.0))
	)


## Devolve se o cabeçalho mudou de lugar: a barra de cima ganha altura quando o
## título quebra, e aí a mesa precisa ser medida outra vez.
func _arrumar_cabecalho() -> bool:
	var area := get_mobile_hud_metrics().content_rect
	var alto := 132.0 if area.size.x > area.size.y or fase == Fase.BATALHA else 172.0
	var lugar := Rect2(area.position + Vector2(16, 2), Vector2(alto - 6.0, alto))
	var mudou := lugar != _lugar
	_lugar = lugar
	_seat.position = lugar.position
	_seat.size = lugar.size
	_placa.custom_minimum_size.x = minf(560.0, area.end.x - lugar.end.x - 30.0)
	_placa.reset_size()
	_centrar_placa()
	if room:
		var chao := area.size.y if _has_bottom_controls() else get_viewport_rect().size.y - area.position.y
		room.room_share = clampf((alto + 2.0) / (chao * 0.90), 0.12, 0.34)
	return mudou


func _centrar_placa() -> void:
	_placa.position = Vector2(_seat.position.x + _seat.size.x + 14.0,
		_seat.position.y + maxf(0.0, (_seat.size.y - _placa.size.y) * 0.5))


func _sentar_adversario() -> void:
	_seat.persona = (1 + (ai_level - 1) * 4 / DifficultyManager.MAX_LEVEL) as TableSeat.Persona
	_seat.title = net_opponent_name() if em_rede else ["Yumi", "Léo", "Clara", "Raul"][_seat.persona - 1]
	_seat.winner = false
	_seat.active = false
	_seat.play(TableSeat.Kind.REST)


func _enquadrar_a_fase() -> void:
	_arrumar_cabecalho()
	_faixas = Vector2.ZERO
	_conferencias = 6
	set_process(true)
	var setup := fase != Fase.BATALHA
	radar_board.visible = not setup
	_hud.visible = not setup
	if setup:
		var screen := get_viewport_rect().size
		var side := setup_bar.visible and screen.x >= 920 and screen.x > screen.y
		var buttons := $SetupBar/Botoes as BoxContainer
		buttons.vertical = side
		setup_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		setup_bar.alignment = BoxContainer.ALIGNMENT_CENTER
		for strip: Control in [buttons, frota_bar]:
			strip.size_flags_horizontal = Control.SIZE_SHRINK_END if side else Control.SIZE_FILL
			strip.custom_minimum_size.x = 380 if side else 0
		register_mobile_band(setup_bar, &"content" if side else &"bottom", 12)
		fleet_board.scale = Vector3.ONE
		var area_setup := fleet_board.content_size()
		if side:
			area_setup.x *= screen.x / (screen.x - 436)
		fleet_board.position = Vector3.LEFT * (area_setup.x - fleet_board.content_size().x) * 0.5
		fit_table(area_setup, Vector3.ZERO, TILT)
		return

	var viewport := get_viewport_rect().size
	var bands := measure_hud_bands()
	var available := maxf(viewport.y - bands.x - bands.y, viewport.y * 0.35)
	_wide = viewport.x > available * 1.06
	var radar := radar_board.content_size().x
	var columns := viewport.x / available > 2.0
	var allied := radar * (0.94 if columns else (0.65 if _wide else 0.47))
	fleet_board.scale = Vector3.ONE * allied / fleet_board.content_size().x
	# Converte a altura das legendas em unidades da mesa antes de enquadrar.
	var header := _hud.caption_height()
	var area: Vector2
	if _wide:
		var width := radar + 0.32 + allied + (radar * 0.57 if columns else 0.0)
		var gap := header / maxf(1.0, minf(viewport.x / width, (available - header) / radar))
		area = Vector2(width, radar + gap)
		radar_board.position = Vector3((radar - area.x) * 0.5, 0, gap * 0.5)
		fleet_board.position = Vector3(radar + 0.32 + (allied - width) * 0.5, 0, gap + (allied - area.y) * 0.5)
	else:
		var gap := header / maxf(1.0, minf(viewport.x / radar, (available - 2 * header) / (radar + allied)))
		area = Vector2(radar, radar + allied + gap * 2.0)
		radar_board.position = Vector3(0, 0, -allied * 0.5)
		fleet_board.position = Vector3((allied - radar) * 0.5, 0, (area.y - allied) * 0.5)
	fit_table(area, Vector3.ZERO, TILT)


## Os contêineres só terminam de se arrumar alguns quadros depois. Confere as
## faixas por pouco tempo e reenquadra se a primeira medida saiu velha.
func _process(_delta: float) -> void:
	_conferencias -= 1
	if _conferencias <= 0:
		set_process(false)
	var faixas := measure_hud_bands()
	if not faixas.is_equal_approx(_faixas):
		_faixas = faixas
		_apply_fit()


func _on_framed(_area: Vector2) -> void:
	fleet_board.align_water()
	if radar_board.visible:
		radar_board.align_water()
		_hud.arrange(env_3d.camera, radar_board, fleet_board, _wide)
	if _arrumar_cabecalho():
		_enquadrar_a_fase.call_deferred()


func _child_root(parent: Node3D, name_: String) -> Node3D:
	var node := Node3D.new()
	node.name = name_
	parent.add_child(node)
	return node


func _start_new_game() -> void:
	game_shell.get_node("ActionRail").hide()
	if _response:
		_response.kill()
	_audio.stop()
	_hud.reset()
	_aiming = false
	_vertical = false
	_end_drag()
	for board in [fleet_board, radar_board]:
		board.aim(OFF)
		board.mark_last(OFF)
	game_over = false
	em_rede = net_active()
	_tiro_em_curso = false
	is_player_turn = true
	btn_restart.hide()

	player_grid = Grid2D.new(GRID, GRID, 0)
	ai_grid = Grid2D.new(GRID, GRID, 0)
	player_ships = []
	# Em rede a frota de la chega quando o outro terminar de posicionar.
	ai_ships = []
	if not em_rede:
		ai_ships = BattleshipRules.place_all_ships_random(ai_grid)
	ai_level = DifficultyManager.get_level(game_id)
	ai_memoria = BattleshipAI.nova_memoria()
	_sentar_adversario()

	for root in [_radar_marks, _radar_wrecks, _fleet_marks, _fleet_hulls]:
		for c in root.get_children():
			c.queue_free()
	_player_hull_nodes.clear()

	radar_board.clear_states()
	fleet_board.clear_states()

	fase = Fase.POSICIONANDO
	_navio_atual = 0
	_preview = []
	_ultima_casa = OFF
	_limpar_fantasma()
	setup_bar.visible = true
	_anunciar_posicionamento()
	_enquadrar_a_fase()


# ---------------------------------------------------------------------------
# Desenho
# ---------------------------------------------------------------------------

## Geometria do casco a partir das casas que o navio ocupa.
## Devolve `{size, center}` em coordenadas locais do tabuleiro.
func _hull_geometry(board: Board3D, ship: Dictionary) -> Dictionary:
	var cells: Array = ship["cells"]
	var primeira: Vector2i = cells[0]
	var ultima: Vector2i = cells[cells.size() - 1]
	var is_vert: bool = primeira.x != ultima.x
	var cell := board.cell_size
	var ao_longo: float = float(cells.size()) * cell * 0.92
	var atraves := cell * 0.8
	var a := board.get_cell_position_3d(primeira.x, primeira.y, 0.0)
	var b := board.get_cell_position_3d(ultima.x, ultima.y, 0.0)
	var center := (a + b) * 0.5
	var height: float = HULL_HEIGHT * (cell / RADAR_CELL)
	center.y = Tokens3D.TILE_THICKNESS + 0.006
	return {
		"size": Vector3(atraves if is_vert else ao_longo, height, ao_longo if is_vert else atraves),
		"center": center,
		"length": ao_longo,
		"cell": cell,
		"height": height,
		# O casco e modelado com a proa em +X; navio vertical no tabuleiro so
		# precisa girar 90 graus em Y.
		"yaw": PI * 0.5 if is_vert else 0.0,
	}


func _render_player_hull(ship: Dictionary, index: int, stagger := false) -> void:
	var hull := NavalHull.new()
	hull.configure(_hull_geometry(fleet_board, ship), ship["name"])
	_fleet_hulls.add_child(hull)
	_player_hull_nodes[index] = hull
	hull.launch(index * 0.055 if stagger else 0.0)


func _sink(board: Board3D, ship: Dictionary) -> void:
	var geo := _hull_geometry(board, ship)
	var wreck: NavalHull
	if board == radar_board:
		wreck = NavalHull.new()
		wreck.configure(geo, ship["name"])
		_radar_wrecks.add_child(wreck)
	else:
		wreck = _player_hull_nodes[player_ships.find(ship)]
	wreck.impact(true)
	if not Quality3D.reduced_motion():
		Explosion3D.burst(wreck.get_parent(), geo["center"], geo["size"] * 0.5)


func _update_fleet_status_labels() -> void:
	level_label.text = DifficultyManager.label_for(game_id)
	if em_rede:
		var outro_pronto := fase == Fase.POSICIONANDO and not ai_ships.is_empty()
		level_label.text = tr("BATTLESHIP_THEY_READY" if outro_pronto else "NET_MODE_LABEL") % net_opponent_name()
	if fase != Fase.BATALHA:
		set_counter("%d/5" % player_ships.size(), "BATTLESHIP_PLACED")
		return
	var ai_sunk := BattleshipRules.count_sunk_ships(ai_ships)
	var player_sunk := BattleshipRules.count_sunk_ships(player_ships)
	set_duel_score("%d/5" % ai_sunk, "%d/5" % player_sunk, "SCORE_SUNK", "SCORE_LOST")


# ---------------------------------------------------------------------------
# Posicionamento da frota
# ---------------------------------------------------------------------------

## O navio que esta na mao agora, ou `{}` quando os cinco ja estao na agua.
func _def_do_navio_atual() -> Dictionary:
	if _navio_atual < 0 or _navio_atual >= BattleshipRules.SHIP_DEFS.size():
		return {}
	return BattleshipRules.SHIP_DEFS[_navio_atual]


## As casas que o navio da mao ocuparia se o dedo largasse em (r, c).
func _casas_da_previa(r: int, c: int) -> Array:
	var def := _def_do_navio_atual()
	if def.is_empty():
		return []
	var tamanho := int(def["size"])
	if not player_grid.is_valid(r, c):
		return []
	var ancora := BattleshipRules.anchor_for(r + _grab_offset.x, c + _grab_offset.y, tamanho, _vertical)
	return BattleshipRules.cells_for(ancora.x, ancora.y, tamanho, _vertical)


## Acende no mapa da frota onde o navio vai cair: verde se cabe, vermelho se
## nao. Sem isto o jogador so descobre a posicao depois de o casco aparecer.
func _mostrar_previa(r: int, c: int) -> void:
	var casas := _casas_da_previa(r, c)
	if casas == _preview:
		return
	fleet_board.clear_states()
	if casas.is_empty():
		_clear_preview()
		return
	var cabe := BattleshipRules.can_place(player_grid, casas)
	_blocked_mark.hide()
	if not cabe:
		for cell: Vector2i in casas:
			if player_grid.get_cell(cell.x, cell.y) != 0:
				var point := fleet_board.get_cell_position_3d(cell.x, cell.y)
				_blocked_mark.add_theme_font_size_override("font_size", int(get_viewport_rect().size.y * 0.048))
				_blocked_mark.reset_size()
				_blocked_mark.position = env_3d.camera.unproject_position(fleet_board.to_global(point)) - _blocked_mark.size * 0.5
				_blocked_mark.show()
				break
	fleet_board.set_cells_state(casas,
		Board3D.CellState.VALID if cabe else Board3D.CellState.INVALID)
	# A malha acompanha o dedo. Só a seleção ou o giro trocam a geometria.
	if is_instance_valid(_fantasma):
		_fantasma.position = _hull_geometry(fleet_board, {"cells": casas})["center"]
		_fantasma.preview_color(cabe)
	else:
		_desenhar_fantasma(casas, cabe)
	_preview = casas


func _clear_preview() -> void:
	_blocked_mark.hide()
	_preview = []
	_ultima_casa = OFF
	fleet_board.clear_states()
	_limpar_fantasma()


## Prévia da peça escolhida, com a mesma forma e orientação do navio final.
func _desenhar_fantasma(casas: Array, cabe: bool) -> void:
	var def := _def_do_navio_atual()
	if def.is_empty() or casas.is_empty():
		return
	_fantasma = NavalHull.new()
	_fantasma.configure(_hull_geometry(fleet_board, {"cells": casas}), def["name"], true)
	_fantasma.preview_color(cabe)
	_fleet_ghost.add_child(_fantasma)


func _limpar_fantasma() -> void:
	if _fantasma != null and is_instance_valid(_fantasma):
		# Sai da cena AGORA, e nao no fim do quadro: num arrasto a previa se
		# refaz varias vezes por quadro, e com `queue_free()` dois ou tres
		# fantasmas ficariam pendurados juntos na mesma imagem. Liberar na hora
		# e seguro porque o fantasma nao tem retorno de chamada nenhum -- e uma
		# malha muda, sem tween, sem sinal.
		_fleet_ghost.remove_child(_fantasma)
		_fantasma.free()
	_fantasma = null


## Poe o navio da mao no mapa.
##
## Chamado ao SOLTAR, e nao ao apertar: quem recolhe um navio ja posto e o
## aperto (`_on_fleet_cell_clicked`), e entre um e outro o dedo pode arrastar.
func _posicionar_em(r: int, c: int) -> void:
	var def := _def_do_navio_atual()
	if def.is_empty():
		set_status(tr("BATTLESHIP_PLACE_DONE"))
		return

	var casas := _casas_da_previa(r, c)
	if not BattleshipRules.can_place(player_grid, casas):
		var restored := not _lifted.is_empty()
		_restore_lifted()
		set_status(tr("BATTLESHIP_PLACE_RESTORED") if restored else tr("BATTLESHIP_PLACE_BLOCKED"))
		AudioManager.play_error()
		return

	for cell in casas:
		var v: Vector2i = cell
		player_grid.set_cell(v.x, v.y, 1)
	var navio := {
		"name": def["name"],
		"size": int(def["size"]),
		"cells": casas,
		"hits": 0,
		"sunk": false,
	}
	player_ships.append(navio)
	_render_player_hull(navio, player_ships.size() - 1)
	_audio.play(NavalAudio.Cue.PLACE)

	# O proximo da mao e sempre o primeiro que FALTA, e nao o seguinte na lista:
	# depois de recolher o Cruzador e repo-lo, "o seguinte" seria o Submarino,
	# que ja estava na agua -- e ele acabava posto duas vezes.
	_resume_selection()
	_clear_preview()
	_anunciar_posicionamento()


func _resume_selection() -> void:
	_navio_atual = _primeiro_faltando()
	if _pending_ship >= 0:
		_navio_atual = _pending_ship
		_vertical = _pending_vertical


## O indice do navio do jogador que ocupa esta casa, ou -1.
func _navio_em(r: int, c: int) -> int:
	var alvo := Vector2i(r, c)
	for i in range(player_ships.size()):
		if alvo in player_ships[i]["cells"]:
			return i
	return -1


## Tira o navio do mapa e o devolve para a mao.
func _recolher_navio(indice: int) -> void:
	var navio: Dictionary = player_ships[indice]
	for cell in navio["cells"]:
		var v: Vector2i = cell
		player_grid.set_cell(v.x, v.y, 0)
	player_ships.remove_at(indice)
	_player_hull_nodes[indice].queue_free()
	_player_hull_nodes.erase(indice)
	for i in range(indice, player_ships.size()):
		_player_hull_nodes[i] = _player_hull_nodes[i + 1]
		_player_hull_nodes.erase(i + 1)
	_vertical = navio["cells"][0].x != navio["cells"][1].x
	_navio_atual = _indice_da_definicao(navio["name"])
	_repor_previa()
	play_click()
	set_status(tr("BATTLESHIP_PLACE_PICKUP") % tr(navio["name"]))
	_atualizar_botoes_de_posicionar()


func _restore_lifted() -> void:
	if _lifted.is_empty():
		return
	for cell in _lifted["cells"]:
		player_grid.set_cell_pos(cell, 1)
	player_ships.append(_lifted)
	_render_player_hull(_lifted, player_ships.size() - 1)
	_lifted = {}
	_resume_selection()
	_clear_preview()
	_anunciar_posicionamento()


## O indice em `SHIP_DEFS` do navio com este nome, ou o primeiro que faltar.
func _indice_da_definicao(nome: String) -> int:
	for i in range(BattleshipRules.SHIP_DEFS.size()):
		if str(BattleshipRules.SHIP_DEFS[i]["name"]) == nome:
			return i
	return _primeiro_faltando()


## O primeiro navio de `SHIP_DEFS` que ainda nao esta na agua.
func _primeiro_faltando() -> int:
	for i in range(BattleshipRules.SHIP_DEFS.size()):
		if not _navio_posto(str(BattleshipRules.SHIP_DEFS[i]["name"])):
			return i
	return BattleshipRules.SHIP_DEFS.size()


func _redesenhar_frota() -> void:
	for c in _fleet_hulls.get_children():
		c.queue_free()
	_player_hull_nodes.clear()
	for i in range(player_ships.size()):
		_render_player_hull(player_ships[i], i, true)


func _montar_fichas_da_frota() -> void:
	for i in BattleshipRules.SHIP_DEFS.size():
		var definition: Dictionary = BattleshipRules.SHIP_DEFS[i]
		var ficha := Button.new()
		ficha.custom_minimum_size = Vector2(0.0, UIKit.TOQUE_MIN + 10)
		ficha.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ficha.tooltip_text = "%s (%d)" % [tr(definition["name"]), definition["size"]]
		ficha.accessibility_name = ficha.tooltip_text
		# Mouse e toque têm o mesmo caminho de arrasto. O sinal nativo
		# fica reservado para o teclado e a acessibilidade.
		ficha.button_mask = 0
		ficha.gui_input.connect(_tray_press.bind(i))
		ficha.pressed.connect(_on_ficha_pressed.bind(i))
		frota_bar.add_child(ficha)
		var badge := ShipBadge.new(definition)
		ficha.add_child(badge)
		badge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_fichas.append(ficha)
		_badges.append(badge)
	for button in [btn_rotate, btn_random]:
		TableStyle.style_button(button)
	TableStyle.style_button(btn_start, true)


func _atualizar_fichas() -> void:
	for i in _fichas.size():
		var placed := _navio_posto(BattleshipRules.SHIP_DEFS[i]["name"])
		var active := i == _navio_atual and not placed
		var ink := UIKit.VERDE if placed else UIKit.TEXTO_FRACO
		_badges[i].paint(UIKit.OURO if active else ink)
		_badges[i].modulate.a = 0.75 if placed else 1.0
		NavalHUD.style(_fichas[i], Color("603025") if active else Color("123a35"),
			TableStyle.GOLD if active else Color("6b4c2c"), TableStyle.CREAM)


func _navio_posto(nome: String) -> bool:
	for navio in player_ships:
		if str(navio["name"]) == nome:
			return true
	return false


## Tocar a ficha escolhe o navio: o que ainda falta vai para a mao, e o que ja
## esta na agua e recolhido de volta para ela.
func _on_ficha_pressed(indice: int) -> void:
	if fase != Fase.POSICIONANDO or game_over:
		return
	var nome: String = str(BattleshipRules.SHIP_DEFS[indice]["name"])
	for i in range(player_ships.size()):
		if str(player_ships[i]["name"]) == nome:
			_recolher_navio(i)
			return
	play_click()
	_navio_atual = indice
	_repor_previa()
	_anunciar_posicionamento()


## Ao arrastar desde a barra o botão retém o mouse, então o picker não vê
## o gesto. Projeta o dedo no mesmo plano que a frota usa para posicionar.
func _tray_press(event: InputEvent, index: int) -> void:
	if fase != Fase.POSICIONANDO:
		return
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		_fichas[index].accept_event()
	elif event is InputEventScreenTouch and event.pressed and _tray_index < 0:
		_touch_index = event.index
		_tray_index = index
		_fichas[index].accept_event()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_tray_index = index


func _tray_drag(point: Vector2, release: bool) -> void:
	var cell := fleet_board.screen_cell(env_3d.camera, point)
	if cell != OFF and not _dragging_from_tray:
		_dragging_from_tray = true
		for ship in player_ships:
			if ship.name == BattleshipRules.SHIP_DEFS[_tray_index].name:
				_lifted = ship
				break
		_on_ficha_pressed(_tray_index)
	if _dragging_from_tray:
		if cell == OFF:
			_clear_preview()
			if release:
				_restore_lifted()
		elif release:
			_posicionar_em(cell.x, cell.y)
		else:
			_on_fleet_cell_hovered(cell.x, cell.y)
	if release:
		_end_drag()


## Redesenha a previa do navio que esta na mao, na casa em que o dedo esta.
func _repor_previa() -> void:
	var onde := _ultima_casa
	_preview = []
	fleet_board.clear_states()
	_limpar_fantasma()
	if onde.x >= 0:
		_mostrar_previa(onde.x, onde.y)


func _anunciar_posicionamento() -> void:
	_atualizar_botoes_de_posicionar()
	var def := _def_do_navio_atual()
	if def.is_empty():
		set_status(tr("BATTLESHIP_PLACE_DONE"))
		return
	set_status(tr("BATTLESHIP_PLACE_SHIP") % [tr(str(def["name"])), int(def["size"])])


func _atualizar_botoes_de_posicionar() -> void:
	var completa := player_ships.size() >= BattleshipRules.SHIP_DEFS.size()
	btn_start.disabled = not completa
	btn_rotate.disabled = completa
	_update_fleet_status_labels()
	_pintar_botao_de_giro()
	_atualizar_fichas()


func _pintar_botao_de_giro() -> void:
	btn_rotate.text = tr("BATTLESHIP_BTN_ROTATE_V" if _vertical else "BATTLESHIP_BTN_ROTATE_H")


func _on_btn_rotate_pressed() -> void:
	if game_over or fase != Fase.POSICIONANDO or _def_do_navio_atual().is_empty():
		return
	_vertical = not _vertical
	_grab_offset = Vector2i.ZERO
	_pintar_botao_de_giro()
	play_click()
	_repor_previa()


func _on_btn_random_pressed() -> void:
	if game_over or fase != Fase.POSICIONANDO:
		return
	_audio.play(NavalAudio.Cue.PLACE)
	player_ships = BattleshipRules.place_all_ships_random(player_grid)
	_redesenhar_frota()
	_navio_atual = _primeiro_faltando()
	_clear_preview()
	_anunciar_posicionamento()


func _on_btn_start_pressed() -> void:
	if game_over or fase != Fase.POSICIONANDO or player_ships.size() != BattleshipRules.SHIP_DEFS.size():
		return
	_audio.play(NavalAudio.Cue.SONAR)
	if em_rede:
		_mandar_frota()
	else:
		_comecar_batalha()


## A frota daqui esta pronta e nao muda mais. Se a de la ja chegou, a batalha
## comeca; senao, espera.
func _mandar_frota() -> void:
	_end_drag()
	net_send({"t": "fleet", "ships": BattleshipRules.fleet_to_wire(player_ships)})
	fase = Fase.ESPERANDO
	if not ai_ships.is_empty():
		_comecar_batalha()
		return
	_clear_preview()
	setup_bar.visible = false
	_update_fleet_status_labels()
	set_status(tr("BATTLESHIP_WAIT_FLEET") % net_opponent_name())
	_enquadrar_a_fase()


func _comecar_batalha() -> void:
	fase = Fase.BATALHA
	_clear_preview()
	setup_bar.visible = false
	is_player_turn = not em_rede or net_side() == 1
	_update_fleet_status_labels()
	set_status(_frase_da_vez())
	_enquadrar_a_fase()
	radar_board.sweep()


# ---------------------------------------------------------------------------
# Partida em rede
# ---------------------------------------------------------------------------

func _on_net_move(payload: Dictionary) -> void:
	if not em_rede or game_over:
		return
	match str(payload.get("t", "")):
		"fleet":
			_guardar_frota(payload.get("ships"))
		"shot":
			var at: Variant = payload.get("at")
			if fase != Fase.BATALHA or is_player_turn or _tiro_em_curso or not at is Vector2i:
				return
			if player_grid.is_valid_pos(at) and int(player_grid.get_cell_pos(at)) < 2:
				_anunciar_tiro(at)


## A frota do outro fica so nas regras. Nada dela vai para o radar antes de um
## tiro acertar.
func _guardar_frota(ships: Variant) -> void:
	if not ai_ships.is_empty():
		return
	var mapa := BattleshipRules.create_empty_grid()
	var frota := BattleshipRules.fleet_from_wire(ships, mapa)
	if frota.is_empty():
		return
	ai_grid = mapa
	ai_ships = frota
	if fase == Fase.ESPERANDO:
		_comecar_batalha()
	else:
		_update_fleet_status_labels()


## O tiro seguinte espera o anterior terminar de cair.
func net_busy() -> bool:
	return em_rede and _tiro_em_curso


# ---------------------------------------------------------------------------
# Turnos
# ---------------------------------------------------------------------------

func _frase_da_vez() -> String:
	if em_rede:
		return tr("NET_YOUR_TURN") if is_player_turn else tr("NET_THEIR_TURN") % net_opponent_name()
	return tr("BATTLESHIP_YOUR_TURN")


## O dedo desceu no mapa da frota.
##
## Aqui o navio nao e posto -- ele e POSTO AO SOLTAR. O aperto so recolhe um
## navio ja posto, para que o mesmo gesto continue arrastando
## o navio recolhido ate o lugar novo.
func _on_fleet_cell_clicked(r: int, c: int) -> void:
	if game_over:
		return
	if fase != Fase.POSICIONANDO:
		if _can_shoot():
			set_status(tr("BATTLESHIP_WRONG_BOARD"))
		return

	_celula_aperto = Vector2i(r, c)
	_ultima_casa = _celula_aperto
	_pegou_no_aperto = false

	if _def_do_navio_atual().is_empty():
		_pick_up_hull()
		if not _pegou_no_aperto:
			set_status(tr("BATTLESHIP_PLACE_DONE"))
			return
	_mostrar_previa(r, c)


## Na frota incompleta, o toque parado tenta colocar o próximo navio.
## Só ao sair da casa original o arrasto passa a mover o casco existente.
func _pick_up_hull() -> void:
	if _celula_aperto == OFF or _pegou_no_aperto:
		return
	var posto := _navio_em(_celula_aperto.x, _celula_aperto.y)
	if posto < 0:
		return
	_lifted = player_ships[posto]
	if not _def_do_navio_atual().is_empty():
		_pending_ship = _navio_atual
		_pending_vertical = _vertical
	var cells: Array = _lifted["cells"]
	_grab_offset = cells[(cells.size() - 1) / 2] - _celula_aperto
	_recolher_navio(posto)
	_pegou_no_aperto = true


## O dedo subiu no mapa da frota: e aqui que o navio cai.
##
## Dois gestos, um caminho so. Arrastar: o aperto recolhe (ou ja havia navio na
## mao), a previa acompanha o dedo e o navio cai onde ele sobe. Dois toques: o
## primeiro toque recolhe o navio e ele FICA na mao -- por isso o toque simples
## sobre o navio que se acabou de pegar nao o repoe --, e o segundo toque diz
## onde ele vai. Sem essa distincao, so quem arrastasse conseguiria mover um
## navio ja posto.
func _on_fleet_cell_released(r: int, c: int) -> void:
	if game_over or fase != Fase.POSICIONANDO:
		return
	if Vector2i(r, c) != _celula_aperto:
		_pick_up_hull()
	if _pending_ship >= 0 and Vector2i(r, c) == _celula_aperto:
		_restore_lifted()
	elif _celula_aperto != OFF and not (_pegou_no_aperto and Vector2i(r, c) == _celula_aperto):
		_posicionar_em(r, c)
	elif _celula_aperto == OFF:
		_clear_preview()
	_end_drag()


func _end_drag() -> void:
	_pending_ship = -1
	_touch_index = -1
	_tray_index = -1
	_dragging_from_tray = false
	_pegou_no_aperto = false
	_celula_aperto = OFF
	_grab_offset = Vector2i.ZERO
	_lifted = {}


func _on_fleet_cell_hovered(r: int, c: int) -> void:
	if fase != Fase.POSICIONANDO or game_over:
		return
	if Vector2i(r, c) != _celula_aperto:
		_pick_up_hull()
	_ultima_casa = Vector2i(r, c)
	_mostrar_previa(r, c)


## O toque começa depois que os controles da interface tiveram prioridade.
## O mesmo dedo mantém o navio ou a mira até soltar, inclusive fora do mapa.
func _unhandled_input(event: InputEvent) -> void:
	# A GUI já recebeu o mouse emulado. O picker não deve repetir o toque.
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		get_viewport().set_input_as_handled()
		return
	if not (event is InputEventScreenTouch and event.pressed) or game_over:
		return
	if _tray_index >= 0 or _aiming or _celula_aperto != OFF or (rules_panel and rules_panel.is_open()):
		return
	var placing := fase == Fase.POSICIONANDO
	if not placing and not _can_shoot():
		return
	var board := fleet_board if placing else radar_board
	var cell := board.screen_cell(env_3d.camera, event.position)
	if cell == OFF:
		return
	_touch_index = event.index
	get_viewport().set_input_as_handled()
	if placing:
		_on_fleet_cell_clicked(cell.x, cell.y)
	else:
		_begin_aim(cell.x, cell.y)


func _move_touch(point: Vector2, release: bool) -> void:
	if _tray_index >= 0:
		if release and not _dragging_from_tray and _fichas[_tray_index].get_global_rect().has_point(point):
			_on_ficha_pressed(_tray_index)
			_end_drag()
		else:
			_tray_drag(point, release)
		return
	var board := radar_board if _aiming else fleet_board
	var cell := board.screen_cell(env_3d.camera, point)
	if cell == OFF:
		if release:
			_cancel_gesture()
		elif _aiming:
			_clear_aim()
		else:
			_clear_preview()
	elif _aiming:
		if release:
			_release_aim(cell.x, cell.y)
		else:
			_aim(cell.x, cell.y)
	elif release:
		_on_fleet_cell_released(cell.x, cell.y)
	else:
		_on_fleet_cell_hovered(cell.x, cell.y)


func _input(event: InputEvent) -> void:
	if _touch_index >= 0:
		if event is InputEventMouse or event is InputEventScreenTouch or event is InputEventScreenDrag:
			get_viewport().set_input_as_handled()
		if event is InputEventScreenDrag and event.index == _touch_index:
			_move_touch(event.position, false)
		elif event is InputEventScreenTouch and event.index == _touch_index and not event.pressed:
			_touch_index = -1
			if event.canceled:
				_cancel_gesture()
			else:
				_move_touch(event.position, true)
		return
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventMouseMotion:
		if _tray_index >= 0:
			_tray_drag(event.position, false)
		elif _aiming and radar_board.screen_cell(env_3d.camera, event.position) == OFF:
			_clear_aim()
		elif _celula_aperto != OFF and fleet_board.screen_cell(env_3d.camera, event.position) == OFF:
			_clear_preview()
		return
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed):
		return
	if _tray_index >= 0:
		_move_touch(event.position, true)
		return
	if _aiming and radar_board.screen_cell(env_3d.camera, event.position) == OFF:
		_cancel_gesture()
	elif _celula_aperto != OFF and fleet_board.screen_cell(env_3d.camera, event.position) == OFF:
		_cancel_gesture()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		_cancel_gesture()


func _cancel_gesture() -> void:
	_touch_index = -1
	if _aiming:
		_aiming = false
		_clear_aim()
		set_status(_frase_da_vez())
	if _celula_aperto != OFF or _tray_index >= 0:
		_restore_lifted()
		_end_drag()
		_clear_preview()


func _can_shoot() -> bool:
	return fase == Fase.BATALHA and is_player_turn and not game_over


func _begin_aim(r: int, c: int) -> void:
	if _can_shoot():
		_aiming = true
		_aim(r, c)


func _aim(r: int, c: int) -> void:
	if not _can_shoot() or not ai_grid.is_valid(r, c):
		return
	var cell := Vector2i(r, c)
	var blocked := int(ai_grid.get_cell_pos(cell)) >= 2
	radar_board.aim(cell, blocked)
	if _aiming:
		set_status(tr("BATTLESHIP_ALREADY_SHOT") if blocked else tr("BATTLESHIP_AIM") % NavalHUD.coordinate(cell))


func _clear_aim() -> void:
	radar_board.aim(OFF)


func _release_aim(r: int, c: int) -> void:
	if not _aiming:
		return
	_aiming = false
	_clear_aim()
	_on_radar_cell_clicked(r, c)


func _on_radar_cell_clicked(r: int, c: int) -> void:
	if not _can_shoot():
		return
	var pos := Vector2i(r, c)
	var result := BattleshipRules.register_shot(ai_grid, pos, ai_ships)
	if not result.valid:
		set_status(tr("BATTLESHIP_ALREADY_SHOT"))
		AudioManager.play_error()
		return
	is_player_turn = false
	if em_rede:
		net_send({"t": "shot", "at": pos})
	set_status(tr("BATTLESHIP_FIRING") % NavalHUD.coordinate(pos))
	_fire(pos, result, true)


func _fire(pos: Vector2i, result: Dictionary, outgoing: bool) -> void:
	_tiro_em_curso = true
	var board := radar_board if outgoing else fleet_board
	var other := fleet_board if outgoing else radar_board
	var shot := NavalShot.new()
	var marks := _radar_marks if outgoing else _fleet_marks
	marks.add_child(shot)
	_audio.play(NavalAudio.Cue.CANNON, not outgoing)
	# O disparo sai da borda do mapa oposto, nunca da posição de um navio oculto.
	var source := other.global_position.direction_to(board.global_position)
	var origin := other.global_position + source * other.content_size().x * other.scale.x * 0.5
	var round_id := _round_serial
	shot.fire(board, pos, result.is_hit, origin, func() -> void:
		# Em rede a partida pode acabar ou recomeçar com o projétil no ar.
		if _same_round(round_id) and not game_over:
			_impact(pos, result, outgoing)
	)


func _impact(pos: Vector2i, result: Dictionary, outgoing: bool) -> void:
	var board := radar_board if outgoing else fleet_board
	board.mark_last(pos)
	board.aim(OFF)
	var sunk: Dictionary = result.sunk_ship if result.sunk_ship != null else {}
	var cue := NavalAudio.Cue.HIT if result.is_hit else NavalAudio.Cue.WATER
	var message: String
	if not sunk.is_empty():
		_sink(board, sunk)
		cue = NavalAudio.Cue.SINK
		if outgoing:
			message = tr("BATTLESHIP_YOU_SANK") % tr(sunk.name)
		else:
			message = tr("BATTLESHIP_LAST_LOSS" if result.all_sunk else "BATTLESHIP_AI_SANK") % tr(sunk.name)
	elif outgoing:
		message = tr("BATTLESHIP_HIT" if result.is_hit else "BATTLESHIP_MISS")
	else:
		if result.is_hit:
			_player_hull_nodes[_navio_em(pos.x, pos.y)].impact(false)
		message = tr("BATTLESHIP_AI_HIT" if result.is_hit else "BATTLESHIP_AI_MISS")
	_audio.play(cue, not outgoing)
	_reagir(outgoing, result.is_hit)
	set_status(message)
	_hud.record(outgoing, pos, result.is_hit, sunk)
	_update_fleet_status_labels()

	if result.all_sunk:
		_response = create_tween()
		_response.tween_interval(0.65)
		_response.tween_callback(_end_game.bind(outgoing))
	elif outgoing:
		_response = create_tween()
		_response.tween_interval(0.38 if sunk.is_empty() else 0.85)
		_response.tween_callback(_esperar_tiro if em_rede else _play_ai_turn)
	else:
		is_player_turn = true
		_tiro_em_curso = false


## O adversário lamenta o navio atingido e comemora o tiro certo dele.
func _reagir(outgoing: bool, hit: bool) -> void:
	_seat.active = false
	if outgoing:
		_seat.play(TableSeat.Kind.LOSS if hit else TableSeat.Kind.CHECK)
	else:
		_seat.play(TableSeat.Kind.WIN if hit else TableSeat.Kind.WATCH)


func _esperar_tiro() -> void:
	_tiro_em_curso = false
	if not game_over:
		_seat.active = true
		set_status(_frase_da_vez())


func _play_ai_turn() -> void:
	if is_player_turn or game_over or fase != Fase.BATALHA:
		return
	var pos := BattleshipAI.escolher_tiro(ai_memoria, ai_level)
	if pos == OFF:
		is_player_turn = true
		return
	_anunciar_tiro(pos)


## O tiro que vem contra a frota daqui, da maquina ou do outro aparelho.
func _anunciar_tiro(pos: Vector2i) -> void:
	_tiro_em_curso = true
	_seat.active = true
	fleet_board.aim(pos)
	set_status(tr("BATTLESHIP_INCOMING") % NavalHUD.coordinate(pos))
	_response = create_tween()
	_response.tween_interval(0.22)
	_response.tween_callback(_fire_ai.bind(pos))


func _fire_ai(pos: Vector2i) -> void:
	if game_over:
		return
	var result := BattleshipRules.register_shot(player_grid, pos, player_ships)
	var sunk: Array = result.sunk_ship.cells if result.sunk_ship != null else []
	BattleshipAI.registrar(ai_memoria, pos, result.is_hit, sunk)
	_fire(pos, result, false)


func _end_game(is_player_win: bool) -> void:
	_tiro_em_curso = false
	if game_over:
		return
	_seat.active = false
	_seat.react(-1 if is_player_win else 1)
	if is_player_win:
		AudioManager.play_win()
	if em_rede:
		finish_game(tr("RESULT_YOU_WIN") if is_player_win else tr("NET_OPPONENT_WINS") % net_opponent_name(),
			is_player_win, {"mode": "online"})
		return
	finish_game(tr("BATTLESHIP_WIN" if is_player_win else "BATTLESHIP_LOSE"), is_player_win)


func net_waiting_me() -> bool:
	return fase == Fase.POSICIONANDO or _can_shoot()
