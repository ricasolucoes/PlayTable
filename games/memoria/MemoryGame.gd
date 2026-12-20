extends BaseGame

## Memory matching card game implementation.

const CARD_SCRIPT = preload("res://games/memoria/MemoryCard.gd")

var cards: Array[Control] = []
var first_card: Control = null
var second_card: Control = null
var pairs_found: int = 0
var TOTAL_PAIRS: int = MemoryRules.TOTAL_PAIRS
var difficulty_level: int = DifficultyManager.DEFAULT_LEVEL
var moves_count: int = 0
var is_checking: bool = false
var is_local_multiplayer: bool = false
var current_player: int = 1
var player_one_pairs: int = 0
var player_two_pairs: int = 0

const GRID_GAP := 10.0
const CARD_ASPECT := 1.25
const HORIZONTAL_MARGIN := 48.0
const VERTICAL_RESERVE := 300.0

## Instante em que a partida comecou, para o tempo entrar no resultado. No modo
## solo o placar mede desempenho; no local, os pares viram pontos de cada lado.
var _started_at: float = 0.0

@onready var grid_container: GridContainer = $VBoxContainer/ScrollContainer/CenterContainer/Grid
@onready var btn_mode_toggle: Button = $VBoxContainer/ControlsContainer/BtnModeToggle

func _ready() -> void:
	menu_scene_path = MENU_CARTAS
	var shell = $GameShell
	status_label = shell.status_label
	btn_restart = shell.btn_restart
	if top_bar != null:
		top_bar.mode_pressed.connect(_on_top_bar_mode_pressed)
	btn_mode_toggle.pressed.connect(_on_mode_toggle_pressed)
	grid_container.add_theme_constant_override("h_separation", GRID_GAP)
	grid_container.add_theme_constant_override("v_separation", GRID_GAP)
	$VBoxContainer/ScrollContainer.resized.connect(_redimensionar_cartas)
	_update_mode_button()
	_start_new_game()

func _start_new_game() -> void:
	btn_restart.hide()
	status_label.show()
	pairs_found = 0
	moves_count = 0
	current_player = 1
	player_one_pairs = 0
	player_two_pairs = 0
	game_over = false
	first_card = null
	second_card = null
	is_checking = false
	_started_at = Time.get_ticks_msec() / 1000.0
	begin_match("versus" if is_local_multiplayer else "solo")

	# O baralho primeiro: e ele que fixa TOTAL_PAIRS do nivel, e o placar
	# "0/N pares" lido antes saia com o total do nivel anterior.
	_generate_deck()
	_update_ui()

func _generate_deck() -> void:
	for child in grid_container.get_children():
		child.queue_free()
	cards.clear()

	difficulty_level = DifficultyManager.get_level(game_id) if DifficultyManager else DifficultyManager.DEFAULT_LEVEL
	var board_size := MemoryRules.board_size_for_level(difficulty_level)
	TOTAL_PAIRS = MemoryRules.total_pairs_for_level(difficulty_level)
	# A orientação inicial define a disposição até a próxima partida.
	if get_viewport_rect().size.x > get_viewport_rect().size.y:
		match TOTAL_PAIRS:
			28: board_size = Vector2i(14, 4)
			24: board_size = Vector2i(12, 4)
			21: board_size = Vector2i(7, 6)
			_: board_size = Vector2i(board_size.y, board_size.x)
	grid_container.columns = board_size.x
	var card_size := _card_size_for_board(board_size)
	var symbol_pool := MemoryRules.symbol_pool_for_pairs(TOTAL_PAIRS)
	symbol_pool.shuffle()
	
	for symbol in symbol_pool:
		var card := Control.new()
		card.set_script(CARD_SCRIPT)
		card.symbol_type = symbol
		card.is_face_up = false
		card.is_matched = false
		card.card_clicked.connect(_on_card_clicked)
		grid_container.add_child(card)
		card.call("set_card_size", card_size)
		cards.append(card)


## Refaz o tamanho das cartas quando a faixa de conteudo muda (notch medido,
## HUD montada depois do baralho).
func _redimensionar_cartas() -> void:
	if cards.is_empty():
		return
	var board_size := Vector2i(grid_container.columns, cards.size() / grid_container.columns)
	var card_size := _card_size_for_board(board_size)
	for card in cards:
		if is_instance_valid(card):
			card.call("set_card_size", card_size)


func _card_size_for_board(board_size: Vector2i) -> Vector2:
	# A area de verdade e a da rolagem, que a faixa de conteudo do BaseGame
	# ja descontou de barra, status, botao de modo e recorte do aparelho. A
	# conta pela viewport inteira com reserva fixa deixava a ultima fileira
	# cortada no telefone.
	var area: Vector2 = $VBoxContainer/ScrollContainer.size
	if area.x > 0.0 and area.y > 0.0:
		var gap := clampf(floorf(minf(
			(area.x - board_size.x * UIKit.TOQUE_MIN) / (board_size.x - 1),
			(area.y - board_size.y * UIKit.TOQUE_MIN) / (board_size.y - 1)
		)), 4, GRID_GAP)
		grid_container.add_theme_constant_override("h_separation", int(gap))
		grid_container.add_theme_constant_override("v_separation", int(gap))
		var w := (area.x - gap * float(board_size.x - 1)) / float(board_size.x)
		var h := (area.y - gap * float(board_size.y - 1)) / float(board_size.y)
		# Na grade densa, aproxime o formato do quadrado antes de diminuir
		# os símbolos. Ao girar, preservar a posição de cada carta.
		var largura := minf(w, h)
		return Vector2(floor(largura), floor(clampf(h, largura, largura * CARD_ASPECT)))
	var viewport_size := get_viewport_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		viewport_size = Vector2(
			ProjectSettings.get_setting("display/window/size/viewport_width", 720),
			ProjectSettings.get_setting("display/window/size/viewport_height", 1280))

	var available_width := maxf(viewport_size.x - HORIZONTAL_MARGIN, 240.0)
	var available_height := maxf(viewport_size.y - VERTICAL_RESERVE, 320.0)
	var width_by_columns := (available_width - GRID_GAP * float(board_size.x - 1)) / float(board_size.x)
	var height_by_rows := (available_height - GRID_GAP * float(board_size.y - 1)) / float(board_size.y)
	var card_width := minf(width_by_columns, height_by_rows / CARD_ASPECT)
	card_width = maxf(card_width, 48.0)
	return Vector2(floor(card_width), floor(card_width * CARD_ASPECT))

func _on_card_clicked(card: Control) -> void:
	if is_checking or game_over or not cards.has(card):
		return
	if card == first_card or card.is_matched:
		return
		
	card.flip(true)
	
	if first_card == null:
		first_card = card
		set_status(tr("MEMORY_PLAYER_SECOND_CARD") % current_player if is_local_multiplayer else tr("MEMORY_SECOND_CARD"))
	else:
		second_card = card
		moves_count += 1
		_update_ui()
		_check_match()

func _still_checking(round_id: int, a: Variant, b: Variant) -> bool:
	return _same_round(round_id) and is_instance_valid(a) and is_instance_valid(b) \
		and first_card == a and second_card == b


func _check_match() -> void:
	var round_id := _round_serial
	var a := first_card
	var b := second_card
	is_checking = true
	
	if MemoryRules.symbols_match(first_card.symbol_type, second_card.symbol_type):
		# Match found!
		pairs_found += 1
		if is_local_multiplayer:
			if current_player == 1:
				player_one_pairs += 1
			else:
				player_two_pairs += 1
		_update_ui()
		
		await get_tree().create_timer(0.2).timeout
		if not _still_checking(round_id, a, b):
			return
		if AudioManager: AudioManager.play_card_match()
		a.play_match_animation()
		b.play_match_animation()
		
		first_card = null
		second_card = null
		is_checking = false
		
		if MemoryRules.is_game_won(pairs_found, TOTAL_PAIRS):
			_handle_game_won()
		else:
			set_status(tr("MEMORY_PLAYER_PAIR_FOUND") % current_player if is_local_multiplayer else tr("MEMORY_PAIR_FOUND"))
	else:
		# Mismatch
		set_status(tr("MEMORY_NO_PAIR"))
		await get_tree().create_timer(0.4).timeout
		if not _still_checking(round_id, a, b):
			return
		a.play_mismatch_shake()
		b.play_mismatch_shake()
		
		await get_tree().create_timer(0.6).timeout
		if not _still_checking(round_id, a, b):
			return
		a.flip(false)
		b.flip(false)
		first_card = null
		second_card = null
		is_checking = false
		if is_local_multiplayer:
			current_player = 3 - current_player
			_update_ui()
			set_status(tr("MEMORY_PLAYER_TURN") % current_player)
		else:
			set_status(tr("MEMORY_FIND_PAIRS"))

func _handle_game_won() -> void:
	if AudioManager: AudioManager.play_win()
	var winner := 1 if not is_local_multiplayer else MemoryRules.winner_for_scores(player_one_pairs, player_two_pairs)
	var is_draw := is_local_multiplayer and winner == 0
	
	var msg := ""
	if is_local_multiplayer:
		if is_draw:
			msg = tr("MEMORY_LOCAL_DRAW_TITLE") + "\n" + tr("MEMORY_LOCAL_WIN_DESC") % [player_one_pairs, player_two_pairs, moves_count]
		else:
			msg = tr("MEMORY_LOCAL_WIN_TITLE") % winner + "\n" + tr("MEMORY_LOCAL_WIN_DESC") % [player_one_pairs, player_two_pairs, moves_count]
	else:
		var rating := "⭐⭐⭐"
		if moves_count > TOTAL_PAIRS + 8: rating = "⭐⭐"
		if moves_count > TOTAL_PAIRS + 16: rating = "⭐"
		msg = tr("RESULT_CONGRATS") + "\n" + tr("MEMORY_WIN_DESC") % [TOTAL_PAIRS, moves_count, rating]

	finish_game(msg, not is_draw and winner == 1, {
		"time": Time.get_ticks_msec() / 1000.0 - _started_at,
		"moves": moves_count,
		"perfect": moves_count <= TOTAL_PAIRS + 2,
		"winner": winner,
		"draw": is_draw,
		"mode": "versus" if is_local_multiplayer else "solo",
	})
	if uses_result_panel and result_panel != null:
		btn_restart.hide()
		status_label.hide()

func _update_ui() -> void:
	set_counters([
		{"value": "%d/%d" % [pairs_found, TOTAL_PAIRS], "label": "SCORE_PAIRS"},
		{"value": moves_count, "label": "SCORE_PLAYS"},
	])
	if is_local_multiplayer:
		set_duel_score(player_one_pairs, player_two_pairs, "SCORE_PLAYER_1", "SCORE_PLAYER_2")
		set_active_side(current_player == 1)
	if pairs_found == 0 and moves_count == 0:
		var start_status := tr("MEMORY_LOCAL_START") if is_local_multiplayer else tr("MEMORY_START")
		set_status(start_status + difficulty_suffix())


func _on_top_bar_mode_pressed(novo_vs_ai: bool) -> void:
	play_click()
	is_local_multiplayer = not novo_vs_ai
	_update_mode_button()
	restart_game()


func _on_mode_toggle_pressed() -> void:
	play_click()
	is_local_multiplayer = not is_local_multiplayer
	_update_mode_button()
	restart_game()


func _update_mode_button() -> void:
	if btn_mode_toggle:
		btn_mode_toggle.visible = false
	if top_bar != null:
		top_bar.oferecer_modo(not is_local_multiplayer)
		var button := top_bar.find_child("BtnMode", true, false) as Button
		if button:
			button.text = tr("MEMORY_MODE_DUO" if is_local_multiplayer else "MEMORY_MODE_SOLO")
			button.tooltip_text = tr("MODE_LABEL") % button.text
			button.add_theme_font_size_override("font_size", 26)
	if rules_panel:
		for label in rules_panel.find_children("*", "Label", true, false):
			for suffix in ["GOAL", "S1_3", "TIP"]:
				var key := "RULES_MEMORIA_" + str(suffix)
				var solo := "RULES_MEMORIA_SOLO_" + str(suffix)
				var prev := tr(solo if is_local_multiplayer else key)
				if label.text.ends_with(prev):
					label.text = label.text.trim_suffix(prev) + tr(key if is_local_multiplayer else solo)
