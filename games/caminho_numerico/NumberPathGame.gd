class_name NumberPathGame
extends BaseGame

## Controlador principal da cena de Caminho Numérico.
##
## Gerencia o ciclo de vida do jogo, progressão de fases (1 a 30+), temporizador
## decrescente com Game Over por timeout, monitoramento de estrelas obrigatórias,
## pontuação com bônus de velocidade/estrelas e integração com BaseGame e GameShell.

const Generator := preload("res://games/caminho_numerico/NumberPathGenerator.gd")
const Scoring := preload("res://games/caminho_numerico/NumberPathScoring.gd")
const Table := preload("res://games/caminho_numerico/NumberPathTable.gd")
const Craft := preload("res://games/jogo_da_velha/TicTacToeBoardVisual.gd")
const Model := preload("res://games/caminho_numerico/NumberPathModel.gd")

@onready var game_shell: GameShell = $GameShell
@onready var num_board: NumberPathBoard = $UI/VBoxContainer/CenterContainer/NumberPathBoard
@onready var table: Table = $Table
@onready var status_lbl: Label = game_shell.status_label
@onready var substatus_lbl: Label = game_shell.level_label
@onready var btn_restart_node: Button = game_shell.btn_restart
@onready var btn_hint_node: Button = $UI/BtnHint

var current_level: int = 1
var total_score: int = 0
var level_start_ticks: int = 0
var current_puzzle: Dictionary = {}
var is_transitioning: bool = false
var _feedback := ""

## Alto e pé da tela que a prancha não pode usar, em pixels.
var _bands := Vector2.ZERO
var _salon := 0.0

# Temporizador decrescente e contagem de tempo
var time_limit: float = 0.0
var time_elapsed: float = 0.0
var time_remaining: float = 0.0
var is_timer_running: bool = false


func _ready() -> void:
	env_3d = $TabletopEnvironment3D
	status_label = status_lbl
	btn_restart = btn_restart_node
	set_process(true)

	game_shell.restart_requested.connect(_on_restart_pressed)
	if btn_hint_node:
		btn_hint_node.reparent(btn_restart_node.get_parent(), false)
		btn_hint_node.pressed.connect(_on_btn_hint_pressed)

		TableStyle.style_button(btn_hint_node)
	for line: Label in [status_lbl, substatus_lbl]:
		line.add_theme_constant_override("outline_size", 0)
		line.item_rect_changed.connect(_arrange.call_deferred)

	_setup_table()
	if num_board:
		num_board.table = table
		num_board.level_completed.connect(_on_level_completed)
		num_board.mistake_made.connect(_on_mistake_made)
		num_board.path_updated.connect(_on_path_updated)

	_start_new_game()
	begin_match()


func _setup_table() -> void:
	var theme_3d := GameTheme3D.new()
	theme_3d.room_felt = TableRoom.FELT_TEAL
	theme_3d.key_color = Color(1.0, 0.94, 0.84)
	theme_3d.key_energy = 1.2
	theme_3d.key_angle_deg = Vector2(-48.0, -142.0)
	theme_3d.fill_energy = 0.18
	theme_3d.rim_energy = 0.35
	theme_3d.ambient_energy = 0.55
	theme_3d.camera_tilt = 62.0
	env_3d.apply_theme(theme_3d)
	env_3d.rim_light.light_specular = 0.15
	fit_table(Table.span(3, 3), Vector3.ZERO, 80.0)
	env_3d.world_env.environment.sky = Craft.studio_sky()


func _layout_mobile_bands() -> void:
	super._layout_mobile_bands()
	_arrange()


## Salão em cima, a prancha na largura da tela e a placa embaixo dela. Sem
## altura para isso, a placa sobe; com a tela deitada, vira coluna à esquerda.
func _arrange() -> void:
	if mobile_hud_metrics == null or not is_node_ready():
		return
	var area := mobile_hud_metrics.content_rect
	var foot := mobile_hud_metrics.bottom_rect
	var plate := $GameShell/VBoxContainer as Control
	var rail := $GameShell/ActionRail as Control
	var tall := plate.get_combined_minimum_size().y + 14.0
	var extent := Table.span(int(current_puzzle.get("width", 3)), int(current_puzzle.get("height", 3)))
	var top := area.position.y
	var bottom := foot.position.y
	if size.x > size.y * 1.15:
		_salon = area.size.y * 0.17
		top += _salon * 0.5
		bottom = foot.end.y
		var side := (area.size.x - (bottom - top) * extent.x / extent.y) * 0.5 - 28.0
		plate.size.x = side
		plate.position = Vector2(area.position.x + 14.0, area.get_center().y - tall * 0.5)
		rail.size.x = side
		rail.position = Vector2(area.end.x - 14.0 - side, area.get_center().y - rail.size.y * 0.5)
	else:
		var spare := area.size.y - tall - 26.0 - area.size.x * 0.97 * extent.y / extent.x
		if spare >= 90.0:
			# A placa pousa acima da borda estofada da mesa.
			var rail_gap := minf(38.0, spare * 0.2)
			_salon = minf(spare - rail_gap, area.size.y * 0.30)
			top += _salon * 0.9 + 6.0
			bottom = area.end.y - tall - 12.0 - rail_gap
			plate.position.y = bottom + 13.0
		else:
			_salon = tall + 16.0
			top += tall + 14.0
			plate.position.y = area.position.y + 13.0
	var bands := Vector2(top, size.y - bottom)
	# Reenquadrar mede a HUD, que volta aqui: só quando a faixa muda de fato.
	if bands.is_equal_approx(_bands):
		return
	_bands = bands
	var field := $UI/VBoxContainer as Control
	field.offset_top = area.position.y
	field.offset_bottom = bottom - size.y
	num_board.custom_minimum_size = Vector2(size.x, maxf(0.0, bottom - area.position.y))
	_schedule_refit()


func measure_hud_bands() -> Vector2:
	_recompute_mobile_hud_metrics()
	return _bands if _bands != Vector2.ZERO else super.measure_hud_bands()


func _arrange_room() -> void:
	super._arrange_room()
	if room != null and mobile_hud_metrics != null and size.x > size.y * 1.15:
		# Deitada, os botões ficam do lado e a mesa desce até o fim da tela.
		var area := mobile_hud_metrics.content_rect
		area.end.y = size.y
		room.arrange(area)
	if room != null and mobile_hud_metrics != null and room._picture.size.y > 0.0:
		room.room_share = clampf(_salon / room._picture.size.y, 0.10, 0.32)


## O cartão de resultado espera a vitória percorrer o caminho.
func _apresentar_resultado(message: String, player_won: bool, draw: bool, dupla := false) -> void:
	if player_won and is_inside_tree() and not Quality3D.reduced_motion():
		var round_id := _round_serial
		await get_tree().create_timer(Table.VICTORY).timeout
		if not is_inside_tree() or not _same_round(round_id):
			return
	super._apresentar_resultado(message, player_won, draw, dupla)


func _exit_tree() -> void:
	is_timer_running = false


func _process(delta: float) -> void:
	if not is_timer_running or game_over or is_transitioning or (rules_panel and rules_panel.is_open()):
		return

	time_elapsed += delta

	if time_limit > 0.0:
		time_remaining = maxf(0.0, time_limit - time_elapsed)
		if time_remaining <= 0.0:
			time_remaining = 0.0
			is_timer_running = false
			_on_time_out()
			return

	_update_header()


func _start_new_game() -> void:

	_feedback = ""
	btn_hint_node.show()
	game_over = false
	is_transitioning = false
	# A transição de fase reutiliza a cena sem passar por restart_game().
	if _result_reported:
		_begin_round()
	level_start_ticks = Time.get_ticks_msec()
	time_elapsed = 0.0

	if top_bar != null:
		top_bar.mark_win(false)


	# Gera quebra-cabeça proporcional ao nível atual
	current_puzzle = Generator.generate_level(current_level)
	time_limit = float(current_puzzle.get("time_limit", 0.0))
	time_remaining = time_limit
	is_timer_running = true

	if num_board:
		var pw: int = int(current_puzzle.get("width", 3))
		var ph: int = int(current_puzzle.get("height", 3))
		num_board.mouse_filter = Control.MOUSE_FILTER_STOP
		num_board.setup_puzzle(pw, ph, current_puzzle)
		_connect_board_model_signals()
		fit_table(Table.span(pw, ph), Vector3.ZERO, 80.0)
		_arrange()

	if game_shell:
		game_shell.hide_restart()

	_update_header()


func _connect_board_model_signals() -> void:
	if num_board == null or num_board.model == null:
		return
	var m: NumberPathModel = num_board.model
	if not m.star_collected.is_connected(_on_model_star_collected):
		m.star_collected.connect(_on_model_star_collected)
	if not m.portal_used.is_connected(_on_model_portal_used):
		m.portal_used.connect(_on_model_portal_used)
	if not m.clue_reached.is_connected(_on_model_clue_reached):
		m.clue_reached.connect(_on_model_clue_reached)


func _update_header() -> void:
	if status_lbl and not game_over and not is_transitioning:
		if num_board and num_board.model:
			var m: NumberPathModel = num_board.model
			if not m.is_completed:
				var next_info: Dictionary = m.get_next_clue_info()
				if not next_info.is_empty():
					status_lbl.text = tr("NUMBER_PATH_CONNECT") % [
						m.get_current_target() - 1,
						m.get_current_target()
					]
				elif not m.stars.is_empty() and m.visited_stars.size() < m.stars.size():
					var rem_stars: int = m.stars.size() - m.visited_stars.size()
					status_lbl.text = tr("NUMBER_PATH_STARS_REMAINING") % rem_stars
				else:
					status_lbl.text = tr("GAME_DESC_NUMBER_PATH")

	if substatus_lbl:
		substatus_lbl.text = "%s %d" % [tr("LEVEL"), current_level]
		if num_board and num_board.model and not num_board.model.stars.is_empty():
			substatus_lbl.text += "   ★ %d/%d" % [num_board.model.visited_stars.size(), num_board.model.stars.size()]

	if not _feedback.is_empty() and not game_over and not is_transitioning:
		status_lbl.text = _feedback
	var seconds := ceilf(time_remaining) if time_limit > 0.0 else time_elapsed
	set_counters([
		{"value": Scoring.format_time(seconds), "label": "SCORE_TIME"},
		{"value": str(total_score), "label": "SCORE_POINTS"},
	])


func _get_audio_manager() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/AudioManager")


func _on_path_updated(_path: Array[Vector2i]) -> void:
	_feedback = ""
	_update_header()


func _on_model_clue_reached(_cell: Vector2i, _num: int) -> void:
	var am = _get_audio_manager()
	if am and am.has_method("play_piece_place"):
		am.play_piece_place()


func _on_model_star_collected(_cell: Vector2i, _remaining: int) -> void:
	var am = _get_audio_manager()
	if am and am.has_method("play_card_match"):
		am.play_card_match()
	_update_header()


func _on_model_portal_used(_from_cell: Vector2i, _to_cell: Vector2i) -> void:
	var am = _get_audio_manager()
	if am and am.has_method("play_card_flip"):
		am.play_card_flip()


func _on_mistake_made(cell: Vector2i) -> void:
	var target := num_board.model.get_current_target()
	_feedback = tr("NUMBER_PATH_FIRST") % target if int(num_board.model.clues.get(cell, 0)) > target else ""
	_update_header()
	var am = _get_audio_manager()
	if am and am.has_method("play_click"):
		am.play_click()


func _on_time_out() -> void:
	if game_over or is_transitioning:
		return
	game_over = true
	btn_hint_node.hide()
	num_board.lock_input()
	_update_header()
	is_timer_running = false

	var am = _get_audio_manager()
	if am and am.has_method("play_draw"):
		am.play_draw()

	if status_lbl:
		status_lbl.text = tr("NUMBER_PATH_TIMEOUT")

	if game_shell:
		game_shell.show_restart()

	var extra_data: Dictionary = {
		"timeout": true,
		"abandoned": num_board.model == null or num_board.model.moves_count == 0,
		"level": current_level,
		"time": time_elapsed,
		"score": 0,
	}

	finish_game(tr("NUMBER_PATH_TIMEOUT"), false, extra_data)


func _on_btn_hint_pressed() -> void:
	if game_over or is_transitioning or num_board == null or num_board.model == null:
		return

	var am = _get_audio_manager()
	if am and am.has_method("play_click"):
		am.play_click()

	var hint_step: Vector2i = num_board.model.get_hint_next_step()
	if hint_step != Vector2i(-1, -1):
		num_board.model.extend_to(hint_step)
	else:
		if status_lbl:
			var path := num_board.model.player_path
			if path.size() > 1:
				num_board.return_cell = path[-2]
				_feedback = tr("NUMBER_PATH_RETURN")
				_update_header()


func _on_level_completed() -> void:
	if game_over or is_transitioning:
		return
	is_transitioning = true
	btn_hint_node.hide()
	num_board.lock_input()
	is_timer_running = false

	var elapsed_secs: float = time_elapsed
	var mistakes: int = num_board.model.mistakes_count if num_board.model else 0
	var hints: int = num_board.model.hints_used if num_board.model else 0
	var stars_count: int = num_board.model.visited_stars.size() if num_board.model else 0

	var score_data: Dictionary = Scoring.calculate_score(
		int(current_puzzle.get("width", 3)),
		int(current_puzzle.get("height", 3)),
		int(current_puzzle.get("clues_count", 4)),
		elapsed_secs,
		mistakes,
		hints,
		stars_count,
		time_limit
	)

	total_score += int(score_data["score"])
	score_data["total_score"] = total_score
	score_data["level"] = current_level
	# Cada dica executa um movimento. Uma fase inteira resolvida pelo botão
	# de ajuda não vale moedas.
	score_data["assisted"] = num_board.model == null or hints >= num_board.model.moves_count

	_update_header()

	if status_lbl:
		status_lbl.text = tr("NUMBER_PATH_WIN") + "  +" + str(score_data["score"]) + " pts"

	var am = _get_audio_manager()
	if am and am.has_method("play_win"):
		am.play_win()

	# Registra vitória e pontuação na infraestrutura de gamificação
	finish_game(tr("NUMBER_PATH_WIN"), true, score_data)

	current_level += 1
