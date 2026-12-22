extends "res://shared/cards/SolitaireDrag.gd"

## Mesa vista de cima. Cada botão acompanha a projeção da sua carta, para que
## foco, indicação de destino, toque e arrasto usem a mesma posição.
const CARD := preload("res://shared/3d/Card3D.tscn")
const GOLD := Color("#ffce58")
const MINT := Color("#83ffcf")
const PAPER := CardArt2D.FACE_BG
const ASPECT := Tokens3D.CARD_LENGTH / Tokens3D.CARD_WIDTH
const FLY := 0.30
const FALL := 3400.0

var _views := {}
var _used := 0
var _rects := {}
var _areas := {}
var _stock_count := 0
var _columns := 0
var _picked: Variant
var _first := -1
var _legal := []
var _lifted := {}
var _drag_offset := Vector3.ZERO
var pressed_row := -1
signal lifting(source: Variant, row: int)

## Ligado pelo jogo antes de `display()`: a mesa inteira sai do monte.
var deal_next := false
var _game: BaseGame
var _niches := Control.new()
## Retângulo da carta de cima e do nicho de cada pilha, na tela.
var _tips := {}
var _slots := {}
var _keys := {}
## Onde cada carta deve estar. Regras, toque e botões usam só isto; o voo é
## visual e pode ser cortado a qualquer momento.
var _goals := {}
var _flights := {}
var _clock := 0.0
var _shown := false
var _show_all := false
var _bounces := []


func _ready() -> void:
	super()
	set_process(false)


## Liga a mesa ao salão do jogo: os nichos ficam pintados no feltro, atrás das
## cartas, e o tampo começa logo abaixo da linha de estado.
func on_felt(game: BaseGame) -> void:
	_game = game
	_niches.mouse_filter = MOUSE_FILTER_IGNORE
	_niches.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_niches.draw.connect(_draw_niches)
	game.room.add_child(_niches)


## Mantém a mensagem numa linha só, para a mesa não mudar de altura.
func fit_line(label: Label) -> void:
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var room := get_viewport_rect().size.x - 72.0
	var font := label.get_theme_font("font")
	var px := 27
	while px > 26 and font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > room:
		px -= 1
	label.add_theme_font_size_override("font_size", px)


func bind_projected(id: Variant, button: Button) -> void:
	_buttons[id] = button
	button.reparent(self, false)
	button.set_anchors_preset(Control.PRESET_TOP_LEFT)
	button.custom_minimum_size = Vector2.ZERO
	button.clip_text = true
	button.text = ""
	button.self_modulate.a = 0.0
	button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.focus_entered.connect(queue_redraw)
	button.focus_exited.connect(queue_redraw)


func display(root: Node3D, columns: Array[CardPile], stock: CardPile,
		waste: CardPile = null, foundations: Array[CardPile] = []) -> void:
	var before := {}
	if not deal_next:
		for view: Card3D in _keys:
			if view.visible:
				before[_keys[view][0]] = [view.global_position, view.scale, view.rotation_degrees.z, _keys[view][1]]
	_shown = true
	reset()
	_lifted.clear()
	_views.clear()
	_keys.clear()
	_goals.clear()
	_flights.clear()
	_bounces.clear()
	_clock = 0.0
	_columns = columns.size()
	_stock_count = stock.size()
	_used = 0
	_make_pile(root, "stock", stock, before)
	if waste != null:
		_make_pile(root, "waste", waste, before)
	for i in foundations.size():
		_make_pile(root, "foundation_%d" % i, foundations[i], before)
	for i in columns.size():
		_make_pile(root, i, columns[i], before)
	for i in range(_used, root.get_child_count()):
		root.get_child(i).hide()
	_plan_flights(before)
	deal_next = false
	refresh_projection()


func _make_pile(root: Node3D, id: Variant, cards: CardPile, before: Dictionary) -> void:
	_views[id] = []
	# Fora das cascatas bastam a carta de cima e a que ela cobre, que aparece
	# enquanto a de cima voa. O monte mostra mais bordas para ter espessura.
	var first := 0
	if not id is int and not _show_all:
		var layers := clampi(ceili(cards.size() / 10.0), 2, 5) if is_same(id, "stock") else 2
		first = maxi(0, cards.size() - layers)
		while first > 0 and before.has(cards.get_card(first - 1).id) \
				and before[cards.get_card(first - 1).id][3] is int and not is_same(id, "stock"):
			first -= 1
	for i in range(first, cards.size()):
		var card := cards.get_card(i)
		# A partida reutiliza as cartas, inclusive ao desfazer e redistribuir.
		var view: Card3D
		if _used < root.get_child_count():
			view = root.get_child(_used)
			view.show()
		else:
			view = CARD.instantiate()
			root.add_child(view)
			view.picker.input_ray_pickable = false
		_used += 1
		view.setup(card.get_display_value(), card.get_suit_symbol(), card.is_face_up)
		_keys[view] = [card.id, id]
		_views[id].append(view)


## Quem estava na mesa parte de onde estava. Quem aparece numa coluna sem ter
## sido visto veio do monte, na ordem das colunas.
func _plan_flights(before: Dictionary) -> void:
	if Quality3D.duration(FLY, false) <= 0.0:
		return
	var dealt := []
	for id in _views:
		var landing := 0
		for view: Card3D in _views[id]:
			var key: String = _keys[view][0]
			if before.has(key):
				var old: Array = before[key]
				var delay := 0.0
				if id is String and id.begins_with("foundation_") and old[3] is int:
					delay = landing * 0.035
					landing += 1
				_flights[view] = {"from": old[0], "scale": old[1], "turn": old[2], "delay": delay}
			elif id is int:
				dealt.append(view)
	var gap := clampf(1.1 / maxi(1, dealt.size()), 0.015, 0.05)
	for i in dealt.size():
		_flights[dealt[i]] = {"from": null, "scale": null, "turn": 180.0, "delay": i * gap}
	set_process(not _flights.is_empty())


func _process(delta: float) -> void:
	if not _bounces.is_empty():
		_bounce(delta)
		return
	if _goals.is_empty() or _views.is_empty():
		return
	# Aparelho lento perde quadros do voo, não tempo de mesa vazia.
	_clock += minf(delta, 0.25)
	_pose()


func _pose() -> void:
	var flying := false
	for view: Card3D in _goals:
		var goal: Array = _goals[view]
		var t := 1.0
		if _flights.has(view):
			t = clampf((_clock - _flights[view].delay) / FLY, 0.0, 1.0)
		if t >= 1.0:
			view.show()
			view.global_position = goal[0]
			view.scale = goal[1]
			view.rotation_degrees.z = goal[2]
			continue
		flying = true
		var flight: Dictionary = _flights[view]
		var stock: Card3D = null if _views.stock.is_empty() else _views.stock.back()
		var from: Vector3 = flight.from if flight.from != null else \
			(_goals[stock][0] if stock else _on_plane(_slots.stock.get_center(), 0.05))
		var size_from: Vector3 = flight.scale if flight.scale != null else \
			(_goals[stock][1] if stock else goal[1])
		view.visible = t > 0.0 or flight.from != null
		var ease_t := 1.0 - pow(1.0 - t, 3.0)
		view.global_position = from.lerp(goal[0], ease_t)
		view.scale = size_from.lerp(goal[1], ease_t)
		var turn: float = flight.turn
		var spin := smoothstep(0.35, 1.0, t)
		view.rotation_degrees.z = lerpf(turn, goal[2], spin)
		# O arco passa por cima das outras cartas e dá altura para a virada.
		if from.distance_to(goal[0]) > 0.05 or not is_equal_approx(turn, goal[2]):
			view.global_position.y += sin(PI * t) * 0.45
	if not flying:
		_flights.clear()
		set_process(false)


## Termina na hora qualquer voo ou a cascata da vitória.
func settle() -> void:
	if _flights.is_empty() and _bounces.is_empty():
		return
	_flights.clear()
	_bounces.clear()
	_pose()


func _input(event: InputEvent) -> void:
	if (event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventKey) \
			and event.is_pressed():
		settle()


## Vitória: as cartas saltam das fundações, uma de cada vez, quicando no feltro.
func celebrate(root: Node3D, columns: Array[CardPile], stock: CardPile,
		waste: CardPile, foundations: Array[CardPile]) -> void:
	if Quality3D.duration(FLY, false) <= 0.0:
		return
	_show_all = true
	display(root, columns, stock, waste, foundations)
	_show_all = false
	_flights.clear()
	_pose()
	var depth := 0
	for pile_cards in foundations:
		depth = maxi(depth, pile_cards.size())
	for step in depth:
		for i in foundations.size():
			var views: Array = _views["foundation_%d" % i]
			if step >= views.size() or _bounces.size() >= 104:
				continue
			var slot: Rect2 = _slots.get("foundation_%d" % i, Rect2())
			var side := -1.0 if randf() < 0.65 else 1.0
			_bounces.append({"view": views[views.size() - 1 - step], "at": slot.get_center(),
				"speed": Vector2(side * randf_range(150, 430), randf_range(-520, 60)),
				"wait": 0.25 + _bounces.size() * (0.05 if foundations.size() < 8 else 0.03)})
	set_process(not _bounces.is_empty())


func _bounce(delta: float) -> void:
	delta = minf(delta, 0.04)
	var screen := get_viewport_rect().size
	var going := false
	for i in _bounces.size():
		var card: Dictionary = _bounces[i]
		card.wait -= delta
		var view: Card3D = card.view
		if card.wait > 0.0:
			going = true
			continue
		if not view.visible:
			continue
		var half: Vector2 = _slots[_keys[view][1]].size * 0.5
		card.speed.y += FALL * 0.6 * delta
		card.at += card.speed * delta
		var ground: float = screen.y - _env.camera.safe_bottom_px - half.y - 8
		if card.at.y > ground:
			card.at.y = ground
			card.speed.y *= -0.78
		view.global_position = _on_plane(card.at, 0.5 + i * 0.012)
		view.visible = card.at.x > -half.x and card.at.x < screen.x + half.x
		going = true
	if not going:
		settle()


func refresh_projection() -> void:
	if _views.is_empty() or not _env or not _env.camera:
		return
	if is_dragging():
		_abort()
	var cam := _env.camera
	var safe := JogosSafeArea.insets(get_viewport())
	var area := get_viewport_rect().grow_individual(-safe.x - 8, -_felt_top() - 8,
		-safe.z - 8, -cam.safe_bottom_px - 8)
	# Nenhuma carta pisa na borda estofada da mesa.
	area = area.grow_individual(0, -14 if area.size.y > area.size.x else 0, 0, -area.size.y * 0.035)
	if area.size.y < 100 or area.size.x < 100:
		return
	_rects.clear()
	_areas.clear()
	_tips.clear()
	_slots.clear()
	var classic := _views.has("waste")
	var side_deck := area.size.x >= area.size.y * 1.8
	var split := not classic and not side_deck and area.size.y > area.size.x * 0.70
	var width_limit := area.size.y * (0.255 if classic and not side_deck else 0.42)
	# Em paisagem, as seis pilhas fixas ocupam duas colunas na lateral.
	# Assim uma sequência do rei ao ás pode aproveitar a altura toda.
	if side_deck and classic:
		var w := minf((area.size.y - 20) / 3 / ASPECT, area.size.x / 10)
		var size_deck := Vector2(w, w * ASPECT)
		var ids := ["stock", "waste", "foundation_0", "foundation_1", "foundation_2", "foundation_3"]
		for i in ids.size():
			var offset := Vector2(i % 2, floorf(i / 2.0)) * (size_deck + Vector2(10, 10))
			_place(ids[i], area.position + offset, size_deck, 0)
		area = area.grow_individual(-2 * w - 30, 0, 0, 0)
		width_limit = minf(width_limit, w * 1.25)
	elif side_deck:
		# Spider deitada: o monte em cima e os oito nichos em duas colunas.
		var w := minf((area.size.y - 44) / 5 / ASPECT, area.size.x / 14)
		var small := Vector2(w, w * ASPECT)
		_place("stock", area.position, small, 0)
		for i in 8:
			var cell := Vector2(i % 2, 1 + floorf(i / 2.0)) * (small + Vector2(8, 8)) + Vector2(0, 8)
			_place("foundation_%d" % i, area.position + cell, small, 0)
		area = area.grow_individual(-2 * w - 26, 0, 0, 0)
	elif not classic:
		# Spider em pé: monte e nichos numa fileira baixa, para as colunas
		# ficarem com o resto do feltro.
		var step := (area.size.x - UIKit.TOQUE_MIN - 10) / 8
		var w := minf(step * 0.9, area.size.y * 0.075)
		var small := Vector2(w, w * ASPECT)
		_place("stock", area.position, small, 0)
		for i in 8:
			_place("foundation_%d" % i, Vector2(area.end.x - (8 - i) * step + step - w, area.position.y), small, 0)
		area = area.grow_individual(0, -small.y - 20, 0, 0)
	# Com muitas cartas abertas, passar para dez colunas libera a altura
	# inteira para os índices sem precisar rolar entre origem e destino.
	var heights: Array[float] = []
	var row_needs := [0.0, 0.0]
	for i in _columns:
		var backs := 0
		for view: Card3D in _views[i]:
			if not view.is_face_up:
				backs += 1
		var faces := maxi(0, _views[i].size() - backs - 1)
		heights.append(1.43 + 0.09 * backs + 0.38 * faces)
		var line := i / 5 if not classic else 0
		row_needs[line] = maxf(row_needs[line], 1.43 + 0.13 * backs + 0.48 * faces)
	# As duas fileiras dividem a altura pelo que cada uma tem para mostrar.
	if split:
		var limit: float = (area.size.y - 18) / (row_needs[0] + row_needs[1])
		split = limit >= UIKit.TOQUE_MIN
		if split:
			width_limit = limit
	var across := 5 if split else _columns
	var rows := 2 if split else 1
	var pitch := area.size.x / across
	var width := minf(pitch * 0.94, width_limit)
	var gap := clampf(area.size.y * 0.065, 18, 76)
	if classic and not side_deck:
		width = minf(width, (area.size.y - gap) / (1.43 + heights.max()))
	var card_size := Vector2(width, width * ASPECT)
	var start := area.position + Vector2((pitch - width) * 0.5, 0)
	if classic and not side_deck:
		_place("stock", start, card_size, 0)
		_place("waste", start + Vector2(pitch, 0), card_size, 0)
		for i in 4:
			_place("foundation_%d" % i, start + Vector2((i + 3) * pitch, 0), card_size, 0)
		start.y += card_size.y + gap
	var free := area.end.y - start.y - (18 if split else 0)
	var row_heights := [free, free]
	if split:
		row_heights[0] = free * row_needs[0] / (row_needs[0] + row_needs[1])
		row_heights[1] = free - row_heights[0]
	for i in _columns:
		var line := i / across
		var row_height: float = row_heights[line]
		var origin := start + Vector2((i % across) * pitch, 0 if line == 0 else row_heights[0] + 18)
		# Uma coluna longa não deve encolher as outras nove na tela deitada.
		var column_size := card_size * minf(1.0, row_height / (heights[i] * width))
		origin.x += (width - column_size.x) * 0.5
		_place(i, origin, column_size, row_height - column_size.y)
	super()
	_pose()
	_niches.queue_redraw()
	queue_redraw()


## O salão mostra só a faixa atrás da linha de estado. O feltro começa logo
## abaixo dela, então nenhuma pilha fica sobre a pintura.
func _felt_top() -> float:
	if _game == null or _game.room == null or _game.status_label == null:
		return _env.camera.safe_top_px
	var area := _game.get_mobile_hud_metrics().content_rect
	var line := _game.status_label.get_global_rect().end.y + 16
	if not _game._has_bottom_controls():
		area.end.y = get_viewport_rect().size.y
	_game.room.room_share = clampf((line - area.position.y) / (area.size.y * 0.90), 0.05, 0.30)
	return maxf(line, _game.room.table_top())


func _place(id: Variant, start: Vector2, card_size: Vector2, room: float) -> void:
	var views: Array = _views[id]
	var backs := 0
	for view: Card3D in views:
		if not view.is_face_up:
			backs += 1
	var faces := maxi(0, views.size() - backs - 1)
	# As costas cedem espaço primeiro. Só depois apertamos os índices.
	var back_step := clampf((room - faces * card_size.x * 0.49) / maxi(1, backs),
		card_size.x * 0.09, card_size.x * (1.04 if _views.has("waste") else 0.85))
	back_step = minf(back_step, maxf(0, room) / maxi(1, backs + faces))
	var face_step := minf(card_size.x * 0.95, (room - backs * back_step) / maxi(1, faces))
	if not id is int:
		face_step = 0.0
		back_step = 3.0 if is_same(id, "stock") else 0.0
	var rect := Rect2(start, card_size)
	var positions := []
	var base := world_at(rect.get_center())
	for i in views.size():
		var view: Card3D = views[i]
		var height := 0.05 + i * 0.014
		# Uma carta parcialmente coberta mantém seu índice inteiro. Encurte
		# só essa carta, nunca a ponta que o jogador usa como alvo principal.
		var scale_face := 1.0
		if id is int and view.is_face_up and i < views.size() - 1:
			scale_face = minf(1.0, face_step / (card_size.x * 0.46))
		var center := rect.position + card_size * Vector2(0.5, 0.5 * scale_face)
		var point := _on_plane(center, height)
		var unit := _on_plane(center + Vector2(card_size.x, 0), height).distance_to(point) / Tokens3D.CARD_WIDTH
		_goals[view] = [point, Vector3(unit, 1, unit * scale_face), 0.0 if view.is_face_up else 180.0]
		var corner := Vector3(Tokens3D.CARD_WIDTH, 0, Tokens3D.CARD_LENGTH * scale_face) * unit * 0.5
		var cam := _env.camera
		var a := cam.unproject_position(point - corner)
		var b := cam.unproject_position(point + corner)
		positions.append(Rect2(a, b - a))
		rect.position.y += face_step if view.is_face_up else back_step
	var top: Rect2 = rect if positions.is_empty() else positions.back()
	_rects[id] = positions
	_tips[id] = top
	_slots[id] = Rect2(start, card_size)
	_areas[id] = Rect2(start, card_size).merge(top)
	if _buttons.has(id):
		var button: Button = _buttons[id]
		button.position = top.position
		button.size = top.size
		if is_same(id, "stock"):
			button.size = top.size.max(Vector2.ONE * UIKit.TOQUE_MIN)
			_areas[id] = _areas[id].merge(button.get_rect())
	if not views.is_empty():
		_tops[id] = views.back()
		base = _goals[views.back()][0]
	_targets[id] = [base]


func _on_plane(point: Vector2, height: float) -> Vector3:
	var cam := _env.camera
	var origin := cam.project_ray_origin(point)
	var ray := cam.project_ray_normal(point)
	return origin + ray * ((height - origin.y) / ray.y)


func target_at(point: Vector2) -> Variant:
	if is_inside_tree() and not get_viewport_rect().has_point(point):
		return null
	var nearest: Variant = null
	var distance := 24.0
	for id in _areas:
		if not _buttons.has(id):
			continue
		var area: Rect2 = _areas[id]
		var d := point.distance_to(point.clamp(area.position, area.end))
		if d < distance:
			distance = d
			nearest = id
	return nearest


func _begin(point: Vector2) -> void:
	super(point)
	pressed_row = -1
	if _press_id is int:
		var positions: Array = _rects[_press_id]
		for i in range(positions.size() - 1, -1, -1):
			if point.y >= positions[i].position.y and _views[_press_id][i].is_face_up:
				pressed_row = i
				break


func _end(point: Vector2) -> void:
	super(point)
	pressed_row = -1


func mark(source: Variant = null, first := -1, legal := []) -> void:
	_picked = source
	_first = first
	_legal = legal
	if source != null or not legal.is_empty():
		settle()
	queue_redraw()


func _lift(id: Variant) -> void:
	super(id)
	if not _held:
		return
	lifting.emit(id, pressed_row)
	if not is_same(id, _picked):
		cancel_drag()
		_held = null
		return
	for view: Card3D in _views[id].slice(_first if id is int else -1):
		_lifted[view] = view.global_position
	_drag_offset = Vector3.UP * 0.3 - world_at(_press_pos)


func _move_card(_from: Variant, _to: Variant, world: Vector3) -> void:
	if world.is_finite():
		for view: Card3D in _lifted:
			view.global_position = _lifted[view] + world + _drag_offset
		queue_redraw()


func _drop(source: Variant, destination: Variant) -> void:
	# Jogada aceita: `display()` parte de onde o dedo soltou. Recusada: a carta
	# volta voando para a pilha de origem.
	var dropped := _lifted.keys()
	_lifted.clear()
	_held = null
	_shown = false
	super(source, destination)
	if not _shown and Quality3D.duration(FLY, false) > 0.0:
		for view: Card3D in dropped:
			_flights[view] = {"from": view.global_position, "scale": view.scale,
				"turn": view.rotation_degrees.z, "delay": 0.0}
		_clock = 0.0
		set_process(true)
	if not _shown and _flights.is_empty():
		_pose()
	queue_redraw()


func _draw() -> void:
	for id in _areas:
		var area: Rect2 = _tips[id]
		if is_same(id, "stock") and _stock_count > 0:
			_draw_count(area)
		var button: Button = _buttons.get(id)
		if is_same(id, _picked) and _first >= 0 and not _rects[id].is_empty():
			if is_dragging():
				continue
			if id is int and _first < _rects[id].size():
				area = area.merge(_rects[id][_first])
			_frame(area, GOLD, 5)
		elif id in _legal:
			_frame(area, MINT, 6 if is_same(id, _ultimo_over) else 4)
			# A marca sob o destino também o distingue sem depender da cor.
			var middle := Vector2(area.get_center().x, area.end.y + 5)
			var half := Vector2(area.size.x * 0.24, 0)
			draw_line(middle - half, middle + half, MINT, 4, true)
		elif button and button.has_focus():
			_frame(area, Color.WHITE, 3)


func _draw_count(area: Rect2) -> void:
	var font := get_theme_default_font()
	var px := roundi(area.size.x * 0.30)
	var box := Vector2(area.size.x * 0.62, px * 1.4)
	var plate := Rect2(area.get_center() - box * 0.5, box)
	draw_style_box(TableStyle.plate(TableStyle.NIGHT, TableStyle.BRASS, roundi(px * 0.4)), plate)
	draw_string(font, plate.position + Vector2(0, box.y * 0.5 + (font.get_ascent(px) - font.get_descent(px)) * 0.5),
		str(_stock_count), HORIZONTAL_ALIGNMENT_CENTER, box.x, px, TableStyle.CREAM)


func _frame(area: Rect2, color: Color, width: int) -> void:
	var frame := StyleBoxFlat.new()
	frame.draw_center = false
	frame.set_corner_radius_all(roundi(area.size.x * 0.08))
	frame.set_border_width_all(width)
	frame.border_color = color
	draw_style_box(frame, area.grow(2))


## Marcas costuradas no feltro. Ficam atrás das cartas, na camada do salão.
func _draw_niches() -> void:
	for id in _slots:
		var area: Rect2 = _slots[id]
		var slot := StyleBoxFlat.new()
		slot.bg_color = Color(0, 0, 0, 0.20)
		slot.border_color = Color(PAPER, 0.42)
		slot.set_border_width_all(2)
		slot.set_corner_radius_all(roundi(area.size.x * 0.09))
		_niches.draw_style_box(slot, area)
		var ink := Color(PAPER, 0.42)
		var side := area.size.x * 0.52
		var middle := Rect2(area.get_center() - Vector2.ONE * side * 0.5, Vector2.ONE * side)
		if id is String and id.begins_with("foundation_"):
			if _views.has("waste"):
				var suit := ["S", "H", "D", "C"][id.get_slice("_", 1).to_int()] as String
				CardArt2D.draw_suit(_niches, middle, suit, ink)
			else:
				_letter("K", area, ink)
		elif is_same(id, "stock"):
			if _views.has("waste") and not _views.waste.is_empty():
				TableGlyph.draw(_niches, TableGlyph.Kind.RESTART, middle, Color(PAPER, 0.8))
		elif id is int and _views.has("waste"):
			_letter("K", area, ink)


func _letter(text: String, area: Rect2, ink: Color) -> void:
	var font := get_theme_default_font()
	var px := roundi(area.size.x * 0.5)
	_niches.draw_string(font, area.position + Vector2(0, area.size.y * 0.5 + (font.get_ascent(px) - font.get_descent(px)) * 0.5),
		text, HORIZONTAL_ALIGNMENT_CENTER, area.size.x, px, ink)
