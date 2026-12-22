extends Control

## Uma carta sobre a mesa. O papel tem canto arredondado e a tinta é a do
## baralho da casa. A pose é uma Transform2D com origem no centro da carta.

const RATIO := 1.4

var value := "?":
	set(next):
		if next != value:
			value = next
			queue_redraw()
## A carta que ganhou a vaza.
var marked := false:
	set(next):
		marked = next
		queue_redraw()


func _init(face := "?", width := 100.0) -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	value = face
	size = extent(width)
	pivot_offset = size * 0.5


static func extent(width: float) -> Vector2:
	return Vector2(width, width * RATIO).round()


static func paint(ci: CanvasItem, rect: Rect2, face: String, mark := false) -> void:
	var w := rect.size.x
	var paper := StyleBoxFlat.new()
	paper.bg_color = CardArt2D.FACE_BG
	paper.set_corner_radius_all(roundi(w * 0.08))
	paper.shadow_color = Color(0, 0, 0, 0.40)
	paper.shadow_size = maxi(2, roundi(w * 0.05))
	paper.shadow_offset = Vector2(0, w * 0.035)
	paper.border_color = TableStyle.GOLD if mark else CardArt2D.FACE_EDGE
	paper.set_border_width_all(maxi(4, roundi(w * 0.05)) if mark else maxi(1, roundi(w * 0.012)))
	if mark:
		paper.set_expand_margin_all(paper.border_width_top)
	ci.draw_style_box(paper, rect)
	# O miolo é retangular. Este recuo o mantém dentro do canto arredondado.
	var inner := rect.grow(-w * 0.03)
	if face == "?":
		CardArt2D.draw_back(ci, inner)
	else:
		CardArt2D.draw_table_face(ci, inner, face.left(-1), face.right(1))


func _draw() -> void:
	paint(self, Rect2(Vector2.ZERO, size), value, marked)


func pose() -> Transform2D:
	return Transform2D(rotation, scale, 0.0, position + pivot_offset)


func place(at: Transform2D) -> void:
	position = at.origin - pivot_offset
	rotation = at.get_rotation()
	scale = at.get_scale()


## Voa da pose em que estiver na hora da partida até `goal`, com um arco. Com
## `turn`, vira no meio do caminho e chega mostrando esse valor.
func fly(tween: Tween, goal: Transform2D, at: float, time := 0.30, arc := 26.0, turn := "") -> void:
	var path := {}
	tween.tween_method(func(t: float) -> void:
		if path.is_empty():
			path.start = pose()
			path.face = value
			show()
		var eased := 1.0 - pow(1.0 - t, 2.2)
		var now: Transform2D = path.start.interpolate_with(goal, eased)
		now.origin.y -= sin(PI * eased) * arc
		place(now)
		if turn:
			scale.x *= maxf(0.04, absf(cos(PI * eased)))
			value = turn if eased > 0.5 else path.face
	, 0.0, 1.0, time).set_delay(at)
