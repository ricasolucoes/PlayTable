extends DragPicker3D

## As cartas e os botões das pilhas são duas entradas para a mesma jogada.
## As colunas usam os próprios índices. Os demais alvos têm nomes.
signal move_requested(source: Variant, destination: Variant)

var _buttons := {}
var _tops := {}
var _held: Card3D
var _origin: Vector3


func _ready() -> void:
	super()
	target_tapped.connect(_tap)
	drag_started.connect(_lift)
	drag_moved.connect(_move_card)
	drag_ended.connect(_drop)


func reset() -> void:
	cancel_drag()
	_held = null
	_tops.clear()
	clear_targets()


func pile(id: Variant, base: Vector3, top: Card3D = null) -> void:
	if top:
		_tops[id] = top
	_targets[id] = [top.global_position if top else base]


func _tap(id: Variant) -> void:
	var button: Button = _buttons[id]
	if not button.disabled:
		button.pressed.emit()


func _lift(id: Variant) -> void:
	if not _tops.has(id) or (not id is int and id != "waste"):
		cancel_drag()
		return
	_held = _tops[id]
	_origin = _held.global_position


func _move_card(_from: Variant, _to: Variant, world: Vector3) -> void:
	if _held and world.is_finite():
		_held.global_position = world + Vector3.UP * 0.25


func _drop(source: Variant, destination: Variant) -> void:
	if _held:
		_held.global_position = _origin
		_held = null
	if destination != null and not is_same(destination, source) and destination not in ["stock", "waste"]:
		move_requested.emit(source, destination)
