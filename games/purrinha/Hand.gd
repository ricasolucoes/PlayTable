extends SubViewportContainer

## Uma mão sobre a mesa. Fechada esconde os palitos, aberta mostra. O desenho é
## caro, por isso a cena só é refeita enquanto a mão se mexe.
const SHADER := preload("res://games/purrinha/hand.gdshader")
const BASES := [Vector3(0.31, 0.38, 0.03), Vector3(0.105, 0.43, 0.04), Vector3(-0.105, 0.41, 0.03), Vector3(-0.30, 0.34, 0.02)]
const LENGTHS := [0.92, 1.03, 0.96, 0.76]
const SPREADS := [0.13, 0.03, -0.07, -0.18]
const FIST := [1.45, 1.72, 1.05]
const PALM := [0.10, 0.16, 0.14]

var sticks := 0
## 0 fechada, 1 aberta.
var open := 0.0:
	set(value):
		open = value
		_pose()

var _stage := SubViewport.new()
var _canvas := ColorRect.new()
var _paint := ShaderMaterial.new()
var _motion: Tween


func _init(facing := 1.0, skin := Color("dcaa82"), sleeve := Color("1f2a48")) -> void:
	stretch = true
	mouse_filter = MOUSE_FILTER_IGNORE
	_paint.shader = SHADER
	_paint.set_shader_parameter("facing", facing)
	_paint.set_shader_parameter("skin", skin)
	_paint.set_shader_parameter("sleeve", sleeve)
	_canvas.material = _paint
	_stage.transparent_bg = true
	_stage.disable_3d = true
	_stage.render_target_update_mode = SubViewport.UPDATE_ONCE
	_stage.add_child(_canvas)
	add_child(_stage)
	resized.connect(_fit)
	_pose()


func _fit() -> void:
	_canvas.size = size
	_paint.set_shader_parameter("aspect", size.x / maxf(size.y, 1.0))
	_draw_once()


func _draw_once() -> void:
	_stage.render_target_update_mode = SubViewport.UPDATE_ONCE


func _pose() -> void:
	var joints := PackedVector3Array()
	for i in 4:
		var at: Vector3 = BASES[i]
		joints.append(at)
		var bend := 0.0
		for part in 3:
			bend += lerpf(FIST[part], PALM[part], open)
			var reach: float = [0.30, 0.225, 0.17][part] * LENGTHS[i]
			var fan: float = SPREADS[i] * open
			at += Vector3(sin(fan) * cos(bend), cos(fan) * cos(bend), sin(bend)) * reach
			joints.append(at)
	var thumb := PackedVector3Array([
		Vector3(0.36, -0.20, 0.06),
		Vector3(0.44, 0.10, 0.27).lerp(Vector3(0.64, 0.08, 0.10), open),
		Vector3(0.14, 0.27, 0.45).lerp(Vector3(0.80, 0.31, 0.15), open)])
	_paint.set_shader_parameter("joints", joints)
	_paint.set_shader_parameter("thumb", thumb)
	_paint.set_shader_parameter("open", open)
	_paint.set_shader_parameter("sticks", sticks)
	_draw_once()


## Leva a mão até a pose. Sem animação, vai direto.
func turn_to(goal: float, count: int, animated: bool, delay := 0.0) -> void:
	if _motion:
		_motion.kill()
	if goal > open or not animated:
		sticks = count
	if not animated or is_equal_approx(goal, open):
		open = goal
		return
	_motion = create_tween()
	_motion.tween_property(self, "open", goal, 0.34).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
