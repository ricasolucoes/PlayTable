extends Node3D

## O estojo aberto: moldura de mogno, campo de couro, pontas marchetadas, barra
## com dobradiças e a canaleta das peças retiradas. Medidas em `setup`.

const LEATHER := Color("5a2a1c")
const LIGHT := Color("efc98a")
const DARK := Color("17372f")
const THREAD := Color("f3e2b8")
const RAIL_H := 0.24


## `m`: half_z, half_x, bar, tray_w, rail, base, tray_x, pitch, tip.
func setup(m: Dictionary, point_x: Callable) -> void:
	var half_z: float = m.half_z
	var half_x: float = m.half_x
	var bar: float = m.bar
	var rail: float = m.rail
	var tray_x: float = m.tray_x
	var tray_w: float = m.tray_w
	var base: float = m.base
	var right := tray_x + tray_w * 0.5
	# Mais claro e avermelhado que o tampo do salão, senão o estojo some nele.
	var mahogany := MaterialFactory3D.get_wood_mahogany().duplicate() as StandardMaterial3D
	mahogany.albedo_color = Color(1.40, 1.16, 1.05)
	var brass := _tint(Color("c99a4e"), 0.35)
	var middle := (right - half_x) * 0.5
	var length := right + half_x + rail * 2.0

	_box(Vector3(length - 0.02, base, half_z * 2.0 + rail * 2.0 - 0.02), Vector3(middle, -base * 0.5 - 0.002, 0.0), mahogany)
	for side in [-1.0, 1.0]:
		_box(Vector3(half_x - bar * 0.5, 0.02, half_z * 2.0), Vector3(side * (half_x + bar * 0.5) * 0.5, -0.008, 0.0), MaterialFactory3D.get_leather(LEATHER))
		_rail(Vector3(length, RAIL_H + base, rail), Vector3(middle, (RAIL_H - base) * 0.5, side * (half_z + rail * 0.5)), mahogany)
		_box(Vector3(length - rail, 0.006, 0.022), Vector3(middle, RAIL_H, side * (half_z + rail * 0.5)), brass)
		# Canaleta: uma por jogador, com um travessão no meio.
		_box(Vector3(tray_w, 0.02, half_z - 0.68), Vector3(tray_x, -0.008, side * (half_z + 0.68) * 0.5), MaterialFactory3D.get_leather(LEATHER.darkened(0.45)))
	for x: float in [-half_x - rail * 0.5, right + rail * 0.5]:
		_rail(Vector3(rail, RAIL_H + base, half_z * 2.0 + rail * 2.0), Vector3(x, (RAIL_H - base) * 0.5, 0.0), mahogany)
		_box(Vector3(0.022, 0.006, half_z * 2.0 + rail), Vector3(x, RAIL_H, 0.0), brass)
	var divider := tray_x - tray_w * 0.5 - half_x
	_rail(Vector3(divider, RAIL_H, half_z * 2.0), Vector3(half_x + divider * 0.5, RAIL_H * 0.5, 0.0), mahogany)
	_rail(Vector3(tray_w, RAIL_H * 0.8, 1.36), Vector3(tray_x, RAIL_H * 0.4, 0.0), mahogany)

	# A barra são as duas bordas do estojo encostadas, com a fresta e as dobradiças.
	for side in [-1.0, 1.0]:
		_rail(Vector3(bar * 0.5 - 0.006, m.bar_h, half_z * 2.0), Vector3(side * bar * 0.25, m.bar_h * 0.5, 0.0), mahogany)
		_box(Vector3(bar * 0.62, 0.012, 0.30), Vector3(0.0, m.bar_h, side * (half_z - 0.32)), brass)
	_box(Vector3(0.02, m.bar_h - 0.02, half_z * 2.0), Vector3(0.0, m.bar_h * 0.5, 0.0), MaterialFactory3D.get_wood_ebony())

	var threads := _tool()
	var tones: Array[SurfaceTool] = [_tool(), _tool()]
	for pt in range(1, 25):
		var x: float = point_x.call(pt)
		var side := -1.0 if pt >= 13 else 1.0
		_spike(threads, x, side, m.pitch * 0.49, half_z, m.tip, 0.006)
		_spike(tones[pt % 2], x, side, m.pitch * 0.49 - 0.026, half_z, m.tip + 0.13, 0.010)
	_inlay(threads, _tint(THREAD, 0.45))
	var light := MaterialFactory3D.get_wood_maple().duplicate() as StandardMaterial3D
	light.albedo_color = LIGHT.lightened(0.15)
	_inlay(tones[1], light)
	_inlay(tones[0], _tint(DARK, 0.42))


func _tint(color: Color, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	return mat


func _tool() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	return st


func _spike(st: SurfaceTool, x: float, side: float, half: float, outer: float, tip: float, y: float) -> void:
	var corners := [Vector3(x - half, y, side * outer), Vector3(x + half, y, side * outer), Vector3(x, y, side * tip)]
	if side > 0.0:
		corners.reverse()
	for corner: Vector3 in corners:
		st.set_uv(Vector2(corner.x, corner.z))
		st.add_vertex(corner)


func _inlay(st: SurfaceTool, material: Material) -> void:
	st.generate_tangents()
	_add(st.commit(), Vector3.ZERO, material)


func _box(size: Vector3, at: Vector3, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_add(mesh, at, material)


func _rail(size: Vector3, at: Vector3, material: Material) -> void:
	_add(MeshBuilder3D.rounded_box(size, minf(0.035, minf(size.x, size.z) * 0.3)), at, material)


func _add(mesh: Mesh, at: Vector3, material: Material) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	node.material_override = material
	add_child(node)
