extends RefCounted

## Componentes comuns ao catálogo, ao perfil e ao menu de simuladores.
static func wheel() -> Control:
	return load("res://games/roleta_americana/RouletteWheel.gd").new()


static func keno_factor(tenths: int) -> String:
	var value := "%.1f" % (tenths / 10.0)
	if TranslationServer.get_locale().get_slice("_", 0) in ["pt", "es"]:
		return value.replace(".", ",")
	return value


static func summary(entry: Dictionary) -> String:
	match entry.game:
		"keno":
			var factor := str(entry.result.get("multiplier", 0))
			if entry.result.has("multiplier_tenths"):
				factor = keno_factor(entry.result.multiplier_tenths)
			return TranslationServer.translate("KENO_SCORE") % [entry.result.hits, entry.picks.size(), factor]
		"baccarat", "dragon_tiger":
			var winner := TranslationServer.translate("CARD_" + entry.result.winner.to_upper())
			return "%s  %d–%d" % [winner, entry.result.left_score, entry.result.right_score]
		"caca_niqueis":
			var names := PackedStringArray()
			for symbol: String in entry.result.symbols:
				names.append(TranslationServer.translate("SLOTS_" + symbol.to_upper()))
			return "%s · %d×" % [" / ".join(names), entry.result.multiplier]
		"roda_da_fortuna":
			var units: int = entry.result.half_units
			var half := "0.5" if TranslationServer.get_locale().begins_with("en") else "0,5"
			return "#%d · %s×" % [entry.result.segment + 1, half if units == 1 else str(units >> 1)]
		"roleta_americana":
			return "%s · %s" % [entry.pocket, TranslationServer.translate("ROULETTE_" + entry.color.to_upper())]
	return entry.game


static func payout_cents(entry: Dictionary) -> int:
	return entry.payout * 100 + entry.get("fraction_after", 0) - entry.get("fraction_before", 0)


static func round_result(entry: Dictionary) -> String:
	var payout := payout_cents(entry)
	var net: int = payout - entry.stake * 100
	return TranslationServer.translate("CASINO_RESULT").replace(" PT", "\u00a0PT") % [summary(entry), WalletService.format_cents(payout),
		("+" if net > 0 else "") + WalletService.format_cents(net)]


static func selection(entry: Dictionary) -> String:
	if entry.game == "keno":
		return "%s  →  %s" % [str(entry.picks), str(entry.result.drawn)]
	if entry.game in ["baccarat", "dragon_tiger"]:
		var sides := PackedStringArray()
		for id: String in entry.bets:
			sides.append("%s %s" % [TranslationServer.translate("CARD_" + id.to_upper()),
				WalletService.format_coins(entry.bets[id])])
		var hands := PackedStringArray()
		for hand: Array in [entry.result.left, entry.result.right]:
			var cards := PackedStringArray()
			for card: Dictionary in hand:
				cards.append("%s%s" % [CardArt2D.RANKS[card.rank - 1], {"H":"♥","D":"♦","C":"♣","S":"♠"}[card.suit]])
			hands.append(" ".join(cards))
		return "%s\n%s" % [" · ".join(sides), "   /   ".join(hands)]
	if entry.game == "roleta_americana":
		var table = load("res://games/roleta_americana/RouletteTable.gd")
		var lines := PackedStringArray()
		for id: String in entry.bets:
			lines.append("%s · %s PT" % [table.position_label(id), WalletService.format_coins(entry.bets[id])])
		return "\n".join(lines)
	return ""


static func connect_action(button: Button, action: Callable) -> void:
	# A emulação de mouse pode entregar pressed e tapped no mesmo quadro.
	# O teclado e a tecnologia assistiva também ativam pressed.
	var activate := func() -> void:
		var frame := Engine.get_process_frames()
		if not button.disabled and button.get_meta(&"activation", -1) != frame:
			button.set_meta(&"activation", frame)
			action.call()
	UIKit.conectar_toque(button, activate)
	if button.has_signal(&"tapped"):
		# Um toque cancelado ou filtrado pelo grupo não pode reaparecer
		# como pressed nativo. Teclado e acessibilidade continuam ativos.
		button.pressed.connect(func() -> void:
			if button is JogosTapButton and button.has_pointer_event():
				return
			activate.call()
		)


static func dismiss_panel(host: Node) -> bool:
	var panel := host.get_node_or_null("CasinoPanel")
	if panel == null:
		return false
	panel.dismiss()
	return true


static func coin_icon() -> Label:
	var coin := UIKit.rotulo("PT", UIKit.FONTE_MIUDA, Color("#523014"))
	coin.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	coin.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	coin.custom_minimum_size = Vector2(52, 52)
	coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	coin.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	var style := StyleBoxFlat.new()
	style.bg_color = UIKit.OURO
	style.border_color = Color("#ffe39b")
	style.set_border_width_all(3)
	style.set_corner_radius_all(26)
	style.shadow_color = Color("#87511a")
	style.shadow_offset = Vector2(0, 3)
	style.shadow_size = 1
	coin.add_theme_stylebox_override("normal", style)
	return coin


static func balance(host: Node, compact: bool = false) -> Button:
	var value := WalletService.format_balance()
	var button := UIKit.botao("")
	button.name = "BtnSaldo"
	button.tooltip_text = host.tr("CASINO_COINS_HINT")
	button.accessibility_name = host.tr("CASINO_HISTORY") % value
	button.accessibility_description = button.tooltip_text
	connect_action(button, WalletService.show_transactions.bind(host))

	var row := UIKit.hbox(10)
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 16
	row.offset_right = -16
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(coin_icon())
	if not compact:
		row.add_child(UIKit.expandir(UIKit.rotulo(host.tr("CASINO_COINS"))))
	var amount := UIKit.rotulo(value, UIKit.FONTE_SECAO, UIKit.OURO)
	amount.name = "Saldo"
	row.add_child(amount)
	if not compact:
		row.add_child(UIKit.rotulo("›", UIKit.FONTE_TITULO, UIKit.OURO_FRACO))
	else:
		# Antes de anexar a linha à árvore, o mínimo do Container ainda é zero.
		button.custom_minimum_size.x = 94.0 + amount.get_combined_minimum_size().x
	button.add_child(row)
	UIKit.ignorar_toque_dos_filhos(button)
	return button


## O saldo como porta do Cassino, para o topo do Início. Bloqueado, diz quanto
## falta; o extrato continua no Perfil e dentro do Cassino.
static func door(host: Node, action: Callable) -> Button:
	var locked := not WalletService.is_unlocked()
	var value := WalletService.format_balance()
	if locked:
		value = "%d/%d" % [WalletService.balance(), WalletService.UNLOCK_AT]
	var button := UIKit.botao("")
	button.name = "BtnMoedas"
	button.accessibility_name = "%s. %s" % [host.tr("CASINO_LOCKED" if locked else "CASINO_TITLE"),
		host.tr("CASINO_BALANCE") % value]
	button.tooltip_text = button.accessibility_name
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	connect_action(button, action)
	var row := UIKit.hbox(10)
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(coin_icon())
	var amount := UIKit.rotulo(value, UIKit.FONTE_SECAO, UIKit.OURO)
	amount.name = "Moedas"
	row.add_child(amount)
	button.custom_minimum_size.x = 94.0 + amount.get_combined_minimum_size().x
	button.add_child(row)
	UIKit.ignorar_toque_dos_filhos(button)
	return button


static func add_progress(column: VBoxContainer) -> void:
	var goal := WalletService.UNLOCK_AT
	var total := clampi(WalletService.balance(), 0, goal)
	var percent := roundi(100.0 * total / goal)
	var text := column.tr("CASINO_PROGRESS") % [total, goal, percent]
	var progress := UIKit.barra(total, goal, UIKit.OURO, 12.0)
	progress.name = "ProgressoCassino"
	progress.accessibility_name = text
	column.add_child(progress)
	column.add_child(UIKit.rotulo(text, UIKit.FONTE_MIUDA, UIKit.OURO_FRACO))
