extends "res://tools/covers/dados_blefe.gd"

## Os dois dados da rodada param na bandeja de nogueira.
const GAME := preload("res://games/batalha_dados/Game.gd")


func compose() -> void:
	var extent := Vector2(get_tree().root.size)
	set_table(extent, TableRoom.FELT_NAVY, 0.42)
	make_stage(extent, Vector3(-2.2, 5.6, 7.0), Vector3(-0.05, 0.42, 0.0), 28.0, true)
	GAME.tray(stage)
	_large(6, Vector3(-0.98, 0, 0.10), 0.34)
	_large(5, Vector3(0.98, 0, -0.16), -0.30)
	await wait(6)


func _large(face: int, at: Vector3, yaw: float) -> void:
	CUP.shadow(stage, at + Vector3(0.14, 0.02, 0.12), 2.9)
	var pivot := Node3D.new()
	pivot.position = at + Vector3(0, 0.75, 0)
	pivot.rotation.y = yaw
	stage.add_child(pivot)
	var die: Dice3D = DIE.instantiate()
	die.dice_size = 1.5
	pivot.add_child(die)
	die.set_value_immediate(face)
	die.mesh_instance.material_override = PARTY.smooth_ivory()
