extends RefCounted

## A sala na rede local, dentro do aparelho de quem a abriu.
##
## Fala o mesmo contrato do servidor da internet, com uma sala só e sem código.
## Quem abriu também entra por ela, como os outros: assim existe um caminho
## único para a jogada, e a reconexão vale para todos.

const Wire := preload("res://core/net/RoomWire.gd")

const HELLO_WAIT := 10.0
const LOBBY_GRACE := 20.0
const MATCH_GRACE := 90.0
const LOG_ENTRIES := 2048
const LOG_BYTES := 262144
const PORT_TRIES := 8

class Member:
	var token := ""
	var name := ""
	var link: Link = null
	var lost := 0.0
	var gone := false
	var got := 0

class Link:
	var ws := WebSocketPeer.new()
	var member: Member = null
	var age := 0.0
	var tuned := false

var port := 0
var game := ""
var cap := 2
var minimum := 2
var started := false

var _tcp := TCPServer.new()
var _links: Array[Link] = []
var _members: Array[Member] = []
var _seed := 0
var _seq := 0
var _log: Array = []   # [seq, máscara, quadro]
var _log_bytes := 0


## Abre a porta. Se `first_port` estiver ocupada, tenta as seguintes: quem
## procura salas recebe a porta certa no anúncio.
func open(first_port: int, p_game: String, p_cap: int, p_min: int) -> bool:
	game = p_game
	cap = clampi(p_cap, 2, Wire.MAX_SEATS)
	minimum = clampi(p_min, 2, cap)
	for candidate in range(first_port, first_port + PORT_TRIES):
		if _tcp.listen(candidate) == OK:
			port = candidate
			return true
	return false


## O iOS recolhe o socket de escuta com o aplicativo no fundo.
func relisten() -> void:
	_tcp.stop()
	_tcp.listen(port)


func players() -> int:
	return _members.size()


func joinable() -> bool:
	return not started and _members.size() < cap


func poll(delta: float) -> void:
	while _tcp.is_connection_available():
		var link := Link.new()
		link.ws.inbound_buffer_size = 128 * 1024
		link.ws.outbound_buffer_size = 512 * 1024
		link.ws.max_queued_packets = 4096
		link.ws.heartbeat_interval = 10.0
		if link.ws.accept_stream(_tcp.take_connection()) == OK:
			_links.append(link)
	var current: Array[Link] = _links.duplicate()
	for link in current:
		link.ws.poll()
		var state := link.ws.get_ready_state()
		if state == WebSocketPeer.STATE_OPEN:
			if not link.tuned:
				link.tuned = true
				link.ws.set_no_delay(true)
			_read(link)
		if state == WebSocketPeer.STATE_CLOSED:
			_links.erase(link)
			_lost(link)
		elif link.member == null:
			link.age += delta
			if link.age > HELLO_WAIT:
				link.ws.close()
				_links.erase(link)
	var grace := MATCH_GRACE if started else LOBBY_GRACE
	var seated: Array[Member] = _members.duplicate()
	for member in seated:
		if member.link == null and not member.gone:
			member.lost += delta
			if member.lost >= grace:
				_remove(member)


## Quem abriu fechou a sala: avisa todo mundo e devolve os sockets para a
## despedida terminar de sair. O motivo vai no fechamento (`RoomWire.FINAL`).
func close() -> Array[WebSocketPeer]:
	_tcp.stop()
	var parting: Array[WebSocketPeer] = []
	for link in _links:
		link.ws.close(Wire.FINAL, "host_left")
		if link.member != null:
			link.member.link = null
			link.member = null
		parting.append(link.ws)
	_links.clear()
	_members.clear()
	return parting


func _read(link: Link) -> void:
	while link.ws.get_available_packet_count() > 0:
		var packet := link.ws.get_packet()
		if link.ws.was_string_packet():
			_control(link, Wire.parse(packet.get_string_from_utf8()))
		elif not _forward(link, packet):
			_refuse(link, "bad_request")
			return


func _control(link: Link, info: Dictionary) -> void:
	var op := str(info.get("op", ""))
	if link.member == null:
		if int(info.get("v", 0)) != Wire.PROTOCOL:
			_refuse(link, "version")
		elif op == "resume":
			_resume(link, str(info.get("token", "")), int(info.get("seen", 0)))
		elif op in ["create", "join"]:
			_join(link, str(info.get("name", "")))
		else:
			_refuse(link, "bad_request")
		return
	match op:
		"start":
			if _members.find(link.member) == _host() and _members.size() >= minimum and not started:
				_begin()
		"leave":
			_remove(link.member)
			link.ws.close()


func _join(link: Link, raw_name: String) -> void:
	if started:
		_refuse(link, "room_started")
		return
	if _members.size() >= cap:
		_refuse(link, "room_full")
		return
	var member := Member.new()
	member.name = Wire.clean_name(raw_name)
	member.token = Crypto.new().generate_random_bytes(16).hex_encode()
	member.link = link
	link.member = member
	_members.append(member)
	_announce()
	if _members.size() == cap:
		_begin()


func _resume(link: Link, token: String, seen: int) -> void:
	for member in _members:
		if member.gone or member.token != token:
			continue
		var oldest: int = _log[0][0] if not _log.is_empty() else _seq + 1
		if seen > _seq or seen + 1 < oldest:
			_refuse(link, "desync")
			return
		if member.link != null:
			# A ligação velha não pode mais falar nem derrubar a nova.
			member.link.member = null
			member.link.ws.close()
			_links.erase(member.link)
		member.link = link
		member.lost = 0.0
		link.member = member
		var seat := _members.find(member)
		_text(link, _view(seat))
		for entry in _log:
			if entry[0] > seen and entry[1] & (1 << seat):
				link.ws.send(entry[2])
		_presence(seat, true)
		return
	_refuse(link, "room_not_found")


func _begin() -> void:
	started = true
	_seed = maxi(1, randi())
	_announce()


func _forward(link: Link, packet: PackedByteArray) -> bool:
	var member := link.member
	if member == null or not started or packet.size() <= Wire.HEADER or packet.size() > Wire.MAX_FRAME:
		return false
	var to := packet[0]
	if to != Wire.EVERYONE and to > _members.size():
		return false
	var number := packet.decode_u32(1)
	if number <= member.got:
		return true
	if number != member.got + 1:
		return false
	member.got = number
	var seat := _members.find(member)
	var mask := _present()
	if to != Wire.EVERYONE:
		if to != Wire.OTHERS:
			mask &= 1 << (to - 1)
		mask &= ~(1 << seat)
	if mask != 0:
		_record(seat + 1, mask, packet)
	return true


func _record(from: int, mask: int, packet: PackedByteArray) -> void:
	_seq += 1
	packet[0] = from
	packet.encode_u32(1, _seq)
	for seat in _members.size():
		if mask & (1 << seat) and _members[seat].link != null:
			_members[seat].link.ws.send(packet)
	_log.append([_seq, mask, packet])
	_log_bytes += packet.size()
	while _log.size() > LOG_ENTRIES or _log_bytes > LOG_BYTES:
		_log_bytes -= (_log.pop_front()[2] as PackedByteArray).size()


func _remove(member: Member) -> void:
	var seat := _members.find(member)
	if seat < 0 or member.gone:
		return
	if member.link != null:
		member.link.member = null
		member.link = null
	if not started:
		_members.remove_at(seat)
		_announce()
		return
	member.gone = true
	var notice := JSON.stringify({"op": "left", "seat": seat + 1, "host": _host() + 1})
	if _present() != 0:
		_record(Wire.ROOM, _present(), Wire.frame(0, 0, notice.to_utf8_buffer()))


func _lost(link: Link) -> void:
	var member := link.member
	link.member = null
	if member == null or member.link != link:
		return
	member.link = null
	member.lost = 0.0
	_presence(_members.find(member), false)


func _host() -> int:
	for seat in _members.size():
		if not _members[seat].gone:
			return seat
	return -1


func _present() -> int:
	var mask := 0
	for seat in _members.size():
		if not _members[seat].gone:
			mask |= 1 << seat
	return mask


func _view(seat: int) -> Dictionary:
	var list: Array = []
	for member in _members:
		list.append({"name": member.name, "on": member.link != null, "gone": member.gone})
	var me := _members[seat]
	return {"op": "room", "code": "", "game": game, "cap": cap, "min": minimum, "public": true,
		"started": started, "seed": _seed, "seat": seat + 1, "token": me.token, "got": me.got,
		"host": _host() + 1, "wait": null, "players": list}


func _announce() -> void:
	for seat in _members.size():
		if _members[seat].link != null:
			_text(_members[seat].link, _view(seat))


func _presence(seat: int, on: bool) -> void:
	for other in _members.size():
		if other != seat and _members[other].link != null:
			_text(_members[other].link, {"op": "seat", "seat": seat + 1, "on": on})


func _text(link: Link, info: Dictionary) -> void:
	link.ws.send_text(JSON.stringify(info))


func _refuse(link: Link, code: String) -> void:
	link.ws.close(Wire.FINAL, code)
