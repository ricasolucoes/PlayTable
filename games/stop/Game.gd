extends "res://shared/social/SocialScreen.gd"

const SECONDS := 45
var _categories: Array[String] = []
var _entries: Array[LineEdit] = []
var _countdown: Label
var _help_clock: Label
var _confirm_after := 0
var _deadline: int
var _keyboard_space: Control
var _seconds: int


func rules() -> String:
	return local_text(
		"De 2 a 6 pessoas dividem o aparelho. Cada pessoa tem 45 segundos para escrever quatro palavras com a letra sorteada ou encerrar antes com STOP! Esconda a tela dos outros até todos terminarem. Confiram em grupo cada categoria e toquem para rejeitar ou aceitar uma resposta. Iniciais erradas e espaços vazios valem zero. Uma palavra única vale 10, repetida vale 5. Acentos não diferenciam palavras. Vence o maior total em três rodadas.",
		"2–6 people share the device. Each gets 45 seconds to write four words starting with the drawn letter or finish early with STOP! Hide your screen until everyone is done. Review each category together and tap answers to reject or accept them. Blank or wrong initial scores zero. Unique answers earn 10, duplicates earn 5. Accents are ignored. Highest total after three rounds wins.",
		"De 2 a 6 personas comparten el dispositivo. Cada una tiene 45 segundos para escribir cuatro palabras con la letra indicada o terminar antes con STOP! No enseñes tu pantalla. Revisen juntos cada categoría y toquen las respuestas para rechazarlas o aceptarlas. Las vacías o con otra inicial valen cero. Una palabra única vale 10, una repetida 5. No se distinguen acentos. Gana la mayor suma en tres rondas."
	)


func _start() -> void:
	_categories = [local_text("Nome", "Name", "Nombre"), "Animal",
		local_text("Cidade ou país", "City or country", "Ciudad o país"),
		local_text("Comida", "Food", "Comida")]
	_countdown = find_child("Help", true, false).get_parent().find_children("*", "Label", false, false)[0]
	_render()


func _render() -> void:
	set_process(false)
	_entries.clear()
	if is_instance_valid(_keyboard_space):
		_keyboard_space.get_parent().remove_child(_keyboard_space)
		_keyboard_space.queue_free()
		_keyboard_space = null
	_countdown.text = GameCatalog.bar_title(game_id)
	_countdown.add_theme_color_override("font_color", UIKit.OURO)
	_countdown.add_theme_font_size_override("font_size", 36)
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	if state.stage not in ["setup", "write"]:
		body.add_child(label(local_text("Rodada %d de 3", "Round %d of 3", "Ronda %d de 3") % state.round, 28))
	match state.stage:
		"setup":
			_setup()
		"pass":
			_pass()
		"write":
			_write()
		"review":
			_review()
		"result":
			_result()
	var scroll := body.get_parent() as ScrollContainer
	scroll.scroll_vertical = 0


func _setup() -> void:
	_heading("STOP!", 88)
	body.add_child(label(local_text("Quantas pessoas vão jogar?", "How many players?", "¿Cuántos van a jugar?")))
	var row := UIKit.hbox()
	body.add_child(row)
	for n in range(2, 7):
		var choice := button(str(n), _act.bind("start/%d" % n), true)
		choice.name = "Start%d" % n
		row.add_child(UIKit.expandir(choice))
	body.add_child(label(local_text("Um aparelho para o grupo  •  45 s por pessoa",
		"One shared device  •  45 s per player", "Un dispositivo  •  45 s por persona"), 27))
	body.add_child(label("\n".join(_categories), 34))


func _pass() -> void:
	body.add_child(label(local_text("Passe o aparelho para", "Pass the device to", "Pasa el dispositivo a")))
	_heading(_who(int(state.player)), 56)
	body.add_child(label(local_text("Esconda a tela. O tempo começa ao revelar a letra.",
		"Hide the screen. The timer starts when you reveal the letter.",
		"Oculta la pantalla. El tiempo empieza al revelar la letra."), 28))
	_primary("Ready", local_text("Revelar letra", "Reveal letter", "Revelar letra"), _act.bind("ready"))


func _write() -> void:
	_countdown.add_theme_font_size_override("font_size", 30)
	for i in _categories.size():
		var field := LineEdit.new()
		field.name = "Word%d" % i
		var row := UIKit.hbox(12)
		body.add_child(row)
		var category := label(_categories[i], 24)
		category.custom_minimum_size.x = 170
		category.size_flags_horizontal = SIZE_FILL
		row.add_child(category)
		field.size_flags_horizontal = SIZE_EXPAND_FILL
		field.accessibility_name = _categories[i]
		field.max_length = 28
		field.custom_minimum_size.y = UIKit.TOQUE_MIN
		field.add_theme_font_size_override("font_size", 32)
		field.add_theme_color_override("font_placeholder_color", UIKit.TEXTO_FRACO)
		field.add_theme_color_override("font_color", UIKit.TEXTO)
		field.clear_button_enabled = true
		field.virtual_keyboard_enabled = true
		field.text_submitted.connect(_jump.bind(i))
		field.focus_entered.connect(_focus.bind(field))
		_entries.append(field)
		row.add_child(field)
	_primary("Submit", "STOP!", _submit)
	_keyboard_space = Control.new()
	_keyboard_space.mouse_filter = MOUSE_FILTER_IGNORE
	body.get_parent().get_parent().add_child(_keyboard_space)
	_seconds = SECONDS
	_deadline = Time.get_ticks_msec() + SECONDS * 1000
	_update_clock()
	set_process(true)


func _jump(_value: String, i: int) -> void:
	if i+1 < _entries.size():
		_entries[i+1].grab_focus()
	else:
		_entries[i].release_focus()
		if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
			DisplayServer.virtual_keyboard_hide()


func _focus(field: LineEdit) -> void:
	# O container do cabeçalho fica fora da rolagem. Reservamos o teclado só
	# no formulário e trazemos o campo atual para a área realmente visível.
	if state.stage != "write" or not is_instance_valid(field):
		return
	var scroll := body.get_parent() as ScrollContainer
	await get_tree().process_frame
	if not is_instance_valid(field) or not field.has_focus():
		return
	var area := scroll.get_global_rect()
	var rect := field.get_global_rect()
	if rect.end.y > area.end.y - 12:
		scroll.scroll_vertical += ceili(rect.end.y - area.end.y + 12)
	elif rect.position.y < area.position.y:
		scroll.scroll_vertical -= ceili(area.position.y - rect.position.y + 12)


func _toggle_help() -> void:
	if state.stage == "write" and not is_instance_valid(_help):
		for field in _entries:
			field.release_focus()
		if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
			DisplayServer.virtual_keyboard_hide()
	super._toggle_help()
	_help_clock = null
	if state.stage == "write" and is_instance_valid(_help):
		_help_clock = label("", 32)
		_help_clock.add_theme_color_override("font_color", UIKit.OURO)
		var box := _help.get_child(0)
		box.add_child(_help_clock)
		box.move_child(_help_clock, 1)
		_update_clock()


func _update_clock() -> void:
	_countdown.text = local_text("Rodada", "Round", "Ronda") + " %d/3 · %s · %d s" % [state.round, state.letter, _seconds]
	if is_instance_valid(_help_clock):
		_help_clock.text = local_text("Tempo restante", "Time left", "Tiempo restante") + " · %d s" % _seconds
	if _seconds <= 5:
		_countdown.add_theme_color_override("font_color", Color.SALMON)


func _process(_delta: float) -> void:
	if state.get("stage") != "write":
		return
	var gap := 0.0
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		var keyboard := DisplayServer.virtual_keyboard_get_height()
		gap = maxf(0, keyboard / get_window().get_screen_transform().get_scale().y)
	if _keyboard_space.custom_minimum_size.y != gap:
		_keyboard_space.custom_minimum_size.y = gap
		for field in _entries:
			if field.has_focus():
				_focus.call_deferred(field)
	if Time.get_ticks_msec() >= _deadline:
		if is_instance_valid(_help_clock):
			_help_clock.text = local_text("Tempo esgotado. Respostas enviadas.", "Time’s up. Answers sent.", "Se acabó el tiempo. Respuestas enviadas.")
		_submit()
		return
	var new_seconds := ceili((_deadline - Time.get_ticks_msec()) / 1000.0)
	if new_seconds != _seconds:
		_seconds = new_seconds
		_update_clock()


func _submit() -> void:
	if state.stage != "write":
		return
	var words := PackedStringArray()
	for field in _entries:
		words.append(field.text)
		field.release_focus()
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		DisplayServer.virtual_keyboard_hide()
	_act("send/" + JSON.stringify(words))


func _review() -> void:
	_heading("%s    ·    %s" % [_categories[int(state.category)], state.letter], 40)
	body.add_child(label(local_text("Toquem nas respostas válidas para rejeitar ou aceitar.",
		"Tap valid answers to reject or approve.", "Toquen las respuestas válidas para rechazarlas o aceptarlas."), 27))
	for i in state.answers.size():
		var row := button("", _act.bind("toggle/%d" % i))
		row.name = "Review%d" % i
		row.custom_minimum_size.y = 98
		row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_theme_color_override("font_disabled_color", UIKit.TEXTO_FRACO)
		body.add_child(row)
	_update_answers()
	_primary("Confirm", local_text("Confirmar categoria", "Confirm category", "Confirmar categoría"),
		_confirm)


func _confirm() -> void:
	var now := Time.get_ticks_msec()
	if now < _confirm_after:
		return
	_confirm_after = now + 220
	_act("confirm")


func _update_answers() -> void:
	for i in state.answers.size():
		var answer: Dictionary = state.answers[i]
		var row := body.get_node("Review%d" % i) as Button
		var word: String = answer.word
		if word.is_empty():
			word = local_text("Em branco", "Blank", "En blanco")
		elif not answer.eligible:
			word += " · " + local_text("Inicial diferente de %s", "Must start with %s", "Debe empezar por %s") % state.letter
		elif not answer.approved:
			word += " · " + local_text("Rejeitada", "Rejected", "Rechazada")
		row.text = "%s    +%d\n%s" % [_who(i), answer.points, word]
		row.accessibility_name = row.text
		row.disabled = not answer.eligible
		row.add_theme_color_override("font_color", UIKit.VERDE if answer.approved else Color.SALMON)


func _result() -> void:
	if state.finished:
		var leaders := PackedStringArray()
		for i in state.scores.size():
			if state.scores[i] == state.scores.max():
				leaders.append(_who(i))
		_heading(local_text("Vitória", "Winner", "Victoria") if leaders.size() == 1 else (
			local_text("Empate", "Tie", "Empate")), 46)
		body.add_child(label("  •  ".join(leaders)))
	else:
		_heading(local_text("Placar", "Scores", "Puntos"), 46)
	for i in state.scores.size():
		var row := UIKit.cartao()
		body.add_child(row)
		row.add_child(label("%s    +%d    ·    %d pts" % [_who(i), state.bonus[i], state.scores[i]]))
	_primary("Next", local_text("Jogar de novo", "Play again", "Jugar de nuevo") if state.finished else (
		local_text("Próxima rodada", "Next round", "Siguiente ronda")), _act.bind("next"))


func _who(index: int) -> String:
	return local_text("Pessoa %d", "Player %d", "Persona %d") % (index + 1)


func _heading(text: String, px: int) -> Label:
	var heading := label(text, px)
	heading.add_theme_color_override("font_color", UIKit.OURO)
	body.add_child(heading)
	if WalletService.animations_enabled():
		heading.modulate.a = 0.0
		heading.create_tween().tween_property(heading, "modulate:a", 1.0, 0.22)
	return heading


func _primary(id: String, text: String, action: Callable) -> void:
	var next := button(text, action, true)
	next.name = id
	body.add_child(next)


func _act(action: String) -> void:
	if state.finished:
		restart()
	elif not play(action):
		return
	WalletService.play_effect("level_up" if state.finished else "click")
	if action.begins_with("toggle/"):
		_update_answers()
	else:
		_render()
