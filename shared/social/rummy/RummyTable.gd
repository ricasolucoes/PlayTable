extends Control

## A mesa de Buraco, Cacheta e Pife: adversários, monte, descarte e jogos
## baixados. O que fica na mesa é sempre a vista do motor. A animação conta como
## se chegou ali e pode ser cortada a qualquer momento.

const CARD := preload("res://shared/social/rummy/RummyCard.gd")
const PLATES := preload("res://shared/social/truco/TrucoPlates.gd")
const Kind := TableSeat.Kind
const Persona := TableSeat.Persona
const CAST := {"Yumi": Persona.YUMI, "Léo": Persona.LEO, "Clara": Persona.CLARA, "Raul": Persona.RAUL}
const DEFAULT_CAST := [Persona.NONE, Persona.CLARA, Persona.LEO, Persona.YUMI]
const STEP := 0.52

## Medidas do desenho. O x parte do centro e o y do alto. Assentos: x, pé, lado.
const OPEN_TALL := {
	"extent": Vector2(720, 1180), "room": 0.17,
	"partner": Vector3(0, 200, 156), "side": Vector3(240, 228, 156),
	"score": Rect2(-344, 240, 688, 58),
	"stock": Vector2(-284, 380), "discard": Rect2(-206, 310, 550, 140), "card": 98.0,
	"melds": Rect2(-344, 462, 688, 260),
	"status": Rect2(-344, 730, 688, 88), "hand": Rect2(-344, 836, 688, 246), "actions": Rect2(-344, 1088, 688, 88),
}
const OPEN_WIDE := {
	"extent": Vector2(1280, 620), "room": 0.12,
	"partner": Vector3(0, 172, 134), "side": Vector3(562, 262, 136),
	"score": Rect2(-142, 180, 284, 62),
	"stock": Vector2(-96, 316), "discard": Rect2(-44, 254, 186, 124), "card": 84.0,
	"theirs": Rect2(-486, 70, 332, 298), "ours": Rect2(154, 70, 332, 298),
	"status": Rect2(-10, 402, 638, 88), "hand": Rect2(-628, 374, 600, 240), "actions": Rect2(-10, 508, 638, 88),
}
const CLOSED_TALL := {
	"extent": Vector2(720, 1180), "room": 0.24,
	"score": Rect2(-344, 2, 688, 62),
	"partner": Vector3(0, 292, 208), "side": Vector3(250, 440, 196),
	"stock": Vector2(-88, 552), "discard": Rect2(14, 450, 148, 206), "card": 146.0,
	"vira": Vector2(-226, 552), "wild": Rect2(-344, 622, 176, 44),
	"groups": Rect2(-344, 462, 688, 190),
	"status": Rect2(-344, 672, 688, 88), "hand": Rect2(-344, 778, 688, 302), "actions": Rect2(-344, 1088, 688, 88),
}
const CLOSED_WIDE := {
	"extent": Vector2(1280, 620), "room": 0.26,
	"score": Rect2(-628, 6, 400, 62),
	"partner": Vector3(0, 184, 144), "side": Vector3(506, 354, 200),
	"stock": Vector2(-68, 290), "discard": Rect2(10, 204, 122, 172), "card": 122.0,
	"vira": Vector2(-184, 290), "wild": Rect2(-292, 340, 164, 40),
	"groups": Rect2(-326, 196, 652, 184),
	"status": Rect2(-10, 402, 638, 88), "hand": Rect2(-628, 374, 600, 240), "actions": Rect2(-10, 508, 638, 88),
}


## O placar em colunas: título em cima, número embaixo. Sem número, uma frase.
class Score extends PLATES.Plate:
	var columns: Array = []
	var key := ""

	func show_columns(next: Array) -> void:
		var changed := not key.is_empty() and str(next) != key
		columns = next
		key = str(next)
		queue_redraw()
		if changed:
			pulse()

	func _draw() -> void:
		draw_style_box(TableStyle.plate(), Rect2(Vector2.ZERO, size))
		var span := size.x / maxi(1, columns.size())
		for i in columns.size():
			var entry: Dictionary = columns[i]
			var middle := Vector2(span * (i + 0.5), size.y * 0.5)
			var ink := TableStyle.GOLD if i == 0 else TableStyle.CREAM
			if entry.has("pips"):
				PLATES.Ink.line(self, entry.title, middle - Vector2(0, size.y * 0.18), span - 14, 24, ink)
				for p in 3:
					var at := middle + Vector2((p - 1) * 22, size.y * 0.24)
					draw_circle(at, 7, TableStyle.BRASS, false, 2, true)
					if p < entry.pips:
						draw_circle(at, 6, TableStyle.GOLD, true, -1, true)
			else:
				PLATES.Ink.line(self, entry.title, middle, span - 20, 27, ink)
			if i > 0:
				draw_line(Vector2(span * i, 12), Vector2(span * i, size.y - 12), Color(TableStyle.BRASS, 0.5), 2)


## Cartas fechadas na mão de quem está sentado.
class Fan extends Control:
	var count := 0:
		set(next):
			count = next
			queue_redraw()
	var card := 30.0

	func _init() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var shown := mini(count, 11)
		for i in shown:
			var side := (i - (shown - 1) * 0.5) / maxf(1.0, (shown - 1) * 0.5)
			var spread := minf(1.0, shown / 8.0)
			draw_set_transform(Vector2(side * card * 1.25, side * side * card * 0.30) * spread, side * 0.42 * spread)
			CARD.paint(self, Rect2(CARD.extent(card) * -0.5, CARD.extent(card)), "?")


var phrase: Callable
var local: Callable
var open := false
var wide := false
var state: Dictionary = {}
## Em quantos segundos a última jogada termina de aparecer.
var length := 0.0
## Alvo de soltura sob o dedo.
var aimed := "":
	set(next):
		if aimed != next:
			aimed = next
			queue_redraw()

var _l: Dictionary = CLOSED_TALL
var _s := 1.0
var _spread := 1.0
var _fall := 1.0
var _tween: Tween
var _glance := 0
var _seats: Array = [null]
var _fans: Array = [null]
var _score := Score.new()
var _cards := Control.new()
var _pile: Array = []
## Cada jogo baixado: chave, retângulo, comando de soltura, cartas e legenda.
var _runs: Array[Dictionary] = []
var _tags := Control.new()
var _zones: Array[Rect2] = []


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	for i in range(1, 4):
		var seat := TableSeat.new()
		seat.persona = DEFAULT_CAST[i]
		_seats.append(seat)
		add_child(seat)
	for i in range(1, 4):
		_fans.append(Fan.new())
		add_child(_fans[i])
	_score.name = "Score"
	add_child(_score)
	for layer: Control in [_cards, _tags]:
		layer.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(layer)
	_tags.draw.connect(_draw_tags)


func _ready() -> void:
	# Enquanto você pensa, um adversário de cada vez olha a mesa.
	var watch := Timer.new()
	watch.wait_time = 3.1
	watch.autostart = true
	watch.timeout.connect(_look_around)
	add_child(watch)


func _look_around() -> void:
	if state.get("turn") != 0 or busy() or Quality3D.reduced_motion() or not is_visible_in_tree():
		return
	_glance = _glance % 3 + 1
	if not _seats[_glance].motion.moving():
		_seats[_glance].play(Kind.WATCH)


# ---------------------------------------------------------------- medidas

func arrange(extent: Vector2, is_wide: bool) -> void:
	size = extent
	wide = is_wide
	_l = (OPEN_WIDE if wide else OPEN_TALL) if open else (CLOSED_WIDE if wide else CLOSED_TALL)
	var base: Vector2 = _l.extent
	_spread = extent.x / base.x
	_fall = extent.y / base.y
	_s = clampf(minf(_spread, _fall), 0.55, 1.5)


func room_share() -> float:
	return _l.room


func zone(part: String) -> Rect2:
	var r: Rect2 = _l[part]
	var place := Rect2(size.x * 0.5 + r.position.x * _spread, r.position.y * _fall, r.size.x * _spread, r.size.y * _fall)
	if wide and part in ["hand", "status", "actions"]:
		# Seis alvos de toque por fileira valem mais que a proporção do desenho.
		var hand_end := size.x * 0.5 - 628 * _spread + maxf(600 * _spread, UIKit.TOQUE_MIN * 6 + 14)
		if part == "hand":
			place.size.x = hand_end - place.position.x
		else:
			place = Rect2(hand_end + 14, place.position.y, size.x - hand_end - 26, place.size.y)
	if part in ["status", "actions"]:
		place.size.y = UIKit.TOQUE_MIN
	return place


func _point(at: Vector2) -> Vector2:
	return Vector2(size.x * 0.5 + at.x * _spread, at.y * _fall)


func card_width() -> float:
	return _l.card * _s


func stock_pose() -> Transform2D:
	return Transform2D(0.0, _point(_l.stock))


func stock_rect() -> Rect2:
	return _around(stock_pose().origin)


func _around(center: Vector2) -> Rect2:
	var extent := CARD.extent(card_width())
	return Rect2(center - extent * 0.5, extent)


## Todo o descarte aberto, para tocar e para soltar.
func discard_rect() -> Rect2:
	if not open:
		return _around(zone("discard").get_center())
	var count: int = maxi(1, state.rows[0].cards.size())
	if _pile_scale(count) < 1.0:
		return zone("discard")
	return _around(_pile_pose(0, count).origin).merge(_around(_pile_pose(count - 1, count).origin))


## Lixo grande vai para duas fileiras de cartas menores, senão os índices somem.
func _pile_scale(count: int) -> float:
	return 0.66 if open and count * card_width() * 0.30 > zone("discard").size.x - card_width() else 1.0


func _pile_pose(i: int, count: int) -> Transform2D:
	var place := zone("discard")
	if not open:
		return Transform2D(0.04, place.get_center())
	var shrink := _pile_scale(count)
	if shrink < 1.0:
		var columns := ceili(count * 0.5)
		var small := card_width() * shrink
		var gap := minf(small * 0.46, (place.size.x - small) / maxi(1, columns - 1))
		var line := floori(float(i) / columns)
		return Transform2D(0.0, Vector2(place.position.x + small * 0.5 + (i % columns) * gap,
			place.get_center().y + (line - 0.5) * minf(small * CARD.RATIO, place.size.y - small * CARD.RATIO)))
	var w := card_width()
	var step := minf(w * 0.46, (place.size.x - w) / maxi(1, count - 1))
	return Transform2D(0.0, Vector2(place.position.x + w * 0.5 + i * step, place.get_center().y))


## Quem olha para a direita senta à esquerda, para que todos olhem para a mesa.
func _place(seat: int) -> int:
	if _seats[1].persona in [Persona.YUMI, Persona.LEO]:
		return (4 - seat) % 4
	return seat


func _sit(seat: int) -> void:
	var place := _place(seat)
	var spec: Vector3 = _l.partner if place == 2 else _l.side
	var side := spec.z * _s
	var chair: TableSeat = _seats[seat]
	chair.custom_minimum_size = Vector2.ZERO
	chair.size = Vector2(side, side + TableSeat.PLATE * 0.62)
	chair.position = _point(Vector2(spec.x * [0, 1, 0, -1][place], spec.y)) - Vector2(side * 0.5, chair.size.y)
	var width := side * 0.19
	_fans[seat].card = width
	_fans[seat].position = chair.position + Vector2(side * [0.0, 0.26, 0.74, 0.74][place],
		chair.size.y - TableSeat.PLATE - width * CARD.RATIO * 0.5 - width * 0.5)
	_fans[seat].queue_redraw()


func seat_point(seat: int) -> Vector2:
	if seat == 0:
		return zone("hand").get_center()
	return _fans[seat].position


# ---------------------------------------------------------------- estado final

func busy() -> bool:
	return _tween != null and _tween.is_valid()


## Corta a animação em curso e põe tudo no lugar.
func settle() -> void:
	if busy():
		_tween.kill()
	_tween = null


func _lay(face: String, width: float, at: Transform2D) -> Control:
	var card := CARD.new(face, width)
	card.place(at)
	_cards.add_child(card)
	return card


func ended() -> bool:
	return state.get("turn") == null


func _rebuild() -> void:
	for child in _cards.get_children():
		_cards.remove_child(child)
		child.queue_free()
	_pile.clear()
	_runs.clear()
	_zones.clear()
	for i in range(1, 4):
		var chair: TableSeat = _seats[i]
		var count := int(state.counts[i])
		chair.persona = CAST.get(state.names[i], DEFAULT_CAST[i])
		chair.title = state.names[i]
		chair.caption = local.call("%d cartas", "%d cards", "%d cartas") % count if count != 1 \
			else local.call("1 carta", "1 card", "1 carta")
		chair.active = state.get("turn") == i
		_fans[i].count = count
	for i in range(1, 4):
		_sit(i)
	_score.fit(zone("score"))
	_score.show_columns(_score_columns())
	if open:
		_build_piles()
		_build_open_runs()
	elif state.rows.size() > 1:
		_build_groups()
	else:
		_build_piles()
	queue_redraw()
	_tags.queue_redraw()


func _score_columns() -> Array:
	var lines: PackedStringArray = state.score.split("\n")
	if open:
		var list := []
		for i in 2:
			var parts := lines[i].split(" • ")
			var side: String = phrase.call(["Nós", "Rivais"][i])
			list.append({"title": "%s  %d" % [side, int(parts[1])] if wide else "%s  %d  ·  %s" % [side, int(parts[1]), phrase.call(parts[2])]})
		return list
	if lines.size() < 2:
		return [{"title": phrase.call(state.score.get_slice("   |   ", 1))}]
	var players := []
	for entry in lines[0].split(" • "):
		var at := entry.rfind(" ")
		players.append({"title": phrase.call(entry.left(at)), "pips": int(entry.substr(at + 1))})
	return players


func stock_count() -> int:
	return int(_count_in(state))


static func _count_in(view: Dictionary) -> int:
	return int(view.rows[0].title.trim_prefix("Monte ").get_slice(" ", 0))


func _build_piles() -> void:
	var w := card_width()
	if _l.has("vira") and state.score.contains("Vira "):
		var face: String = state.score.get_slice("Vira ", 1).get_slice(" ", 0)
		_lay(face, w * 0.80, Transform2D(-0.10, _point(_l.vira)))
	for i in mini(4, ceili(stock_count() / 12.0)):
		_lay("?", w, stock_pose().translated(Vector2(-i, -i * 3.0) * _s))
	var cards: Array = state.rows[0].cards
	for i in cards.size():
		_pile.append(_lay(cards[i].face, w * _pile_scale(cards.size()), _pile_pose(i, cards.size())))


func _key(row: Dictionary) -> String:
	return row.title.get_slice(" •", 0)


func _build_open_runs() -> void:
	var ours: Array = []
	var theirs: Array = []
	for row: Dictionary in state.rows.slice(1):
		(ours if row.title.begins_with("Nós") else theirs).append(row)
	var caption := 24.0
	var width := 84.0 * _s
	if wide:
		_zones.assign([zone("theirs"), zone("ours")])
		while width > 24.0 and maxf(_tall(theirs, width, _zones[0].size.x), _tall(ours, width, _zones[1].size.x)) > _zones[0].size.y - caption:
			width -= 2.0
	else:
		var all := zone("melds")
		var free := all.size.y - caption * 2.0 - 10.0
		while width > 24.0 and _tall(theirs, width, all.size.x) + _tall(ours, width, all.size.x) > free:
			width -= 2.0
		var rest := free - _tall(theirs, width, all.size.x) - _tall(ours, width, all.size.x)
		var first := _tall(theirs, width, all.size.x) + rest * 0.5 + caption
		_zones.assign([Rect2(all.position, Vector2(all.size.x, first)),
			Rect2(all.position + Vector2(0, first + 10), Vector2(all.size.x, all.size.y - first - 10))])
	_flow(theirs, width, _zones[0], caption)
	_flow(ours, width, _zones[1], caption)


func _run_width(row: Dictionary, w: float) -> float:
	return w * (1.0 + (row.cards.size() - 1) * 0.42)


## Quebra os jogos em fileiras. Devolve os índices de cada uma.
func _lines(rows: Array, w: float, room: float) -> Array:
	var lines := []
	var used := INF
	for i in rows.size():
		var need := _run_width(rows[i], w) + 14.0
		if used + need > room:
			lines.append([])
			used = 6.0
		lines[-1].append(i)
		used += need
	return lines


func _tall(rows: Array, w: float, room: float) -> float:
	for row in rows:
		if _run_width(row, w) + 20.0 > room:
			return INF
	return _lines(rows, w, room).size() * (w * CARD.RATIO + 12.0)


func _flow(rows: Array, w: float, place: Rect2, caption: float) -> void:
	var y := place.position.y + caption
	for line: Array in _lines(rows, w, place.size.x):
		var x := place.position.x + 10.0
		for i: int in line:
			var row: Dictionary = rows[i]
			_add_run(row, w, Vector2(x, y), 0.42)
			x += _run_width(row, w) + 14.0
		y += w * CARD.RATIO + 12.0


func _add_run(row: Dictionary, w: float, at: Vector2, step: float) -> void:
	var cards := []
	for i in row.cards.size():
		cards.append(_lay(row.cards[i].face, w, Transform2D(0.0, at + CARD.extent(w) * 0.5 + Vector2(i * w * step, 0))))
	var info: String = row.title.get_slice("• ", 1)
	_runs.append({"key": _key(row), "row": row, "cards": cards, "action": row.get("drop_action", ""),
		"rect": Rect2(at, Vector2(w * (1.0 + (row.cards.size() - 1) * step), w * CARD.RATIO)),
		"number": _key(row).get_slice(" ", 1), "bonus": "+" + info.get_slice("+", 1) if info.contains("+") else ""})


## A batida abre as trincas no centro, no lugar do monte.
func _build_groups() -> void:
	var place := zone("groups")
	var groups: Array = state.rows.slice(1)
	var units := 0.0
	for group: Dictionary in groups:
		units += 1.0 + (group.cards.size() - 1) * 0.5
	var w := minf((place.size.x - 24.0 * (groups.size() - 1)) / units, place.size.y / CARD.RATIO)
	var x := place.get_center().x - (units * w + 24.0 * (groups.size() - 1)) * 0.5
	for group: Dictionary in groups:
		var row := group.duplicate(true)
		# O motor ordena o ás primeiro também na sequência alta.
		var faces: Array = row.cards.map(func(c: Dictionary) -> String: return c.face.left(-1))
		if faces[0] == "A" and "K" in faces and not "2" in faces:
			row.cards.append(row.cards.pop_front())
		_add_run(row, w, Vector2(x, place.get_center().y - w * CARD.RATIO * 0.5), 0.5)
		x += w * (1.0 + (row.cards.size() - 1) * 0.5) + 24.0


# ---------------------------------------------------------------- desenho

func _draw() -> void:
	if state.is_empty():
		return
	var line := StyleBoxFlat.new()
	line.draw_center = false
	line.border_color = Color(TableStyle.GOLD, 0.30)
	line.set_border_width_all(2)
	line.set_corner_radius_all(12)
	if open:
		for i in _zones.size():
			line.border_color = Color(TableStyle.GOLD, 0.9 if i == 1 and aimed == "lay" else 0.30)
			draw_style_box(line, _zones[i])
			var title: String = phrase.call(["Rivais", "Nós"][i])
			if wide:
				title += "  ·  " + phrase.call(state.score.split("\n")[1 - i].split(" • ")[2])
			PLATES.Ink.line(self, title, _zones[i].position + Vector2(_zones[i].size.x * 0.5, 15), _zones[i].size.x - 20, 22, Color(TableStyle.CREAM, 0.75))
	if open or state.rows.size() == 1:
		line.border_color = Color(TableStyle.GOLD, 0.30)
		for rect: Rect2 in [stock_rect(), _around(_pile_pose(0, 1).origin)]:
			draw_style_box(line, rect.grow(5))


func _draw_tags() -> void:
	if state.is_empty():
		return
	if open or state.rows.size() == 1:
		var rect := stock_rect()
		_tag(str(stock_count()), Rect2(rect.get_center().x - 32, rect.end.y - 46, 64, 36), TableStyle.CREAM, 26)
		if aimed == "discard":
			_ring(discard_rect())
	if _l.has("wild") and state.rows.size() == 1 and state.score.contains("Curinga "):
		var text: String = phrase.call("Curinga " + state.score.get_slice("Curinga ", 1))
		_tag(text, zone("wild"), TableStyle.GOLD, 26)
	for run in _runs:
		if open:
			var rect: Rect2 = run.rect
			var full: String = run.number + ("  " + run.bonus if run.bonus else "")
			var width := 34.0 + (66.0 if run.bonus else 0.0)
			_tag(full, Rect2(rect.end.x - width + 6, rect.end.y - 22, width, 28), TableStyle.GOLD if run.bonus else TableStyle.CREAM, 20)
		if aimed != "" and aimed == run.action:
			_ring(run.rect)


func _tag(text: String, rect: Rect2, ink: Color, px: int) -> void:
	_tags.draw_style_box(TableStyle.plate(TableStyle.NIGHT, TableStyle.BRASS, 9), rect)
	PLATES.Ink.line(_tags, text, rect.get_center(), rect.size.x - 8, px, ink)


func _ring(rect: Rect2) -> void:
	var ring := TableStyle.plate(Color.TRANSPARENT, TableStyle.GOLD, 12)
	ring.set_border_width_all(5)
	ring.shadow_size = 0
	_tags.draw_style_box(ring, rect.grow(8))


## Comando do lugar sob o ponto, em coordenadas da mesa.
func target_at(at: Vector2) -> String:
	for run in _runs:
		if run.rect.grow(6).has_point(at):
			return run.action
	if (open or state.rows.size() == 1) and discard_rect().grow(16).has_point(at):
		return "discard"
	if _zones.size() > 1 and _zones[1].has_point(at):
		return "lay"
	return ""


func aim(command: String) -> void:
	aimed = command
	_tags.queue_redraw()


# ---------------------------------------------------------------- animação

## Os descartes contados na frase do motor, em ordem.
static func discards(view: Dictionary) -> Array:
	var list := []
	if view.is_empty():
		return list
	var pieces: PackedStringArray = view.message.split(" descartou ")
	for i in range(1, pieces.size()):
		var seat := 0
		for s in range(1, 4):
			if pieces[i - 1].ends_with(view.names[s]):
				seat = s
		list.append({"seat": seat, "face": pieces[i].get_slice(".", 0)})
	return list


## Mostra a vista nova. `origins` traz as faces que saíram da sua mão e de onde.
func tell(next: Dictionary, before: Dictionary, action: String, origins: Dictionary, moving: bool) -> void:
	settle()
	length = 0.0
	state = next
	_rebuild()
	var fresh := before.is_empty() or action in ["deal", "restart", "next"]
	if moving:
		_tween = create_tween().set_parallel()
		_tell_turns({} if fresh else before, origins)
		if length > 0.0:
			_tween.tween_callback(func() -> void: _rebuild.call_deferred()).set_delay(length + 0.05)
		else:
			_tween.kill()
			_tween = null
	if ended() and (fresh or before.get("turn") != null):
		if busy():
			_tween.tween_callback(_react).set_delay(length)
		else:
			_react()


func winner() -> int:
	if state.status.contains(" bateu com"):
		for i in range(1, 4):
			if state.status.contains(state.names[i] + " bateu com"):
				return i
		return 0
	return -1


func _react() -> void:
	var best := winner()
	for i in range(1, 4):
		var outcome := 0
		if open:
			outcome = 0 if state.get("draw", false) else (1 if state.get("won") == (i == 2) else -1)
		elif best >= 0:
			outcome = 1 if i == best else -1
		_seats[i].react(outcome)


func _tell_turns(before: Dictionary, origins: Dictionary) -> void:
	var news := discards(state)
	var actor := 0
	if not before.is_empty():
		var old := discards(before)
		if news.size() >= old.size() and news.slice(0, old.size()) == old:
			news = news.slice(old.size())
		actor = int(before.turn) if before.get("turn") != null else 0
	var pile_faces: Array = state.rows[0].cards.map(func(c: Dictionary) -> String: return c.face)
	var old_pile: Array = [] if before.is_empty() else before.rows[0].cards.map(func(c: Dictionary) -> String: return c.face)
	var drawn := 0 if before.is_empty() else _count_in(before) - stock_count()
	var bots := news.filter(func(d: Dictionary) -> bool: return d.seat != actor).size()
	var w := card_width()
	var t := 0.0
	# Quem pegou o lixo no caminho: a pilha atual começa no descarte dessa pessoa.
	var taker := -1
	if open and not news.is_empty() and not before.is_empty() and pile_faces.size() < old_pile.size() + news.size():
		taker = news.size() - pile_faces.size()
	var loose: Array = []
	if not old_pile.is_empty() and (taker >= 0 or not open) and not news.is_empty():
		for i in old_pile.size():
			loose.append(_ghost(old_pile[i], w, _pile_pose(i, old_pile.size())))
	var landing := pile_faces.size() - news.size()
	for i in news.size():
		var seat: int = news[i].seat
		if seat != actor or before.is_empty():
			_tween.tween_callback(_wake.bind(seat)).set_delay(t)
			if taker == i:
				for card: Control in loose:
					card.fly(_tween, Transform2D(0.0, seat_point(seat)).scaled_local(Vector2.ONE * 0.4), t, 0.24)
					_tween.tween_callback(card.hide).set_delay(t + 0.25)
				loose.clear()
			elif drawn == bots:
				_deal_to(seat, t)
			t += 0.26
		var goal := _pile_pose(maxi(0, landing + i), maxi(1, pile_faces.size()))
		var card: Control
		if landing + i >= 0 and landing + i < _pile.size():
			card = _pile[landing + i]
		elif not open and i == news.size() - 1 and not _pile.is_empty():
			card = _pile[-1]
		else:
			card = _ghost(news[i].face, w, goal)
			loose.append(card)
		_send(card, news[i].face, seat, origins, goal, t)
		t += 0.24
		length = t
	_tell_runs(before, origins, actor, news)
	if news.is_empty() and not before.is_empty() and actor != 0:
		if _count_in(before) > stock_count():
			_deal_to(actor, 0.0)
			length = maxf(length, 0.26)
		elif not old_pile.is_empty() and pile_faces.size() < old_pile.size():
			var top := _ghost(old_pile[-1], w, _pile_pose(old_pile.size() - 1, old_pile.size()))
			top.fly(_tween, Transform2D(0.0, seat_point(actor)).scaled_local(Vector2.ONE * 0.4), 0.0, 0.26)
			length = maxf(length, 0.28)
	if length > 0.0:
		_tween.tween_callback(_wake.bind(-1)).set_delay(length)


func _ghost(face: String, w: float, at: Transform2D) -> Control:
	return _lay(face, w, at)


## Carta fechada do monte até a mão de quem comprou.
func _deal_to(seat: int, at: float) -> void:
	var card := _ghost("?", card_width(), stock_pose())
	card.hide()
	card.fly(_tween, Transform2D(0.0, seat_point(seat)).scaled_local(Vector2.ONE * 0.4), at, 0.24)
	_tween.tween_callback(card.hide).set_delay(at + 0.25)


func _send(card: Control, face: String, seat: int, origins: Dictionary, goal: Transform2D, at: float) -> void:
	card.hide()
	card.move_to_front()
	if origins.has(face):
		card.place(origins[face])
		card.fly(_tween, goal, at, 0.24)
		return
	card.value = "?"
	card.place(Transform2D(0.0, seat_point(seat)).scaled_local(Vector2.ONE * 0.4))
	card.fly(_tween, goal, at, 0.24, 26.0, face)


func _wake(seat: int) -> void:
	for i in range(1, 4):
		_seats[i].active = i == seat or (seat < 0 and state.get("turn") == i)


## As cartas novas dos jogos baixados saem da mão de quem as tinha. Quando as
## contagens não dizem qual dos dois rivais baixou, elas só aparecem no lugar.
func _tell_runs(before: Dictionary, origins: Dictionary, actor: int, news: Array) -> void:
	var old := {}
	for row: Dictionary in before.get("rows", []).slice(1):
		old[_key(row)] = row.cards.map(func(c: Dictionary) -> String: return c.face)
	var batida := not open
	var from := winner() if batida else actor
	var start := length
	for run in _runs:
		var known: Array = old.get(run.key, []).duplicate() if open else []
		var seat := from
		var at := start if batida else 0.0
		if open and not news.is_empty():
			seat = _who_laid(run.key.begins_with("Nós"), before, actor, news)
			for i in news.size():
				if news[i].seat == seat:
					at = maxf(0.0, STEP * i - 0.1)
		for card: Control in run.cards:
			if card.value in known:
				known.erase(card.value)
				continue
			var goal: Transform2D = card.pose()
			if seat < 0:
				card.modulate.a = 0.0
				_tween.tween_property(card, "modulate:a", 1.0, 0.2).set_delay(at)
			else:
				_send(card, card.value, seat, origins, goal, at)
			at += 0.04
			length = maxf(length, at + 0.26)


func _who_laid(ours: bool, before: Dictionary, actor: int, news: Array) -> int:
	var found := -1
	for item: Dictionary in news:
		var seat: int = item.seat
		if seat == actor or (seat % 2 == 0) != ours or before.is_empty() or state.counts[seat] == before.counts[seat]:
			continue
		if found >= 0 and found != seat:
			return -1
		found = seat
	return found
