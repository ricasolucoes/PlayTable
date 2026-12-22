extends "res://shared/social/SocialScreen.gd"

const TrackingCard := preload("res://games/onde_esta_as/TrackingCard.gd")
const DEALER := preload("res://shared/assets/poker/crupie.png")
const ROUNDS := 5

var _plates: Array[Label] = []
var _plate_boxes: Array[PanelContainer] = []
## Acerto ou erro de cada rodada já jogada, na ordem.
var _history: Array[bool] = []
var _track: Control
var _dealer: Control
var _pose := 0
var _facing := 1.0
var _prompt_box: PanelContainer
var _prompt: Label
var _stage: Control
## Onde as cartas cabem, já sem placas, prompt e botão.
var _field := Rect2()
var _cards: Array[TrackingCard] = []
var _advance: Button
var _swap_step := 0
var _choosing := false
var _motion: Tween


func rules() -> String:
	return local_text(
		"Memorize o ás de espadas. As cartas viram e trocam de lugar. Quando pararem, toque na que contém o ás. São cinco rodadas progressivas, um ponto por acerto. Com movimento reduzido, acompanhe as trocas numeradas no seu ritmo.",
		"Follow the ace of spades as the cards turn over and swap places. Tap the ace once they stop. Five rounds get progressively faster. Each hit scores one point. Reduced motion lets you follow numbered swaps at your own pace.",
		"Memoriza el as de picas. Las cartas se voltean y cambian de sitio. Cuando se detengan, toca el as. Son cinco rondas cada vez más rápidas y un punto por acierto. Con movimiento reducido puedes seguir los cambios a tu ritmo."
	)


func _start() -> void:
	_stage = Control.new()
	_stage.size_flags_vertical = SIZE_EXPAND_FILL
	_stage.custom_minimum_size.y = 420
	_stage.mouse_filter = MOUSE_FILTER_PASS
	_stage.draw.connect(_draw_mats)
	body.add_child(_stage)
	# A carta que passa pela frente desce além da área e não pode ser cortada.
	(body.get_parent() as ScrollContainer).clip_contents = false
	_dealer = Control.new()
	_dealer.mouse_filter = MOUSE_FILTER_IGNORE
	_dealer.draw.connect(_draw_dealer)
	_stage.add_child(_dealer)
	for i in 3:
		var box := _plate()
		_plate_boxes.append(box)
		_plates.append(box.get_child(0) as Label)
	_prompt_box = _plate()
	_prompt = _prompt_box.get_child(0)
	_prompt.add_theme_font_size_override("font_size", 32)
	_prompt.add_theme_color_override("font_color", TableStyle.CREAM)
	_track = Control.new()
	_track.mouse_filter = MOUSE_FILTER_IGNORE
	_track.draw.connect(_draw_track)
	_stage.add_child(_track)
	for i in 3:
		var card := TrackingCard.new()
		card.name = "Card%d" % i
		card.tap_group = self
		SOCIAL_UI.connect_action(card, _choose.bind(card))
		_stage.add_child(card)
		_cards.append(card)
	_advance = button("", _proceed, true)
	_advance.name = "Next"
	_advance.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stage.add_child(_advance)
	_stage.resized.connect(_layout)
	_preview()
	# O salão só conhece a altura da barra depois do primeiro quadro.
	_layout.call_deferred()


func _plate() -> PanelContainer:
	var box := PanelContainer.new()
	var style := TableStyle.plate()
	style.set_content_margin_all(8)
	box.add_theme_stylebox_override("panel", style)
	box.mouse_filter = MOUSE_FILTER_IGNORE
	var text := label("", 24)
	text.add_theme_color_override("font_color", TableStyle.GOLD)
	box.add_child(text)
	_stage.add_child(box)
	return box


func show_rules() -> void:
	if _motion and _motion.is_valid():
		_motion.pause()
	super.show_rules()


func _on_rules_closed(automatic: bool) -> void:
	super._on_rules_closed(automatic)
	if _motion and _motion.is_valid():
		_motion.play()


func _preview() -> void:
	_swap_step = 0
	if int(state.round) == 1:
		_history.clear()
	_set_pose(0)
	_prompt.text = local_text("Siga o ás de espadas", "Follow the ace of spades", "Sigue el as de picas")
	_advance.text = local_text("Embaralhar", "Shuffle", "Mezclar")
	for i in 3:
		_cards[i].face = int(state.start[i])
		_cards[i].marked = false
		_cards[i].missed = false
		_cards[i].disabled = true
		_cards[i].up = true
	_layout_cards()
	_update_score()


func _update_score() -> void:
	_plates[0].text = local_text("Rodada", "Round", "Ronda") + "\n%d/%d" % [state.round, ROUNDS]
	_plates[1].text = local_text("Acertos", "Hits", "Aciertos") + "\n%d" % state.hits
	_plates[2].text = local_text("Série", "Streak", "Racha") + "\n%d" % state.streak
	_track.queue_redraw()


## Em pé a crupiê fica atrás da mesa e as cartas ocupam a largura. Deitado as
## placas e o botão vão para os lados, para as cartas não encolherem.
func _layout() -> void:
	var extent := _stage.size
	if extent.x < 1.0 or room == null:
		return
	var wide := extent.x > extent.y * 1.15
	room.room_share = 0.42 if wide else 0.37
	var rim := room.table_top() - _stage.global_position.y
	# Cintura atrás do corrimão, não por cima dele.
	var waist := rim - (22.0 if wide else 34.0)
	var side := waist * 1.04
	_dealer.size = Vector2.ONE * side
	_dealer.position = Vector2((extent.x - side) * 0.5, waist - side * 0.955)
	_dealer.queue_redraw()
	if wide:
		var column := minf(210.0, extent.x * 0.2)
		for i in 3:
			_place(_plate_boxes[i], Rect2(0, i * 96, column, 86))
		_place(_prompt_box, Rect2(extent.x - column, 0, column, 182))
		_place(_track, Rect2(0, 292, column, 40))
		_place(_advance, Rect2(extent.x - column, extent.y - 110, column, 104))
		_field = Rect2(column + 12, rim + 16, extent.x - column * 2 - 24, extent.y - rim - 28)
	else:
		var column := minf(160.0, (extent.x - side * 0.62) * 0.5)
		_place(_plate_boxes[0], Rect2(0, rim - 100, column, 86))
		_place(_plate_boxes[1], Rect2(extent.x - column, rim - 196, column, 86))
		_place(_plate_boxes[2], Rect2(extent.x - column, rim - 100, column, 86))
		_place(_prompt_box, Rect2(extent.x * 0.06, rim + 26, extent.x * 0.88, 66))
		_place(_advance, Rect2(0, extent.y - 98, extent.x, 94))
		_place(_track, Rect2(0, extent.y - 166, extent.x, 52))
		_field = Rect2(0, rim + 104, extent.x, extent.y - rim - 104 - 178)
	_layout_cards()


func _place(node: Control, area: Rect2) -> void:
	node.position = area.position
	node.size = area.size


func _layout_cards() -> void:
	var w := minf(_field.size.x / 3.22, _field.size.y / 1.74)
	for i in _cards.size():
		var card := _cards[i]
		card.size = Vector2(w, w * 1.45)
		card.pivot_offset = card.size / 2.0
		card.position = _slot(i)
		card.rotation = 0.0
		card.scale = Vector2.ONE
		card.lift = 0.0
		card.z_index = 1
		card.accessibility_name = local_text("Carta %d", "Card %d", "Carta %d") % (i+1)
	_stage.queue_redraw()


func _slot(i: int) -> Vector2:
	var step := minf(_field.size.x / 3.0, _cards[i].size.x * 1.16)
	return _field.get_center() + Vector2((i - 1) * step, 0) - _cards[i].size * 0.5


## Os lugares marcados no feltro dão nome às posições das trocas numeradas.
func _draw_mats() -> void:
	if _cards.is_empty():
		return
	var mat := StyleBoxFlat.new()
	mat.bg_color = Color(0, 0, 0, 0.16)
	mat.border_color = Color(TableStyle.GOLD, 0.45)
	mat.set_border_width_all(2)
	mat.set_corner_radius_all(14)
	var font := ThemeDB.fallback_font
	for i in 3:
		var area := Rect2(_slot(i), _cards[i].size).grow(5)
		_stage.draw_style_box(mat, area)
		_stage.draw_string(font, area.position + Vector2(0, area.size.y * 0.5 + 24), str(i + 1),
			HORIZONTAL_ALIGNMENT_CENTER, area.size.x, 64, Color(TableStyle.GOLD, 0.5))


func _draw_dealer() -> void:
	var src := DEALER.get_size() / Vector2(3, 2)
	# Os braços só foram pintados para um lado; espelhar alcança o outro.
	_dealer.draw_set_transform(Vector2(_dealer.size.x * 0.5, 0), 0, Vector2(_facing, 1))
	_dealer.draw_texture_rect_region(DEALER,
		Rect2(Vector2(-_dealer.size.x * 0.5, 0), Vector2(1, 0.955) * _dealer.size),
		Rect2(Vector2(_pose % 3, floori(_pose / 3.0)) * src, src * Vector2(1, 0.955)))


func _set_pose(pose: int, facing := 1.0) -> void:
	_pose = pose
	_facing = facing
	_dealer.queue_redraw()


func _draw_track() -> void:
	var r := _track.size.y * 0.36
	var step := minf(_track.size.x / ROUNDS, r * 3.2)
	for i in ROUNDS:
		var at := Vector2(_track.size.x * 0.5 + (i - (ROUNDS - 1) * 0.5) * step, _track.size.y * 0.5)
		if i < _history.size():
			TrackingCard.draw_mark(_track, at, r, _history[i])
		else:
			_track.draw_circle(at, r, TableStyle.NIGHT, true, -1, true)
			_track.draw_circle(at, r, TableStyle.GOLD if i + 1 == int(state.round) else TableStyle.BRASS,
				false, 3.0 if i + 1 == int(state.round) else 1.5, true)


func _proceed() -> void:
	if rules_panel.is_open():
		return
	if state.pick != null:
		if state.finished:
			restart()
		elif not play("next"):
			return
		_preview()
		return
	if _swap_step == 0:
		_advance.disabled = true
		_prompt.text = local_text("Atenção às trocas", "Watch closely", "Atención a los cambios")
		await _flip(false)
	if not WalletService.animations_enabled():
		# Sem movimento continuo, mostrar cada par em vez de pular o desafio.
		var pair: Array = state.swaps[_swap_step]
		_prompt.text = local_text("Troca %d de %d", "Swap %d of %d", "Cambio %d de %d") % [
			_swap_step + 1, state.swaps.size()] + "     %d ↔ %d" % [int(pair[0]) + 1, int(pair[1]) + 1]
		_swap(pair)
		_advance.text = local_text("Próxima troca", "Next swap", "Siguiente cambio")
		_advance.disabled = false
		if _swap_step < state.swaps.size():
			return
	else:
		_advance.disabled = true
		while _swap_step < state.swaps.size():
			var pair: Array = state.swaps[_swap_step]
			_set_pose(3 + _swap_step % 3, 1.0 if int(pair[0]) + int(pair[1]) < 2 else -1.0)
			_motion = create_tween()
			_motion.tween_method(_move.bind(int(pair[0]), int(pair[1])), 0.0, 1.0,
				0.56 - 0.055 * int(state.round)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			await _motion.finished
			_swap(pair)
	_set_pose(0)
	_advance.hide()
	_choosing = true
	for card in _cards:
		card.disabled = false
	_prompt.text = local_text("Toque na carta com o ás", "Tap the ace", "Toca la carta con el as")


func _move(t: float, a: int, b: int) -> void:
	# Uma passa por cima e pela frente, a outra rente ao feltro por trás.
	var height := sin(t * PI)
	var over := _cards[a]
	var under := _cards[b]
	var tall := over.size.y
	over.z_index = 3
	under.z_index = 0
	over.position = _slot(a).lerp(_slot(b), t) + Vector2(0, height * tall * 0.17)
	under.position = _slot(b).lerp(_slot(a), t) - Vector2(0, height * tall * 0.20)
	over.scale = Vector2.ONE * (1.0 + 0.10 * height)
	under.scale = Vector2.ONE * (1.0 - 0.07 * height)
	over.lift = height
	over.rotation = height * 0.09 * signf(b - a)
	under.rotation = -over.rotation * 0.6


func _swap(pair: Array) -> void:
	var a := int(pair[0])
	var b := int(pair[1])
	var first := _cards[a]
	_cards[a] = _cards[b]
	_cards[b] = first
	_swap_step += 1
	_layout_cards()
	WalletService.play_effect("shuffle")


func _flip(up: bool) -> void:
	WalletService.play_effect("card_flip")
	var animated := WalletService.animations_enabled()
	if animated:
		_turn_all(0.0, PI * 0.5, Tween.EASE_IN)
		await _motion.finished
	for card in _cards:
		card.up = up
	if animated:
		_turn_all(-PI * 0.5, 0.0, Tween.EASE_OUT)
		await _motion.finished


func _turn_all(from: float, to: float, ease_kind: Tween.EaseType) -> void:
	_motion = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(ease_kind)
	for i in 3:
		_motion.tween_property(_cards[i], "turn", to, 0.17).from(from).set_delay(i * 0.05)


## O acerto salta da mesa; o erro balança e o ás perdido se levanta.
func _react(card: TrackingCard) -> void:
	if not WalletService.animations_enabled():
		return
	var ace := _cards[state.order.find(0)]
	var home := ace.position.y
	_motion = create_tween().set_trans(Tween.TRANS_SINE)
	if card != ace:
		for angle: float in [0.06, -0.06, 0.03, 0.0]:
			_motion.tween_property(card, "rotation", angle, 0.06)
	_motion.tween_property(ace, "position:y", home - ace.size.y * 0.09, 0.16)
	_motion.parallel().tween_property(ace, "lift", 0.7, 0.16)
	_motion.tween_property(ace, "position:y", home, 0.2)
	_motion.parallel().tween_property(ace, "lift", 0.0, 0.2)


func _choose(card: TrackingCard) -> void:
	if rules_panel.is_open() or not _choosing or not play("choose/%d" % _cards.find(card)):
		return
	_choosing = false
	for other in _cards:
		other.disabled = true
	await _flip(true)
	card.marked = true
	_cards[state.order.find(0)].missed = card.face != 0
	_history.append(card.face == 0)
	_update_score()
	_prompt.text = local_text("Acertou!", "Correct!", "¡Correcto!") if card.face == 0 else (
		local_text("O ás estava na posição %d", "The ace was in slot %d", "El as estaba en la posición %d") % (
			state.order.find(0) + 1))
	_advance.text = local_text("Jogar de novo", "Play again", "Jugar de nuevo") if state.finished else (
		local_text("Próxima rodada", "Next round", "Siguiente ronda"))
	_advance.disabled = false
	_advance.show()
	WalletService.play_effect("card_match" if card.face == 0 else "error")
	_react(card)
