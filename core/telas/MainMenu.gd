extends Control

## Início: retomar o que estava jogando, achar outra coisa para jogar e ver o
## que dá para fechar hoje.
##
## De cima para baixo: quem é o jogador, o jogo para continuar, as categorias,
## as mesas online e o cassino, os desafios do dia, sugestões e ajustes. Em tela
## larga as portas de entrada, os desafios e os ajustes vão para uma coluna ao
## lado.
##
## Montada em código porque quase tudo muda a cada abertura: o último jogo, o
## XP, as missões do dia e a lista de jogos nunca tocados.

const PERFIL := "res://core/telas/PerfilScreen.tscn"
const MENU_TABULEIRO := "res://core/telas/MenuTabuleiro.tscn"
const MENU_CARTAS := "res://core/telas/MenuCartas.tscn"
const MENU_FESTA := "res://core/telas/MenuFesta.tscn"
const MENU_CASSINO := "res://core/telas/MenuCassino.tscn"
const LOBBY := "res://core/telas/LobbyScreen.tscn"

const CASINO_UI := preload("res://core/telas/CasinoUI.gd")
const CARD := preload("res://core/telas/GameCard.gd")
const UI := preload("res://core/telas/HubUI.gd")
## A mesma política que a ficha do jogo nas lojas aponta.
const PRIVACY_URL := "https://ricasolucoes.com.br/privacidade/"
const PAGE := preload("res://core/telas/HubPage.gd")
const SHEET := preload("res://core/telas/HubSheet.gd")
const GAME_SHEET := preload("res://core/telas/GameSheet.gd")
const AVATAR := preload("res://core/telas/AvatarBadge.gd")
const Glyph := TableGlyph.Kind

## Alturas que não se repetem noutro botão: a rolagem no dedo é testada pelo
## cartão de categoria.
const ALTURA_CATEGORIA := 200.0
const ALTURA_SUGESTAO := 212.0
const SIDE_COLUMN := 480.0

## A capa de cada categoria é a do jogo que melhor a representa.
const CAPA_TABULEIRO := "xadrez"
const CAPA_CARTAS := "poker"
const CAPA_FESTA := "dados_blefe"

## Quem ainda não jogou nada recebe um destes, um por dia.
const DESTAQUES := ["xadrez", "poker", "damas", "domino", "gamao", "truco_paulista", "batalha_naval"]

var _page: PAGE
var _redraw_queued := false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_page = PAGE.new()
	_page.setup("home")
	add_child(_page)
	_montar()
	_page.layout_changed.connect(_montar)
	WalletService.changed.connect(_montar)
	if LocaleManager and LocaleManager.has_signal("locale_changed"):
		LocaleManager.locale_changed.connect(_on_mudou_idioma)
	# O bônus de abertura é concedido em `call_deferred`, ou seja, depois deste
	# `_ready`. Sem escutar, o jogador que sobe de nível ao abrir o app veria o
	# número de ontem até sair da tela e voltar.
	if GameEventBus:
		GameEventBus.xp_gained.connect(func(_amount: int, _source: String) -> void: _remontar())
		GameEventBus.quest_progressed.connect(func(_id: String, _now: int, _goal: int) -> void: _remontar())
		GameEventBus.quests_rolled.connect(func(_scope: String) -> void: _remontar())
		GameEventBus.daily_streak_updated.connect(func(_days: int) -> void: _remontar())
		GameEventBus.league_changed.connect(func(_id: String, _up: bool) -> void: _remontar())
	# Pré-aquece o cache de materiais 3D depois que o menu apareceu: as
	# primeiras texturas procedurais levam ~200-400ms no mobile. Assim o
	# primeiro jogo abre sem travar.
	_warm_materials.call_deferred()


func _warm_materials() -> void:
	if not is_inside_tree():
		return
	# Apenas cria e descarta: o cache da factory fica preenchido.
	MaterialFactory3D.get_wood_walnut()
	MaterialFactory3D.get_wood_mahogany()
	MaterialFactory3D.get_wood_maple()
	MaterialFactory3D.get_felt_casino()
	MaterialFactory3D.get_leather()
	MaterialFactory3D.get_ivory()
	MaterialFactory3D.get_obsidian()
	MaterialFactory3D.get_marble_white()
	MaterialFactory3D.get_marble_black()
	CardAtlas3D.request_warmup()
	UnoCardAtlas3D.request_warmup()


## A navegação também tem texto, e ela só nasce uma vez: idioma novo recarrega.
func _on_mudou_idioma(_locale: String) -> void:
	_page.refresh()
	_remontar()


## Um fim de partida dispara vários sinais no mesmo quadro; a tela se refaz uma
## vez só, já com todos os números novos.
func _remontar() -> void:
	if _redraw_queued:
		return
	_redraw_queued = true
	(func() -> void:
		_redraw_queued = false
		if is_inside_tree():
			_montar()).call_deferred()


# ------------------------------------------------------------------ montagem

func _montar() -> void:
	UI.clear(_page.top)
	UI.clear(_page.body)
	_page.top.add_child(_topo())

	var recent := PlayerProfile.recent_games(7)
	var main := UIKit.vbox(32)
	main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.add_child(_destaque(recent))
	var again := _recentes(recent)
	if again != null:
		main.add_child(again)
	main.add_child(_categorias())
	var fresh := _novos()

	var doors := UIKit.vbox(16)
	doors.add_child(_porta_online())
	if WalletService.is_available():
		doors.add_child(_secao_cassino())
	var quests := _desafios()

	if _page.wide:
		var side := UIKit.vbox(32)
		side.custom_minimum_size.x = SIDE_COLUMN
		side.add_child(doors)
		if quests != null:
			side.add_child(quests)
		side.add_child(_ajustes())
		if fresh != null:
			main.add_child(fresh)
		var row := UIKit.hbox(40)
		row.add_child(main)
		row.add_child(side)
		_page.body.add_child(row)
	else:
		main.add_child(doors)
		if quests != null:
			main.add_child(quests)
		if fresh != null:
			main.add_child(fresh)
		main.add_child(_ajustes())
		_page.body.add_child(main)


func _largura_principal() -> float:
	return _page.content_width() - (SIDE_COLUMN + 40.0 if _page.wide else 0.0)


# ------------------------------------------------------------------- jogador

## O jogador à esquerda; as moedas à direita, fixas no alto, abrem o Cassino.
func _topo() -> Control:
	var player := _jogador()
	if not WalletService.is_healthy():
		return player
	var row := UIKit.hbox(16)
	row.add_child(player)
	var coins := CASINO_UI.door(self, _ir.bind(MENU_CASSINO))
	UI.style(coins)
	row.add_child(coins)
	return row


## A faixa inteira é um botão: tocar no progresso leva ao progresso. No telefone
## a liga fica só no Perfil, para o nome caber ao lado das moedas.
func _jogador() -> Button:
	var r: Dictionary = EngagementManager.resumo()
	var host := UI.pressable(_ir.bind(PERFIL), 0, Color(UI.SURFACE, 0.0))
	host.name = "BarraSuperior"
	var row := UIKit.hbox(18)
	row.add_child(AVATAR.of_player(100))

	var middle := UIKit.vbox(4)
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if _page.wide:
		middle.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN | Control.SIZE_EXPAND
		middle.custom_minimum_size.x = 620
	middle.add_child(UI.trimmed(nome_do_jogador(), UI.FONT_SECTION))
	var goal := maxi(1, int(r["xp_next"]))
	var line := UIKit.hbox(14)
	line.add_child(UI.label(tr("PROFILE_LEVEL") % r["level"], UIKit.FONTE_MIUDA, UI.MUTED))
	var bar := UI.bar(int(r["xp"]), goal)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(bar)
	middle.add_child(line)
	row.add_child(middle)

	if _page.wide or not WalletService.is_healthy():
		var league := UIKit.vbox(4)
		league.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		for part: Array in [[tr("LEAGUE_" + str(r["league"]).to_upper()), UI.FONT_SECTION, UI.TEXT],
				[tr("PROFILE_ELO") % r["elo"], UIKit.FONTE_MIUDA, UI.MUTED]]:
			var text := UI.label(part[0], part[1], part[2])
			text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			league.add_child(text)
		row.add_child(league)
	row.add_child(UI.icon(Glyph.NEXT, 28))
	UI.fill(host, row, "%s, %s" % [nome_do_jogador(), tr("PROFILE_LEVEL") % r["level"]])
	return host


## O apelido escolhido, senão o nome do Play Games, senão "Jogador".
static func nome_do_jogador() -> String:
	var chosen: String = PlayerProfile.nickname()
	return chosen if chosen != "" else NetworkManager.player_name()


# ------------------------------------------------------------------ destaque

func _destaque(recent: Array[String]) -> Button:
	var resume := not recent.is_empty()
	var id: String = recent[0] if resume else DESTAQUES[int(Time.get_unix_time_from_system() / 86400) % DESTAQUES.size()]
	var game := GameCatalog.find_by_id(id)
	var side := _largura_principal() > 760.0
	var host := UI.pressable(_ir.bind(game.scene_path) if resume else _abrir_jogo.bind(game), 0)
	host.name = "Destaque"
	var r := float(UI.RADIUS)
	var art := UI.cover(CARD.art_of(game), Vector4(r, 0, 0, r) if side else Vector4(r, r, 0, 0))
	art.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	art.size_flags_stretch_ratio = 1.5
	art.custom_minimum_size.y = 340 if side else 300

	var pad := MarginContainer.new()
	for edge in ["margin_left", "margin_right"]:
		pad.add_theme_constant_override(edge, 32 if side else 20)
	for edge in ["margin_top", "margin_bottom"]:
		pad.add_theme_constant_override(edge, 18)
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var texts := UIKit.vbox(4)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	texts.add_child(UI.trimmed(tr("HUB_CONTINUE" if resume else "HUB_FEATURED"), UIKit.FONTE_MIUDA, UI.MUTED))
	texts.add_child(UI.trimmed(game.display_name(), UI.FONT_PAGE if side else 36))
	var note := GAME_SHEET.tally(id) if resume else game.display_description()
	var about := UI.paragraph(note)
	about.max_lines_visible = 3 if side else 2
	about.text_overrun_behavior = TextServer.OVERRUN_TRIM_WORD_ELLIPSIS
	texts.add_child(about)
	var call := _chamada(tr("HUB_PLAY"))

	var frame: BoxContainer = HBoxContainer.new() if side else VBoxContainer.new()
	frame.add_theme_constant_override("separation", 0)
	frame.add_child(art)
	frame.add_child(pad)
	if side:
		var stack := UIKit.vbox(24)
		stack.alignment = BoxContainer.ALIGNMENT_CENTER
		stack.add_child(texts)
		call.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		stack.add_child(call)
		pad.add_child(stack)
	else:
		var row := UIKit.hbox(16)
		row.add_child(texts)
		row.add_child(call)
		pad.add_child(row)
	UI.fill(host, frame, "%s: %s" % [tr("HUB_CONTINUE" if resume else "HUB_FEATURED"), game.display_name()])
	return host


## Desenho de botão dentro do cartão que já é um botão inteiro.
func _chamada(text: String) -> PanelContainer:
	var out := PanelContainer.new()
	var style := UI.box(UI.ACCENT, 16)
	style.content_margin_left = 34
	style.content_margin_right = 34
	style.content_margin_top = 16
	style.content_margin_bottom = 16
	out.add_theme_stylebox_override("panel", style)
	out.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	out.add_child(UI.label(text, 30, TableStyle.DARK))
	return out


# ------------------------------------------------------------ fileiras de jogos

func _fileira(title: String, note: String, games: Array[GameDefinition], action: Callable) -> Control:
	var columns := UI.columns_for(_largura_principal(), 208.0, UI.GAP, 6)
	var block := UIKit.vbox(16)
	block.add_child(UI.section(title, note))
	var grid := UI.grid(columns)
	for game: GameDefinition in games.slice(0, columns):
		grid.add_child(CARD.build_for(game, tr(game.genre), action.bind(game), ALTURA_SUGESTAO - CARD.BAND))
	# Poucos jogos não esticam para ocupar a fileira inteira.
	for i in columns - mini(columns, games.size()):
		var gap := Control.new()
		gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		grid.add_child(gap)
	block.add_child(grid)
	return block


func _recentes(recent: Array[String]) -> Control:
	if recent.size() < 2:
		return null
	var games: Array[GameDefinition] = []
	for id in recent.slice(1):
		games.append(GameCatalog.find_by_id(id))
	return _fileira(tr("HUB_RECENT"), "", games,
		func(game: GameDefinition) -> void: SceneManager.goto_scene(game.scene_path))


## Jogo "novo" é o que este jogador nunca terminou, não o último lançado. Lê
## `per_game` direto: `game_stats()` criaria a entrada de cada jogo consultado.
func _novos() -> Control:
	var games: Array[GameDefinition] = []
	for game in GameCatalog.get_all_games():
		var id := GameCatalog.game_id_of(game)
		if game.is_implemented and int(PlayerProfile.per_game.get(id, {}).get("matches", 0)) == 0:
			games.append(game)
	if games.is_empty():
		return null
	return _fileira(tr("MENU_NEW_FOR_YOU"),
		tr("MENU_UNPLAYED_SUMMARY") % [games.size(), GameCatalog.get_all_games().size()],
		games, _abrir_jogo)


func _abrir_jogo(game: GameDefinition) -> void:
	GAME_SHEET.open(self, game, SceneManager.goto_scene.bind(game.scene_path))


# ---------------------------------------------------------- portas de entrada

func _categorias() -> Control:
	var block := UIKit.vbox(16)
	block.add_child(UI.section(tr("HUB_CATEGORIES")))
	var grid := UI.grid(3, 12)
	for entry: Array in [
		[CAPA_TABULEIRO, "MENU_CAT_BOARD", GameCatalog.get_board_games(), MENU_TABULEIRO],
		[CAPA_CARTAS, "MENU_CAT_CARDS", GameCatalog.get_card_games(), MENU_CARTAS],
		[CAPA_FESTA, "MENU_CAT_PARTY", GameCatalog.get_party_games(), MENU_FESTA],
	]:
		grid.add_child(CARD.build(tr(entry[1]), UI.counted("FILTER_COUNT_ONE", "FILTER_COUNT", entry[2].size()),
			CARD.art_of(GameCatalog.find_by_id(entry[0])), _ir.bind(entry[3]), ALTURA_CATEGORIA - CARD.BAND))
	block.add_child(grid)
	return block


func _porta_online() -> Button:
	var host := UI.pressable(_ir.bind(LOBBY), 20)
	host.name = "BtnOnline"
	var row := UIKit.hbox(20)
	row.add_child(UI.icon(Glyph.GLOBE, 64, UI.ACCENT))
	var texts := UIKit.vbox(2)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	texts.add_child(UI.trimmed(tr("HUB_PLAY_ONLINE"), UI.FONT_SECTION))
	texts.add_child(UI.paragraph(tr("HUB_ONLINE_LINE")))
	row.add_child(texts)
	row.add_child(UI.icon(Glyph.NEXT, 28))
	UI.fill(host, row, "%s. %s" % [tr("HUB_PLAY_ONLINE"), tr("HUB_ONLINE_LINE")])
	return host


func _secao_cassino() -> Button:
	var healthy := WalletService.is_healthy()
	var locked := healthy and not WalletService.is_unlocked()
	var title := tr("CASINO_LOCKED") if locked else tr("CASINO_TITLE")
	var host := UI.pressable(_ir.bind(MENU_CASSINO), 20)
	host.name = "BtnCassino"

	var inside := UIKit.hbox(20)
	var wheel := CASINO_UI.wheel()
	wheel.custom_minimum_size = Vector2(84, 84)
	inside.add_child(wheel)
	var texts := UIKit.vbox(6)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	texts.add_child(UI.trimmed(title, UI.FONT_SECTION))
	if locked:
		CASINO_UI.add_progress(texts)
		(texts.get_child(-1) as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	else:
		texts.add_child(UI.paragraph(tr("CASINO_UNAVAILABLE") if not healthy
			else UI.counted("FILTER_COUNT_ONE", "FILTER_COUNT", GameCatalog.get_casino_menu_games().size())))
	inside.add_child(texts)
	inside.add_child(UI.icon(Glyph.NEXT, 28))
	UI.fill(host, inside, title)
	return host


# ------------------------------------------------------------------ desafios

func _desafios() -> Control:
	var quests: Array = QuestEngine.quests_for_ui("daily")
	if quests.is_empty():
		return null
	var done := 0
	var open_xp := 0
	for quest: Dictionary in quests:
		if bool(quest["completed"]):
			done += 1
		else:
			open_xp += int(quest["xp"])
	var block := UIKit.vbox(16)
	block.add_child(UI.section(tr("MENU_TODAY_QUESTS"), tr("MENU_QUESTS_ALL_DONE") if done == quests.size()
		else tr("MENU_QUESTS_SUMMARY") % [done, quests.size(), open_xp]))
	var panel := UI.surface(22)
	var list := UIKit.vbox(20)
	panel.add_child(list)
	for quest: Dictionary in quests:
		list.add_child(linha_missao(quest))
	block.add_child(panel)
	return block


## Uma missão. A tela de perfil usa a mesma linha.
static func linha_missao(quest: Dictionary) -> Control:
	var done: bool = quest["completed"]
	var column := UIKit.vbox(8)
	var top := UIKit.hbox(12)
	top.add_child(UI.trimmed(TranslationServer.translate(str(quest["name_key"])), UIKit.FONTE_CORPO,
		UI.MUTED if done else UI.TEXT))
	top.add_child(UI.label("+%d XP" % quest["xp"], UIKit.FONTE_MIUDA, UI.MUTED))
	column.add_child(top)
	var foot := UIKit.hbox(14)
	var bar := UI.bar(int(quest["progress"]), int(quest["target"]), TableStyle.GREEN if done else UI.ACCENT)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(bar)
	foot.add_child(UI.label(TranslationServer.translate("PROFILE_QUEST_DONE") if done
		else "%d / %d" % [quest["progress"], quest["target"]], UIKit.FONTE_MIUDA,
		TableStyle.GREEN if done else UI.MUTED))
	column.add_child(foot)
	return column


# ------------------------------------------------------------------- ajustes

func _ajustes() -> Control:
	var column := UIKit.vbox(14)
	column.add_child(UI.section(tr("HUB_SETTINGS")))
	var row := UIKit.hbox(12)
	column.add_child(row)
	row.add_child(_ajuste("BtnSom", _rotulo_som(), _on_som_pressed, AudioManager.sound_enabled))
	row.add_child(_ajuste("BtnMusica", _rotulo_musica(), _on_musica_pressed, AudioManager.music_enabled))
	row.add_child(_ajuste("BtnIdioma", tr("BTN_LANGUAGE"), _on_idioma_pressed, true))
	var foot := UI.paragraph(tr("FOOTER_OFFLINE_PROMISE"))
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(foot)
	var privacy := UI.button(tr("BTN_PRIVACY"), func() -> void: OS.shell_open(PRIVACY_URL), UI.Look.QUIET)
	privacy.name = "BtnPrivacidade"
	privacy.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(privacy)
	return column


func _ajuste(id: String, text: String, action: Callable, on: bool) -> Button:
	var out := UIKit.botao(text, UIKit.FONTE_MIUDA)
	UI.style(out)
	out.name = id
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out.clip_text = true
	for state in ["normal", "hover", "pressed"]:
		var plate := out.get_theme_stylebox(state) as StyleBoxFlat
		plate.content_margin_left = 8
		plate.content_margin_right = 8
	_apagar(out, not on)
	UI.connect_action(out, action)
	return out


## Desligado se lê pela cor também: o texto pode ser cortado para caber.
func _apagar(b: Button, off: bool) -> void:
	b.add_theme_color_override("font_color", Color(UI.MUTED, 0.75) if off else UI.TEXT)


func _rotulo_som() -> String:
	return tr("SOUND_ON") if AudioManager.sound_enabled else tr("SOUND_OFF")


func _rotulo_musica() -> String:
	return tr("MUSIC_ON") if AudioManager.music_enabled else tr("MUSIC_OFF")


func _on_som_pressed() -> void:
	AudioManager.sound_enabled = not AudioManager.sound_enabled
	if AudioManager.sound_enabled:
		AudioManager.play_click()
	var b := _page.body.find_child("BtnSom", true, false) as Button
	b.text = _rotulo_som()
	b.accessibility_name = b.text
	_apagar(b, not AudioManager.sound_enabled)


func _on_musica_pressed() -> void:
	AudioManager.music_enabled = not AudioManager.music_enabled
	var b := _page.body.find_child("BtnMusica", true, false) as Button
	b.text = _rotulo_musica()
	b.accessibility_name = b.text
	_apagar(b, not AudioManager.music_enabled)


func _on_idioma_pressed() -> void:
	if LocaleManager:
		LocaleManager.cycle_locale()


# ----------------------------------------------------------------- navegação

func _ir(scene: String) -> void:
	SceneManager.goto_scene(scene)


## No topo da pilha, só a folha aberta consome o Voltar do aparelho. Fora
## disso ele sai do aplicativo, de propósito.
func handle_back() -> bool:
	return SHEET.dismiss(self)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and handle_back():
		get_viewport().set_input_as_handled()
