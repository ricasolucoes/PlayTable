extends BaseGame

## Cores & Cartas: a partida, de um contra a máquina ou de até quatro em rede. O
## que se vê da mesa mora em `UnoMesaVista`.

## Chaves de traducao: a cor ativa aparece no banner da mesa.
const COLOR_NAMES = {
	Card.ColorType.RED: "COLOR_RED",
	Card.ColorType.BLUE: "COLOR_BLUE",
	Card.ColorType.GREEN: "COLOR_GREEN",
	Card.ColorType.YELLOW: "COLOR_YELLOW",
	Card.ColorType.WILD: "COLOR_WILD"
}

var draw_pile: Deck
var discard_pile: CardPile
var player_hand: CardHand
var ai_hand: CardHand

var active_color: Card.ColorType = Card.ColorType.RED
var is_player_turn: bool = true

## Degrau de 1 a 10 do DifficultyManager. Vira a chance de a IA largar a
## prioridade e sortear a carta.
var ai_level: int = DifficultyManager.DEFAULT_LEVEL
var waiting_color_pick: bool = false
var pending_wild4: bool = false
## Sem rede só se joga contra a máquina; o cartão de queda lê isto.
var vs_ai: bool = true

const Vista := preload("res://games/unolike/UnoMesaVista.gd")
const CartaNaMao := preload("res://games/unolike/UnoCartaNaMao.gd")
const Carta := preload("res://games/unolike/UnoCarta.gd")
const ELENCO := ["", "Yumi", "Léo", "Clara", "Raul"]

## Adversários, monte, descarte e marcador da cor.
var vista: Vista

## De onde a carta tocada sai: do lugar dela na mão ou de onde o dedo a soltou.
var _origem := Vector2.INF
## As últimas da mão que ainda voam do monte, e quando (ms) a primeira chega.
var _novas := 0
var _chegada := 0

## Partida com outros aparelhos: uma cadeira por pessoa que começou. A regra
## mora em `UnoTable`; aqui `player_hand`, `discard_pile`, `active_color` e
## `is_player_turn` passam a ser o que a pessoa deste aparelho vê dela.
const UnoTable := preload("res://games/unolike/UnoTable.gd")
var em_rede: bool = false
var table: SeatTable = null
var sync: MatchSync = null
var mesa: UnoTable = null

## Só o último pedido à máquina vale: a saída de alguém pede de novo.
var _pedido_da_maquina: int = 0

## O curinga tocado que espera a cor. Em rede ele só sai da mão com ela.
var _curinga: int = -1

## Os adversários em rede, na ordem dos lugares da vista: `{"seat"}`.
var _leques: Array[Dictionary] = []

@onready var _drag := preload("res://shared/ui/PieceDrag.gd").new()

@onready var shell: GameShell = $UI/GameShell
@onready var active_color_banner: Label = $UI/ActiveColorBanner
@onready var player_cards_container: HBoxContainer = $UI/PlayerArea/ScrollContainer/CardsContainer
@onready var color_picker_veil: ColorRect = $UI/ColorPickerVeil
@onready var color_picker_modal: PanelContainer = $UI/ColorPickerModal
@onready var color_picker_grid: GridContainer = $UI/ColorPickerModal/VBox/Grid
const DEAL_TIME := 0.35
var _landing: Tween
var _jump := Button.new()
@onready var _strip: ScrollContainer = $UI/PlayerArea/ScrollContainer
@onready var btn_draw: Button = $UI/BtnDraw

func _ready() -> void:
	menu_scene_path = MENU_CARTAS
	status_label = shell.status_label
	btn_restart = shell.btn_restart
	shell.restart_requested.connect(_on_restart_pressed)
	_jump.hide()
	$UI.add_child(_jump)
	$UI.move_child(_jump, color_picker_veil.get_index())
	TableStyle.style_button(_jump)
	shell.set_level("")
	# Aqui a partida recomeça pelo resultado; a faixa vazia do botão empurraria a mão.
	shell.get_node("ActionRail").hide()
	active_color_banner.add_theme_font_size_override("font_size", 26)
	active_color_banner.add_theme_color_override("font_color", TableStyle.CREAM)
	active_color_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	active_color_banner.add_theme_stylebox_override("normal", TableStyle.plate())
	vista = Vista.new(active_color_banner)
	$UI.add_child(vista)
	$UI.move_child(vista, 0)
	vista.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	vista.monte_tocado.connect(_on_btn_draw_pressed)
	# A faixa não corta: a carta erguida e a do canto do leque passam da borda.
	_strip.clip_contents = false
	_jump.pressed.connect(_show_hidden)
	_strip.get_h_scroll_bar().value_changed.connect(_refresh_jump.unbind(1))
	player_cards_container.sort_children.connect(_refresh_jump)
	resized.connect(_arrange_room)
	$UI/PlayerArea.item_rect_changed.connect(_arrumar)
	use_room(TableRoom.FELT_PLUM)
	add_child(_drag)
	_drag.tapped.connect(_on_player_card_clicked)
	_drag.dropped.connect(_on_card_dropped)
	_ligar_botoes_de_cor()
	player_hand = CardHand.new()
	ai_hand = CardHand.new()
	discard_pile = CardPile.new()
	_start_new_game()


## Liga os quatro botões do modal à cor que cada um anuncia.
##
## A cor vem do enum, e não de um número no `.tscn`: lá, 0 a 3 eram NONE, RED,
## BLACK e BLUE, e escolher "Vermelho" deixava a mesa sem cor.
const CORES_DO_MODAL := [
	Card.ColorType.RED, Card.ColorType.BLUE,
	Card.ColorType.GREEN, Card.ColorType.YELLOW,
]

func _ligar_botoes_de_cor() -> void:
	var botoes := color_picker_grid.get_children()
	for i in range(mini(botoes.size(), CORES_DO_MODAL.size())):
		var b := botoes[i] as Button
		if b == null:
			continue
		var cor_tipo: int = CORES_DO_MODAL[i]
		var cor := UnoCardArt2D.color_of(UnoCardArt2D.color_key(cor_tipo))
		for estado in ["normal", "hover", "pressed", "focus"]:
			var st := TableStyle.plate(cor.darkened(0.14) if estado == "pressed" else cor, UnoCardArt2D.PAPER, 18)
			st.content_margin_top = 92
			st.content_margin_bottom = 8
			b.add_theme_stylebox_override(estado, st)
		for estado in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(estado, UnoCardArt2D.PAPER)
		b.add_theme_color_override("font_outline_color", Color(0.06, 0.06, 0.09))
		b.add_theme_constant_override("outline_size", 8)
		b.add_theme_font_size_override("font_size", 28)
		b.draw.connect(func() -> void:
			Carta.simbolo(b, Vector2(b.size.x * 0.5, 56), 30.0, UnoCardArt2D.color_key(cor_tipo), UnoCardArt2D.PAPER))
		b.self_modulate = Color.WHITE
		b.pressed.connect(_on_color_chosen.bind(cor_tipo))
	color_picker_modal.add_theme_stylebox_override("panel", TableStyle.plate(TableStyle.NIGHT, TableStyle.BRASS, 22))


func _start_new_game() -> void:
	if _landing:
		_landing.kill()
	_landing = null
	btn_draw.show()
	_origem = Vector2.INF
	_novas = 0
	_strip.scroll_horizontal = 0
	game_over = false
	waiting_color_pick = false
	pending_wild4 = false
	btn_restart.hide()
	_mostrar_modal_de_cor(false)
	
	ai_level = DifficultyManager.get_level(game_id)
	_pedido_da_maquina += 1
	_leques.clear()
	em_rede = net_active()
	if em_rede:
		_net_comecar()
		return
	draw_pile = Deck.create_uno_deck()
	draw_pile.shuffle()
	
	player_hand.clear()
	ai_hand.clear()
	discard_pile.clear()
	
	for i in range(7):
		player_hand.add(draw_pile.draw())
		ai_hand.add(draw_pile.draw())
		
	var first_card := draw_pile.draw()
	while first_card != null and first_card.color_type == Card.ColorType.WILD:
		draw_pile.push_front(first_card)
		draw_pile.shuffle()
		first_card = draw_pile.draw()
		
	discard_pile.push(first_card)
	active_color = first_card.color_type
	is_player_turn = true
	
	var persona := clampi(ai_level / 3, 0, 3) + 1
	vista.sentar([{"persona": persona, "title": ELENCO[persona], "caption": tr(DifficultyManager.tier_name(ai_level))}] as Array[Dictionary])
	_distribuir()
	set_status(tr("UNO_YOUR_TURN"))
	_update_ui()
	shell.timer.reset()
	shell.timer.start()

## A carta sai de quem jogou e cai no descarte. `lugar` é o da vista; -1 abre a mesa.
func _baixar_na_vista(card: Card, lugar: int) -> void:
	vista.baixar(lugar, card, _origem if lugar == 0 else Vector2.INF)
	_origem = Vector2.INF
	if AudioManager:
		AudioManager.play_card_flip()


## As mãos saem do monte e a carta que abre a mesa cai por último.
## Espera a mesa ter medida: antes do primeiro layout não há para onde voar.
func _distribuir() -> void:
	_novas = 7
	_chegada = Time.get_ticks_msec() + 500
	if not get_tree().process_frame.is_connected(_dar_cartas):
		get_tree().process_frame.connect(_dar_cartas, CONNECT_ONE_SHOT)


func _dar_cartas() -> void:
	_arrumar()
	for lugar in vista.assentos.size() + 1:
		_comprar_na_vista(lugar, 7, lugar * 0.05)
	_update_ui()
	if not vista.tem_descarte():
		_baixar_na_vista(discard_pile.peek(), -1)


func _comprar_na_vista(lugar: int, quantas: int, espera := 0.0) -> void:
	if quantas <= 0:
		return
	var chega := vista.comprar(lugar, quantas, espera)
	if lugar == 0:
		_novas = quantas
		_chegada = Time.get_ticks_msec() + roundi(chega * 1000.0)


func _draw_from_deck() -> Card:
	if draw_pile.is_empty():
		if discard_pile.size() > 1:
			var top := discard_pile.pop()
			draw_pile.recycle_from(discard_pile.get_all())
			discard_pile.clear()
			discard_pile.push(top)
			draw_pile.shuffle()
			set_status(tr("UNO_RECYCLED"))
		else:
			return null
	return draw_pile.draw()

func _update_ui() -> void:
	_drag.cancel()
	btn_draw.disabled = game_over or waiting_color_pick or not is_player_turn or _landing != null
	if em_rede:
		_net_pintar_adversarios()
	else:
		set_duel_score(_count(player_hand), _count(ai_hand), "SCORE_YOURS", vista.assentos[0].title)
		vista.mostrar([player_hand.size(), ai_hand.size()] as Array[int], draw_pile.size(),
			UnoCardArt2D.color_key(active_color), -1 if game_over else (0 if is_player_turn else 1))
	active_color_banner.text = tr(str(COLOR_NAMES.get(active_color, "COLOR_UNDEFINED")))
	active_color_banner.accessibility_name = tr("UNO_ACTIVE_COLOR") % active_color_banner.text
	# Sem nada para baixar, comprar é a única jogada e o botão se destaca.
	TableStyle.style_button(btn_draw, not btn_draw.disabled
		and UnoRules.get_playable_cards(player_hand.cards, active_color, discard_pile.peek()).is_empty())

	# Mão do jogador
	for c in player_cards_container.get_children():
		player_cards_container.remove_child(c)
		c.queue_free()
	var top_card := discard_pile.peek()
	
	for i in range(player_hand.size()):
		var card := player_hand.get_card(i)
		var view := CartaNaMao.new(card)
		view.accessibility_name = "%s %s" % [tr(COLOR_NAMES[card.color_type]), UnoCardArt2D.label_for(UnoCardArt2D.kind_key(card))]
		view.playable = is_player_turn and not game_over and not waiting_color_pick \
			and UnoRules.can_play_card(card, top_card, active_color)
		if view.playable and not _landing:
			_drag.bind_source(view, i, player_cards_container.get_parent())
		player_cards_container.add_child(view)
		var falta := (_chegada - Time.get_ticks_msec()) / 1000.0
		var ordem := i - (player_hand.size() - _novas)
		if ordem >= 0 and falta + ordem * Vista.PASSO > 0.0:
			view.surgir(falta + ordem * Vista.PASSO)
	_size_hand()


func _count(hand: CardHand) -> String:
	return "1!" if hand.size() == 1 else str(hand.size())


## O salão vai até o pé da tela, porque a mão fica sobre o feltro.
func _arrange_room() -> void:
	if room == null or not is_inside_tree():
		return
	var tela := get_viewport_rect().size
	var topo := get_mobile_hud_metrics().content_rect.position.y
	var deitada := tela.x > tela.y
	room.room_share = 0.22 if deitada else 0.235
	room.arrange(Rect2(0, topo, tela.x, tela.y - topo))
	var carta := minf(tela.x * 0.208, tela.y * (0.175 if deitada else 0.125))
	$UI/PlayerArea.custom_minimum_size.y = ceilf(carta * Carta.RATIO * 1.24) - _strip.offset_bottom
	_schedule_layout()


func _schedule_layout() -> void:
	_arrumar.call_deferred()
	# As faixas só assentam depois do primeiro passe de layout.
	if not get_tree().process_frame.is_connected(_arrumar):
		get_tree().process_frame.connect(_arrumar, CONNECT_ONE_SHOT)


func _arrumar() -> void:
	if not is_inside_tree():
		return
	var tela := get_viewport_rect().size
	var deitada := tela.x > tela.y
	var topo := get_mobile_hud_metrics().content_rect.position.y + (56.0 if deitada else 64.0)
	var pe := _strip.get_global_rect().position.y
	vista.arrumar(Rect2(0, topo, tela.x, pe - topo), deitada)
	btn_draw.size = Vector2(maxf(150.0, btn_draw.get_combined_minimum_size().x), UIKit.TOQUE_MIN)
	btn_draw.position = vista.lugar_do_botao(btn_draw.size)
	_jump.size = Vector2(112, UIKit.TOQUE_MIN)
	_jump.position = Vector2(tela.x - 128.0, pe - 100.0)
	_size_hand()


func _hidden_cards() -> Array[Control]:
	var hidden: Array[Control] = []
	var bounds := _strip.get_global_rect()
	var left: Array[Control] = []
	for card in player_cards_container.get_children():
		if card.playable and not bounds.encloses(card.get_global_rect()):
			if card.global_position.x < bounds.position.x:
				left.append(card)
			else:
				hidden.append(card)
	hidden.append_array(left)
	return hidden


func _refresh_jump() -> void:
	var hidden := _hidden_cards()
	_jump.visible = not hidden.is_empty() and not game_over
	if _jump.visible:
		_jump.text = "%d %s" % [hidden.size(), "→" if hidden[0].global_position.x >= _strip.global_position.x else "←"]
		_jump.accessibility_name = "%s · %s" % [_jump.text, hidden[0].accessibility_name]


func _show_hidden() -> void:
	var hidden := _hidden_cards()
	if not hidden.is_empty():
		_strip.ensure_control_visible(hidden[0])


## A mão inicial cabe inteira, em leque. A partir da oitava, a faixa rola sem
## apertar os alvos: cada carta mostra ao menos um dedo de largura.
func _size_hand() -> void:
	if not player_hand or not vista:
		return
	var count := maxi(1, player_hand.size())
	var available := _strip.size.x
	var height := _strip.size.y
	var width := floorf(height / (Carta.RATIO * 1.24))
	var folga := height - width * Carta.RATIO
	var step := width * 0.94
	if count > 1:
		step = clampf(floorf((available - width - 12.0) / (count - 1)), UIKit.TOQUE_MIN, step)
	player_cards_container.add_theme_constant_override("separation", roundi(step - width))
	var meio := (count - 1) * 0.5
	for view in player_cards_container.get_children():
		view.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		view.custom_minimum_size = Vector2(width, height)
		var lado: float = (view.get_index() - meio) / maxf(3.0, meio)
		view.acomodar(width, folga, lado, is_player_turn and not game_over and not view.playable)
	vista.mao = _strip.get_global_rect().get_center()
	vista.largura_da_mao = width


func _on_card_dropped(idx: int, point: Vector2) -> void:
	if rules_panel.is_open():
		return
	if vista.area_do_descarte().grow(48.0).has_point(point):
		_origem = point
		_on_player_card_clicked(idx)
		_origem = Vector2.INF


func _on_player_card_clicked(idx: int) -> void:
	if not is_player_turn or game_over or waiting_color_pick or _landing: return
	
	var card := player_hand.get_card(idx)
	var top_card := discard_pile.peek()
	
	if not UnoRules.can_play_card(card, top_card, active_color): return
	if _origem == Vector2.INF and idx < player_cards_container.get_child_count():
		_origem = player_cards_container.get_child(idx).get_global_rect().get_center()
	
	if em_rede:
		_net_tocar_carta(idx)
		return
	# Vincule só depois da queda. Um gesto iniciado antes continua sendo rolagem.
	_landing = create_tween()
	_landing.tween_interval(Quality3D.duration(DEAL_TIME))
	_landing.tween_callback(_arm_hand)
	player_hand.remove_at(idx)
	discard_pile.push(card)
	_baixar_na_vista(card, 0)
	
	if card.color_type == Card.ColorType.WILD:
		waiting_color_pick = true
		pending_wild4 = (card.special_type == Card.SpecialType.WILD_DRAW_FOUR)
		_mostrar_modal_de_cor(true)
		set_status(tr("UNO_PICK_COLOR"))
		_update_ui()
		return
		
	active_color = card.color_type
	_handle_card_effects_and_advance(card, true)

func _arm_hand() -> void:
	_landing = null
	if game_over or waiting_color_pick or not is_player_turn:
		return
	btn_draw.disabled = false
	for card in player_cards_container.get_children():
		if card.playable:
			_drag.bind_source(card, card.get_index(), _strip)


func _on_color_chosen(col_type: Card.ColorType) -> void:
	if not waiting_color_pick:
		return
	waiting_color_pick = false
	_mostrar_modal_de_cor(false)
	if em_rede:
		_net_jogar({"card": _curinga, "color": col_type})
		return
	active_color = col_type
	
	var played_card := discard_pile.peek()
	_handle_card_effects_and_advance(played_card, true)

func _handle_card_effects_and_advance(card: Card, was_player: bool) -> void:
	_update_ui()
	
	if was_player and player_hand.size() == 0:
		vista.encerrar(0)
		_end_game(tr("RESULT_YOU_WIN"), true)
		return
	elif not was_player and ai_hand.size() == 0:
		vista.encerrar(1)
		_end_game(tr("NET_OPPONENT_WINS") % vista.assentos[0].title, false)
		return
		
	var effect := ""
	match card.special_type:
		Card.SpecialType.DRAW_TWO, Card.SpecialType.WILD_DRAW_FOUR:
			var hand := ai_hand if was_player else player_hand
			var before := hand.size()
			for i in range(2 if card.special_type == Card.SpecialType.DRAW_TWO else 4):
				var drawn := _draw_from_deck()
				if drawn:
					hand.add(drawn)
			effect = "%s +%d" % [vista.assentos[0].title if was_player else tr("SCORE_YOU"), hand.size() - before]
			_comprar_na_vista(1 if was_player else 0, hand.size() - before, Vista.VOO)
		Card.SpecialType.SKIP:
			effect = tr("UNO_TURN_SKIPPED")
		Card.SpecialType.REVERSE:
			effect = "⇄ " + tr("UNO_TURN_SKIPPED")

	if not effect.is_empty():
		vista.sofrer(1 if was_player else 0, card.card_type)
	is_player_turn = was_player if not effect.is_empty() else not was_player
	var turn := _de_quem_e_a_vez()
	set_status(turn if effect.is_empty() else "%s · %s" % [effect, turn])
	_update_ui()
	if not is_player_turn:
		await get_tree().create_timer(0.9).timeout
		_play_ai_turn()


func _de_quem_e_a_vez() -> String:
	return tr("NET_YOUR_TURN") if is_player_turn else tr("NET_THEIR_TURN") % vista.assentos[0].title


func _play_ai_turn() -> void:
	var top_card := discard_pile.peek()
	var playable_indices: Array = []
	for i in range(ai_hand.size()):
		var c := ai_hand.get_card(i)
		if UnoRules.can_play_card(c, top_card, active_color):
			playable_indices.append(i)
			
	if playable_indices.is_empty():
		var drawn: Card = _draw_from_deck()
		if drawn != null:
			ai_hand.add(drawn)
			_comprar_na_vista(1, 1)
			if UnoRules.can_play_card(drawn, top_card, active_color):
				ai_hand.cards.erase(drawn)
				discard_pile.push(drawn)
				_baixar_na_vista(drawn, 1)
				if drawn.color_type == Card.ColorType.WILD:
					active_color = UnoRules.pick_best_color_for_hand(ai_hand.cards)
				else:
					active_color = drawn.color_type
				_handle_card_effects_and_advance(drawn, false)
				return
		is_player_turn = true
		set_status(_de_quem_e_a_vez() if drawn == null
			else "%s +1 · %s" % [vista.assentos[0].title, _de_quem_e_a_vez()])
		_update_ui()
	else:
		var chosen_idx := UnoAI.escolher_carta(ai_hand.cards, top_card, active_color,
			player_hand.size(), ai_level)
		if chosen_idx < 0:
			chosen_idx = playable_indices[0]
		var card := ai_hand.remove_at(chosen_idx)
		discard_pile.push(card)
		_baixar_na_vista(card, 1)
		
		if card.color_type == Card.ColorType.WILD:
			active_color = UnoRules.pick_best_color_for_hand(ai_hand.cards)
		else:
			active_color = card.color_type
			
		_handle_card_effects_and_advance(card, false)

func _on_btn_draw_pressed() -> void:
	if not is_player_turn or game_over or waiting_color_pick or _landing: return
	if em_rede:
		_net_jogar({"draw": true})
		return
	var drawn: Card = _draw_from_deck()
	if drawn != null:
		player_hand.add(drawn)
		_comprar_na_vista(0, 1)
		
		# Passa a vez
		is_player_turn = false
		set_status(_de_quem_e_a_vez())
		_update_ui()
		await get_tree().create_timer(0.8).timeout
		_play_ai_turn()

func _end_game(msg: String, is_player_win: bool, extra: Dictionary = {}) -> void:
	btn_draw.hide()
	_jump.hide()
	shell.timer.stop()
	finish_game(msg, is_player_win, extra.merged({"time": shell.timer.get_time()}))
	btn_restart.hide()


## O véu escurece a mesa e segura o toque enquanto a cor não é escolhida.
func _mostrar_modal_de_cor(visivel: bool) -> void:
	color_picker_veil.visible = visivel
	color_picker_modal.visible = visivel


# ------------------------------------------------------------ partida em rede
#
# Um lance é `{"card": índice na mão}`, com `"color"` no curinga, ou
# `{"draw": true}`. As mãos têm a mesma ordem em todos os aparelhos.

func _net_comecar() -> void:
	table = SeatTable.for_game(self, net_seats())
	sync = MatchSync.new(self, table)
	sync.start()
	mesa = UnoTable.new(table.count, sync.rng)
	player_hand = mesa.hands[table.local_index()]
	ai_hand = CardHand.new()
	draw_pile = mesa.draw_pile
	discard_pile = mesa.discard_pile
	_net_sentar()
	_distribuir()
	shell.timer.reset()
	shell.timer.start()
	_net_mostrar()


## O toque na carta. O curinga pergunta a cor antes de sair da mão: até lá os
## outros veem uma pessoa pensando, e a máquina pode assumir a cadeira inteira.
func _net_tocar_carta(idx: int) -> void:
	if player_hand.get_card(idx).color_type != Card.ColorType.WILD:
		_net_jogar({"card": idx})
		return
	_curinga = idx
	waiting_color_pick = true
	_mostrar_modal_de_cor(true)
	set_status(tr("UNO_PICK_COLOR"))
	_update_ui()


## A jogada produzida aqui, da pessoa ou da máquina: sai pela rede e entra na
## mesa pelo mesmo caminho das que chegam.
func _net_jogar(lance: Dictionary) -> void:
	sync.send(mesa.turn, lance)
	_net_aplicar(mesa.turn, lance)


func _on_net_move(payload: Dictionary) -> void:
	if not em_rede:
		return
	var act := sync.accept(payload)
	if not act.is_empty():
		_net_aplicar(act["seat"], act["a"])


## Fora da vez, carta que não existe ou não serve, curinga sem cor: nada muda.
func _net_aplicar(seat: int, lance: Dictionary) -> void:
	if game_over or seat != mesa.turn:
		return
	var compra: Variant = lance.get("draw")
	var idx: Variant = lance.get("card")
	var cor: Variant = lance.get("color", Card.ColorType.NONE)
	if compra is bool and compra:
		var vieram := mesa.draw(seat)
		_comprar_na_vista(_lugar(seat), vieram)
		_net_mostrar("%s +%d" % [table.display_name(seat, self), vieram])
	elif idx is int and cor is int and mesa.can_play(seat, idx, cor):
		var saiu := mesa.play(seat, idx, cor)
		if table.is_local(seat):
			_esperar_queda()
		_baixar_na_vista(saiu["card"], _lugar(seat))
		_net_animar_efeito(saiu)
		_net_mostrar(_net_efeito(saiu))


## O lugar da cadeira na vista: 0 é o daqui, os outros na ordem em que sentam.
func _lugar(seat: int) -> int:
	return posmod(seat - table.local_index(), table.count)


func _net_animar_efeito(saiu: Dictionary) -> void:
	var tipo: String = saiu["card"].card_type
	var vitima: int = saiu["victim"]
	if vitima >= 0:
		_comprar_na_vista(_lugar(vitima), saiu["drew"], Vista.VOO)
		vista.sofrer(_lugar(vitima), tipo)
	elif tipo == "reverse":
		vista.sofrer(-1, tipo)


func _net_efeito(saiu: Dictionary) -> String:
	var carta: Card = saiu["card"]
	if saiu["drew"] > 0:
		return "%s +%d" % [table.display_name(saiu["victim"], self), saiu["drew"]]
	var texto := ""
	if saiu["victim"] >= 0:
		texto = "%s: %s" % [table.display_name(saiu["victim"], self), tr("UNO_TURN_SKIPPED")]
	if carta.special_type == Card.SpecialType.REVERSE:
		texto = ("⇄ " + texto).strip_edges()
	return texto


## Traz a mesa para a tela e, se ela acabou, fecha a partida.
func _net_mostrar(efeito := "") -> void:
	active_color = mesa.active_color as Card.ColorType
	is_player_turn = not mesa.over() and table.is_local(mesa.turn)
	var vez := tr("NET_YOUR_TURN") if is_player_turn \
		else tr("NET_THEIR_TURN") % table.display_name(mesa.turn, self)
	set_status(vez if efeito == "" else "%s · %s" % [efeito, vez])
	_update_ui()
	if mesa.over():
		vista.encerrar(_lugar(mesa.winner) if mesa.winner >= 0 else -1)
	if mesa.stuck:
		_end_game(tr("DRAW_TITLE"), false, {"mode": "online", "draw": true})
	elif mesa.winner >= 0:
		var venci := table.is_local(mesa.winner)
		_end_game(tr("RESULT_YOU_WIN") if venci
			else tr("NET_OPPONENT_WINS") % table.display_name(mesa.winner, self), venci, {"mode": "online"})
	else:
		_net_chamar_maquina()


func _esperar_queda() -> void:
	_landing = create_tween()
	_landing.tween_interval(Quality3D.duration(DEAL_TIME))
	_landing.tween_callback(_arm_hand)


## A máquina só pensa no aparelho do anfitrião; nos outros a jogada dela chega
## pela rede.
func _net_chamar_maquina() -> void:
	_pedido_da_maquina += 1
	if game_over or not table.ai_runs_here(mesa.turn):
		return
	var pedido := _pedido_da_maquina
	await get_tree().create_timer(0.9).timeout
	if pedido != _pedido_da_maquina or game_over or not is_inside_tree():
		return
	var mao := mesa.hands[mesa.turn].cards.duplicate()
	var idx := UnoAI.escolher_carta(mao, discard_pile.peek(), mesa.active_color,
		mesa.hands[mesa.after()].size(), ai_level)
	if idx < 0:
		_net_jogar({"draw": true})
		return
	mao.remove_at(idx)
	_net_jogar({"card": idx, "color": UnoRules.pick_best_color_for_hand(mao)})


func _on_net_player_left(seat: int) -> void:
	if not em_rede:
		return
	table.seat_left(seat - 1)
	if game_over:
		return
	set_status(tr("NET_AI_TOOK_OVER") % net_name(seat))
	_update_ui()
	_net_chamar_maquina()


func _on_net_peer_left() -> void:
	waiting_color_pick = false
	_mostrar_modal_de_cor(false)
	super()


# Os adversários ficam no alto, da esquerda para a direita na ordem das cadeiras
# depois da daqui: o sentido da mesa é o da leitura.

func _net_sentar() -> void:
	var quem: Array[Dictionary] = []
	for i in table.count - 1:
		var seat := (table.local_index() + 1 + i) % table.count
		_leques.append({"seat": seat})
		quem.append({"persona": 1 + seat % 4, "title": table.display_name(seat, self), "caption": ""})
	vista.sentar(quem)


func _net_pintar_adversarios() -> void:
	var cartas: Array[int] = [player_hand.size()]
	var perto: int = _leques[0]["seat"]
	for i in _leques.size():
		var seat: int = _leques[i]["seat"]
		cartas.append(mesa.hands[seat].size())
		if mesa.hands[seat].size() < mesa.hands[perto].size():
			perto = seat
		# A máquina pode ter assumido a cadeira desde a última vez.
		vista.assentos[i].title = table.display_name(seat, self)
	vista.sentido = mesa.direction
	vista.mostrar(cartas, mesa.draw_pile.size(), UnoCardArt2D.color_key(active_color),
		-1 if mesa.over() else _lugar(mesa.turn))
	set_duel_score(_count(player_hand), _count(mesa.hands[perto]), "SCORE_YOURS", _nome_curto(perto))


func _nome_curto(seat: int) -> String:
	var nome := table.display_name(seat, self)
	return nome if nome.length() <= 9 else nome.left(8) + "…"


func net_waiting_me() -> bool:
	return is_player_turn
