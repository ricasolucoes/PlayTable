class_name BackgammonGame
extends BaseGame

## Gamão num estojo aberto de madeira e couro: 24 pontas marchetadas, 30 peças
## torneadas, barra de captura, canaleta das retiradas e dados que rolam no campo.

const Rules = preload("res://games/gamao/BackgammonRules.gd")

const Checker = preload("res://games/gamao/Checker.gd")
const Case = preload("res://games/gamao/Case.gd")

const CHECKER_RADIUS: float = Checker.RADIUS
const CHECKER_HEIGHT: float = Checker.HEIGHT
const CHECKER_SPACING: float = 0.475

# Medidas do estojo, em coordenadas locais: x corre pelas pontas, z pela pilha.
const HALF_Z: float = 2.85
const BAR_WIDTH: float = 0.56
const BAR_HEIGHT: float = 0.16
const POINT_PITCH_X: float = 0.485
const POINT_TIP_Z: float = 0.42
const HALF_X: float = BAR_WIDTH * 0.5 + POINT_PITCH_X * 6.0 + 0.04
const TRAY_WIDTH: float = 0.56
const TRAY_X: float = HALF_X + 0.10 + TRAY_WIDTH * 0.5
const RAIL: float = 0.17
const BASE: float = 0.16
const SURFACE_Y: float = 0.012
const DICE_SIZE: float = 0.50
## Do meio da barra ao meio do estojo, que tem a canaleta de um lado so.
const CENTER_X: float = (TRAY_X + TRAY_WIDTH * 0.5 - HALF_X) * 0.5
const CASE_SIZE := Vector2(TRAY_X + TRAY_WIDTH * 0.5 + HALF_X + RAIL * 2.0, (HALF_Z + RAIL) * 2.0)

const INCLINACAO := 56.0
## Com a tela deitada quem falta e altura: a camera sobe.
const INCLINACAO_DEITADO := 76.0
const ASSENTO_MAX := 300.0
const ASSENTO_MIN := 150.0
const ELENCO: Array[String] = ["", "Yumi", "Léo", "Clara", "Raul"]
const TAMPO := Color(0.34, 0.205, 0.155)
const DADO_GASTO := Color("6d5b4c")

# Estado da Partida
var game_state: Dictionary = {}
var current_player: int = Rules.PLAYER_WHITE # 1: Brancas (Você/P1), 2: Pretas (IA/P2)
var is_vs_ai: bool = true
## O nome que o `BaseGame` procura para dizer contra quem se joga sem a rede.
var vs_ai: bool:
	get:
		return is_vs_ai

## Partida com outro aparelho. Quem abriu a sala joga de brancas e começa: o
## lugar na sala e o jogador das regras são o mesmo número.
var em_rede: bool = false
## A vez sem jogada ainda está à mostra antes de passar.
var _passando: bool = false

## Degrau de 1 a 10 do DifficultyManager, o mesmo dos outros jogos.
##
## Antes eram tres botoes -- Facil, Medio, Mestre -- num campo proprio que
## nascia sempre em "Mestre" e sumia ao fechar a cena, enquanto a escada do
## jogo andava em paralelo mexendo so no XP. Agora o botao anda na escada, e a
## escada e quem manda na IA.
var ai_level: int = DifficultyManager.DEFAULT_LEVEL
var dice_roll_result: Dictionary = {}
var available_moves: Array[int] = []
var turn_history: Array[Dictionary] = [] # Snapshot do início do turno para botão Desfazer
var move_step_history: Array[Dictionary] = [] # Movimentos individuais do turno
var selected_pos: int = -99 # -99: nada, 0: barra, 1..24: ponto
var valid_destinations: Array[Dictionary] = []
var is_animating: bool = false
var has_rolled_dice: bool = false
var turn_count: int = 0

# Estruturas 3D
var board_root: Node3D = null
var pieces_root: Node3D = null
var highlights_root: Node3D = null
var dice_nodes: Array[Dice3D] = []
var checker_nodes: Array[Node3D] = []
var assento := TableSeat.new()
var _dado_gasto: StandardMaterial3D
var _dice_tweens: Array[Tween] = []
var _erguida: Node3D = null
var _solta_em := Vector3.INF
var _deitado := false

@onready var shell: GameShell = $GameShell

# Referências de Nós UI
@onready var btn_roll_dice: Button = $UI/Actions/RollSlot/BtnRoll
@onready var btn_undo: Button = $UI/Actions/BtnUndo
@onready var btn_mode_toggle: Button = $UI/Actions/BtnModeToggle
@onready var btn_diff_toggle: Button = $UI/Actions/BtnDiffToggle
## Toque e arrasto sobre as 24 pontas, a barra e a saida, projetados da
## propria mesa. Era uma camada 2D de 26 botoes reposicionados a cada
## reenquadramento; agora e o mesmo `DragPicker3D` do Hanoi, do Resta Um e das
## Damas, com tres amostras por ponta para o toque pegar a peca da base e a do
## topo. Dois toques continuam valendo.
var picker: DragPicker3D = null

## As molduras das 24 pontas: o mesmo anel do Board3D, num MultiMesh so.
var point_halos: CellHalo3D = null

## A barra e a saida tem outra forma que as pontas, e por isso cada uma e um
## `CellHalo3D` de um alvo so, com a moldura do proprio tamanho. Eram duas
## caixas douradas de material proprio: um sinal a mais, diferente do das
## pontas, para dizer a mesma coisa. Agora tudo o que se toca no gamao acende
## com a mesma moldura, nas mesmas tres cores.
var bar_halo: CellHalo3D = null
var bear_halo: CellHalo3D = null

## Peca sendo arrastada, e de onde saiu.
var _drag_node: Node3D = null
var _drag_from: int = -99

func _ready() -> void:
	env_3d = get_node_or_null("TabletopEnvironment3D") as TabletopEnvironment3D
	status_label = shell.status_label
	btn_restart = shell.btn_restart
	shell.restart_requested.connect(_on_btn_rematch_pressed)
	menu_scene_path = BaseGame.MENU_TABULEIRO

	_setup_3d_hierarchy()
	_setup_ui_events()
	_setup_picker()
	_start_new_game()



# ---------------------------------------------------------------------------
# Montagem do Tabuleiro e Cenas 3D
# ---------------------------------------------------------------------------

func _setup_3d_hierarchy() -> void:
	if env_3d == null:
		return

	# Configura tema de salão clássico
	var theme := GameTheme3D.parlour_walnut()
	theme.surface = &"felt"
	theme.surface_color = Color(0.08, 0.28, 0.20) # Feltro verde nobre
	theme.accent = Color(0.92, 0.78, 0.35)
	theme.camera_tilt = Tokens3D.CAM_TILT_TRACK
	theme.camera_max_tilt = INCLINACAO_DEITADO
	env_3d.apply_theme(theme)

	board_root = $TabletopEnvironment3D/BoardRoot
	for c in board_root.get_children():
		c.queue_free()

	pieces_root = Node3D.new()
	pieces_root.name = "PiecesRoot"
	board_root.add_child(pieces_root)

	highlights_root = Node3D.new()
	highlights_root.name = "HighlightsRoot"
	board_root.add_child(highlights_root)

	_build_board_3d()
	_build_dice_3d()
	assento.name = "Adversario"
	assento.set_meta("allow_overlay", true)
	assento.hide()
	_orientar()
	fit_table(_fit_size, Vector3.ZERO, _fit_max_tilt)
	room.set_surface(MaterialFactory3D.get_wood_maple().albedo_texture, TAMPO, 1.7)
	env_3d.table_felt.position.y -= BASE
	room.add_child(assento)
	_acomodar()


func _lateral() -> bool:
	return size.x > size.y and size.x - size.y >= 220.0


## Em retrato o percurso corre na vertical: a casa do jogador (pontas 1 a 6)
## fica embaixo a esquerda e a saida dele na borda de perto. Com a tela deitada
## o estojo deita junto. Tudo que esta em coordenadas locais gira sem saber.
func _orientar() -> void:
	_deitado = _lateral()
	board_root.rotation.y = 0.0 if _deitado else -PI * 0.5
	board_root.position = -(board_root.basis * Vector3(CENTER_X, 0.0, 0.0))
	_fit_max_tilt = INCLINACAO_DEITADO if _deitado else INCLINACAO
	_fit_size = CASE_SIZE if _deitado else Vector2(CASE_SIZE.y, CASE_SIZE.x)


func _apply_fit() -> void:
	if board_root != null and _fit_size != Vector2.ZERO and _deitado != _lateral():
		_orientar()
		if picker != null:
			picker.cancel_drag()
			_apontar_picker()
	super()
	_acomodar()


## A largura da tela limita o estojo em retrato; a altura que sobra vai para o
## adversario, sem encolher a mesa.
func measure_hud_bands() -> Vector2:
	var bandas := super()
	var tela := get_viewport_rect().size
	if _lateral() or tela.y <= 0.0 or _fit_size == Vector2.ZERO:
		return bandas
	var inclinacao := deg_to_rad(INCLINACAO)
	var vertical := tan(deg_to_rad(Tokens3D.CAM_FOV) * 0.5)
	var meia := _fit_size * 0.5 * Tokens3D.CAM_MARGIN
	var perto := meia.x / (vertical * tela.x / tela.y)
	var longe := perto + 2.0 * meia.y * cos(inclinacao)
	var mesa := Vector2(1.0 / longe, 1.0 / perto) * meia.y * sin(inclinacao) / vertical * tela.y * 0.5
	var sobra := tela.y - bandas.x - bandas.y - mesa.x - mesa.y
	if sobra <= 0.0:
		return bandas
	var fundo := tela.y - bandas.y
	var centro := clampf(bandas.x + ASSENTO_MAX + mesa.x, (bandas.x + fundo) * 0.5, fundo - mesa.y)
	return Vector2(centro * 2.0 - fundo, bandas.y)


## Senta o adversario na borda distante da mesa, entre a placa e o estojo.
func _acomodar() -> void:
	if room == null or env_3d == null or not is_inside_tree():
		return
	var camera := env_3d.camera
	var topo := _game_header_end() + 10.0
	var altura := 0.0
	var centro := size.x * 0.5
	var pe := camera.unproject_position(Vector3(0.0, 0.0, -_fit_size.y * 0.5)).y - 12.0
	if _lateral():
		var livre := camera.unproject_position(Vector3(-_fit_size.x * 0.5, 0.0, _fit_size.y * 0.5)).x - 32.0
		altura = minf(livre + 40.0, ASSENTO_MAX)
		centro = livre * 0.5 + 12.0
		pe = topo + altura
	else:
		altura = minf(pe - topo, ASSENTO_MAX)
	assento.visible = (is_vs_ai or em_rede) and altura >= ASSENTO_MIN
	if assento.visible:
		assento.size = Vector2(maxf(altura - TableSeat.PLATE * 0.62, 190.0), altura)
		assento.position = Vector2(centro - assento.size.x * 0.5, pe - altura)
	var area := get_mobile_hud_metrics().content_rect
	var borda := pe - TableSeat.PLATE * 0.7 if assento.visible else pe - 24.0
	room.room_share = clampf((borda - area.position.y) / maxf(area.size.y, 1.0) / 0.9, 0.12, 0.36)


func _pintar_assento() -> void:
	var persona := clampi(ai_level / 3, 0, 3) + 1
	assento.persona = persona as TableSeat.Persona
	assento.title = net_opponent_name() if em_rede else ELENCO[persona]
	assento.caption = "" if em_rede else tr(DifficultyManager.tier_name(ai_level))
	assento.active = not game_over and not _minha_vez()


func _build_board_3d() -> void:
	var estojo := Case.new()
	board_root.add_child(estojo)
	estojo.setup({
		"half_z": HALF_Z, "half_x": HALF_X, "bar": BAR_WIDTH, "bar_h": BAR_HEIGHT, "rail": RAIL,
		"base": BASE, "tray_x": TRAY_X, "tray_w": TRAY_WIDTH, "pitch": POINT_PITCH_X, "tip": POINT_TIP_Z,
	}, _get_point_x_coord)

	point_halos = CellHalo3D.new()
	highlights_root.add_child(point_halos)
	point_halos.setup_frames(24, Vector2(POINT_PITCH_X * 0.98, HALF_Z - 0.40))
	var alvos: Array = []
	for pt in range(1, 25):
		var centro := _get_point_center_3d(pt)
		alvos.append(Vector3(centro.x, 0.0, signf(centro.z) * (HALF_Z + 0.40) * 0.5))
	point_halos.set_targets(alvos)

	bar_halo = CellHalo3D.new()
	highlights_root.add_child(bar_halo)
	bar_halo.setup_frames(1, Vector2(BAR_WIDTH * 0.96, HALF_Z * 2.0 - 0.1))
	bar_halo.set_targets([Vector3(0.0, BAR_HEIGHT, 0.0)])

	bear_halo = CellHalo3D.new()
	highlights_root.add_child(bear_halo)
	bear_halo.setup_frames(1, Vector2(TRAY_WIDTH, HALF_Z - 0.70))
	bear_halo.set_targets([Vector3(TRAY_X, 0.0, (HALF_Z + 0.68) * 0.5)])


## Quatro dados: na dupla o jogador ve as quatro jogadas que tem.
func _build_dice_3d() -> void:
	dice_nodes.clear()
	_dado_gasto = StandardMaterial3D.new()
	_dado_gasto.albedo_color = DADO_GASTO
	_dado_gasto.roughness = 0.8
	for i in 4:
		var dice: Dice3D = preload("res://shared/3d/Dice3D.tscn").instantiate()
		dice.dice_size = DICE_SIZE
		dice.position = _dice_spot(i, 2)
		board_root.add_child(dice)
		dice_nodes.append(dice)


## Cada um rola na propria metade: a do jogador e a de perto.
func _dice_spot(index: int, total: int) -> Vector3:
	var lado := 1.0 if current_player == Rules.PLAYER_WHITE else -1.0
	var x := BAR_WIDTH * 0.5 + POINT_PITCH_X * 3.0 + (float(index) - (total - 1) * 0.5) * 0.70
	return Vector3(lado * x, SURFACE_Y + DICE_SIZE * 0.5, 0.0)


func _lancar_dados() -> void:
	var round_id := _round_serial
	var valores: Array = [dice_roll_result["d1"], dice_roll_result["d2"]]
	var dupla: bool = valores[0] == valores[1]
	for tween in _dice_tweens:
		tween.kill()
	_dice_tweens.clear()
	for i in 4:
		var die := dice_nodes[i]
		die.cancel_roll()
		die.mesh_instance.material_override = MaterialFactory3D.get_ivory()
		die.visible = i < 2
		die.position = _dice_spot(i, 2)
		if i >= 2:
			continue
		if not WalletService.animations_enabled():
			die.set_value_immediate(valores[i])
			continue
		var parada := die.position
		if not Quality3D.reduced_motion():
			die.position.x = signf(parada.x) * (HALF_X - 0.35)
			die.position.z = 0.32 - i * 0.64
			var desliza := die.create_tween().set_parallel()
			desliza.tween_property(die, "position:x", parada.x, 0.62).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			desliza.tween_property(die, "position:z", parada.z, 0.62).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			_dice_tweens.append(desliza)
		die.roll(valores[i], 0.70 + i * 0.10)
	if WalletService.animations_enabled():
		await dice_nodes[1].roll_finished
		if not _same_round(round_id):
			return
	if dupla and not dice_roll_result.is_empty():
		for i in 4:
			dice_nodes[i].set_value_immediate(valores[0])
			dice_nodes[i].position = _dice_spot(i, 4)
			dice_nodes[i].show()


# ---------------------------------------------------------------------------
# Conversões de Coordenadas 3D
# ---------------------------------------------------------------------------

func _get_point_x_coord(pt: int) -> float:
	# Quadrante Esquerdo: Topo (13..18), Fundo (12..7)
	# Quadrante Direito: Topo (19..24), Fundo (6..1)
	if pt >= 13 and pt <= 18:
		var idx := pt - 13 # 0..5 (da esquerda para o centro)
		return - (BAR_WIDTH * 0.5 + (5.5 - float(idx)) * POINT_PITCH_X)
	elif pt >= 7 and pt <= 12:
		var idx := 12 - pt # 0..5 (da esquerda para o centro)
		return - (BAR_WIDTH * 0.5 + (5.5 - float(idx)) * POINT_PITCH_X)
	elif pt >= 19 and pt <= 24:
		var idx := pt - 19 # 0..5 (do centro para a direita)
		return (BAR_WIDTH * 0.5 + (float(idx) + 0.5) * POINT_PITCH_X)
	else: # 1..6
		var idx := 6 - pt # 0..5 (do centro para a direita)
		return (BAR_WIDTH * 0.5 + (float(idx) + 0.5) * POINT_PITCH_X)


func _get_point_center_3d(pt: int) -> Vector3:
	var x := _get_point_x_coord(pt)
	var is_top := (pt >= 13 and pt <= 24)
	var z := -HALF_Z * 0.5 if is_top else HALF_Z * 0.5
	return Vector3(x, 0.05, z)


func _get_checker_stack_pos(pt: int, index: int) -> Vector3:
	var x := _get_point_x_coord(pt)
	var is_top := (pt >= 13 and pt <= 24)
	var base_z := (HALF_Z - CHECKER_RADIUS - 0.02) * (-1.0 if is_top else 1.0)
	var dir_z := 1.0 if is_top else -1.0

	var visual_idx: int = index % 5
	var stack_tier: int = index / 5

	var z := base_z + dir_z * (float(visual_idx) * CHECKER_SPACING)
	var y := SURFACE_Y + float(stack_tier) * CHECKER_HEIGHT
	return Vector3(x, y, z)


func _get_bar_pos(player: int, index: int) -> Vector3:
	var z_sign := 1.0 if player == Rules.PLAYER_WHITE else -1.0
	var z := z_sign * (0.45 + float(index % 4) * CHECKER_SPACING)
	var y := BAR_HEIGHT + float(index / 4) * CHECKER_HEIGHT
	return Vector3(0.0, y, z)


func _get_bear_off_pos(player: int, index: int) -> Vector3:
	var z_sign := 1.0 if player == Rules.PLAYER_WHITE else -1.0
	# De pe na canaleta, encostadas umas nas outras a partir da borda.
	return Vector3(TRAY_X, SURFACE_Y + CHECKER_RADIUS, z_sign * (HALF_Z - 0.03 - float(index) * (CHECKER_HEIGHT + 0.008)))


func _bear_tilt(player: int) -> float:
	return -PI * 0.5 if player == Rules.PLAYER_WHITE else PI * 0.5


# ---------------------------------------------------------------------------
# Inicialização e Ciclo de Partida
# ---------------------------------------------------------------------------

func _setup_ui_events() -> void:
	$UI/Actions/BtnRestart.pressed.connect(_on_btn_rematch_pressed)
	btn_roll_dice.pressed.connect(_on_btn_roll_dice_pressed)
	btn_undo.pressed.connect(_on_btn_undo_pressed)
	btn_mode_toggle.pressed.connect(_on_btn_mode_toggle_pressed)
	btn_diff_toggle.pressed.connect(_on_btn_diff_toggle_pressed)
	for botao: Button in [btn_undo, btn_mode_toggle, btn_diff_toggle, $UI/Actions/BtnRestart]:
		TableStyle.style_button(botao)
	TableStyle.style_button(btn_roll_dice, true)
	TableGlyph.apply(btn_undo, TableGlyph.Kind.UNDO, tr("SPIDER_UNDO_BUTTON").trim_prefix("↶ "))
	TableGlyph.apply($UI/Actions/BtnRestart, TableGlyph.Kind.RESTART, tr("BTN_RESET"))


## Os alvos do toque, projetados da propria mesa.
##
## Antes isto era uma fileira de 12 botoes em cima e outra embaixo, esticadas
## pela largura da tela; depois, 26 botoes reposicionados pela projecao de cada
## ponta a cada reenquadramento. O `DragPicker3D` faz a projecao sozinho e
## acrescenta o arrasto. Cada ponta tem cinco amostras, da base ao topo da
## pilha: com um ponto so no centro, tocar a peca encostada na borda da mesa
## caia fora do raio.
func _setup_picker() -> void:
	picker = DragPicker3D.new()
	add_child(picker)
	picker.attach(env_3d, 0.05)
	_apontar_picker()
	picker.target_tapped.connect(func(id: Variant) -> void: _on_position_touched(int(id)))
	picker.drag_started.connect(_on_peca_pega)
	picker.drag_moved.connect(_on_peca_movida)
	picker.drag_ended.connect(_on_peca_solta)


func _apontar_picker() -> void:
	var alvos: Dictionary = {}
	for pt in range(1, 25):
		alvos[pt] = [
			board_root.to_global(_get_checker_stack_pos(pt, 0)),
			board_root.to_global(_get_checker_stack_pos(pt, 1)),
			board_root.to_global(_get_checker_stack_pos(pt, 2)),
			board_root.to_global(_get_checker_stack_pos(pt, 3)),
			board_root.to_global(_get_checker_stack_pos(pt, 4)),
		]
	alvos[Rules.BAR_POS] = [
		board_root.to_global(_get_bar_pos(Rules.PLAYER_WHITE, 0)),
		board_root.to_global(_get_bar_pos(Rules.PLAYER_WHITE, 2)),
		board_root.to_global(_get_bar_pos(Rules.PLAYER_BLACK, 0)),
		board_root.to_global(_get_bar_pos(Rules.PLAYER_BLACK, 2)),
	]
	alvos[Rules.BEAR_OFF_POS] = [
		board_root.to_global(_get_bear_off_pos(Rules.PLAYER_WHITE, 0)),
		board_root.to_global(_get_bear_off_pos(Rules.PLAYER_WHITE, 3)),
		board_root.to_global(_get_bear_off_pos(Rules.PLAYER_BLACK, 0)),
		board_root.to_global(_get_bear_off_pos(Rules.PLAYER_BLACK, 3)),
	]
	picker.set_targets(alvos)


## Pinta o tabuleiro com o que da para fazer: a ponta escolhida, os destinos e,
## depois de rolar, as pontas de onde da para pegar uma peca. E o que a camada
## 2D contava com bordas coloridas; agora e a moldura do proprio tabuleiro.
func _paint_halos() -> void:
	if point_halos == null:
		return
	_clear_all_highlights()
	var destinos := {}
	for dest in valid_destinations:
		destinos[int(dest["to"])] = true
	var na_barra := has_rolled_dice \
		and Rules.has_checkers_on_bar(game_state, current_player)
	var minha_vez := _minha_vez()

	var origins := {}
	if has_rolled_dice and minha_vez:
		for move in Rules.get_turn_moves(game_state, current_player, available_moves):
			origins[move.from] = true
	for pt in range(1, 25):
		var cor := Color.TRANSPARENT
		if pt == selected_pos:
			cor = Tokens3D.COLOR_SELECTED
		elif destinos.has(pt):
			_anel(_pouso(pt), Tokens3D.COLOR_VALID)
			cor = Tokens3D.COLOR_VALID
		elif origins.has(pt):
			var topo := _top_checker_node(pt)
			if topo != null:
				_anel(topo.position, Tokens3D.COLOR_HINT)
		if cor.a > 0.0:
			point_halos.light(pt - 1, cor)

	# Barra e saida: as mesmas tres cores das pontas. A barra com peca propria
	# depois de rolar e "da para pegar" -- e obrigatoria, alias.
	if bar_halo:
		var cor_barra := Color.TRANSPARENT
		if selected_pos == Rules.BAR_POS:
			cor_barra = Tokens3D.COLOR_SELECTED
		elif destinos.has(Rules.BAR_POS):
			cor_barra = Tokens3D.COLOR_VALID
		elif na_barra and minha_vez:
			cor_barra = Tokens3D.COLOR_HINT
		bar_halo.light(0, cor_barra)
	if bear_halo:
		bear_halo.position.z = 0.0 if current_player == Rules.PLAYER_WHITE else -(HALF_Z + 0.68)
		bear_halo.light(0, Tokens3D.COLOR_VALID if destinos.has(Rules.BEAR_OFF_POS) else Color.TRANSPARENT)


## Onde a proxima peca de quem joga assenta: numa peca sozinha do rival ela
## toma o lugar.
func _pouso(pt: int) -> Vector3:
	if pt == Rules.BEAR_OFF_POS:
		return _get_bear_off_pos(current_player, Rules.get_borne_count(game_state, current_player))
	var valor: int = int(game_state["board"][pt])
	var minhas := valor > 0 if current_player == Rules.PLAYER_WHITE else valor < 0
	return _get_checker_stack_pos(pt, absi(valor) if minhas else 0)


## Um aro em volta da peca que pode sair ou do lugar onde ela assenta.
func _anel(centro: Vector3, cor: Color) -> void:
	var aro := MeshInstance3D.new()
	var malha := TorusMesh.new()
	malha.inner_radius = CHECKER_RADIUS * 0.94
	malha.outer_radius = CHECKER_RADIUS * 1.12
	malha.rings = 36
	malha.ring_segments = 6
	aro.mesh = malha
	aro.material_override = _tinta(cor)
	aro.position = centro + Vector3.UP * (CHECKER_HEIGHT * 0.5 if cor == Tokens3D.COLOR_HINT else 0.02)
	highlights_root.add_child(aro)


func _tinta(cor: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = cor
	return mat


## Contra a máquina ela joga de pretas. Em rede quem está do outro lado é gente.
func _vez_da_ia() -> bool:
	return is_vs_ai and not em_rede and current_player == Rules.PLAYER_BLACK


## O toque daqui vale agora? Na dupla local vale sempre.
func _minha_vez() -> bool:
	return current_player == net_side() if em_rede else not _vez_da_ia()


func _frase_da_vez() -> String:
	return tr("NET_YOUR_TURN") if _minha_vez() else tr("NET_THEIR_TURN") % net_opponent_name()


## As jogadas do outro lado esperam o dado parar, a peça pousar e a vez sem
## jogada passar. Fora de ordem elas seriam recusadas.
func net_busy() -> bool:
	return is_animating or _passando


func _clear_dice() -> void:
	available_moves.clear()
	dice_roll_result.clear()
	_render_dice_ui()
	for die in dice_nodes:
		die.cancel_roll()
		die.hide()


func _start_new_game() -> void:
	# Em rede o anfitrião recomeça a rodada com a peça ainda no dedo do outro.
	picker.cancel_drag()
	_drag_node = null
	_drag_from = -99
	game_over = false
	is_animating = false
	_passando = false
	em_rede = net_active()
	TableGlyph.apply(btn_mode_toggle, TableGlyph.Kind.MACHINE if is_vs_ai else TableGlyph.Kind.PEOPLE,
		tr("MODE_VS_AI") if is_vs_ai else tr("MODE_TWO_PLAYERS"))
	assento.winner = false
	assento.play(TableSeat.Kind.REST)
	btn_mode_toggle.visible = not em_rede
	btn_diff_toggle.visible = is_vs_ai and not em_rede
	btn_undo.visible = not em_rede
	current_player = Rules.PLAYER_WHITE
	has_rolled_dice = false
	selected_pos = -99
	valid_destinations.clear()
	_clear_dice()
	turn_history.clear()
	move_step_history.clear()
	turn_count = 0
	shell.timer.reset()
	shell.timer.start()
	ai_level = DifficultyManager.get_level(game_id)
	_pintar_degrau()

	game_state = Rules.create_initial_state()
	_sync_all_checkers_3d()
	_clear_all_highlights()
	_update_ui_stats()

	btn_restart.hide()
	btn_undo.disabled = true
	btn_roll_dice.disabled = not _minha_vez()
	btn_roll_dice.visible = _minha_vez()
	_acomodar()

	set_status(_frase_da_vez() if em_rede else tr("BACKGAMMON_START"))

# ---------------------------------------------------------------------------
# Sincronização 3D das Peças
# ---------------------------------------------------------------------------

func _placar_da_canaleta(player: int) -> void:
	var label := Label3D.new()
	label.text = "%d/15" % Rules.get_borne_count(game_state, player)
	label.font_size = 56
	label.pixel_size = 0.0044
	label.outline_size = 0
	label.modulate = Color("f3e2b8")
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position = Vector3(TRAY_X, 0.24, 0.34 if player == Rules.PLAYER_WHITE else -0.34)
	pieces_root.add_child(label)


func _por_peca(player: int, onde: Vector3) -> Node3D:
	var node := Checker.make(player)
	node.position = onde
	pieces_root.add_child(node)
	checker_nodes.append(node)
	return node


func _sync_all_checkers_3d() -> void:
	for c in pieces_root.get_children():
		c.queue_free()
	checker_nodes.clear()
	_erguida = null
	var board: Array = game_state["board"]
	for pt in range(1, 25):
		var val: int = int(board[pt])
		for i in absi(val):
			var node := _por_peca(Rules.PLAYER_WHITE if val > 0 else Rules.PLAYER_BLACK, _get_checker_stack_pos(pt, i))
			if i == absi(val) - 1 and i >= 5:
				node.engrave(i + 1)
	for player in [Rules.PLAYER_WHITE, Rules.PLAYER_BLACK]:
		_placar_da_canaleta(player)
		for i in Rules.get_bar_count(game_state, player):
			_por_peca(player, _get_bar_pos(player, i))
		for i in Rules.get_borne_count(game_state, player):
			_por_peca(player, _get_bear_off_pos(player, i)).rotation.x = _bear_tilt(player)


# ---------------------------------------------------------------------------
# Lógica de Turnos e Rolagem de Dados
# ---------------------------------------------------------------------------

func _on_btn_roll_dice_pressed() -> void:
	if has_rolled_dice or is_animating or game_over or not _minha_vez():
		return

	if AudioManager:
		AudioManager.play_click()

	var rolagem := Rules.roll_dice()
	if em_rede:
		net_send({"t": "roll", "d1": rolagem["d1"], "d2": rolagem["d2"]})
	_rolar(rolagem)


## Mostra a rolagem e abre a vez, ou a passa se não houver jogada. É o mesmo
## caminho para os dados daqui e para os que chegam pela rede.
func _rolar(rolagem: Dictionary) -> void:
	var round_id := _round_serial
	btn_roll_dice.disabled = true
	is_animating = true

	dice_roll_result = rolagem
	available_moves = (dice_roll_result["moves"] as Array).duplicate()
	has_rolled_dice = true

	# Salva snapshot para permitir Desfazer durante o turno
	turn_history = [Rules.clone_state(game_state)]
	move_step_history.clear()
	btn_undo.disabled = true

	# A partida em rede pode acabar com o dado no ar.
	await _lancar_dados()
	if not _same_round(round_id) or game_over:
		return

	is_animating = false
	_render_dice_ui()
	_paint_halos()

	# Verifica se há qualquer jogada legal possível
	var legal_moves := Rules.get_all_legal_single_moves(game_state, current_player, available_moves)
	if legal_moves.is_empty():
		if em_rede:
			set_status(tr("NET_YOU_PASS" if _minha_vez() else "NET_THEY_PASS") % net_opponent_name())
		else:
			set_status(tr("BACKGAMMON_NO_MOVES"))
		_passando = true
		await get_tree().create_timer(1.2).timeout
		if not _same_round(round_id) or game_over:
			return
		_passando = false
		_finish_turn()
	else:
		btn_roll_dice.hide()
		if not _minha_vez():
			return
		if Rules.has_checkers_on_bar(game_state, current_player):
			_select_position(Rules.BAR_POS)
		else:
			set_status(tr("BACKGAMMON_PICK_CHECKER"))


## Apaga no campo os dados que a vez ja gastou.
func _render_dice_ui() -> void:
	var restantes := available_moves.duplicate()
	for die in dice_nodes:
		if not die.visible or die.is_rolling:
			continue
		var onde := restantes.find(die.current_value)
		if onde >= 0:
			restantes.remove_at(onde)
		die.mesh_instance.material_override = MaterialFactory3D.get_ivory() if onde >= 0 else _dado_gasto


func _on_position_touched(pt: int) -> void:
	if game_over or is_animating or not has_rolled_dice or not _minha_vez():
		return

	# Se clicou em um destino válido para a peça atualmente selecionada
	for dest in valid_destinations:
		if dest["to"] == pt:
			_jogar_daqui(selected_pos, dest)
			return

	# Caso contrário, tenta selecionar a peça na posição tocada
	_select_position(pt)


func _select_position(pt: int) -> void:
	_clear_all_highlights()
	selected_pos = -99
	valid_destinations.clear()

	if available_moves.is_empty():
		return

	# Se houver peças na Barra, é obrigatório selecionar a Barra
	if Rules.has_checkers_on_bar(game_state, current_player) and pt != Rules.BAR_POS:
		set_status(tr("BACKGAMMON_MUST_REENTER"))
		_select_position(Rules.BAR_POS)
		return

	# Verifica se a posição possui peças do jogador atual
	var board: Array = game_state["board"]
	var has_piece := false
	if pt == Rules.BAR_POS:
		has_piece = Rules.has_checkers_on_bar(game_state, current_player)
	elif pt >= 1 and pt <= 24:
		var val: int = int(board[pt])
		has_piece = (val > 0) if current_player == Rules.PLAYER_WHITE else (val < 0)

	if not has_piece:
		set_status(tr("BACKGAMMON_PICK_CHECKER"))
		_paint_halos()
		return

	# Calcula destinos válidos
	var moves: Array[Dictionary] = []
	for lance in Rules.get_turn_moves(game_state, current_player, available_moves):
		if lance["from"] == pt and not moves.any(func(m: Dictionary) -> bool: return m["to"] == lance["to"]):
			moves.append(lance)
	if moves.is_empty():
		set_status(tr("BACKGAMMON_NO_MOVE_HERE"))
		_paint_halos()
		return

	selected_pos = pt
	valid_destinations = moves
	_paint_halos()
	_erguida = _top_checker_node(pt)
	if _erguida != null:
		_erguida.set_lift(true)

	if pt == Rules.BAR_POS:
		set_status(tr("BACKGAMMON_BAR_PICKED"))
	else:
		set_status(tr("BACKGAMMON_POINT_PICKED") % pt)


## A peca do topo de uma posicao, pela posicao esperada dela: as pecas sao
## refeitas a cada jogada e nao guardam de que ponta sao.
func _top_checker_node(pt: int) -> Node3D:
	var esperado := Vector3.INF
	var board: Array = game_state.get("board", [])
	if pt == Rules.BAR_POS:
		var na_barra: int = int(game_state.get("bar_white" if current_player == Rules.PLAYER_WHITE else "bar_black", 0))
		if na_barra > 0:
			esperado = _get_bar_pos(current_player, na_barra - 1)
	elif pt >= 1 and pt <= 24 and pt < board.size():
		var quantas: int = absi(int(board[pt]))
		if quantas > 0:
			esperado = _get_checker_stack_pos(pt, quantas - 1)
	if esperado == Vector3.INF:
		return null
	return _peca_em(esperado)


func _peca_em(onde: Vector3) -> Node3D:
	for node in checker_nodes:
		if is_instance_valid(node) and node.position.distance_to(onde) < 0.01:
			return node
	return null


func _on_peca_pega(id: Variant) -> void:
	var pt: int = int(id)
	if game_over or is_animating or not has_rolled_dice or not _minha_vez():
		picker.cancel_drag()
		return
	_select_position(pt)
	# A selecao pode ter sido recusada (ponta vazia, sem jogada) ou redirigida
	# para a barra; so a peca da ponta escolhida de fato sobe com o dedo.
	if selected_pos != pt:
		picker.cancel_drag()
		return
	var node: Node3D = _top_checker_node(pt)
	if node == null:
		picker.cancel_drag()
		return
	_drag_node = node
	_drag_from = pt


func _on_peca_movida(_from_id: Variant, _over: Variant, world: Vector3) -> void:
	if _drag_node == null or not is_instance_valid(_drag_node) or world == Vector3.INF:
		return
	var local: Vector3 = board_root.to_local(world)
	_drag_node.position = Vector3(local.x, _drag_node.position.y, local.z)


func _on_peca_solta(_from_id: Variant, to: Variant) -> void:
	var node: Node3D = _drag_node
	var origem: int = _drag_from
	_drag_node = null
	_drag_from = -99
	if node == null:
		return
	_solta_em = node.position
	if to != null and selected_pos == origem and not game_over:
		var destino: int = int(to)
		for dest in valid_destinations:
			if int(dest["to"]) == destino:
				_jogar_daqui(origem, dest)
				return
	# Soltou fora de um destino: as pecas voltam ao lugar e a selecao fica de
	# pe para quem prefere os dois toques.
	_solta_em = Vector3.INF
	_sync_all_checkers_3d()
	_paint_halos()


func _clear_all_highlights() -> void:
	if point_halos:
		point_halos.clear()
	for child in highlights_root.get_children():
		if not child is CellHalo3D:
			child.queue_free()
	if is_instance_valid(_erguida):
		_erguida.set_lift(false)
	_erguida = null
	if bar_halo:
		bar_halo.clear()
	if bear_halo:
		bear_halo.clear()


# ---------------------------------------------------------------------------
# Execução e Animação de Movimento
# ---------------------------------------------------------------------------

## O lance da pessoa daqui. Em rede viajam a origem e o dado gasto: o destino
## sai dos dois, e o outro lado confere pela própria mesa.
func _jogar_daqui(from_pos: int, move_data: Dictionary) -> void:
	if em_rede:
		net_send({"t": "move", "from": from_pos, "die": int(move_data["die"])})
	_execute_player_move(from_pos, move_data)


func _on_net_move(payload: Dictionary) -> void:
	if not em_rede or game_over or net_busy() or _minha_vez():
		return
	match payload.get("t"):
		"roll":
			var d1: Variant = payload.get("d1")
			var d2: Variant = payload.get("d2")
			if not has_rolled_dice and _dado_valido(d1) and _dado_valido(d2):
				_rolar(Rules.roll_of(d1, d2))
		"move":
			var de: Variant = payload.get("from")
			var dado: Variant = payload.get("die")
			if not has_rolled_dice or not de is int or not dado is int:
				return
			for lance in Rules.get_turn_moves(game_state, current_player, available_moves):
				if lance["from"] == de and lance["die"] == dado:
					_jogar_de_la(lance)
					return


func _dado_valido(valor: Variant) -> bool:
	return valor is int and valor >= 1 and valor <= 6


## O lance de quem está do outro lado: a peça anda à vista antes de a mesa mudar.
func _jogar_de_la(lance: Dictionary) -> void:
	var round_id := _round_serial
	is_animating = true
	_animar_lance(lance)
	await get_tree().create_timer(0.65).timeout
	if not _same_round(round_id) or game_over:
		return
	_execute_player_move(lance["from"], lance, false)


func _animar_lance(lance: Dictionary) -> void:
	_clear_all_highlights()
	var piece := _top_checker_node(lance.from)
	if piece == null:
		return
	var fim := _pouso(lance.to)
	_anel(fim, Tokens3D.COLOR_VALID)
	if WalletService.animations_enabled():
		piece.fly(piece.position, fim, 0.0, _bear_tilt(current_player) if lance.to == Rules.BEAR_OFF_POS else 0.0, 0.8, 0.45)


## Ha uma peca sozinha do rival no destino?
func _vai_bater(lance: Dictionary) -> bool:
	return lance["to"] != Rules.BEAR_OFF_POS and Rules.is_enemy_blot(game_state, lance["to"], current_player)


## Depois de a mesa mudar: a peca batida sai da ponta e vai para a barra.
func _animar_batida(pt: int, espera: float) -> void:
	if not em_rede and is_vs_ai:
		assento.play(TableSeat.Kind.LOSS if current_player == Rules.PLAYER_WHITE else TableSeat.Kind.CHECK)
	var rival := 3 - current_player
	var fim := _get_bar_pos(rival, Rules.get_bar_count(game_state, rival) - 1)
	var node := _peca_em(fim)
	if node != null and WalletService.animations_enabled():
		node.fly(_get_checker_stack_pos(pt, 0), fim, 0.0, 0.0, 0.9, 0.40, espera)


func _execute_player_move(from_pos: int, move_data: Dictionary, voar := true) -> void:
	var die: int = int(move_data["die"])
	var to_pos: int = int(move_data["to"])

	var peca := _top_checker_node(from_pos)
	var inicio := _solta_em
	var arrastada := inicio != Vector3.INF
	_solta_em = Vector3.INF
	if not arrastada and peca != null:
		inicio = peca.position
	var fim := _pouso(to_pos)
	var bateu := _vai_bater(move_data)

	_clear_all_highlights()
	selected_pos = -99
	valid_destinations.clear()
	is_animating = true

	# Registra histórico para desfazer
	turn_history.append(Rules.clone_state(game_state))
	move_step_history.append({"from": from_pos, "die": die, "to": to_pos, "dice": available_moves.duplicate()})
	btn_undo.disabled = false

	# Aplica nas regras
	Rules.apply_move_inplace(game_state, current_player, from_pos, die)

	# Consome o dado utilizado
	var die_idx: int = available_moves.find(die)
	if die_idx != -1:
		available_moves.remove_at(die_idx)
	_render_dice_ui()

	if AudioManager:
		AudioManager.play_click()

	_sync_all_checkers_3d()
	if voar and WalletService.animations_enabled() and inicio != Vector3.INF:
		var chegada := _peca_em(fim)
		if chegada != null:
			chegada.fly(inicio, fim, 0.0, chegada.rotation.x, 0.12 if arrastada else 0.7, 0.16 if arrastada else 0.34)
	if bateu:
		_animar_batida(to_pos, 0.0 if not voar else (0.10 if arrastada else 0.26))
	_update_ui_stats()

	is_animating = false

	# Verifica fim de jogo
	if Rules.is_game_over(game_state):
		_handle_game_over(current_player)
		return

	# Se todos os dados foram consumidos ou não há mais jogadas possíveis
	var remaining_moves := Rules.get_all_legal_single_moves(game_state, current_player, available_moves)
	if available_moves.is_empty() or remaining_moves.is_empty():
		_finish_turn()
	elif _minha_vez():
		if Rules.has_checkers_on_bar(game_state, current_player):
			_select_position(Rules.BAR_POS)
		else:
			set_status(tr("BACKGAMMON_MOVED"))
			_paint_halos()


func _finish_turn() -> void:
	var round_id := _round_serial
	_clear_all_highlights()
	selected_pos = -99
	valid_destinations.clear()
	_clear_dice()
	has_rolled_dice = false
	btn_undo.disabled = true

	turn_count += 1
	current_player = 3 - current_player # Alterna 1 <-> 2

	_update_ui_stats()
	_paint_halos()

	if em_rede:
		btn_roll_dice.disabled = not _minha_vez()
		btn_roll_dice.visible = _minha_vez()
		set_status(_frase_da_vez())
	elif _vez_da_ia():
		btn_roll_dice.disabled = true
		btn_roll_dice.hide()
		set_status(tr("BACKGAMMON_AI_TURN"))
		await get_tree().create_timer(0.6).timeout
		if not _same_round(round_id):
			return
		_play_ai_turn()
	else:
		btn_roll_dice.disabled = false
		btn_roll_dice.show()
		var player_name := tr("BACKGAMMON_P1") if is_vs_ai else tr("SCORE_PLAYER_%d" % current_player)
		set_status(tr("BACKGAMMON_YOUR_TURN") % player_name)


# ---------------------------------------------------------------------------
# Turno da IA
# ---------------------------------------------------------------------------

func _play_ai_turn() -> void:
	var round_id := _round_serial
	if game_over:
		return

	is_animating = true

	# Rolagem dos dados da IA
	dice_roll_result = Rules.roll_dice()
	available_moves = (dice_roll_result["moves"] as Array).duplicate()
	await _lancar_dados()
	if not _same_round(round_id):
		return
	_render_dice_ui()

	var ai_sequence := Rules.get_ai_turn(game_state, Rules.PLAYER_BLACK, available_moves, ai_level)

	if ai_sequence.is_empty():
		set_status(tr("BACKGAMMON_AI_NO_MOVES"))
		await get_tree().create_timer(1.0).timeout
		if not _same_round(round_id):
			return
	else:
		for mv in ai_sequence:
			if game_over:
				break
			set_status(tr("BACKGAMMON_AI_MOVING") % [
				tr("BACKGAMMON_BAR") if mv["from"] == 0 else str(mv["from"]),
				tr("BACKGAMMON_BEAR_OFF") if mv["to"] == 25 else str(mv["to"])
			])
			_animar_lance(mv)
			await get_tree().create_timer(0.65).timeout
			if not _same_round(round_id):
				return

			var bateu := _vai_bater(mv)
			Rules.apply_move_inplace(game_state, Rules.PLAYER_BLACK, mv["from"], mv["die"])
			var d_idx: int = available_moves.find(mv["die"])
			if d_idx != -1:
				available_moves.remove_at(d_idx)
			_render_dice_ui()

			if AudioManager:
				AudioManager.play_click()

			_sync_all_checkers_3d()
			if bateu:
				_animar_batida(mv["to"], 0.0)
			_update_ui_stats()

			if Rules.is_game_over(game_state):
				is_animating = false
				_handle_game_over(Rules.PLAYER_BLACK)
				return

	is_animating = false
	_finish_turn()


# ---------------------------------------------------------------------------
# Controles de UI, Desfazer e Configurações
# ---------------------------------------------------------------------------

func _on_btn_undo_pressed() -> void:
	if em_rede or game_over or not has_rolled_dice or turn_history.size() <= 1 or is_animating:
		return

	if AudioManager:
		AudioManager.play_click()

	# Reverte para o estado anterior da rodada
	var prev_state: Dictionary = turn_history.pop_back()
	game_state = Rules.clone_state(prev_state)

	var last_mv: Dictionary = move_step_history.pop_back()
	available_moves.assign(last_mv.dice)

	_sync_all_checkers_3d()
	_clear_all_highlights()
	_render_dice_ui()
	_update_ui_stats()

	selected_pos = -99
	valid_destinations.clear()
	btn_undo.disabled = (turn_history.size() <= 1)
	_paint_halos()

	if Rules.has_checkers_on_bar(game_state, current_player):
		_select_position(Rules.BAR_POS)
	else:
		set_status(tr("BACKGAMMON_UNDONE"))


func _on_btn_mode_toggle_pressed() -> void:
	_request_reset(true)


func _request_reset(change_mode: bool) -> void:
	# O convidado não descarta partida nenhuma: o `BaseGame` só avisa que, no
	# meio dela, quem recomeça é o anfitrião.
	if em_rede and not game_over and not NetworkManager.is_host():
		restart_game()
		return
	var action := func():
		if change_mode:
			is_vs_ai = not is_vs_ai
		restart_game()
	if not game_over and (has_rolled_dice or turn_count > 0 or is_animating):
		_confirm_restart(action)
	else:
		action.call()


## Degraus em que o botao para. Um por faixa de `DifficultyManager.tier_name()`:
## o botao passeia pelas cinco faixas em vez de por tres nomes proprios.
const DEGRAUS_DO_BOTAO := [2, 4, 6, 8, 10]


## O botao empurra a escada para a proxima faixa. Quem grava e o
## DifficultyManager, entao a escolha sobrevive a fechar a cena -- coisa que o
## campo `ai_difficulty` nunca fez.
func _on_btn_diff_toggle_pressed() -> void:
	if AudioManager:
		AudioManager.play_click()

	var proximo: int = DEGRAUS_DO_BOTAO[0]
	for degrau in DEGRAUS_DO_BOTAO:
		if degrau > ai_level:
			proximo = degrau
			break

	DifficultyManager.set_level(game_id, proximo)
	ai_level = DifficultyManager.get_level(game_id)
	_pintar_degrau()


func _pintar_degrau() -> void:
	if btn_diff_toggle != null:
		btn_diff_toggle.text = "%d/10" % ai_level
	_pintar_assento()


func _on_btn_rematch_pressed() -> void:
	_request_reset(false)


func _update_ui_stats() -> void:
	var white_pip := Rules.calculate_pip_count(game_state, Rules.PLAYER_WHITE)
	var black_pip := Rules.calculate_pip_count(game_state, Rules.PLAYER_BLACK)
	if em_rede:
		var sou_brancas := net_side() == Rules.PLAYER_WHITE
		set_duel_score(white_pip if sou_brancas else black_pip, black_pip if sou_brancas else white_pip,
			"SCORE_YOU", net_opponent_name())
	elif is_vs_ai:
		set_duel_score(white_pip, black_pip)
	else:
		set_duel_score(white_pip, black_pip, "SCORE_PLAYER_1", "SCORE_PLAYER_2")
	shell.set_level("")
	_pintar_assento()


# ---------------------------------------------------------------------------
# Fim de Jogo e Gamificação
# ---------------------------------------------------------------------------

func _handle_game_over(winner: int) -> void:
	game_over = true
	shell.timer.stop()
	_clear_all_highlights()
	btn_roll_dice.hide()
	btn_undo.disabled = true

	var win_type := Rules.get_win_type(game_state, winner)
	assento.active = false
	assento.react(-1 if winner == (net_side() if em_rede else Rules.PLAYER_WHITE) else 1)
	var is_player_win := (winner == Rules.PLAYER_WHITE)

	var win_type_title := tr("BACKGAMMON_WIN_SINGLE")
	var multiplier := 1
	if win_type == "gammon":
		win_type_title = tr("BACKGAMMON_WIN_GAMMON")
		multiplier = 2
	elif win_type == "backgammon":
		win_type_title = tr("BACKGAMMON_WIN_BACKGAMMON")
		multiplier = 3

	var msg := ""
	if em_rede:
		var venci := winner == net_side()
		msg = tr("RESULT_YOU_WIN") if venci else tr("NET_OPPONENT_WINS") % net_opponent_name()
		finish_game(msg + " · " + win_type_title, venci, {"mode": "online"})
		return
	if not is_vs_ai:
		msg = tr("PLAYER_WINS") % winner + " · " + win_type_title
	elif is_player_win:
		msg = tr("BACKGAMMON_YOU_WIN") % win_type_title
	else:
		msg = tr("BACKGAMMON_AI_WIN") % win_type_title

	var xp_reward: int = (60 * multiplier) if is_player_win else 15
	finish_game(msg, is_player_win, {
		"xp": xp_reward,
		"mode": "solo" if is_vs_ai else "versus",
		"win_type": win_type,
		"turns": turn_count,
		"time": shell.timer.get_time(),
	})


func net_waiting_me() -> bool:
	return _minha_vez()
