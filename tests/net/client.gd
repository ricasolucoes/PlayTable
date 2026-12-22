extends SceneTree

## Um aparelho de uma partida em rede de verdade, para `run_rooms_network.py`.
##
## Entra na sala, espera a cena que o próprio `NetworkManager` abre e joga até
## o fim com o piloto do jogo (`tests/net/<jogo>.gd`). No fim de cada rodada
## escreve o resumo da mesa: o orquestrador compara o de todos os aparelhos.
##
## Um piloto estende `pilot.gd`: diz se é a vez deste aparelho, joga pelo mesmo
## caminho do toque e resume a mesa.

const LIMIT_MS := 240_000

var _net: Node
var _out: String
var _born := Time.get_ticks_msec()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Engine.max_fps = 60
	Engine.time_scale = 6.0
	TranslationServer.set_locale("pt_BR")
	_net = root.get_node("NetworkManager")
	_out = _env("OUT")
	var game_id := _env("GAME")
	var seat := int(_env("SEAT"))
	var people := int(_env("PEOPLE"))
	seed(int(_env("SEED")) + seat)
	_net.failed.connect(func(reason: String) -> void: _fail("failed %s" % reason))
	_net.peer_left.connect(func() -> void: _note({"event": "peer_left", "why": _net.end_reason_key}))
	_net.player_left.connect(func(who: int) -> void: _note({"event": "player_left", "seat": who}))
	_net.link_changed.connect(func(on: bool) -> void: _note({"event": "link", "on": on, "ms": Time.get_ticks_msec()}))

	if seat == 1:
		if _env("DOOR") == "lan":
			_net.host(game_id, int(_env("CAP")))
		else:
			_online(game_id)
		await _until(func() -> bool: return _net.in_lobby(), "sala aberta")
		_write("room", "127.0.0.1:%d" % _net._hub.port if _env("DOOR") == "lan" else _net.room_code)
		await _until(func() -> bool: return _net.players.size() == people or _net.is_active(), "todos na sala")
		if not _net.is_active():
			_net.start_match()
	else:
		await _until(func() -> bool: return FileAccess.file_exists(_out + "/room"), "código")
		var code := FileAccess.get_file_as_string(_out + "/room")
		if _env("DOOR") == "lan":
			_net.join(code)
		elif _env("QUICK") == "1":
			_online(game_id)
		elif _env("PUBLIC") == "1":
			# Como na tela: pede a lista e entra na sala que aparecer nela.
			var listed: Array = []
			_net.public_rooms_changed.connect(func(rooms: Array) -> void: listed.assign(rooms))
			while not listed.any(func(r: Dictionary) -> bool: return r["code"] == code):
				if _late():
					return _fail("a sala pública não apareceu na lista")
				_net.fetch_public_rooms(game_id)
				await create_timer(9.0).timeout
			_net.connect_online("", code)
		else:
			_net.connect_online("", code)

		await _until(func() -> bool: return _net.in_lobby() or _net.is_active(), "entrada na sala")
		_write("seated-%d" % seat, "")

	await _until(func() -> bool: return _net.is_active() and _net._table != null, "partida aberta")
	var table: Node = _net._table
	_net._link.ended.connect(func(reason: String) -> void: _note({"event": "ended", "why": reason, "ms": Time.get_ticks_msec()}))
	if table.game_id != game_id or _net.local_seat != seat:
		return _fail("cena %s, lugar %d" % [table.game_id, _net.local_seat])
	var pilot: RefCounted = load("res://tests/net/%s.gd" % game_id).new()
	pilot.table = table
	pilot.net = _net
	pilot.rng.seed = int(_env("SEED")) * 31 + seat

	var quits_at := int(_env("QUIT_AFTER"))   # sai de propósito depois de N jogadas
	var cuts_at := int(_env("CUT_AFTER"))     # perde a conexão depois de N jogadas
	var plays := 0
	for number in range(1, int(_env("ROUNDS")) + 1):
		await _until(func() -> bool: return _net.round_number == number and not table.game_over, "rodada %d" % number)
		while not table.game_over:
			if _late():
				return _fail("parou: %s" % JSON.stringify(pilot.describe()))
			if pilot.my_turn() and not table.net_busy():
				pilot.play()
				plays += 1
				if plays == quits_at:
					_note({"event": "quit"})
					for i in 5:
						await process_frame
					_net.leave()
					for i in 90:
						await process_frame
					return quit(0)
				if plays == cuts_at:
					_net._link._ws.close(-1)
			for i in 4:
				await process_frame
		# As últimas jogadas dos outros ainda podem estar na fila.
		await _until(func() -> bool: return _net._inbox.is_empty() or not _net.is_active(), "fila")
		_note({"event": "round", "round": number, "seed": _net.round_seed, "table": pilot.describe()})
		_write("done-%d-%d" % [number, seat], "")
		# Quem abre a próxima é qualquer um: o pedido vai ao anfitrião.
		if number < int(_env("ROUNDS")):
			await _until(func() -> bool: return _all_done(number), "todos no fim da rodada")
			# Outro aparelho pode ter pedido antes, e a rodada já abriu.
			if _net.round_number == number:
				table.restart_game()
	await _until(func() -> bool: return _all_done(int(_env("ROUNDS"))), "todos no fim")
	_note({"event": "end", "plays": plays})
	_net.leave()
	for i in 30:
		await process_frame
	quit(0)


## Na partida rápida ninguém usa código: o servidor junta quem procura.
func _online(game_id: String) -> void:
	if _env("QUICK") == "1":
		_net.quick_match(game_id, int(_env("CAP")))
	else:
		_net.connect_online(game_id, "", int(_env("CAP")), _env("PUBLIC") == "1")


func _all_done(number: int) -> bool:
	for name in _env("STAY").split(","):
		if not FileAccess.file_exists("%s/done-%d-%s" % [_out, number, name]):
			return false
	return true


func _until(ready: Callable, what: String) -> void:
	while not ready.call():
		if _late():
			_fail("tempo esgotado: %s" % what)
			await create_timer(10.0).timeout
		await process_frame


func _late() -> bool:
	return Time.get_ticks_msec() - _born > LIMIT_MS


func _env(key: String) -> String:
	return OS.get_environment("NETTEST_" + key)


func _note(data: Dictionary) -> void:
	print("NET ", JSON.stringify(data, "", true, true))


func _write(name: String, text: String) -> void:
	var file := FileAccess.open(_out + "/" + name + ".tmp", FileAccess.WRITE)
	file.store_string(text)
	file.close()
	DirAccess.rename_absolute(_out + "/" + name + ".tmp", _out + "/" + name)


func _fail(why: String) -> void:
	_note({"event": "fail", "why": why})
	quit(1)
