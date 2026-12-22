extends "res://tools/covers/cover_recipe.gd"

## Rei do Dragão contra dama do Tigre, logo depois da virada. A mesa é montada
## com as peças do jogo porque a cena só abre com a carteira do cassino liberada.


## As mesmas mãos sem as placas: a capa não leva texto. As figuras crescem para
## continuar legíveis no quadro pequeno do menu.
class QuietStage extends "res://shared/casino/CardStage.gd":
	func _draw_label(_side: int, _won: bool, _lost: bool) -> void:
		pass

	func _finished() -> bool:
		return false

	func _portrait_side() -> float:
		return 400.0

	func _portrait_rect(side: int) -> Rect2:
		var card := _landing(side, 0)
		var x := card.position.x - 392.0 if side == 0 else card.end.x - 8.0
		return Rect2(Vector2(x, 176), Vector2.ONE * 400.0)

	func _landing(side: int, _index: int) -> Rect2:
		return Rect2(size.x * 0.5 + (14.0 if side else -196.0), 336, 182, 258)


func compose() -> void:
	var extent := Vector2(get_tree().root.size)
	var room := TableRoom.new()
	add_child(room)
	room.size = extent
	room.set_felt(Color("43264a"))
	room.room_share = 0.56
	room.arrange(Rect2(0, 0, extent.x, extent.y + 80))
	await wait(2)

	var stage := QuietStage.new()
	add_child(stage)
	stage.setup(false)
	stage.dealer_side = 366.0
	stage.crown = 210.0
	stage.position = Vector2(0, 50)
	stage.size = Vector2(extent.x, 620)
	stage.render_deal({"winner": "dragon", "left_score": 13, "right_score": 12,
		"left": [{"rank": 13, "suit": "H"}], "right": [{"rank": 12, "suit": "S"}]}, 1.0, 1.0)
