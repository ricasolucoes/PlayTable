extends GameMenu

## O catálogo aberto nos jogos de tabuleiro.

func _ready() -> void:
	category = &"board"
	menu_scene_path = BaseGame.MENU_TABULEIRO
	super()
