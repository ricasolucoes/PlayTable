extends "res://shared/social/CardScreen.gd"

## Truco Paulista e Mineiro: duas duplas em volta da mesa. A regra é toda do
## motor. Esta tela lê a vista em `TrucoReading`, entrega o que mudou para
## `TrucoTable` animar e cuida da mão e dos botões.

const READING := preload("res://shared/social/truco/TrucoReading.gd")
const TABLE := preload("res://shared/social/truco/TrucoTable.gd")
const CARD := preload("res://shared/social/truco/TrucoCard.gd")
const FOOTER := 112.0
const HAND_LIFT := 12.0

var view: READING
var _table_view: TABLE
var _hand_box: Control
var _action_box: VBoxContainer
var _origin := Transform2D.IDENTITY
var _hand_poses: Array[Transform2D] = []
var _played := -1
var _old_msaa := Viewport.MSAA_DISABLED


## A carta da mão é o próprio alvo. O papel gira dentro dela, sem girar o alvo.
class HandCard extends Button:
	var face: Control

	func drag_preview() -> Control:
		return CARD.new(face.value, size.x)


func _start() -> void:
	_safe.hide()
	# Carta inclinada sem suavização mostra degraus na borda.
	_old_msaa = get_viewport().msaa_2d
	get_viewport().msaa_2d = Viewport.MSAA_4X
	_table_view = TABLE.new()
	_table_view.name = "Table"
	_table_view.phrase = _text
	_table_view.local = local_text
	_hand_box = Control.new()
	_hand_box.name = "Hand"
	_hand_box.mouse_filter = MOUSE_FILTER_IGNORE
	_action_box = UIKit.vbox(GAP)
	_action_box.name = "Actions"
	for part: Control in [_table_view, _hand_box, _action_box]:
		add_child(part)
		move_child(part, top_bar.get_index())
	add_child(_drag)
	_drag.tap_group = self
	_drag.tapped.connect(act)
	_drag.moved.connect(func(_id: Variant, at: Vector2) -> void: _table_view.aiming = _is_on_table(at))
	_drag.dropped.connect(_drop_card)
	_drag.canceled.connect(func() -> void: _table_view.aiming = false)
	resized.connect(_layout)
	top_bar.layout_changed.connect(func(_metrics: MobileHudMetrics) -> void: _layout())
	_refresh("deal")


func _exit_tree() -> void:
	super._exit_tree()
	if _table_view:
		get_viewport().msaa_2d = _old_msaa


# ---------------------------------------------------------------- comandos

func act(action: String) -> bool:
	if action == "restart":
		restart()
		if net_active():
			return true
	elif not play(action):
		return false
	_redraw(action, true)
	return true


func _redraw(action: String, mine: bool) -> void:
	if action == "restart":
		top_bar.mark_win(false)
	if action.begins_with("play/"):
		AudioManager.play_card_flip()
	else:
		AudioManager.play_click()
	# A carta só sai da mão desenhada aqui quando a jogada foi daqui.
	_played = int(action.get_slice("/", 1)) if mine and action.begins_with("play/") else -1
	if _played >= 0 and _played < _hand_poses.size():
		_origin = _hand_poses[_played]
	# Pedido ou resposta de outro aparelho não é fala sua. A mesa descobre de
	# quem foi comparando as vistas.
	_refresh(action if mine or action in ["next", "restart"] else "")


func _is_on_table(at: Vector2) -> bool:
	var here := at - _table_view.global_position
	return Rect2(Vector2.ZERO, _table_view.size).has_point(here) and not _table_view.hand_zone().has_point(here)


## Soltar de volta sobre a mão desiste da jogada.
func _drop_card(action: String, at: Vector2) -> void:
	_table_view.aiming = false
	if rules_panel.is_open() or not _is_on_table(at):
		return
	var i := int(action.get_slice("/", 1))
	if i < _hand_poses.size():
		_hand_poses[i] = Transform2D(0.0, at - _table_view.global_position)
	act(action)


# ---------------------------------------------------------------- composição

func _table_area() -> Rect2:
	_recompute_mobile_hud_metrics()
	var area := mobile_hud_metrics.content_rect
	if not _is_wide(area):
		area.size.y -= FOOTER
	return area


## Deitado, os botões cabem ao lado da mão e o rodapé fica para a mesa.
func _is_wide(area: Rect2) -> bool:
	return area.size.x > area.size.y * 1.15


func _arrange_room() -> void:
	if room == null or not is_inside_tree() or _table_view == null:
		return
	room.room_share = _table_view.room_share()
	room.arrange(_table_area())


## A barra avisa mudança de leiaute mais de uma vez ao abrir. Sem a área mudar,
## refazer a tela só cortaria a distribuição.
func _layout() -> void:
	if _table_view and _table_area() != Rect2(_table_view.position, _table_view.size):
		super._layout()


func _refresh(action: String) -> void:
	if not is_inside_tree() or _table_view == null:
		return
	_drag.cancel()
	var area := _table_area()
	_wide = _is_wide(mobile_hud_metrics.content_rect)
	_table_view.position = area.position
	_table_view.arrange(area.size, _wide)
	_hand_box.position = area.position
	_hand_box.size = area.size
	_arrange_room()
	view = READING.new(state)
	var moving := WalletService.animations_enabled() and action != "resize"
	var wait := _table_view.tell(view, action, _status_line(), _origin, moving)
	_table_view.accessibility_name = "%s. %s. %s" % [_text(state.rows[0].title), _text(view.order_text), _text(state.message)]
	_build_hand(moving, wait)
	_build_actions(area, moving, wait)


## Uma frase por vez, a que importa para decidir agora.
func _status_line() -> String:
	match view.phase:
		READING.Phase.OFFER:
			if state.buttons.is_empty():
				return _text(state.status)
			# O valor já aceito é o que elas levam, inclusive após um novo pedido.
			return "%s  ·  %s" % [_text(state.status), local_text("Se correr, elas ganham %d.",
				"If you fold, they score %d.", "Si te retiras, suman %d.") % view.value]
		READING.Phase.SPECIAL, READING.Phase.END_TRICK, READING.Phase.END_HAND:
			return _text(state.message)
		READING.Phase.PLAY:
			if view.blind or (view.they_took_special() and view.plays.size() + view.tricks.size() < 4):
				return _text(state.message)
	return _text(state.status)


func _clear(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()


func _build_hand(moving: bool, wait: float) -> void:
	_clear(_hand_box)
	var before := _hand_poses.duplicate()
	_hand_poses.clear()
	var width := _table_view.hand_width()
	var count: int = state.hand.size()
	for i in count:
		var data: Dictionary = state.hand[i]
		var pose := _table_view.hand_pose(i, count)
		_hand_poses.append(pose)
		var tile := _hand_tile(data, width)
		tile.name = "Hand_%d" % i
		tile.position = pose.origin - tile.size * 0.5
		_hand_box.add_child(tile)
		var face: Control = CARD.new(data.face, width)
		tile.add_child(face)
		if tile is HandCard:
			tile.face = face
		var rest := Transform2D(pose.get_rotation(), tile.size * 0.5)
		face.place(rest)
		if not moving:
			continue
		var delays := _table_view.hand_delays
		if i < delays.size():
			# Sai do monte fechada e vira ao chegar.
			face.value = "?"
			face.place(Transform2D(0.0, _table_view.stock_pose().origin - tile.position).scaled_local(Vector2.ONE * 0.5))
			face.hide()
			face.fly(face.create_tween(), rest, delays[i], 0.32, 30.0, data.face)
		elif _played >= 0 and before.size() == count + 1:
			var from: Transform2D = before[i if i < _played else i + 1]
			from.origin -= tile.position
			face.place(from)
			face.fly(face.create_tween(), rest, 0.0, 0.20, 0.0)
	_played = -1
	_dim(_hand_box, Color("a39a92") if view.phase == READING.Phase.OFFER else Color.WHITE, moving, wait)


func _hand_tile(data: Dictionary, width: float) -> Control:
	var tile: Control
	if data.has("action"):
		var b := HandCard.new()
		b.button_mask = 0
		_drag.bind_source(b, data.action)
		SOCIAL_UI.connect_action(b, act.bind(data.action))
		b.set_meta("action", data.action)
		var ring := TableStyle.plate(Color.TRANSPARENT, TableStyle.GOLD, 12)
		ring.set_expand_margin_all(6)
		ring.shadow_size = 0
		for key in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(key, StyleBoxEmpty.new())
		b.add_theme_stylebox_override("focus", ring)
		b.mouse_entered.connect(_lift.bind(b, -HAND_LIFT))
		b.mouse_exited.connect(_lift.bind(b, 0.0))
		tile = b
	else:
		tile = Control.new()
		tile.mouse_filter = MOUSE_FILTER_IGNORE
	tile.accessibility_name = data.face if data.face != "?" else local_text("Carta fechada", "Face down", "Boca abajo")
	tile.size = CARD.extent(width)
	return tile


## A carta sob o ponteiro sobe um pouco. Não interrompe a que ainda está voando.
func _lift(tile: HandCard, offset: float) -> void:
	var rest := (tile.size - tile.face.size) * 0.5
	if absf(tile.face.position.x - rest.x) < 1.0 and tile.face.scale.is_equal_approx(Vector2.ONE):
		tile.face.position.y = rest.y + offset


## O que ainda não pode ser decidido aparece apagado até a mesa terminar.
func _dim(part: Control, color: Color, moving: bool, wait: float) -> void:
	# Jogar no meio da animação recomeça a espera: o esmaecimento antigo acendia
	# o botão antes da hora.
	if part.has_meta(&"fade"):
		(part.get_meta(&"fade") as Tween).kill()
	part.modulate = color
	if not moving or wait <= 0.0:
		return
	part.modulate = Color.WHITE if part == _hand_box else Color(1, 1, 1, 0.35)
	var fade := part.create_tween()
	fade.tween_property(part, "modulate", color, 0.15).set_delay(wait)
	part.set_meta(&"fade", fade)


# ---------------------------------------------------------------- botões

func _build_actions(area: Rect2, moving: bool, wait: float) -> void:
	_clear(_action_box)
	var commands: Array = state.buttons.duplicate(true)
	var deciding := view.phase in [READING.Phase.OFFER, READING.Phase.SPECIAL]
	if deciding:
		_order_decision(commands)
	if state.over:
		commands.append({"action": "restart", "label": local_text("Jogar de novo", "Play again", "Jugar otra vez")})
	var zone := _action_zone(area)
	var row: HBoxContainer
	var used := 0.0
	for entry: Dictionary in commands:
		var command: String = entry.action
		var b := button(_text(entry.label), act.bind(command), command == "accept" or not deciding)
		b.name = "Action_" + command.validate_node_name()
		b.set_meta("action", command)
		used = _put(b, zone.size.x, row, used)
		row = b.get_parent() as HBoxContainer
	if commands.is_empty():
		# A outra dupla é quem pode aumentar agora.
		var idle := button(_text("Aumentar"), Callable())
		idle.disabled = true
		_put(idle, zone.size.x, null, 0.0)
	_action_box.alignment = BoxContainer.ALIGNMENT_END
	_action_box.position = zone.position
	_action_box.size = zone.size
	_dim(_action_box, Color.WHITE, moving, wait)


## Correr, aceitar e aumentar, na ordem da mesa de Poker. Na mão especial o
## botão diz quanto vale cada escolha.
func _order_decision(commands: Array) -> void:
	var order := ["fold", "accept", "raise"]
	commands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return order.find(a.action) < order.find(b.action))
	if view.phase != READING.Phase.SPECIAL or commands.size() < 2:
		return
	commands[0].label = local_text("Correr · Elas +%d", "Fold · Them +%d", "Retirarse · Ellas +%d") % view.value
	commands[1].label = local_text("Jogar por %d", "Play for %d", "Jugar por %d") % view.asked


func _put(b: Button, room: float, row: HBoxContainer, used: float) -> float:
	b.custom_minimum_size = Vector2(maxf(b.get_combined_minimum_size().x + 16, UIKit.TOQUE_MIN), UIKit.TOQUE_MIN)
	var needed := b.custom_minimum_size.x
	if row == null or used + needed > room:
		row = UIKit.hbox(GAP)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		_action_box.add_child(row)
		used = 0.0
	row.add_child(UIKit.expandir(b))
	return used + needed + GAP


func _action_zone(area: Rect2) -> Rect2:
	if _wide:
		var hand := _table_view.hand_zone()
		var span := minf(area.size.x - hand.end.x - 32.0, 440.0)
		return Rect2(area.end.x - 16.0 - span, area.end.y - 312.0, span, 300.0)
	var width := minf(area.size.x - 48.0, 760.0)
	# Um botão só não precisa atravessar a tela.
	if state.buttons.size() < 2:
		width = 348.0
	return Rect2(area.position.x + (area.size.x - width) * 0.5, area.end.y + 12.0, width, UIKit.TOQUE_MIN)
