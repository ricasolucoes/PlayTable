extends GutHookScript


## O último teste pode terminar com efeitos tocando. Espere o mixer processar
## a parada antes de encerrar o Godot, inclusive com o driver de áudio dummy.
func run() -> void:
	for player in AudioManager.sfx_players:
		if is_instance_valid(player):
			player.stop()
			player.stream = null
	await gut.get_tree().create_timer(0.25).timeout
