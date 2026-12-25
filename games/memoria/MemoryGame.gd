extends BaseGame

## Memory matching card game implementation.

const CARD_SCRIPT = preload("res://games/memoria/MemoryCard.gd")
const PairPile = preload("res://games/memoria/PairPile.gd")
const TableSeat = preload("res://shared/table/TableSeat.gd")

## Faixa entre o salão e as cartas: a placa de estado e o monte de quem joga aqui.
const STRIP := 100.0

var cards: Array[Control] = []
var first_card: Control = null
var second_card: Control = null
var pairs_found: int = 0
var TOTAL_PAIRS: int = MemoryRules.TOTAL_PAIRS
var difficulty_level: int = DifficultyManager.DEFAULT_LEVEL
var moves_count: int = 0
var is_checking: bool = false
var is_local_multiplayer: bool = false

## De quem é a vez, de 1 a N. Sozinho é sempre o 1.
var current_player: int = 1

## Os pares de cada cadeira. Sozinho não há disputa, e a conta é `pairs_found`.
var pairs_by_seat: Array[int] = [0, 0]
var player_one_pairs: int:
	get:
		return pairs_by_seat[0]
var player_two_pairs: int:
	get:
		return pairs_by_seat[1]

## Partida com outros aparelhos, de duas a quatro pessoas. A máquina não joga
## Memória: quem sai deixa a cadeira vazia, e a vez dela é pulada.
var em_rede: bool = false
var mesa: SeatTable = null
var sync: MatchSync = null

## A grade em rede, 5x6. A escada de cada aparelho daria um baralho a cada um, e
## quinze pares não empatam entre duas pessoas.
const DEGRAU_EM_REDE := 6

const GRID_GAP := 10.0
const CARD_ASPECT := 1.25
const HORIZONTAL_MARGIN := 48.0
const VERTICAL_RESERVE := 300.0

## Instante em que a partida comecou, para o tempo entrar no resultado. No modo
## solo o placar mede desempenho; no local, os pares viram pontos de cada lado.
var _started_at: float = 0.0

## Cadeira (a partir de 0) → TableSeat e PairPile. Sozinho só há o monte.
var _seats := {}
var _piles := {}
var _flights := Control.new()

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
	_flights.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flights.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flights)
	# A carta sobe ao virar, e a rolagem cortaria a da primeira fileira.
	$VBoxContainer/ScrollContainer.clip_contents = false
	use_room()
	_update_mode_button()
	_start_new_game()


## O salão com quem disputa, a faixa da placa e a grade em todo o resto.
## Deitada, o salão e a placa viram coluna à esquerda.
func _layout_mobile_bands() -> void:
	super._layout_mobile_bands()
	if mobile_hud_metrics == null or not is_node_ready() or cards.is_empty():
		return
	var area := mobile_hud_metrics.content_rect
	var plate := $GameShell/VBoxContainer as Control
	plate.set_anchors_preset(Control.PRESET_TOP_LEFT)
	var grid := $VBoxContainer as Control
	var bottom := get_viewport_rect().size.y - 14.0
	var column := area
	var salon := 0.0
	if size.x > size.y * 1.15:
		column.size.x = clampf(area.size.x * 0.32, 300.0, 460.0)
		salon = area.size.y * 0.5
		grid.set_anchors_preset(Control.PRESET_TOP_LEFT)
		grid.position = Vector2(column.end.x, area.position.y + 12.0)
		grid.size = Vector2(area.end.x - column.end.x - 14.0, bottom - area.position.y - 12.0)
	else:
		var columns := grid_container.columns
		var rows := ceili(cards.size() / float(columns))
		var ideal := (area.size.x - 28.0 - GRID_GAP * (columns - 1)) / columns * CARD_ASPECT * rows + GRID_GAP * (rows - 1)
		var spare := bottom - area.position.y - STRIP - ideal - 50.0
		salon = clampf(spare, 210.0, 290.0) if not _seats.is_empty() else clampf(spare, 90.0, 230.0)
		# A carta nunca fica menor que o alvo de toque por causa do salão.
		var least := rows * UIKit.TOQUE_MIN + (rows - 1) * 4.0
		salon = minf(salon, bottom - area.position.y - STRIP - 18.0 - least)
		var top := area.position.y + salon + STRIP + 18.0
		grid.set_anchors_preset(Control.PRESET_TOP_LEFT)
		grid.position = Vector2(area.position.x + 14.0, top)
		grid.size = Vector2(area.size.x - 28.0, bottom - top)

	var shown := _seats.values()
	var cell := column.size.x / maxi(shown.size(), 1)
	var index := 0
	for i: int in _seats:
		var seat: TableSeat = _seats[i]
		var width := minf(maxf(salon - TableSeat.PLATE * 0.62, 150.0), cell - (76.0 if em_rede and shown.size() > 2 else 104.0))
		seat.size = Vector2(width, minf(salon, width + TableSeat.PLATE * 0.62 + 20.0))
		seat.position = Vector2(column.position.x + cell * index + (cell - width - 66.0) * 0.5,
			area.position.y + salon - seat.size.y)
		_piles[i].position = seat.position + Vector2(width + 6.0, seat.size.y - 92.0)
		index += 1
	# Em pé o monte fica à esquerda da placa, na linha da borda da grade; deitada,
	# embaixo dela, no meio da coluna.
	var side := column.size.x < area.size.x
	var mine := 116.0 if _piles.size() > _seats.size() and not side else 0.0
	for i: int in _piles:
		if _seats.has(i):
			continue
		if side:
			_piles[i].position = Vector2(column.get_center().x - PairPile.CARD.x * 0.5 - 4.0,
				minf(area.position.y + salon + 150.0, bottom - 92.0))
		else:
			_piles[i].position = Vector2(column.position.x + 11.0, area.position.y + salon + 8.0)
	plate.position.x = column.position.x + 14.0 + mine
	plate.size.x = column.size.x - 28.0 - mine * (2.0 if column.size.x > 600.0 else 1.0)
	plate.position.y = area.position.y + salon + 14.0
	if room != null:
		var tall := get_viewport_rect().size.y - area.position.y
		var rim := area.size.y * 0.2 if column.size.x < area.size.x else salon - 30.0
		room.room_share = maxf(rim, 60.0) / tall
		room.arrange(Rect2(area.position, Vector2(area.size.x, tall)))


## Quem disputa senta no salão, com o monte ao lado. Quem está com o aparelho
## numa mesa em rede, ou joga sozinho, tem o monte na faixa da placa.
func _seat_people() -> void:
	for node: Control in _seats.values() + _piles.values() + _flights.get_children():
		node.queue_free()
	_seats.clear()
	_piles.clear()
	for i in (mesa.count if _em_disputa() else 1):
		var pile := PairPile.new()
		add_child(pile)
		_piles[i] = pile
		if not _em_disputa() or (em_rede and mesa.is_local(i)):
			continue
		var seat := TableSeat.new()
		seat.mouse_filter = Control.MOUSE_FILTER_IGNORE
		seat.persona = [TableSeat.Persona.CLARA, TableSeat.Persona.LEO, TableSeat.Persona.YUMI, TableSeat.Persona.RAUL][i % 4]
		seat.title = net_name(i + 1) if em_rede else tr("SEAT_PLAYER_N") % (i + 1)
		add_child(seat)
		pile.niche = true
		_seats[i] = seat
	move_child(_flights, -1)
	_layout_mobile_bands()


func _update_seats() -> void:
	for i: int in _seats:
		var seat: TableSeat = _seats[i]
		seat.caption = "%s: %d" % [tr("SCORE_PAIRS"), pairs_by_seat[i]]
		seat.active = i == current_player - 1 and not game_over
		seat.dimmed = not mesa.is_human(i)


## O par vai da grade para o monte de quem achou. Voa uma cópia: a carta da
## grade guarda o lugar, e a rolagem não corta o caminho.
func _collect(pair: Array, owner_seat: int) -> void:
	var pile: PairPile = _piles.get(owner_seat)
	if pile == null:
		return
	if AppSettings.reduced_motion():
		for card in pair:
			card.away = true
		pile.pairs += 1
		return
	if _seats.has(owner_seat):
		_seats[owner_seat].play(TableSeat.Kind.CHECK)
	for i in 2:
		var card: Control = pair[i]
		var copy := Control.new()
		copy.set_script(CARD_SCRIPT)
		copy.symbol_type = card.symbol_type
		copy.is_face_up = true
		copy.is_matched = true
		copy.hide()
		_flights.add_child(copy)
		copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
		copy.set_card_size(card.size)
		copy.size = card.size
		copy.pivot_offset = card.size * 0.5
		var tw := copy.create_tween()
		tw.tween_interval(0.35 + i * 0.09)
		tw.tween_callback(func() -> void:
			copy.position = card.global_position - _flights.global_position
			copy.show()
			card.away = true)
		tw.tween_property(copy, "scale", Vector2.ONE * 1.14, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(copy, "position", pile.top_point() - _flights.global_position - card.size * 0.5, 0.42) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		tw.parallel().tween_property(copy, "scale", Vector2.ONE * PairPile.CARD.y / card.size.y, 0.42)
		tw.parallel().tween_property(copy, "rotation", -0.35 if i == 0 else 0.0, 0.42)
		if i == 1:
			tw.tween_callback(func() -> void: pile.pairs += 1)
		tw.tween_callback(copy.queue_free)


func _start_new_game() -> void:
	if em_rede != net_active():
		em_rede = not em_rede
		_update_mode_button()
		$GameShell.set_level("")
	var cadeiras := net_seats() if em_rede else (2 if is_local_multiplayer else 1)
	mesa = SeatTable.for_game(self, cadeiras, false)
	sync = MatchSync.new(self, mesa)
	sync.start()
	btn_restart.hide()
	status_label.show()
	pairs_found = 0
	moves_count = 0
	pairs_by_seat.resize(maxi(2, cadeiras))
	pairs_by_seat.fill(0)
	current_player = _proxima_cadeira(cadeiras)
	game_over = false
	first_card = null
	second_card = null
	is_checking = false
	_started_at = Time.get_ticks_msec() / 1000.0
	begin_match("online" if em_rede else ("versus" if is_local_multiplayer else "solo"))

	# O baralho primeiro: e ele que fixa TOTAL_PAIRS do nivel, e o placar
	# "0/N pares" lido antes saia com o total do nivel anterior.
	_generate_deck()
	_seat_people()
	_update_ui()


## Mais de uma pessoa contando pares, neste aparelho ou em vários.
func _em_disputa() -> bool:
	return is_local_multiplayer or em_rede


## A cadeira que joga depois desta. As vazias são puladas.
func _proxima_cadeira(depois_de: int) -> int:
	var cadeira := depois_de
	for i in mesa.count:
		cadeira = cadeira % mesa.count + 1
		if mesa.is_human(cadeira - 1):
			return cadeira
	return depois_de


func _minha_vez() -> bool:
	return mesa.is_local(current_player - 1)


func _frase_da_vez() -> String:
	if em_rede:
		return tr("NET_YOUR_TURN") if _minha_vez() else tr("NET_THEIR_TURN") % net_name(current_player)
	return tr("MEMORY_PLAYER_TURN") % current_player


## O par errado fica à mostra antes de a vez passar, e a carta só vira de novo
## depois de parar. A jogada que chega nesse meio-tempo espera.
func net_busy() -> bool:
	return is_checking or cards.any(func(card: Control) -> bool: return card.is_animating)


func _generate_deck() -> void:
	for child in grid_container.get_children():
		child.queue_free()
	cards.clear()

	difficulty_level = DifficultyManager.get_level(game_id) if DifficultyManager else DifficultyManager.DEFAULT_LEVEL
	if em_rede:
		difficulty_level = DEGRAU_EM_REDE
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
	sync.shuffle(symbol_pool)
	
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
	if not mesa.acts_here(current_player - 1) or not _pode_virar(card):
		return
	sync.send(current_player - 1, {"card": cards.find(card)})
	_virar(card)


func _on_net_move(payload: Dictionary) -> void:
	if not em_rede or net_busy():
		return
	var act := sync.accept(payload)
	if act.is_empty() or act["seat"] != current_player - 1:
		return
	var index: Variant = act["a"].get("card")
	if index is int and index >= 0 and index < cards.size() and _pode_virar(cards[index]):
		_virar(cards[index])


## A cadeira fica vazia. Se a vez era dela, a carta que estava aberta fecha e
## joga a próxima; quem ficar sozinho termina a partida.
func _on_net_player_left(seat: int) -> void:
	mesa.seat_left(seat - 1)
	if not em_rede or game_over:
		return
	if seat == current_player:
		if first_card != null:
			first_card.flip(false)
			first_card = null
		current_player = _proxima_cadeira(seat)
	_update_ui()
	set_status(tr("NET_OPPONENT_LEFT") % net_name(seat) + " · " + _frase_da_vez())


## O cartão de quem perdeu a sala oferece a dupla local, então é nela que a mesa
## volta.
func _on_net_peer_left() -> void:
	is_local_multiplayer = true
	super()


func _pode_virar(card: Control) -> bool:
	return not is_checking and not game_over and cards.has(card) \
		and card != first_card and not card.is_matched


func _virar(card: Control) -> void:
	card.flip(true)

	if first_card == null:
		first_card = card
		if em_rede:
			set_status(tr("MEMORY_SECOND_CARD") if _minha_vez() else _frase_da_vez())
		else:
			set_status(tr("MEMORY_PLAYER_SECOND_CARD") % current_player if is_local_multiplayer else tr("MEMORY_SECOND_CARD"))
	else:
		second_card = card
		moves_count += 1
		_update_ui()
		_check_match()

func _still_checking(round_id: int, a: Variant, b: Variant) -> bool:
	return _same_round(round_id) and is_instance_valid(a) and is_instance_valid(b) \
		and first_card == a and second_card == b and not game_over


func _check_match() -> void:
	var round_id := _round_serial
	var a := first_card
	var b := second_card
	is_checking = true
	
	if MemoryRules.symbols_match(first_card.symbol_type, second_card.symbol_type):
		# Match found!
		pairs_found += 1
		if _em_disputa():
			pairs_by_seat[current_player - 1] += 1
		_update_ui()
		
		await get_tree().create_timer(0.2).timeout
		if not _still_checking(round_id, a, b):
			return
		if AudioManager: AudioManager.play_card_match()
		a.play_match_animation()
		b.play_match_animation()
		_collect([a, b], current_player - 1 if _em_disputa() else 0)
		
		first_card = null
		second_card = null
		is_checking = false
		
		if MemoryRules.is_game_won(pairs_found, TOTAL_PAIRS):
			_handle_game_won()
		elif em_rede:
			set_status(tr("MEMORY_PAIR_FOUND") if _minha_vez() else _frase_da_vez())
		else:
			set_status(tr("MEMORY_PLAYER_PAIR_FOUND") % current_player if is_local_multiplayer else tr("MEMORY_PAIR_FOUND"))
	else:
		# Mismatch
		set_status(tr("MEMORY_NO_PAIR"))
		await get_tree().create_timer(0.5).timeout
		if not _still_checking(round_id, a, b):
			return
		a.play_mismatch_shake()
		b.play_mismatch_shake()
		
		await get_tree().create_timer(0.62).timeout
		if not _still_checking(round_id, a, b):
			return
		a.flip(false)
		b.flip(false)
		first_card = null
		second_card = null
		is_checking = false
		if _em_disputa():
			current_player = _proxima_cadeira(current_player)
			_update_ui()
			set_status(_frase_da_vez())
		else:
			set_status(tr("MEMORY_FIND_PAIRS"))

## O resultado em rede sai de quem ficou até o fim.
func _encerrar_em_rede() -> void:
	var eu := mesa.local_index()
	var na_mesa: Array[int] = []
	var pares: Array[String] = []
	for i in mesa.count:
		if mesa.is_human(i):
			na_mesa.append(i)
			pares.append("%s %d" % [mesa.display_name(i, self), pairs_by_seat[i]])
	var lideres := MemoryRules.leaders(pairs_by_seat, na_mesa)
	var empate := lideres.size() > 1
	var venci := not empate and lideres[0] == eu

	var msg := tr("NET_OPPONENT_WINS") % net_name(lideres[0] + 1)
	if empate:
		msg = tr("MEMORY_LOCAL_DRAW_TITLE")
	elif venci:
		msg = tr("RESULT_YOU_WIN")
		if AudioManager: AudioManager.play_win()
	finish_game(msg + "\n" + " · ".join(pares), venci, {"mode": "online", "draw": empate and lideres.has(eu)})


func _handle_game_won() -> void:
	# Em rede quem saiu não vence, nem no retrato.
	var disputam: Array[int] = []
	for i in pairs_by_seat.size():
		if not em_rede or mesa.is_human(i):
			disputam.append(i)
	var lideres := MemoryRules.leaders(pairs_by_seat, disputam)
	for i: int in _seats:
		_seats[i].active = false
		_seats[i].winner = lideres.size() == 1 and lideres[0] == i
		_seats[i].react(-1 if i not in lideres else (0 if lideres.size() > 1 else 1), 0.2)
	if em_rede:
		_encerrar_em_rede()
		_deixar_so_o_cartao()
		return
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
		var rating := "3/3"
		if moves_count > TOTAL_PAIRS + 8: rating = "2/3"
		if moves_count > TOTAL_PAIRS + 16: rating = "1/3"
		msg = tr("RESULT_CONGRATS") + "\n" + tr("MEMORY_WIN_DESC") % [TOTAL_PAIRS, moves_count, rating]

	finish_game(msg, not is_draw and winner == 1, {
		"time": Time.get_ticks_msec() / 1000.0 - _started_at,
		"moves": moves_count,
		"perfect": moves_count <= TOTAL_PAIRS + 2,
		"winner": winner,
		"draw": is_draw,
		"mode": "versus" if is_local_multiplayer else "solo",
	})
	_deixar_so_o_cartao()


func _deixar_so_o_cartao() -> void:
	if uses_result_panel and result_panel != null:
		btn_restart.hide()
		status_label.hide()

func _update_ui() -> void:
	_update_seats()
	if em_rede:
		_update_net_ui()
		return
	set_counters([
		{"value": "%d/%d" % [pairs_found, TOTAL_PAIRS], "label": "SCORE_PAIRS"},
		{"value": moves_count, "label": "SCORE_PLAYS"},
	])
	if pairs_found == 0 and moves_count == 0:
		var start_status := tr("MEMORY_LOCAL_START") if is_local_multiplayer else tr("MEMORY_START")
		set_status(start_status)
		$GameShell.set_level(DifficultyManager.label_for(game_id))


## A barra só tem dois números: os meus pares e os do rival, ou do melhor deles.
## Com mais gente, a conta de cada um está na placa do assento.
func _update_net_ui() -> void:
	var eu := mesa.local_index()
	var melhor := 0
	var nomes: Array[String] = []
	for passo in range(1, mesa.count):
		var i := (eu + passo) % mesa.count
		if mesa.is_human(i):
			melhor = maxi(melhor, pairs_by_seat[i])
			nomes.append(net_name(i + 1))
	if nomes.is_empty():
		set_counters([
			{"value": "%d/%d" % [pairs_found, TOTAL_PAIRS], "label": "SCORE_PAIRS"},
			{"value": pairs_by_seat[eu], "label": "SCORE_YOU"},
		])
	else:
		set_duel_score(pairs_by_seat[eu], melhor, "SCORE_YOU", nomes[0] if nomes.size() == 1 else "COPAS_SCORE_RIVAL")
		set_active_side(_minha_vez())
	if pairs_found == 0 and moves_count == 0:
		set_status(_frase_da_vez())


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
	if top_bar != null and em_rede:
		top_bar.esconder_modo()
	elif top_bar != null:
		top_bar.oferecer_modo(not is_local_multiplayer)
	if rules_panel:
		for label in rules_panel.find_children("*", "Label", true, false):
			for suffix in ["GOAL", "S1_3", "TIP"]:
				var key := "RULES_MEMORIA_" + str(suffix)
				var solo := "RULES_MEMORIA_SOLO_" + str(suffix)
				var prev := tr(solo if _em_disputa() else key)
				if label.text.ends_with(prev):
					label.text = label.text.trim_suffix(prev) + tr(key if _em_disputa() else solo)


func net_waiting_me() -> bool:
	return _minha_vez()
