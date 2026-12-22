extends GameMenu

## O catálogo aberto nos jogos de cartas.

func _ready() -> void:
	category = &"cards"
	menu_scene_path = BaseGame.MENU_CARTAS
	super()
