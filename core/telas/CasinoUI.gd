extends RefCounted

## Componentes comuns ao catálogo, ao perfil e ao menu de simuladores.
static func wheel() -> Control:
	return load("res://games/roleta_americana/RouletteWheel.gd").new()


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
		button.pressed.connect(activate)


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
	var value := WalletService.format_coins(WalletService.balance())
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
