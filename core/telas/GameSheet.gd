extends RefCounted

## A página de um jogo: capa, do que se trata, como se joga, o que o jogador já
## fez nele e as duas portas de entrada (jogar aqui ou em rede).

const UI := preload("res://core/telas/HubUI.gd")
const SHEET := preload("res://core/telas/HubSheet.gd")
const CARD := preload("res://core/telas/GameCard.gd")
const LOBBY := "res://core/telas/LobbyScreen.tscn"
const Glyph := TableGlyph.Kind

const MODES := [
	[GameDefinition.Mode.SOLO, "TAG_MODE_SOLO"],
	[GameDefinition.Mode.AI, "TAG_MODE_AI"],
	[GameDefinition.Mode.VERSUS, "TAG_MODE_VERSUS"],
]


## `play` abre a partida; quem chama decide o que fazer com jogo indisponível.
static func open(host: Control, game: GameDefinition, play: Callable) -> Control:
	var id := GameCatalog.game_id_of(game)
	var sheet := SHEET.new()
	sheet.name = "PaginaDoJogo"
	sheet.title = game.display_name()
	var wide := host.size.x >= UI.WIDE
	sheet.span = 1080.0 if wide else 760.0

	var art := UI.cover(CARD.art_of(game), Vector4.ONE * UI.RADIUS)
	art.name = "Capa"
	art.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	art.custom_minimum_size.y = 300 if wide else 330
	var about := UIKit.vbox(16)
	about.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if wide:
		var row := UIKit.hbox(28)
		row.add_child(art)
		row.add_child(about)
		sheet.content.add_child(row)
	else:
		sheet.content.add_child(art)
		sheet.content.add_child(about)

	if game.description != "":
		about.add_child(UI.paragraph(game.display_description(), UIKit.FONTE_CORPO, UI.TEXT))
	about.add_child(UI.paragraph(facts(game)))
	about.add_child(_numbers(id))

	var awards := _achievements(id)
	if awards != null:
		sheet.content.add_child(awards)
	var matches := PlayerProfile.match_history(id, 5)
	if not matches.is_empty():
		var list := UIKit.vbox(12)
		list.add_child(UI.section(sheet.tr("HUB_LAST_MATCHES")))
		for entry: Dictionary in matches:
			list.add_child(match_line(entry, false))
		sheet.content.add_child(list)

	var locked := PlayerProfile.level < game.unlock_level
	var star := UI.icon_button(Glyph.STAR, "", Callable())
	star.name = "BtnFavorito"
	_paint_star(star, PlayerProfile.is_favorite(id))
	UI.connect_action(star, func() -> void: _paint_star(star, PlayerProfile.toggle_favorite(id)))
	sheet.footer.add_child(star)
	if game.has_mode(GameDefinition.Mode.ONLINE):
		var net := UI.button(sheet.tr("HUB_ONLINE"), func() -> void:
			SceneManager.goto_scene(LOBBY, {"args": {"game_id": id}}))
		net.name = "BtnJogarOnline"
		net.accessibility_name = sheet.tr("HUB_PLAY_ONLINE")
		net.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sheet.footer.add_child(net)
	var go := UI.button(sheet.tr("HUB_PLAY") if not locked else "%s %d" % [sheet.tr("LEVEL"), game.unlock_level],
		play, UI.Look.PRIMARY)
	go.name = "BtnJogar"
	go.disabled = locked
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	go.size_flags_stretch_ratio = 1.6
	sheet.footer.add_child(go)
	sheet.open(host)
	return sheet


## "Estratégia · vs IA · 2 Jogadores · Online: 2 a 4 pessoas"
static func facts(game: GameDefinition) -> String:
	var parts := PackedStringArray()
	if game.genre != "":
		parts.append(TranslationServer.translate(game.genre))
	for mode: Array in MODES:
		if game.has_mode(mode[0]):
			parts.append(TranslationServer.translate(mode[1]))
	if game.net_max > game.net_min:
		parts.append(String(TranslationServer.translate("HUB_NET_RANGE")) % [game.net_min, game.net_max])
	elif game.net_max > 0:
		parts.append(String(TranslationServer.translate("HUB_NET_SEATS")) % game.net_max)
	return " · ".join(parts)


## "12 partidas · 7 vitórias"
static func tally(id: String) -> String:
	var numbers: Dictionary = PlayerProfile.per_game.get(id, {})
	return "%s · %s" % [
		UI.counted("HUB_MATCH_ONE", "HUB_MATCH_MANY", int(numbers.get("matches", 0))),
		UI.counted("HUB_WIN_ONE", "HUB_WIN_MANY", int(numbers.get("wins", 0)))]


static func _numbers(id: String) -> Control:
	# `per_game` direto: `game_stats()` criaria a entrada de um jogo nunca aberto.
	var numbers: Dictionary = PlayerProfile.per_game.get(id, {})
	if int(numbers.get("matches", 0)) == 0:
		return UI.paragraph(TranslationServer.translate("HUB_NOT_PLAYED"))
	var column := UIKit.vbox(10)
	var row := UIKit.hbox(12)
	row.add_child(UI.trimmed(tally(id)))
	row.add_child(UI.label(String(TranslationServer.translate("PROFILE_MASTERY_LEVEL"))
		% MasteryEngine.get_mastery_level(id), UIKit.FONTE_CORPO, UI.ACCENT))
	column.add_child(row)
	column.add_child(UI.bar(MasteryEngine.get_mastery_xp(id), MasteryEngine.xp_for_next(id)))
	var best := LeaderboardSync.personal_best(id)
	if best != "":
		column.add_child(UI.paragraph(String(TranslationServer.translate("HUB_RECORD")) % best))
	return column


## Conquistas cuja regra aponta para este jogo.
static func _achievements(id: String) -> Control:
	var rows: Array[Control] = []
	for item: Dictionary in AchievementEngine.catalog_for_ui():
		var rule: Dictionary = AchievementEngine.definition(str(item["id"])).get("rule", {})
		if str(rule.get("game", "")) == id and not item["hidden"]:
			rows.append(achievement_line(item))
	if rows.is_empty():
		return null
	var column := UIKit.vbox(12)
	column.add_child(UI.section(TranslationServer.translate("HUB_GAME_ACHIEVEMENTS")))
	for row in rows:
		column.add_child(row)
	return column


static func achievement_line(item: Dictionary) -> Control:
	var done: bool = item["unlocked"]
	var secret: bool = item["hidden"]
	var row := UIKit.hbox(16)
	var medal := Panel.new()
	medal.custom_minimum_size = Vector2(60, 60)
	medal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	medal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	medal.add_theme_stylebox_override("panel", UI.box(UI.ACCENT if done else UI.RAISED, 30))
	medal.draw.connect(func() -> void:
		TableGlyph.draw(medal, Glyph.CHECK if done else Glyph.LOCK, Rect2(16, 16, 28, 28),
			TableStyle.DARK if done else UI.MUTED))
	row.add_child(medal)
	var texts := UIKit.vbox(2)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var top := UIKit.hbox(12)
	top.add_child(UI.trimmed(TranslationServer.translate("PROFILE_ACH_HIDDEN" if secret else str(item["name_key"]))))
	top.add_child(UI.label("+%d XP" % item["xp"], UIKit.FONTE_MIUDA, UI.MUTED))
	texts.add_child(top)
	texts.add_child(UI.paragraph(TranslationServer.translate("PROFILE_ACH_HIDDEN_DESC" if secret else str(item["desc_key"]))))
	# Barra só onde ela informa: alvo 1 é sim ou não, e a da secreta entregaria
	# o que falta para achar o segredo.
	if not done and not secret and int(item["target"]) > 1:
		var progress := UIKit.hbox(12)
		var bar := UI.bar(int(item["progress"]), int(item["target"]))
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		progress.add_child(bar)
		progress.add_child(UI.label("%d / %d" % [item["progress"], item["target"]], UIKit.FONTE_MIUDA, UI.MUTED))
		texts.add_child(progress)
	row.add_child(texts)
	return row


## Uma partida do histórico. Na lista geral leva a capa e o nome do jogo.
static func match_line(entry: Dictionary, with_game := true) -> Control:
	var result := str(entry.get("result", "loss"))
	var row := UIKit.hbox(16)
	if with_game:
		var game := GameCatalog.find_by_id(str(entry["game"]))
		row.add_child(UI.thumb(CARD.art_of(game), Vector2(112, 63)))
		var texts := UIKit.vbox(0)
		texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		texts.add_child(UI.trimmed(game.display_name()))
		texts.add_child(UI.trimmed(when(int(entry.get("at", 0))), UIKit.FONTE_MIUDA, UI.MUTED))
		row.add_child(texts)
	else:
		row.add_child(UI.trimmed(when(int(entry.get("at", 0))), UIKit.FONTE_CORPO, UI.MUTED))
	var colors := {"win": TableStyle.GREEN, "draw": UI.TEXT, "loss": TableStyle.RED}
	row.add_child(UI.label(TranslationServer.translate("HUB_" + result.to_upper()), UIKit.FONTE_CORPO,
		colors.get(result, UI.TEXT)))
	return row


## "Hoje", "Ontem" ou "Há 5 dias", pelo calendário do aparelho.
static func when(at: int) -> String:
	var bias := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var day := Time.get_date_string_from_unix_time(at + bias)
	var days := PlayerProfile.days_between(day, Time.get_date_string_from_system())
	match days:
		0: return TranslationServer.translate("HUB_TODAY")
		1: return TranslationServer.translate("HUB_YESTERDAY")
	return String(TranslationServer.translate("HUB_DAYS_AGO")) % days


static func _paint_star(star: Button, on: bool) -> void:
	TableGlyph.apply(star, Glyph.STAR_FULL if on else Glyph.STAR,
		TranslationServer.translate("HUB_FAVORITE_REMOVE" if on else "HUB_FAVORITE_ADD"))
	for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		star.add_theme_color_override(state, UI.ACCENT if on else UI.TEXT)
