extends RefCounted

## O desenho que distingue cada cor sem depender dela: círculo no vermelho,
## triângulo no azul, quadrado no verde e estrela no amarelo. O mesmo contorno
## vira cabeça do peão, incrustação no tabuleiro e marca na placa do assento.

const COLORS: Array[Color] = [
	Color("b3261e"), Color("1f56a8"), Color("1c7a40"), Color("e0a416"),
]
const CREAM := Color("f4e7c6")

const IVORY := Color("fff3d6")

const FOOT_RADIUS := 0.345
const BODY_HEIGHT := 0.62
const HEAD_HEIGHT := 0.26

static var _pawns: Dictionary = {}


## Contorno centrado, com a ponta para o fundo da mesa.
static func outline(symbol: int, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	match symbol:
		0:
			for i in 28:
				points.append(Vector2.from_angle(TAU * i / 28.0) * radius * 0.86)
		1:
			for i in 3:
				points.append(Vector2.from_angle(TAU * i / 3.0 - PI / 2.0) * radius * 1.12)
		2:
			for i in 4:
				points.append(Vector2.from_angle(TAU * i / 4.0 + PI / 4.0) * radius * 1.08)
		_:
			for i in 10:
				points.append(Vector2.from_angle(TAU * i / 10.0 - PI / 2.0) * radius * (1.14 if i % 2 == 0 else 0.54))
	return points


## Seta da largada, apontando para onde a cor anda.
static func arrow(radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for p in [Vector2(-1, -0.28), Vector2(0.1, -0.28), Vector2(0.1, -0.8), Vector2(1, 0),
			Vector2(0.1, 0.8), Vector2(0.1, 0.28), Vector2(-1, 0.28)]:
		points.append(p * radius)
	return points


## Incrustação plana, virada para cima.
static func inlay(points: PackedVector2Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_lid(st, points, 0.0)
	return st.commit()


## Peão torneado que quase enche a casa. O pé e a gola de marfim separam a cor
## do peão da cor do chão: azul sobre azul continua com contorno.
static func pawn(symbol: int) -> ArrayMesh:
	var key := "%d_%d" % [symbol, Quality3D.tier()]
	if _pawns.has(key):
		return _pawns[key]
	var r := FOOT_RADIUS
	var h := BODY_HEIGHT
	var segments := Quality3D.radial_segments(28)
	var ivory := MaterialFactory3D.get_ceramic(IVORY)
	var paint := MaterialFactory3D.get_ceramic(COLORS[symbol])
	var mesh := ArrayMesh.new()
	_turned(mesh, [
		Vector2(r * 0.96, 0.0), Vector2(r, 0.03), Vector2(r, 0.08), Vector2(r * 0.94, 0.11), Vector2(r * 0.70, 0.12),
	], segments, ivory)
	_turned(mesh, [
		Vector2(r * 0.80, 0.10), Vector2(r * 0.83, 0.15), Vector2(r * 0.76, 0.21), Vector2(r * 0.56, 0.31),
		Vector2(r * 0.46, 0.43), Vector2(r * 0.46, h),
	], segments, paint)
	_turned(mesh, [
		Vector2(r * 0.44, h - 0.09), Vector2(r * 0.74, h - 0.07), Vector2(r * 0.80, h - 0.04),
		Vector2(r * 0.74, h - 0.01), Vector2(r * 0.40, h),
	], segments, ivory)
	var head := SurfaceTool.new()
	if symbol == 0:
		var ball := SphereMesh.new()
		ball.radius = 0.235
		ball.height = 0.47
		ball.radial_segments = segments
		ball.rings = 14
		head.append_from(ball, 0, Transform3D(Basis.IDENTITY, Vector3.UP * (h + 0.19)))
	else:
		head.append_from(_prism(outline(symbol, 0.27), HEAD_HEIGHT), 0,
			Transform3D(Basis.IDENTITY, Vector3.UP * h))
	head.set_material(paint)
	head.commit(mesh)
	_pawns[key] = mesh
	return mesh


static func _turned(mesh: ArrayMesh, profile: Array, segments: int, material: Material) -> void:
	var st := SurfaceTool.new()
	st.append_from(MeshBuilder3D.revolve(PackedVector2Array(profile), segments), 0, Transform3D.IDENTITY)
	st.set_material(material)
	st.commit(mesh)


## Contorno com altura e quina chanfrada.
static func _prism(points: PackedVector2Array, height: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var levels := [[0.0, 0.82], [height * 0.2, 1.0], [height * 0.76, 1.0], [height, 0.80]]
	for l in levels.size() - 1:
		var low: float = levels[l][0]
		var high: float = levels[l + 1][0]
		for i in points.size():
			var p := points[i]
			var q := points[(i + 1) % points.size()]
			var a := _at(p * levels[l][1], low)
			var b := _at(q * levels[l][1], low)
			var c := _at(q * levels[l + 1][1], high)
			var d := _at(p * levels[l + 1][1], high)
			var side := q - p
			var out := Vector3(side.y, 0.0, -side.x)
			_face(st, a, b, c, out)
			_face(st, a, c, d, out)
	var top := PackedVector2Array()
	for p in points:
		top.append(p * 0.80)
	_lid(st, top, height)
	return st.commit()


static func _at(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)


static func _lid(st: SurfaceTool, points: PackedVector2Array, y: float) -> void:
	var order := Geometry2D.triangulate_polygon(points)
	for i in range(0, order.size(), 3):
		_face(st, _at(points[order[i]], y), _at(points[order[i + 1]], y),
			_at(points[order[i + 2]], y), Vector3.UP)


## A face frontal do Godot é horária: a ordem sai do lado que tem de aparecer.
static func _face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, out: Vector3) -> void:
	var normal := (c - a).cross(b - a).normalized()
	if normal.dot(out) < 0.0:
		normal = -normal
		var swap := b
		b = c
		c = swap
	for p: Vector3 in [a, b, c]:
		st.set_normal(normal)
		st.set_uv(Vector2(p.x, p.z))
		st.add_vertex(p)
