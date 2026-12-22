extends GutTest

## O contrato das salas, com sockets de verdade em loopback.
##
## As mesmas situações passam pela sala do aparelho (`LanHub`) e, quando
## `PLAYTABLE_API` aponta para um servidor (`tests/run_rooms_network.py`), pelo
## servidor da internet. É o que garante que o jogo não perceba a diferença.

const Wire := preload("res://core/net/RoomWire.gd")
const RoomLink := preload("res://core/net/RoomLink.gd")
const LanHub := preload("res://core/net/LanHub.gd")

var _table: RoomTable


class Phone:
	var link := RoomLink.new()
	var room: Dictionary = {}
	var heard: Array = []      # [de, carga]
	var left: Array = []       # [lugar, anfitrião]
	var away: Dictionary = {}  # lugar -> caiu
	var drops := 0
	var end := ""

	func _init() -> void:
		link.room_updated.connect(func(info: Dictionary) -> void: room = info)
		link.message.connect(func(from: int, payload: Dictionary) -> void: heard.append([from, payload.get("x")]))
		link.seat_left.connect(func(seat: int, host: int) -> void:
			left.append([seat, host])
			heard.append([0, "left %d" % seat]))
		link.seat_presence.connect(func(seat: int, on: bool) -> void: away[seat] = not on)
		link.link_changed.connect(func(online: bool) -> void: drops += 0 if online else 1)
		link.ended.connect(func(reason: String) -> void: end = reason)

	## Corta a conexão sem despedida, como um celular que perde o sinal.
	func cut() -> void:
		link._ws.close(-1)


class RoomTable:
	var hub: LanHub = null
	var url := ""
	var phones: Array[Phone] = []
	## Sockets de quem se despediu, lidos até a sala fechar.
	var parting: Array = []

	func poll(delta: float) -> void:
		if hub != null:
			hub.poll(delta)
		for ws in parting:
			ws.poll()
		for phone in phones:
			phone.link.poll(delta)


func before_each() -> void:
	_table = RoomTable.new()


func after_each() -> void:
	for phone in _table.phones:
		phone.link.leave()
	if _table.hub != null:
		_table.hub.close()


func _process(delta: float) -> void:
	if _table != null:
		_table.poll(delta)


func _doors() -> Array:
	return ["lan", "server"] if OS.get_environment("PLAYTABLE_API") != "" else ["lan"]


func _seat(door: String, cap: int, count: int) -> Array[Phone]:
	after_each()
	_table = RoomTable.new()
	if door == "lan":
		_table.hub = LanHub.new()
		assert_true(_table.hub.open(48600, "ludo", cap, 2))
		_table.url = "ws://127.0.0.1:%d" % _table.hub.port
	else:
		_table.url = NetworkManager.api_base().replace("http", "ws") + "/rooms/play"
	for i in count:
		var phone := Phone.new()
		_table.phones.append(phone)
		if i == 0:
			phone.link.open(_table.url, {"op": "create", "game": "ludo", "name": "P1", "seats": cap})
		else:
			phone.link.open(_table.url, {"op": "join", "code": _table.phones[0].room["code"], "name": "P%d" % (i + 1)})
		assert_true(await wait_until(func() -> bool: return not phone.room.is_empty(), 5.0), "%s: entrou" % door)
	if count == cap:
		await _all(func(p: Phone) -> bool: return p.link.playing(), "%s: comecou" % door)
	return _table.phones


func _all(ready: Callable, what: String) -> void:
	var done := func() -> bool: return _table.phones.all(ready)
	assert_true(await wait_until(done, 8.0), what)


func test_oito_aparelhos_ouvem_a_mesma_ordem() -> void:
	for door in _doors():
		var p := await _seat(door, 8, 8)
		assert_eq(p.map(func(x: Phone) -> int: return x.room["seat"]), [1, 2, 3, 4, 5, 6, 7, 8])
		assert_true(p.all(func(x: Phone) -> bool: return x.room["seed"] == p[0].room["seed"] and x.room["seed"] != 0))
		for phone in p:
			for i in 5:
				phone.link.send({"x": i}, Wire.EVERYONE)
		await _all(func(x: Phone) -> bool: return x.heard.size() == 40, "%s: 40 jogadas" % door)
		assert_true(p.all(func(x: Phone) -> bool: return x.heard == p[0].heard), "%s: mesma ordem" % door)


func test_a_mensagem_reservada_chega_so_ao_destino() -> void:
	for door in _doors():
		var p := await _seat(door, 3, 3)
		p[0].link.send({"x": "segredo"}, 2)
		p[0].link.send({"x": "todos"})
		await wait_until(func() -> bool: return p[2].heard.size() == 1 and p[1].heard.size() == 2, 5.0)
		assert_eq(p[1].heard, [[1, "segredo"], [1, "todos"]], door)
		assert_eq(p[2].heard, [[1, "todos"]], door)
		assert_eq(p[0].heard, [], door)


func test_a_queda_nao_perde_nem_repete_jogada_dos_dois_lados() -> void:
	for door in _doors():
		var p := await _seat(door, 2, 2)
		p[0].link.send({"x": "a"})
		await wait_until(func() -> bool: return p[1].heard.size() == 1, 5.0)
		p[1].cut()
		p[0].link.send({"x": "b"})
		await wait_until(func() -> bool: return p[1].drops == 1, 5.0)
		p[1].link.send({"x": "jogada feita sem sinal"})
		p[0].link.send({"x": "c"})
		await wait_until(func() -> bool: return p[1].heard.size() >= 3 and p[0].heard.size() >= 1, 8.0)
		assert_eq(p[1].heard, [[1, "a"], [1, "b"], [1, "c"]], door)
		assert_eq(p[0].heard, [[2, "jogada feita sem sinal"]], door)
		assert_eq(p[1].end, "", door)
		assert_eq(p[0].away.get(2), false, "%s: o outro soube da volta" % door)


func test_a_saida_entra_na_ordem_das_jogadas_e_troca_o_anfitriao() -> void:
	for door in _doors():
		var p := await _seat(door, 3, 3)
		p[2].cut()
		await wait_until(func() -> bool: return p[2].drops == 1, 5.0)
		p[0].link.send({"x": "ultima"})
		await wait_until(func() -> bool: return p[1].heard.size() == 1, 5.0)
		_table.parting.append(p[0].link.leave())
		await wait_until(func() -> bool: return p[1].left.size() == 1, 5.0)
		p[1].link.send({"x": "sigo"})
		await wait_until(func() -> bool: return p[2].heard.size() >= 3, 8.0)
		assert_eq(p[2].heard, [[1, "ultima"], [0, "left 1"], [2, "sigo"]], door)
		assert_eq(p[2].left, [[1, 2]], "%s: o lugar 2 assume" % door)


func test_o_anfitriao_comeca_com_a_mesa_incompleta() -> void:
	for door in _doors():
		var p := await _seat(door, 4, 2)
		p[1].link.start()
		await wait_process_frames(10)
		assert_false(p[0].link.playing(), "%s: o convidado nao comeca" % door)
		p[0].link.start()
		await _all(func(x: Phone) -> bool: return x.link.playing(), "%s: comecou com dois" % door)
		assert_eq((p[1].room["players"] as Array).size(), 2, door)


func test_sair_antes_do_comeco_reacomoda_os_lugares() -> void:
	for door in _doors():
		var p := await _seat(door, 4, 3)
		_table.parting.append(p[0].link.leave())
		assert_true(await wait_until(func() -> bool: return p[1].room["seat"] == 1 and p[2].room["seat"] == 2, 5.0), door)
		assert_eq(p[1].room["host"], 1, "%s: quem ficou em primeiro abre" % door)


func test_recusas_dizem_o_motivo() -> void:
	for door in _doors():
		var p := await _seat(door, 2, 2)
		var tarde := Phone.new()
		_table.phones.append(tarde)
		tarde.link.open(_table.url, {"op": "join", "code": p[0].room["code"], "name": "Tarde"})
		await wait_until(func() -> bool: return tarde.end != "", 5.0)
		assert_eq(tarde.end, "room_started", door)
		var velho := Phone.new()
		_table.phones.append(velho)
		velho.link._url = _table.url
		velho.link._hello = {"op": "join", "v": 1, "code": p[0].room["code"], "name": "Velho"}
		velho.link._connect()
		await wait_until(func() -> bool: return velho.end != "", 5.0)
		assert_eq(velho.end, "version", door)


## No macOS a recusa pode chegar antes de a engine ajustar o socket, e ela
## reclama no log. Não é defeito: só esse aviso é aceito, e só onde o servidor
## falta de propósito.
func _expect_refused_socket() -> void:
	for err in get_errors():
		if err.contains_text("Unable to set TCP no delay option"):
			err.handled = true


func test_sem_ninguem_do_outro_lado_a_ligacao_desiste() -> void:
	var phone := Phone.new()
	_table.phones.append(phone)
	phone.link.open("ws://127.0.0.1:45998", {"op": "join", "name": "x"})
	assert_true(await wait_until(func() -> bool: return phone.end != "", 10.0))
	assert_eq(phone.end, "unavailable")
	_expect_refused_socket()


func test_a_sala_que_fecha_avisa_todo_mundo() -> void:
	var p := await _seat("lan", 3, 3)
	_table.parting.append_array(_table.hub.close())
	_table.hub = null
	await wait_until(func() -> bool: return p.all(func(x: Phone) -> bool: return x.end != ""), 5.0)
	assert_eq(p.map(func(x: Phone) -> String: return x.end), ["host_left", "host_left", "host_left"])


func test_lixo_na_porta_nao_derruba_a_sala() -> void:
	var p := await _seat("lan", 2, 2)
	var tcp := StreamPeerTCP.new()
	tcp.connect_to_host("127.0.0.1", _table.hub.port)
	await wait_process_frames(5)
	tcp.poll()
	tcp.put_data("GET / HTTP/1.1\r\n\r\n".to_utf8_buffer())
	var torto := WebSocketPeer.new()
	torto.connect_to_url(_table.url)
	for i in 30:
		torto.poll()
		if torto.get_ready_state() == WebSocketPeer.STATE_OPEN and i < 20:
			torto.send(PackedByteArray([0, 1, 0, 0, 0, 9, 9]))
			torto.send_text("{{{")
		await wait_process_frames(1)
	assert_engine_error("len < 4", "a engine recusa o pedido HTTP torto")
	p[0].link.send({"x": "viva"})
	assert_true(await wait_until(func() -> bool: return p[1].heard == [[1, "viva"]], 5.0))


func test_carga_que_nao_e_dicionario_vira_vazio() -> void:
	assert_eq(Wire.unpack(var_to_bytes([1, 2])), {})
	assert_eq(Wire.unpack(PackedByteArray()), {})
	assert_eq(Wire.unpack(Wire.pack({"a": 1, "b": [2, "c"]})), {"a": 1, "b": [2, "c"]})
	assert_eq(Wire.clean_name("  Ri\nco\u202e  "), "Rico")
	assert_eq(Wire.clean_name("a".repeat(60)).length(), 24)
