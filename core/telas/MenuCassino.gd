extends Control

## O aviso é modal mesmo com teclado ou leitor de tela. O catálogo só entra
## na árvore depois que a carteira confirma o aceite da versão vigente.
const MAIN_MENU := "res://core/telas/MainMenu.tscn"
const CASINO_UI := preload("res://core/telas/CasinoUI.gd")
const CARD := preload("res://core/telas/GameCard.gd")
const UI := preload("res://core/telas/HubUI.gd")
const CARD_WIDTH := 316.0
const GAP := 16.0

var _reviewing := false
var _accept_failed := false
var _grid: GridContainer
## Tela que abriu o Cassino, para onde o Voltar leva.
var _back := MAIN_MENU


func on_scene_args(args: Dictionary) -> void:
	_back = str(args.get("back", MAIN_MENU))


func _ready() -> void:
	if WalletService.network:
		WalletService.network.fetch(0)
	_update_insets()
	get_viewport().size_changed.connect(_update_insets)
	WalletService.changed.connect(_refresh)
	LocaleManager.locale_changed.connect(_locale_changed)
	_refresh()


func _update_insets() -> void:
	var insets := JogosSafeArea.insets(get_viewport())
	var wide := WalletService.can_play() and not _reviewing
	var side := maxi(24, int((size.x - (1800 if wide else 820)) / 2))
	if is_instance_valid(_grid):
		_grid.columns = clampi(floori((size.x - 2 * side - insets.x - insets.z + GAP) / (CARD_WIDTH + GAP)), 1, 4)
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
	var root := UIKit.vbox(14)
	$SafeArea.add_child(root)
	var scroll := UIKit.rolagem()
	scroll.follow_focus = true
	root.add_child(scroll)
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
		var header := _header()
		root.add_child(header)
		root.move_child(header, 0)
		var tools := UIKit.hbox()
		root.add_child(tools)
		root.move_child(tools, 1)
		var balance := CASINO_UI.balance(self, WalletService.can_play())
		UI.style(balance)
		tools.add_child(UIKit.expandir(balance))
		if WalletService.can_play():
			tools.add_child(UIKit.expandir(_button("BtnHistory", tr("ROULETTE_HISTORY"), WalletService.show_history.bind(self))))
			if WalletService.balance() < WalletService.MIN_CHIP:
				column.add_child(_other_games())
			column.add_child(UI.paragraph(tr("CASINO_DESCRIPTION")))
			_grid = GridContainer.new()
			_grid.mouse_filter = MOUSE_FILTER_PASS
			_grid.add_theme_constant_override("h_separation", 16)
			_grid.add_theme_constant_override("v_separation", 16)
			column.add_child(_grid)
			for game in GameCatalog.get_casino_menu_games():
				_grid.add_child(_game_card(game))
		else:
			column.add_child(_locked_card())
			column.add_child(_other_games())
	_update_insets()


func _header() -> HBoxContainer:
	var row := UIKit.hbox()
	row.add_child(_button("BtnVoltar", tr("BTN_BACK"), _exit_menu))
	var title := UI.trimmed(tr("CASINO_TITLE"), UI.FONT_PAGE)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(title)
	var settings := _button("BtnAjustes", "", WalletService.show_settings.bind(self))
	TableGlyph.apply(settings, TableGlyph.Kind.FILTER, tr("CASINO_SETTINGS_LABEL"))
	row.add_child(settings)
	return row


func _locked_card() -> PanelContainer:
	var panel := UI.surface(24)
	var column := UIKit.vbox(18)
	panel.add_child(column)
	var wheel := CASINO_UI.wheel()
	wheel.custom_minimum_size.y = 250
	column.add_child(wheel)
	var title := UI.label(tr("CASINO_LOCKED"), UI.FONT_SECTION)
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


func _game_card(game: GameDefinition) -> Button:
	var id := GameCatalog.game_id_of(game)
	var config := WalletService.game_config(id)
	# Os dois pôqueres jogam com as fichas da própria mesa, sem aposta em PT.
	var own_chips := config.is_empty() and id in ["poker", "video_poker"]
	var available := game.is_implemented and (own_chips or not config.is_empty())
	var line := tr("CASINO_UNAVAILABLE")
	if available:
		line = tr("CASINO_TABLE_CHIPS") if own_chips else tr("CASINO_MINIMUM") % config.minimum
	var card := CARD.build_for(game, line, Callable())
	card.name = "Btn_" + id
	card.focus_mode = Control.FOCUS_ALL
	card.disabled = not available
	CASINO_UI.connect_action(card, _open_game.bind(game))
	if AudioManager:
		card.button_down.connect(AudioManager.play_click)
	return card


func _open_game(game: GameDefinition) -> void:
	if not WalletService.can_play() or _reviewing:
		_refresh()
		return
	SceneManager.goto_scene(game.scene_path, {"args": {"from_casino": true}})


## Chamado pelo painel de configurações. Rever o aviso não altera o aceite.
func show_notice() -> void:
	_reviewing = true
	_refresh()


func _notice() -> PanelContainer:
	var panel := UI.surface(28)
	panel.name = "AvisoCassino"
	var column := UIKit.vbox(20)
	panel.add_child(column)
	var title := UI.paragraph(tr("CASINO_NOTICE_TITLE"), UI.FONT_PAGE, UI.TEXT)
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
	if not _accept_failed and WalletService.network:
		WalletService.network.fetch(0)
	if _accept_failed:
		_refresh()


func _close_notice() -> void:
	_reviewing = false
	_refresh()


func _button(id: String, label: String, action: Callable, highlight: bool = false) -> Button:
	var b := UIKit.botao(label)
	UI.style(b, UI.Look.PRIMARY if highlight else UI.Look.PLAIN)
	b.name = id
	CASINO_UI.connect_action(b, action)
	if AudioManager:
		b.button_down.connect(AudioManager.play_click)
	return b


func _exit_menu() -> void:
	SceneManager.goto_scene(_back)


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
