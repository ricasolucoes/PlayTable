extends "res://shared/social/CardScreen.gd"


func play(action: String) -> bool:
	if not super.play(action):
		return false
	# Ao abrir a próxima vaza o motor ainda envia o resultado da anterior.
	if action == "next" and state.buttons.is_empty() and not state.over:
		state.message = "Vazas ganhas / palpite de cada jogador."
	return true


func _insets() -> void:
	super._insets()
	if size.x > size.y:
		var inset := JogosSafeArea.insets(get_viewport())
		var side := maxi(24, mini(int(size.x * 0.08), int((size.x - 912) * 0.5)))
		_safe.add_theme_constant_override("margin_left", side + ceili(inset.x))
		_safe.add_theme_constant_override("margin_right", side + ceili(inset.z))


func _table(parent: Container, width: float, moving: bool) -> void:
	var raw := state
	state = raw.duplicate(true)
	# A legenda da vira já contém a carta e a manilha.
	if size.y < 1100 or _wide:
		state.rows[0].cards.clear()
	var legend := local_text("Vazas / palpite", "Tricks / bid", "Bazas / pronóstico")
	state.rows[2].title = legend + "\n" + state.rows[2].title
	if state.buttons.is_empty() and not state.over:
		state.message = ""
	super._table(parent, width, moving)
	state = raw


func _lineup(parent: VBoxContainer, cards: Array, width: float, limit: float, hand: bool, moving: bool) -> void:
	if not hand and size.y < 1100:
		limit = 72
		# As cartas públicas não são alvos. Quatro de 72 cabem em uma linha.
		if width >= 4 * limit + 3 * GAP:
			width = maxf(width, 4 * UIKit.TOQUE_MIN + 3 * GAP)
	super._lineup(parent, cards, width, limit, hand, moving)
