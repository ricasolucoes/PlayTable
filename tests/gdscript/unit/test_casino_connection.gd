extends GutTest

## A fila do cassino quando uma resposta se perde. Só a fronteira HTTP é falsa.

const CONNECTION := preload("res://core/services/CasinoConnection.gd")
var _net


func before_each() -> void:
	_net = CONNECTION.new()
	_net.add_child(_net._http)
	add_child_autofree(_net)
	_net.set_process(false)


func _answer(code: int) -> void:
	_net._completed(HTTPRequest.RESULT_SUCCESS if code else HTTPRequest.RESULT_TIMEOUT, code,
		PackedStringArray(), PackedByteArray())


func test_a_saida_da_mesa_que_se_perde_e_repetida() -> void:
	for code: int in [0, 403, 429, 503]:
		_net._departure = {}
		_net._request = {"action":"leave", "table":3, "game":"dragon_tiger", "revision":9}
		_answer(code)
		assert_eq(_net._departure, {"action":"leave", "table":3, "game":"dragon_tiger"}, str(code))
	_net._departure = {}
	_net._request = {"action":"leave", "table":3}
	_answer(409)
	assert_eq(_net._departure, {}, "recusa definitiva nao volta")


func test_a_saida_nova_nao_e_trocada_pela_que_falhou() -> void:
	_net._request = {"action":"leave", "table":3}
	_net._departure = {"action":"leave", "table":4}
	_answer(503)
	assert_eq(_net._departure.table, 4)


func test_jogada_recusada_busca_a_revisao_atual() -> void:
	_net._play = {"request_id":"a"}
	_net._request = {"action":"play", "play":_net._play}
	_answer(409)
	assert_true(_net._fetch_requested)
	assert_eq(_net._play, {})


func test_a_volta_do_fundo_nao_espera_o_recuo() -> void:
	_net._retry_ms = 30000
	_net._next = Time.get_ticks_msec() + 30000
	_net.notification(NOTIFICATION_APPLICATION_RESUMED)
	assert_eq([_net._retry_ms, _net._next], [900, 0])
