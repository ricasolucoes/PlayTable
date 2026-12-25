extends "res://shared/social/party/PartyScreen.gd"

const CUP := preload("res://games/dados_blefe/Cup.gd")
var _online := false
var _playing := false
var _pending := false
var _committed := false
var _missing := false
var _saved_status := ""
var _replay_until := 0
var _poll_at := 0
var _due := 0
var _bot_at := 0
var _quantity := 1
var _face := 1
var _total := 0
var _status: Label
var _clock: Label
var _counter: Label
var _bid: Button
var _faces: Array[Button] = []
var _cups := []
var _seats: Array[TableSeat] = []
var _dice_faces: Array = []
var _claim: Claim
var _tray: Panel
var _strip: BoxContainer
var _controls: VBoxContainer
var _controls_rect := Rect2()
## A rodada cuja conferência já foi contada, para não repetir a cena.
var _told := -1
var _network: Node
var _watching := false
var _advance_at := 0


const CONTROLS := 316.0
const CONTROLS_WIDE := 218.0


## A declaração que vale, no centro da mesa. Na conferência vira a conta: o que
## foi declarado de um lado, o que havia do outro.
class Claim extends "res://shared/social/truco/TrucoPlates.gd".Plate:
	var who := ""
	var note := ""
	var there := ""
	var amount := 0
	var face := 0
	var found := -1:
		set(value):
			found = value
			queue_redraw()
	var held := true

	func _draw() -> void:
		var ink := PLATES.Ink
		draw_style_box(TableStyle.plate(TableStyle.NIGHT, TableStyle.GOLD if amount else TableStyle.BRASS, 22), Rect2(Vector2.ZERO, size))
		var middle := size.x * 0.5
		var small := clampf(size.y * 0.17, 22, 28)
		if amount == 0:
			ink.line(self, who, Vector2(middle, size.y * 0.36), size.x - 28, small + 6, TableStyle.CREAM)
			ink.line(self, note, Vector2(middle, size.y * 0.70), size.x - 28, small, TableStyle.MUTED)
			return
		var big := size.y * 0.40
		var y := size.y * 0.55
		ink.line(self, who, Vector2(middle, size.y * 0.17), size.x - 28, small, TableStyle.GOLD)
		if found < 0:
			ink.line(self, "%d ×" % amount, Vector2(middle - big * 0.72, y), size.x * 0.44, big * 1.05, TableStyle.CREAM)
			ART.draw_die(self, Vector2(middle + big * 0.72, y), big, face)
			ink.line(self, note, Vector2(middle, size.y * 0.88), size.x - 28, small * 0.92, TableStyle.MUTED)
			return
		var wing := minf(size.x * 0.32, 150.0)
		ART.draw_die(self, Vector2(middle, y), big, face)
		ink.line(self, str(amount), Vector2(middle - wing, y), wing, big * 1.15, TableStyle.CREAM)
		ink.line(self, str(found), Vector2(middle + wing, y), wing, big * 1.15, TableStyle.GREEN if held else TableStyle.RED)
		var room := minf(wing * 1.25, (middle - wing) * 2.0 - 16.0)
		ink.line(self, note, Vector2(middle - wing, size.y * 0.88), room, small * 0.92, TableStyle.MUTED)
		ink.line(self, there, Vector2(middle + wing, size.y * 0.88), room, small * 0.92, TableStyle.MUTED)

func _columns(left: Control) -> VBoxContainer:
	var row := BoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_PASS
	row.add_theme_constant_override("separation", 20)
	row.size_flags_vertical = SIZE_EXPAND_FILL
	body.add_child(row)
	row.add_child(left)
	var right := UIKit.vbox(14)
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(right)
	var layout := func():
		var wide := size.x >= 960 and size.x > size.y
		row.vertical = not wide
		right.custom_minimum_size.x = 568 if wide else 0
		left.size_flags_horizontal = SIZE_EXPAND_FILL
		left.size_flags_vertical = SIZE_EXPAND_FILL
		left.custom_minimum_size.y = 250 if size.y < 1100 else 420
	resized.connect(layout)
	row.tree_exiting.connect(resized.disconnect.bind(layout))
	layout.call()
	return right


func rules() -> String:
	return local_text(
		"Cada jogador começa com cinco dados. Só você vê os seus. O 1 é uma face comum.\n\nDeclare quantos dados de uma face há, no mínimo, somando todos os copos. Aumente a quantidade ou mantenha a quantidade e escolha uma face maior.\n\nDUVIDO! abre todos os copos. Se a declaração for verdadeira, quem duvidou perde um dado. Se for falsa, perde quem declarou. O perdedor começa a próxima rodada se ainda tiver dados. Vence o último com dados.\n\n" + (
			"Quem sai da sala dá o lugar a um robô." if net_active() else "Online, dois já podem começar. Com seis, a partida inicia sozinha. Após 20 segundos o jogo faz a jogada por você. Ao sair, um robô assume seu lugar. Sem custo em PT."),
		"Each player has five dice. Ones are ordinary. Bid how many dice of one face are under all cups. Raise the quantity or the face at the same quantity. Challenge to reveal all dice. If the bid is true, the challenger loses one die. Otherwise the bidder does. The loser starts the next round if still in. Last player with dice wins. " + (
			"A bot takes the seat of anyone who leaves the room." if net_active() else "Online play starts with 2 to 6 players. Automatic move after 20 seconds. A bot takes over if you leave. No PT required."),
		"Cada persona empieza con cinco dados. El uno no es comodín. Declara cuántos dados de una cara hay como mínimo en total. Sube la cantidad o, a igual cantidad, la cara. Duda para revelar los dados. Si la declaración es cierta, pierde un dado quien dudó. Si no, lo pierde quien declaró. El perdedor empieza la próxima ronda si le quedan dados. Gana la última persona con dados. " + (
			"Un robot ocupa el lugar de quien sale de la sala." if net_active() else "En línea juegan de 2 a 6. Jugada automática a los 20 segundos. Si sales, juega un robot. Sin costo en PT."))


func _start() -> void:
	_network = WalletService.network
	if _network:
		_network.bluff_changed.connect(_received)
		_network.bluff_retrying.connect(_offline)
		_network.connection_lost.connect(_offline)
	# Quem veio de uma sala já tem mesa: não passa pela escolha.
	if net_active():
		_redraw("restart", true)
	else:
		_menu()


## Partida em rede e a que segue sem ela depois que a sala fecha.
func _redraw(action: String, _mine: bool) -> void:
	_watching = false
	_advance_at = 0
	_bot_at = 0
	if action == "restart" or not _playing or state.round != previous.get("round", 0):
		_playing = true
		_table()
	else:
		_update()


func _clear(box: Control) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _menu() -> void:
	_leave()
	_watching = false
	_advance_at = 0
	_playing = false
	_bot_at = 0
	_clear(body)
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	var show := UIKit.vbox(0)
	var demo := CUP.new()
	demo.margin = 1.45
	demo.size_flags_vertical = SIZE_EXPAND_FILL
	show.add_child(demo)
	var row := CUP.new()
	row.custom_minimum_size.y = 116
	show.add_child(row)
	var options := _columns(show)
	demo.shake()
	row.reveal([5, 5, 2, 5, 3], true, 0.2)
	options.add_child(label(local_text("Cinco dados. Um copo por pessoa.", "Five dice. One cup each.", "Cinco dados. Un cubilete cada uno."), 36))
	options.add_child(label(local_text("Aumente a declaração ou desmascare o blefe.", "Raise the claim or call the bluff.", "Sube la declaración o descubre el engaño."), 28))
	var enter := button(local_text("Mesa online  ·  2 a 6", "Online  ·  2 to 6", "En línea  ·  2 a 6"), _join, true)
	enter.name = "Online"
	enter.disabled = not _network
	options.add_child(enter)
	if not _network:
		options.add_child(label(local_text("Sem conexão com as mesas", "Tables offline", "Mesas sin conexión"), 26))
	var practice := button(local_text("Treinar com 2 robôs", "Practice with 2 bots", "Practicar con 2 robots"), _practice)
	practice.name = "Practice"
	options.add_child(practice)


func _practice() -> void:
	_watching = false
	_advance_at = 0
	_bot_at = 0
	restart()
	_playing = true
	_table()


func _join() -> void:
	_online = true
	state = {}
	_waiting()
	_send("join")


func _send(action: String) -> void:
	# A pessoa ainda pode jogar durante uma consulta. Uma vez enviado,
	# o lance só é liberado pela resposta dele próprio.
	if _committed or _replay_until > 0 or (_missing and action != "watch"):
		return
	_committed = action != "watch"
	_pending = true
	_network.bluff(action, state.get("id", 0), state.get("version", 0))


func _received(view: Dictionary) -> void:
	if not _online:
		return
	if view.has("error"):
		_online = false
		_menu()
		body.add_child(label(local_text("Mesa indisponível no momento.", "Table unavailable.", "Mesa no disponible."), 27))
		return
	_pending = false
	_committed = false
	var now := Time.get_ticks_msec()
	_poll_at = now + 450
	if view.is_empty() or view.get("id") != state.get("id", view.get("id")):
		# Uma resposta vazia não deve abandonar o assento nem procurar
		# outra sala. Confirme a ausência com o último id e versão.
		if state.has("id") and not _missing:
			_missing = true
			_offline()
			return
		_online = false
		_menu()
		body.add_child(label(local_text("Mesa encerrada. Escolha outra mesa para jogar.",
			"Table closed. Choose another table to play.", "Mesa cerrada. Elige otra mesa para jugar."), 27))
		return
	_missing = false
	if not _saved_status.is_empty():
		_status.text = _saved_status
		_saved_status = ""
	var previous: int = state.get("version", -1)
	if view.version < previous:
		return
	_due = now + int(view.ms)
	if view.version == previous:
		return
	var replay: Dictionary = view.get("replay", {})
	if not replay.is_empty() and replay.version > previous and replay.id == view.id \
			and replay.round < view.round and view.result == null:
		view = view.duplicate()
		view.erase("replay")
		if view.turn != view.me or view.ms > 4000:
			_display(replay)
			# Guarde já a versão atual para uma saída ou retomada imediata.
			# O replay só ocupa a tela, sem novos comandos nem consultas.
			state = view
			_replay_until = now + 1500
			_clock.text = local_text("Reprise", "Replay", "Repetición")
		else:
			_display(view)
			_status.text += "\n" + _name_of(replay.result[0]) + local_text(
				" perdeu um dado", " lost a die", " perdió un dado")
		return
	_display(view)


func _display(view: Dictionary) -> void:
	var fresh: bool = state.get("round", 0) != view.get("round", 0)
	state = view
	if not state.has("hands"):
		_playing = false
		_waiting()
	elif fresh or not _playing:
		_playing = true
		_table()
	else:
		_update()


func _offline() -> void:
	if _online and is_instance_valid(_status):
		if _saved_status.is_empty():
			_saved_status = _status.text
		_status.text = local_text("Reconectando…", "Reconnecting…", "Reconectando…")


func _leave() -> void:
	if _online and _network:
		_network.bluff("leave", state.get("id", 0))
	_online = false
	_pending = false
	_committed = false
	_replay_until = 0
	_missing = false
	_saved_status = ""


func _exit_tree() -> void:
	super._exit_tree()
	_leave()


func _waiting() -> void:
	_clear(body)
	_status = label(local_text("Procurando mesa…", "Finding table…", "Buscando mesa…"))
	if state.has("players"):
		_status.text = "#%d   ·   %d / 6" % [state.id, state.players]
	body.add_child(_status)
	var demo := CUP.new()
	demo.custom_minimum_size.y = 300
	body.add_child(demo)
	demo.shake()
	if state.get("players", 0) >= 2:
		var start := button(local_text("Começar agora", "Start now", "Empezar"), _send.bind("start"), true)
		start.name = "Start"
		body.add_child(start)
	else:
		body.add_child(label(local_text("Aguardando outra pessoa", "Waiting for another player", "Esperando a otro jugador"), 28))
	body.add_child(button(tr("BTN_BACK"), _menu))


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if _replay_until > 0:
		if now < _replay_until:
			return
		_replay_until = 0
		_table()
	if _online and not _pending and now >= _poll_at and not state.get("over", false):
		_send("watch")
	if not _playing:
		return
	if _online and not state.over:
		_clock.text = "%d s" % ceili(maxi(0, _due - now) / 1000.0)
	if _advance_at > 0 and now >= _advance_at and not rules_panel.is_open():
		_advance_at = 0
		_action("next")
		return
	if _bot_at > 0 and now >= _bot_at:
		_bot_at = 0
		_action("bot")


func _name_of(seat: int) -> String:
	if seat == state.me:
		return local_text("Você", "You", "Tú")
	if state.has("names"):
		return state.names[seat]
	return ("Bot " if state.bots[seat] else "J") + str(seat + 1)


func _table() -> void:
	_clear(body)
	_cups.clear()
	_seats.clear()
	_total = 0
	_told = -1
	body.alignment = BoxContainer.ALIGNMENT_BEGIN
	_make_board()
	var seats: int = state.hands.size()
	var names := []
	for seat in seats:
		_total += int(state.hands[seat].count)
		if seat != state.me:
			names.append(_name_of(seat))
	var cast := _personas(names)
	_tray = Panel.new()
	_tray.mouse_filter = MOUSE_FILTER_IGNORE
	_tray.add_theme_stylebox_override("panel", ART.leather())
	_add(_tray)
	for seat in seats:
		var hand: Dictionary = state.hands[seat]
		if seat == state.me:
			_seats.append(null)
		else:
			_seats.append(_new_seat(_name_of(seat), cast.pop_front()))
			_add(_seats[seat])
		var cup := CUP.new()
		cup.resting = seat == state.me
		_add(cup)
		_cups.append(cup)
	_claim = Claim.new()
	_claim.name = "Claim"
	_add(_claim)
	_status = _status_plate()
	_status.name = "Status"
	_add(_status)
	_clock = UIKit.rotulo("", 26, TableStyle.CREAM)
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_clock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_clock.mouse_filter = MOUSE_FILTER_IGNORE
	_status.add_child(_clock)
	_clock.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_clock.offset_right = -18
	_controls = UIKit.vbox(10)
	_controls.alignment = BoxContainer.ALIGNMENT_END
	_add(_controls)
	_add_balloon()
	_place()
	for seat in seats:
		var hand: Dictionary = state.hands[seat]
		if seat == state.me:
			_cups[seat].reveal(hand.dice, true, 0.25)
		elif hand.count > 0:
			_cups[seat].shake()
		else:
			_cups[seat].reveal([], false)
			_cups[seat].hide()
	WalletService.play_effect("dice")
	_update()


## Quem está em volta fica no alto, a declaração no meio, os seus dados e os
## controles embaixo. Deitado, a declaração fica entre os adversários.
func _place() -> void:
	if _claim == null or not is_instance_valid(_claim) or _cups.is_empty():
		return
	var area := _board.size
	if area.x < 1.0 or area.y < 1.0:
		return
	var others := []
	for seat in _seats.size():
		if seat != state.me:
			others.append(seat)
	var n := others.size()
	if _is_wide():
		var top := area.y - CONTROLS_WIDE - GAP
		var span := clampf(area.x * 0.30, 280.0, 400.0)
		var middle := area.x * 0.5
		if n == 1:
			_chair(others[0], Rect2(0, 0, middle - GAP, top))
			middle = area.x * 0.72
		else:
			var left := ceili(n / 2.0)
			var wing := (area.x - span) * 0.5 - GAP
			for i in n:
				var on_left := i < left
				var many := left if on_left else n - left
				var step := wing / many
				var x := step * i if on_left else area.x - wing + step * (i - left)
				_chair(others[i], Rect2(x + 3, 0, step - 6, top))
		var tall := clampf(top - 78.0, 100.0, 190.0)
		var y := maxf(0.0, (top - tall - 68.0) * 0.6)
		put(_claim, Rect2(middle - span * 0.5, y, span, tall))
		put(_status, Rect2(middle - span * 0.5, y + tall + GAP, span, 58))
		_controls_rect = Rect2(0, area.y - CONTROLS_WIDE, area.x, CONTROLS_WIDE)
		put(_tray, Rect2(0, area.y - 96, area.x - 460, 96))
	else:
		var status_y := area.y - CONTROLS - 70.0
		var tray := clampf(area.y * 0.155, 96.0, 180.0)
		_controls_rect = Rect2(0, area.y - CONTROLS, area.x, CONTROLS)
		put(_status, Rect2(0, status_y, area.x, 60))
		put(_tray, Rect2(0, status_y - tray - GAP, area.x, tray))
		var free := status_y - tray - GAP * 2.0
		var tall := clampf(free * 0.27, 88.0, 150.0)
		var span := minf(area.x, 430.0)
		put(_claim, Rect2((area.x - span) * 0.5, free - tall, span, tall))
		var room_left := free - tall - GAP
		var rows := 2 if n > 3 else 1
		var first := ceili(n / float(rows))
		for i in n:
			var row := int(i >= first)
			var many := first if row == 0 else n - first
			var step := area.x / many
			var deep := room_left / rows
			_chair(others[i], Rect2(step * (i - row * first) + 3, deep * row, step - 6, deep - 4))
	put(_cups[state.me], _tray.get_rect().grow_individual(-10, -4, -10, -6))
	put(_controls, _controls_rect)
	_turn_controls()


## A faixa e a linha de botões acompanham a orientação sem perder a escolha.
func _turn_controls() -> void:
	if not is_instance_valid(_controls):
		return
	var wide := _is_wide()
	for part in _controls.get_children():
		if part.has_meta("aside"):
			part.size_flags_horizontal = SIZE_SHRINK_END if wide else SIZE_FILL
			part.custom_minimum_size.x = 440 if wide else 0
	if is_instance_valid(_strip):
		_strip.vertical = not wide
		_counter.custom_minimum_size.x = 104 if wide else 0
		_say_quantity()
	# O tamanho mínimo da orientação anterior só sai no quadro seguinte.
	await get_tree().process_frame
	if is_instance_valid(_controls) and _controls.is_inside_tree():
		put(_controls, _controls_rect)


## Uma cadeira com o copo à frente, ou ao lado quando a altura é pouca.
func _chair(seat: int, cell: Rect2) -> void:
	var cup: Control = _cups[seat]
	if cell.size.y > cell.size.x * 0.92:
		var tall := minf(cell.size.y, cell.size.x * 1.75)
		cell = Rect2(cell.position + Vector2(0, (cell.size.y - tall) * 0.5), Vector2(cell.size.x, tall))
		var low := tall * 0.40
		_sit(_seats[seat], Rect2(cell.position, Vector2(cell.size.x, tall - low)))
		put(cup, Rect2(cell.position + Vector2(0, tall - low), Vector2(cell.size.x, low)))
	else:
		var tall := minf(cell.size.y, cell.size.x * 0.80)
		cell.position.y += (cell.size.y - tall) * 0.5
		var half := cell.size.x * 0.52
		_sit(_seats[seat], Rect2(cell.position, Vector2(half, tall)))
		put(cup, Rect2(cell.position + Vector2(half, tall * 0.14), Vector2(cell.size.x - half, tall * 0.80)))


func _update() -> void:
	_clear(_controls)
	_faces.clear()
	_dice_faces.clear()
	_show_claim()
	var revealed: bool = state.result != null
	for seat in state.hands.size():
		var hand: Dictionary = state.hands[seat]
		var chair := _seats[seat]
		if chair:
			chair.title = _name_of(seat)
			chair.caption = _dice_left(int(hand.count))
			chair.dimmed = hand.count == 0
			chair.active = state.turn == seat and not revealed
		elif hand.count == 0:
			_cups[seat].hide()
			_tray.hide()
	if revealed:
		_check()
		return
	_balloon.hide()
	if state.turn != state.me:
		_status.text = local_text("Vez de ", "Turn · ", "Turno de ") + _name_of(state.turn)
		# Em rede só o anfitrião toca a máquina, no lugar de quem saiu.
		if not _online and state.bots[state.turn] and (not net_active() or NetworkManager.is_host()):
			_bot_at = Time.get_ticks_msec() + 1250
		if state.hands[state.me].count > 0:
			_build_choices(false)
		return
	_status.text = local_text("Sua vez", "Your turn", "Tu turno")
	_build_choices(true)


func _dice_left(count: int) -> String:
	if count == 0:
		return local_text("Fora", "Out", "Fuera")
	if count == 1:
		return local_text("1 dado", "1 die", "1 dado")
	return local_text("%d dados", "%d dice", "%d dados") % count


func _show_claim() -> void:
	var on_table := local_text("%d dados na mesa", "%d dice in play", "%d dados en la mesa") % _total
	var before := [_claim.amount, _claim.face]
	_claim.found = -1
	_claim.note = on_table
	if state.bid == null:
		_claim.amount = 0
		_claim.who = local_text("Rodada %d", "Round %d", "Ronda %d") % state.round
	else:
		var seat := int(state.bid[2])
		_claim.amount = int(state.bid[0])
		_claim.face = int(state.bid[1])
		_claim.who = local_text("Você declarou", "You claimed", "Declaraste") if seat == state.me \
			else local_text("%s declarou", "%s claimed", "%s declaró") % _name_of(seat)
		if before != [_claim.amount, _claim.face]:
			_claim.pulse()
			if _seats[seat] and state.result == null:
				_seats[seat].play(Kind.CHECK)
	_claim.accessibility_name = "%s %d × %d" % [_claim.who, _claim.amount, _claim.face]
	_claim.queue_redraw()


## DUVIDO!: o balão de quem duvidou, os copos sobem em volta da mesa, os dados
## da face declarada acendem e a conta corre até o total.
func _check() -> void:
	var loser := int(state.result[0])
	var found := int(state.result[1])
	var face := int(state.bid[1])
	var bidder := int(state.bid[2])
	var fresh: bool = _told != state.round
	_told = state.round
	var moving := fresh and _animated()
	var seats: int = state.hands.size()
	var step := minf(0.14, 0.42 / seats)
	var lift := 0.34 if moving else 0.0
	_claim.held = found >= int(state.bid[0])
	_claim.note = local_text("Declarados", "Claimed", "Declarados")
	_claim.there = local_text("Na mesa", "On table", "En la mesa")
	_claim.found = found
	if fresh:
		WalletService.vibrate()
		# Depois de quem declarou só fala o próximo que ainda tem dados.
		var doubter := (bidder + 1) % seats
		while state.hands[doubter].count == 0:
			doubter = (doubter + 1) % seats
		_shout(doubter, moving)
		var order := 0
		for i in seats:
			var seat: int = (doubter + i) % seats
			if state.hands[seat].count == 0:
				continue
			_cups[seat].reveal(state.hands[seat].dice, true, lift + step * order)
			_cups[seat].tell(face, true, lift + step * order + 0.46)
			order += 1
		if moving:
			_claim.found = 0
			var count := _claim.create_tween()
			count.tween_interval(lift + 0.44)
			count.tween_property(_claim, "found", found, 0.10 + step * order).from(0)
			count.tween_callback(_claim.pulse)
		for seat in seats:
			if _seats[seat] and state.hands[seat].count > 0 and seat in [loser, bidder, doubter]:
				_seats[seat].react(-1 if seat == loser else 1, lift + 0.5)
	if _seats[loser]:
		_seats[loser].caption = local_text("Perde 1 dado", "Loses 1 die", "Pierde 1 dado")
	_status.text = _name_of(loser) + local_text(" perde um dado", " loses a die", " pierde un dado")
	_controls.add_child(_tally_band(face))
	if state.over:
		_clock.text = ""
		_status.text = local_text("Vitória de ", "Winner · ", "Victoria de ") + _name_of(state.winner)
		_after_reveal(local_text("Jogar de novo", "Play again", "Jugar de nuevo"),
			restart if net_active() else _menu)
	elif net_active():
		_after_reveal(local_text("Próxima rodada", "Next round", "Siguiente ronda"), _action.bind("next"))
	elif not _online:
		if _watching:
			_advance_at = Time.get_ticks_msec() + 4500
			_controls.add_child(_aside(button(local_text("Novo treino", "New practice", "Nueva práctica"), _practice)))
		elif state.result[0] == state.me and state.hands[state.me].count == 1:
			_status.text = local_text("Você foi eliminado", "You are out", "Has quedado fuera")
			var choices := UIKit.hbox(10)
			_controls.add_child(_aside(choices))
			_after_reveal(local_text("Assistir", "Watch", "Ver partida"), _watch, choices)
			_after_reveal(local_text("Novo treino", "New practice", "Nueva práctica"), _practice, choices)
		else:
			_after_reveal(local_text("Próxima rodada", "Next round", "Siguiente ronda"), _action.bind("next"))


## Deitado, o botão do rodapé divide a linha com a bandeja dos seus dados.
func _aside(part: Control) -> Control:
	part.set_meta("aside", true)
	_turn_controls.call_deferred()
	return part


func _shout(seat: int, moving: bool) -> void:
	var mouth := _tray.get_rect().get_center() - Vector2(0, _tray.size.y * 0.4)
	var at := _status.get_rect().get_center()
	if _is_wide():
		mouth.y = _tray.position.y
		at = mouth - Vector2(0, 80)
	else:
		mouth.y = _tray.get_rect().end.y - 4
	if _seats[seat]:
		var rect := _seats[seat].get_rect()
		mouth = rect.position + rect.size * Vector2(0.5, 0.42)
		at = mouth + Vector2(0, rect.size.y * 0.20 + 40)
	_balloon.say(local_text("DUVIDO!", "I DOUBT IT!", "¡LO DUDO!"), mouth, at, Rect2(Vector2.ZERO, _board.size), moving)
	var gone := _balloon.create_tween()
	gone.tween_interval(1.3)
	gone.tween_callback(_balloon.hide)


## Quantos de cada face havia, com a declarada em destaque.
func _tally_band(claimed: int) -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", ART.band())
	panel.mouse_filter = MOUSE_FILTER_IGNORE
	var counts := UIKit.hbox(4)
	panel.add_child(counts)
	for face in range(1, 7):
		var n := 0
		for hand: Dictionary in state.hands:
			n += hand.dice.count(face)
		var pair := UIKit.vbox(0)
		counts.add_child(UIKit.expandir(pair))
		var die := ART.DieFace.new()
		die.face = face
		die.lit = face == claimed
		die.custom_minimum_size.y = 54 if _is_wide() else 96
		pair.add_child(die)
		var tally := UIKit.rotulo("×%d" % n, 26, ART.PIP if face == claimed else Color("6b5b48"))
		tally.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pair.add_child(tally)
	return panel


## Quantidade e face numa faixa clara, com Declarar e DUVIDO! embaixo. Fora da
## sua vez a faixa fica no lugar, apagada, já com o próximo lance possível.
func _build_choices(mine: bool) -> void:
	_quantity = 1 if state.bid == null else int(state.bid[0]) + int(state.bid[1] == 6)
	_face = 1 if state.bid == null else int(state.bid[1]) % 6 + 1
	_controls.modulate = Color.WHITE if mine else Color(0.62, 0.58, 0.56)
	var wide := _is_wide()
	var actions := UIKit.hbox(10)
	if _quantity <= _total:
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", ART.band())
		panel.mouse_filter = MOUSE_FILTER_IGNORE
		_controls.add_child(panel)
		var strip := BoxContainer.new()
		_strip = strip
		strip.vertical = not wide
		strip.add_theme_constant_override("separation", 8)
		panel.add_child(strip)
		var amount := UIKit.hbox(8)
		strip.add_child(amount)
		var fewer := button("−", _step.bind(-1))
		fewer.accessibility_name = local_text("Diminuir quantidade", "Lower quantity", "Bajar cantidad")
		amount.add_child(fewer)
		_counter = UIKit.rotulo("", 30, ART.PIP)
		_counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_counter.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_counter.size_flags_horizontal = SIZE_EXPAND_FILL
		_counter.custom_minimum_size.x = 104 if wide else 0
		amount.add_child(_counter)
		var more := button("+", _step.bind(1))
		more.accessibility_name = local_text("Aumentar quantidade", "Raise quantity", "Subir cantidad")
		amount.add_child(more)
		for b: Button in [fewer, more]:
			b.custom_minimum_size = Vector2.ONE * UIKit.TOQUE_MIN
			b.add_theme_font_size_override("font_size", 40)
			b.disabled = not mine
		var faces := UIKit.hbox(4)
		faces.size_flags_horizontal = SIZE_EXPAND_FILL
		strip.add_child(faces)
		for face in range(1, 7):
			var b := button(str(face), _select.bind(face))
			b.name = "Face%d" % face
			b.custom_minimum_size = Vector2.ONE * UIKit.TOQUE_MIN
			_dice_faces.append(ART.dress(b, face))
			_faces.append(b)
			faces.add_child(UIKit.expandir(b))
		_bid = button("", _action.bind("bid"), true)
		_bid.name = "Bid"
		actions.add_child(UIKit.expandir(_bid))
		_select(_face)
	var challenge := button(local_text("DUVIDO!", "CHALLENGE!", "¡LO DUDO!"), _action.bind("doubt"))
	challenge.name = "Doubt"
	challenge.disabled = state.bid == null
	challenge.add_theme_font_size_override("font_size", 30)
	challenge.custom_minimum_size.y = 94
	for key in ["normal", "hover", "pressed"]:
		var red := challenge.get_theme_stylebox(key).duplicate() as StyleBoxFlat
		red.bg_color = Color("bd283b") if key == "normal" else Color("a02031")
		red.border_color = Color("ff897a")
		challenge.add_theme_stylebox_override(key, red)
	actions.add_child(UIKit.expandir(challenge))
	_controls.add_child(_aside(actions))
	if not mine:
		for b: Button in _controls.find_children("*", "Button", true, false):
			b.disabled = true


func _watch() -> void:
	_watching = true
	_action("next")


func _after_reveal(text: String, action: Callable, choices: HBoxContainer = null) -> void:
	_controls.modulate = Color.WHITE
	var next := button(text, action, true)
	next.disabled = true
	if choices:
		choices.add_child(UIKit.expandir(next))
	else:
		_controls.add_child(_aside(next))
	var delay := 1.1 if WalletService.animations_enabled() else 0.45
	next.create_tween().tween_interval(delay).finished.connect(next.set_disabled.bind(false))


func _step(delta: int) -> void:
	var low := 1 if state.bid == null else int(state.bid[0]) + int(state.bid[1] == 6)
	_quantity = clampi(_quantity + delta, low, _total)
	_select(_face)


func _select(face: int) -> void:
	if state.bid != null and _quantity == state.bid[0]:
		face = maxi(face, state.bid[1] + 1)
	_face = face
	_say_quantity()
	for i in _faces.size():
		var blocked: bool = state.bid != null and _quantity == state.bid[0] and i + 1 <= state.bid[1]
		_faces[i].disabled = blocked
		_dice_faces[i].faded = blocked
		_dice_faces[i].lit = i + 1 == face
	_bid.text = local_text("Declarar", "Declare", "Declarar") + "   %d × %d" % [_quantity, face]
	_bid.accessibility_name = _bid.text


func _say_quantity() -> void:
	_counter.text = str(_quantity) if _is_wide() else \
		local_text("%d de %d dados", "%d of %d dice", "%d de %d dados") % [_quantity, _total]


func _action(action: String) -> void:
	if action == "bid":
		action = "bid/%d/%d" % [_quantity, _face]
	if _online:
		_send(action)
		return
	var previous: int = state.round
	if play(action):
		if state.round != previous:
			_table()
		else:
			_update()
