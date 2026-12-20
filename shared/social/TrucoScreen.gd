extends "res://shared/social/CardScreen.gd"


func _pending() -> bool:
	return state.buttons.any(func(entry: Dictionary) -> bool: return entry.action == "fold")


func _table(parent: Container, width: float, moving: bool) -> void:
	var message: String = state.message
	if _pending():
		# O placar informa o valor já aceito, inclusive após uma contraoferta.
		var cost := str(state.score).get_slice("Vale ", 1)
		var warning := local_text("Se correr, elas ganham %s.", "If you fold, they score %s.", "Si te retiras, suman %s.") % cost
		# Na mão de onze preservar a instrução sobre as cartas de Caio.
		state.message = warning if " pediu " in state.status else message + " " + warning
	super._table(parent, width, moving)
	state.message = message


func _lineup(parent: VBoxContainer, cards: Array, width: float, limit: float, hand: bool, moving: bool) -> void:
	if hand:
		if _pending():
			parent.add_child(label(local_text("Aguardando resposta", "Awaiting response", "Esperando respuesta"), 24))
		super._lineup(parent, cards, width, limit, hand, moving)
		if _pending():
			parent.get_child(-1).modulate.a = 0.65
		return
	# As cartas da mesa são apenas para leitura. Manter a ordem em uma linha
	# mesmo quando quatro alvos de toque não caberiam lado a lado.
	var row := UIKit.hbox(GAP)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	parent.add_child(row)
	var span := minf(limit, floorf((width + GAP) / cards.size()) - GAP)
	if size.y <= 960:
		span = minf(span, 110)
	for i in cards.size():
		row.add_child(_card(cards[i], span, moving, i))


func button(text: String, action: Callable, main: bool = false) -> Button:
	return super.button(text, action, main and not (state.has("buttons") and _pending()))
