extends "res://tools/covers/cover_recipe.gd"

## A conferência: o copo de couro acabou de subir e mostra três cincos. Os dois
## adversários ainda guardam os dados debaixo dos copos deles.
const CUP := preload("res://games/dados_blefe/Cup.gd")
const PARTY := preload("res://shared/social/party/PartyScreen.gd")
const DIE := preload("res://shared/3d/Dice3D.tscn")
const Gesture := preload("res://games/poker/HoldemGesture.gd")

var stage: SubViewport


func compose() -> void:
	var extent := Vector2(get_tree().root.size)
	set_table(extent, TableRoom.FELT_GREEN, 0.50)
	player(TableSeat.Persona.YUMI, 13, Rect2(40, 20, 420, 420))
	player(TableSeat.Persona.RAUL, 1, Rect2(830, 20, 420, 420))
	make_stage(extent, Vector3(0, 5.6, 9.8), Vector3(0, 1.02, 0), 25.0)
	_cup(Vector3(-2.95, 0, 0.25), Vector3(0, 0.3, 0))
	_cup(Vector3(2.95, 0, 0.25), Vector3(0, -0.8, 0))
	_cup(Vector3(-0.42, 1.28, -0.75), Vector3(-0.34, 0.0, -0.40))
	_die(5, Vector3(-1.12, 0, 0.55), 0.35)
	_die(5, Vector3(0.05, 0, 0.95), -0.18)
	_die(5, Vector3(1.18, 0, 0.62), 0.22)
	_die(2, Vector3(-0.52, 0, -0.42), -0.42)
	_die(3, Vector3(0.62, 0, -0.38), 0.55)
	await wait(6)


func set_table(extent: Vector2, felt: Color, share: float) -> void:
	get_viewport().msaa_2d = Viewport.MSAA_4X
	var room := TableRoom.new()
	add_child(room)
	room.size = extent
	room.set_felt(felt)
	room.room_share = share
	room.arrange(Rect2(0, -20, extent.x, extent.y + 100))


## Camada 3D transparente sobre o salão pintado.
func make_stage(extent: Vector2, from: Vector3, at: Vector3, fov: float, cast := false) -> void:
	stage = SubViewport.new()
	stage.size = Vector2i(extent)
	stage.transparent_bg = true
	stage.own_world_3d = true
	stage.msaa_3d = Viewport.MSAA_4X
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(stage)
	var camera := Camera3D.new()
	camera.fov = fov
	CUP.light(stage, camera, cast)
	camera.look_at_from_position(from, at)
	var picture := TextureRect.new()
	picture.texture = stage.get_texture()
	picture.size = extent
	add_child(picture)


func player(who: int, frame: int, rect: Rect2) -> void:
	var sheet: Texture2D = Gesture.SHEETS[who]
	var cell := sheet.get_size() / 4.0
	var region := AtlasTexture.new()
	region.atlas = sheet
	region.region = Rect2(Vector2(frame % 4, floori(frame / 4.0)) * cell, cell).grow(-1.5)
	var portrait := TextureRect.new()
	portrait.texture = region
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.position = rect.position
	portrait.size = rect.size
	add_child(portrait)


func _cup(at: Vector3, turn: Vector3) -> void:
	var cup := Node3D.new()
	stage.add_child(cup)
	CUP.build(cup)
	cup.position = at
	cup.rotation = turn


func _die(face: int, at: Vector3, yaw: float) -> void:
	CUP.shadow(stage, at + Vector3(0.08, 0.01, 0.08), 1.9)
	var pivot := Node3D.new()
	pivot.position = at + Vector3(0, 0.48, 0)
	pivot.rotation.y = yaw
	stage.add_child(pivot)
	var die: Dice3D = DIE.instantiate()
	die.dice_size = 0.96
	pivot.add_child(die)
	die.set_value_immediate(face)
	die.mesh_instance.material_override = PARTY.enamel(Color("ffb83a") if face == 5 else Color("efe2c8"))
