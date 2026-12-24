extends GutTest

## Integridade do catalogo — exercita o GDScript de producao.
##
## Especificacao herdada de tests/test_all_games_catalog.py, que so conferia
## se os arquivos existiam no disco. Aqui cada cena e de fato instanciada:
## um .tscn presente mas quebrado passava no teste Python e falha aqui.

const JOGOS_DE_TABULEIRO := [
	"res://games/jogo_da_velha/TicTacToeGame.tscn",
	"res://games/damas/CheckersGame.tscn",
	"res://games/xadrez/ChessGame.tscn",
	"res://games/batalha_naval/BattleshipGame.tscn",
	"res://games/quatro_em_linha/ConnectFourGame.tscn",
	"res://games/solitario/PegSolitaireGame.tscn",
	"res://games/campo_minado/MinesweeperGame.tscn",
	"res://games/domino/DominoGame.tscn",
	"res://games/ludo/LudoGame.tscn",
	"res://games/reversi/ReversiGame.tscn",
	"res://games/mancala/MancalaGame.tscn",
	"res://games/senet/SenetGame.tscn",
	"res://games/hanoi/HanoiGame.tscn",
	"res://games/nim/NimGame.tscn",
	"res://games/gamao/BackgammonGame.tscn",
	"res://games/sudoku/SudokuGame.tscn",
	"res://games/caminho_numerico/NumberPathGame.tscn",
]

const JOGOS_DE_CARTAS := [
	"res://games/paciencia/KlondikeGame.tscn",
	"res://games/paciencia_spider/SpiderGame.tscn",
	"res://games/memoria/MemoryGame.tscn",
	"res://games/blackjack/BlackjackGame.tscn",
	"res://games/unolike/UnoLikeGame.tscn",
	"res://games/poker/PokerGame.tscn",
	"res://games/truco_paulista/Game.tscn",
	"res://games/truco_mineiro/Game.tscn",
	"res://games/fodinha/Game.tscn",
	"res://games/buraco/Game.tscn",
	"res://games/cacheta/Game.tscn",
	"res://games/pife/Game.tscn",
	"res://games/sete_e_meio/Game.tscn",
]

const JOGOS_DE_FESTA := [
	"res://games/dados_blefe/Game.tscn",
	"res://games/batalha_dados/Game.tscn",
	"res://games/purrinha/Game.tscn",
	"res://games/onde_esta_as/Game.tscn",
	"res://games/stop/Game.tscn",
]

const MENUS := [
	"res://core/telas/MainMenu.tscn",
	"res://core/telas/MenuTabuleiro.tscn",
	"res://core/telas/MenuCartas.tscn",
	"res://core/telas/MenuFesta.tscn",
]

const COMPONENTES_3D := [
	"res://shared/3d/Board3D.tscn",
	"res://shared/3d/Dice3D.tscn",
	"res://shared/3d/Token3D.tscn",
	"res://shared/3d/Card3D.tscn",
	"res://shared/3d/TabletopEnvironment3D.tscn",
]


# ------------------------------------------------------------ project.godot

func test_configuracao_do_projeto() -> void:
	assert_eq(ProjectSettings.get_setting("application/config/name", ""), "PlayTable", "nome do app")
	assert_eq(ProjectSettings.get_setting("application/run/main_scene", ""),
		"res://core/telas/MainMenu.tscn", "cena inicial")


func test_os_quatro_autoloads_estao_vivos() -> void:
	var root := get_tree().root
	for nome in ["SaveManager", "LocaleManager", "SceneManager", "AudioManager"]:
		var no := root.get_node_or_null(NodePath(nome))
		assert_not_null(no, "autoload %s ausente" % nome)
		if no != null:
			assert_true(no.get_script() != null, "autoload %s tem script" % nome)


# ------------------------------------------------------------------- Catalogo

func test_catalogo_lista_todos_os_jogos() -> void:
	assert_eq(GameCatalog.get_board_games().size(), 17, "17 jogos de tabuleiro")
	assert_eq(GameCatalog.get_card_games().size(), 13, "13 jogos de cartas")
	assert_eq(GameCatalog.get_party_games().size(), 5, "5 jogos de festa")
	assert_eq(GameCatalog.get_all_games().size(), 35, "35 fora do cassino")


func test_catalogo_bate_com_os_arquivos_esperados() -> void:
	var no_catalogo: Array[String] = []
	for def in GameCatalog.get_board_games():
		no_catalogo.append(def.scene_path)
		assert_eq(def.category, &"board", "%s classificado como tabuleiro" % def.title)
	for esperado in JOGOS_DE_TABULEIRO:
		assert_true(esperado in no_catalogo, "%s esta no catalogo" % esperado)

	var cartas_no_catalogo: Array[String] = []
	for def in GameCatalog.get_card_games():
		cartas_no_catalogo.append(def.scene_path)
		assert_eq(def.category, &"cards", "%s classificado como cartas" % def.title)
	for esperado in JOGOS_DE_CARTAS:
		assert_true(esperado in cartas_no_catalogo, "%s esta no catalogo" % esperado)

	var festa: Array[String] = []
	for def in GameCatalog.get_party_games():
		festa.append(def.scene_path)
		assert_eq(def.category, &"party", "%s classificado como festa" % def.title)
	assert_eq(festa, JOGOS_DE_FESTA, "os jogos de festa")


## O cassino so guarda o que aposta. Jogo de baralho sem aposta fica em Cartas,
## e o Video Poker nao divide mais a cena nem as fichas com o Hold'em.
func test_o_cassino_so_tem_jogos_de_aposta() -> void:
	var ids: Array[String] = []
	for def in GameCatalog.get_casino_games():
		ids.append(GameCatalog.game_id_of(def))
		assert_eq(def.category, &"casino")
	assert_eq(ids, ["roleta_americana", "keno", "baccarat", "caca_niqueis",
		"roda_da_fortuna", "dragon_tiger", "video_poker"] as Array[String])
	assert_eq(GameCatalog.categoria("poker"), &"cards", "o Hold'em fica em Cartas")
	var menu := GameCatalog.get_casino_menu_games().map(GameCatalog.game_id_of)
	assert_eq(menu, ["poker"] + ids, "e tambem abre pelo Cassino, ao lado do Video Poker")


func test_o_holdem_volta_para_o_menu_de_onde_foi_aberto() -> void:
	for origem in [[{}, BaseGame.MENU_CARTAS], [{"from_casino": true}, BaseGame.MENU_CASSINO]]:
		var jogo: Node = load("res://games/poker/PokerGame.tscn").instantiate()
		jogo.on_scene_args(origem[0])
		add_child_autofree(jogo)
		assert_eq(jogo.menu_scene_path, origem[1])


func test_a_busca_acha_o_holdem_por_poker_e_por_texas() -> void:
	var menu: GameMenu = add_child_autofree(load("res://core/telas/MenuJogos.tscn").instantiate())
	menu.filtro_modo = 0
	menu.filtro_progresso = GameMenu.Progresso.TODOS
	for busca in ["poker", "texas", "Poker Texas Hold", "hold'em"]:
		var ids := menu._jogos_filtrados(GameMenu._plain(busca)).map(GameCatalog.game_id_of)
		assert_has(ids, "poker", busca)


func test_cada_entrada_do_catalogo_tem_titulo_icone_e_descricao() -> void:
	for def in GameCatalog.get_all_games():
		assert_ne(def.title, "", "titulo preenchido")
		assert_ne(def.icon, "", "icone preenchido em %s" % def.title)
		assert_ne(def.description, "", "chave de descricao em %s" % def.title)
		assert_true(def.is_implemented, "%s marcado como implementado" % def.title)


func test_velha_e_memoria_oferecem_modo_local() -> void:
	var velha := GameCatalog.find_by_id("jogo_da_velha")
	var memoria := GameCatalog.find_by_id("memoria")
	assert_not_null(velha, "jogo da velha no catalogo")
	assert_not_null(memoria, "memoria no catalogo")
	if velha != null:
		assert_true(velha.has_mode(GameDefinition.Mode.VERSUS), "velha tem 2 jogadores")
	if memoria != null:
		assert_true(memoria.has_mode(GameDefinition.Mode.VERSUS), "memoria tem 2 jogadores")


## O nome e a descricao de cada jogo saem do catalogo como CHAVE, e quem mostra
## chama display_name()/display_description(). Ate a v0.7.0 o catalogo trazia o
## nome escrito em portugues e as chaves GAME_* do CSV nao eram lidas por
## ninguem: o aplicativo virava para o ingles e os dezenove nomes ficavam em
## portugues no menu, na barra de cima e no aviso de maestria.
##
## O teste percorre o proprio catalogo em vez de uma lista escrita a mao: jogo
## novo entra sem chave e o teste acusa, que e o ponto.

func test_nome_e_descricao_de_cada_jogo_traduzem_nos_tres_idiomas() -> void:
	var antes := LocaleManager.current_locale
	for idioma in ["pt_BR", "en", "es"]:
		LocaleManager.set_locale(idioma)
		for def in GameCatalog.get_all_games():
			assert_ne(def.display_name(), def.title,
				"%s sem nome traduzido em %s" % [def.title, idioma])
			assert_ne(def.display_description(), def.description,
				"%s sem descricao traduzida em %s" % [def.title, idioma])
	LocaleManager.set_locale(antes)


## O nome que a barra de cima do jogo mostra e o mesmo do catalogo, no idioma
## de agora -- nao a chave crua nem uma segunda verdade escrita na cena.
func test_a_barra_de_cima_mostra_o_nome_traduzido() -> void:
	var antes := LocaleManager.current_locale
	LocaleManager.set_locale("en")
	assert_eq(GameCatalog.bar_title("gamao"), "Backgammon", "barra em ingles")
	LocaleManager.set_locale("pt_BR")
	assert_eq(GameCatalog.bar_title("gamao"), "Gamão", "barra em portugues")
	LocaleManager.set_locale(antes)


# -------------------------------------------------------------- Cenas de fato

func _instancia(caminho: String) -> void:
	assert_true(ResourceLoader.exists(caminho), "%s existe" % caminho)
	var cena := load(caminho) as PackedScene
	assert_not_null(cena, "%s carrega como PackedScene" % caminho)
	if cena == null:
		return
	var no := cena.instantiate()
	assert_not_null(no, "%s instancia" % caminho)
	add_child_autofree(no)


func test_os_onze_jogos_de_tabuleiro_instanciam() -> void:
	for caminho in JOGOS_DE_TABULEIRO:
		_instancia(caminho)


func test_os_jogos_de_cartas_e_de_festa_instanciam() -> void:
	for caminho in JOGOS_DE_CARTAS + JOGOS_DE_FESTA:
		_instancia(caminho)


func test_os_menus_instanciam() -> void:
	for caminho in MENUS:
		_instancia(caminho)


func test_os_componentes_3d_compartilhados_instanciam() -> void:
	for caminho in COMPONENTES_3D:
		_instancia(caminho)


func test_o_tema_da_interface_carrega() -> void:
	var tema: String = ProjectSettings.get_setting("gui/theme/custom", "")
	assert_ne(tema, "", "tema configurado")
	assert_true(ResourceLoader.exists(tema), "%s existe" % tema)
	assert_true(load(tema) is Theme, "%s e um Theme" % tema)


# --------------------------------------------------- Ciclo de vida compartilhado

## O ciclo que os 16 jogos repetiam passou a morar em shared/BaseGame.gd.
## Os dois testes abaixo trancam isso pelo lado de fora: que todo jogo de fato
## herda a classe, e que nenhum voltou a escrever a propria copia.

const CICLO_COMPARTILHADO := [
	"func _on_btn_back_pressed",
	"func _on_back_pressed",
	"func _on_btn_restart_pressed",
	"func _on_restart_pressed",
	"var game_over",
]


func _scripts_dos_jogos() -> Array[String]:
	var achados: Array[String] = []
	var jogos := DirAccess.open("res://games")
	assert_not_null(jogos, "res://games abre")
	if jogos == null:
		return achados
	for pasta in jogos.get_directories():
		var dir := DirAccess.open("res://games".path_join(pasta))
		if dir == null:
			continue
		for arquivo in dir.get_files():
			if arquivo.ends_with(".gd"):
				achados.append("res://games".path_join(pasta).path_join(arquivo))
	return achados


func test_cada_jogo_volta_para_o_menu_da_sua_categoria() -> void:
	var esperado := {}
	for definicao in GameCatalog.get_board_games():
		esperado[definicao.scene_path] = BaseGame.MENU_TABULEIRO
	for definicao in GameCatalog.get_card_games():
		esperado[definicao.scene_path] = BaseGame.MENU_CARTAS
	for definicao in GameCatalog.get_party_games():
		esperado[definicao.scene_path] = BaseGame.MENU_FESTA
	esperado["res://games/video_poker/VideoPokerGame.tscn"] = BaseGame.MENU_CASSINO
	assert_eq(esperado.size(), 36, "os 35 jogos do catalogo e o Video Poker")

	for caminho in esperado:
		var jogo: Node = add_child_autofree((load(caminho) as PackedScene).instantiate())
		assert_true(jogo is BaseGame, "%s herda BaseGame" % caminho)
		if jogo is BaseGame:
			assert_eq((jogo as BaseGame).menu_scene_path, esperado[caminho],
				"%s volta para o menu da categoria" % caminho)


func test_nenhum_jogo_reescreve_o_ciclo_de_vida() -> void:
	var scripts := _scripts_dos_jogos()
	assert_gt(scripts.size(), 16, "um script por jogo, no minimo")
	for caminho in scripts:
		var codigo := FileAccess.get_file_as_string(caminho)
		assert_ne(codigo, "", "%s foi lido" % caminho)
		for assinatura in CICLO_COMPARTILHADO:
			assert_false(codigo.contains(assinatura),
				"%s redeclara '%s' — o ciclo mora em shared/BaseGame.gd" % [caminho, assinatura])


# ------------------------------------------- o Voltar do aparelho (Android)

## O gesto Voltar do Android fechava o aplicativo INTEIRO, de qualquer tela.
##
## `application/config/quit_on_go_back` nasce ligado e nenhuma tela tratava
## NOTIFICATION_WM_GO_BACK_REQUEST: quem apertava Voltar no meio de uma partida
## -- o gesto mais natural do aparelho para sair de uma tela -- perdia o
## aplicativo, e nao a tela. Sem estas duas condicoes juntas o defeito volta,
## e volta em silencio: no computador nao ha gesto de Voltar para revelar.
## Anota o pedido de voltar sem trocar de cena.
class VoltaSemNavegar extends BaseGame:
	var voltas: int = 0

	func go_back_to_menu() -> void:
		voltas += 1


func test_o_voltar_do_aparelho_nao_fecha_o_aplicativo() -> void:
	assert_false(get_tree().quit_on_go_back,
		"o SceneManager desliga o fechar-no-voltar da engine")

	var telas := {
		"res://core/telas/MenuTabuleiro.tscn": "menu de tabuleiro",
		"res://core/telas/MenuCartas.tscn": "menu de cartas",
		"res://core/telas/MenuFesta.tscn": "menu de festa",
		"res://core/telas/PerfilScreen.tscn": "perfil",
		"res://core/telas/LobbyScreen.tscn": "sala de rede",
	}
	for caminho in telas:
		var tela: Node = add_child_autofree((load(caminho) as PackedScene).instantiate())
		assert_true(tela.has_method("voltar_do_aparelho"),
			"%s trata o Voltar do aparelho" % telas[caminho])

	# Todo jogo trata, porque herda de BaseGame.
	var jogo: Node = add_child_autofree(
		(load("res://games/batalha_naval/BattleshipGame.tscn") as PackedScene).instantiate())
	assert_true(jogo.has_method("voltar_do_aparelho"), "e todo jogo tambem, por BaseGame")
	# O retorno e conferido num duble que NAO navega: chamar o Voltar numa cena
	# de verdade dispara `SceneManager.goto_scene`, que troca a cena corrente
	# do processo da suite por um MenuTabuleiro de tela inteira -- e ele fica
	# la, engolindo todo clique dos testes de toque que rodam depois.
	var duble := VoltaSemNavegar.new()
	add_child_autofree(duble)
	assert_true(duble.voltar_do_aparelho(), "de dentro da partida o Voltar sempre e tratado")
	assert_eq(duble.voltas, 1, "e leva ao menu da categoria")

	# O menu principal e o topo da pilha: la o Voltar sai do aplicativo, que e o
	# que o Android espera. E por isso que ele NAO trata.
	var menu: Node = add_child_autofree(
		(load("res://core/telas/MainMenu.tscn") as PackedScene).instantiate())
	assert_false(menu.has_method("voltar_do_aparelho"),
		"no menu principal o Voltar sai do aplicativo, de proposito")


func test_todos_os_jogos_desbloqueados_no_nivel_1() -> void:
	for def in GameCatalog.get_all_games():
		assert_lte(def.unlock_level, 1,
			"%s deve ser liberado no nivel 1 para novos jogadores" % def.title)


func test_barramento_tem_sinal_toast_requested() -> void:
	assert_true(GameEventBus.has_signal("toast_requested"),
		"GameEventBus possui sinal toast_requested")
