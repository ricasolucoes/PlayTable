extends "res://shared/social/party/PartyScreen.gd"

## Dois dados rolam na bandeja e dizem quanto vale a rodada. Cada pessoa põe
## uma face fechada à frente, e as três viram juntas.
const CUP := preload("res://games/dados_blefe/Cup.gd")
const DIE := preload("res://shared/3d/Dice3D.tscn")
const FELT := Color("17406b")
const HAND := 116.0
const SHEET := 168.0
## Onde cada dado para, com um giro próprio para não parecerem alinhados.
const RESTS := [Vector3(-0.92, 0.62, 0.10), Vector3(0.90, 0.62, -0.12)]
const TURNS := [0.24, -0.20]

var _names: Array[String] = []
var _seats: Array[TableSeat] = []
var _picks: Array = []
var _prize: Prize
var _sheet: Sheet
var _info: Label
var _hand: PanelContainer
var _faces: GridContainer
var _hand_faces: Array = []
var _advance: Button
var _frame: SubViewportContainer
var _arena: SubViewport
var _camera: Camera3D
var _dice: Array[Dice3D] = []
var _shadows: Array[MeshInstance3D] = []
var _rolling := false
## O que cada rodada decidiu, para o placar. O motor só guarda a soma.
var _history: Array = []


## Quanto vale a rodada.
class Prize extends "res://shared/social/truco/TrucoPlates.gd".Plate:
	var title := ""
	var points := 0

	func _draw() -> void:
		draw_style_box(TableStyle.plate(TableStyle.NIGHT, TableStyle.GOLD), Rect2(Vector2.ZERO, size))
		PLATES.Ink.line(self, title, size * Vector2(0.5, 0.24), size.x - 20, maxf(22, size.y * 0.20), TableStyle.MUTED)
		PLATES.Ink.line(self, str(points) if points else "–", size * Vector2(0.5, 0.64), size.x - 20, size.y * 0.52, TableStyle.GOLD)


## A folha de placar: uma linha por pessoa, uma coluna por rodada.
class Sheet extends Control:
	var names: Array = []
	var rounds: Array = []
	var totals: Array = []
	var current := 1

	func _init() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var ink := PLATES.Ink
		draw_style_box(ART.band(), Rect2(Vector2.ZERO, size))
		var row := (size.y - 16.0) / 4.0
		var first := clampf(size.x * 0.20, 84.0, 150.0)
		var last := clampf(size.x * 0.15, 62.0, 110.0)
		var step := (size.x - first - last - 20.0) / 6.0
		var px := clampf(row * 0.70, 20, 28)
		var faint := Color("7a6850")
		draw_rect(Rect2(10 + first + step * (current - 1), 8, step, size.y - 16), Color(TableStyle.AMBER, 0.42))
		for n in 6:
			ink.line(self, str(n + 1), Vector2(10 + first + step * (n + 0.5), 8 + row * 0.5), step, px, faint)
		ink.line(self, "Σ", Vector2(size.x - 10 - last * 0.5, 8 + row * 0.5), last, px, faint)
		for who in names.size():
			var y := 8 + row * (who + 1.5)
			draw_line(Vector2(12, y - row * 0.5), Vector2(size.x - 12, y - row * 0.5), Color(faint, 0.45), 1.0)
			ink.line(self, names[who], Vector2(10 + first * 0.5, y), first - 8, px, ART.PIP)
			for n in rounds.size():
				var x := 10 + first + step * (n + 0.5)
				if rounds[n].winner == who:
					ink.line(self, str(rounds[n].points), Vector2(x, y), step, px + 2, Color("8a2a1c"))
				else:
					ink.line(self, "–", Vector2(x, y), step, px, Color(faint, 0.7))
			ink.line(self, str(int(totals[who])), Vector2(size.x - 10 - last * 0.5, y), last, px + 4, ART.PIP)


func rules() -> String:
	return local_text(
		"Cada pessoa começa com as faces de 1 a 6 e só pode usar cada uma uma vez. A soma dos dados mostra quantos pontos a rodada vale. Os rivais escolhem em segredo antes de você. As três escolhas aparecem juntas. Faces repetidas se anulam e a maior das restantes pontua. Se as três forem iguais, ninguém pontua. Vence a maior soma em seis rodadas.",
		"Each player has faces 1 to 6 to use once each. The sum of the dice determines the round's points. Rivals choose in secret before you act. All faces are revealed together. Repeated faces cancel out and the highest remaining face wins the points. If all match, no one scores. Highest total after six rounds wins.",
		"Cada persona puede usar cada cara del 1 al 6 una vez. La suma de los dados indica los puntos de la ronda. Tus rivales eligen en secreto antes que tú. Se revelan las tres caras a la vez. Las repetidas se anulan y la mayor de las restantes suma los puntos. Si todas son iguales, no puntúa nadie. Gana el total más alto tras seis rondas."
	)


func _start() -> void:
	room.set_felt(TableRoom.FELT_NAVY)
	_names.assign(people())
	_make_board()
	_make_arena()
	var cast := _personas(_names.slice(1))
	for i in 3:
		_seats.append(null if i == 0 else _new_seat(_names[i], cast[i - 1]))
		if i:
			_add(_seats[i])
		_picks.append(_add(ART.DieFace.new()))
	_prize = _add(Prize.new())
	_sheet = _add(Sheet.new())
	_info = _add(_status_plate())
	_hand = PanelContainer.new()
	_hand.add_theme_stylebox_override("panel", ART.band())
	_add(_hand)
	_faces = GridContainer.new()
	_faces.add_theme_constant_override("h_separation", 4)
	_faces.add_theme_constant_override("v_separation", 4)
	_hand.add_child(_faces)
	for n in range(1, 7):
		var choice := button(str(n), _choose.bind(n))
		choice.name = "Face%d" % n
		choice.size_flags_vertical = SIZE_EXPAND_FILL
		_hand_faces.append(ART.dress(choice, n))
		_faces.add_child(UIKit.expandir(choice))
	_advance = button("", _advance_round, true)
	_advance.name = "Next"
	_add(_advance)
	_place()
	_roll()


## Adversários no alto com a face escolhida à frente, bandeja no meio, placar e
## a sua mão embaixo. Deitado, placar e mão vão para a direita.
func _place() -> void:
	if _advance == null or _board.size.x < 1.0:
		return
	var area := _board.size
	var hand: Rect2
	if _is_wide():
		var side := clampf(area.x * 0.40, 390.0, 500.0)
		var left := area.x - side - 18.0
		var chair := clampf(left * 0.20, 118.0, 170.0)
		var tall := minf(area.y * 0.62, chair + 60.0)
		var die := minf(chair * 0.72, area.y - tall - 12.0)
		for i in [1, 2]:
			var x := 0.0 if i == 1 else left - chair
			_sit(_seats[i], Rect2(x, 0, chair, tall))
			put(_picks[i], Rect2(x + (chair - die) * 0.5, tall + 10, die, die))
		put(_prize, Rect2(left * 0.5 - 80, 0, 160, 92))
		put(_frame, Rect2(chair + 8, 98, left - chair * 2 - 16, area.y - 98))
		var x := area.x - side
		_faces.columns = 3
		put(_sheet, Rect2(x, 0, side, SHEET))
		hand = Rect2(x, area.y - 212, side, 212)
		put(_info, Rect2(x, SHEET + (area.y - 212 - SHEET - 72) * 0.5, side, 72))
	else:
		var tall := clampf(area.y * 0.23, 170.0, 250.0)
		var chair := minf(area.x * 0.31, tall)
		var die := clampf(tall * 0.46, 76.0, 108.0)
		for i in [1, 2]:
			_sit(_seats[i], Rect2(0.0 if i == 1 else area.x - chair, 0, chair, tall))
			put(_picks[i], Rect2(chair + 4 if i == 1 else area.x - chair - die - 4, tall - die, die, die))
		put(_prize, Rect2(area.x * 0.5 - 88, 0, 176, minf(104.0, tall - die - 6)))
		_faces.columns = 6
		hand = Rect2(0, area.y - HAND, area.x, HAND)
		put(_info, Rect2(0, hand.position.y - 82, area.x, 72))
		put(_sheet, Rect2(0, _info.position.y - SHEET - GAP, area.x, SHEET))
		put(_frame, Rect2(0, tall + 6, area.x, _sheet.position.y - tall - 14))
	put(_hand, hand)
	var mine := minf(hand.size.y, 124.0)
	put(_picks[0], Rect2(hand.position.x, hand.get_center().y - mine * 0.5, mine, mine))
	# De pé, o centro do botão cai entre duas faces: um toque duplo na face não
	# pode avançar a rodada, e o segundo toque legítimo não pode ser recusado.
	var after := 0.0 if _is_wide() else mine + 12
	put(_advance, Rect2(hand.position.x + mine + 12, hand.get_center().y - 47, hand.size.x - mine - 12 - after, 94))


func _make_arena() -> void:
	_frame = SubViewportContainer.new()
	_frame.stretch = true
	_frame.mouse_filter = MOUSE_FILTER_IGNORE
	_add(_frame)
	_arena = SubViewport.new()
	_arena.transparent_bg = true
	_arena.own_world_3d = true
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		_arena.msaa_3d = Viewport.MSAA_4X
	_frame.add_child(_arena)
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	CUP.light(_arena, _camera, true)
	_camera.look_at_from_position(Vector3(0, 8.4, 4.4), Vector3(0, 0.15, 0.05))
	_arena.size_changed.connect(_fit)
	tray(_arena)
	for i in 2:
		_shadows.append(CUP.shadow(_arena, RESTS[i] * Vector3(1, 0, 1) + Vector3(0.12, 0.02, 0.14), 2.3))
		var pivot := Node3D.new()
		pivot.position = RESTS[i]
		pivot.rotation.y = TURNS[i]
		_arena.add_child(pivot)
		var die: Dice3D = DIE.instantiate()
		die.dice_size = 1.22
		pivot.add_child(die)
		die.mesh_instance.material_override = smooth_ivory()
		_dice.append(die)
	_fit()


## Bandeja de nogueira forrada de feltro, com filete de latão.
static func tray(to: Node) -> void:
	var walnut := MaterialFactory3D.get_wood_walnut()
	var felt := MaterialFactory3D.get_felt_casino(FELT)
	var brass := enamel(Color("d9a24c"))
	CUP.shadow(to, Vector3(0.12, -0.24, 0.30), 7.4).scale.z = 0.72
	_block(to, Vector3(4.5, 0.2, 2.9), Vector3(0, -0.1, 0), felt)
	for side in [-1, 1]:
		_block(to, Vector3(5.1, 0.62, 0.30), Vector3(0, 0.08, side * 1.58), walnut)
		_block(to, Vector3(0.30, 0.62, 3.46), Vector3(side * 2.40, 0.08, 0), walnut)
		_block(to, Vector3(4.62, 0.03, 0.05), Vector3(0, 0.395, side * 1.50), brass)
		_block(to, Vector3(0.05, 0.03, 3.05), Vector3(side * 2.32, 0.395, 0), brass)


static func _block(to: Node, extent: Vector3, at: Vector3, mat: Material) -> void:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = extent
	part.mesh = mesh
	part.material_override = mat
	part.position = at
	to.add_child(part)


func _fit() -> void:
	_camera.size = maxf(3.75, 5.45 * float(_arena.size.y) / maxi(1, _arena.size.x))
	if not _rolling:
		_arena.render_target_update_mode = SubViewport.UPDATE_ONCE


func _redraw(action: String, _mine: bool) -> void:
	if action in ["restart", "next"]:
		_roll()
	elif state.picks != null:
		_reveal()
	elif state.pick != null:
		_wait_for_others()


func _wait_for_others() -> void:
	_hand.hide()
	_show_players()
	_info.text = local_text("Você escolheu %d. Esperando os outros.", "You picked %d. Waiting for the others.",
		"Elegiste %d. Esperando a los demás.") % state.pick


## Os dados desta rodada ainda rolam: a escolha dos outros espera.
func net_busy() -> bool:
	return _rolling


func _roll() -> void:
	_names.assign(people())
	if state.round == 1:
		_history.clear()
	_advance.hide()
	_hand.show()
	for n in 6:
		_faces.get_child(n).disabled = true
	_prize.title = local_text("Rodada %d/6", "Round %d/6", "Ronda %d/6") % state.round
	_prize.points = 0
	_prize.queue_redraw()
	_show_players()
	_rolling = true
	_info.text = local_text("Dados em jogo…", "Rolling…", "Lanzando…")
	if _animated():
		_arena.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		WalletService.play_effect("dice")
		for i in 2:
			_throw(i)
		await _dice[1].roll_finished
	else:
		for i in 2:
			_dice[i].set_value_immediate(state.dice[i])
	_rolling = false
	_arena.render_target_update_mode = SubViewport.UPDATE_ONCE
	_prize.points = int(state.points)
	_prize.pulse()
	_prize.queue_redraw()
	_info.text = local_text("Escolha uma face. Repetidas se anulam.", "Pick a face. Duplicates cancel out.",
		"Elige una cara. Las repetidas se anulan.")
	_show_hand(true)


## O dado entra pelo canto da bandeja, quica e para no lugar dele.
func _throw(i: int) -> void:
	var die := _dice[i]
	var pivot := die.get_parent() as Node3D
	var seconds := 0.74 + i * 0.14
	pivot.position = Vector3(3.4 + i * 0.7, RESTS[i].y + 0.5, 1.7)
	die.roll(state.dice[i], seconds)
	var slide := pivot.create_tween()
	slide.tween_property(pivot, "position", RESTS[i], seconds * 0.92).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_shadows[i].hide()
	slide.tween_callback(_shadows[i].show)


func _show_hand(open: bool) -> void:
	for n in 6:
		var have: bool = state.available[0].has(float(n + 1)) or state.available[0].has(n + 1)
		_faces.get_child(n).disabled = not (have and open)
		_hand_faces[n].faded = not have


func _show_players() -> void:
	_show_hand(false)
	var revealed: bool = state.picks != null
	for i in 3:
		var die: Control = _picks[i]
		die.lit = false
		die.struck = false
		die.secret = not revealed
		die.accessibility_name = ""
		if revealed:
			die.face = int(state.picks[i])
			die.struck = state.picks.count(state.picks[i]) > 1
			die.lit = state.winner == i
			die.accessibility_name = "%s %d" % [_names[i], die.face]
			if die.struck:
				die.accessibility_name = local_text("%d anulada", "%d cancelled", "%d anulada") % state.picks[i]
		elif i == 0:
			die.visible = state.pick != null
			die.secret = false
			if state.pick != null:
				die.face = int(state.pick)
		else:
			die.visible = bool(state.ready[i])
		if revealed:
			die.show()
		if i:
			_seats[i].title = _names[i]
			_seats[i].caption = local_text("%d pontos", "%d points", "%d puntos") % state.score[i]
			_seats[i].winner = false
	_sheet.names = _names
	_sheet.rounds = _history
	_sheet.totals = state.score
	_sheet.current = int(state.round)
	_sheet.queue_redraw()


func _choose(face: int) -> void:
	if not _rolling and play("choose/%d" % face):
		_reveal()


func _reveal() -> void:
	_hand.hide()
	if _history.size() < state.round:
		_history.append({"winner": -1 if state.winner == null else int(state.winner), "points": int(state.points)})
	_show_players()
	WalletService.play_effect("piece_place")
	var best: float = state.score.max()
	for i in 3:
		if _animated():
			_flip(_picks[i], i * 0.07)
		if i:
			_seats[i].react(1 if state.winner == i else (0 if state.winner == null else -1), 0.25)
	_info.text = ""
	for face_value in state.picks:
		var count: int = state.picks.count(face_value)
		if count > 1:
			_info.text = local_text("%d×%d anulados", "%d×%d cancelled", "%d×%d anulados") % [count, face_value] + "  ·  "
			break
	_info.text += (local_text("Sem pontos", "No points", "Sin puntos")
		if state.winner == null else "%s +%d" % [_names[int(state.winner)], state.points])
	if state.finished:
		var leaders := PackedStringArray()
		for i in 3:
			if state.score[i] == best:
				leaders.append(_names[i])
			if i:
				_seats[i].react(1 if state.score[i] == best else -1, 0.25)
		var result := local_text("Vitória final", "Winner", "Victoria final") if leaders.size() == 1 else local_text("Empate final", "Final tie", "Empate final")
		_info.text += "\n%s  ·  %s  ·  %d" % [result, " / ".join(leaders), best]
	_advance.text = local_text("Jogar de novo", "Play again", "Jugar de nuevo") if state.finished else (
		local_text("Próxima rodada", "Next round", "Siguiente ronda"))
	_advance.accessibility_name = _advance.text
	_advance.show()


## A face vira: fecha de lado e abre já com o número.
func _flip(die: Control, delay: float) -> void:
	die.pivot_offset = die.size * 0.5
	var turn := die.create_tween()
	if die != _picks[0]:
		var lit: bool = die.lit
		var struck: bool = die.struck
		die.secret = true
		die.lit = false
		die.struck = false
		turn.tween_property(die, "scale:x", 0.05, 0.13).set_delay(delay)
		turn.tween_callback(func() -> void:
			die.secret = false
			die.lit = lit
			die.struck = struck)
	else:
		die.scale = Vector2.ONE * 0.6
	turn.tween_property(die, "scale", Vector2.ONE, 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _advance_round() -> void:
	if net_active():
		if state.finished:
			restart()
		else:
			play("next")
		return
	if state.finished:
		restart()
	elif not play("next"):
		return
	_roll()
