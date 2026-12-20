extends BaseGame

## LudoGame: Ludo 3D com Tabuleiro em Cruz Colorido, Peões Esculpidos e Dado 3D Físico

const PLAYER_NAMES = ["LUDO_P_RED", "LUDO_P_BLUE", "LUDO_P_GREEN", "LUDO_P_YELLOW"]
const PLAYER_MAT_NAMES = ["plastic_red", "plastic_blue", "plastic_green", "plastic_yellow"]
const START_OFFSETS = [0, 7, 14, 21]

## Cor de cada base. O codigo pintava os quatro quadrantes de cinza enquanto o
## comentario dizia "Vermelho/Azul/Verde/Amarelo": sem cor, quem joga nao acha
## a propria base nem entende de onde os peoes saem.
const QUAD_COLORS := [
	Color(0.72, 0.18, 0.16),
	Color(0.16, 0.36, 0.72),
	Color(0.18, 0.56, 0.28),
	Color(0.86, 0.70, 0.14),
]
const TRACK_LENGTH = 28
const PAWNS_PER_PLAYER = 4

## Quantas vezes se rola o dado quando TODOS os peoes estao na base. E a regra
## oficial, e nao um favor: sair da base exige 6, entao com uma tirada so o
## jogador via "sem jogadas" em 5 de 6 rodadas de abertura e o tabuleiro nao se
## mexia -- que foi exatamente o defeito relatado.
const TENTATIVAS_NA_BASE = 3

var players_pawns = [
	[-1, -1, -1, -1], # Jogador
	[-1, -1, -1, -1], # IA Azul
	[-1, -1, -1, -1], # IA Verde
	[-1, -1, -1, -1]  # IA Amarelo
]

## Tiradas que ainda restam nesta vez, para a regra das tentativas na base.
var tentativas_restantes: int = 1

var current_turn: int = 0
var last_roll: int = 0
var can_roll: bool = true

## Degrau de 1 a 10 do DifficultyManager, o mesmo para as tres IAs.
var ai_level: int = DifficultyManager.DEFAULT_LEVEL

## Dois no mesmo aparelho. O Ludo tem quatro assentos; a mesa de dois usa os
## dois opostos -- vermelho e verde --, que e como se joga um Ludo de dois de
## verdade. Os outros dois nao entram na roda e os peoes deles somem da mesa,
## porque peao parado na base parece peao esquecido, nao cadeira vazia.
var vs_ai: bool = true
var pawns_3d = [[], [], [], []]

## Anel na casa de destino de cada peao que pode andar, e o arrasto do peao
## ate la. Levantar o peao dizia QUAL pode andar; nada dizia para ONDE, e a
## unica maneira de escolher era uma tira de botoes "Peao 1".."Peao 4" no pe da
## tela -- um rotulo que nao aponta para peao nenhum do tabuleiro, e que obriga
## a olhar para baixo no meio da jogada. Os botoes sairam: escolhe-se o peao
## tocando NELE, ou no anel da casa de destino, ou arrastando um ate o outro.
## O anel e o mesmo do Board3D; o arrasto e o mesmo `DragPicker3D` das Damas e
## do Gamao.
var halos: CellHalo3D = null
var picker: DragPicker3D = null

## Os peoes do jogador que podem andar com a tirada corrente (vazio fora da
## escolha), e o que esta na mao.
var _movable_atual: Array = []
var _drag_idx: int = -1

const ALTURA_DA_CASA := 0.17
var _choices: Array[Button] = []
var _badges: Array[Label3D] = []


@onready var board_root: Node3D = $BoardRoot
@onready var pawns_root: Node3D = $PawnsRoot
@onready var dice_3d: Dice3D = $Dice3D
@onready var btn_dice: Button = $UI/DiceArea/BtnDice
@onready var shell: GameShell = $GameShell

func _ready() -> void:
	env_3d = $TabletopEnvironment3D
	status_label = shell.status_label
	btn_restart = shell.btn_restart
	shell.restart_requested.connect(_on_btn_restart_pressed)
	ai_level = DifficultyManager.get_level(game_id)
	_setup_3d_ludo_board()
	_setup_3d_pawns()
	halos = CellHalo3D.new()
	board_root.add_child(halos)
	halos.setup(PAWNS_PER_PLAYER, 0.25)
	for i in 2:
		var choice := Button.new()
		choice.custom_minimum_size = Vector2(156, 88)
		choice.hide()
		$UI/DiceArea.add_child(choice)
		_choices.append(choice)
	btn_dice.add_theme_color_override("font_disabled_color", Color.WHITE)
	_setup_picker()
	if top_bar != null:
		top_bar.oferecer_modo(vs_ai)
		top_bar.mode_pressed.connect(_on_modo_trocado)
	register_mobile_band($UI/DiceArea, &"bottom", 12.0)
	dice_3d.roll_finished.connect(_on_dice_roll_finished)
	# O tabuleiro tem 6,5 unidades; sem isto a camera usava as 6x6 padrao com a
	# area util errada e sobrava meia tela de feltro vazio.
	# Sem tema proprio a cena herda o `casino_green`, mesa de carteado, cujo teto de
	# inclinacao de camera e 56 graus para a face da carta nao achatar. Isto aqui e
	# tabuleiro: em retrato quem manda e a largura, a camera quer deitar mais para
	# aproveitar a altura que sobra, e batia nesse teto. Os outros temas herdam os
	# 74 graus do padrao.
	env_3d.apply_theme(GameTheme3D.bright_playroom())

	fit_table(Vector2(6.7, 6.7))
	_start_new_game()

func _side_controls() -> bool:
	var vp := get_viewport_rect().size
	return vp.x >= 960 and vp.x > vp.y


func _bottom_band_height() -> float:
	return 0.0 if _side_controls() else super()


func _layout_mobile_bands() -> void:
	super()
	if mobile_hud_metrics == null or not is_node_ready():
		return
	var area := $UI/DiceArea as HBoxContainer
	var side := _side_controls()
	area.set_meta("mobile_hud_band", "content" if side else "bottom")
	btn_dice.custom_minimum_size.x = 210 if side else 320
	btn_dice.add_theme_font_size_override("font_size", 21 if side else 28)
	for choice in _choices:
		choice.custom_minimum_size.x = 100 if side else 156
		choice.add_theme_font_size_override("font_size", 17 if side else 26)
	if side:
		var rect := mobile_hud_metrics.content_rect
		area.size = Vector2(218, 88)
		area.position = Vector2(rect.end.x - 230, rect.get_center().y)


func _setup_3d_ludo_board() -> void:
	for c in board_root.get_children(): c.queue_free()

	var surface_layer := _new_visual_layer(&"BoardSurface")
	var border := MeshInstance3D.new()
	var border_box := BoxMesh.new()
	border_box.size = Vector3(6.78, 0.20, 6.78)
	border.mesh = border_box
	border.position = Vector3(0.0, -0.10, 0.0)
	border.material_override = MaterialFactory3D.get_plastic(Color(0.78, 0.48, 0.16), true)
	surface_layer.add_child(border)

	var base := MeshInstance3D.new()
	var base_box := BoxMesh.new()
	base_box.size = Vector3(6.58, 0.18, 6.58)
	base.mesh = base_box
	base.position = Vector3(0.0, -0.005, 0.0)
	base.material_override = MaterialFactory3D.get_plastic(Color(0.055, 0.09, 0.16), false)
	surface_layer.add_child(base)

	var home_layer := _new_visual_layer(&"HomeZones")
	var quad_offsets := [
		Vector3(-1.8, 0.0, 1.8),
		Vector3(-1.8, 0.0, -1.8),
		Vector3(1.8, 0.0, -1.8),
		Vector3(1.8, 0.0, 1.8)
	]
	for p in range(4):
		var zone := Node3D.new()
		zone.name = "Home%d" % p
		zone.position = quad_offsets[p]
		home_layer.add_child(zone)

		var frame := MeshInstance3D.new()
		var frame_box := BoxMesh.new()
		frame_box.size = Vector3(2.58, 0.045, 2.58)
		frame.mesh = frame_box
		frame.position.y = 0.075
		frame.material_override = MaterialFactory3D.get_paper(Color(0.82, 0.86, 0.92))
		zone.add_child(frame)

		var fill := MeshInstance3D.new()
		var fill_box := BoxMesh.new()
		fill_box.size = Vector3(2.40, 0.040, 2.40)
		fill.mesh = fill_box
		fill.position.y = 0.10
		fill.material_override = MaterialFactory3D.get_plastic(QUAD_COLORS[p].darkened(0.35), false)
		zone.add_child(fill)

	_desenhar_pista()


func _new_visual_layer(layer_name: StringName) -> Node3D:
	var layer := Node3D.new()
	layer.name = str(layer_name)
	board_root.add_child(layer)
	return layer


func visual_layer(layer_name: StringName) -> Node:
	return board_root.get_node_or_null(NodePath(str(layer_name)))


## As vinte e oito casas do percurso, mais as quatro retas finais.
##
## O traçado sempre existiu -- é um círculo de raio 2,4 que
## `_get_track_position_3d()` calcula --, mas nada dele era desenhado: quem
## olhava o tabuleiro via quatro quadrados coloridos e uma cruz de madeira, e
## não tinha como saber por onde o peão anda nem onde ele entra.
func _desenhar_pista() -> void:
	var casa := MeshBuilder3D.disc_token(0.25, 0.03)
	var track_layer := visual_layer(&"Track")
	if track_layer == null:
		track_layer = _new_visual_layer(&"Track")
	var finish_layer := visual_layer(&"FinishLanes")
	if finish_layer == null:
		finish_layer = _new_visual_layer(&"FinishLanes")
	var goal_layer := visual_layer(&"Goal")
	if goal_layer == null:
		goal_layer = _new_visual_layer(&"Goal")

	# A casa de largada de cada cor recebe a cor dela; o resto é marfim. É assim
	# que se vê de onde cada lado sai e para onde ele volta.
	var largadas: Dictionary = {}
	for p in range(4):
		largadas[int(START_OFFSETS[p]) % TRACK_LENGTH] = QUAD_COLORS[p]

	for i in range(TRACK_LENGTH):
		var no := MeshInstance3D.new()
		no.name = "TrackCell%02d" % i
		no.mesh = casa
		no.position = _get_track_position_3d(0, i, 0) - Vector3.UP * 0.07
		if largadas.has(i):
			no.material_override = MaterialFactory3D.get_plastic(largadas[i], true)
		else:
			no.material_override = MaterialFactory3D.get_paper(
				Color(0.86, 0.89, 0.94) if i % 2 == 0 else Color(0.67, 0.73, 0.82))
		track_layer.add_child(no)

	var lane_cell := MeshBuilder3D.disc_token(0.22, 0.03)
	for p in range(4):
		for passo in range(1, 5):
			var pos := _get_track_position_3d(p, 27 + passo, 0)
			var no := MeshInstance3D.new()
			no.name = "Finish%d_%d" % [p, passo]
			no.mesh = lane_cell
			no.position = pos - Vector3.UP * 0.07
			no.material_override = MaterialFactory3D.get_plastic(
				QUAD_COLORS[p].lightened(0.10), false)
			finish_layer.add_child(no)

	# A chegada e uma medalha elevada com aro: o centro deixa de ser um disco
	# dourado solto e passa a ser um destino visual inequívoco.
	var goal := Node3D.new()
	goal.name = "GoalMedallion"
	goal_layer.add_child(goal)
	var goal_pad := MeshInstance3D.new()
	goal_pad.mesh = MeshBuilder3D.disc_token(0.24, 0.035)
	goal_pad.position.y = 0.115
	goal_pad.material_override = MaterialFactory3D.get_plastic(Color(0.08, 0.13, 0.22), false)
	goal.add_child(goal_pad)
	var goal_ring := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.18
	ring.outer_radius = 0.22
	ring.rings = Quality3D.radial_segments(28)
	ring.ring_segments = 6
	goal_ring.mesh = ring
	goal_ring.position.y = 0.155
	goal_ring.material_override = MaterialFactory3D.get_plastic(Color(0.96, 0.75, 0.25), true)
	goal.add_child(goal_ring)

func _setup_3d_pawns() -> void:
	for c in pawns_root.get_children(): c.queue_free()
	pawns_3d = [[], [], [], []]
	
	for p in range(4):
		for idx in range(PAWNS_PER_PLAYER):
			var pawn := preload("res://shared/3d/Token3D.tscn").instantiate()
			pawn.token_type = "pawn"
			pawn.material_name = PLAYER_MAT_NAMES[p]
			pawn.art_by_material = {
				"plastic_red": "ludo/peao_vermelho",
				"plastic_blue": "ludo/peao_azul",
				"plastic_green": "ludo/peao_verde",
				"plastic_yellow": "ludo/peao_amarelo",
			}
			pawns_root.add_child(pawn)
			pawns_3d[p].append(pawn)

## Os alvos do toque, projetados da propria mesa: os quatro peoes do jogador
## onde estao, e a casa de destino de cada um que pode andar (`"dest_N"`).
## `PawnsRoot` e `BoardRoot` ficam na origem sem giro, entao a posicao local
## de um peao e a sua posicao no mundo.
## Os assentos que uma pessoa controla.
func _assentos_humanos() -> Array:
	return [0] if vs_ai else [0, 2]


## Verdadeiro quando quem joga agora esta com o aparelho na mao.
func _vez_humana() -> bool:
	return current_turn in _assentos_humanos()


## O assento que o toque comanda agora.
func _assento() -> int:
	return current_turn if _vez_humana() else 0


## De quantos em quantos a vez anda: de um em um com tres maquinas na mesa, de
## dois em dois quando so os quadrantes opostos jogam.
func _passo_da_vez() -> int:
	return 1 if vs_ai else 2


## O assento como numero de jogador, para as frases da mesa compartilhada.
func _numero_do_assento(assento: int) -> int:
	return 1 if assento == 0 else 2


## O jogador trocou o modo: a partida recomeca.
func _on_modo_trocado(novo_vs_ai: bool) -> void:
	vs_ai = novo_vs_ai
	restart_game()


func _setup_picker() -> void:
	picker = DragPicker3D.new()
	add_child(picker)
	picker.attach(env_3d, ALTURA_DA_CASA)
	picker.target_tapped.connect(_on_peao_tocado)
	picker.drag_started.connect(_on_peao_pego)
	picker.drag_moved.connect(_on_peao_movido)
	picker.drag_ended.connect(_on_peao_solto)
	_refresh_picker_targets()


func _refresh_picker_targets() -> void:
	if picker == null:
		return
	var alvos: Dictionary = {}
	var assento := _assento()
	# O anel está no chão. Se outra peça ocupar a casa, o corpo dela
	# continua selecionável acima do anel sem roubar o fim do arrasto.
	for idx in _movable_atual:
		alvos["dest_%d" % int(idx)] = _destino_do_peao(int(idx), last_roll)
	for idx in range(PAWNS_PER_PLAYER):
		if players_pawns[assento][idx] >= 32:
			continue
		var base := _get_track_position_3d(assento, players_pawns[assento][idx], idx)
		var height: float = pawns_3d[assento][idx].token_radius * 2.6
		alvos[idx] = [base + Vector3.UP * height * 0.5, base + Vector3.UP * height, base]
	# O proprio dado rola quando e a vez de rolar: e o objeto da mesa que
	# corresponde ao gesto, e nao so a barra de 320 px no pe da tela.
	if can_roll and _vez_humana() and not game_over:
		alvos["dado"] = dice_3d.position
	picker.set_targets(alvos)


## Onde o peao do jogador para com esta tirada: da base entra na casa 0, na
## pista anda o valor do dado.
func _destino_do_peao(idx: int, roll: int) -> Vector3:
	var assento := _assento()
	var pos: int = int(players_pawns[assento][idx])
	var passo: int = 0 if pos == -1 else pos + roll
	return _get_track_position_3d(assento, passo, idx)


## Tocou alguma coisa da mesa. Tres alvos valem: o peao levantado, o anel da
## casa onde ele pararia, e o dado quando e a vez de rolar.
func _on_peao_tocado(id: Variant) -> void:
	if id is int and int(id) in _movable_atual:
		var origin: int = players_pawns[_assento()][id]
		for incoming in _movable_atual:
			if origin >= 0 and _get_track_position_3d(_assento(), origin, id).is_equal_approx(_destino_do_peao(incoming, last_roll)):
				_show_choices(incoming, id)
				return
		_on_pawn_choice_selected(int(id), last_roll)
		return
	if id is String:
		var texto := str(id)
		if texto == "dado":
			_on_btn_dice_pressed()
		elif texto.begins_with("dest_"):
			var idx := int(texto.substr(5))
			if idx in _movable_atual:
				for other in _movable_atual:
					var origin: int = players_pawns[_assento()][other]
					if origin >= 0 and _get_track_position_3d(_assento(), origin, other).is_equal_approx(_destino_do_peao(idx, last_roll)):
						_show_choices(idx, other)
						return
				_on_pawn_choice_selected(idx, last_roll)


func _hide_choices() -> void:
	for button in _choices:
		button.hide()
		for connection in button.pressed.get_connections():
			button.pressed.disconnect(connection.callable)
	btn_dice.show()


func _show_choices(incoming: int, outgoing: int) -> void:
	_hide_choices()
	btn_dice.hide()
	for i in 2:
		var idx := incoming if i == 0 else outgoing
		var start: int = players_pawns[_assento()][idx]
		var button := _choices[i]
		button.text = "⌂ → 0" if start < 0 else "%d → %d" % [start, start + last_roll]
		button.pressed.connect(_on_pawn_choice_selected.bind(idx, last_roll))
		button.show()


func _on_peao_pego(id: Variant) -> void:
	if id is String and str(id) == "dado":
		picker.cancel_drag()
		_on_btn_dice_pressed()
		return
	if not (id is int) or not (int(id) in _movable_atual):
		picker.cancel_drag()
		return
	_drag_idx = int(id)
	var pawn = pawns_3d[_assento()][_drag_idx]
	if pawn and pawn.has_method("set_lift"):
		pawn.set_lift(Tokens3D.LIFT_DRAG)


func _on_peao_movido(_from: Variant, _over: Variant, world: Vector3) -> void:
	if _drag_idx < 0 or world == Vector3.INF:
		return
	var pawn: Node3D = pawns_3d[_assento()][_drag_idx]
	pawn.position = Vector3(world.x, pawn.position.y, world.z)


func _on_peao_solto(_from: Variant, to: Variant) -> void:
	var idx: int = _drag_idx
	_drag_idx = -1
	if idx < 0:
		return
	var same_cell := false
	if to is int and idx in _movable_atual:
		var seat := _assento()
		var pos := _get_track_position_3d(seat, players_pawns[seat][to], to)
		same_cell = pos.is_equal_approx(_destino_do_peao(idx, last_roll))
	elif to is String and to.begins_with("dest_"):
		var other := int(to.substr(5))
		same_cell = other in _movable_atual and _destino_do_peao(other, last_roll).is_equal_approx(_destino_do_peao(idx, last_roll))
	if idx in _movable_atual and same_cell:
		_on_pawn_choice_selected(idx, last_roll)
		return
	# Soltou fora do destino: o peao volta para a casa, continua levantado e a
	# escolha fica de pe, para quem prefere o botao ou um toque.
	var assento := _assento()
	var pawn = pawns_3d[assento][idx]
	pawn.jump_to(_get_track_position_3d(assento, players_pawns[assento][idx], idx), 0.3, 0.2)
	if pawn.has_method("set_lift"):
		pawn.set_lift(Tokens3D.LIFT_SELECTED)


func _get_track_position_3d(p: int, step_val: int, pawn_idx: int) -> Vector3:
	if step_val == -1: # Na base
		var x := 2.05 + (pawn_idx % 2) * 0.73
		var z := 2.05 + (pawn_idx / 2) * 0.73
		return Vector3(-x if p < 2 else x, 0.2, z if p in [0, 3] else -z)
	elif step_val >= 32:
		return Vector3(0, 0.2, 0)
	elif step_val >= 28: # Reta final até o centro
		var dist := (32 - step_val) * 0.48
		match p:
			0: return Vector3(0, 0.2, dist)
			1: return Vector3(-dist, 0.2, 0)
			2: return Vector3(0, 0.2, -dist)
			3: return Vector3(dist, 0.2, 0)
	else:
		# Pista externa (28 casas circulares)
		var abs_idx = (step_val + START_OFFSETS[p]) % TRACK_LENGTH
		var angle := (float(abs_idx) / float(TRACK_LENGTH)) * TAU + PI / 2
		var radius := 2.4
		return Vector3(cos(angle) * radius, 0.2, sin(angle) * radius)
	return Vector3.ZERO

func _start_new_game() -> void:
	picker.cancel_drag()
	_hide_choices()
	game_over = false
	current_turn = 0
	last_roll = 0
	can_roll = true
	ai_level = DifficultyManager.get_level(game_id)
	btn_restart.hide()
	shell.timer.reset()
	shell.timer.start()
	
	players_pawns = [
		[-1, -1, -1, -1],
		[-1, -1, -1, -1],
		[-1, -1, -1, -1],
		[-1, -1, -1, -1]
	]
	tentativas_restantes = TENTATIVAS_NA_BASE
	_movable_atual = []
	_drag_idx = -1
	if halos:
		halos.clear()
	
	# Peao de assento que nao joga sai da mesa: parado na base ele parece peao
	# esquecido, e nao cadeira vazia.
	var jogando := _assentos_humanos() if not vs_ai else [0, 1, 2, 3]
	for assento in range(4):
		for pawn in pawns_3d[assento]:
			if pawn:
				pawn.visible = assento in jogando

	dice_3d.show()
	dice_3d.cancel_roll()
	dice_3d.position = Vector3(0, 0.35, 0)
	dice_3d.set_value_immediate(6)
	btn_dice.text = tr("LUDO_BTN_ROLL")
	btn_dice.disabled = false
	set_status(tr("LUDO_YOUR_TURN") if vs_ai else tr("TURN_PLAYER") % 1)
	_sync_pawns_positions(true)
	_refresh_picker_targets()

## Peoes que chegaram ao centro, o unico placar que o Ludo tem -- e o unico
## jogo da casa que nao mostrava numero nenhum na tela ate agora. Sao quatro
## cores, mas a barra tem dois lados: do outro vai a cor da IA que esta na
## frente, que e com quem o jogador esta perdendo ou ganhando.
func _pintar_placar() -> void:
	var em_casa := func(p: int) -> int:
		var n := 0
		for idx in range(PAWNS_PER_PLAYER):
			if players_pawns[p][idx] >= 32:
				n += 1
		return n
	var time_str := "%02d:%02d" % [shell.timer.get_time() / 60, shell.timer.get_time() % 60]
	if not vs_ai:
		# Mesa de dois: o placar e vermelho contra verde, nao voce contra a maquina.
		set_duel_score("%d/%d" % [em_casa.call(0), PAWNS_PER_PLAYER],
			"%d/%d" % [em_casa.call(2), PAWNS_PER_PLAYER],
			"SCORE_PLAYER_1", "SCORE_PLAYER_2")
		shell.set_level(tr("MODE_LABEL") % tr("MODE_TWO_PLAYERS") + "  •  " + time_str)
		return
	var melhor_ia := 0
	for p in range(1, 4):
		melhor_ia = maxi(melhor_ia, em_casa.call(p))
	set_duel_score("%d/%d" % [em_casa.call(0), PAWNS_PER_PLAYER],
		"%d/%d" % [melhor_ia, PAWNS_PER_PLAYER])
	shell.set_level(DifficultyManager.label_for(game_id) + "  •  " + time_str)

func _badge(text: String, at: Vector3) -> void:
	var label := Label3D.new()
	label.text = text
	label.position = at
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 64
	label.outline_size = 16
	label.pixel_size = 0.0048
	board_root.add_child(label)
	_badges.append(label)


func _refresh_badges() -> void:
	for label in _badges:
		label.queue_free()
	_badges.clear()
	for p in range(4):
		if not vs_ai and p not in [0, 2]:
			continue
		var home := _get_track_position_3d(p, -1, 0)
		var number := p + 1 if vs_ai else _numero_do_assento(p)
		_badge(tr("SCORE_PLAYER_1").left(1).to_upper() + str(number),
			Vector3(signf(home.x) * 2.78, 0.2, signf(home.z) * 1.34))
		var seen := []
		for step in players_pawns[p]:
			if step < 0 or step >= 32 or step in seen:
				continue
			seen.append(step)
			var count: int = players_pawns[p].count(step)
			if count > 1:
				_badge("×%d" % count, _get_track_position_3d(p, step, 0) + Vector3.UP * 0.58)
	var marked := []
	for idx in _movable_atual:
		var dest := _destino_do_peao(idx, last_roll)
		if dest in marked:
			continue
		marked.append(dest)
		var symbol := "↑" if players_pawns[_assento()][idx] < 0 else "•"
		if dest == Vector3(0, 0.2, 0):
			symbol = "★"
		for p in 4:
			for step in players_pawns[p]:
				if step >= 0 and step < 32 and dest.is_equal_approx(_get_track_position_3d(p, step, 0)):
					symbol = "+" if p == _assento() else "×"
		_badge(symbol, dest)


func _sync_pawns_positions(immediate: bool = false) -> void:
	_pintar_placar()
	_refresh_badges()
	for p in range(4):
		for idx in range(PAWNS_PER_PLAYER):
			var step_val = players_pawns[p][idx]
			var target_pos := _get_track_position_3d(p, step_val, idx)
			var pawn = pawns_3d[p][idx]
			pawn.visible = step_val < 32 and (vs_ai or p in [0, 2])
			if immediate:
				pawn.slide_to(target_pos, 0.0)
				pawn.set_lift(0.0, 0.0)
			elif not pawn.position.is_equal_approx(target_pos):
				pawn.jump_to(target_pos, 0.4, 0.3)
	_refresh_picker_targets()

func _on_btn_dice_pressed() -> void:
	if not can_roll or game_over or not _vez_humana(): return
	can_roll = false
	btn_dice.disabled = true
	_refresh_picker_targets()
	
	var rolled := randi_range(1, 6)
	set_status(tr("LUDO_ROLLING"))
	dice_3d.roll(rolled, 0.75)

func _on_dice_roll_finished(val: int) -> void:
	last_roll = val
	btn_dice.text = tr("LUDO_DICE_VALUE") % last_roll
	
	if _vez_humana():
		_handle_player_roll(last_roll)
	else:
		_handle_ai_roll(last_roll)

## Peoes do jogador que podem andar com este dado. Base so sai no 6, e o peao
## que ja anda nao pode passar da casa 32.
func _movable_pawns(p: int, roll: int) -> Array:
	var movable: Array = []
	for idx in range(PAWNS_PER_PLAYER):
		var pos = players_pawns[p][idx]
		if pos == -1 and roll == 6: movable.append(idx)
		elif pos >= 0 and pos + roll <= 32: movable.append(idx)
	return movable


## Verdadeiro quando os quatro peoes do lado ainda estao na base -- e so nesse
## caso a regra das tres tiradas vale.
func _todos_na_base(p: int) -> bool:
	for idx in range(PAWNS_PER_PLAYER):
		if players_pawns[p][idx] != -1:
			return false
	return true


func _handle_player_roll(roll: int) -> void:
	var round_id := _round_serial
	last_roll = roll
	var assento := _assento()
	var movable: Array = _movable_pawns(assento, roll)

	if movable.is_empty():
		# Tudo na base e o dado nao deu 6: a regra oficial da mais uma tirada,
		# ate tres. Sem isto a abertura travava rodada apos rodada sem que nada
		# se mexesse na tela.
		tentativas_restantes -= 1
		if _todos_na_base(assento) and tentativas_restantes > 0:
			set_status(tr("LUDO_TRY_AGAIN") % [roll, tentativas_restantes])
			can_roll = true
			btn_dice.disabled = false
			_refresh_picker_targets()
			return
		set_status(tr("NO_MOVES_WITH") % roll)
		await get_tree().create_timer(0.9).timeout
		if not _same_round(round_id):
			return
		_next_turn()
	elif movable.size() == 1:
		_move_player_pawn(movable[0], roll)
	else:
		set_status(tr("LUDO_PICK_PAWN"))
		# Quem pode andar levanta e acende o anel na casa de destino: e o
		# tabuleiro que faz a pergunta, e a resposta e um toque nele.
		_levantar_peoes(movable)

## Levanta os peoes do jogador que podem andar e baixa o resto; acende o anel
## na casa onde cada um deles pararia, e poe essas casas entre os alvos do
## arrasto.
func _levantar_peoes(indices: Array) -> void:
	_hide_choices()
	dice_3d.visible = indices.is_empty()
	_movable_atual = indices.duplicate()
	_refresh_badges()
	var assento := _assento()
	for idx in range(PAWNS_PER_PLAYER):
		var pawn = pawns_3d[assento][idx]
		if pawn and pawn.has_method("set_lift"):
			pawn.set_lift(Tokens3D.LIFT_SELECTED if idx in indices else 0.0)
		if halos == null:
			continue
		if idx in indices:
			var casa := _destino_do_peao(idx, last_roll)
			halos.move_target(idx, Vector3(casa.x, ALTURA_DA_CASA, casa.z))
			halos.light(idx, Tokens3D.COLOR_VALID)
		else:
			halos.light(idx, Color.TRANSPARENT)
	_refresh_picker_targets()

func _on_pawn_choice_selected(pawn_idx: int, roll: int) -> void:
	_levantar_peoes([])
	_move_player_pawn(pawn_idx, roll)

func _move_player_pawn(idx: int, roll: int) -> void:
	var assento := _assento()
	var pos = players_pawns[assento][idx]
	if pos == -1: players_pawns[assento][idx] = 0
	else: players_pawns[assento][idx] += roll
	
	if AudioManager:
		AudioManager.play_piece_place()
	var notice := _check_captures(assento, idx)
	_sync_pawns_positions()
	
	if _check_win(assento): return
	
	if roll == 6:
		set_status(notice + tr("LUDO_ROLLED_SIX"))
		can_roll = true
		btn_dice.disabled = false
		_refresh_picker_targets()
	else:
		_next_turn(notice)

func _next_turn(notice := "") -> void:
	var round_id := _round_serial
	current_turn = (current_turn + _passo_da_vez()) % 4
	if _vez_humana():
		set_status(notice + (tr("LUDO_YOUR_TURN") if vs_ai else tr("TURN_PLAYER") % _numero_do_assento(current_turn)))
		tentativas_restantes = TENTATIVAS_NA_BASE
		can_roll = true
		btn_dice.disabled = false
		_refresh_picker_targets()
	else:
		set_status(notice + tr("LUDO_TURN_OF") % tr(PLAYER_NAMES[current_turn]))
		can_roll = false
		btn_dice.disabled = true
		await get_tree().create_timer(0.6).timeout
		if not _same_round(round_id):
			return
		var ai_roll := randi_range(1, 6)
		dice_3d.roll(ai_roll, 0.6)

func _handle_ai_roll(roll: int) -> void:
	var round_id := _round_serial
	var p := current_turn
	var chosen := LudoAI.choose_pawn(players_pawns, p, roll, START_OFFSETS, ai_level)

	var notice := ""
	if chosen >= 0:
		if players_pawns[p][chosen] == -1: players_pawns[p][chosen] = 0
		else: players_pawns[p][chosen] += roll
		notice = _check_captures(p, chosen)
		_sync_pawns_positions()
		
	if _check_win(p): return
	
	if roll == 6:
		set_status(notice + tr("LUDO_ROLLED_SIX_AGAIN") % tr(PLAYER_NAMES[p]))
		await get_tree().create_timer(0.6).timeout
		if not _same_round(round_id):
			return
		var ai_roll := randi_range(1, 6)
		dice_3d.roll(ai_roll, 0.6)
	else:
		_next_turn(notice)

func _check_captures(active_p: int, active_idx: int) -> String:
	var notice := ""
	var active_pos = players_pawns[active_p][active_idx]
	if active_pos < 0 or active_pos >= 28: return ""
	
	var active_abs = (active_pos + START_OFFSETS[active_p]) % TRACK_LENGTH
	
	for other_p in range(4):
		if other_p == active_p: continue
		for other_idx in range(PAWNS_PER_PLAYER):
			var other_pos = players_pawns[other_p][other_idx]
			if other_pos >= 0 and other_pos < 28:
				var other_abs = (other_pos + START_OFFSETS[other_p]) % TRACK_LENGTH
				if active_abs == other_abs:
					# Captura! Peão adversário volta para a base
					players_pawns[other_p][other_idx] = -1
					notice = tr("LUDO_CAPTURED") + " "
					if AudioManager:
						AudioManager.play_capture()
	return notice

func _check_win(p: int) -> bool:
	var all_finished: bool = true
	for idx in range(PAWNS_PER_PLAYER):
		if players_pawns[p][idx] < 32:
			all_finished = false
			break
	if all_finished:
		shell.timer.stop()
		if not vs_ai:
			# Os dois estao na mesma mesa: o cartao anuncia o lado.
			var numero := _numero_do_assento(p)
			finish_game(tr("PLAYER_WINS") % numero, numero == 1,
				{"time": shell.timer.get_time(), "mode": "versus"})
			return true
		if p == 0:
			finish_game(tr("LUDO_WIN"), true, {"time": shell.timer.get_time(), "xp": 100})
		else:
			finish_game(tr("LUDO_LOSE") % tr(PLAYER_NAMES[p]))
		return true
	return false
