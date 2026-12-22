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
const CATEGORIES := [
	[ALL, "FILTER_ALL"], [FAVORITES, "HUB_FAVORITES"],
	[&"board", "MENU_CAT_BOARD"], [&"cards", "MENU_CAT_CARDS"], [&"party", "MENU_CAT_PARTY"],
]

## Menor cartão em que o nome mais longo ainda cabe no piso de 26 px.
const CARD_WIDTH := 268.0

## Onde a escolha do filtro sobrevive à partida. Voltar de um jogo instancia o
## menu de novo; sem isto o filtro se desfaria toda vez que o jogador jogasse,
## que é justamente quando ele acabou de usá-lo.
const CHAVE_MODO := "menu_filtro_modo"
const CHAVE_PROGRESSO := "menu_filtro_progresso"

## Se o jogador já abriu aquele jogo alguma vez. `TODOS` não olha o perfil.
## Guardado como `int` porque vai e volta do disco em JSON, onde tipo de enum
## não sobrevive.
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
	_tabs = UI.choices(options, category, _on_category, "Categoria_")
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


func _on_search(_text: String) -> void:
	_typing.start()


func _on_category(id: StringName) -> void:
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
	_atualizar_filtro()
	if _filtros_ativos() > 0:
		_page.body.add_child(_resumo(games.size()))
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


func _jogos_filtrados(query: String) -> Array[GameDefinition]:
	var source := GameCatalog.get_all_games() if query != "" else list_games()
	var out: Array[GameDefinition] = []
	for game in source:
		if query != "" and not _plain(game.display_name() + " " + tr(game.genre)).contains(query):
			continue
		if filtro_modo != 0 and not game.has_mode(filtro_modo):
			continue
		if not _passa_no_progresso(game):
			continue
		out.append(game)
	return out


## Sem acento e em minúsculas: "domino" acha "Dominó".
static func _plain(text: String) -> String:
	var out := text.strip_edges().to_lower()
	var from := "áàâãäéèêëíìîïóòôõöúùûüçñ"
	var to := "aaaaaeeeeiiiiooooouuuucn"
	for i in from.length():
		out = out.replace(from[i], to[i])
	return out


func _passa_no_progresso(game: GameDefinition) -> bool:
	if filtro_progresso == Progresso.TODOS:
		return true
	return _ja_jogou(game) == (filtro_progresso == Progresso.JOGADOS)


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


## Sem isto a tela ficaria vazia e sem explicação, e o jogador não teria por
## onde desfazer.
func _vazio(query: String) -> Control:
	if query != "":
		return UI.empty(tr("HUB_NO_RESULTS") % _search.text.strip_edges())
	if category == FAVORITES and _filtros_ativos() == 0:
		return UI.empty(tr("HUB_FAVORITES_EMPTY"))
	return UI.empty(tr("FILTER_EMPTY"))


# ------------------------------------------------------------------ o filtro

func _ler_filtro_salvo() -> void:
	filtro_modo = int(SaveManager.get_setting(CHAVE_MODO, 0))
	filtro_progresso = int(SaveManager.get_setting(CHAVE_PROGRESSO, Progresso.TODOS))


func _filtrar(modo: int, progresso: int) -> void:
	filtro_modo = modo
	filtro_progresso = progresso
	SaveManager.set_setting(CHAVE_MODO, filtro_modo)
	SaveManager.set_setting(CHAVE_PROGRESSO, filtro_progresso)
	_montar_lista()


func _filtros_ativos() -> int:
	return int(filtro_modo != 0) + int(filtro_progresso != Progresso.TODOS)


func _atualizar_filtro() -> void:
	var on := _filtros_ativos() > 0
	UI.style(_filter, UI.Look.PRIMARY if on else UI.Look.PLAIN)
	_filter.queue_redraw()


## Diz que a lista está encurtada e por quê. Um filtro que sobrevive à partida
## sem aparecer na tela vira "sumiram jogos do meu aplicativo".
func _resumo(count: int) -> Control:
	var parts := PackedStringArray()
	if filtro_modo != 0:
		parts.append(tr(_chave_do_modo(filtro_modo)))
	if filtro_progresso != Progresso.TODOS:
		parts.append(tr("FILTER_PLAYED" if filtro_progresso == Progresso.JOGADOS else "FILTER_UNPLAYED"))
	parts.append(UI.counted("FILTER_COUNT_ONE", "FILTER_COUNT", count))
	var row := UIKit.hbox(12)
	row.add_child(UI.trimmed(" · ".join(parts), UIKit.FONTE_CORPO, UI.MUTED))
	row.add_child(UI.button(tr("FILTER_CLEAR"), _filtrar.bind(0, Progresso.TODOS)))
	return row


func _chave_do_modo(modo: int) -> String:
	match modo:
		GameDefinition.Mode.SOLO: return "FILTER_SOLO"
		GameDefinition.Mode.AI: return "FILTER_AI"
		GameDefinition.Mode.VERSUS: return "FILTER_VERSUS"
		GameDefinition.Mode.ONLINE: return "FILTER_NET"
	return "FILTER_ALL"


func _abrir_filtro() -> void:
	var sheet := SHEET.new()
	sheet.name = "FiltroOverlay"
	sheet.title = tr("BTN_FILTERS")
	var modes := [0, GameDefinition.Mode.SOLO, GameDefinition.Mode.AI,
		GameDefinition.Mode.VERSUS, GameDefinition.Mode.ONLINE]
	sheet.content.add_child(_opcoes("FILTER_MODE",
		modes.map(func(mode: int) -> Array: return [mode, _chave_do_modo(mode)]),
		filtro_modo, func(value: int) -> void: _filtrar(value, filtro_progresso)))
	sheet.content.add_child(_opcoes("FILTER_PROGRESS", [
		[Progresso.TODOS, "FILTER_ALL"], [Progresso.JOGADOS, "FILTER_PLAYED"], [Progresso.NUNCA, "FILTER_UNPLAYED"],
	], filtro_progresso, func(value: int) -> void: _filtrar(filtro_modo, value)))
	var done := UI.button(tr("FILTER_CLOSE"), sheet.close_sheet, UI.Look.PRIMARY)
	done.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet.footer.add_child(done)
	sheet.open(self)


func _opcoes(title: String, options: Array, current: int, action: Callable) -> Control:
	var column := UIKit.vbox(12)
	column.add_child(UI.label(tr(title), UIKit.FONTE_CORPO, UI.MUTED))
	var grid := UI.grid(2, 10)
	column.add_child(grid)
	var texts := options.map(func(option: Array) -> Array: return [option[0], tr(option[1])])
	# As opções nascem numa fileira e passam para a grade de duas colunas.
	var row := UI.choices(texts, current, func(value: int) -> void:
		UI.select(grid, value)
		action.call(value))
	for item in row.get_children():
		row.remove_child(item)
		for state in ["normal", "hover"]:
			(item.get_theme_stylebox(state) as StyleBoxFlat).bg_color = UI.RAISED
		grid.add_child(item)
	row.free()
	return column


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
