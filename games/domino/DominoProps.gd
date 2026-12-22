extends Node3D

## O que fica em volta da corrente: as pedras em pé de cada adversário e o monte.
## A tela diz em que ponto dela cada coisa mora; aqui isso vira lugar na mesa.

const Piece := preload("res://games/domino/DominoPiece.gd")
const PER_LAYER := 7

var racks: Array[Node3D] = []
var pile := Node3D.new()
var _shown: Array = []


func _init() -> void:
	add_child(pile)


## `hands` são as mãos dos adversários; `open` as deita com os pontos à vista.
func show_hands(hands: Array, open: bool) -> void:
	var now := [open, hands.map(func(h: Array) -> int: return h.size())]
	if now == _shown:
		return
	var turning: bool = open and not _shown.is_empty() and not _shown[0]
	_shown = now
	while racks.size() < hands.size():
		racks.append(Node3D.new())
		add_child(racks.back())
	for i in racks.size():
		for old in racks[i].get_children():
			old.free()
		if i >= hands.size():
			continue
		var count: int = hands[i].size()
		for k in count:
			var node := Piece.build(hands[i][k]) if open else Piece.build_back()
			node.position.x = (k - (count - 1) * 0.5) * (Piece.WID + 0.04)
			var rest := 0.0 if open else deg_to_rad(38.0)
			node.rotation.x = rest
			if not open:
				node.position.y = 0.25
			racks[i].add_child(node)
			if turning and not Quality3D.reduced_motion():
				node.rotation.x = deg_to_rad(75.0)
				create_tween().tween_property(node, "rotation:x", rest, 0.32) \
					.set_delay(0.25 + k * 0.05).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


func show_pile(count: int) -> void:
	while pile.get_child_count() > count:
		pile.get_child(-1).free()
	while pile.get_child_count() < count:
		var i := pile.get_child_count()
		var node := Piece.build_back()
		# Desalinho fixo por posição: o monte não se mexe ao perder a de cima.
		node.position = Vector3((i % PER_LAYER - (PER_LAYER - 1) * 0.5) * (Piece.WID + 0.03),
			(i / PER_LAYER) * Piece.THICK, sin(i * 2.4) * 0.025)
		node.rotation.y = sin(i * 5.1) * 0.03
		pile.add_child(node)


## Põe `node` no ponto `at` da mesa com `units` larguras de pedra em `width`.
func seat(node: Node3D, at: Vector3, width: float, units: float) -> void:
	if at.is_finite():
		node.position = at
		node.scale = Vector3.ONE * maxf(0.05, width / (units * (Piece.WID + 0.04)))


## Uma pedra virada para baixo viaja do monte até a mão de alguém.
func deal(to: Vector3, delay: float) -> void:
	if Quality3D.reduced_motion() or not to.is_finite():
		return
	var node := Piece.build_back()
	node.scale = pile.scale
	node.hide()
	add_child(node)
	var from := pile.position + Vector3(0, 0.3, 0)
	var trip := create_tween()
	trip.tween_interval(maxf(delay, 0.001))
	trip.tween_callback(node.show)
	trip.tween_method(func(t: float) -> void:
		node.position = from.lerp(to, t) + Vector3(0, sin(t * PI) * 0.5, 0), 0.0, 1.0, 0.30) \
		.set_trans(Tween.TRANS_SINE)
	trip.tween_callback(node.queue_free)
