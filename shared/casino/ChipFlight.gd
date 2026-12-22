extends Control

## Fichas em trânsito entre a pilha da pessoa, a área de aposta e a bandeja da
## casa. Só mostra: o valor já foi decidido pela carteira antes do voo.
const Art := preload("res://shared/casino/TableArt.gd")
const TIME := 0.36

var radius := 36.0
var _runs: Array[Dictionary] = []


func _init() -> void:
	name = "ChipFlight"
	mouse_filter = MOUSE_FILTER_IGNORE
	# As fichas passam por cima da mesa e dos botões por um instante.
	set_meta("allow_overlay", true)
	set_process(false)


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)


## `from` e `to` em coordenadas globais.
func send(cents: int, from: Vector2, to: Vector2, delay := 0.0, landed := Callable()) -> void:
	_runs.append({"cents": cents, "from": from, "to": to, "time": -delay, "landed": landed})
	set_process(true)
	queue_redraw()


func clear() -> void:
	_runs.clear()
	set_process(false)
	queue_redraw()


func _process(delta: float) -> void:
	var landed: Array[Callable] = []
	for i in range(_runs.size() - 1, -1, -1):
		_runs[i].time += delta
		if _runs[i].time >= TIME:
			landed.append(_runs[i].landed)
			_runs.remove_at(i)
	set_process(not _runs.is_empty())
	queue_redraw()
	for action in landed:
		if action.is_valid():
			action.call()


func _draw() -> void:
	var local := get_global_transform().affine_inverse()
	for run in _runs:
		if run.time < 0.0:
			continue
		var t := smoothstep(0.0, 1.0, float(run.time) / TIME)
		var at: Vector2 = (local * run.from).lerp(local * run.to, t)
		at.y -= sin(PI * t) * radius * 0.9
		Art.draw_pile(self, at, radius, run.cents)
