extends GameMenu

## O catálogo aberto nos jogos de festa.

func _ready() -> void:
	category = &"party"
	menu_scene_path = BaseGame.MENU_FESTA
	super()
