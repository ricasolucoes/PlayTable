extends "res://shared/social/SocialScreen.gd"

class TrackingCard extends JogosTapButton:
	var face: int
	var up := true
	var marked := false

	func _draw() -> void:
		var area := Rect2(Vector2.ZERO, size)
		if up:
			CardArt2D.draw_face(self, area, ["A", "7", "K"][face], ["S", "H", "D"][face])
		else:
			CardArt2D.draw_back(self, area)
		if marked:
			draw_rect(area.grow(2.0), UIKit.VERDE if face == 0 else Color.SALMON, false, 6.0)


var _score: Label
var _prompt: Label
var _stage: Control
var _cards: Array[TrackingCard] = []
var _advance: Button
var _step := 0
var _choosing := false
var _motion: Tween


func rules() -> String:
	return local_text(
		"Memorize o ás de espadas. As cartas viram e trocam de lugar. Quando pararem, toque na que contém o ás. São cinco rodadas progressivas, um ponto por acerto. Com movimento reduzido, acompanhe as trocas numeradas no seu ritmo.",
		"Follow the ace of spades as the cards turn over and swap places. Tap the ace once they stop. Five rounds get progressively faster. Each hit scores one point. Reduced motion lets you follow numbered swaps at your own pace.",
		"Memoriza el as de picas. Las cartas se voltean y cambian de sitio. Cuando se detengan, toca el as. Son cinco rondas cada vez más rápidas y un punto por acierto. Con movimiento reducido puedes seguir los cambios a tu ritmo."
	)


func _start() -> void:
	_score = label("", 29)
	body.add_child(_score)
	_prompt = label("", 36)
	body.add_child(_prompt)
	_stage = Control.new()
	_stage.custom_minimum_size.y = 320
	_stage.size_flags_vertical = SIZE_EXPAND_FILL
	_stage.mouse_filter = MOUSE_FILTER_PASS
	_stage.resized.connect(_layout_cards)
	body.add_child(_stage)
	for i in 3:
		var card := TrackingCard.new()
		card.name = "Card%d" % i
		card.flat = true
		card.focus_mode = FOCUS_ALL
		card.tap_group = self
		SOCIAL_UI.connect_action(card, _choose.bind(card))
		_stage.add_child(card)
		_cards.append(card)
	_advance = button("", _proceed, true)
	_advance.name = "Next"
	body.add_child(_advance)
	_preview()


func _toggle_help() -> void:
	var closing := is_instance_valid(_help)
	if not closing and _motion and _motion.is_valid():
		_motion.pause()
	super._toggle_help()
	if closing and _motion and _motion.is_valid():
		_motion.play()


func _preview() -> void:
	_step = 0
	_prompt.text = local_text("Siga o ás de espadas", "Follow the ace of spades", "Sigue el as de picas")
	_advance.text = local_text("Embaralhar", "Shuffle", "Mezclar")
	for i in 3:
		_cards[i].face = int(state.start[i])
		_cards[i].marked = false
		_cards[i].disabled = true
		_cards[i].up = true
		_cards[i].queue_redraw()
	_layout_cards()
	_update_score()


func _update_score() -> void:
	_score.text = local_text("Rodada %d/5    ·    Acertos %d    ·    Série %d",
		"Round %d/5    ·    Hits %d    ·    Streak %d", "Ronda %d/5    ·    Aciertos %d    ·    Racha %d") % [
		state.round, state.hits, state.streak]


func _layout_cards() -> void:
	for i in _cards.size():
		var card := _cards[i]
		var w := minf(_stage.size.x / 3.28, _stage.size.y / 2.72)
		card.size = Vector2(w, w * 1.45)
		card.pivot_offset = card.size / 2.0
		card.position = _slot(i)
		card.accessibility_name = local_text("Carta %d", "Card %d", "Carta %d") % (i+1)


func _slot(i: int) -> Vector2:
	return Vector2(_stage.size.x * (i + 0.5) / 3.0, _stage.size.y * 0.5) - _cards[i].size * 0.5


func _proceed() -> void:
	if is_instance_valid(_help):
		return
	if state.pick != null:
		if state.finished:
			restart()
		elif not play("next"):
			return
		_preview()
		return
	if _step == 0:
		_advance.disabled = true
		_prompt.text = local_text("Atenção às trocas", "Watch closely", "Atención a los cambios")
		await _flip(false)
	if not WalletService.animations_enabled():
		# Sem movimento continuo, mostrar cada par em vez de pular o desafio.
		var pair: Array = state.swaps[_step]
		_prompt.text = local_text("Troca %d de %d", "Swap %d of %d", "Cambio %d de %d") % [
			_step + 1, state.swaps.size()] + "     %d ↔ %d" % [int(pair[0]) + 1, int(pair[1]) + 1]
		_swap(pair)
		_advance.text = local_text("Próxima troca", "Next swap", "Siguiente cambio")
		_advance.disabled = false
		if _step < state.swaps.size():
			return
	else:
		_advance.disabled = true
		while _step < state.swaps.size():
			var pair: Array = state.swaps[_step]
			_motion = create_tween()
			_motion.tween_method(_move.bind(int(pair[0]), int(pair[1])), 0.0, 1.0,
				0.56 - 0.055 * int(state.round)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			await _motion.finished
			_swap(pair)
		_prompt.text = local_text("Onde está o ás?", "Where is the ace?", "¿Dónde está el as?")
	_advance.hide()
	_choosing = true
	for card in _cards:
		card.disabled = false
	_score.text = local_text("Toque em uma carta", "Tap a card", "Toca una carta")


func _move(t: float, a: int, b: int) -> void:
	var arc := Vector2(0, sin(t * PI) * (_stage.size.y - _cards[a].size.y) * 0.46)
	_cards[a].position = _slot(a).lerp(_slot(b), t) - arc
	_cards[b].position = _slot(b).lerp(_slot(a), t) + arc
	_cards[a].rotation = sin(t * PI) * 0.08
	_cards[b].rotation = -_cards[a].rotation


func _swap(pair: Array) -> void:
	var a := int(pair[0])
	var b := int(pair[1])
	var first := _cards[a]
	_cards[a] = _cards[b]
	_cards[b] = first
	_step += 1
	_layout_cards()
	WalletService.play_effect("shuffle")


func _flip(up: bool) -> void:
	WalletService.play_effect("card_flip")
	var animated := WalletService.animations_enabled()
	if animated:
		_motion = create_tween().set_parallel(true)
		for card in _cards:
			_motion.tween_property(card, "scale:x", 0.01, 0.14)
		await _motion.finished
	for card in _cards:
		card.up = up
		card.queue_redraw()
	if animated:
		_motion = create_tween().set_parallel(true)
		for card in _cards:
			_motion.tween_property(card, "scale:x", 1.0, 0.14)
		await _motion.finished


func _choose(card: TrackingCard) -> void:
	if is_instance_valid(_help) or not _choosing or not play("choose/%d" % _cards.find(card)):
		return
	_choosing = false
	for other in _cards:
		other.disabled = true
	card.marked = true
	await _flip(true)
	_update_score()
	_prompt.text = local_text("Acertou!", "Correct!", "¡Correcto!") if card.face == 0 else (
		local_text("O ás estava na posição %d", "The ace was in slot %d", "El as estaba en la posición %d") % (
			state.order.find(0) + 1))
	_advance.text = local_text("Jogar de novo", "Play again", "Jugar de nuevo") if state.finished else (
		local_text("Próxima rodada", "Next round", "Siguiente ronda"))
	_advance.disabled = false
	_advance.show()
	WalletService.play_effect("card_match" if card.face == 0 else "error")
