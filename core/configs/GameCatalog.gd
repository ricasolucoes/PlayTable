## GameCatalog: Central registry of all available games.
##
## Provides a single source of truth for game definitions, replacing
## hardcoded scene paths scattered across menu scripts. To add a new game,
## simply add a new entry to the appropriate list below.
class_name GameCatalog
extends RefCounted

## Modos de partida, encurtados para o catálogo caber numa linha por jogo.
##
## Cada jogo é marcado pelo que o seu código realmente faz hoje. Os jogos com
## `DUPLA` exibem uma alternância local na própria mesa, enquanto os demais
## continuam restritos ao modo indicado.
const SOLO := GameDefinition.Mode.SOLO
const IA := GameDefinition.Mode.AI
const DUPLA := GameDefinition.Mode.VERSUS


## Returns all board game definitions.
static func get_board_games() -> Array[GameDefinition]:
	return [
		GameDefinition.create("GAME_CONNECT4", "🔴", "res://games/quatro_em_linha/ConnectFourGame.tscn", &"board", "GAME_DESC_CONNECT_FOUR")
			.tagged("GENRE_STRATEGY", IA | DUPLA).networked(),
		GameDefinition.create("GAME_TICTACTOE", "❌", "res://games/jogo_da_velha/TicTacToeGame.tscn", &"board", "GAME_DESC_TIC_TAC_TOE")
			.tagged("GENRE_CLASSIC", IA | DUPLA).networked(),
		GameDefinition.create("GAME_CHECKERS", "⬛", "res://games/damas/CheckersGame.tscn", &"board", "GAME_DESC_CHECKERS")
			.tagged("GENRE_CLASSIC", IA | DUPLA).networked(),
		GameDefinition.create("GAME_CHESS", "♞", "res://games/xadrez/ChessGame.tscn", &"board", "GAME_DESC_CHESS")
			.tagged("GENRE_STRATEGY", IA | DUPLA).networked(),
		GameDefinition.create("GAME_BATTLESHIP", "🚢", "res://games/batalha_naval/BattleshipGame.tscn", &"board", "GAME_DESC_BATTLESHIP")
			.tagged("GENRE_STRATEGY", IA).networked(),
		GameDefinition.create("GAME_REVERSI", "⚫", "res://games/reversi/ReversiGame.tscn", &"board", "GAME_DESC_REVERSI")
			.tagged("GENRE_STRATEGY", IA | DUPLA).networked(),
		GameDefinition.create("GAME_MANCALA", "💎", "res://games/mancala/MancalaGame.tscn", &"board", "GAME_DESC_MANCALA")
			.tagged("GENRE_ANCESTRAL", IA | DUPLA).networked(),
		GameDefinition.create("GAME_LUDO", "🎲", "res://games/ludo/LudoGame.tscn", &"board", "GAME_DESC_LUDO")
			.tagged("GENRE_RACE", IA | DUPLA).networked(2, 4, true),
		GameDefinition.create("GAME_SENET", "𓁹", "res://games/senet/SenetGame.tscn", &"board", "GAME_DESC_SENET")
			.tagged("GENRE_EGYPT", IA | DUPLA).networked(),
		GameDefinition.create("GAME_SOLITAIRE", "🔘", "res://games/solitario/PegSolitaireGame.tscn", &"board", "GAME_DESC_PEG_SOLITAIRE")
			.tagged("GENRE_PUZZLE", SOLO),
		GameDefinition.create("GAME_MINESWEEPER", "💣", "res://games/campo_minado/MinesweeperGame.tscn", &"board", "GAME_DESC_MINESWEEPER")
			.tagged("GENRE_LOGIC", SOLO),
		GameDefinition.create("GAME_SUDOKU", "🔢", "res://games/sudoku/SudokuGame.tscn", &"board", "GAME_DESC_SUDOKU")
			.tagged("GENRE_LOGIC", SOLO),
		GameDefinition.create("GAME_DOMINO", "🁣", "res://games/domino/DominoGame.tscn", &"board", "GAME_DESC_DOMINO")
			.tagged("GENRE_CLASSIC", IA).networked(2, 4, true),
		GameDefinition.create("GAME_HANOI", "🗼", "res://games/hanoi/HanoiGame.tscn", &"board", "GAME_DESC_HANOI")
			.tagged("GENRE_LOGIC", SOLO),
		GameDefinition.create("GAME_NIM", "🪙", "res://games/nim/NimGame.tscn", &"board", "GAME_DESC_NIM")
			.tagged("GENRE_STRATEGY", IA | DUPLA).networked(),
		GameDefinition.create("GAME_GAMAO", "🎲", "res://games/gamao/BackgammonGame.tscn", &"board", "GAME_DESC_BACKGAMMON")
			.tagged("GENRE_STRATEGY", IA | DUPLA).networked(),
		GameDefinition.create("GAME_NUMBER_PATH", "🛣️", "res://games/caminho_numerico/NumberPathGame.tscn", &"board", "GAME_DESC_NUMBER_PATH")
			.tagged("GENRE_PUZZLE", SOLO),
	]


## Returns all card game definitions.
static func get_card_games() -> Array[GameDefinition]:
	return [
		GameDefinition.create("GAME_KLONDIKE", "🃏", "res://games/paciencia/KlondikeGame.tscn", &"cards", "GAME_DESC_KLONDIKE")
			.tagged("GENRE_PATIENCE", SOLO),
		GameDefinition.create("GAME_SPIDER", "🕷️", "res://games/paciencia_spider/SpiderGame.tscn", &"cards", "GAME_DESC_SPIDER")
			.tagged("GENRE_PATIENCE", SOLO),
		GameDefinition.create("GAME_MEMORY", "🧠", "res://games/memoria/MemoryGame.tscn", &"cards", "GAME_DESC_MEMORY")
			.tagged("GENRE_MEMORY", SOLO | DUPLA).networked(2, 4, true),
		GameDefinition.create("GAME_BLACKJACK", "🂡", "res://games/blackjack/BlackjackGame.tscn", &"cards", "GAME_DESC_BLACKJACK")
			.tagged("GENRE_CASINO", IA).networked(2, 5, true),
		GameDefinition.create("GAME_UNOLIKE", "🌈", "res://games/unolike/UnoLikeGame.tscn", &"cards", "GAME_DESC_UNO_LIKE")
			.tagged("GENRE_SHEDDING", IA).networked(2, 4, true),
		GameDefinition.create("GAME_POKER", "♠", "res://games/poker/PokerGame.tscn", &"cards", "GAME_DESC_POKER")
			.tagged("GENRE_HOLDEM", IA).networked(2, 5, true),
		GameDefinition.create("SOCIAL_TRUCO_PAULISTA", "4♣", "res://games/truco_paulista/Game.tscn", &"cards", "SOCIAL_DESC_TRUCO_PAULISTA")
			.tagged("GENRE_TRICKS", IA).networked(2, 4, true),
		GameDefinition.create("SOCIAL_TRUCO_MINEIRO", "7♥", "res://games/truco_mineiro/Game.tscn", &"cards", "SOCIAL_DESC_TRUCO_MINEIRO")
			.tagged("GENRE_TRICKS", IA).networked(2, 4, true),
		GameDefinition.create("SOCIAL_FODINHA", "3♠", "res://games/fodinha/Game.tscn", &"cards", "SOCIAL_DESC_FODINHA")
			.tagged("GENRE_TRICKS", IA).networked(2, 4, true),
		GameDefinition.create("SOCIAL_BURACO", "♦", "res://games/buraco/Game.tscn", &"cards", "SOCIAL_DESC_BURACO")
			.tagged("GENRE_MELDS", IA).networked(2, 4, true),
		GameDefinition.create("SOCIAL_CACHETA", "Q♣", "res://games/cacheta/Game.tscn", &"cards", "SOCIAL_DESC_CACHETA")
			.tagged("GENRE_MELDS", IA).networked(2, 4, true),
		GameDefinition.create("SOCIAL_PIFE", "J♦", "res://games/pife/Game.tscn", &"cards", "SOCIAL_DESC_PIFE")
			.tagged("GENRE_MELDS", IA).networked(2, 4, true),
		GameDefinition.create("SOCIAL_SETE_E_MEIO", "7½", "res://games/sete_e_meio/Game.tscn", &"cards", "SOCIAL_DESC_SETE_E_MEIO")
			.tagged("GENRE_BANKER", IA).networked(2, 4, true),
	]


## Jogos de bar e de roda: dados, palitos, atenção e palavras. Não são de
## tabuleiro nem de baralho, e não apostam moeda.
static func get_party_games() -> Array[GameDefinition]:
	return [
		GameDefinition.create("SOCIAL_DADOS_BLEFE", "⚄", "res://games/dados_blefe/Game.tscn", &"party", "SOCIAL_DESC_DADOS_BLEFE")
			.tagged("GENRE_BLUFF", IA | GameDefinition.Mode.TABLE).networked(2, 6, true),
		GameDefinition.create("SOCIAL_BATALHA_DADOS", "⚂", "res://games/batalha_dados/Game.tscn", &"party", "SOCIAL_DESC_BATALHA_DADOS")
			.tagged("GENRE_DICE", IA).networked(2, 3, true),
		GameDefinition.create("SOCIAL_PURRINHA", "Ⅲ", "res://games/purrinha/Game.tscn", &"party", "SOCIAL_DESC_PURRINHA")
			.tagged("GENRE_BLUFF", IA).networked(2, 3, true),
		GameDefinition.create("SOCIAL_ONDE_ESTA_AS", "A♠", "res://games/onde_esta_as/Game.tscn", &"party", "SOCIAL_DESC_ONDE_ESTA_AS")
			.tagged("GENRE_ATTENTION", SOLO),
		GameDefinition.create("SOCIAL_STOP", "Ab", "res://games/stop/Game.tscn", &"party", "SOCIAL_DESC_STOP")
			.tagged("GENRE_WORDS", DUPLA).networked(2, 6, true),
	]


## Só o que aposta: os simuladores com moedas PT e o Video Poker, que joga com
## as fichas da própria mesa. Têm acesso próprio pelo MenuCassino. Entrar na
## lista geral os colocaria nas sugestões da tela inicial antes do desbloqueio
## e do aviso.
static func get_casino_games() -> Array[GameDefinition]:
	return [
		GameDefinition.create("GAME_ROULETTE", "🎰", "res://games/roleta_americana/RouletteGame.tscn", &"casino", "GAME_DESC_ROULETTE")
			.tagged("GENRE_CASINO", SOLO | GameDefinition.Mode.TABLE),
		GameDefinition.create("GAME_KENO", "⑧", "res://games/keno/KenoGame.tscn", &"casino", "GAME_DESC_KENO")
			.tagged("GENRE_CASINO", SOLO),
		GameDefinition.create("GAME_BACCARAT", "♠", "res://games/baccarat/BaccaratGame.tscn", &"casino", "GAME_DESC_BACCARAT")
			.tagged("GENRE_CASINO", SOLO),
		GameDefinition.create("GAME_SLOTS", "7", "res://games/caca_niqueis/SlotsGame.tscn", &"casino", "GAME_DESC_SLOTS")
			.tagged("GENRE_CASINO", SOLO),
		GameDefinition.create("GAME_FORTUNE", "✧", "res://games/roda_da_fortuna/FortuneGame.tscn", &"casino", "GAME_DESC_FORTUNE")
			.tagged("GENRE_CASINO", SOLO),
		GameDefinition.create("GAME_DRAGON_TIGER", "♦", "res://games/dragon_tiger/DragonTigerGame.tscn", &"casino", "GAME_DESC_DRAGON_TIGER")
			.tagged("GENRE_CASINO", SOLO | GameDefinition.Mode.TABLE),
		GameDefinition.create("GAME_VIDEO_POKER", "J♠", "res://games/video_poker/VideoPokerGame.tscn", &"casino", "GAME_DESC_VIDEO_POKER")
			.tagged("GENRE_CASINO", SOLO),
	]


## O que o MenuCassino mostra: os jogos de aposta e, antes deles, o Texas
## Hold'em. Ele continua sendo de Cartas, com progresso e rede; aqui é só um
## segundo caminho até a mesma mesa.
static func get_casino_menu_games() -> Array[GameDefinition]:
	var games: Array[GameDefinition] = [find_by_id("poker")]
	games.append_array(get_casino_games())
	return games


## Como cada categoria se divide no menu: título da seção e os gêneros dela.
## Gênero fora de toda seção cai na última, para jogo novo nunca sumir da lista.
const SECTIONS := {
	&"board": [
		["MENU_SEC_DUEL", ["GENRE_STRATEGY", "GENRE_CLASSIC"]],
		["MENU_SEC_PATH", ["GENRE_RACE", "GENRE_EGYPT", "GENRE_ANCESTRAL"]],
		["MENU_SEC_SOLO", ["GENRE_PUZZLE", "GENRE_LOGIC"]],
	],
	&"cards": [
		["MENU_SEC_TABLE", ["GENRE_HOLDEM", "GENRE_TRICKS", "GENRE_MELDS", "GENRE_SHEDDING"]],
		["MENU_SEC_BANK", ["GENRE_CASINO", "GENRE_BANKER"]],
		["MENU_SEC_SOLO", ["GENRE_PATIENCE", "GENRE_MEMORY"]],
	],
}


## Agrupa uma lista já filtrada: `[{"title": chave, "games": [...]}]`, sem as
## seções vazias. Categoria sem divisão volta inteira, com título vazio.
static func sections(games: Array[GameDefinition]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if games.is_empty():
		return out
	var layout: Array = SECTIONS.get(games[0].category, [["", []]])
	for section in layout:
		out.append({"title": section[0], "games": [] as Array[GameDefinition]})
	for game in games:
		var place := layout.size() - 1
		for i in layout.size():
			if game.genre in layout[i][1]:
				place = i
				break
		out[place].games.append(game)
	return out.filter(func(section: Dictionary) -> bool: return not section.games.is_empty())


## Jogos da coleção clássica que contam para o progresso, missões e maestria.
static func get_all_games() -> Array[GameDefinition]:
	var all: Array[GameDefinition] = []
	all.append_array(get_board_games())
	all.append_array(get_card_games())
	all.append_array(get_party_games())
	return all


## Os jogos que aceitam partida em rede, na ordem dos menus.
##
## Sai do `networked()` de cada entrada, e não de uma lista de ids à parte:
## jogo novo que ganhe `_on_net_move()` entra aqui pela própria linha, com o
## número de aparelhos que aceita.
static func get_net_games() -> Array[GameDefinition]:
	var saida: Array[GameDefinition] = []
	for def in get_all_games():
		if def.has_mode(GameDefinition.Mode.ONLINE):
			saida.append(def)
	return saida


## O jogo em rede com este id, ou `null`. Anúncio, código de sala e mensagem de
## outro aparelho só abrem cena que passe por aqui.
static func net_game(game_id: String) -> GameDefinition:
	for def in get_net_games():
		if game_id_of(def) == game_id:
			return def
	return null


## Identificador do jogo no barramento de eventos e no perfil, tirado da pasta
## da cena (`res://games/gamao/BackgammonGame.tscn` -> `gamao`). O mesmo
## calculo que `BaseGame._derive_game_id()` faz, para os dois lados falarem o
## mesmo id sem uma tabela de tradução no meio.
static func game_id_of(def: GameDefinition) -> String:
	return id_from_scene_path(def.scene_path)


static func id_from_scene_path(scene_path: String) -> String:
	if scene_path.begins_with("res://games/"):
		var parts := scene_path.split("/")
		if parts.size() >= 4:
			return parts[3]
	return "playtable"


## Categoria do jogo (`board`, `cards`, `party` ou `casino`) a partir do id. Vazio quando o id não
## corresponde a nenhum jogo do catálogo.
static func categoria(game_id: String) -> StringName:
	var def := find_by_id(game_id)
	return def.category if def != null else &""


## Menu para onde o Voltar do jogo leva: o da categoria dele.
static func menu_of(game_id: String) -> String:
	match categoria(game_id):
		&"cards": return BaseGame.MENU_CARTAS
		&"party": return BaseGame.MENU_FESTA
		&"casino": return BaseGame.MENU_CASSINO
	return BaseGame.MENU_TABULEIRO


static func find_by_id(game_id: String) -> GameDefinition:
	for def in get_all_games():
		if game_id_of(def) == game_id:
			return def
	for def in get_casino_games():
		if game_id_of(def) == game_id:
			return def
	return null


## Ids da coleção clássica, na ordem em que aparecem nos menus.
static func all_game_ids() -> Array[String]:
	var ids: Array[String] = []
	for def in get_all_games():
		ids.append(game_id_of(def))
	return ids


## Nome do jogo na barra de cima, no idioma de agora.
##
## O catálogo é a única fonte do nome: até agora a tela dizia "Damas 3D" e o
## catálogo dizia "Damas", duas verdades para a mesma coisa. Nenhum título
## precisa encurtar -- o mais comprido, "Jogo de Cores & Cartas", cabe nos 720 px
## do viewport lógico ao lado do voltar e do placar, e o que passar disso o
## próprio rótulo corta com reticências.
static func bar_title(game_id: String) -> String:
	var def := find_by_id(game_id)
	return def.display_name() if def != null else ""
