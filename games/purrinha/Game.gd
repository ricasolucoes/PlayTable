extends "res://shared/social/SocialScreen.gd"

const STICK := preload("res://shared/assets/nim/palito.png")

class Hand extends Control:
	var count := 0
	var spread := 1.0:
		set(value):
			spread = value
			queue_redraw()

	func _draw() -> void:
		var length := minf(size.y * 0.9, size.x * 1.9)
		var image := Rect2(Vector2.ONE * (-length / 2.0), Vector2.ONE * length)
		for j in count:
			var slot := (float(j) - float(count - 1) / 2.0) * spread
			var offset := Vector2(slot * length * 0.15, 0.0)
			draw_set_transform(size * 0.5 + offset, slot * 0.138)
			draw_texture_rect(STICK, image, false)


var _names: Array[String] = []
var _choices: GridContainer
var _turn: Label
var _message: Label
var _players: HBoxContainer


func rules() -> String:
	return local_text(
		"Cada participante começa com três palitos. Esconda de zero até o que resta na sua mão. Na sua vez, diga o total escondido pelas três pessoas. Os palpites não podem se repetir. Quem acerta descarta um palito. A primeira pessoa a zerar vence. A ordem dos palpites muda a cada rodada.",
		"Each player starts with three sticks. Hide any number of yours, including zero. On your turn guess the total hidden by all three players. Guesses must be unique. A correct guess discards one stick. First to zero wins. The starting player rotates.",
		"Cada participante tiene tres palitos. Esconde de cero a los que te queden. En tu turno, adivina el total que esconden las tres personas. No se pueden repetir los números. Quien acierta descarta un palito. Gana quien llegue a cero. El turno inicial rota."
	)


func _start() -> void:
	_names = [local_text("Você", "You", "Tú"), "Lia", "Caio"]
	_turn = label("", 29)
	body.add_child(_turn)
	_players = UIKit.hbox(10)
	_players.size_flags_vertical = SIZE_EXPAND_FILL
	body.add_child(_players)
	_message = label("", 34)
	_message.custom_minimum_size.y = 98
	_message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	body.add_child(_message)
	_choices = GridContainer.new()
	_choices.add_theme_constant_override("h_separation", 10)
	_choices.add_theme_constant_override("v_separation", 10)
	body.add_child(_choices)
	_render()


func _render() -> void:
	for box in [_players, _choices]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
	_turn.text = local_text("Rodada %d    ·    Primeiro palpite de %s", "Round %d    ·    First guess by %s",
		"Ronda %d    ·    Primer turno de %s") % [state.round, _names[int(state.first)]]
	for i in 3:
		_player(i)
	if state.revealed:
		_message.text = local_text("Total de palitos", "Total sticks", "Total de palitos") + "   %d\n" % state.total
		if state.winner == null:
			_message.text += local_text("Ninguém acertou", "No correct guess", "Nadie acertó")
		else:
			_message.text += _names[int(state.winner)] + "  ·  " + (
				local_text("Vitória!", "Winner!", "¡Victoria!") if state.finished else
				local_text("Acerto!  −1 palito", "Correct!  −1 stick", "¡Acierto!  −1 palito"))
		_choices.columns = 1
		var caption := local_text("Jogar de novo", "Play again", "Jugar de nuevo") if state.finished else (
			local_text("Próxima rodada", "Next round", "Siguiente ronda"))
		var next := button(caption, _act.bind("next"), true)
		next.name = "Next"
		_choices.add_child(UIKit.expandir(next))
		return
	var hiding: bool = state.own == null
	_message.text = local_text("Quantos palitos vai esconder?", "How many sticks will you hide?",
		"¿Cuántos palitos vas a esconder?") if hiding else local_text(
			"Quantos há nas três mãos?", "Total in all three hands?", "¿Cuántos hay en las tres manos?")
	var count := int(state.left[0]) + 1 if hiding else int(state.left[0] + state.left[1] + state.left[2]) + 1
	_choices.columns = mini(count, 5)
	for n in count:
		var action := "hide" if hiding else "guess"
		var pick := button(str(n), _act.bind("%s/%d" % [action, n]), true)
		pick.name = "%s%d" % [action, n]
		pick.disabled = state.guesses.has(n)
		_choices.add_child(UIKit.expandir(pick))


func _player(i: int) -> void:
	var panel := UIKit.cartao()
	_players.add_child(UIKit.expandir(panel))
	var column := UIKit.vbox(12)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(column)
	var title := label(_names[i], 36)
	title.add_theme_color_override("font_color", UIKit.VERDE if state.winner == i else UIKit.OURO)
	column.add_child(title)
	var count := int(state.left[i])
	var secret: bool = false
	if state.revealed:
		count = int(state.hidden[i])
	elif state.own != null:
		secret = i != 0
		count = int(state.own) if i == 0 else 0
	if count > 0:
		var graphic := Hand.new()
		graphic.count = count
		graphic.custom_minimum_size.y = 218
		graphic.size_flags_vertical = SIZE_EXPAND_FILL
		graphic.mouse_filter = MOUSE_FILTER_PASS
		column.add_child(graphic)
		if state.revealed and WalletService.animations_enabled():
			graphic.spread = 0.0
			graphic.modulate.a = 0.0
			var reveal := graphic.create_tween().set_parallel(true)
			reveal.tween_property(graphic, "modulate:a", 1.0, 0.2)
			reveal.tween_property(graphic, "spread", 1.0, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		var mark := label("?" if secret else "0", 80)
		mark.custom_minimum_size.y = 218
		mark.size_flags_vertical = SIZE_EXPAND_FILL
		mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		column.add_child(mark)
	var value := "—" if state.guesses[i] == null else str(int(state.guesses[i]))
	column.add_child(label(local_text("Palpite", "Guess", "Número"), 27))
	column.add_child(label(value, 46))
	column.add_child(label(local_text("Restam %d", "Left %d", "Quedan %d") % state.left[i], 26))


func _act(action: String) -> void:
	if state.finished:
		restart()
	elif not play(action):
		return
	WalletService.play_effect("piece_place" if state.revealed else "click")
	_render()
