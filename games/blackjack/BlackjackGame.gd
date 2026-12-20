extends BaseGame

## BlackjackGame: 21 / Blackjack 3D com Cartas Físicas em Mesa de Cassino e Animação de Distribuição

var deck: Deck
const DEAL_DURATION := 0.45
var player_hand: CardHand
var dealer_hand: CardHand

var player_cards_3d: Array = []
var dealer_cards_3d: Array = []

## Onde cada lado da mesa fica e a distância entre os centros das cartas.
const DEALER_Z := -1.30
const PLAYER_Z := 1.30
const CARD_PITCH := Tokens3D.CARD_WIDTH + 0.055
const ZONE_SIZE := Vector2(3.15, 1.45)

@onready var cards_root: Node3D = $CardsRoot
@onready var game_shell: GameShell = $GameShell
@onready var btn_hit: Button = $ActionButtons/BtnHit
@onready var btn_stand: Button = $ActionButtons/BtnStand

func _ready() -> void:
	menu_scene_path = MENU_CARTAS
	env_3d = $TabletopEnvironment3D
	status_label = game_shell.status_label
	btn_restart = game_shell.btn_restart
	game_shell.restart_requested.connect(_on_btn_restart_pressed)
	env_3d.set_felt_color(Color(0.06, 0.32, 0.18)) # Verde cassino clássico
	# A HUD come 210 px em cima e os botoes 120 embaixo; a mesa ocupa o resto.
	# Sem isto a camera usava o enquadramento padrao de 6x6 unidades e as cartas
	# -- que juntas nao passam de 3,5 -- ficavam do tamanho de um selo.
	fit_table(Vector2(ZONE_SIZE.x + 0.16, (PLAYER_Z - DEALER_Z) + ZONE_SIZE.y + 0.45),
		Vector3.ZERO, 78)
	_build_table_zones()
	player_hand = CardHand.new()
	dealer_hand = CardHand.new()
	_start_new_game()


## Marca no feltro de quem e cada fileira. Duas fileiras de cartas iguais no
## meio do verde nao dizem qual e a mao de quem.
func _build_table_zones() -> void:
	cards_root.add_child(TableZone3D.create(ZONE_SIZE, Vector3(0.0, 0.0, DEALER_Z),
		tr("BLACKJACK_DEALER_ZONE"), Color(0.96, 0.80, 0.36), true))
	cards_root.add_child(TableZone3D.create(ZONE_SIZE, Vector3(0.0, 0.0, PLAYER_Z),
		tr("LABEL_YOUR_HAND"), Color(0.52, 0.86, 1.0)))

func _start_new_game() -> void:
	game_over = false
	var round_id := _round_serial
	player_hand.clear()
	dealer_hand.clear()

	for c in player_cards_3d: c.queue_free()
	for c in dealer_cards_3d: c.queue_free()
	player_cards_3d.clear()
	dealer_cards_3d.clear()
	
	_set_actions_disabled(true)
	btn_restart.hide()
	
	deck = Deck.create_standard_52()
	deck.shuffle()
	if AudioManager:
		AudioManager.play_shuffle()
	
	# Distribuição inicial em 3D
	var p_c1 := deck.draw()
	var d_c1 := deck.draw() # Carta oculta do dealer
	var p_c2 := deck.draw()
	var d_c2 := deck.draw()
	
	player_hand.add(p_c1)
	dealer_hand.add(d_c1)
	player_hand.add(p_c2)
	dealer_hand.add(d_c2)
	
	_spawn_card_3d(p_c1, true, 0, true)
	_spawn_card_3d(d_c1, false, 0, false) # Oculta
	_spawn_card_3d(p_c2, true, 1, true)
	_spawn_card_3d(d_c2, false, 1, true) # Visível
	
	_update_labels(false)
	set_status(tr("BLACKJACK_YOUR_TURN"))
	
	await _wait_for_deal()
	if _same_round(round_id) and not game_over:
		_check_naturals()
		_set_actions_disabled(game_over)


func _set_actions_disabled(value: bool) -> void:
	btn_hit.disabled = value
	btn_stand.disabled = value


func _wait_for_deal() -> void:
	await create_tween().tween_interval(Quality3D.duration(DEAL_DURATION)).finished


func _check_naturals() -> void:
	var player := BlackjackRules.is_blackjack(player_hand.get_all())
	var dealer := BlackjackRules.is_blackjack(dealer_hand.get_all())
	if player and dealer:
		_reveal_dealer_and_end(tr("BLACKJACK_MSG_PUSH"), false, true)
	elif player:
		_reveal_dealer_and_end(tr("BLACKJACK_NATURAL"), true)
	elif dealer:
		_reveal_dealer_and_end(tr("BLACKJACK_MSG_DEALER_BJ"), false)

func _spawn_card_3d(card: Card, is_player: bool, index: int, face_up: bool) -> Card3D:
	var c_3d := preload("res://shared/3d/Card3D.tscn").instantiate()
	var disp_val := card.get_display_value()
	var suit_sym := card.get_suit_symbol()
	c_3d.setup(disp_val, suit_sym, face_up)
	
	# A carta sai do sabot, no canto da mesa, e viaja ate o lugar dela.
	c_3d.position = Vector3(2.6, 0.4, -2.2)
	cards_root.add_child(c_3d)

	if is_player:
		player_cards_3d.append(c_3d)
	else:
		dealer_cards_3d.append(c_3d)

	_relayout_hand(is_player, index)
	return c_3d


## Recentra a fileira de um lado da mesa.
##
## A versao anterior punha a primeira carta sempre em x = -1.2 e ia somando: com
## duas cartas a mao ficava torta a esquerda, e com cinco vazava a zona pela
## direita. Aqui a fileira e sempre centrada na zona, seja qual for o tamanho.
func _relayout_hand(is_player: bool, animate_from: int = -1) -> void:
	var cards: Array = player_cards_3d if is_player else dealer_cards_3d
	if cards.is_empty():
		return
	var z: float = PLAYER_Z if is_player else DEALER_Z
	# Mesmo em uma mão com vários ases, não cubra o naipe da carta vizinha.
	var rows := ceili(cards.size() / 6.0)
	var across := ceili(float(cards.size()) / rows)
	var scale_factor := minf(1.0, (ZONE_SIZE.x - 0.10) / (across * CARD_PITCH))
	var row_pitch := (ZONE_SIZE.y - 0.08) / rows
	scale_factor = minf(scale_factor, row_pitch / (Tokens3D.CARD_LENGTH + 0.08))

	for i in cards.size():
		var card: Card3D = cards[i]
		card.scale = Vector3.ONE * scale_factor
		var row := floori(float(i) / across)
		var count := mini(across, cards.size() - row * across)
		var x := (i % across - (count - 1) * 0.5) * CARD_PITCH * scale_factor
		var target := Vector3(x, 0.05, z + (row - (rows - 1) * 0.5) * row_pitch)
		if i == animate_from:
			card.deal_to(target, 0.0, DEAL_DURATION)
		else:
			card.move_to(target)

func _update_labels(show_dealer: bool) -> void:
	var p_score := BlackjackRules.calculate_hand_value(player_hand.get_all())
	# A carta virada da mesa continua virada no placar: "14+" e nao um numero
	# fechado, senao a barra entrega o que a mesa esta escondendo.
	var mesa := ""
	if show_dealer or game_over:
		mesa = str(BlackjackRules.calculate_hand_value(dealer_hand.get_all()))
	else:
		mesa = "%d+" % BlackjackRules.calculate_hand_value(dealer_hand.get_all().slice(1))
	set_duel_score(p_score, mesa, "SCORE_YOUR_HAND", "SCORE_TABLE")

func _on_btn_hit_pressed() -> void:
	if game_over or btn_hit.disabled:
		return
	var round_id := _round_serial
	_set_actions_disabled(true)
	
	var card := deck.draw()
	player_hand.add(card)
	_spawn_card_3d(card, true, player_hand.size() - 1, true)
	_update_labels(false)
	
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
	
	_set_actions_disabled(true)
	set_status(tr("BLACKJACK_DEALER_TURN"))
	
	# Vira a carta oculta do dealer em 3D
	if dealer_cards_3d.size() > 0:
		dealer_cards_3d[0].flip(true, 0.4)
		
	await get_tree().create_timer(0.6).timeout
	if not _same_round(round_id):
		return
	_update_labels(true)
	
	# Dealer joga até 17+
	while BlackjackRules.should_dealer_hit(dealer_hand.get_all()):
		await get_tree().create_timer(0.6).timeout
		if not _same_round(round_id):
			return
		var card := deck.draw()
		dealer_hand.add(card)
		_spawn_card_3d(card, false, dealer_hand.size() - 1, true)
		_update_labels(true)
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

func _reveal_dealer_and_end(msg: String, is_player_win: bool, draw: bool = false) -> void:
	if dealer_cards_3d.size() > 0:
		dealer_cards_3d[0].flip(true, 0.4)
	_update_labels(true)
	_end_game(msg, is_player_win, draw)

func _end_game(msg: String, is_player_win: bool, draw: bool = false) -> void:
	finish_game(msg, is_player_win, {"draw": draw})
	_set_actions_disabled(true)


func _apresentar_resultado(message: String, player_won: bool, draw: bool, dupla: bool = false) -> void:
	var score := "%s %d × %d %s" % [
		tr("SCORE_YOUR_HAND"), BlackjackRules.calculate_hand_value(player_hand.get_all()),
		BlackjackRules.calculate_hand_value(dealer_hand.get_all()), tr("SCORE_TABLE")]
	super._apresentar_resultado(score if draw else message + "\n" + score, player_won, draw, dupla)
