extends "res://shared/social/SocialScreen.gd"

const DIE := preload("res://shared/3d/Dice3D.tscn")
var _names: Array[String] = []
var _title: Label
var _players: HBoxContainer
@onready var _table := BoxContainer.new()
@onready var _actions := UIKit.vbox(14)
var _compact := false
var _arena: SubViewport
var _camera: Camera3D
var _dice: Array[Dice3D] = []
var _info: Label
var _hand: GridContainer
var _advance: Button
var _rolling := false


func rules() -> String:
	return local_text(
		"Cada pessoa começa com as faces de 1 a 6 e só pode usar cada uma uma vez. A soma dos dados mostra quantos pontos a rodada vale. Os rivais escolhem em segredo antes de você. As três escolhas aparecem juntas. Faces repetidas se anulam e a maior das restantes pontua. Se as três forem iguais, ninguém pontua. Vence a maior soma em seis rodadas.",
		"Each player has faces 1 to 6 to use once each. The sum of the dice determines the round's points. Rivals choose in secret before you act. All faces are revealed together. Repeated faces cancel out and the highest remaining face wins the points. If all match, no one scores. Highest total after six rounds wins.",
		"Cada persona puede usar cada cara del 1 al 6 una vez. La suma de los dados indica los puntos de la ronda. Tus rivales eligen en secreto antes que tú. Se revelan las tres caras a la vez. Las repetidas se anulan y la mayor de las restantes suma los puntos. Si todas son iguales, no puntúa nadie. Gana el total más alto tras seis rondas."
	)


func _start() -> void:
	_names = [local_text("Você", "You", "Tú"), "Lia", "Caio"]
	_title = label("", 34)
	body.add_child(_title)
	_players = UIKit.hbox(10)
	body.add_child(_players)
	_table.vertical = true
	_table.size_flags_vertical = SIZE_EXPAND_FILL
	_table.add_theme_constant_override("separation", 14)
	body.add_child(_table)
	_make_arena()
	_actions.custom_minimum_size.y = 312
	_actions.size_flags_vertical = SIZE_SHRINK_END
	_table.add_child(_actions)
	# Keep Next in the instruction area, clear of both rows of previous targets.
	_advance = button("", _advance_round, true)
	_advance.name = "Next"
	_actions.add_child(_advance)
	_info = label("", 32)
	_info.custom_minimum_size.y = 96
	_actions.add_child(_info)
	_hand = GridContainer.new()
	_hand.columns = 3
	_hand.add_theme_constant_override("h_separation", 14)
	_hand.add_theme_constant_override("v_separation", 14)
	_actions.add_child(_hand)
	for n in range(1, 7):
		var choice := button(str(n), _choose.bind(n), true)
		choice.name = "Face%d" % n
		choice.add_theme_font_size_override("font_size", 42)
		_hand.add_child(UIKit.expandir(choice))
	body.get_parent().resized.connect(_layout)
	_layout()
	_roll()


func _layout() -> void:
	var space: Vector2 = body.get_parent().size
	var compact := space.y < 760 and space.x >= 800
	_table.vertical = not compact
	_actions.custom_minimum_size.x = minf(560, space.x * 0.57) if compact else 0.0
	_arena.get_parent().custom_minimum_size.y = 180 if space.y < 900 else 300
	_info.add_theme_font_size_override("font_size", 26 if compact else 32)
	if compact != _compact:
		_compact = compact
		_show_players()


func _make_arena() -> void:
	var frame := SubViewportContainer.new()
	frame.stretch = true
	frame.custom_minimum_size.y = 300
	frame.size_flags_vertical = SIZE_EXPAND_FILL
	frame.mouse_filter = MOUSE_FILTER_IGNORE
	frame.size_flags_horizontal = SIZE_EXPAND_FILL
	_table.add_child(frame)
	_arena = SubViewport.new()
	_arena.transparent_bg = true
	_arena.own_world_3d = true
	_arena.msaa_3d = Viewport.MSAA_2X
	frame.add_child(_arena)
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.position = Vector3(0.0, 7.0, 2.0)
	_arena.add_child(_camera)
	_camera.look_at(Vector3(0, 0.72, 0), Vector3.UP)
	_arena.size_changed.connect(_fit)
	_fit()
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-61, -31, 0)
	light.light_energy = 1.35
	_arena.add_child(light)
	for i in 2:
		var die: Dice3D = DIE.instantiate()
		die.position = Vector3((i - 0.5) * 1.62, 0.55, 0.0)
		die.dice_size = 1.12
		_arena.add_child(die)
		_dice.append(die)


func _fit() -> void:
	_camera.size = maxf(2.20, 3.34 * float(_arena.size.y) / maxi(1, _arena.size.x))
	if not _rolling:
		_arena.render_target_update_mode = SubViewport.UPDATE_ONCE


func _roll() -> void:
	_advance.hide()
	_hand.show()
	for n in 6:
		_hand.get_child(n).disabled = true
	_show_players()
	_rolling = true
	_title.text = local_text("Rodada %d/6", "Round %d/6", "Ronda %d/6") % state.round
	_info.text = local_text("Dados em jogo…", "Rolling…", "Lanzando…")
	_arena.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	if WalletService.animations_enabled():
		WalletService.play_effect("dice")
		for i in 2:
			_dice[i].roll(state.dice[i], 0.68 + i * 0.12)
		await _dice[1].roll_finished
	else:
		for i in 2:
			_dice[i].set_value_immediate(state.dice[i])
	_rolling = false
	_arena.render_target_update_mode = SubViewport.UPDATE_ONCE
	_title.text += local_text("    ·    %d pontos", "    ·    %d points", "    ·    %d puntos") % state.points
	_info.text = local_text("Escolha uma face. Repetidas se anulam.", "Pick a face. Duplicates cancel out.",
		"Elige una cara. Las repetidas se anulan.")
	for n in 6:
		_hand.get_child(n).disabled = not state.available[0].has(n+1)


func _show_players() -> void:
	for child in _players.get_children():
		_players.remove_child(child)
		child.queue_free()
	for i in 3:
		var panel := UIKit.cartao()
		_players.add_child(UIKit.expandir(panel))
		var col := UIKit.vbox(2 if _compact else 8)
		if _compact:
			var style := panel.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
			style.content_margin_top = 6
			style.content_margin_bottom = 6
			panel.add_theme_stylebox_override("panel", style)
		panel.add_child(col)
		var who := label(_names[i], 30)
		who.add_theme_color_override("font_color", UIKit.OURO)
		col.add_child(who)
		col.add_child(label("%d pts" % state.score[i], 28))
		var selected := label("?" if state.picks == null else str(state.picks[i]), 40 if _compact else 52)
		if state.picks != null and state.picks.count(state.picks[i]) > 1:
			selected.accessibility_name = local_text("%d anulada", "%d cancelled", "%d anulada") % state.picks[i]
			var strike := ColorRect.new()
			strike.color = UIKit.TEXTO
			strike.mouse_filter = MOUSE_FILTER_IGNORE
			selected.add_child(strike)
			strike.set_anchors_preset(PRESET_CENTER)
			strike.offset_left = -24
			strike.offset_right = 24
			strike.offset_top = -2
			strike.offset_bottom = 2
		if state.winner == i:
			selected.add_theme_color_override("font_color", UIKit.VERDE)
		col.add_child(selected)
		if state.picks != null and WalletService.animations_enabled():
			selected.modulate.a = 0.0
			selected.create_tween().tween_property(selected, "modulate:a", 1.0, 0.22)


func _choose(face: int) -> void:
	if _rolling or not play("choose/%d" % face):
		return
	_hand.hide()
	_show_players()
	WalletService.play_effect("piece_place")
	_info.text = local_text("Rodada", "Round", "Ronda") + " · "
	for face_value in state.picks:
		var count: int = state.picks.count(face_value)
		if count > 1:
			_info.text += local_text("%d×%d anulados", "%d×%d cancelled", "%d×%d anulados") % [count, face_value] + " · "
			break
	_info.text += (local_text("sem pontos", "no points", "sin puntos")
		if state.winner == null else "%s +%d" % [_names[int(state.winner)], state.points])
	if state.finished:
		var leaders := PackedStringArray()
		for i in 3:
			if state.score[i] == state.score.max():
				leaders.append(_names[i])
		var result := local_text("Vitória final", "Winner", "Victoria final") if leaders.size() == 1 else local_text("Empate final", "Final tie", "Empate final")
		_info.text += "\n%s · %s · %d pts" % [result, " / ".join(leaders), state.score.max()]
	_advance.text = local_text("Jogar de novo", "Play again", "Jugar de nuevo") if state.finished else (
		local_text("Próxima rodada", "Next round", "Siguiente ronda"))
	_advance.accessibility_name = _advance.text
	_advance.show()


func _advance_round() -> void:
	if state.finished:
		restart()
	elif not play("next"):
		return
	_roll()
