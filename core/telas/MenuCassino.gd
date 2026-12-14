extends Control

## O aviso é modal mesmo com teclado ou leitor de tela. O catálogo só entra
## na árvore depois que a carteira confirma o aceite da versão vigente.
const MAIN_MENU := "res://core/telas/MainMenu.tscn"
const CASINO_UI := preload("res://core/telas/CasinoUI.gd")

var _reviewing := false
var _accept_failed := false


func _ready() -> void:
	_update_insets()
	get_viewport().size_changed.connect(_update_insets)
	WalletService.changed.connect(_refresh)
	LocaleManager.locale_changed.connect(_locale_changed)
	_refresh()


func _update_insets() -> void:
	var insets := JogosSafeArea.insets(get_viewport())
	var side := maxi(24, int((size.x - 820) / 2))
	$SafeArea.add_theme_constant_override("margin_top", 24 + ceili(insets.y))
	$SafeArea.add_theme_constant_override("margin_bottom", 24 + ceili(insets.w))
	$SafeArea.add_theme_constant_override("margin_left", side + ceili(insets.x))
	$SafeArea.add_theme_constant_override("margin_right", side + ceili(insets.z))


func _locale_changed(_locale: String) -> void:
	_refresh()


func _refresh() -> void:
	for child in $SafeArea.get_children():
		$SafeArea.remove_child(child)
		child.queue_free()
	var scroll := UIKit.rolagem()
	scroll.follow_focus = true
	$SafeArea.add_child(scroll)
	var column := UIKit.vbox(20)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(column)
	$Dimmer.visible = false

	if not WalletService.is_available() or not WalletService.is_healthy():
		column.alignment = BoxContainer.ALIGNMENT_CENTER
		if WalletService.is_available():
			var key := "ROULETTE_SYNC" if WalletService.network else "CASINO_INTEGRITY"
			column.add_child(UIKit.paragrafo(tr(key), UIKit.FONTE_CORPO, UIKit.TEXTO))
		column.add_child(_button("BtnVoltar", tr("CASINO_EXIT"), _exit_menu))
	elif _reviewing or (WalletService.is_unlocked() and not WalletService.can_play()):
		$Dimmer.visible = true
		column.alignment = BoxContainer.ALIGNMENT_CENTER
		column.add_child(_notice())
	else:
		column.add_child(_header())
		column.add_child(CASINO_UI.balance(self))
		if WalletService.can_play():
			if WalletService.network:
				column.add_child(UIKit.paragrafo(tr("WALLET_SHARED"), 25, UIKit.TEXTO))
			if WalletService.balance() < WalletService.MIN_CHIP:
				column.add_child(_other_games())
			column.add_child(UIKit.paragrafo(tr("CASINO_DESCRIPTION"), UIKit.FONTE_CORPO, UIKit.TEXTO))
			for game in GameCatalog.get_casino_games():
				column.add_child(_game_card(game))
		else:
			column.add_child(_locked_card())
			column.add_child(_other_games())


func _header() -> HBoxContainer:
	var row := UIKit.hbox()
	row.add_child(_button("BtnVoltar", tr("BTN_BACK"), _exit_menu))
	var title := UIKit.rotulo(tr("CASINO_TITLE"), UIKit.FONTE_TITULO, UIKit.OURO)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(UIKit.expandir(title))
	var settings := _button("BtnAjustes", "⚙", WalletService.show_settings.bind(self))
	settings.tooltip_text = tr("CASINO_SETTINGS_LABEL")
	settings.accessibility_name = settings.tooltip_text
	settings.add_theme_font_size_override("font_size", UIKit.FONTE_TITULO)
	row.add_child(settings)
	return row


func _locked_card() -> PanelContainer:
	var panel := UIKit.cartao()
	var column := UIKit.vbox(18)
	panel.add_child(column)
	var wheel := CASINO_UI.wheel()
	wheel.custom_minimum_size.y = 250
	column.add_child(wheel)
	var title := UIKit.rotulo("🎰 " + tr("CASINO_LOCKED"), UIKit.FONTE_SECAO, UIKit.OURO)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	column.add_child(UIKit.paragrafo(tr("CASINO_LOCK_HINT") % WalletService.UNLOCK_AT, UIKit.FONTE_CORPO, UIKit.TEXTO))
	CASINO_UI.add_progress(column)
	return panel


func _other_games() -> VBoxContainer:
	var column := UIKit.vbox(14)
	if WalletService.is_unlocked():
		column.add_child(UIKit.paragrafo(tr("CASINO_EMPTY"), UIKit.FONTE_CORPO, UIKit.TEXTO))
	var row := UIKit.hbox()
	row.add_child(UIKit.expandir(_button("BtnTabuleiro", tr("MENU_CAT_BOARD"),
		SceneManager.goto_scene.bind(BaseGame.MENU_TABULEIRO))))
	row.add_child(UIKit.expandir(_button("BtnCartas", tr("MENU_CAT_CARDS"),
		SceneManager.goto_scene.bind(BaseGame.MENU_CARTAS))))
	column.add_child(row)
	return column


func _game_card(game: GameDefinition) -> PanelContainer:
	var panel := UIKit.cartao()
	var column := UIKit.vbox(16)
	panel.add_child(column)
	if GameCatalog.game_id_of(game) == "roleta_americana":
		var wheel := CASINO_UI.wheel()
		wheel.custom_minimum_size.y = clampf(size.y * 0.36, 260, 480)
		column.add_child(wheel)
	else:
		var icon := UIKit.rotulo(game.icon, 100)
		icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(icon)
	var title := UIKit.rotulo(game.display_name(), UIKit.FONTE_TITULO, UIKit.OURO)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var hint := UIKit.paragrafo(game.display_description(), UIKit.FONTE_CORPO, UIKit.TEXTO)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(hint)
	var play := _button("Btn_" + GameCatalog.game_id_of(game), tr("CASINO_OPEN"), _open_game.bind(game), true)
	play.accessibility_name = "%s — %s" % [play.text, game.display_name()]
	column.add_child(play)
	return panel


func _open_game(game: GameDefinition) -> void:
	if not WalletService.can_play() or _reviewing:
		_refresh()
		return
	SceneManager.goto_scene(game.scene_path)


## Chamado pelo painel de configurações. Rever o aviso não altera o aceite.
func show_notice() -> void:
	_reviewing = true
	_refresh()


func _notice() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "AvisoCassino"
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	var column := UIKit.vbox(20)
	panel.add_child(column)
	var title := UIKit.rotulo(tr("CASINO_NOTICE_TITLE"), UIKit.FONTE_TITULO, UIKit.OURO)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	column.add_child(UIKit.paragrafo(tr("CASINO_NOTICE_COINS"), UIKit.FONTE_CORPO, UIKit.TEXTO))
	column.add_child(UIKit.paragrafo(tr("CASINO_NOTICE_SIMULATION"), UIKit.FONTE_CORPO, UIKit.TEXTO))
	if _reviewing:
		column.add_child(_button("BtnVoltar", tr("BTN_BACK"), _close_notice))
	else:
		if _accept_failed:
			column.add_child(UIKit.paragrafo(tr("CASINO_ACCEPT_FAILED"), UIKit.FONTE_CORPO, UIKit.OURO))
		column.add_child(_button("BtnAceitar", tr("CASINO_ACCEPT"), _accept_notice, true))
		column.add_child(_button("BtnVoltar", tr("CASINO_EXIT"), _exit_menu))
	return panel


func _accept_notice() -> void:
	_accept_failed = not WalletService.accept_notice()
	if _accept_failed:
		_refresh()


func _close_notice() -> void:
	_reviewing = false
	_refresh()


func _button(id: String, label: String, action: Callable, highlight: bool = false) -> Button:
	var b := UIKit.chip(label, UIKit.OURO) if highlight else UIKit.botao(label)
	b.name = id
	CASINO_UI.connect_action(b, action)
	if AudioManager:
		b.button_down.connect(AudioManager.play_click)
	return b


func _exit_menu() -> void:
	SceneManager.goto_scene(MAIN_MENU)


func voltar_do_aparelho() -> bool:
	if CASINO_UI.dismiss_panel(self):
		return true
	if _reviewing:
		_close_notice()
	else:
		_exit_menu()
	return true


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		voltar_do_aparelho()
