extends GutTest

## As telas fora da partida: início, catálogo, perfil e salas.

const HOME := "res://core/telas/MainMenu.tscn"
const GAMES := "res://core/telas/MenuJogos.tscn"
const CARDS := "res://core/telas/MenuCartas.tscn"
const PROFILE := "res://core/telas/PerfilScreen.tscn"
const LOBBY := "res://core/telas/LobbyScreen.tscn"
const CHESS := "res://games/xadrez/ChessGame.tscn"
const SHEET := preload("res://core/telas/HubSheet.gd")
const GAME_SHEET := preload("res://core/telas/GameSheet.gd")

## Telas físicas de telefone, tablet e computador. O projeto estica a partir de
## 720x1280, e é essa medida lógica que a tela enxerga.
const SCREENS := [
	Vector2(360, 800), Vector2(375, 812), Vector2(390, 844), Vector2(430, 932),
	Vector2(768, 1024), Vector2(820, 1180), Vector2(1024, 768), Vector2(844, 390),
	Vector2(1280, 720), Vector2(1366, 768), Vector2(1600, 900), Vector2(1920, 1080),
]

var _stats: Dictionary
var _per_game: Dictionary
var _filters: Array
var _destinations: Array[String]
var _locale: String
var _inspected := 0


func before_each() -> void:
	_locale = TranslationServer.get_locale()
	TranslationServer.set_locale("pt_BR")
	_stats = PlayerProfile.stats.duplicate(true)
	_per_game = PlayerProfile.per_game.duplicate(true)
	for key in ["favorite_games", "match_history", "nickname", "avatar", "equipped_card"]:
		PlayerProfile.stats.erase(key)
	PlayerProfile.per_game.clear()
	_filters = [GameMenu._saved_mode, GameMenu._saved_progress]
	GameMenu._saved_mode = 0
	GameMenu._saved_progress = 0
	_destinations = []
	SceneManager.scene_changing.connect(_note)
	SceneManager.scene_swapper = func(scene: Node) -> void: scene.free()


func after_each() -> void:
	SceneManager.scene_changing.disconnect(_note)
	SceneManager.scene_swapper = Callable()
	PlayerProfile.stats = _stats
	PlayerProfile.per_game = _per_game
	CardArt2D.use_back(CollectionSystem.equipped("card"))
	GameMenu._saved_mode = _filters[0]
	GameMenu._saved_progress = _filters[1]
	NetworkManager.leave()
	TranslationServer.set_locale(_locale)


func _note(path: String) -> void:
	_destinations.append(path)


func _logical(screen: Vector2) -> Vector2i:
	var scale := minf(screen.x / 720.0, screen.y / 1280.0)
	return Vector2i((screen / scale).round())


func _mount(path: String, extent := Vector2i(720, 1560)) -> Control:
	var view := SubViewport.new()
	view.size = extent
	add_child_autofree(view)
	var screen: Control = (load(path) as PackedScene).instantiate()
	view.add_child(screen)
	await wait_process_frames(4)
	return screen


func _press(host: Node, id: String) -> void:
	var button := host.find_child(id, true, false) as Button
	assert_not_null(button, id)
	if button != null:
		button.pressed.emit()
	await wait_process_frames(3)


func _arrived() -> void:
	await wait_until(func() -> bool: return not SceneManager.is_navigating(), 3.0)


func _cards(screen: Node) -> Array:
	return screen._page.body.find_children("Jogo_*", "Button", true, false).map(func(card: Node) -> String:
		return String(card.name).trim_prefix("Jogo_"))


func _play_history() -> void:
	for entry: Array in [["xadrez", true, false], ["poker", false, false], ["damas", false, true]]:
		PlayerProfile.record_match(entry[0], entry[1])
		PlayerProfile.remember_match(entry[0], "win" if entry[1] else ("draw" if entry[2] else "loss"))


# --------------------------------------------------------------------- layout

func test_layout_em_todas_as_telas() -> void:
	_play_history()
	var sizes := {}
	for screen: Vector2 in SCREENS:
		sizes[_logical(screen)] = "pt_BR %s" % screen
	var failures: Array[String] = []
	await _measure(sizes, failures)
	# O texto muda de tamanho com o idioma; a tela estreita é a que aperta.
	for locale in ["en", "es"]:
		TranslationServer.set_locale(locale)
		await _measure({Vector2i(720, 1280): locale + " estreita", Vector2i(1280, 720): locale + " baixa"}, failures)
	assert_eq(failures.slice(0, 12), [], "%d problemas" % failures.size())
	assert_gt(_inspected, 3000, "a régua mediu as telas de verdade")


func _measure(sizes: Dictionary, failures: Array[String]) -> void:
	for extent: Vector2i in sizes:
		for path: String in [HOME, GAMES, PROFILE, LOBBY]:
			var screen := await _mount(path, extent)
			failures.append_array(_inspect(screen, "%s em %s" % [path.get_file(), sizes[extent]]))
			if path == PROFILE:
				for tab in ["mastery", "achievements", "quests", "collection"]:
					screen._trocar_aba(tab)
					await wait_process_frames(2)
					failures.append_array(_inspect(screen, "perfil/%s em %s" % [tab, sizes[extent]]))
			screen.get_parent().queue_free()


## Nada vaza pela lateral, todo alvo tem 48 dp e todo texto tem 14 sp.
func _inspect(screen: Control, context: String) -> Array[String]:
	var out: Array[String] = []
	var width := screen.get_viewport_rect().size.x
	for node: Control in screen.find_children("*", "Control", true, false):
		if not node.is_visible_in_tree() or not (node is Button or node is Label or node is LineEdit):
			continue
		_inspected += 1
		var area := node.get_global_rect()
		# Numa fileira que corre de lado, quem precisa caber é o trilho.
		var rail := node.get_parent()
		while rail != screen:
			if rail is ScrollContainer and rail.horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
				area = rail.get_global_rect()
			rail = rail.get_parent()
		if area.position.x < -1 or area.end.x > width + 1:
			out.append("%s: %s fora da lateral %s" % [context, node.name, area])
		if node is Button:
			if minf(area.size.x, area.size.y) < UIKit.TOQUE_MIN - 0.5:
				out.append("%s: %s com toque de %s" % [context, node.name, area.size])
			if node.text == "" and node.accessibility_name == "":
				out.append("%s: %s sem nome para leitor de tela" % [context, node.name])
		if node.get_theme_font_size("font_size") < UIKit.FONTE_MIUDA:
			out.append("%s: %s com fonte %d" % [context, node.name, node.get_theme_font_size("font_size")])
	return out


func test_navegacao_muda_de_lugar_com_a_largura() -> void:
	var phone := await _mount(HOME)
	assert_false(phone._page.wide)
	assert_gt(phone.find_child("Nav_home", true, false).global_position.y, 1300.0, "embaixo no telefone")
	var desktop := await _mount(HOME, Vector2i(2276, 1280))
	assert_true(desktop._page.wide)
	assert_lt(desktop.find_child("Nav_profile", true, false).global_position.x, 100.0, "na lateral em tela larga")
	desktop.get_viewport().size = Vector2i(720, 1560)
	await wait_process_frames(4)
	assert_false(desktop._page.wide, "e acompanha a janela")


func test_navegacao_abre_cada_lugar() -> void:
	var screen := await _mount(HOME)
	for entry: Array in [["Nav_games", GAMES], ["Nav_online", LOBBY], ["Nav_profile", PROFILE]]:
		await _press(screen, entry[0])
		await _arrived()
		assert_eq(_destinations.back(), entry[1])


# ------------------------------------------------------------------- catálogo

func test_busca_ignora_acento_e_categoria() -> void:
	var screen := await _mount(CARDS)
	assert_false("domino" in _cards(screen), "abre nas cartas")
	screen._search.text = "DOMINO"
	screen._montar_lista()
	assert_eq(_cards(screen), ["domino"], "acha um jogo de outra categoria")
	screen._search.text = "zzz"
	screen._montar_lista()
	assert_eq(_cards(screen), [])


func test_filtro_encurta_a_lista_e_avisa() -> void:
	var screen := await _mount(GAMES)
	assert_eq(_cards(screen).size(), GameCatalog.get_all_games().size())
	screen._filtrar(GameDefinition.Mode.ONLINE, GameMenu.Progresso.TODOS)
	assert_eq(_cards(screen).size(), GameCatalog.get_net_games().size())
	var again := await _mount(GAMES)
	assert_eq(again.filtro_modo, GameDefinition.Mode.ONLINE, "voltar de uma partida mantém o filtro")
	await _press(screen, "BtnFiltro")
	assert_not_null(screen.get_node_or_null("FiltroOverlay"))
	assert_true(screen.voltar_do_aparelho())
	await _arrived()
	assert_eq(_destinations, [] as Array[String], "o Voltar fecha a folha antes de sair")
	screen.voltar_do_aparelho()
	await _arrived()
	assert_eq(_destinations, [HOME] as Array[String])


func test_etiqueta_tira_so_o_proprio_filtro() -> void:
	var screen := await _mount(GAMES)
	assert_false(screen._chips.visible, "sem filtro não há faixa")
	screen._filtrar(GameDefinition.Mode.ONLINE, GameMenu.Progresso.NUNCA)
	await wait_process_frames(2)
	assert_true(screen._page.top.is_ancestor_of(screen._chips), "fica no alto, fora da rolagem")
	await _press(screen, "FiltroModo")
	assert_eq([screen.filtro_modo, screen.filtro_progresso], [0, GameMenu.Progresso.NUNCA])
	await _press(screen, "FiltroProgresso")
	assert_false(screen._chips.visible)
	assert_eq(_cards(screen).size(), GameCatalog.get_all_games().size())


func test_folha_conta_os_jogos_e_nao_oferece_opcao_vazia() -> void:
	var screen := await _mount(GAMES)
	await _press(screen, "BtnFiltro")
	var sheet: Control = screen.get_node("FiltroOverlay")
	assert_true((sheet.find_child("Progresso_1", true, false) as Button).disabled, "perfil novo não jogou nada")
	await _press(screen, "Modo_8")
	var count := GameCatalog.get_net_games().size()
	assert_eq((sheet.find_child("BtnVerJogos", true, false) as Button).text, tr("FILTER_SHOW") % count)
	assert_eq(_cards(screen).size(), count, "a lista atrás já mudou")
	await _press(screen, "BtnLimpar")
	assert_eq(screen.filtro_modo, 0)


func test_busca_escondida_pelo_filtro_oferece_limpar() -> void:
	var screen := await _mount(GAMES)
	screen._filtrar(GameDefinition.Mode.SOLO, GameMenu.Progresso.TODOS)
	screen._search.text = "poker"
	screen._montar_lista()
	assert_eq(_cards(screen), [])
	await wait_process_frames(2)
	await _press(screen, "BtnLimparFiltros")
	assert_eq(_cards(screen), ["poker"], "a busca continua e o jogo aparece")


func test_pagina_do_jogo_favorita_e_abre() -> void:
	var screen := await _mount(GAMES)
	await _press(screen, "Jogo_xadrez")
	assert_eq(_destinations, [] as Array[String], "o cartão abre a página, não a partida")
	await _press(screen, "BtnFavorito")
	assert_true(PlayerProfile.is_favorite("xadrez"))
	SHEET.dismiss(screen)
	await wait_process_frames(2)
	screen._on_category(GameMenu.FAVORITES)
	assert_eq(_cards(screen), ["xadrez"])
	await _press(screen, "Jogo_xadrez")
	await _press(screen, "BtnJogar")
	await _arrived()
	assert_eq(_destinations, [CHESS] as Array[String])


func test_capas_chegam_so_perto_da_tela() -> void:
	var screen := await _mount(GAMES, Vector2i(720, 1280))
	await wait_until(func() -> bool:
		return (screen.find_child("Jogo_quatro_em_linha", true, false).find_child("Capa", true, false) as TextureRect).texture != null, 5.0)
	var covers: Array = screen._page.body.find_children("Capa", "TextureRect", true, false)
	var loaded := covers.filter(func(cover: TextureRect) -> bool: return cover.texture != null).size()
	assert_between(loaded, 1, covers.size(), "a primeira tela tem capa")
	assert_true(covers.all(func(cover: TextureRect) -> bool:
		return cover.texture != null or cover.global_position.y > 1280), "só falta capa fora da tela")


func test_o_dedo_que_abriu_a_folha_nao_a_fecha() -> void:
	var screen := await _mount(GAMES)
	await _press(screen, "BtnFiltro")
	var sheet: Control = screen.get_node("FiltroOverlay")
	var touch := InputEventScreenTouch.new()
	sheet._on_veil_input(touch)
	assert_true(sheet.visible, "soltar sem ter apertado o véu não conta")
	touch.pressed = true
	sheet._on_veil_input(touch)
	touch.pressed = false
	sheet._on_veil_input(touch)
	assert_false(sheet.visible, "tocar fora fecha")


func test_consultar_jogo_nao_cria_estatistica() -> void:
	var screen := await _mount(GAMES)
	await _press(screen, "Jogo_senet")
	assert_false(PlayerProfile.per_game.has("senet"))


# --------------------------------------------------------------------- perfil

func test_historico_guarda_o_resultado_e_tem_teto() -> void:
	_play_history()
	assert_eq(PlayerProfile.match_history().map(func(e: Dictionary) -> String: return e["result"]), ["draw", "loss", "win"])
	assert_eq(PlayerProfile.recent_games(), ["damas", "poker", "xadrez"] as Array[String])
	assert_eq(PlayerProfile.match_history("poker").size(), 1)
	for i in PlayerProfile.HISTORY_MAX + 5:
		PlayerProfile.remember_match("nim", "win")
	assert_eq(PlayerProfile.match_history().size(), PlayerProfile.HISTORY_MAX)


func test_fim_de_partida_entra_no_historico() -> void:
	GamificationManager._registrar_contadores("damas", false, true)
	assert_eq(PlayerProfile.match_history()[0]["result"], "draw")


func test_inicio_continua_o_ultimo_jogo() -> void:
	PlayerProfile.record_match("xadrez", true)
	PlayerProfile.remember_match("xadrez", "win")
	var screen := await _mount(HOME)
	await _press(screen, "Destaque")
	await _arrived()
	assert_eq(_destinations, [CHESS] as Array[String])


func test_apelido_aparece_no_perfil_e_nao_vai_para_as_salas() -> void:
	var before := NetworkManager.player_name()
	var screen := await _mount(PROFILE)
	await _press(screen, "BtnEditar")
	(screen.find_child("Nome", true, false) as LineEdit).text = "  Nome\u202e bem comprido de verdade "
	await _press(screen, "Avatar_tigre")
	await _press(screen, "BtnSalvar")
	assert_lte(PlayerProfile.nickname().length(), PlayerProfile.NICKNAME_MAX)
	assert_true(PlayerProfile.nickname().begins_with("Nome bem"), "sem espaço sobrando nem caractere de controle")
	assert_eq(str(PlayerProfile.get_stat("avatar", "")), "tigre")
	assert_eq(NetworkManager.player_name(), before, "as salas públicas não recebem texto livre")


func test_verso_equipado_vale_nas_cartas() -> void:
	var before := CollectionSystem.unlocked_items.duplicate()
	CollectionSystem.unlocked_items.append("back_ornate")
	assert_true(CollectionSystem.equip("back_ornate"))
	assert_eq(CardArt2D._back, CardArt2D.BACKS["back_ornate"])
	assert_true(CollectionSystem.equip("back_classic"))
	assert_eq(CardArt2D._back, Color(0.09, 0.16, 0.36), "o clássico é o azul de sempre")
	assert_eq(CardArt2D.back_tint("nao_existe"), CardArt2D.BACKS["back_classic"])
	CollectionSystem.unlocked_items.assign(before)


func test_datas_do_historico() -> void:
	var now := int(Time.get_unix_time_from_system())
	assert_eq(GAME_SHEET.when(now), "Hoje")
	assert_eq(GAME_SHEET.when(now - 86400), "Ontem")
	assert_eq(GAME_SHEET.when(now - 5 * 86400), "Há 5 dias")


# ---------------------------------------------------------------------- salas

func test_pagina_do_jogo_leva_o_jogo_para_a_sala() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(720, 1560)
	add_child_autofree(view)
	var lobby: Control = (load(LOBBY) as PackedScene).instantiate()
	lobby.on_scene_args({"game_id": "ludo"})
	view.add_child(lobby)
	await wait_process_frames(3)
	assert_eq(lobby._nome_jogo.text, GameCatalog.find_by_id("ludo").display_name())
	assert_eq(lobby._filtro, "ludo", "a lista mostra as salas dele")
	await _press(lobby, "BtnNovoJogo")
	assert_true(lobby._novo.visible, "e o novo jogo já é ele")
	assert_not_null(lobby.find_child("Lugares4", true, false))
	await _press(lobby, "Lugares2")
	assert_eq(lobby._lugares, 2)


func test_salas_fecham_sem_deixar_nos_soltos() -> void:
	var lobby := await _mount(LOBBY)
	assert_true(lobby.is_ancestor_of(lobby._grade), "a escolha de jogo nasce dentro da tela")
	await _press(lobby, "BtnNovoJogo")
	assert_false(lobby._todos.visible, "novo jogo é de um jogo só")
	await _press(lobby, "Jogo_reversi")
	assert_false(lobby._escolha.visible, "escolher fecha a folha")
	assert_true(lobby._novo.visible)
	assert_eq(lobby._nome_jogo.text, GameCatalog.find_by_id("reversi").display_name())
	await _press(lobby, "BtnTrocar")
	assert_true(lobby._escolha.visible, "e ela reabre")
	assert_false(lobby._novo.visible)


func test_online_abre_com_as_salas_de_todos_os_jogos() -> void:
	var lobby := await _mount(LOBBY)
	var salas := [{"code": "AAAAA", "game_id": "ludo", "name": "Ana", "players": 1, "cap": 4},
		{"code": "BBBBB", "game_id": "damas", "name": "Bia", "players": 1, "cap": 2}]
	assert_false(lobby._escolha.visible or lobby._novo.visible)
	lobby._on_public_rooms(salas)
	assert_eq(lobby._lista_publica.get_child_count(), 2)
	await _press(lobby, "BtnFiltro")
	assert_true(lobby._todos.visible)
	await _press(lobby, "Jogo_ludo")
	assert_false(lobby._escolha.visible or lobby._novo.visible, "filtrar volta para a lista")
	lobby._on_public_rooms(salas)
	assert_eq(lobby._lista_publica.get_child_count(), 1)
	assert_eq(lobby._btn_filtro.text, GameCatalog.find_by_id("ludo").display_name())
	await _press(lobby, "BtnFiltro")
	await _press(lobby, "BtnTodos")
	lobby._on_public_rooms(salas)
	assert_eq(lobby._lista_publica.get_child_count(), 2)


func test_dentro_da_sala_so_se_sai_pelo_botao() -> void:
	var lobby := await _mount(LOBBY)
	assert_true(NetworkManager.host("ludo", 4))
	await wait_process_frames(4)
	assert_true(lobby._sala.visible)
	assert_false(lobby.find_child("Navegacao", true, false).visible)
	assert_true(lobby.voltar_do_aparelho(), "o Voltar sai da sala")
	await wait_process_frames(3)
	assert_true(lobby._procurar.visible)
	assert_true(lobby.find_child("Navegacao", true, false).visible)
	assert_eq(_destinations, [] as Array[String])
