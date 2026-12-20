extends GutTest

func _move(s: Dictionary, uci: String) -> int:
	return ChessRules.find_move(s, ChessRules.sq(uci.left(2)), ChessRules.sq(uci.substr(2, 2)),
		ChessRules.promo_code(uci.substr(4)))


func _play(line: String, start: Dictionary = {}) -> Dictionary:
	var s := ChessRules.new_game() if start.is_empty() else start
	for uci in line.split(" "):
		var m := _move(s, uci)
		assert_gte(m, 0, uci)
		if m < 0:
			break
		s = ChessRules.apply_move(s, m)
	return s


func _setup(pieces: Dictionary, side: int = 1) -> Dictionary:
	var s := ChessRules.empty_state(side)
	for sq in pieces:
		s.b[ChessRules.sq(sq)] = pieces[sq]
	return s


func _perft(s: Dictionary, depth: int) -> int:
	var legal := ChessRules.all_legal_moves(s)
	if depth == 1:
		return legal.size()
	var count := 0
	for move in legal:
		count += _perft(ChessRules.apply_move(s, move), depth - 1)
	return count


func test_perft_e_fen_do_inicio() -> void:
	var s := ChessRules.new_game()
	assert_eq(ChessRules.fen(s), "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1")
	assert_eq(_perft(s, 1), 20)
	assert_eq(_perft(s, 2), 400)
	assert_eq(_perft(s, 3), 8902)


func test_roque_dos_dois_lados_e_ataque_no_caminho() -> void:
	var s := _setup({"e1":6,"a1":4,"h1":4,"e8":-6,"f8":-4})
	s.castle = 3
	assert_eq(_move(s, "e1g1"), -1)
	var after := _play("e1c1", s)
	assert_eq(after.b[ChessRules.sq("c1")], 6)
	assert_eq(after.b[ChessRules.sq("d1")], 4)
	assert_eq(after.castle, 0)
	s.b[ChessRules.sq("f8")] = 0
	assert_gt(_move(s, "e1g1"), 0)
	var back := _play("h1h2 e8e7 h2h1 e7e8", s)
	assert_eq(_move(back, "e1g1"), -1)


func test_en_passant_expira_e_nao_pode_expor_o_rei() -> void:
	var s := _play("e2e4 a7a6 e4e5 d7d5")
	assert_true(ChessRules.position_key(s).ends_with(" d6"))
	var after := _play("e5d6", s)
	assert_eq(after.b[ChessRules.sq("d5")], 0)
	assert_eq(after.b[ChessRules.sq("d6")], ChessRules.PAWN)
	assert_eq(after.white_score, 1)
	assert_eq(_move(_play("h2h3 a6a5", s), "e5d6"), -1)
	var pin := _setup({"e1":6,"e5":1,"e8":-4,"a8":-6,"d5":-1})
	pin.ep = ChessRules.sq("d6")
	assert_eq(_move(pin, "e5d6"), -1)
	assert_true(ChessRules.position_key(pin).ends_with(" -"))


func test_repeticao_com_avanco_duplo_sem_captura_possivel() -> void:
	var s := _play("e2e4 g8f6 g1f3 f6g8 f3g1 g8f6 g1f3 f6g8 f3g1")
	assert_eq(ChessRules.game_state(s), ChessRules.Result.DRAW_REPETITION)
	assert_eq(ChessAI.choose_move(s, 10), -1)


func test_promocao_tem_quatro_opcoes_e_notacao() -> void:
	var s := _setup({"h1":6,"a7":1,"h8":-6})
	assert_eq(ChessRules.legal_moves(s, ChessRules.sq("a7")).size(), 4)
	for p in ["q", "r", "b", "n"]:
		var m := _move(s, "a7a8" + p)
		var after := ChessRules.apply_move(s, m)
		assert_eq(after.b[0], ChessRules.promo_code(p))
		var san := ChessRules.san(s, ChessRules.decode(m, s.b), after)
		assert_eq(san, "a8=" + p.to_upper() + ("+" if p in ["q", "r"] else ""))


func test_placar_conta_a_peca_promovida_so_quando_capturada() -> void:
	var s := _setup({"h1":6,"a7":1,"h8":-6,"b8":-4})
	var after := _play("a7a8q", s)
	assert_eq(after.white_score, 0)
	assert_eq(after.black_score, 0)
	assert_eq(_play("b8a8", after).black_score, 9)


func test_terminais_e_precedencia_do_mate() -> void:
	var s := _setup({"a8":-6,"c6":6,"c7":5}, -1)
	assert_eq(ChessRules.game_state(s), ChessRules.Result.STALEMATE)
	s = _setup({"a8":-6,"c6":6,"b7":5}, -1)
	s.half = 100
	assert_eq(ChessRules.game_state(s), ChessRules.Result.CHECKMATE)
	s = _setup({"a8":-6,"c6":6,"a1":3})
	assert_eq(ChessRules.game_state(s), ChessRules.Result.DRAW_MATERIAL)
	s = ChessRules.new_game()
	s.half = 99
	assert_eq(ChessRules.game_state(_play("g1f3", s)), ChessRules.Result.DRAW_50)
	assert_eq(ChessRules.game_state(_play("e2e4", s)), ChessRules.Result.PLAYING)


func test_motor_nativo_e_reserva_jogam_mate_do_louco() -> void:
	assert_true(ClassDB.class_exists(&"PlayTableChess"))
	if ClassDB.class_exists(&"PlayTableChess"):
		var motor: RefCounted = ClassDB.instantiate(&"PlayTableChess")
		assert_true(motor.has_method(&"start_search"))
		assert_true(motor.has_method(&"poll_move"))
	var s := _play("f2f3 e7e5 g2g4")
	for level in 11:
		assert_eq(ChessAI.choose_move(s, level), _move(s, "d8h4"), "IA %d" % level)
	assert_eq(ChessAI.choose_encoded(s.b, s.turn, s.castle, s.ep, 0), _move(s, "d8h4"))


func test_defesa_legal_e_roque_na_ponte_nativa() -> void:
	var s := _play("e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6")
	var choice := ChessAI.choose_move(s, 10)
	assert_eq(choice, _move(s, "e1g1"))
	assert_true((choice & ChessRules.M_CASTLE) != 0)
