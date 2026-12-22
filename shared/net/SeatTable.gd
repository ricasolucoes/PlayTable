class_name SeatTable
extends RefCounted

## Quem senta em cada cadeira da mesa.
##
## Os jogos de dois assentos resolviam isto com duas bandeiras (`vs_ai`,
## `em_rede`) e um `_meu()`. Uma mesa de Copas tem quatro cadeiras, uma de
## Guerra tem seis, e a pergunta que cada jogo faz a cada vez e a mesma:
## "quem produz a jogada desta cadeira -- a pessoa deste aparelho, o outro
## aparelho, a maquina, ou a pessoa ao lado que pega o telefone?".
##
## Convenção, válida para todos os jogos de mesa de N assentos:
##
##   - fora da rede, o índice 0 é a pessoa deste aparelho, e o resto é máquina
##     (`AI`) ou a pessoa ao lado (`PASS`, passa-e-joga);
##   - em rede, os primeiros índices são as pessoas da sala, na ordem dos
##     lugares: o índice `i` é o lugar `i + 1` do `NetworkManager`. A mesa é a
##     MESMA em todos os aparelhos; muda só qual índice é `LOCAL`;
##   - o que sobra é máquina, e a cadeira de quem sai também passa a ser.
##
## A máquina é calculada SÓ no aparelho do anfitrião e viaja como jogada
## (`MatchSync`); os outros a aplicam sem pensar. É o que `ai_runs_here()` e
## `expects_from_network()` respondem. Se o anfitrião sair, `seat_left()` passa
## essa tarefa para o próximo.

enum Kind {
	LOCAL,   ## A pessoa deste aparelho.
	REMOTE,  ## Uma pessoa em outro aparelho.
	AI,      ## A maquina.
	PASS,    ## Outra pessoa neste aparelho (passa-e-joga).
}

var count: int = 2
var kinds: Array[int] = []


## A cadeira do anfitrião da sala.
var host: int = 0


## Monta a mesa para `seats` cadeiras.
##
## `net_active` e `net_seat` são `BaseGame.net_active()` e `BaseGame.net_seat()`;
## `people` é quantas pessoas começaram a partida. `vs_ai` só importa fora da
## rede: falso põe pessoas ao lado nas cadeiras restantes em vez da máquina.
static func build(seats: int, net_active: bool, net_seat: int, vs_ai: bool = true, people: int = 2) -> SeatTable:
	var mesa := SeatTable.new()
	mesa.count = maxi(seats, 1)
	mesa.kinds.resize(mesa.count)
	for i in mesa.count:
		if net_active and mesa.count >= 2:
			# Em rede o que sobra é sempre máquina.
			mesa.kinds[i] = Kind.LOCAL if i == net_seat - 1 else (Kind.REMOTE if i < people else Kind.AI)
		elif i == 0:
			mesa.kinds[i] = Kind.LOCAL
		else:
			mesa.kinds[i] = Kind.AI if vs_ai else Kind.PASS
	return mesa


## Atalho para quem já tem o jogo em mãos: lê a rede do próprio `BaseGame`,
## inclusive quem já saiu antes de uma rodada nova.
static func for_game(game: BaseGame, seats: int, vs_ai: bool = true) -> SeatTable:
	var mesa := build(seats, game.net_active(), game.net_seat(), vs_ai, game.net_seats())
	if game.net_active():
		mesa.host = NetworkManager.host_seat - 1
		for i in mini(mesa.count, game.net_seats()):
			if not NetworkManager.has_human(i + 1):
				mesa.kinds[i] = Kind.AI
	return mesa


## A pessoa da cadeira `i` saiu: a máquina assume. Chame de
## `_on_net_player_left(seat)` com `seat - 1`.
func seat_left(i: int) -> void:
	if is_remote(i):
		kinds[i] = Kind.AI
	host = NetworkManager.host_seat - 1


func kind_of(i: int) -> int:
	if i < 0 or i >= count:
		return Kind.AI
	return kinds[i]


func is_local(i: int) -> bool:
	return kind_of(i) == Kind.LOCAL


func is_remote(i: int) -> bool:
	return kind_of(i) == Kind.REMOTE


func is_ai(i: int) -> bool:
	return kind_of(i) == Kind.AI


func is_pass(i: int) -> bool:
	return kind_of(i) == Kind.PASS


## Gente, em qualquer aparelho.
func is_human(i: int) -> bool:
	return not is_ai(i)


## A cadeira da pessoa deste aparelho.
func local_index() -> int:
	return kinds.find(Kind.LOCAL)


## A cadeira do outro aparelho, ou -1 fora da rede.
func remote_index() -> int:
	return kinds.find(Kind.REMOTE)


## Há outra pessoa em rede na mesa?
func online() -> bool:
	return remote_index() != -1


## Em rede, quem abriu a sala manda: e o unico que calcula a maquina e sorteia.
func is_host() -> bool:
	return online() and local_index() == host


## Este aparelho pensa pela maquina desta cadeira? Fora da rede, sempre; em
## rede, so quem abriu a sala.
func ai_runs_here(i: int) -> bool:
	return is_ai(i) and (not online() or is_host())


## Este aparelho produz a jogada desta cadeira (pessoa daqui, pessoa ao lado
## ou maquina calculada aqui).
func acts_here(i: int) -> bool:
	return is_local(i) or is_pass(i) or ai_runs_here(i)


## A jogada desta cadeira chega pela rede.
func expects_from_network(i: int) -> bool:
	return online() and not acts_here(i)


## A mensagem do lugar `sender` pode jogar por esta cadeira? Cada um joga pela
## própria, e o anfitrião também pelas da máquina.
func may_act(sender: int, i: int) -> bool:
	return sender == i + 1 if is_remote(i) else is_ai(i) and sender == host + 1


## Ha mais de uma pessoa neste aparelho (passa-e-joga)?
func pass_and_play() -> bool:
	return kinds.has(Kind.PASS)


func human_count() -> int:
	var n := 0
	for k in kinds:
		if k != Kind.AI:
			n += 1
	return n


## A proxima cadeira no sentido `dir` (+1 horario, -1 anti-horario).
func next(i: int, dir: int = 1) -> int:
	return posmod(i + (1 if dir >= 0 else -1), count)


## Cadeiras alternadas formam times: 0 e 2 contra 1 e 3.
func team_of(i: int) -> int:
	return i % 2


## O parceiro na mesa de quatro (0 <-> 2, 1 <-> 3); -1 quando nao ha duplas.
func partner_of(i: int) -> int:
	if count != 4:
		return -1
	return (i + 2) % count


func opponents_of(i: int) -> Array[int]:
	var saida: Array[int] = []
	for j in count:
		if j != i and (count != 4 or team_of(j) != team_of(i)):
			saida.append(j)
	return saida


## Chave de traducao do nome curto da cadeira, para HUD e placar. `NET_YOU` e a
## pessoa daqui; quem está em rede usa o próprio nome (`BaseGame.net_name`),
## por isso devolve vazio; a maquina e a pessoa ao lado usam chaves genericas
## que ja existem no CSV.
func label_key(i: int) -> String:
	match kind_of(i):
		Kind.LOCAL:
			return "NET_YOU"
		Kind.REMOTE:
			return ""
		Kind.PASS:
			return "SEAT_PLAYER_N"
		_:
			return "SEAT_AI_N"


## Descricao da cadeira ja traduzida: "Voce", o nome de quem está em rede,
## "Jogador 3", "IA 2". `numero` e o que aparece no rotulo generico.
func display_name(i: int, game: BaseGame) -> String:
	match kind_of(i):
		Kind.LOCAL:
			return game.tr("NET_YOU")
		Kind.REMOTE:
			return game.net_name(i + 1)
		Kind.PASS:
			return game.tr("SEAT_PLAYER_N") % (i + 1)
		_:
			return game.tr("SEAT_AI_N") % _ai_ordinal(i)


## A maquina desta cadeira e a primeira, a segunda... contando so as maquinas.
func _ai_ordinal(i: int) -> int:
	var n := 0
	for j in range(i + 1):
		if is_ai(j):
			n += 1
	return n
