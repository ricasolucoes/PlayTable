class_name NimGame
extends BaseGame

## NimGame: Jogo Matemático de Nim 3D (Normal e Misère Marienbad).
##
## Uma bandeja de nogueira com uma fileira de palitos por pilha. Tocar num
## palito escolhe dele até a ponta; quem retira leva os palitos para o seu lado
## da mesa. IA adaptativa com o Teorema de Bouton.

const Rules = preload("res://games/nim/NimRules.gd")

const Tray = preload("res://games/nim/NimTray.gd")
const TableSeat = preload("res://shared/table/TableSeat.gd")
const TableStyle = preload("res://shared/table/TableStyle.gd")
const TableGlyph = preload("res://shared/table/TableGlyph.gd")

const RIVALS := [
	[TableSeat.Persona.LEO, "Léo"], [TableSeat.Persona.CLARA, "Clara"],
	[TableSeat.Persona.YUMI, "Yumi"], [TableSeat.Persona.RAUL, "Raul"],
]

# Estado do Jogo
var preset_name: String = "classic_3"
var is_misere: bool = true
var is_vs_ai: bool = true

## O nome que o BaseGame lê para dizer no cartão, quando o outro sai, em que
## modo a mesa continua.
var vs_ai: bool:
	get: return is_vs_ai

## Partida com outro aparelho. Quem abriu a sala é o jogador 1 e começa.
var em_rede: bool = false

## O número de jogador deste aparelho em rede.
var _meu_numero: int = 1

## Degrau de 1 a 10 do DifficultyManager, o mesmo dos outros jogos.
##
## Antes eram tres botoes -- Facil, Medio, Mestre -- num campo proprio que
## nascia sempre em "Mestre" e sumia ao fechar a cena, enquanto a escada do
## jogo andava em paralelo mexendo so no XP.
var ai_level: int = DifficultyManager.DEFAULT_LEVEL
var current_turn: int = 1 # 1: Jogador 1 (ou Humano), 2: Jogador 2 (ou IA)
var heaps: Array[int] = []
var selected_heap: int = -1
var selected_take_count: int = 1
var is_animating: bool = false
var move_history: Array[Dictionary] = [] # [{heap, take, player}]
var turn_count: int = 0

# Estruturas 3D
var heap_roots: Array[Node3D] = []
var piece_nodes: Array[Array] = [] # Array de Array[Node3D] para cada pilha
## A moldura que acende em volta da fileira escolhida.
var halos: CellHalo3D = null
var tray: Tray = null
var seat: TableSeat = null

## Onde os palitos já retirados descansam, um monte para cada lado.
var discard_tray: Node3D = null
var _taken: Array[int] = [0, 0]

## Faixa da tela em que a bandeja entra, e altura do salão acima dela.
var _stage := Rect2()
var _salon := 0.0

## Fileira sob o dedo enquanto ele desliza, ou -1.
var _dragging := -1

## Carimbo da partida corrente. Todo callback agendado por timer guarda o valor
## que leu e desiste se ele mudou -- e o que impede a jogada da IA de cair sobre
## o tabuleiro de outra partida.
var _geracao: int = 0

## Pecas ainda voando para a cesta. Precisa ser campo do no: o `tween_callback`
## e uma lambda, e lambda em GDScript captura variavel local POR VALOR -- cada
## copia contava 1 e o total nunca era atingido com duas pecas ou mais.
var _tweens_pendentes: int = 0

# Referências de Nós UI

@onready var btn_confirm_move: Button = $UI/Actions/BtnConfirm
@onready var btn_undo: Button = $UI/Actions/BtnUndo
@onready var btn_hint: Button = $UI/Actions/BtnHint
@onready var btn_options: Button = $UI/Actions/Options
@onready var options: PanelContainer = $UI/Options
@onready var btn_rule_toggle: Button = $UI/Options/Box/Rules/BtnRuleToggle
@onready var btn_rule_now: Button = $UI/Options/Box/Rules/BtnRuleNow
@onready var preset_buttons_container: GridContainer = $UI/Options/Box/PresetButtons
@onready var diff_buttons_container: GridContainer = $UI/Options/Box/DiffButtons
@onready var shell: GameShell = $UI/GameShell
@onready var btn_restart_actions: Button = $UI/Options/Box/BtnRestart



func _ready() -> void:
	env_3d = get_node_or_null("TabletopEnvironment3D") as TabletopEnvironment3D
	status_label = shell.status_label
	btn_restart = shell.btn_restart
	menu_scene_path = BaseGame.MENU_TABULEIRO
	shell.restart_requested.connect(_on_btn_rematch_pressed)
	
	seat = TableSeat.new()
	seat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$UI.add_child(seat)
	$UI.move_child(seat, 0)
	_setup_ui_events()
	env_3d.apply_theme(GameTheme3D.parlour_walnut())
	use_room(TableRoom.FELT_GREEN)
	discard_tray = Node3D.new()
	discard_tray.name = "Taken"
	$TabletopEnvironment3D/BoardRoot.add_child(discard_tray)
	_start_new_game()


## O adversário no salão, a bandeja na largura da tela, a placa sobre os botões.
## Deitada, o adversário e a placa viram coluna à esquerda.
func _layout_mobile_bands() -> void:
	super._layout_mobile_bands()
	if mobile_hud_metrics == null or not is_node_ready() or seat == null:
		return
	var area := mobile_hud_metrics.content_rect
	var plate := $UI/GameShell/VBoxContainer as Control
	plate.set_anchors_preset(Control.PRESET_TOP_LEFT)
	var plate_height := plate.get_combined_minimum_size().y + 14.0
	var foot := $UI/Actions as Control
	var lying := size.x > size.y * 1.15
	btn_confirm_move.custom_minimum_size.x = 190.0 if lying else 270.0
	if lying:
		var column := clampf(area.size.x * 0.42, 540.0, 620.0)
		foot.set_anchors_preset(Control.PRESET_TOP_LEFT)
		foot.position.x = area.position.x + 10.0
		foot.size.x = column - 20.0
		var tall := clampf(area.size.y - plate_height - 16.0, 160.0, 380.0)
		seat.size = Vector2(minf(maxf(tall - TableSeat.PLATE * 0.62, 190.0), column - 24.0), tall)
		seat.position = area.position + Vector2((column - seat.size.x) * 0.5, 4.0)
		plate.size.x = column - 24.0
		plate.position = Vector2(area.position.x + 12.0, area.end.y - plate_height + 4.0)
		_salon = area.size.y * 0.16
		var top := area.position.y + _salon
		_stage = Rect2(area.position.x + column, top, area.size.x - column - 12.0, foot.position.y + foot.size.y - top)
	else:
		_salon = area.size.y * ((0.27 if size.x < size.y * 0.65 else 0.22) if seat.visible else 0.18)
		var rim := area.position.y + _salon * 0.9
		var tall := rim + 30.0 - area.position.y
		seat.size = Vector2(maxf(tall - TableSeat.PLATE * 0.62, 190.0), tall)
		seat.position = Vector2(area.get_center().x - seat.size.x * 0.5, area.position.y)
		plate.position.y = area.end.y - plate_height + 7.0
		var top := rim + (34.0 if seat.visible else 14.0)
		_stage = Rect2(area.position.x + 8.0, top, area.size.x - 16.0, plate.position.y - 14.0 - top)
	preset_buttons_container.columns = 4 if lying else 2
	diff_buttons_container.columns = 5 if lying else 3
	for btn: Button in preset_buttons_container.get_children():
		btn.custom_minimum_size.x = 236.0 if lying else 300.0
	options.reset_size()
	options.position = Vector2(area.get_center().x - options.size.x * 0.5,
		foot.position.y - options.size.y - 12.0)


func measure_hud_bands() -> Vector2:
	_recompute_mobile_hud_metrics()
	if not _stage.has_area():
		return super.measure_hud_bands()
	return Vector2(_stage.position.y, get_viewport_rect().size.y - _stage.end.y)


func _apply_fit() -> void:
	super._apply_fit()
	if env_3d == null or not _stage.has_area():
		return
	# Desloca a lente, não a câmera: ao lado do adversário a bandeja segue de frente.
	var view := get_viewport_rect().size
	var camera := env_3d.camera
	if absf(_stage.get_center().x - view.x * 0.5) < 2.0:
		camera.projection = Camera3D.PROJECTION_PERSPECTIVE
		return
	var lens := 2.0 * camera.near * tan(deg_to_rad(camera.fov) * 0.5)
	camera.set_frustum(lens, Vector2((view.x * 0.5 - _stage.get_center().x) / view.y * lens, 0.0),
		camera.near, camera.far)


## O tampo desce até o fim da tela, por baixo dos botões.
func _has_bottom_controls() -> bool:
	return false


func _arrange_room() -> void:
	super._arrange_room()
	if room != null and _salon > 0.0:
		room.room_share = _salon / maxf(
			get_viewport_rect().size.y - mobile_hud_metrics.content_rect.position.y, 1.0)


func _update_seat() -> void:
	seat.visible = em_rede or is_vs_ai
	var rival: Array = RIVALS[clampi(floori((ai_level - 1) / 2.5), 0, RIVALS.size() - 1)]
	seat.persona = rival[0]
	seat.title = _rival_name()
	seat.caption = "" if em_rede else tr(DifficultyManager.tier_name(ai_level))
	seat.winner = false
	seat.play(TableSeat.Kind.REST)


func _rival_name() -> String:
	if em_rede:
		return net_opponent_name()
	return RIVALS[clampi(floori((ai_level - 1) / 2.5), 0, RIVALS.size() - 1)][1]


# ---------------------------------------------------------------------------
# Configuração e Ciclo de Partida
# ---------------------------------------------------------------------------

func _setup_ui_events() -> void:
	btn_options.toggled.connect(_set_options_visible)
	for button: Button in [btn_undo, btn_hint, btn_options, btn_rule_toggle, btn_restart_actions]:
		TableStyle.style_button(button)
	TableStyle.style_button(btn_confirm_move, true)
	TableStyle.style_button(btn_rule_now, true)
	for button: Button in [btn_rule_now, btn_rule_toggle]:
		button.add_theme_font_size_override("font_size", 26)
	TableGlyph.apply(btn_undo, TableGlyph.Kind.UNDO, tr("BTN_UNDO"))
	TableGlyph.apply(btn_hint, TableGlyph.Kind.HINT, tr("BTN_HINT_ICON"))
	options.add_theme_stylebox_override("panel", _options_plate())
	if top_bar != null:
		top_bar.mode_pressed.connect(_on_top_bar_mode_pressed)
	btn_confirm_move.pressed.connect(_on_btn_confirm_move_pressed)
	btn_undo.pressed.connect(_on_btn_undo_pressed)
	btn_hint.pressed.connect(_on_btn_hint_pressed)
	btn_rule_toggle.pressed.connect(_on_btn_rule_toggle_pressed)

	# O botao de reiniciar da barra de acoes nao tinha ligacao nenhuma, nem aqui
	# nem no .tscn: era um alvo de 88 px que nao fazia nada.
	btn_restart_actions.pressed.connect(_on_btn_rematch_pressed)

	# Presets
	var preset_keys := ["simple_3", "classic_3", "pyramid_4", "wide_5"]
	var preset_names := ["NIM_PRESET_SIMPLE", "NIM_PRESET_CLASSIC", "NIM_PRESET_PYRAMID", "NIM_PRESET_WIDE"]
	for i in range(preset_keys.size()):
		var p_key: String = preset_keys[i]
		var btn := Button.new()
		btn.text = tr(preset_names[i])
		# A chave fica no nó: o realce comparava as três primeiras letras do texto
		# com as do id ("cla" contra "Clássico"), e já errava dois dos quatro
		# presets em português. Com o nome traduzido erraria em todo idioma.
		btn.set_meta("preset", p_key)
		btn.custom_minimum_size = Vector2(300, UIKit.TOQUE_MIN)
		btn.pressed.connect(func(): _on_preset_selected(p_key))
		preset_buttons_container.add_child(btn)
		
	# Dificuldades: uma parada por faixa da escada do DifficultyManager.
	for degrau in DEGRAUS_DO_BOTAO:
		var d: int = degrau
		var btn := Button.new()
		btn.text = tr(DifficultyManager.tier_name(d))
		btn.custom_minimum_size = Vector2(196, UIKit.TOQUE_MIN)
		btn.pressed.connect(func(): _on_difficulty_selected(d))
		diff_buttons_container.add_child(btn)


func _options_plate() -> StyleBoxFlat:
	var plate := TableStyle.plate(TableStyle.DARK)
	plate.set_content_margin_all(14.0)
	return plate


func _set_options_visible(open: bool) -> void:
	options.visible = open
	diff_buttons_container.visible = is_vs_ai
	_layout_mobile_bands()


func _start_new_game() -> void:
	btn_options.button_pressed = false
	game_over = false
	current_turn = Rules.PLAYER_HUMAN
	ai_level = DifficultyManager.get_level(game_id)
	em_rede = net_active()
	_meu_numero = net_seat() if em_rede else 1
	if em_rede:
		# Nesta mesa quem abre e joga perfeito sempre vence: alternam.
		if NetworkManager.round_number % 2 == 0:
			current_turn = 3 - current_turn
		# Pilhas e regra fixas: os dois aparelhos abrem a mesma mesa sem combinar.
		preset_name = "classic_3"
		is_misere = true
	for button: Button in [btn_undo, btn_hint, btn_rule_toggle, btn_options]:
		button.visible = not em_rede
	if top_bar != null:
		if em_rede:
			top_bar.esconder_modo()
		else:
			top_bar.oferecer_modo(is_vs_ai)
	shell.set_level(tr("NIM_RULE_SHORT_MISERE" if is_misere else "NIM_RULE_SHORT_NORMAL"))
	btn_rule_now.text = tr("NIM_RULE_SHORT_MISERE" if is_misere else "NIM_RULE_SHORT_NORMAL")
	btn_rule_toggle.text = tr("NIM_RULE_SHORT_NORMAL" if is_misere else "NIM_RULE_SHORT_MISERE")
	btn_rule_now.get_parent().move_child(btn_rule_now, 0 if is_misere else 1)
	btn_options.text = tr("NIM_MODE_MISERE" if is_misere else "NIM_MODE_NORMAL")
	_update_seat()
	heaps = Rules.create_heaps(preset_name)
	move_history.clear()
	turn_count = 0
	is_animating = false
	selected_heap = -1
	selected_take_count = 1

	# Toda partida nova invalida os callbacks com timer da anterior: a IA agenda
	# a jogada dela para 0,45 s adiante, e nesse intervalo o jogador pode trocar
	# o preset. Sem esta marca, o callback antigo indexava `heap_roots` com o
	# indice de um tabuleiro que ja nao existe.
	_geracao += 1

	_tweens_pendentes = 0
	shell.timer.reset()
	shell.timer.start()

	if btn_restart:
		btn_restart.hide()
	
	_build_3d_heaps_and_tokens()
	_update_confirm()
	_update_hud_stats()
	_highlight_active_settings_buttons()
	_show_turn()

	var bus := _get_event_bus()
	if bus:
		bus.emit_game_started("nim")
		if bus.has_signal("match_started"):
			bus.match_started.emit("nim", "%s_%s" % [preset_name, "misere" if is_misere else "normal"])


# ---------------------------------------------------------------------------
# Construção 3D dos Tokens e Canaletas
# ---------------------------------------------------------------------------

func _build_3d_heaps_and_tokens() -> void:
	for stick in discard_tray.get_children():
		stick.queue_free()
	if tray != null:
		tray.name = "HeapsParent_morto"
		tray.queue_free()
	tray = Tray.new()
	tray.name = "HeapsParent"
	tray.build(Rules.create_heaps(preset_name))
	$TabletopEnvironment3D/BoardRoot.add_child(tray)
	heap_roots = tray.rows
	piece_nodes.clear()
	for h in heaps.size():
		var pieces: Array[Node3D] = []
		for i in heaps[h]:
			var stick := Tray.make_stick(tray.stick_length)
			stick.name = "Piece_%d_%d" % [h, i]
			heap_roots[h].add_child(stick)
			stick.position = tray.slot(i)
			pieces.append(stick)
		piece_nodes.append(pieces)

	# Depois de desfazer, os palitos das jogadas que ficaram continuam nos montes.
	_taken.assign([0, 0])
	for move in move_history:
		for i in int(move["take"]):
			var stick := Tray.make_stick(tray.stick_length)
			discard_tray.add_child(stick)
			stick.transform = _next_rest(move["player"])

	halos = CellHalo3D.new()
	tray.add_child(halos)
	halos.setup_frames(heaps.size(), tray.row_size)
	halos.set_targets(heap_roots.map(func(row: Node3D) -> Vector3: return row.position))
	fit_table(tray.footprint(), Vector3.ZERO, 80.0)


## O próximo lugar no monte de quem retirou: o meu deste lado, o do outro lá.
func _next_rest(player: int) -> Transform3D:
	var mine := player == (_meu_numero if em_rede else 1)
	var side := 0 if mine else 1
	_taken[side] += 1
	return tray.rest(_taken[side] - 1, mine)


# ---------------------------------------------------------------------------
# Interface do Usuário e Seleção de Jogadas
# ---------------------------------------------------------------------------

func _update_confirm() -> void:
	btn_confirm_move.disabled = selected_heap < 0 or is_animating or not _vez_daqui()
	if selected_heap >= 0:
		btn_confirm_move.text = "%s · %c" % [tr("NIM_CONFIRM_COUNT") % selected_take_count, 65 + selected_heap]
	else:
		btn_confirm_move.text = tr("BTN_CONFIRM")


## Toque num palito leva dele até a ponta; tocar de novo no primeiro escolhido
## o devolve. O dedo pode deslizar pela fileira para ajustar a conta.
func _unhandled_input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	var moving := event is InputEventMouseMotion or event is InputEventScreenDrag
	if not moving and not event is InputEventScreenTouch \
			and not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if moving and _dragging < 0:
		return
	if not moving and not event.pressed:
		_dragging = -1
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null or tray == null or is_animating or game_over or not _vez_daqui():
		_dragging = -1
		return
	var hit: Variant = Plane(Vector3.UP, Tray.STICK_RADIUS).intersects_ray(
		camera.project_ray_origin(event.position), camera.project_ray_normal(event.position))
	if hit == null:
		return
	if moving:
		_pick(_dragging, tray.nearest(heap_roots[_dragging].to_local(hit).x, heaps[_dragging]), false)
		return
	btn_options.button_pressed = false
	for i in heap_roots.size():
		var point := heap_roots[i].to_local(hit)
		if tray.row_has(point) and heaps[i] > 0:
			_dragging = i
			_pick(i, tray.nearest(point.x, heaps[i]), true)
			get_viewport().set_input_as_handled()
			return
	_cancel_selection()


func _pick(heap_idx: int, stick: int, tapped: bool) -> void:
	var count := heaps[heap_idx] - stick
	if selected_heap == heap_idx and selected_take_count == count:
		if not tapped:
			return
		count -= 1
		_dragging = -1
		if count == 0:
			_cancel_selection()
			return
	if selected_heap != heap_idx:
		selected_take_count = count
		_on_heap_selected(heap_idx)
	else:
		_set_take_count(count)


func _cancel_selection() -> void:
	if selected_heap < 0 or is_animating or not _vez_daqui():
		return
	_lower_pieces_in_heap(selected_heap)
	selected_heap = -1
	selected_take_count = 1
	_update_heap_halos()
	_update_confirm()
	_show_turn()


## Quem joga agora está com este aparelho na mão?
func _vez_daqui() -> bool:
	if em_rede:
		return current_turn == _meu_numero
	return not (is_vs_ai and current_turn == Rules.PLAYER_AI)


func _show_turn() -> void:
	var who := tr("SEAT_PLAYER_N") % current_turn
	if em_rede:
		who = tr("NET_YOUR_TURN") if _vez_daqui() else tr("NET_THEIR_TURN") % net_opponent_name()
	elif is_vs_ai:
		who = tr("NIM_YOUR_TURN") if _vez_daqui() else tr("NET_THEIR_TURN") % _rival_name()
	set_status(who)
	seat.active = not _vez_daqui()
	_update_confirm()


func _on_heap_selected(heap_idx: int) -> void:
	if is_animating or game_over or not _vez_daqui():
		return
	if heap_idx < 0 or heap_idx >= heaps.size() or heaps[heap_idx] <= 0:
		return
		
	play_click()
	
	# Se já estava selecionado, desce as peças antes de trocar
	if selected_heap != -1 and selected_heap != heap_idx:
		_lower_pieces_in_heap(selected_heap)
		
	btn_options.button_pressed = false
	selected_heap = heap_idx
	var max_available: int = heaps[heap_idx]
	selected_take_count = clampi(selected_take_count, 1, max_available)
	
	_lift_selected_pieces()
	_update_heap_halos()
	_show_turn()


func _set_take_count(count: int) -> void:
	if selected_heap == -1 or is_animating or game_over:
		return
	var max_available: int = heaps[selected_heap]
	selected_take_count = clampi(count, 1, max_available)
	play_click()
	_update_confirm()
	_lift_selected_pieces()


func _lift_selected_pieces() -> void:
	if selected_heap < 0 or selected_heap >= piece_nodes.size():
		return
	var pieces: Array = piece_nodes[selected_heap]
	for i in pieces.size():
		_raise(pieces[i], tray.slot(i), i >= pieces.size() - selected_take_count)


func _lower_pieces_in_heap(heap_idx: int) -> void:
	if heap_idx < 0 or heap_idx >= piece_nodes.size():
		return
	var pieces: Array = piece_nodes[heap_idx]
	for i in pieces.size():
		_raise(pieces[i], tray.slot(i), false)


func _raise(stick: Node3D, home: Vector3, up: bool) -> void:
	var target := home + (Tray.LIFT if up else Vector3.ZERO)
	_still(stick)
	Tray.mark(stick, up)
	if AppSettings.reduced_motion() or Quality3D.reduced_motion():
		stick.position = target
		return
	var tw := stick.create_tween()
	tw.tween_property(stick, "position", target, 0.18)\
		.set_trans(Tween.TRANS_BACK if up else Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	stick.set_meta("tween", tw)


## Para o movimento em curso: dois tweens na mesma peça disputariam a posição.
func _still(stick: Node3D) -> void:
	if stick.has_meta("tween"):
		(stick.get_meta("tween") as Tween).kill()


func _update_heap_halos() -> void:
	if halos == null:
		return
	if selected_heap >= 0:
		halos.light_only([selected_heap], Tokens3D.COLOR_SELECTED)
	else:
		halos.clear()



# ---------------------------------------------------------------------------
# Execução de Movimento e Animações em Arco
# ---------------------------------------------------------------------------

func _on_btn_confirm_move_pressed() -> void:
	if is_animating or game_over or selected_heap == -1 or not _vez_daqui():
		return

	if not Rules.is_valid_move(heaps, selected_heap, selected_take_count):
		_play_error_buzz()
		return
		
	play_click()
	if em_rede:
		net_send({"heap": selected_heap, "take": selected_take_count})
	_execute_move_animated(selected_heap, selected_take_count, current_turn)


func _on_net_move(payload: Dictionary) -> void:
	if not em_rede or game_over or is_animating or _vez_daqui():
		return
	var heap: Variant = payload.get("heap")
	var take: Variant = payload.get("take")
	if heap is int and take is int and Rules.is_valid_move(heaps, heap, take):
		_execute_move_animated(heap, take, current_turn)


func net_busy() -> bool:
	return is_animating


func _execute_move_animated(heap_idx: int, take_count: int, player: int) -> void:
	# A jogada da IA chega por timer: entre o agendamento e aqui o jogador pode
	# ter trocado o preset, e a pilha de indice `heap_idx` pode nao existir mais.
	if heap_idx < 0 or heap_idx >= piece_nodes.size():
		return

	is_animating = true
	var pieces_array: Array = piece_nodes[heap_idx]

	# Salva no histórico
	move_history.append({"heap": heap_idx, "take": take_count, "player": player})
	Rules.apply_move_inplace(heaps, heap_idx, take_count)
	turn_count += 1
	
	# Seleciona as peças do topo para remoção
	var moving_pieces: Array[Node3D] = []
	for i in range(take_count):
		if not pieces_array.is_empty():
			moving_pieces.append(pieces_array.pop_back())
			
	selected_heap = -1
	_update_heap_halos()
	_update_hud_stats()
	_update_confirm()
	if player != (_meu_numero if em_rede else 1):
		seat.play(TableSeat.Kind.BET)
	
	# Cada palito vai em arco para o monte de quem jogou
	var total_tweens: int = moving_pieces.size()
	_tweens_pendentes = total_tweens
	var geracao := _geracao

	# Pilha vazia nao gera tween nenhum, e sem este atalho `is_animating` ficaria
	# ligado para sempre pelo mesmo caminho da contagem que nunca fecha.
	if total_tweens == 0:
		_on_move_animation_finished(player)
		return

	_play_place_sound()

	var reduced := (AppSettings.reduced_motion() or Quality3D.reduced_motion())
	for idx in range(total_tweens):
		var piece: Node3D = moving_pieces[idx]
		_still(piece)
		Tray.mark(piece, false)
		piece.reparent(discard_tray)
		var rest := _next_rest(player)
		if reduced:
			piece.transform = rest
			continue
		var top := (piece.position + rest.origin) * 0.5 + Vector3(0.0, 1.5, 0.0)
		var tw := piece.create_tween()
		tw.tween_interval(float(idx) * 0.09)
		tw.tween_property(piece, "position", top, 0.22)\
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(piece, "quaternion", rest.basis.get_rotation_quaternion(), 0.42)
		tw.tween_property(piece, "position", rest.origin, 0.22)\
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

		tw.tween_callback(func():
			if geracao != _geracao:
				return
			_tweens_pendentes -= 1
			_play_place_sound()
			if _tweens_pendentes <= 0:
				_on_move_animation_finished(player)
		)


	if reduced:
		_tweens_pendentes = 0
		_on_move_animation_finished(player)


func _on_move_animation_finished(last_player: int) -> void:
	is_animating = false
	if game_over:
		return  # a partida em rede caiu com as peças ainda no ar

	# Verifica fim de jogo
	if Rules.is_game_over(heaps):
		_handle_game_over(last_player)
		return
		
	# Passa o turno
	current_turn = 3 - current_turn
	_update_hud_stats()
	
	if not em_rede and not _vez_daqui():
		_show_turn()
		seat.play(TableSeat.Kind.PEEK)
		_trigger_ai_turn()
	else:
		_show_turn()


func _trigger_ai_turn() -> void:
	# Pequeno timer antes de agir para sensação orgânica de tomada de decisão
	var geracao := _geracao
	var timer := get_tree().create_timer(0.65)
	timer.timeout.connect(func():
		if geracao != _geracao or game_over or not is_vs_ai or current_turn != Rules.PLAYER_AI:
			return
		_execute_ai_decision()
	)


func _execute_ai_decision() -> void:
	var ai_move := Rules.get_move(heaps, is_misere, ai_level)
	var h_idx: int = ai_move["heap"]
	var take: int = ai_move["take"]
	
	if h_idx == -1 or take <= 0 or not Rules.is_valid_move(heaps, h_idx, take):
		# Fallback de segurança
		var all := Rules.get_all_valid_moves(heaps)
		if not all.is_empty():
			h_idx = all[0]["heap"]
			take = all[0]["take"]
		else:
			return
			
	# Realça a pilha que a IA escolheu. O clamp e o que impede `_lift_selected_pieces`
	# de marcar a pilha inteira quando a busca devolve mais do que ha nela.
	selected_heap = h_idx
	selected_take_count = clampi(take, 1, maxi(1, heaps[h_idx] if h_idx < heaps.size() else 1))
	_update_heap_halos()
	_lift_selected_pieces()
	
	set_status(tr("NIM_AI_TOOK") % [take, 65 + h_idx])
	
	# Anima a retirada após breve destaque. A geracao e conferida porque nestes
	# 0,45 s o jogador pode trocar o preset e refazer as pilhas.
	var geracao := _geracao
	var timer := get_tree().create_timer(0.45)
	timer.timeout.connect(func():
		if geracao != _geracao or game_over:
			return
		_execute_move_animated(h_idx, take, Rules.PLAYER_AI)
	)


# ---------------------------------------------------------------------------
# Vitória, Derrota e Gamificação
# ---------------------------------------------------------------------------

func _handle_game_over(last_player: int) -> void:
	game_over = true
	shell.timer.stop()
	_update_confirm()
	
	var winner: int = Rules.get_winner(last_player, is_misere)
	var human_won: bool = (winner == _meu_numero)
	var elapsed = shell.timer.get_time()
	seat.active = false
	seat.winner = not human_won
	seat.react(-1 if human_won else 1, 0.15)

	var fatos: Array[String] = []
	if human_won:
		if is_misere and ai_level >= DifficultyManager.MAX_LEVEL - 1:
			fatos.append("nim_misere")
		if preset_name == "pyramid_4":
			fatos.append("nim_pyramid")

	var result: Dictionary = {
		"turns": turn_count,
		"misere": is_misere,
		"preset": preset_name,
		"time": elapsed,
		"flags": fatos,
		"mode": "solo" if is_vs_ai else "pass_play"
	}

	var audio := _get_audio_mgr()
	if audio:
		if human_won:
			audio.play_win()
		else:
			audio.play_draw()

	if em_rede:
		var frase := tr("RESULT_YOU_WIN") if human_won else tr("NET_OPPONENT_WINS") % net_opponent_name()
		finish_game("%s\n%s" % [frase, tr("NIM_RULE_SHORT_MISERE")], human_won, {"mode": "online"})
	elif is_vs_ai:
		if human_won:
			finish_game(tr("NIM_WIN"), true, result)
		else:
			finish_game(tr("NIM_LOSE"), false, result)
	else:
		var reason := tr("NIM_LAST_LOSES" if is_misere else "NIM_LAST_WINS") % last_player
		finish_game("%s\n%s" % [tr("NIM_LOCAL_WIN") % winner, reason], true, result)


# ---------------------------------------------------------------------------
# Ações do Jogador e Botões Utilitários
# ---------------------------------------------------------------------------

func _on_btn_undo_pressed() -> void:
	if em_rede or is_animating or game_over or move_history.is_empty() or not _vez_daqui():
		return

	play_click()
	
	# No modo Vs IA, desfaz 2 jogadas (da IA e do jogador) para voltar à vez do jogador
	var undo_steps: int = 2 if (is_vs_ai and move_history.size() >= 2) else 1
	for _s in range(undo_steps):
		if move_history.is_empty(): break
		var last_move: Dictionary = move_history.pop_back()
		var h_idx: int = last_move["heap"]
		var count: int = last_move["take"]
		Rules.undo_move_inplace(heaps, h_idx, count)
		turn_count = maxi(0, turn_count - 1)
		current_turn = last_move["player"]
	selected_heap = -1
	
	# Reconstrói a mesa 3D instantaneamente
	_build_3d_heaps_and_tokens()
	_update_hud_stats()
	_show_turn()


func _on_btn_hint_pressed() -> void:
	if em_rede or is_animating or game_over or not _vez_daqui():
		return
	play_click()
	
	var best_move := Rules.get_best_ai_move(heaps, is_misere, "hard")
	if best_move["heap"] != -1:
		var h: int = best_move["heap"]
		var t: int = best_move["take"]
		_on_heap_selected(h)
		_set_take_count(t)
		set_status(tr("NIM_HINT") % [t, 65 + h])
	else:
		var nim_s := Rules.calculate_nim_sum(heaps)
		set_status(tr("NIM_HINT_BALANCED") % nim_s)


func _on_top_bar_mode_pressed(novo_vs_ai: bool) -> void:
	play_click()
	is_vs_ai = novo_vs_ai
	restart_game()


func _on_btn_rule_toggle_pressed() -> void:
	is_misere = not is_misere
	restart_game()


func _on_preset_selected(p_key: String) -> void:
	preset_name = p_key
	restart_game()


## Degraus em que os botoes param. Um por faixa de
## `DifficultyManager.tier_name()`.
const DEGRAUS_DO_BOTAO := [2, 4, 6, 8, 10]


## O botao empurra a escada. Quem grava e o DifficultyManager, entao a escolha
## sobrevive a fechar a cena -- coisa que o campo `ai_difficulty` nunca fez.
func _on_difficulty_selected(degrau: int) -> void:
	btn_options.button_pressed = false
	play_click()
	DifficultyManager.set_level(game_id, degrau)
	ai_level = DifficultyManager.get_level(game_id)
	_highlight_active_settings_buttons()
	_update_seat()
	set_status(tr("DIFF_SET") % DifficultyManager.label_for(game_id))


func _on_btn_rematch_pressed() -> void:
	restart_game()


# ---------------------------------------------------------------------------
# Auxiliares Visuais e de Texto
# ---------------------------------------------------------------------------

func _update_hud_stats() -> void:
	var restam := 0
	for pilha in heaps:
		restam += pilha
	if tray != null:
		tray.show_counts(heaps)
	set_counter(restam, "SCORE_PIECES")


func _highlight_active_settings_buttons() -> void:
	for btn: Button in preset_buttons_container.get_children():
		var is_active: bool = str(btn.get_meta("preset", "")) == preset_name
		TableStyle.style_button(btn, is_active)
		btn.add_theme_font_size_override("font_size", 26)
		
	for btn: Button in diff_buttons_container.get_children():
		var is_active: bool = (btn.text == tr(DifficultyManager.tier_name(ai_level)))
		TableStyle.style_button(btn, is_active)
		btn.add_theme_font_size_override("font_size", 26)





func _play_place_sound() -> void:
	var audio := _get_audio_mgr()
	if audio:
		audio.play_piece_place()


func _play_error_buzz() -> void:
	var audio := _get_audio_mgr()
	if audio:
		audio.play_draw()


func _get_event_bus() -> Node:
	return get_node_or_null("/root/GameEventBus")


func _get_audio_mgr() -> Node:
	return get_node_or_null("/root/AudioManager")


func net_waiting_me() -> bool:
	return _vez_daqui()
