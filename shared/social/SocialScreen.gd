extends BaseGame

## Base dos jogos cujo motor é o `SocialMatch`: truco, buraco, dados e roda.
## Pontuam na partida, sem apostar moeda. Barra, regras, Voltar, progresso e
## salão vêm do `BaseGame`; aqui ficam o corpo rolável e a conversa com o motor.
const SOCIAL_UI := preload("res://core/telas/CasinoUI.gd")

## Só valem no ponto da partida em que foram tocadas: duas pessoas avançando
## juntas avançam uma vez.
const STEP_BOUND := ["next", "bot", "confirm", "accept", "fold", "raise"]
## Em rede, o tempo para todos lerem o que saiu antes de alguém avançar.
const READ_MS := 1200

var state: Dictionary
## A vista anterior, para a tela comparar o que mudou.
var previous: Dictionary = {}
var _actions_done := 0
var _waiting_echo := false
var _changed_at := 0
var body: VBoxContainer
var _native: RefCounted
var _safe: MarginContainer


func _ready() -> void:
	menu_scene_path = GameCatalog.menu_of(game_id)
	uses_result_panel = false
	use_room()
	_safe = MarginContainer.new()
	_safe.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_safe)
	move_child(_safe, top_bar.get_index())
	_safe.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	resized.connect(_insets)
	top_bar.layout_changed.connect(func(_metrics: MobileHudMetrics) -> void: _insets())
	_insets()
	top_bar.set_help_available(true)
	var scroll := UIKit.rolagem()
	scroll.follow_focus = true
	_safe.add_child(scroll)
	body = UIKit.vbox(14)
	body.size_flags_horizontal = SIZE_EXPAND_FILL
	body.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.add_child(body)
	if ClassDB.class_exists("SocialMatch"):
		_native = ClassDB.instantiate("SocialMatch")
		restart()
	if state.is_empty():
		body.add_child(label(tr("CASINO_UNAVAILABLE")))
		return
	_start()


func _insets() -> void:
	var inset := JogosSafeArea.insets(get_viewport())
	var side := maxi(24, int((size.x - 1100) * 0.5))
	_safe.add_theme_constant_override("margin_left", side + ceili(inset.x))
	_safe.add_theme_constant_override("margin_right", side + ceili(inset.z))
	_safe.add_theme_constant_override("margin_top", 14 + ceili(top_bar.BANDA))
	_safe.add_theme_constant_override("margin_bottom", 18 + ceili(inset.w))


func _start() -> void:
	pass


func rules() -> String:
	return state.get("rules", "")


## Partida nova. Em rede quem abre a rodada é o anfitrião, e ela volta por
## `_start_new_game()` em todos os aparelhos.
func restart() -> void:
	if net_active() and not state.is_empty():
		restart_game()
		return
	_open_table()
	_begin_round()
	begin_match("online" if net_active() else "ai")


func _start_new_game() -> void:
	_open_table()
	if not state.is_empty():
		_redraw("restart", true)


func _open_table() -> void:
	game_over = false
	_actions_done = 0
	_waiting_echo = false
	if not net_active():
		_adopt(_native.start(game_id))
		return
	var people := PackedStringArray()
	for seat in net_seats():
		people.append(net_name(seat + 1))
	var raw: String = _native.start_table(game_id, NetworkManager.round_seed, net_seat(), people)
	for seat in range(1, net_seats() + 1):
		if not NetworkManager.has_human(seat):
			_native.vacate(seat)
			raw = _native.view()
	_adopt(raw)


func _adopt(raw: String) -> void:
	previous = state
	state = WalletService._decode(raw) if not raw.is_empty() else {}
	_changed_at = Time.get_ticks_msec()


## Aplica um toque. Em rede devolve `false` para o que muda a partida: a ação
## sai daqui e só vale quando volta, na mesma ordem para todos, por
## `_on_net_move()`. Marcar carta e ordenar a mão são só desta tela.
func play(action: String) -> bool:
	var raw: String
	if net_active():
		if _waiting_echo or (action == "next" and Time.get_ticks_msec() - _changed_at < READ_MS):
			return false
		var command: String = _native.prepare(action)
		if command != ".":
			_waiting_echo = command != ""
			if _waiting_echo:
				NetworkManager.send_ordered({"a": command, "s": _actions_done})
			return false
		raw = _native.view()
	else:
		raw = _native.play(action)
	if raw.is_empty():
		return false
	_adopt(raw)
	_report_outcome()
	return true


## O motor informa em `won` se você venceu; enquanto a partida corre é nulo.
func _report_outcome() -> void:
	var won: Variant = state.get("won")
	game_over = won is bool
	if game_over:
		report_match_result(won, {"mode": "online" if net_active() else "ai", "draw": state.get("draw", false)})


# ---------------------------------------------------------------------- rede

func _on_net_move(payload: Dictionary) -> void:
	var sender: int = NetworkManager.move_sender
	var mine := sender == net_seat()
	if mine:
		_waiting_echo = false
	var command := str(payload.get("a", ""))
	if command in STEP_BOUND and payload.get("s") != _actions_done:
		return
	if not _native.act(sender, command):
		return
	_actions_done += 1
	_adopt(_native.view())
	_report_outcome()
	_redraw(command, mine)


## `next` não conta: qualquer pessoa da mesa pode tocar.
func net_waiting_me() -> bool:
	if _waiting_echo:
		return false
	match game_id:
		"purrinha":
			return not state.revealed and (state.own == null or state.turn == 0)
		"batalha_dados":
			return state.picks == null and state.pick == null
		"stop":
			return state.stage == "review" and state.judge
		"dados_blefe":
			return not state.over and state.result == null and state.turn == state.me
	return state.get("buttons", []).any(func(entry: Dictionary) -> bool:
			return entry.action not in ["sort", "clear", "hint", "next"]) \
		or state.get("hand", []).any(func(card: Dictionary) -> bool:
			return card.has("action") and not str(card.action).begins_with("card:"))


func _on_net_player_left(seat: int) -> void:
	_native.vacate(seat)
	_actions_done += 1
	_adopt(_native.view())
	_report_outcome()
	_redraw("left", false)


## A sala acabou no meio. O cartão comum explica e oferece jogar sem rede.
func _on_net_peer_left() -> void:
	uses_result_panel = true
	super._on_net_peer_left()
	uses_result_panel = false


## A partida andou sem um toque daqui: uma jogada em rede ou uma rodada nova.
## Cada tela se redesenha; `mine` diz se a ação partiu deste aparelho.
func _redraw(_action: String, _mine: bool) -> void:
	pass


## Os nomes em volta da mesa, com você no índice 0.
func people() -> Array:
	var list: Array = state.names.duplicate()
	list[0] = local_text("Você", "You", "Tú")
	return list


func local_text(pt: String, en: String, es: String) -> String:
	match TranslationServer.get_locale().left(2):
		"en": return en
		"es": return es
	return pt


func label(text: String, font_size: int = 32) -> Label:
	var l := UIKit.paragrafo(text, font_size, UIKit.TEXTO)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = MOUSE_FILTER_IGNORE
	return l


func button(text: String, action: Callable, main: bool = false) -> Button:
	var b := UIKit.botao(text, 30 if main else 27)
	TableStyle.style_button(b, main)
	b.accessibility_name = text
	b.custom_minimum_size.y = 94 if main else UIKit.TOQUE_MIN
	if action.is_valid():
		(b as JogosTapButton).tap_group = self
		SOCIAL_UI.connect_action(b, action)
	return b


## O texto das regras vem do motor ou da própria tela, no idioma de agora.
func show_rules() -> void:
	show_text(GameCatalog.bar_title(game_id), rules())


## Abre o painel comum com outro texto, como o histórico de jogadas.
func show_text(title: String, text: String) -> void:
	play_click()
	rules_panel.build_text(title, text)
	rules_panel.open()
