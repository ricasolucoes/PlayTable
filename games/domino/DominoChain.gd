extends RefCounted

## O caminho da corrente na mesa. A pedra de abertura fica na origem e cada braço
## serpenteia para o seu lado, o direito para perto de quem joga e o esquerdo para
## longe. Pedra assentada nunca muda de lugar: só a câmera se afasta.

const LEN := 0.82
const WID := 0.41
const GAP := 0.02


## `spots` na ordem da corrente (`pos`, `yaw`), `ends` com o centro da meia pedra
## que entra em cada ponta e `box` com tudo, em XZ. `left` é quantas pedras
## entraram pela esquerda desde a abertura.
static func layout(chain: Array[Dictionary], left: int, limit: float) -> Dictionary:
	left = clampi(left, 0, chain.size() - 1)
	var opener := chain[left]
	var half := (WID if opener["a"] == opener["b"] else LEN) * 0.5
	var before := chain.slice(0, left)
	before.reverse()
	var west := _arm(before, half, limit)
	var east := _arm(chain.slice(left + 1), half, limit)
	var spots: Array[Dictionary] = []
	for i in range(before.size() - 1, -1, -1):
		var spot: Dictionary = west["spots"][i]
		spots.append(_spot(-spot["at"], spot["out"]))
	spots.append(_spot(Vector2.ZERO, Vector2(0, 1) if half < LEN * 0.5 else Vector2(1, 0)))
	for spot: Dictionary in east["spots"]:
		spots.append(_spot(spot["at"], spot["out"]))
	var ends := [_flat(-west["next"]), _flat(east["next"])]
	var box := Rect2()
	for spot in spots:
		var along: bool = absf(sin(spot["yaw"])) > 0.5
		var size := Vector2(LEN, WID) if along else Vector2(WID, LEN)
		box = box.merge(Rect2(Vector2(spot["pos"].x, spot["pos"].z) - size * 0.5, size))
	for end: Vector3 in ends:
		box = box.merge(Rect2(Vector2(end.x, end.z) - Vector2.ONE * WID * 0.6, Vector2.ONE * WID * 1.2))
	return {"spots": spots, "ends": ends, "box": box}


## Um braço saindo para +X e dobrando para +Z. O outro é o mesmo, girado meia volta.
## `out` aponta para +Z da malha, a metade `b`: no braço esquerdo quem fica por
## fora é a `a`, e a meia volta já resolve.
static func _arm(tiles: Array, start: float, limit: float) -> Dictionary:
	var spots: Array[Dictionary] = []
	var edge := Vector2(start, 0)
	var way := 1.0
	var turned := false
	for tile: Dictionary in tiles:
		var double: bool = tile["a"] == tile["b"]
		var ahead := Vector2(way, 0)
		if not double and not turned and way * edge.x + GAP + LEN > limit:
			var corner := edge.x + way * (GAP + WID * 0.5)
			spots.append({"at": Vector2(corner, edge.y + (LEN - WID) * 0.5), "out": Vector2(0, 1)})
			edge = Vector2(corner + way * (WID * 0.5 + GAP), edge.y + LEN + GAP)
			way = -way
			turned = true
		elif double and turned:
			# A bucha logo depois da curva atravessa a pedra em pé, não a fileira.
			spots.append({"at": Vector2(edge.x + way * (GAP + WID * 0.5), edge.y), "out": ahead})
			edge.x += way * (GAP + (WID + LEN) * 0.5)
			turned = false
		else:
			var span := WID if double else LEN
			spots.append({"at": edge + ahead * (GAP + span * 0.5), "out": Vector2(0, 1) if double else ahead})
			edge.x += way * (GAP + span)
			turned = false
	return {"spots": spots, "next": edge + Vector2(way * (GAP + WID * 0.5), 0)}


static func _spot(at: Vector2, out: Vector2) -> Dictionary:
	return {"pos": _flat(at), "yaw": atan2(out.x, out.y)}


static func _flat(at: Vector2) -> Vector3:
	return Vector3(at.x, 0, at.y)
