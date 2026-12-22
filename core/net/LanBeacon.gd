extends RefCounted

## Achar salas na rede local sem digitar endereço.
##
## Quem procura pergunta por UDP e quem tem sala aberta responde. A pergunta
## vai de dois jeitos: em broadcast e, de tempos em tempos, a cada endereço da
## própria sub-rede. O segundo existe porque o iOS bloqueia broadcast sem uma
## autorização especial da Apple, e vários roteadores o descartam.

const Wire := preload("res://core/net/RoomWire.gd")

const PORT := 47475
const ASK := "PLAYTABLE?"
const TAG := "PLAYTABLE!"
const ASK_EVERY := 1.0
const SWEEP_EVERY := 4.0
const SWEEP_STEP := 32
## Quanto tempo uma sala fica na lista sem responder de novo. Maior que uma
## volta da varredura, para a sala achada só por ela não piscar na tela.
const TTL := 9.0

signal changed(rooms: Array)

var _udp: PacketPeerUDP = null
var _answer := Callable()
var _rooms: Dictionary = {}   # "ip:porta" -> anúncio
var _ask_in := 0.0
var _sweep_in := 0.0
var _targets: PackedStringArray = []


## Responde às perguntas. `answer` devolve o texto do anúncio, ou "" quando a
## sala não aceita mais ninguém.
func announce(answer: Callable) -> bool:
	close()
	_udp = PacketPeerUDP.new()
	if _udp.bind(PORT) != OK:
		_udp = null
		return false
	_answer = answer
	return true


func scan() -> void:
	close()
	_udp = PacketPeerUDP.new()
	_udp.set_broadcast_enabled(true)
	if _udp.bind(0) != OK:
		_udp = null


func close() -> void:
	if _udp != null:
		_udp.close()
		_udp = null
	_answer = Callable()
	_rooms.clear()
	_targets.clear()
	_ask_in = 0.0
	_sweep_in = 0.0


func poll(delta: float) -> void:
	if _udp == null:
		return
	if _answer.is_valid():
		_reply()
	else:
		_search(delta)


func rooms() -> Array:
	var list := _rooms.values()
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a["name"]) < str(b["name"]))
	return list


func _reply() -> void:
	while _udp.get_available_packet_count() > 0:
		if _udp.get_packet().get_string_from_utf8() != ASK:
			continue
		var text: String = _answer.call()
		if text != "":
			_udp.set_dest_address(_udp.get_packet_ip(), _udp.get_packet_port())
			_udp.put_packet(text.to_utf8_buffer())


func _search(delta: float) -> void:
	_ask_in -= delta
	if _ask_in <= 0.0:
		_ask_in = ASK_EVERY
		_ask("255.255.255.255")
	_sweep_in -= delta
	if _sweep_in <= 0.0:
		_sweep_in = SWEEP_EVERY
		_targets = neighbours(local_addresses())
	# Aos poucos: 254 pacotes no mesmo quadro estouram a fila do rádio.
	for i in mini(SWEEP_STEP, _targets.size()):
		_ask(_targets[_targets.size() - 1])
		_targets.remove_at(_targets.size() - 1)

	var dirty := false
	var now := Time.get_ticks_msec() / 1000.0
	while _udp.get_available_packet_count() > 0:
		var info := parse(_udp.get_packet().get_string_from_utf8())
		if info.is_empty():
			continue
		info["ip"] = "%s:%d" % [_udp.get_packet_ip(), info["port"]]
		var before: Dictionary = _rooms.get(info["ip"], {})
		dirty = dirty or before.is_empty() or before["players"] != info["players"] \
				or before["game_id"] != info["game_id"] or before["name"] != info["name"]
		info["seen"] = now
		_rooms[info["ip"]] = info
	for ip in _rooms.keys():
		if now - float(_rooms[ip]["seen"]) > TTL:
			_rooms.erase(ip)
			dirty = true
	if dirty:
		changed.emit(rooms())


func _ask(ip: String) -> void:
	_udp.set_dest_address(ip, PORT)
	_udp.put_packet(ASK.to_utf8_buffer())


## Os endereços IPv4 privados deste aparelho. Um celular que divide a internet
## tem mais de um.
static func local_addresses() -> PackedStringArray:
	var out := PackedStringArray()
	for address in IP.get_local_addresses():
		var parts := address.split(".")
		if parts.size() != 4:
			continue
		var second := int(parts[1])
		if parts[0] == "10" or (parts[0] == "192" and second == 168) \
				or (parts[0] == "172" and second >= 16 and second <= 31):
			out.append(address)
	return out


## Os outros 253 endereços de cada sub-rede /24.
static func neighbours(addresses: PackedStringArray) -> PackedStringArray:
	var out := PackedStringArray()
	for address in addresses:
		var prefix := address.substr(0, address.rfind(".") + 1)
		for host in range(1, 255):
			if prefix + str(host) != address:
				out.append(prefix + str(host))
	return out


## `PLAYTABLE!|<protocolo>|<jogo>|<nome>|<porta>|<pessoas>|<lugares>`
static func build(player: String, game_id: String, port: int, players: int, cap: int) -> String:
	return "|".join([TAG, str(Wire.PROTOCOL), game_id, player.replace("|", " "), str(port),
		str(players), str(cap)])


## O inverso de `build`. Vazio para texto estranho, outra versão ou jogo que
## este aplicativo não abre em rede.
static func parse(text: String) -> Dictionary:
	var parts := text.split("|")
	if parts.size() != 7 or parts[0] != TAG or int(parts[1]) != Wire.PROTOCOL:
		return {}
	var port := int(parts[4])
	if GameCatalog.net_game(parts[2]) == null or port < 1 or port > 65535:
		return {}
	return {"game_id": parts[2], "name": Wire.clean_name(parts[3]), "port": port,
		"players": int(parts[5]), "cap": int(parts[6])}
