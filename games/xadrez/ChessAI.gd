class_name ChessAI
extends RefCounted

## O motor de produção fica em rust/src/chess. Sem a extensão no editor,
## o negamax em GDScript preserva os onze níveis e o jogo offline.
##
## A busca aumenta a profundidade a cada iteração. Ao esgotar o tempo,
## o motor usa o resultado da última iteração completa.

static var VALOR := PackedInt32Array([0, 100, 320, 330, 500, 900, 0])
const MATE := 100000
const INFINITO := 1000000

const M_MASK := ChessRules.M_MASK
const M_FROM := ChessRules.M_FROM
const M_TO_SHIFT := ChessRules.M_TO_SHIFT
const M_PROMO_SHIFT := ChessRules.M_PROMO_SHIFT
const M_EP := ChessRules.M_EP
const M_SCORE_SHIFT := ChessRules.M_SCORE_SHIFT

## Abaixo deste material pesado (sem peoes) o rei sai do canto e vai para o
## centro: a tabela de final entra no lugar da de meio-jogo.
const LIMIAR_FINAL := 1300

## Tabelas de posicao (Michniewski), vistas pelas brancas: a primeira linha e
## a oitava fileira, que e a linha 0 do tabuleiro. As pretas leem a tabela
## espelhada (indice ^ 56).
static var PST_PAWN := PackedInt32Array([
	0, 0, 0, 0, 0, 0, 0, 0,
	50, 50, 50, 50, 50, 50, 50, 50,
	10, 10, 20, 30, 30, 20, 10, 10,
	5, 5, 10, 25, 25, 10, 5, 5,
	0, 0, 0, 20, 20, 0, 0, 0,
	5, -5, -10, 0, 0, -10, -5, 5,
	5, 10, 10, -20, -20, 10, 10, 5,
	0, 0, 0, 0, 0, 0, 0, 0,
])
static var PST_KNIGHT := PackedInt32Array([
	-50, -40, -30, -30, -30, -30, -40, -50,
	-40, -20, 0, 0, 0, 0, -20, -40,
	-30, 0, 10, 15, 15, 10, 0, -30,
	-30, 5, 15, 20, 20, 15, 5, -30,
	-30, 0, 15, 20, 20, 15, 0, -30,
	-30, 5, 10, 15, 15, 10, 5, -30,
	-40, -20, 0, 5, 5, 0, -20, -40,
	-50, -40, -30, -30, -30, -30, -40, -50,
])
static var PST_BISHOP := PackedInt32Array([
	-20, -10, -10, -10, -10, -10, -10, -20,
	-10, 0, 0, 0, 0, 0, 0, -10,
	-10, 0, 5, 10, 10, 5, 0, -10,
	-10, 5, 5, 10, 10, 5, 5, -10,
	-10, 0, 10, 10, 10, 10, 0, -10,
	-10, 10, 10, 10, 10, 10, 10, -10,
	-10, 5, 0, 0, 0, 0, 5, -10,
	-20, -10, -10, -10, -10, -10, -10, -20,
])
static var PST_ROOK := PackedInt32Array([
	0, 0, 0, 0, 0, 0, 0, 0,
	5, 10, 10, 10, 10, 10, 10, 5,
	-5, 0, 0, 0, 0, 0, 0, -5,
	-5, 0, 0, 0, 0, 0, 0, -5,
	-5, 0, 0, 0, 0, 0, 0, -5,
	-5, 0, 0, 0, 0, 0, 0, -5,
	-5, 0, 0, 0, 0, 0, 0, -5,
	0, 0, 0, 5, 5, 0, 0, 0,
])
static var PST_QUEEN := PackedInt32Array([
	-20, -10, -10, -5, -5, -10, -10, -20,
	-10, 0, 0, 0, 0, 0, 0, -10,
	-10, 0, 5, 5, 5, 5, 0, -10,
	-5, 0, 5, 5, 5, 5, 0, -5,
	0, 0, 5, 5, 5, 5, 0, -5,
	-10, 5, 5, 5, 5, 5, 0, -10,
	-10, 0, 5, 0, 0, 0, 0, -10,
	-20, -10, -10, -5, -5, -10, -10, -20,
])
static var PST_KING_MID := PackedInt32Array([
	-30, -40, -40, -50, -50, -40, -40, -30,
	-30, -40, -40, -50, -50, -40, -40, -30,
	-30, -40, -40, -50, -50, -40, -40, -30,
	-30, -40, -40, -50, -50, -40, -40, -30,
	-20, -30, -30, -40, -40, -30, -30, -20,
	-10, -20, -20, -20, -20, -20, -20, -10,
	20, 20, 0, 0, 0, 0, 20, 20,
	20, 30, 10, 0, 0, 10, 30, 20,
])
static var PST_KING_END := PackedInt32Array([
	-50, -40, -30, -20, -20, -30, -40, -50,
	-30, -20, -10, 0, 0, -10, -20, -30,
	-30, -10, 20, 30, 30, 20, -10, -30,
	-30, -10, 30, 40, 40, 30, -10, -30,
	-30, -10, 30, 40, 40, 30, -10, -30,
	-30, -10, 20, 30, 30, 20, -10, -30,
	-30, -30, 0, 0, 0, 0, -30, -30,
	-50, -30, -30, -30, -30, -30, -30, -50,
])
static var PST := [PST_PAWN, PST_PAWN, PST_KNIGHT, PST_BISHOP, PST_ROOK, PST_QUEEN, PST_KING_MID]


# --------------------------------------------------------------- degrau

## Perfil de contingência para plataformas sem a biblioteca nativa.
static func profile_for(level: int) -> Dictionary:
	var n := clampi(level, 0, 10)
	return {
		"depth": [2, 2, 2, 3, 3, 4, 4, 5, 6, 7, 9][n],
		"noise": [165, 85, 42, 25, 10, 0, 0, 0, 0, 0, 0][n],
		"time_ms": [80, 120, 180, 250, 350, 600, 900, 1300, 1800, 2500, 3500][n],
		"quiesce": n >= 4,
	}


# --------------------------------------------------------------- entrada

## O lance escolhido para o estado, codificado (`ChessRules.decode` abre), ou
## -1 sem lance legal.
static func choose_move(estado: Dictionary, level: int) -> int:
	if ChessRules.game_state(estado) != ChessRules.Result.PLAYING:
		return -1
	if ClassDB.class_exists(&"PlayTableChess"):
		var motor: RefCounted = ClassDB.instantiate(&"PlayTableChess")
		var uci: String = motor.call(&"choose_move", ChessRules.fen(estado), _anteriores(estado), level)
		var m := _validar(estado, uci)
		if m >= 0:
			return m
		push_warning("ChessAI: lance nativo inválido, usando busca local.")
	return choose_encoded(estado["b"], int(estado["turn"]), int(estado["castle"]), int(estado["ep"]), level)


static func _anteriores(estado: Dictionary) -> PackedStringArray:
	var hist: Array = estado.hist
	return PackedStringArray(hist.slice(0, maxi(0, hist.size() - 1)))


## A cena só aplica um lance que suas próprias regras também aceitam.
static func _validar(estado: Dictionary, uci: String) -> int:
	if uci.length() not in [4, 5]:
		return -1
	return ChessRules.find_move(estado, ChessRules.sq(uci.left(2)),
		ChessRules.sq(uci.substr(2, 2)), ChessRules.promo_code(uci.substr(4)))


## Ponte para o WorkerThreadPool: escreve o lance em `saida`. Recebe so
## valores planos, entao a cena pode ser fechada com a busca no ar.
static func pensar_em_tarefa(estado: Dictionary, level: int, saida: Array) -> void:
	saida.append(choose_encoded(estado.b, estado.turn, estado.castle, estado.ep, level))


## O dono da espera é estático para liberar a tarefa mesmo se a cena sair.
static func ponder(estado: Dictionary) -> RefCounted:
	if ClassDB.class_exists(&"PlayTableChess"):
		var motor: RefCounted = ClassDB.instantiate(&"PlayTableChess")
		if motor.has_method(&"ponder_reply"):
			motor.call(&"ponder_reply", ChessRules.fen(estado), _anteriores(estado))
			return motor
	return null


static func request_move(tree: SceneTree, estado: Dictionary, level: int, pause: float, done: Callable, prepared: RefCounted = null) -> void:
	if ClassDB.class_exists(&"PlayTableChess"):
		var motor: RefCounted = prepared if prepared != null else ClassDB.instantiate(&"PlayTableChess")
		if motor.has_method(&"start_search") and motor.call(&"start_search", ChessRules.fen(estado), _anteriores(estado), level):
			await tree.create_timer(pause).timeout
			var uci: String = motor.call(&"poll_move")
			while uci.is_empty():
				await tree.process_frame
				uci = motor.call(&"poll_move")
			if not done.is_valid():
				return
			var m := _validar(estado, uci)
			if m >= 0:
				done.call(m)
				return
			push_warning("ChessAI: lance nativo inválido, usando busca local.")
	var saida: Array = []
	var tarefa := WorkerThreadPool.add_task(pensar_em_tarefa.bind(estado.duplicate(true), level, saida))
	await tree.create_timer(pause).timeout
	while not WorkerThreadPool.is_task_completed(tarefa):
		await tree.process_frame
	WorkerThreadPool.wait_for_task_completion(tarefa)
	if done.is_valid() and not saida.is_empty():
		done.call(int(saida[0]))


static func choose_encoded(b: PackedInt32Array, side: int, castle: int, ep: int, level: int) -> int:
	var lances := ChessRules.legal_moves_encoded(b, side, castle, ep)
	if lances.is_empty():
		return -1
	if lances.size() == 1:
		return lances[0] & M_MASK
	var perfil := profile_for(level)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var estado := {"nos": 0, "fim": 0, "estourou": false, "quiesce": bool(perfil["quiesce"])}
	var limite := int(perfil["time_ms"])
	var ruido := int(perfil["noise"])
	var melhor := lances[0] & M_MASK
	var melhor_nota := -INFINITO
	for d in range(2, int(perfil["depth"]) + 1):
		estado["quiesce"] = d > 2 and bool(perfil["quiesce"])
		if d == 3 and limite > 0:
			estado["fim"] = Time.get_ticks_msec() + limite
		var res := _raiz(b, side, castle, ep, lances, d, estado, ruido, rng, melhor)
		if bool(estado["estourou"]):
			break
		melhor = int(res["move"])
		melhor_nota = int(res["score"])
		if melhor_nota >= MATE - 100:
			break
	return melhor


# --------------------------------------------------------------- busca

## Uma rodada da raiz. O melhor da rodada anterior vai primeiro: e o que faz
## a poda cortar cedo na profundidade seguinte.
##
## Com ruido (degraus baixos) a janela fica cheia em todo lance da raiz, para
## as notas serem comparaveis entre si e o empate sortear de verdade -- e o
## defeito que o Reversi documenta em `_raiz`. Sem ruido a janela estreita e
## vale o primeiro melhor, sem sorteio.
static func _raiz(b: PackedInt32Array, side: int, castle: int, ep: int, lances: PackedInt32Array,
		depth: int, estado: Dictionary, ruido: int, rng: RandomNumberGenerator, primeiro: int) -> Dictionary:
	var ordenados := _ordenar(b, lances)
	var lista := PackedInt32Array()
	if primeiro >= 0:
		lista.append(primeiro)
	for i in range(ordenados.size() - 1, -1, -1):
		var m := ordenados[i] & M_MASK
		if m != primeiro:
			lista.append(m)
	var melhores: Array[int] = []
	var melhor_nota := -INFINITO
	var alpha := -INFINITO
	for m in lista:
		var nb := b.duplicate()
		ChessRules.apply_on_board(nb, m, side)
		var beta_filho := INFINITO if ruido > 0 else -alpha
		var nota := -_buscar(nb, -side, ChessRules.castle_after(castle, m, b, side),
			ChessRules.ep_after(m), depth - 1, -INFINITO, beta_filho, 1, estado)
		if bool(estado["estourou"]):
			break
		if ruido > 0 and absi(nota) < MATE - 100:
			nota += rng.randi_range(-ruido, ruido)
		if nota > melhor_nota:
			melhor_nota = nota
			melhores = [m]
		elif nota == melhor_nota and ruido > 0:
			melhores.append(m)
		if nota > alpha:
			alpha = nota
	if melhores.is_empty():
		return {"move": lista[0], "score": -INFINITO}
	return {"move": melhores[rng.randi() % melhores.size()], "score": melhor_nota}


static func _buscar(b: PackedInt32Array, side: int, castle: int, ep: int, depth: int,
		alpha: int, beta: int, ply: int, estado: Dictionary) -> int:
	if _estourou(estado):
		return 0
	var ksq := ChessRules.king_square(b, side)
	var em_xeque := ksq >= 0 and ChessRules.is_attacked(b, ksq, -side)
	if depth <= 0:
		if bool(estado["quiesce"]):
			return _quiesce(b, side, castle, ep, alpha, beta, ply, estado, 3)
		# Mate na folha: e o que faz a busca de 1 ply enxergar o mate em um.
		if em_xeque and ChessRules.legal_moves_encoded(b, side, castle, ep).is_empty():
			return -MATE + ply
		return evaluate(b, side)
	var lances := ChessRules.legal_moves_encoded(b, side, castle, ep)
	if lances.is_empty():
		return (-MATE + ply) if em_xeque else 0
	var ordenados := _ordenar(b, lances)
	var melhor := -INFINITO
	for i in range(ordenados.size() - 1, -1, -1):
		var m := ordenados[i] & M_MASK
		var nb := b.duplicate()
		ChessRules.apply_on_board(nb, m, side)
		var nota := -_buscar(nb, -side, ChessRules.castle_after(castle, m, b, side),
			ChessRules.ep_after(m), depth - 1, -beta, -alpha, ply + 1, estado)
		if bool(estado["estourou"]):
			return 0
		if nota > melhor:
			melhor = nota
		if nota > alpha:
			alpha = nota
		if alpha >= beta:
			break
	return melhor


## Busca de capturas na folha: so para de olhar quando a posicao esta quieta.
## Sem isto a busca de profundidade fixa troca a dama por um peao "protegido"
## que ela nao viu ser recapturado -- o efeito de horizonte.
##
## Fora de xeque gera so as capturas e promocoes pseudo-legais e prova cada
## uma; em xeque nao ha ficar parado, e entram todos os lances legais.
static func _quiesce(b: PackedInt32Array, side: int, castle: int, ep: int,
		alpha: int, beta: int, ply: int, estado: Dictionary, resto: int) -> int:
	if _estourou(estado):
		return 0
	var ksq := ChessRules.king_square(b, side)
	var em_xeque := ksq >= 0 and ChessRules.is_attacked(b, ksq, -side)
	if em_xeque:
		var saidas := ChessRules.legal_moves_encoded(b, side, castle, ep)
		if saidas.is_empty():
			return -MATE + ply
		if resto <= 0:
			return evaluate(b, side)
		var pior := -INFINITO
		var ordenadas := _ordenar(b, saidas)
		for i in range(ordenadas.size() - 1, -1, -1):
			var m := ordenadas[i] & M_MASK
			var nb := b.duplicate()
			ChessRules.apply_on_board(nb, m, side)
			var nota := -_quiesce(nb, -side, ChessRules.castle_after(castle, m, b, side),
				ChessRules.ep_after(m), -beta, -alpha, ply + 1, estado, resto - 1)
			if nota > pior:
				pior = nota
			if nota > alpha:
				alpha = nota
			if alpha >= beta:
				break
		return pior

	var parado := evaluate(b, side)
	if resto <= 0 or parado >= beta:
		return parado
	if parado > alpha:
		alpha = parado
	var capturas := PackedInt32Array()
	for m in ChessRules.pseudo_moves(b, side, castle, ep):
		var to := (m >> M_TO_SHIFT) & 0x3F
		if b[to] != 0 or (m & M_EP) != 0 or ((m >> M_PROMO_SHIFT) & 7) != 0:
			capturas.append(m)
	if capturas.is_empty():
		return parado
	var melhor := parado
	var ordenados := _ordenar(b, capturas)
	for i in range(ordenados.size() - 1, -1, -1):
		var m := ordenados[i] & M_MASK
		var nb := b.duplicate()
		ChessRules.apply_on_board(nb, m, side)
		var k := ((m >> M_TO_SHIFT) & 0x3F) if (m & M_FROM) == ksq else ksq
		if k >= 0 and ChessRules.is_attacked(nb, k, -side):
			continue
		var nota := -_quiesce(nb, -side, ChessRules.castle_after(castle, m, b, side),
			ChessRules.ep_after(m), -beta, -alpha, ply + 1, estado, resto - 1)
		if nota > melhor:
			melhor = nota
		if nota > alpha:
			alpha = nota
		if alpha >= beta:
			break
	return melhor


## Conta o no e confere o relogio a cada 256: `Time.get_ticks_msec()` por no
## custaria mais que a propria avaliacao.
static func _estourou(estado: Dictionary) -> bool:
	if bool(estado["estourou"]):
		return true
	var nos: int = int(estado["nos"]) + 1
	estado["nos"] = nos
	if (nos & 255) == 0:
		var fim := int(estado["fim"])
		if fim > 0 and Time.get_ticks_msec() > fim:
			estado["estourou"] = true
			return true
	return false


## Capturas primeiro, a vitima mais valiosa pelo atacante mais barato
## (MVV-LVA), promocoes acima de tudo. A nota sobe para os bits altos do
## proprio int e um `sort()` de PackedInt32Array resolve a ordem -- a lista
## sai crescente, quem consome anda de tras para a frente.
static func _ordenar(b: PackedInt32Array, lances: PackedInt32Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(lances.size())
	for i in lances.size():
		var m := lances[i] & M_MASK
		var to := (m >> M_TO_SHIFT) & 0x3F
		var vitima := 1 if (m & M_EP) != 0 else absi(b[to])
		var score := 0
		if vitima != 0:
			score = 100 + vitima * 10 - absi(b[m & M_FROM])
		var promo := (m >> M_PROMO_SHIFT) & 7
		if promo != 0:
			score += 200 + promo * 10
		out[i] = (score << M_SCORE_SHIFT) | m
	out.sort()
	return out


# --------------------------------------------------------------- avaliacao

## Nota da posicao do ponto de vista de `side`, em centesimos de peao.
static func evaluate(b: PackedInt32Array, side: int) -> int:
	var score := 0
	var wk := -1
	var bk := -1
	var pesado := 0
	for i in 64:
		var p := b[i]
		if p == 0:
			continue
		if p > 0:
			if p == ChessRules.KING:
				wk = i
				continue
			var tab: PackedInt32Array = PST[p]
			score += VALOR[p] + tab[i]
			if p != ChessRules.PAWN:
				pesado += VALOR[p]
		else:
			var t := -p
			if t == ChessRules.KING:
				bk = i
				continue
			var tab: PackedInt32Array = PST[t]
			score -= VALOR[t] + tab[i ^ 56]
			if t != ChessRules.PAWN:
				pesado += VALOR[t]
	var rei: PackedInt32Array = PST_KING_END if pesado <= LIMIAR_FINAL else PST_KING_MID
	if wk >= 0:
		score += rei[wk]
	if bk >= 0:
		score -= rei[bk ^ 56]
	return score * side
