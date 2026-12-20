extends "res://shared/social/CardScreen.gd"

var _new_slot := -1
var _transition := ""
var _revealed := false


func _text(value: String) -> String:
	var translated := super._text(value)
	return translated.replace(",5", ".5") if TranslationServer.get_locale().begins_with("en") else translated


func _refresh(action: String) -> void:
	_transition = action
	_revealed = state.rows[0].cards[0].face != "?"
	super._refresh(action)


func _table(parent: Container, width: float, moving: bool) -> void:
	# A soma e o motivo do ponto pertencem à coluna da mão.
	var original := state
	state = state.duplicate()
	state.rows = [original.rows[0]]
	state.message = ""
	super._table(parent, width, moving and (_revealed or _transition != "draw"))
	state = original
	_table_scroll.custom_minimum_size.y = 214 if size.y < 1080 else 282


func _hand(width: float, moving: bool) -> void:
	var status := _controls.get_node("Status") as Label
	var total := _text(state.rows[1].title)
	status.text = _text(state.status) + " · " + total if state.over else total
	status.accessibility_name = status.text
	var hint := local_text("Meta 7,5 · J, Q e K valem 0,5", "Target 7.5 · J, Q and K count as 0.5", "Meta 7,5 · J, Q y K valen 0,5")
	var reason := label(_text(state.message) if _revealed else hint, 25)
	reason.name = "Reason"
	_controls.add_child(reason)
	super._hand(width, moving and _transition != "stand")


func _lineup(parent: VBoxContainer, cards: Array, width: float, limit: float, hand: bool, moving: bool) -> void:
	# Cartas informativas sem alvos de toque cabem em duas fileiras compactas.
	var columns := maxi(1, floori((width + GAP) / (UIKit.TOQUE_MIN + GAP)))
	var lines := ceili(float(cards.size()) / columns)
	if size.y < 1080:
		var budget := 130.0 if hand else (260.0 if _wide else 112.0)
		limit = minf(limit, budget / lines)
	_new_slot = cards.size() - 1 if hand and _transition == "draw" else -1
	super._lineup(parent, cards, width, limit, hand, moving)


func _card(data: Dictionary, width: float, moving: bool, slot: int) -> Control:
	return super._card(data, width, moving and (_new_slot < 0 or slot == _new_slot), slot)


func _input(event: InputEvent) -> void:
	# Descartar já no início mesmo quando a soltura vier após os 300 ms.
	if not _revealed or not (event is InputEventScreenTouch or event is InputEventMouseButton):
		return
	if event.pressed and Time.get_ticks_msec() - int(get_meta(&"last_tap_ms", -300)) < 300:
		var previous: Vector2 = get_meta(&"last_tap_point", Vector2.INF)
		if previous.distance_to(event.position) < JogosTapButton.ZONA_MORTA:
			get_viewport().set_input_as_handled()
