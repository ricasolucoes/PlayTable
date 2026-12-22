extends Control

## O perfil do jogador: quem ele é, o que já fez e o que falta.
##
## O cabeçalho mostra o que foi escolhido na coleção: a mesa vira a faixa do
## alto e a moldura contorna o retrato. Embaixo, cinco abas:
##
##   Resumo      números gerais, mais jogados, atividade recente e liga
##   Jogos       cada jogo já tocado, com maestria e recorde
##   Conquistas  o catálogo, com barra de progresso
##   Missões     o que dá para fechar hoje e nesta semana
##   Coleção     mesas, versos de carta e molduras, com o que falta para abrir
##
## No telefone tudo rola junto e as abas param no alto. Em tela larga o
## cabeçalho fica parado numa coluna à esquerda.

const MAIN_MENU := "res://core/telas/MainMenu.tscn"
const CASINO_UI := preload("res://core/telas/CasinoUI.gd")
const CARD := preload("res://core/telas/GameCard.gd")
const UI := preload("res://core/telas/HubUI.gd")
const PAGE := preload("res://core/telas/HubPage.gd")
const SHEET := preload("res://core/telas/HubSheet.gd")
const GAME_SHEET := preload("res://core/telas/GameSheet.gd")
const AVATAR := preload("res://core/telas/AvatarBadge.gd")
const FRIENDS := preload("res://core/telas/FriendsPanel.gd")
const HOME := preload("res://core/telas/MainMenu.gd")
const Glyph := TableGlyph.Kind

const ABAS := [
	["overview", "PROFILE_TAB_OVERVIEW"], ["mastery", "HUB_GAMES"],
	["achievements", "PROFILE_TAB_ACHIEVEMENTS"], ["quests", "PROFILE_TAB_QUESTS"],
	["collection", "PROFILE_TAB_COLLECTION"],
]
const FAIXA := 200.0
const RETRATO := 156.0
const COLUNA := 500.0

const COLECAO := [["table", "HUB_TABLE_ITEMS"], ["card", "HUB_CARD_ITEMS"], ["avatar", "HUB_FRAME_ITEMS"]]
const FELTROS := {
	"felt_green": TableRoom.FELT_GREEN, "felt_burgundy": TableRoom.FELT_WINE,
	"felt_navy": TableRoom.FELT_NAVY, "felt_slate": TableRoom.FELT_SLATE,
	"felt_amber": TableRoom.FELT_AMBER, "wood_oak": Color("9a6a3a"),
	"wood_walnut": Color("5a3822"), "marble_white": Color("c9c4bb"),
	"marble_black": Color("26262b"),
}

var _aba := "overview"
var _page: PAGE
var _cabecalho: VBoxContainer
var _abas: HBoxContainer
## Guarda o lugar das abas no conteúdo quando elas param no alto.
var _vaga: Control
var _trilho: Panel
var _conteudo: VBoxContainer


func on_scene_args(args: Dictionary) -> void:
	_aba = str(args.get("tab", _aba))


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_page = PAGE.new()
	_page.setup("profile")
	add_child(_page)
	var toast := RewardToast.new()
	toast.name = "RewardToast"
	add_child(toast)
	_montar()
	_page.layout_changed.connect(_montar)
	WalletService.changed.connect(_atualizar_cabecalho)
	if GameEventBus:
		GameEventBus.quest_progressed.connect(func(_a: String, _b: int, _c: int) -> void: _atualizar_cabecalho())
		GameEventBus.achievement_unlocked.connect(func(_a: String) -> void: _atualizar_cabecalho())
		GameEventBus.xp_gained.connect(func(_a: int, _b: String) -> void: _atualizar_cabecalho())


# ----------------------------------------------------------------- estrutura

func _montar() -> void:
	UI.clear(_page.body)
	if _trilho != null:
		_trilho.queue_free()
		_trilho = null
	var options := []
	for aba: Array in ABAS:
		options.append([aba[0], tr(aba[1])])
	if FriendsService.enabled():
		options.insert(1, ["friends", tr("FRIENDS_TAB")])
	_abas = UI.choices(options, _aba, _trocar_aba, "Aba_")
	var tira := UI.strip(_abas)
	_cabecalho = UIKit.vbox(18)
	_conteudo = UIKit.vbox(28)
	_conteudo.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	if _page.wide:
		var row := UIKit.hbox(40)
		_cabecalho.custom_minimum_size.x = COLUNA
		_cabecalho.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(_cabecalho)
		var right := UIKit.vbox(24)
		right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		right.add_child(tira)
		right.add_child(_conteudo)
		row.add_child(right)
		_page.body.add_child(row)
	else:
		_page.body.add_child(_cabecalho)
		_vaga = Control.new()
		_vaga.custom_minimum_size.y = UIKit.TOQUE_MIN
		_vaga.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_page.body.add_child(_vaga)
		_page.body.add_child(_conteudo)
		_trilho = Panel.new()
		_trilho.name = "Abas"
		_trilho.set_meta("allow_overlay", true)
		_trilho.mouse_filter = Control.MOUSE_FILTER_PASS
		_trilho.add_theme_stylebox_override("panel", UI.box(UI.BACK, 0))
		_trilho.add_child(tira)
		_page.add_child(_trilho)
	_atualizar_cabecalho()
	_preencher()
	_prender_abas.call_deferred()


func _process(_delta: float) -> void:
	_prender_abas()


## As abas acompanham a vaga delas até encostar no alto, e param ali: numa lista
## de 56 conquistas o jogador precisa trocar de aba sem voltar ao começo.
func _prender_abas() -> void:
	if _trilho == null or not is_instance_valid(_vaga) or not _vaga.is_inside_tree():
		return
	var view := _page.scroll.get_global_rect()
	var spot := _vaga.get_global_rect()
	var y := maxf(spot.position.y, view.position.y + 8)
	_trilho.position = Vector2(view.position.x, y - 8) - _page.global_position
	_trilho.size = Vector2(view.size.x, UIKit.TOQUE_MIN + 16)
	var tira := _abas.get_parent() as Control
	tira.position = Vector2(spot.position.x - view.position.x, 8)
	tira.size = Vector2(spot.size.x, UIKit.TOQUE_MIN)


func _largura() -> float:
	return _page.content_width() - (COLUNA + 40.0 if _page.wide else 0.0)


func _trocar_aba(aba: String) -> void:
	_aba = aba
	UI.select(_abas, aba)
	_preencher()
	UI.fade_in(_conteudo)
	# Quem já tinha rolado volta ao começo da aba nova, com as abas no alto.
	if _trilho != null:
		var top := int(_vaga.position.y - 8)
		if _page.scroll.scroll_vertical > top:
			_page.scroll.scroll_vertical = top
	else:
		_page.scroll.scroll_vertical = 0


func _preencher() -> void:
	UI.clear(_conteudo)
	match _aba:
		"overview": _aba_resumo()
		"friends": _conteudo.add_child(FRIENDS.new(self))
		"mastery": _aba_jogos()
		"achievements": _aba_conquistas()
		"quests": _aba_missoes()
		"collection": _aba_colecao()


# ----------------------------------------------------------------- cabeçalho

func _atualizar_cabecalho() -> void:
	if _cabecalho == null:
		return
	UI.clear(_cabecalho)
	var r: Dictionary = EngagementManager.resumo()
	_cabecalho.add_child(_identidade())

	var goal := maxi(1, int(r["xp_next"]))
	var level := UIKit.vbox(8)
	var line := UIKit.hbox(12)
	line.add_child(UI.trimmed(tr("PROFILE_LEVEL") % r["level"], UI.FONT_SECTION))
	line.add_child(UI.label(tr("PROFILE_XP") % [r["xp"], goal], UIKit.FONTE_MIUDA, UI.MUTED))
	level.add_child(line)
	level.add_child(UI.bar(int(r["xp"]), goal, UI.ACCENT, 12))
	_cabecalho.add_child(level)

	var facts := UI.grid(2, 12)
	facts.add_child(UI.tile(tr("LEAGUE_" + str(r["league"]).to_upper()), tr("PROFILE_ELO") % r["elo"]))
	var days := int(r["streak"])
	facts.add_child(UI.tile(UI.counted("HUB_DAY_ONE", "HUB_DAY_MANY", days), tr("HUB_STREAK")))
	_cabecalho.add_child(facts)
	if WalletService.is_available() and WalletService.is_healthy():
		var balance := CASINO_UI.balance(self)
		UI.style(balance)
		var plate := balance.get_theme_stylebox("normal") as StyleBoxFlat
		plate.bg_color = UI.SURFACE
		_cabecalho.add_child(balance)


## Faixa com a mesa escolhida, retrato com a moldura e o nome.
func _identidade() -> Control:
	var host := Control.new()
	host.mouse_filter = Control.MOUSE_FILTER_PASS
	host.custom_minimum_size.y = FAIXA + 92
	host.set_meta("allow_overlay", true)
	var banner := Control.new()
	banner.name = "Faixa"
	banner.clip_contents = true
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(banner)
	var room := TableRoom.new()
	room.room_share = 0.66
	banner.add_child(room)
	room.set_felt(FELTROS.get(CollectionSystem.equipped("table"), TableRoom.FELT_GREEN))

	var picture := AVATAR.of_player(RETRATO)
	host.add_child(picture)
	var title := UI.trimmed(HOME.nome_do_jogador(), UI.FONT_PAGE)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	host.add_child(title)
	var edit := UI.icon_button(Glyph.EDIT, tr("HUB_EDIT_PROFILE"), _editar, UI.Look.QUIET)
	edit.name = "BtnEditar"
	host.add_child(edit)

	var place := func() -> void:
		# A faixa sangra até a borda da tela: a margem é da página, não dela.
		var margin := (_page.scroll.size.x - _page.content_width()) * 0.5
		banner.position = Vector2(-margin, -24)
		banner.size = Vector2(host.size.x + margin * (1.0 if _page.wide else 2.0), FAIXA + 24)
		room.arrange(Rect2(Vector2.ZERO, banner.size))
		picture.position = Vector2(16, FAIXA - RETRATO * 0.5)
		picture.size = Vector2.ONE * RETRATO
		var left := RETRATO + 36
		title.position = Vector2(left, FAIXA + 2)
		title.size = Vector2(host.size.x - left - UIKit.TOQUE_MIN - 8, UIKit.TOQUE_MIN)
		edit.position = Vector2(host.size.x - UIKit.TOQUE_MIN, FAIXA + 2)
		edit.size = Vector2.ONE * UIKit.TOQUE_MIN
	host.resized.connect(place)
	room.ready.connect(place)
	return host


func _editar() -> void:
	var sheet := SHEET.new()
	sheet.name = "EditarPerfil"
	sheet.title = tr("HUB_EDIT_PROFILE")
	sheet.content.add_child(UI.label(tr("HUB_NAME"), UIKit.FONTE_CORPO, UI.MUTED))
	var chosen := [str(PlayerProfile.get_stat("avatar", AVATAR.DEFAULT))]
	var field := UI.field("Nome", NetworkManager.player_name())
	field.max_length = PlayerProfile.NICKNAME_MAX
	field.text = PlayerProfile.nickname()
	sheet.content.add_child(field)
	sheet.content.add_child(UI.paragraph(tr("HUB_NAME_HINT")))
	sheet.content.add_child(UI.label(tr("HUB_AVATAR"), UIKit.FONTE_CORPO, UI.MUTED))
	var grid := UI.grid(4, 12)
	sheet.content.add_child(grid)
	for id: String in AVATAR.AVATARS:
		var picture := AVATAR.new(124)
		picture.avatar = id
		picture.frame = "frame_gold" if id == chosen[0] else ""
		var pick := UI.pressable(Callable(), 10, UI.SURFACE)
		pick.name = "Avatar_" + id
		UI.connect_action(pick, func() -> void:
			chosen[0] = id
			for other in grid.get_children():
				var face := other.get_node("Slot").get_child(0)
				face.frame = "frame_gold" if face.avatar == id else "")
		grid.add_child(pick)
		UI.fill(pick, picture, "%s: %s" % [tr("HUB_AVATAR"),
			GameCatalog.find_by_id(AVATAR.AVATARS[id][0]).display_name()])
	var save := UI.button(tr("HUB_SAVE"), func() -> void:
		PlayerProfile.set_nickname(field.text)
		PlayerProfile.set_stat("avatar", chosen[0])
		FriendsService.sync_avatar()
		sheet.close_sheet()
		_atualizar_cabecalho(), UI.Look.PRIMARY)
	save.name = "BtnSalvar"
	save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet.footer.add_child(save)
	sheet.open(self)


# -------------------------------------------------------------------- resumo

func _aba_resumo() -> void:
	var next: Dictionary = EngagementManager.proximo_marco()
	if not next.is_empty():
		var panel := UI.surface(22)
		var column := UIKit.vbox(14)
		panel.add_child(column)
		column.add_child(UI.paragraph(tr(str(next["texto_key"])) % next["args"], UIKit.FONTE_CORPO, UI.TEXT))
		column.add_child(UI.bar(int(round(float(next["frac"]) * 100.0)), 100))
		_conteudo.add_child(panel)

	var matches := int(PlayerProfile.get_stat("total_matches", 0))
	var wins := int(PlayerProfile.get_stat("total_wins", 0))
	var tiles := UI.grid(UI.columns_for(_largura(), 310.0, 12, 3), 12)
	for entry: Array in [
		[str(matches), "PROFILE_MATCHES"],
		[str(wins), "PROFILE_WINS"],
		["%d%%" % roundi(100.0 * wins / matches) if matches > 0 else "0%", "PROFILE_WINRATE"],
		[str(int(PlayerProfile.get_stat("total_losses", 0))), "HUB_LOSSES"],
		[str(int(PlayerProfile.get_stat("total_draws", 0))), "HUB_DRAWS"],
		[str(int(PlayerProfile.get_stat("best_win_streak", 0))), "HUB_BEST_RUN"],
	]:
		tiles.add_child(UI.fact(entry[0], tr(entry[1])))
	_conteudo.add_child(tiles)

	var row := UI.grid(2 if _largura() > 1000.0 else 1, 28)
	_conteudo.add_child(row)
	row.add_child(_atividade())
	var favorites := PlayerProfile.most_played(3)
	if not favorites.is_empty():
		var block := UIKit.vbox(16)
		block.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		block.add_child(UI.section(tr("HUB_MOST_PLAYED")))
		for id in favorites:
			block.add_child(_linha_jogo(id))
		row.add_child(block)
	row.add_child(_liga())
	if PlayGamesManager.is_available() or PlayGamesManager.is_logged_in():
		row.add_child(_play_games())
	else:
		_conteudo.add_child(UI.paragraph(tr("PGS_OFFLINE")))


func _atividade() -> Control:
	var block := UIKit.vbox(16)
	block.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	block.add_child(UI.section(tr("HUB_ACTIVITY")))
	var entries := PlayerProfile.match_history().filter(func(entry: Dictionary) -> bool:
		return GameCatalog.find_by_id(str(entry.get("game", ""))) != null)
	if entries.is_empty():
		block.add_child(UI.empty(tr("HUB_ACTIVITY_EMPTY")))
		return block
	var panel := UI.surface(18)
	var list := UIKit.vbox(18)
	panel.add_child(list)
	for entry: Dictionary in entries.slice(0, 6):
		list.add_child(GAME_SHEET.match_line(entry))
	block.add_child(panel)
	return block


func _liga() -> Control:
	var now: Dictionary = LeagueSystem.get_current_league()
	var next: Dictionary = LeagueSystem.next_league()
	var progress: Vector2i = LeagueSystem.league_progress()
	var block := UIKit.vbox(16)
	block.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	block.add_child(UI.section(tr("PROFILE_LEAGUE"), tr("LEAGUE_" + str(now["id"]).to_upper())))
	var panel := UI.surface(22)
	var column := UIKit.vbox(14)
	panel.add_child(column)
	column.add_child(UI.bar(progress.x, progress.y, UI.ACCENT, 12))
	column.add_child(UI.paragraph(tr("PROFILE_TOP_LEAGUE") if next.is_empty()
		else tr("PROFILE_NEXT_LEAGUE") % [maxi(0, progress.y - progress.x), tr("LEAGUE_" + str(next["id"]).to_upper())]))
	block.add_child(panel)
	return block


## Só aparece onde o Play Games existe.
func _play_games() -> Control:
	var panel := UI.surface(22)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var column := UIKit.vbox(12)
	panel.add_child(column)
	if PlayGamesManager.is_logged_in():
		column.add_child(UI.paragraph(tr("PGS_SIGNED_IN") % PlayGamesManager.player_name(), UIKit.FONTE_CORPO, UI.TEXT))
		column.add_child(UI.button(tr("PGS_ACHIEVEMENTS"), PlayGamesManager.show_achievements))
		column.add_child(UI.button(tr("PGS_LEADERBOARDS"), PlayGamesManager.show_all_leaderboards))
	else:
		column.add_child(UI.paragraph(tr("PGS_OFFLINE"), UIKit.FONTE_CORPO, UI.TEXT))
		column.add_child(UI.button(tr("HUB_PGS_SIGN_IN"), PlayGamesManager.sign_in_interactive))
	var waiting := PlayGamesManager.queued_count()
	if waiting > 0:
		column.add_child(UI.paragraph(tr("PGS_SYNC_PENDING") % waiting))
	return panel


# --------------------------------------------------------------------- jogos

func _aba_jogos() -> void:
	var tracks: Array = MasteryEngine.mastery_for_ui()
	if tracks.is_empty():
		_conteudo.add_child(UI.empty(tr("PROFILE_NO_MASTERY")))
		return
	_conteudo.add_child(UI.section(tr("PROFILE_GAMES_TRIED"),
		"%d / %d" % [tracks.size(), GameCatalog.get_all_games().size()]))
	var grid := UI.grid(UI.columns_for(_largura(), 560.0, UI.GAP, 2))
	for track: Dictionary in tracks:
		grid.add_child(_linha_jogo(str(track["id"])))
	_conteudo.add_child(grid)


func _linha_jogo(id: String) -> Button:
	var game := GameCatalog.find_by_id(id)
	var host := UI.pressable(_abrir_jogo.bind(game), 14)
	host.name = "Trilha_" + id
	var row := UIKit.hbox(18)
	row.add_child(UI.thumb(CARD.art_of(game), Vector2(176, 112)))
	var texts := UIKit.vbox(4)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	texts.add_child(UI.trimmed(game.display_name(), 30))
	texts.add_child(UI.trimmed(GAME_SHEET.tally(id), UIKit.FONTE_MIUDA, UI.MUTED))
	var line := UIKit.hbox(12)
	line.add_child(UI.label(tr("PROFILE_MASTERY_LEVEL") % MasteryEngine.get_mastery_level(id), UIKit.FONTE_MIUDA, UI.TEXT))
	var bar := UI.bar(MasteryEngine.get_mastery_xp(id), MasteryEngine.xp_for_next(id))
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(bar)
	texts.add_child(line)
	row.add_child(texts)
	UI.fill(host, row, "%s, %s" % [game.display_name(), GAME_SHEET.tally(id)])
	return host


func _abrir_jogo(game: GameDefinition) -> void:
	GAME_SHEET.open(self, game, SceneManager.goto_scene.bind(game.scene_path))


# ---------------------------------------------------------------- conquistas

func _aba_conquistas() -> void:
	var total := AchievementEngine.total_count()
	var open := AchievementEngine.unlocked_count()
	var head := UIKit.vbox(12)
	head.add_child(UI.section(tr("PROFILE_ACH_COUNT") % [open, total], "%d%%" % roundi(100.0 * open / maxi(1, total))))
	head.add_child(UI.bar(open, total, UI.ACCENT, 12))
	_conteudo.add_child(head)

	var catalog: Array = AchievementEngine.catalog_for_ui()
	var near: Array = AchievementEngine.closest_to_unlock(3).map(func(item: Dictionary) -> String: return item["id"])
	if not near.is_empty():
		_conteudo.add_child(_grupo(tr("HUB_CLOSEST"),
			catalog.filter(func(item: Dictionary) -> bool: return item["id"] in near)))
	var groups := {}
	for item: Dictionary in catalog:
		var key := "segredos" if item["hidden"] else str(item["cat"])
		groups.get_or_add(key, []).append(item)
	for key: String in groups:
		_conteudo.add_child(_grupo(tr("CAT_" + key.to_upper()), groups[key]))


func _grupo(title: String, items: Array) -> Control:
	var block := UIKit.vbox(16)
	var done := items.filter(func(item: Dictionary) -> bool: return item["unlocked"]).size()
	block.add_child(UI.section(title, "%d / %d" % [done, items.size()]))
	var panel := UI.surface(22)
	var grid := UI.grid(UI.columns_for(_largura(), 560.0, 40, 2), 28)
	panel.add_child(grid)
	for item: Dictionary in items:
		var line := GAME_SHEET.achievement_line(item)
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(line)
	block.add_child(panel)
	return block


# ------------------------------------------------------------------- missões

func _aba_missoes() -> void:
	for scope: Array in [["daily", "PROFILE_DAILY"], ["weekly", "PROFILE_WEEKLY"]]:
		var quests: Array = QuestEngine.quests_for_ui(scope[0])
		if quests.is_empty():
			continue
		var done := quests.filter(func(quest: Dictionary) -> bool: return quest["completed"]).size()
		var block := UIKit.vbox(16)
		block.add_child(UI.section(tr(scope[1]), "%d / %d" % [done, quests.size()]))
		var panel := UI.surface(22)
		var list := UIKit.vbox(24)
		panel.add_child(list)
		for quest: Dictionary in quests:
			list.add_child(HOME.linha_missao(quest))
		block.add_child(panel)
		_conteudo.add_child(block)
	if _conteudo.get_child_count() == 0:
		_conteudo.add_child(UI.empty(tr("PROFILE_NO_QUESTS")))


# ------------------------------------------------------------------- coleção

func _aba_colecao() -> void:
	for group: Array in COLECAO:
		var items: Array = CollectionSystem.collection_for_ui(group[0])
		var open := items.filter(func(item: Dictionary) -> bool: return item["unlocked"]).size()
		var block := UIKit.vbox(16)
		block.add_child(UI.section(tr(group[1]), "%d / %d" % [open, items.size()]))
		var grid := UI.grid(UI.columns_for(_largura(), 300.0, UI.GAP, 4))
		for item: Dictionary in items:
			grid.add_child(_item(item))
		block.add_child(grid)
		_conteudo.add_child(block)


## O item fechado mostra o que falta: esconder a condição transforma a coleção
## em loteria.
func _item(item: Dictionary) -> Button:
	var open: bool = item["unlocked"]
	var worn: bool = item["equipped"]
	var host := UI.pressable(_equipar.bind(str(item["id"])), 14)
	host.name = "Item_" + str(item["id"])
	host.disabled = not open
	if worn:
		for state in ["normal", "hover", "pressed"]:
			host.add_theme_stylebox_override(state, UI.ring(UI.box(UI.SURFACE), UI.ACCENT))
	var column := UIKit.vbox(10)
	var sample := Control.new()
	sample.custom_minimum_size.y = 130
	sample.modulate.a = 1.0 if open else 0.4
	sample.draw.connect(_amostra.bind(sample, item))
	column.add_child(sample)
	var texts := UIKit.vbox(0)
	texts.add_child(UI.trimmed(tr(str(item["name_key"])), UIKit.FONTE_CORPO, UI.TEXT if open else UI.MUTED))
	var state := tr("PROFILE_EQUIPPED") if worn else (tr("PROFILE_EQUIP") if open else _condicao(item["rule"]))
	texts.add_child(UI.trimmed(state, UIKit.FONTE_MIUDA, UI.ACCENT if worn else UI.MUTED))
	column.add_child(texts)
	UI.fill(host, column, "%s, %s" % [tr(str(item["name_key"])), state])
	return host


func _amostra(sample: Control, item: Dictionary) -> void:
	var id := str(item["id"])
	match str(item["kind"]):
		"table":
			var color: Color = FELTROS.get(id, UI.RAISED)
			sample.draw_style_box(UI.ring(UI.box(color if color.a > 0 else Color("0d6b3c"), UI.RADIUS_SMALL),
				TableStyle.BRASS), Rect2(Vector2.ZERO, sample.size))
		"card":
			var extent := Vector2(sample.size.y / 1.4, sample.size.y)
			CardArt2D.draw_back(sample, Rect2((sample.size - extent) * 0.5, extent), CardArt2D.back_tint(id))
		"avatar":
			sample.draw_arc(sample.size * 0.5, sample.size.y * 0.5 - 8, 0, TAU, 64, AVATAR.FRAMES.get(id, UI.LINE), 12, true)


func _condicao(rule: Dictionary) -> String:
	match str(rule.get("type", "")):
		"level": return tr("UNLOCK_LEVEL") % int(rule.get("value", 1))
		"streak": return tr("UNLOCK_STREAK") % int(rule.get("value", 1))
		"mastery": return tr("UNLOCK_MASTERY") % int(rule.get("value", 1))
		"league": return tr("UNLOCK_LEAGUE") % tr("LEAGUE_" + str(rule.get("value", "")).to_upper())
		"achievement": return tr("UNLOCK_ACHIEVEMENT") % tr(str(rule.get("value", "")) + "_NAME")
	return tr("UNLOCK_DEFAULT")


func _equipar(item_id: String) -> void:
	if CollectionSystem.equip(item_id):
		_atualizar_cabecalho()
		_preencher()


# ----------------------------------------------------------------- navegação

## O Voltar do aparelho fecha a folha ou o painel aberto; depois, sobe.
func voltar_do_aparelho() -> bool:
	if not SHEET.dismiss(self) and not CASINO_UI.dismiss_panel(self):
		SceneManager.goto_scene(MAIN_MENU)
	return true


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		voltar_do_aparelho()
