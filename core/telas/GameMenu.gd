class_name GameMenu
extends Control

## O catálogo: busca, categorias, favoritos e filtros, tudo a partir do
## GameCatalog.
##
## Tabuleiro, Cartas e Festa continuam cenas próprias porque o Voltar de cada
## jogo leva à categoria dele. As três são esta tela com outra categoria aberta,
## e trocar de categoria aqui dentro não troca de cena.
##
## Contrato para quem herda: definir `category` e `menu_scene_path` antes de
## chamar `super()` no `_ready`.

const GENERIC_GAME := "res://shared/ui/PlaceholderScreen.tscn"
const MAIN_MENU := "res://core/telas/MainMenu.tscn"

const CARD := preload("res://core/telas/GameCard.gd")
const UI := preload("res://core/telas/HubUI.gd")
const PAGE := preload("res://core/telas/HubPage.gd")
const SHEET := preload("res://core/telas/HubSheet.gd")
const GAME_SHEET := preload("res://core/telas/GameSheet.gd")

const ALL := &"all"
const FAVORITES := &"favorites"
## Tem tela própria, com carteira e aviso: a aba leva até ela.
const CASINO := &"casino"
const CATEGORIES := [
	[ALL, "FILTER_ALL"], [FAVORITES, "HUB_FAVORITES"],
	[&"board", "MENU_CAT_BOARD"], [&"cards", "MENU_CAT_CARDS"], [&"party", "MENU_CAT_PARTY"],
]

## Menor cartão em que o nome mais longo ainda cabe no piso de 26 px.
const CARD_WIDTH := 268.0

## A escolha do filtro sobrevive à partida, porque voltar de um jogo instancia o
## menu de novo. Não vai para o disco: um filtro de ontem, esquecido, parece
## jogo que sumiu do aplicativo.
static var _saved_mode := 0
static var _saved_progress := 0

## Altura desenhada da etiqueta de filtro; o toque continua com a altura mínima.
const CHIP_HEIGHT := 60.0

## Se o jogador já abriu aquele jogo alguma vez. `TODOS` não olha o perfil.
enum Progresso { TODOS, JOGADOS, NUNCA }

var category: StringName = ALL

## Caminho da própria cena. O PlaceholderScreen o lê para montar o voltar.
var menu_scene_path: String = "res://core/telas/MenuJogos.tscn"

## Bandeira de `GameDefinition.Mode`, ou 0 para "qualquer modo".
var filtro_modo: int = 0
var filtro_progresso: int = Progresso.TODOS

var _page: PAGE
var _search: LineEdit
var _filter: Button
var _tabs: HBoxContainer
## Os filtros ligados, no alto e fora da rolagem. Some quando não há nenhum.
var _chips: HBoxContainer
## Espera a digitação parar antes de remontar dezenas de cartões.
var _typing: Timer


func _ready() -> void:
	_ler_filtro_salvo()
	_page = PAGE.new()
	_page.setup("games")
	add_child(_page)
	_typing = Timer.new()
	_typing.one_shot = true
	_typing.wait_time = 0.12
	_typing.timeout.connect(_montar_lista)
	add_child(_typing)
	var toast := RewardToast.new()
	toast.name = "RewardToast"
	add_child(toast)
	_montar_topo()
	_montar_lista()
	_page.layout_changed.connect(func() -> void:
		_montar_topo()
		_montar_lista())


## Os jogos da categoria aberta, antes da busca e dos filtros.
func list_games() -> Array[GameDefinition]:
	match category:
		&"board": return GameCatalog.get_board_games()
		&"cards": return GameCatalog.get_card_games()
		&"party": return GameCatalog.get_party_games()
		FAVORITES:
			var out: Array[GameDefinition] = []
			for id: String in PlayerProfile.get_stat("favorite_games", []):
				var game := GameCatalog.find_by_id(id)
				if game != null:
					out.append(game)
			return out
	return GameCatalog.get_all_games()


static func get_game_intro_path(game: GameDefinition) -> String:
	if game.scene_path.begins_with("res://games/"):
		var parts := game.scene_path.split("/")
		if parts.size() >= 4:
			var intro := "res://games/%s/intro.jpg" % parts[3]
			if ResourceLoader.exists(intro):
				return intro
	return ""


# ------------------------------------------------------------------- o topo

## No telefone, busca em cima e categorias embaixo; em tela larga, lado a lado.
func _montar_topo() -> void:
	var typed := _search.text if _search != null else ""
	UI.clear(_page.top)
	var row := UIKit.hbox(12)
	_search = UI.field("Busca", tr("HUB_SEARCH"))
	_search.text = typed
	_search.clear_button_enabled = true
	_search.text_changed.connect(_on_search)
	_search.text_submitted.connect(func(_text: String) -> void: _search.release_focus())
	row.add_child(_search)
	_filter = UI.icon_button(TableGlyph.Kind.FILTER, tr("BTN_FILTERS"), _abrir_filtro)
	_filter.name = "BtnFiltro"
	row.add_child(_filter)

	var options := []
	for entry: Array in CATEGORIES:
		options.append([entry[0], tr(entry[1])])
	if WalletService.is_available():
		options.append([CASINO, tr("CASINO_TITLE")])
	_tabs = UI.choices(options, category, _on_category, "Categoria_")
	if not _page.wide:
		# Por extenso, a última aba sairia da tela do telefone.
		var favorites := _tabs.get_node("Categoria_favorites") as Button
		TableGlyph.apply(favorites, TableGlyph.Kind.STAR, tr("HUB_FAVORITES"))
		favorites.custom_minimum_size.x = UIKit.TOQUE_MIN
		favorites.size_flags_horizontal = Control.SIZE_FILL
	var strip := UI.strip(_tabs)
	if _page.wide:
		var line := UIKit.hbox(40)
		strip.custom_minimum_size.x = minf(780.0, _page.content_width() * 0.58)
		strip.size_flags_horizontal = Control.SIZE_FILL
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(strip)
		line.add_child(row)
		_page.top.add_child(line)
	else:
		_page.top.add_child(row)
		_page.top.add_child(strip)
	_chips = UIKit.hbox(10)
	_chips.name = "FiltrosAtivos"
	_page.top.add_child(_chips)


func _on_search(_text: String) -> void:
	_typing.start()


func _on_category(id: StringName) -> void:
	if id == CASINO:
		UI.select(_tabs, category)
		SceneManager.goto_scene(BaseGame.MENU_CASSINO, {"args": {"back": menu_scene_path}})
		return
	category = id
	_search.text = ""
	UI.select(_tabs, category)
	_page.scroll.scroll_vertical = 0
	_montar_lista()
	UI.fade_in(_page.body)


# ------------------------------------------------------------------ a lista

func _montar_lista() -> void:
	UI.clear(_page.body)
	var query := _plain(_search.text)
	# A busca olha o catálogo inteiro: quem digita o nome não sabe a categoria.
	UI.select(_tabs, ALL if query != "" else category)
	var games := _jogos_filtrados(query)
	_atualizar_filtro(games.size())
	if games.is_empty():
		_page.body.add_child(_vazio(query))
		return
	for section in _secoes(games, query):
		var block := UIKit.vbox(16)
		if section.title:
			var count: int = section.games.size()
			block.add_child(UI.section(tr(section.title), UI.counted("FILTER_COUNT_ONE", "FILTER_COUNT", count)))
		var grid := UI.grid(UI.columns_for(_page.content_width(), CARD_WIDTH, UI.GAP, 5))
		block.add_child(grid)
		for game: GameDefinition in section.games:
			grid.add_child(_create_game_card(game))
		_page.body.add_child(block)


func _secoes(games: Array[GameDefinition], query: String) -> Array[Dictionary]:
	if query != "" or category == FAVORITES:
		return [{"title": "", "games": games}]
	if category != ALL:
		return GameCatalog.sections(games)
	var out: Array[Dictionary] = []
	for entry: Array in CATEGORIES.slice(2):
		var part := games.filter(func(game: GameDefinition) -> bool: return game.category == entry[0])
		if not part.is_empty():
			out.append({"title": entry[1], "games": part})
	return out


func _jogos_filtrados(query: String, modo := filtro_modo, progresso := filtro_progresso) -> Array[GameDefinition]:
	var source := GameCatalog.get_all_games() if query != "" else list_games()
	var out: Array[GameDefinition] = []
	for game in source:
		if query != "" and not _matches(game, query):
			continue
		if modo != 0 and not game.has_mode(modo):
			continue
		if not _passa_no_progresso(game, progresso):
			continue
		out.append(game)
	return out


## Cada palavra vale em qualquer ordem: "poker texas" acha "Texas Hold’em".
func _matches(game: GameDefinition, query: String) -> bool:
	var text := _plain(game.display_name() + " " + tr(game.genre))
	for word in query.split(" ", false):
		if not text.contains(word):
			return false
	return true


## Sem acento e em minúsculas: "domino" acha "Dominó".
static func _plain(text: String) -> String:
	var out := text.strip_edges().to_lower()
	var from := "áàâãäéèêëíìîïóòôõöúùûüçñ’"
	var to := "aaaaaeeeeiiiiooooouuuucn'"
	for i in from.length():
		out = out.replace(from[i], to[i])
	return out


func _passa_no_progresso(game: GameDefinition, progresso: int) -> bool:
	if progresso == Progresso.TODOS:
		return true
	return _ja_jogou(game) == (progresso == Progresso.JOGADOS)


## Lê `per_game` direto em vez de chamar `PlayerProfile.game_stats()`: aquele
## cria a entrada do jogo quando ela não existe, e o menu gravaria estatística
## zerada do catálogo inteiro só por ter sido aberto.
func _ja_jogou(game: GameDefinition) -> bool:
	var id := GameCatalog.game_id_of(game)
	return int(PlayerProfile.per_game.get(id, {}).get("matches", 0)) > 0


func _create_game_card(game: GameDefinition) -> Button:
	var id := GameCatalog.game_id_of(game)
	var locked := PlayerProfile.level < game.unlock_level
	var line := "%s %d" % [tr("LEVEL"), game.unlock_level] if locked else tr(game.genre)
	var card := CARD.build_for(game, line, _on_game_pressed.bind(game))
	card.name = "Jogo_" + id
	if locked:
		CARD.badge(card, TableGlyph.Kind.LOCK, UI.TEXT)
	elif PlayerProfile.is_favorite(id):
		CARD.badge(card, TableGlyph.Kind.STAR_FULL, UI.ACCENT)
	return card


## Sem isto a tela ficaria vazia e sem explicação. Se a culpa é do filtro, o
## botão que o desfaz vem junto.
func _vazio(query: String) -> Control:
	var filtered := _filtros_ativos() > 0
	var text := tr("FILTER_EMPTY")
	if query != "":
		text = tr("FILTER_NO_RESULTS" if filtered else "HUB_NO_RESULTS") % _search.text.strip_edges()
	elif category == FAVORITES and not filtered:
		text = tr("HUB_FAVORITES_EMPTY")
	var panel := UI.empty(text)
	if filtered:
		var column := UIKit.vbox(20)
		var line := panel.get_child(0)
		panel.remove_child(line)
		column.add_child(line)
		var clear := UI.button(tr("FILTER_CLEAR"), _filtrar.bind(0, Progresso.TODOS), UI.Look.PRIMARY)
		clear.name = "BtnLimparFiltros"
		clear.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		column.add_child(clear)
		panel.add_child(column)
	return panel


# ------------------------------------------------------------------ o filtro

func _ler_filtro_salvo() -> void:
	filtro_modo = _saved_mode
	filtro_progresso = _saved_progress


func _filtrar(modo: int, progresso: int) -> void:
	filtro_modo = modo
	filtro_progresso = progresso
	_saved_mode = modo
	_saved_progress = progresso
	_page.scroll.scroll_vertical = 0
	_montar_lista()


func _filtros_ativos() -> int:
	return int(filtro_modo != 0) + int(filtro_progresso != Progresso.TODOS)


## Uma etiqueta por filtro ligado, com quantos jogos restaram. Tocar nela tira
## só aquele filtro.
func _atualizar_filtro(count: int) -> void:
	var on := _filtros_ativos() > 0
	UI.style(_filter)
	if on:
		_filter.add_theme_color_override("font_color", UI.ACCENT)
	_filter.queue_redraw()
	UI.clear(_chips)
	_chips.visible = on
	if filtro_modo != 0:
		_chips.add_child(_chip("FiltroModo", tr(_chave_do_modo(filtro_modo)),
			func() -> void: _filtrar(0, filtro_progresso)))
	if filtro_progresso != Progresso.TODOS:
		_chips.add_child(_chip("FiltroProgresso", tr(_chave_do_progresso(filtro_progresso)),
			func() -> void: _filtrar(filtro_modo, Progresso.TODOS)))
	var total := UI.trimmed(UI.counted("FILTER_COUNT_ONE", "FILTER_COUNT", count), UIKit.FONTE_MIUDA, UI.MUTED)
	total.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	total.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_chips.add_child(total)


func _chip(id: String, text: String, action: Callable) -> Button:
	var chip := UI.button("", action, UI.Look.QUIET)
	chip.name = id
	chip.accessibility_name = tr("FILTER_REMOVE") % text
	chip.set_meta("allow_overlay", true)
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		chip.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var plate := UI.box(UI.RAISED, UI.RADIUS_SMALL)
	var plate_down := UI.box(UI.PRESSED, UI.RADIUS_SMALL)
	chip.draw.connect(func() -> void:
		chip.draw_style_box(plate_down if chip.button_pressed else plate,
			Rect2(0, (chip.size.y - CHIP_HEIGHT) * 0.5, chip.size.x, CHIP_HEIGHT)))
	var row := UIKit.hbox(12)
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(UI.label(text, UIKit.FONTE_MIUDA))
	row.add_child(UI.icon(TableGlyph.Kind.CLOSE, 24, UI.MUTED))
	chip.add_child(row)
	chip.custom_minimum_size.x = row.get_combined_minimum_size().x + 36
	UIKit.ignorar_toque_dos_filhos(chip)
	return chip


func _chave_do_progresso(progresso: int) -> String:
	match progresso:
		Progresso.JOGADOS: return "FILTER_PLAYED"
		Progresso.NUNCA: return "FILTER_UNPLAYED"
	return "FILTER_ALL"


func _chave_do_modo(modo: int) -> String:
	match modo:
		GameDefinition.Mode.SOLO: return "FILTER_SOLO"
		GameDefinition.Mode.AI: return "FILTER_AI"
		GameDefinition.Mode.VERSUS: return "FILTER_VERSUS"
		GameDefinition.Mode.ONLINE: return "FILTER_NET"
	return "FILTER_ALL"


## Cada opção diz quantos jogos traz com o outro filtro como está, e a que não
## traz nenhum não se escolhe. A lista atrás já muda a cada toque.
func _abrir_filtro() -> void:
	var sheet := SHEET.new()
	sheet.name = "FiltroOverlay"
	sheet.title = tr("BTN_FILTERS")
	var clear := UI.button(tr("FILTER_CLEAR"), Callable())
	clear.name = "BtnLimpar"
	var done := UI.button("", sheet.close_sheet, UI.Look.PRIMARY)
	done.name = "BtnVerJogos"
	var options: Array[Button] = []
	var refresh := func() -> void:
		for option in options:
			_atualizar_opcao(option)
		var count := _jogos_filtrados(_plain(_search.text)).size()
		done.text = UI.counted("FILTER_SHOW_ONE", "FILTER_SHOW", count) if count > 0 else tr("FILTER_CLOSE")
		clear.disabled = _filtros_ativos() == 0
	var modes := [0, GameDefinition.Mode.SOLO, GameDefinition.Mode.AI,
		GameDefinition.Mode.VERSUS, GameDefinition.Mode.ONLINE]
	for group: Array in [["FILTER_MODE", "Modo_", modes],
			["FILTER_PROGRESS", "Progresso_", [Progresso.TODOS, Progresso.JOGADOS, Progresso.NUNCA]]]:
		var column := UIKit.vbox(12)
		column.add_child(UI.label(tr(group[0]), UIKit.FONTE_CORPO, UI.MUTED))
		var grid := UI.grid(2, 10)
		column.add_child(grid)
		sheet.content.add_child(column)
		var by_mode: bool = group[1] == "Modo_"
		for value: int in group[2]:
			var option := UI.button("", func() -> void:
				_filtrar(value if by_mode else filtro_modo, filtro_progresso if by_mode else value)
				refresh.call())
			option.name = group[1] + str(value)
			option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			option.set_meta(&"by_mode", by_mode)
			option.set_meta(&"value", value)
			grid.add_child(option)
			options.append(option)
	UI.connect_action(clear, func() -> void:
		_filtrar(0, Progresso.TODOS)
		refresh.call())
	for button: Button in [clear, done]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sheet.footer.add_child(button)
	refresh.call()
	sheet.open(self)


func _atualizar_opcao(option: Button) -> void:
	var value: int = option.get_meta(&"value")
	var by_mode: bool = option.get_meta(&"by_mode")
	var on := value == (filtro_modo if by_mode else filtro_progresso)
	var count := _jogos_filtrados(_plain(_search.text), value if by_mode else filtro_modo,
		filtro_progresso if by_mode else value).size()
	option.text = "%s · %d" % [tr(_chave_do_modo(value) if by_mode else _chave_do_progresso(value)), count]
	option.disabled = count == 0 and not on
	UI.style(option)
	if on:
		for state in ["normal", "hover"]:
			option.add_theme_stylebox_override(state, UI.ring(option.get_theme_stylebox(state), UI.ACCENT))


# ------------------------------------------------------------------ navegação

func _on_game_pressed(game: GameDefinition) -> void:
	var before := PlayerProfile.is_favorite(GameCatalog.game_id_of(game))
	var sheet: Control = GAME_SHEET.open(self, game, _jogar.bind(game))
	sheet.closed.connect(func() -> void:
		if PlayerProfile.is_favorite(GameCatalog.game_id_of(game)) != before:
			_montar_lista())


func _jogar(game: GameDefinition) -> void:
	if game.is_implemented and ResourceLoader.exists(game.scene_path):
		SceneManager.goto_scene(game.scene_path)
	else:
		SaveManager.set_setting("generic_game_title", game.title)
		SaveManager.set_setting("generic_game_intro", get_game_intro_path(game))
		SaveManager.set_setting("current_menu", menu_scene_path)
		SceneManager.goto_scene(GENERIC_GAME)


## O Voltar do aparelho fecha a folha aberta; sem nenhuma, sobe para o início.
func voltar_do_aparelho() -> bool:
	if not SHEET.dismiss(self):
		SceneManager.goto_scene(MAIN_MENU)
	return true


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		voltar_do_aparelho()
