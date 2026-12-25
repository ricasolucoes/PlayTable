extends BaseGame

## 21 (Blackjack): a tela conduz a rodada; a crupiê, as cartas e as placas são
## de BlackjackStage.

var deck: Deck
var player_hand: CardHand
var dealer_hand: CardHand

const BlackjackTable := preload("res://games/blackjack/BlackjackTable.gd")
const BlackjackSeats := preload("res://games/blackjack/BlackjackSeats.gd")
const Stage := preload("res://games/blackjack/BlackjackStage.gd")

## Em rede cada pessoa joga a própria mão contra a mesma banca. Aqui a mão
## daqui continua sendo `player_hand`, e a banca, `dealer_hand`.
var online: bool = false
var match_table: BlackjackTable = null
var table: SeatTable = null
var sync: MatchSync = null
var _others: BlackjackSeats = null
## Cartas em movimento: a próxima jogada espera na fila.
var _moving: bool = false

## Sem rede só se joga contra a banca. O cartão de queda lê isto para dizer o
## que vem depois.
var vs_ai: bool = true

@onready var stage: Stage = $Stage
@onready var game_shell: GameShell = $GameShell
@onready var btn_hit: Button = $ActionButtons/BtnHit
@onready var btn_stand: Button = $ActionButtons/BtnStand

func _ready() -> void:
	menu_scene_path = MENU_CARTAS
	# O cartão de fim cobria a mão da casa. O placar já está nas placas.
	uses_result_panel = false
	status_label = game_shell.status_label
	btn_restart = game_shell.btn_restart
	game_shell.restart_requested.connect(_on_btn_restart_pressed)
	use_room()
	stage.arranged.connect(_align_room)
	# A crupiê encosta na placa de estado, que muda de altura com o texto.
	status_label.get_parent().minimum_size_changed.connect(_realign, CONNECT_DEFERRED)
	register_mobile_band(stage, &"content", 0.0)
	# O texto traduzido ainda traz um emoji de carta na frente.
	btn_hit.text = tr("BLACKJACK_BTN_HIT").trim_prefix("🃏 ")
	TableStyle.style_button(btn_hit, true)
	TableStyle.style_button(btn_stand)
	# Pedir, parar e jogar de novo ocupam o mesmo lugar, um de cada vez.
	for band: Control in [$ActionButtons, game_shell.get_node("ActionRail")]:
		band.set_meta("collapse_when_hidden", true)
	btn_restart.visibility_changed.connect(_sync_bottom)
	_sync_bottom()
	_align_room()
	player_hand = CardHand.new()
	dealer_hand = CardHand.new()
	_start_new_game()


func _sync_bottom() -> void:
	# O pai pode estar escondido: vale o estado do botão, não o da árvore.
	var done := btn_restart.visible
	$ActionButtons.visible = not done
	game_shell.get_node("ActionRail").visible = done
	_recompute_mobile_hud_metrics()


func _realign() -> void:
	_recompute_mobile_hud_metrics()
	_align_room()


## A borda da mesa passa na bandeja da crupiê, seja qual for a altura da tela.
func _align_room() -> void:
	stage.lift = maxf(0.0, stage.global_position.y - _game_header_end() - 8.0)
	var area := get_mobile_hud_metrics().content_rect
	if room != null and area.size.y > 1.0:
		room.room_share = clampf((stage.rim() - area.position.y) / area.size.y, 0.12, 0.70)


func _start_new_game() -> void:
	game_over = false
	online = net_active()
	_moving = false
	var round_id := _round_serial
	player_hand.clear()
	dealer_hand.clear()

	stage.clear()
	_set_actions_disabled(true)
	btn_restart.hide()
	if _others != null:
		_others.visible = false
		stage.seats = _others
	if online:
		_start_online_round()
		return
	
	deck = Deck.create_standard_52()
	deck.shuffle()
	if AudioManager:
		AudioManager.play_shuffle()
	
	# Distribuição inicial
	var p_c1 := deck.draw()
	var d_c1 := deck.draw() # Carta oculta do dealer
	var p_c2 := deck.draw()
	var d_c2 := deck.draw()
	
	player_hand.add(p_c1)
	dealer_hand.add(d_c1)
	player_hand.add(p_c2)
	dealer_hand.add(d_c2)
	
	stage.deal(Stage.PLAYER, p_c1)
	stage.deal(Stage.HOUSE, d_c1, false)
	stage.deal(Stage.PLAYER, p_c2)
	stage.deal(Stage.HOUSE, d_c2)

	set_status(tr("BLACKJACK_YOUR_TURN"))
	
	await _wait_for_deal()
	if _same_round(round_id) and not game_over:
		_check_naturals()
		_set_actions_disabled(game_over)


## Este jogo não usa o cartão de fim, então a queda da sala precisa devolver o
## botão que recomeça, agora contra a banca daqui.
func _on_net_peer_left() -> void:
	super()
	_moving = false
	_set_actions_disabled(true)
	btn_restart.show()


func _set_actions_disabled(value: bool) -> void:
	btn_hit.disabled = value
	btn_stand.disabled = value


func _wait_for_deal() -> void:
	await create_tween().tween_interval(maxf(stage.remaining(), 0.2)).finished


func _check_naturals() -> void:
	var player := BlackjackRules.is_blackjack(player_hand.get_all())
	var dealer := BlackjackRules.is_blackjack(dealer_hand.get_all())
	if player and dealer:
		_reveal_dealer_and_end(tr("BLACKJACK_MSG_PUSH"), false, true)
	elif player:
		_reveal_dealer_and_end(tr("BLACKJACK_NATURAL"), true)
	elif dealer:
		_reveal_dealer_and_end(tr("BLACKJACK_MSG_DEALER_BJ"), false)

func _on_btn_hit_pressed() -> void:
	if game_over or btn_hit.disabled:
		return
	if online:
		_play_here(true)
		return
	var round_id := _round_serial
	_set_actions_disabled(true)
	
	var card := deck.draw()
	player_hand.add(card)
	stage.deal(Stage.PLAYER, card)
	
	await _wait_for_deal()
	if not _same_round(round_id) or game_over:
		return
	if BlackjackRules.is_busted(player_hand.get_all()):
		_reveal_dealer_and_end(tr("BLACKJACK_YOU_BUST"), false)
	else:
		_set_actions_disabled(false)

func _on_btn_stand_pressed() -> void:
	var round_id := _round_serial
	if game_over or btn_stand.disabled: return
	if online:
		_play_here(false)
		return
	
	_set_actions_disabled(true)
	set_status(tr("BLACKJACK_DEALER_TURN"))
	
	stage.reveal()
		
	await get_tree().create_timer(0.6).timeout
	if not _same_round(round_id):
		return
	
	# Dealer joga até 17+
	while BlackjackRules.should_dealer_hit(dealer_hand.get_all()):
		await get_tree().create_timer(0.6).timeout
		if not _same_round(round_id):
			return
		var card := deck.draw()
		dealer_hand.add(card)
		stage.deal(Stage.HOUSE, card)
		await _wait_for_deal()
		if not _same_round(round_id):
			return
		
	var outcome := BlackjackRules.determine_winner(player_hand.get_all(), dealer_hand.get_all())
	var d_score := BlackjackRules.calculate_hand_value(dealer_hand.get_all())
	
	if outcome == BlackjackRules.Winner.PLAYER:
		if d_score > 21:
			_end_game(tr("BLACKJACK_DEALER_BUST") % d_score, true)
		else:
			_end_game(tr("BLACKJACK_YOU_WIN_ROUND"), true)
	elif outcome == BlackjackRules.Winner.DEALER:
		_end_game(tr("BLACKJACK_DEALER_WINS") % d_score, false)
	else:
		_end_game(tr("BLACKJACK_MSG_PUSH"), false, true)

# ------------------------------------------------------------ partida em rede

## Todos embaralham com a mesma semente e dão as mesmas cartas. Quem já saiu
## recebe a mão dele e para: a distribuição não pode depender de quem soube
## primeiro da saída.
func _start_online_round() -> void:
	var round_id := _round_serial
	table = SeatTable.for_game(self, net_seats())
	sync = MatchSync.new(self, table)
	sync.start()
	deck = Deck.create_standard_52()
	sync.shuffle_cards(deck)
	if AudioManager:
		AudioManager.play_shuffle()
	match_table = BlackjackTable.new(net_seats(), deck)
	player_hand = match_table.hands[table.local_index()]
	dealer_hand = match_table.dealer
	for i in 2:
		stage.deal(Stage.PLAYER, player_hand.get_card(i))
		stage.deal(Stage.HOUSE, dealer_hand.get_card(i), i == 1)
	_seat_others()
	_moving = true
	await _wait_for_deal()
	if _still_playing(round_id):
		_next_turn()


func _still_playing(round_id: int) -> bool:
	return _same_round(round_id) and not game_over


## Quem está na mesa, menos a pessoa daqui e quem saiu em outra rodada.
func _seat_others() -> void:
	if _others == null:
		_others = BlackjackSeats.new()
		stage.add_child(_others)
	var names := {}
	for i in table.count:
		if table.is_remote(i):
			names[i] = net_name(i + 1)
	_others.seat_people(names)
	_others.visible = not names.is_empty()
	_show_others()
	stage.seats = _others


func _show_others(final: bool = false) -> void:
	for i in table.count:
		var key := match_table.state_key(i, final)
		if table.is_ai(i) and not final:
			key = "BLACKJACK_SEAT_LEFT"
		_others.show_hand(i, match_table.score(i), match_table.hands[i].get_all(),
			tr(key) if key != "" else "", i == match_table.turn)
		if final and table.is_remote(i):
			_others.react(i, {"player": 1, "draw": 0, "dealer": -1}[match_table.result(i)["winner"]])


## Passa a vez adiante. Quem saiu para na hora, no mesmo ponto em todos os
## aparelhos.
func _next_turn() -> void:
	while match_table.turn >= 0 and table.is_ai(match_table.turn):
		match_table.stand(match_table.turn)
	_show_others()
	if match_table.turn < 0:
		_play_dealer()
		return
	_moving = false
	var mine := table.is_local(match_table.turn)
	set_status(tr("NET_YOUR_TURN") if mine else tr("NET_THEIR_TURN") % net_name(match_table.turn + 1))
	_set_actions_disabled(not mine)


func _play_here(hit: bool) -> void:
	var seat := table.local_index()
	if _moving or match_table.turn != seat:
		return
	sync.send(seat, {"hit": hit})
	_apply_play(seat, hit)


func _on_net_move(payload: Dictionary) -> void:
	if not online or game_over or _moving or not payload.get("seat") is int:
		return
	var act := sync.accept(payload)
	# A cadeira de quem saiu para sozinha; ninguém joga por ela.
	if act.is_empty() or act["seat"] != match_table.turn or not table.is_remote(act["seat"]):
		return
	var hit: Variant = act["a"].get("hit")
	if hit is bool:
		_apply_play(act["seat"], hit)


func _apply_play(seat: int, hit: bool) -> void:
	var round_id := _round_serial
	_moving = true
	_set_actions_disabled(true)
	if hit:
		var card := match_table.hit(seat)
		if table.is_local(seat):
			stage.deal(Stage.PLAYER, card)
		_show_others()
		await _wait_for_deal()
		if not _still_playing(round_id):
			return
		if table.is_local(seat) and BlackjackRules.is_busted(player_hand.get_all()):
			# A frase da vez de outra pessoa apagaria o aviso na hora.
			set_status(tr("BLACKJACK_YOU_BUST"))
			await get_tree().create_timer(0.9).timeout
			if not _still_playing(round_id):
				return
	else:
		match_table.stand(seat)
	_next_turn()


func _play_dealer() -> void:
	var round_id := _round_serial
	_moving = true
	_set_actions_disabled(true)
	set_status(tr("BLACKJACK_DEALER_TURN"))
	stage.reveal()
	await get_tree().create_timer(0.6).timeout
	if not _still_playing(round_id):
		return
	while match_table.dealer_draws():
		await get_tree().create_timer(0.6).timeout
		if not _still_playing(round_id):
			return
		stage.deal(Stage.HOUSE, match_table.dealer_hit())
		await _wait_for_deal()
		if not _still_playing(round_id):
			return
	_moving = false
	_show_others(true)
	var mine := match_table.result(table.local_index())
	stage.settle(1 if mine["winner"] == "player" else 0 if mine["winner"] == "draw" else -1)
	finish_game(_online_message(mine["reason"]), mine["winner"] == "player",
		{"mode": "online", "draw": mine["winner"] == "draw"})


func _online_message(reason: String) -> String:
	var dealer_score := BlackjackRules.calculate_hand_value(dealer_hand.get_all())
	match reason:
		"player_bust":
			return tr("BLACKJACK_YOU_BUST")
		"dealer_bust":
			return tr("BLACKJACK_DEALER_BUST") % dealer_score
		"blackjack":
			return tr("BLACKJACK_NATURAL")
		"dealer_blackjack":
			return tr("BLACKJACK_MSG_DEALER_BJ")
		"higher_score":
			return tr("BLACKJACK_YOU_WIN_ROUND")
		"dealer_higher":
			return tr("BLACKJACK_DEALER_WINS") % dealer_score
	return tr("BLACKJACK_MSG_PUSH")


func net_busy() -> bool:
	return online and _moving


func _on_net_player_left(seat: int) -> void:
	if not online:
		return
	table.seat_left(seat - 1)
	if game_over or _moving:
		return
	if match_table.turn == seat - 1:
		_next_turn()
	else:
		_show_others()


func _reveal_dealer_and_end(msg: String, is_player_win: bool, draw: bool = false) -> void:
	stage.reveal()
	_end_game(msg, is_player_win, draw)

func _end_game(msg: String, is_player_win: bool, draw: bool = false) -> void:
	stage.settle(0 if draw else 1 if is_player_win else -1)
	finish_game(msg, is_player_win, {"draw": draw})
	_set_actions_disabled(true)


func net_waiting_me() -> bool:
	return not btn_hit.disabled
