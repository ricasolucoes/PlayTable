extends "res://shared/cards/SolitaireDrag.gd"

## Mesa vista de cima. Cada botão acompanha a projeção da sua carta, para que
## foco, indicação de destino, toque e arrasto usem a mesma posição.
const CARD := preload("res://shared/3d/Card3D.tscn")
const GOLD := Color("#ffce58")
const MINT := Color("#83ffcf")
const PAPER := CardArt2D.FACE_BG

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
	reset()
	_lifted.clear()
	_views.clear()
	_columns = columns.size()
	_stock_count = stock.size()
	_used = 0
	if waste != null:
		_make_pile(root, "stock", stock)
		_make_pile(root, "waste", waste)
		for i in foundations.size():
			_make_pile(root, "foundation_%d" % i, foundations[i])
	for i in columns.size():
		_make_pile(root, i, columns[i])
	for i in range(_used, root.get_child_count()):
		root.get_child(i).hide()
	refresh_projection()


func _make_pile(root: Node3D, id: Variant, cards: CardPile) -> void:
	_views[id] = []
	# Fora das cascatas só a carta de cima pode ser vista.
	var first := 0 if id is int else maxi(0, cards.size() - 1)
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
		_views[id].append(view)


func refresh_projection() -> void:
	if _views.is_empty() or not _env or not _env.camera:
		return
	if is_dragging():
		_abort()
	var cam := _env.camera
	var safe := JogosSafeArea.insets(get_viewport())
	var area := get_viewport_rect().grow_individual(-safe.x - 8, -cam.safe_top_px - 8,
		-safe.z - 8, -cam.safe_bottom_px - 8)
	if area.size.y < 100 or area.size.x < 100:
		return
	_rects.clear()
	_areas.clear()
	var classic := _views.has("stock")
	var side_deck := classic and area.size.x >= area.size.y * 1.8
	var split := not classic and area.size.y > area.size.x * 0.70
	var width_limit := area.size.y * (0.255 if classic and not side_deck else 0.42)
	# Em paisagem, as seis pilhas fixas ocupam duas colunas na lateral.
	# Assim uma sequência do rei ao ás pode aproveitar a altura toda.
	if side_deck:
		var w := minf((area.size.y - 20) / 3 * Tokens3D.CARD_WIDTH, area.size.x / 10)
		var size_deck := Vector2(w, w / Tokens3D.CARD_WIDTH)
		var ids := ["stock", "waste", "foundation_0", "foundation_1", "foundation_2", "foundation_3"]
		for i in ids.size():
			var offset := Vector2(i % 2, floorf(i / 2.0)) * (size_deck + Vector2(10, 10))
			_place(ids[i], area.position + offset, size_deck, 0)
		area = area.grow_individual(-2 * w - 30, 0, 0, 0)
		width_limit = minf(width_limit, w * 1.25)
	# Com muitas cartas abertas, passar para dez colunas libera a altura
	# inteira para os índices sem precisar rolar entre origem e destino.
	var heights: Array[float] = []
	for i in _columns:
		var backs := 0
		for view: Card3D in _views[i]:
			if not view.is_face_up:
				backs += 1
		var faces := maxi(0, _views[i].size() - backs - 1)
		heights.append(1.43 + 0.09 * backs + 0.38 * faces)
		if split:
			var needed := 1.43 + 0.12 * backs + 0.48 * faces
			var limit := (area.size.y * 0.5 - 18) / needed
			split = limit >= UIKit.TOQUE_MIN
			width_limit = minf(width_limit, limit) if split else area.size.y * 0.42
	var across := 5 if split else _columns
	var rows := 2 if split else 1
	var pitch := area.size.x / across
	var width := minf(pitch * 0.92, width_limit)
	var gap := clampf(area.size.y * 0.055, 18, 62)
	if classic and not side_deck:
		width = minf(width, (area.size.y - gap) / (1.43 + heights.max()))
	var card_size := Vector2(width, width * Tokens3D.CARD_LENGTH / Tokens3D.CARD_WIDTH)
	var start := area.position + Vector2((pitch - width) * 0.5, 0)
	if classic and not side_deck:
		_place("stock", start, card_size, 0)
		_place("waste", start + Vector2(pitch, 0), card_size, 0)
		for i in 4:
			_place("foundation_%d" % i, start + Vector2((i + 3) * pitch, 0), card_size, 0)
		start.y += card_size.y + gap
	var row_height := (area.end.y - start.y) / rows
	for i in _columns:
		var origin := start + Vector2((i % across) * pitch, floorf(float(i) / across) * row_height)
		# Uma coluna longa não deve encolher as outras nove na tela deitada.
		var column_size := card_size * minf(1.0, row_height / (heights[i] * width))
		origin.x += (width - column_size.x) * 0.5
		_place(i, origin, column_size, row_height - column_size.y - (18 if split else 0))
	super()
	queue_redraw()


func _place(id: Variant, start: Vector2, card_size: Vector2, room: float) -> void:
	var views: Array = _views[id]
	var backs := 0
	for view: Card3D in views:
		if not view.is_face_up:
			backs += 1
	var faces := maxi(0, views.size() - backs - 1)
	# As costas cedem espaço primeiro. Só depois apertamos os índices.
	var back_step := clampf((room - faces * card_size.x * 0.49) / maxi(1, backs),
		card_size.x * 0.09, card_size.x * 0.48)
	back_step = minf(back_step, maxf(0, room) / maxi(1, backs + faces))
	var face_step := minf(card_size.x * 0.56, (room - backs * back_step) / maxi(1, faces))
	var rect := Rect2(start, card_size)
	var positions := []
	var base := world_at(rect.get_center())
	for i in views.size():
		var view: Card3D = views[i]
		var height := 0.05 + i * 0.014
		# Uma carta parcialmente coberta mantém seu índice inteiro. Encurte
		# só essa carta, nunca a ponta que o jogador usa como alvo principal.
		var scale_face := 1.0
		if view.is_face_up and i < views.size() - 1:
			scale_face = minf(1.0, face_step / (card_size.x * 0.46))
		var center := rect.position + card_size * Vector2(0.5, 0.5 * scale_face)
		var point := _on_plane(center, height)
		var unit := _on_plane(center + Vector2(card_size.x, 0), height).distance_to(point) / Tokens3D.CARD_WIDTH
		view.scale = Vector3(unit, 1, unit * scale_face)
		view.global_position = point
		var corner := Vector3(Tokens3D.CARD_WIDTH, 0, Tokens3D.CARD_LENGTH * scale_face) * unit * 0.5
		var cam := _env.camera
		var a := cam.unproject_position(point - corner)
		var b := cam.unproject_position(point + corner)
		positions.append(Rect2(a, b - a))
		rect.position.y += face_step if view.is_face_up else back_step
	var top: Rect2 = rect if positions.is_empty() else positions.back()
	_rects[id] = positions
	_areas[id] = Rect2(start, card_size).merge(top)
	var button: Button = _buttons[id]
	button.position = top.position
	button.size = top.size
	pile(id, base, null if views.is_empty() else views.back())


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
	for view: Card3D in _views[id].slice(_first if id is int else 0):
		_lifted[view] = view.global_position
	_drag_offset = Vector3.UP * 0.3 - world_at(_press_pos)


func _move_card(_from: Variant, _to: Variant, world: Vector3) -> void:
	if world.is_finite():
		for view: Card3D in _lifted:
			view.global_position = _lifted[view] + world + _drag_offset
		queue_redraw()


func _drop(source: Variant, destination: Variant) -> void:
	for view: Card3D in _lifted:
		view.global_position = _lifted[view]
	_lifted.clear()
	super(source, destination)
	queue_redraw()


func _draw() -> void:
	for id in _areas:
		var button: Button = _buttons[id]
		var area := button.get_rect()
		if _rects[id].is_empty():
			_empty_slot(id, area)
		elif is_same(id, "stock"):
			var text := str(_stock_count)
			var px := roundi(area.size.x * 0.4)
			var origin := area.position + Vector2(0, area.size.y * 0.60)
			draw_rect(area.grow_individual(-4, -area.size.y * 0.31, -4, -area.size.y * 0.31), Color("#121d3c"))
			draw_string_outline(ThemeDB.fallback_font, origin, text, HORIZONTAL_ALIGNMENT_CENTER,
				area.size.x, px, 8, Color("#121d3c"))
			draw_string(ThemeDB.fallback_font, origin, text, HORIZONTAL_ALIGNMENT_CENTER,
				area.size.x, px, PAPER)
		if is_same(id, _picked) and _first >= 0 and not _rects[id].is_empty():
			if id is int and _first < _rects[id].size():
				area = area.merge(_rects[id][_first])
			_frame(area, GOLD, 5)
		elif id in _legal:
			_frame(area, MINT, 6 if is_same(id, _ultimo_over) else 4)
			# A marca sob o destino também o distingue sem depender da cor.
			var middle := Vector2(area.get_center().x, area.end.y + 5)
			var half := Vector2(area.size.x * 0.24, 0)
			draw_line(middle - half, middle + half, MINT, 4, true)
		elif button.has_focus():
			_frame(area, Color.WHITE, 3)


func _frame(area: Rect2, color: Color, width: int) -> void:
	var frame := StyleBoxFlat.new()
	frame.draw_center = false
	frame.set_corner_radius_all(roundi(area.size.x * 0.08))
	frame.set_border_width_all(width)
	frame.border_color = color
	draw_style_box(frame, area.grow(2))


func _empty_slot(id: Variant, area: Rect2) -> void:
	var slot := StyleBoxFlat.new()
	slot.bg_color = Color(0, 0.08, 0.08, 0.38)
	slot.border_color = Color(PAPER, 0.48)
	slot.set_border_width_all(2)
	slot.set_corner_radius_all(roundi(area.size.x * 0.08))
	draw_style_box(slot, area)
	if id is String and id.begins_with("foundation_"):
		var suit := ["S", "H", "D", "C"][id.get_slice("_", 1).to_int()] as String
		var side := area.size.x * 0.55
		CardArt2D.draw_suit(self, Rect2(area.get_center() - Vector2.ONE * side * 0.5, Vector2.ONE * side), suit,
			Color("#ff9d98") if CardArt2D.is_red(suit) else Color("#ccd9d4"))
	elif id is int or is_same(id, "stock"):
		var text := "K" if id is int and _views.has("stock") else ("↻" if is_same(id, "stock") else "+")
		draw_string(ThemeDB.fallback_font, area.position + Vector2(0, area.size.y * 0.64),
			text, HORIZONTAL_ALIGNMENT_CENTER, area.size.x, roundi(area.size.x * 0.6), Color(PAPER, 0.8))
