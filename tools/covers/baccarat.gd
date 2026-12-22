extends "res://tools/covers/cover_recipe.gd"

## Um natural de 9 contra 8, com as fichas nas duas áreas. A mesa é montada com
## as peças do jogo porque a cena só abre com a carteira do cassino liberada.
const Stage := preload("res://shared/casino/CardStage.gd")
const Art := preload("res://shared/casino/TableArt.gd")


## As mesmas mãos sem as placas: a capa não leva texto.
class QuietStage extends "res://shared/casino/CardStage.gd":
	func _draw_label(_side: int, _won: bool, _lost: bool) -> void:
		pass


func compose() -> void:
	var extent := Vector2(get_tree().root.size)
	var room := TableRoom.new()
	add_child(room)
	room.size = extent
	room.set_felt(TableRoom.FELT_GREEN)
	room.room_share = 0.60
	room.arrange(Rect2(0, 0, extent.x, extent.y + 80))
	await wait(2)

	var stage := QuietStage.new()
	add_child(stage)
	stage.setup(true)
	stage.dealer_side = 392.0
	stage.crown = 326.0
	stage.position = Vector2(150, 58)
	stage.size = Vector2(extent.x - 300, 586)
	await stage.present({"winner": "player", "left_score": 9, "right_score": 8,
		"left": [{"rank": 9, "suit": "H"}, {"rank": 13, "suit": "S"}],
		"right": [{"rank": 1, "suit": "D"}, {"rank": 7, "suit": "C"}]}, false)

	var chips := Control.new()
	add_child(chips)
	chips.draw.connect(func() -> void:
		for pile in [[Vector2(112, 500), 6000], [Vector2(200, 588), 15000], [Vector2(74, 624), 3000],
				[Vector2(1168, 500), 25000], [Vector2(1080, 588), 2000], [Vector2(1206, 624), 7000]]:
			Art.draw_pile(chips, pile[0], 56.0, pile[1]))
