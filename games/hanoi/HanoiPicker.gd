extends DragPicker3D

## Os pinos são altos e a câmera olha quase de frente: o dedo anda no plano
## vertical que passa por eles, não no tampo da mesa.
func world_at(screen_point: Vector2) -> Vector3:
	var cam := _camera()
	if cam == null:
		return Vector3.INF
	var origin := cam.project_ray_origin(screen_point)
	var hit: Variant = Plane(Vector3.BACK, 0.0).intersects_ray(origin, cam.project_ray_normal(screen_point))
	return hit if hit != null else Vector3.INF
