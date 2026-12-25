extends "res://shared/social/SocialScreen.gd"

const Pieces := preload("res://games/stop/StopPieces.gd")
const SECONDS := 45
## A ficha para antes de o tempo começar a correr.
const SPIN := 0.9
var _categories: Array[String] = []
var _entries: Array[LineEdit] = []
var _countdown: Label
var _confirm_after := 0
var _deadline: int
var _keyboard := 0.0
var _page: VBoxContainer
var _clock: Pieces.Clock
var _rows: Array[Button] = []
## Pontos de cada rodada já fechada. O motor só guarda os da última.
var _by_round: Array[Array] = []
var _seconds: int


func rules() -> String:
	if net_active():
		return local_text(
			"Cada pessoa joga no próprio aparelho. São 45 segundos para escrever quatro palavras com a letra sorteada, ou encerre antes com STOP! Quando todos entregam, uma pessoa confere as respostas e aceita ou rejeita cada uma. Iniciais erradas e espaços vazios valem zero. Uma palavra única vale 10, repetida vale 5. Acentos não diferenciam palavras. Vence o maior total em três rodadas.",
			"Everyone plays on their own device. You have 45 seconds to write four words starting with the drawn letter, or finish early with STOP! Once everyone is done, one person reviews the answers and accepts or rejects each one. Blank or wrong initial scores zero. Unique answers earn 10, duplicates earn 5. Accents are ignored. Highest total after three rounds wins.",
			"Cada persona juega en su dispositivo. Hay 45 segundos para escribir cuatro palabras con la letra indicada, o termina antes con STOP! Cuando todos entregan, una persona revisa las respuestas y acepta o rechaza cada una. Las vacías o con otra inicial valen cero. Una palabra única vale 10, una repetida 5. No se distinguen acentos. Gana la mayor suma en tres rondas.")
	return local_text(
		"De 2 a 6 pessoas dividem o aparelho. Cada pessoa tem 45 segundos para escrever quatro palavras com a letra sorteada ou encerrar antes com STOP! Esconda a tela dos outros até todos terminarem. Confiram em grupo cada categoria e toquem para rejeitar ou aceitar uma resposta. Iniciais erradas e espaços vazios valem zero. Uma palavra única vale 10, repetida vale 5. Acentos não diferenciam palavras. Vence o maior total em três rodadas.",
		"2–6 people share the device. Each gets 45 seconds to write four words starting with the drawn letter or finish early with STOP! Hide your screen until everyone is done. Review each category together and tap answers to reject or accept them. Blank or wrong initial scores zero. Unique answers earn 10, duplicates earn 5. Accents are ignored. Highest total after three rounds wins.",
		"De 2 a 6 personas comparten el dispositivo. Cada una tiene 45 segundos para escribir cuatro palabras con la letra indicada o terminar antes con STOP! No enseñes tu pantalla. Revisen juntos cada categoría y toquen las respuestas para rechazarlas o aceptarlas. Las vacías o con otra inicial valen cero. Una palabra única vale 10, una repetida 5. No se distinguen acentos. Gana la mayor suma en tres rondas."
	)


func _start() -> void:
	_categories = [local_text("Nome", "Name", "Nombre"), "Animal",
		local_text("Cidade ou país", "City or country", "Ciudad o país"),
		local_text("Comida", "Food", "Comida")]
	_countdown = top_bar.get_node("Linha/Titulo")
	resized.connect(_reflow)
	_render()


func _redraw(action: String, mine: bool) -> void:
	# Os outros entregando não pode apagar o que estou escrevendo.
	if state.stage == "write" and previous.get("stage") == "write" and not mine and action != "restart":
		return
	WalletService.play_effect("level_up" if state.finished else "click")
	if action.begins_with("toggle/"):
		_update_answers()
	else:
		_render()


func _render() -> void:
	set_process(false)
	_entries.clear()
	_rows.clear()
	_clock = null
	_reserve_keyboard(0.0)
	room.room_share = 0.16
	top_bar.game_title = GameCatalog.bar_title(game_id)
	_countdown.add_theme_color_override("font_color", UIKit.OURO)
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	var sheet := Pieces.Sheet.new()
	body.add_child(sheet)
	_page = sheet.page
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
	var wide := _wide()
	_heading("STOP!", 52 if wide else 84)
	_table_head(_categories)
	for i in 1 if wide else 3:
		var line := UIKit.hbox(0)
		line.custom_minimum_size.y = 50
		_page.add_child(line)
		for category in _categories:
			line.add_child(_cell(""))
	body.add_child(label(local_text("Quantas pessoas vão jogar?", "How many players?", "¿Cuántos van a jugar?")))
	var row := UIKit.hbox()
	body.add_child(row)
	for n in range(2, 7):
		var choice := button(str(n), _act.bind("start/%d" % n), true)
		choice.name = "Start%d" % n
		row.add_child(UIKit.expandir(choice))
	body.add_child(label(local_text("Um aparelho para o grupo  •  45 s por pessoa",
		"One shared device  •  45 s per player", "Un dispositivo  •  45 s por persona"), 26))


## A folha vai limpa de uma mão para a outra: só diz de quem é a vez.
func _pass() -> void:
	_page.add_child(_round_line())
	_page.add_child(_ink(local_text("Passe o aparelho para", "Pass the device to", "Pasa el dispositivo a"), 32))
	_heading(_who(int(state.player)), 64)
	var line := UIKit.hbox(6)
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	_page.add_child(line)
	for i in state.scores.size():
		var now := int(state.player)
		line.add_child(Pieces.Turn.new(i + 1, 0 if i < now else (1 if i == now else 2)))
	_page.add_child(_ink(local_text("Esconda a tela. O tempo começa ao revelar a letra.",
		"Hide the screen. The timer starts when you reveal the letter.",
		"Oculta la pantalla. El tiempo empieza al revelar la letra."), 28, Pieces.PENCIL))
	_primary("Ready", local_text("Revelar letra", "Reveal letter", "Revelar letra"), _act.bind("ready"))


func _write() -> void:
	if state.get("sent", false):
		_heading("STOP!", 88)
		_page.add_child(_ink(local_text("Esperando os outros terminarem", "Waiting for the others to finish",
			"Esperando a que terminen los demás")))
		return
	_countdown.add_theme_font_size_override("font_size", 30)
	var animated := WalletService.animations_enabled()
	var top := UIKit.hbox(12)
	_page.add_child(top)
	top.add_child(_ink(local_text("Rodada %d de 3", "Round %d of 3", "Ronda %d de 3") % state.round, 26, Pieces.PENCIL))
	var chip := Pieces.LetterChip.new(136)
	chip.letter = state.letter
	top.add_child(chip)
	_clock = Pieces.Clock.new()
	var corner := CenterContainer.new()
	corner.size_flags_horizontal = SIZE_EXPAND_FILL
	corner.mouse_filter = MOUSE_FILTER_IGNORE
	corner.add_child(_clock)
	top.add_child(corner)
	if animated:
		chip.roll(state.letter, SPIN)
	var grid := GridContainer.new()
	grid.name = "Columns"
	grid.mouse_filter = MOUSE_FILTER_PASS
	grid.columns = _columns(4)
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 14)
	_page.add_child(grid)
	for i in _categories.size():
		var column := UIKit.vbox(2)
		column.size_flags_horizontal = SIZE_EXPAND_FILL
		grid.add_child(column)
		column.add_child(_ink(_categories[i], 26, Pieces.PENCIL))
		var field := LineEdit.new()
		field.name = "Word%d" % i
		field.accessibility_name = _categories[i]
		field.max_length = 28
		field.custom_minimum_size = Vector2(120, UIKit.TOQUE_MIN)
		_style_field(field)
		field.virtual_keyboard_enabled = true
		field.text_submitted.connect(_jump.bind(i))
		field.focus_entered.connect(_focus.bind(field))
		_entries.append(field)
		column.add_child(field)
	_primary("Submit", "STOP!", _submit)
	_seconds = SECONDS
	_deadline = Time.get_ticks_msec() + int((SECONDS + (SPIN if animated else 0.0)) * 1000)
	_update_clock()
	set_process(true)


func _style_field(field: LineEdit) -> void:
	field.add_theme_font_size_override("font_size", 32)
	for tone in ["font_color", "caret_color", "font_selected_color"]:
		field.add_theme_color_override(tone, Pieces.INK)
	field.add_theme_color_override("selection_color", Color(Pieces.RULE, 0.8))
	var rest := StyleBoxFlat.new()
	rest.bg_color = Color("fffaf0")
	rest.border_color = Pieces.INK
	rest.border_width_bottom = 3
	rest.set_content_margin_all(8)
	var active := rest.duplicate() as StyleBoxFlat
	active.bg_color = Color("fff0b8")
	active.set_border_width_all(3)
	field.add_theme_stylebox_override("normal", rest)
	field.add_theme_stylebox_override("focus", active)


func _columns(wide: int) -> int:
	return wide if _wide() else int(wide * 0.5)


func _wide() -> bool:
	return size.x > size.y * 1.1


func _reflow() -> void:
	if not is_instance_valid(_page):
		return
	var grid := _page.get_node_or_null("Columns") as GridContainer
	if grid:
		grid.columns = _columns(4)
	grid = _page.get_node_or_null("Answers") as GridContainer
	if grid:
		grid.columns = _columns(2)


func _jump(_value: String, i: int) -> void:
	if i+1 < _entries.size():
		_entries[i+1].grab_focus()
	else:
		_entries[i].release_focus()
		if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
			DisplayServer.virtual_keyboard_hide()


func _focus(field: LineEdit) -> void:
	# A margem do teclado encolhe a rolagem; aqui o campo atual volta à vista.
	if state.stage != "write" or not is_instance_valid(field):
		return
	var scroll := body.get_parent() as ScrollContainer
	# Dois quadros: a margem do teclado refaz a rolagem no primeiro.
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(field) or not field.has_focus():
		return
	var area := scroll.get_global_rect()
	var rect := field.get_global_rect()
	if rect.end.y > area.end.y - 12:
		scroll.scroll_vertical += ceili(rect.end.y - area.end.y + 12)
	elif rect.position.y < area.position.y:
		scroll.scroll_vertical -= ceili(area.position.y - rect.position.y + 12)


## O relógio continua à vista na barra, acima do painel de regras.
func show_rules() -> void:
	if state.stage == "write":
		for field in _entries:
			field.release_focus()
		if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
			DisplayServer.virtual_keyboard_hide()
	super.show_rules()


func _update_clock() -> void:
	top_bar.game_title = local_text("Rodada", "Round", "Ronda") + " %d/3 · %s · %d s" % [state.round, state.letter, _seconds]
	if _clock:
		_clock.show_time(_seconds, _seconds / float(SECONDS))
	if _seconds <= 5:
		_countdown.add_theme_color_override("font_color", Color.SALMON)


func _process(_delta: float) -> void:
	if state.get("stage") != "write":
		return
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		var keyboard := DisplayServer.virtual_keyboard_get_height()
		_reserve_keyboard(maxf(0, keyboard / get_window().get_screen_transform().get_scale().y))
	if Time.get_ticks_msec() >= _deadline:
		_submit()
		return
	var new_seconds := mini(SECONDS, ceili((_deadline - Time.get_ticks_msec()) / 1000.0))
	if new_seconds != _seconds:
		_seconds = new_seconds
		_update_clock()


## O teclado cobre a janela de baixo para cima; a área rolável termina onde ele
## começa.
func _reserve_keyboard(gap: float) -> void:
	if is_equal_approx(gap, _keyboard):
		return
	_keyboard = gap
	_insets()
	for field in _entries:
		if field.has_focus():
			_focus.call_deferred(field)


func _insets() -> void:
	super._insets()
	if _keyboard > 0.0:
		_safe.add_theme_constant_override("margin_bottom", maxi(
			_safe.get_theme_constant("margin_bottom"), ceili(_keyboard) + 8))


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
	var top := UIKit.hbox(16)
	_page.add_child(top)
	var chip := Pieces.LetterChip.new(96)
	chip.letter = state.letter
	top.add_child(chip)
	var titles := UIKit.vbox(0)
	titles.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(titles)
	titles.add_child(_ink(_categories[int(state.category)], 42))
	titles.add_child(_ink("%s  ·  %d/%d" % [local_text("Rodada %d de 3", "Round %d of 3", "Ronda %d de 3") % state.round,
		int(state.category) + 1, _categories.size()], 24, Pieces.PENCIL))
	var hint := local_text("Toquem nas respostas válidas para rejeitar ou aceitar.",
		"Tap valid answers to reject or approve.", "Toquen las respuestas válidas para rechazarlas o aceptarlas.")
	if not state.judge:
		hint = local_text("%s confere as respostas.", "%s reviews the answers.", "%s revisa las respuestas.") % _who(int(state.reviewer))
	_page.add_child(_ink(hint, 26, Pieces.PENCIL))
	var grid := GridContainer.new()
	grid.name = "Answers"
	grid.mouse_filter = MOUSE_FILTER_PASS
	grid.columns = _columns(2)
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 8)
	_page.add_child(grid)
	for i in state.answers.size():
		var row := button("", _act.bind("toggle/%d" % i))
		row.name = "Review%d" % i
		row.custom_minimum_size.y = 92
		row.size_flags_horizontal = SIZE_EXPAND_FILL
		var line := UIKit.hbox(12)
		line.mouse_filter = MOUSE_FILTER_IGNORE
		line.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 8)
		row.add_child(line)
		var mark := Pieces.PenMark.new()
		mark.name = "Mark"
		line.add_child(mark)
		var texts := UIKit.vbox(-4)
		texts.name = "Texts"
		texts.mouse_filter = MOUSE_FILTER_IGNORE
		texts.alignment = BoxContainer.ALIGNMENT_CENTER
		texts.size_flags_horizontal = SIZE_EXPAND_FILL
		line.add_child(texts)
		for id in ["Who", "Word"]:
			var text := _ink("", 23 if id == "Who" else 32, Pieces.PENCIL if id == "Who" else Pieces.INK)
			text.name = id
			text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			text.autowrap_mode = TextServer.AUTOWRAP_OFF
			text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			texts.add_child(text)
		var points := _ink("", 34)
		points.name = "Points"
		points.autowrap_mode = TextServer.AUTOWRAP_OFF
		points.size_flags_horizontal = SIZE_SHRINK_END
		line.add_child(points)
		grid.add_child(row)
		_rows.append(row)
	_update_answers()
	if state.judge:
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
		var row := _rows[i]
		var word: String = answer.word
		if word.is_empty():
			word = local_text("Em branco", "Blank", "En blanco")
		elif not answer.eligible:
			word += " · " + local_text("Inicial diferente de %s", "Must start with %s", "Debe empezar por %s") % state.letter
		elif not answer.approved:
			word += " · " + local_text("Rejeitada", "Rejected", "Rechazada")
		row.accessibility_name = "%s, +%d, %s" % [_who(i), answer.points, word]
		row.disabled = not answer.eligible or not state.judge
		var tone := Pieces.PASS_INK if answer.approved else Pieces.FAIL_INK
		var look := StyleBoxFlat.new()
		look.bg_color = Color("fffaf0") if answer.eligible else Pieces.PAPER.darkened(0.05)
		look.border_color = tone if answer.eligible else Pieces.PENCIL
		look.set_border_width_all(2)
		look.border_width_bottom = 2 if row.disabled else 5
		look.set_corner_radius_all(10)
		for kind in ["normal", "hover", "pressed", "focus", "disabled"]:
			row.add_theme_stylebox_override(kind, look)
		var line := row.get_child(0)
		(line.get_node("Mark") as Pieces.PenMark).kind = 1 if answer.approved else (2 if answer.word else 0)
		(line.get_node("Texts/Who") as Label).text = _who(i)
		var shown := line.get_node("Texts/Word") as Label
		shown.text = word
		shown.add_theme_font_size_override("font_size", 32 if answer.approved else 26)
		shown.add_theme_color_override("font_color", Pieces.INK if answer.approved else Pieces.FAIL_INK if answer.word else Pieces.PENCIL)
		var points := line.get_node("Points") as Label
		points.text = "+%d" % answer.points
		points.add_theme_color_override("font_color", tone if answer.eligible else Pieces.PENCIL)


func _result() -> void:
	# Deitado, título e nome dividem a linha para o botão caber na tela.
	var wide := _wide()
	_page.add_theme_constant_override("separation", 5 if wide else 12)
	var title := local_text("Placar", "Scores", "Puntos")
	var under := local_text("Rodada %d de 3", "Round %d of 3", "Ronda %d de 3") % state.round
	if state.finished:
		var leaders := PackedStringArray()
		for i in state.scores.size():
			if state.scores[i] == state.scores.max():
				leaders.append(_who(i))
		title = local_text("Vitória", "Winner", "Victoria") if leaders.size() == 1 else (
			local_text("Empate", "Tie", "Empate"))
		under = "  •  ".join(leaders)
	if wide:
		_heading(title + "  ·  " + under, 36)
	else:
		_heading(title, 46)
		_page.add_child(_ink(under, 36 if state.finished else 26, Pieces.INK if state.finished else Pieces.PENCIL))
	if int(state.round) == 1:
		_by_round.clear()
	if _by_round.size() < int(state.round):
		_by_round.append(state.bonus.duplicate())
	_table_head(["", "1", "2", "3", "Total"])
	var order := range(state.scores.size())
	order.sort_custom(func(a: int, b: int) -> bool:
		return state.scores[a] > state.scores[b] or (state.scores[a] == state.scores[b] and a < b))
	for i: int in order:
		var row := UIKit.hbox(0)
		row.custom_minimum_size.y = 46 if wide else 66
		_page.add_child(row)
		var leads: bool = state.scores[i] == state.scores.max() and state.scores[i] > 0
		var who := _cell(_who(i), 28, leads)
		who.size_flags_stretch_ratio = 2.2
		row.add_child(who)
		for r in 3:
			var known := r < _by_round.size() and i < _by_round[r].size()
			row.add_child(_cell("+%d" % _by_round[r][i] if known else "", 28, leads))
		row.add_child(_cell(str(int(state.scores[i])), 28 if wide else 36, leads))
	_primary("Next", local_text("Jogar de novo", "Play again", "Jugar de nuevo") if state.finished else (
		local_text("Próxima rodada", "Next round", "Siguiente ronda")), _act.bind("next"))


func _who(index: int) -> String:
	if state.has("names"):
		return people()[index]
	return local_text("Pessoa %d", "Player %d", "Persona %d") % (index + 1)


func _heading(text: String, px: int) -> Label:
	var heading := _ink(text, px, Pieces.FAIL_INK if text == "STOP!" else Pieces.INK)
	_page.add_child(heading)
	if WalletService.animations_enabled():
		heading.modulate.a = 0.0
		heading.create_tween().tween_property(heading, "modulate:a", 1.0, 0.22)
	return heading


## Texto a caneta: sem a sombra que os rótulos levam sobre o feltro.
func _ink(text: String, px := 32, color := Pieces.INK) -> Label:
	var written := label(text, px)
	written.add_theme_color_override("font_color", color)
	written.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	written.add_theme_color_override("font_outline_color", Color.TRANSPARENT)
	return written


func _round_line() -> Label:
	return _ink(local_text("Rodada %d de 3", "Round %d of 3", "Ronda %d de 3") % state.round, 26, Pieces.PENCIL)


func _cell(text: String, px := 28, strong := false) -> PanelContainer:
	var cell := PanelContainer.new()
	var look := StyleBoxFlat.new()
	look.bg_color = Color("ffe9a6") if strong else Color(Pieces.PAPER, 0.75)
	look.border_color = Color(Pieces.PENCIL, 0.7)
	look.set_border_width_all(1)
	look.set_content_margin_all(4)
	cell.add_theme_stylebox_override("panel", look)
	cell.mouse_filter = MOUSE_FILTER_IGNORE
	cell.size_flags_horizontal = SIZE_EXPAND_FILL
	cell.custom_minimum_size.x = 40
	cell.add_child(_ink(text, px))
	return cell


func _table_head(titles: Array) -> void:
	var row := UIKit.hbox(0)
	row.custom_minimum_size.y = 44 if _wide() else 56
	_page.add_child(row)
	for i in titles.size():
		var cell := _cell(titles[i], 24)
		if titles[i] == "":
			cell.size_flags_stretch_ratio = 2.2
		row.add_child(cell)


func _primary(id: String, text: String, action: Callable) -> void:
	var next := button(text, action, true)
	next.name = id
	body.add_child(next)


func _act(action: String) -> void:
	if state.finished:
		restart()
		if net_active():
			return
	elif not play(action):
		return
	WalletService.play_effect("level_up" if state.finished else "click")
	if action.begins_with("toggle/"):
		_update_answers()
	else:
		_render()
