extends RefCounted

## A ligação deste aparelho com uma sala, na rede local ou na internet.
##
## Celular perde conexão o tempo todo: tela bloqueada, troca de Wi-Fi para 4G,
## o jogador que sai para mandar o código da sala. Por isso a queda não é o fim.
## A ligação volta sozinha com a credencial do lugar, diz até onde recebeu e
## reenvia o que a sala não confirmou. Quem usa esta classe só fica sabendo que
## caiu (`link_changed`) e, se a volta não for possível, que acabou (`ended`).

const Wire := preload("res://core/net/RoomWire.gd")

signal room_updated(room: Dictionary)
signal message(from: int, payload: Dictionary)
signal seat_presence(seat: int, on: bool)
signal seat_left(seat: int, host: int)
signal link_changed(online: bool)
signal ended(reason: String)

enum Phase { IDLE, CONNECTING, OPEN, WAITING, ENDED }

const CONNECT_TIMEOUT := 8.0
const RETRIES: Array[float] = [0.2, 0.5, 1.0, 2.0, 4.0]
## O lugar fica guardado por este tempo do outro lado; insistir além é à toa.
const GIVE_UP_PLAYING := 90.0
const GIVE_UP_LOBBY := 300.0
const HEARTBEAT := 10.0
const CLOSING_WAIT := 3.0
const KEEP_UNACKED := 100

var room: Dictionary = {}
var phase: int = Phase.IDLE

var _url := ""
var _ws: WebSocketPeer = null
var _hello: Dictionary = {}
var _greeted := false
var _joined := false
var _timer := 0.0
var _closing := 0.0
var _attempt := 0
var _down_for := 0.0
var _seen := 0
var _sent := 0
var _unacked: Array = []   # [n, quadro]


func open(url: String, hello: Dictionary) -> void:
	_url = url
	_hello = hello.merged({"v": Wire.PROTOCOL}, true)
	_connect()


## Uma volta de leitura. Chamada a cada quadro por quem é dono da ligação.
func poll(delta: float) -> void:
	match phase:
		Phase.IDLE, Phase.ENDED:
			return
		Phase.WAITING:
			_down_for += delta
			_timer -= delta
			if _down_for > (GIVE_UP_PLAYING if playing() else GIVE_UP_LOBBY):
				_end("unavailable")
			elif _timer <= 0.0:
				_connect()
			return
	_ws.poll()
	match _ws.get_ready_state():
		WebSocketPeer.STATE_CONNECTING:
			_waiting_for_room(delta)
		WebSocketPeer.STATE_OPEN:
			if not _greeted:
				_greeted = true
				_ws.set_no_delay(true)
				_ws.send_text(JSON.stringify(_hello))
			_read()
			if phase == Phase.CONNECTING:
				_waiting_for_room(delta)
		WebSocketPeer.STATE_CLOSING:
			_closing += delta
			if _closing > CLOSING_WAIT:
				_dropped()
		WebSocketPeer.STATE_CLOSED:
			if _ws.get_close_code() == Wire.FINAL:
				var reason := _ws.get_close_reason()
				# Na volta, "sala inexistente" quer dizer que o lugar se perdeu.
				_end("lost" if _joined and reason in ["room_not_found", "desync"] else reason)
			else:
				_dropped()


func playing() -> bool:
	return bool(room.get("started", false))


func online() -> bool:
	return phase == Phase.OPEN


func send(payload: Dictionary, to: int = Wire.OTHERS) -> void:
	if phase == Phase.ENDED or not playing():
		return
	var body := Wire.pack(payload)
	if body.size() + Wire.HEADER > Wire.MAX_FRAME:
		push_error("Mensagem de %d bytes não cabe na sala" % body.size())
		return
	_sent += 1
	var frame := Wire.frame(to, _sent, body)
	_unacked.append([_sent, frame])
	if _unacked.size() > KEEP_UNACKED:
		_unacked.pop_front()
	if phase == Phase.OPEN:
		_ws.send(frame)


func start() -> void:
	if phase == Phase.OPEN:
		_ws.send_text('{"op":"start"}')


## Saída de propósito: o lugar é devolvido na hora. Devolve o socket ainda
## aberto, para quem chamou continuar lendo até a sala responder com o
## fechamento. Fechar aqui faria a sala perder a última jogada e a despedida.
func leave() -> WebSocketPeer:
	var ws := _ws
	if phase == Phase.OPEN:
		ws.send_text('{"op":"leave"}')
	elif ws != null:
		ws.close()
	phase = Phase.ENDED
	_ws = null
	return ws


## O aplicativo voltou do fundo. O sistema pode ter cortado a conexão sem
## avisar, e esperar a batida custaria até vinte segundos.
func refresh() -> void:
	if phase == Phase.OPEN and _joined:
		_dropped()
	elif phase == Phase.WAITING:
		_timer = 0.0


func _connect() -> void:
	_ws = WebSocketPeer.new()
	_ws.heartbeat_interval = HEARTBEAT
	# O histórico inteiro de uma sala pode chegar de uma vez depois da queda.
	_ws.inbound_buffer_size = 512 * 1024
	_ws.outbound_buffer_size = 256 * 1024
	_ws.max_queued_packets = 4096
	_greeted = false
	_closing = 0.0
	_timer = CONNECT_TIMEOUT
	phase = Phase.CONNECTING
	if _joined:
		_hello = {"op": "resume", "v": Wire.PROTOCOL, "code": room["code"],
			"token": room["token"], "seen": _seen}
	if _ws.connect_to_url(_url) != OK:
		_dropped()


func _waiting_for_room(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		_dropped()


func _dropped() -> void:
	if _ws != null:
		_ws.close()
		_ws = null
	if not _joined:
		# Nunca chegou a entrar: para o jogador, não há sala deste lado.
		_end("unavailable")
		return
	if phase == Phase.OPEN:
		_attempt = 0
		_down_for = 0.0
		phase = Phase.WAITING
		_timer = RETRIES[0]
		link_changed.emit(false)
		return
	phase = Phase.WAITING
	_attempt = mini(_attempt + 1, RETRIES.size() - 1)
	# O desencontro evita que uma sala inteira volte no mesmo instante.
	_timer = RETRIES[_attempt] * randf_range(0.8, 1.2)


func _end(reason: String) -> void:
	phase = Phase.ENDED
	if _ws != null:
		_ws.close()
		_ws = null
	ended.emit(reason)


func _read() -> void:
	# Quem ouve pode encerrar a ligação no meio da fila.
	while _ws != null and phase != Phase.ENDED and _ws.get_available_packet_count() > 0:
		var packet := _ws.get_packet()
		if _ws.was_string_packet():
			_control(Wire.parse(packet.get_string_from_utf8()))
		else:
			_move(packet)


func _control(info: Dictionary) -> void:
	match str(info.get("op", "")):
		"room":
			_on_room(info)
		"seat":
			seat_presence.emit(int(info.get("seat", 0)), bool(info.get("on", false)))


func _on_room(info: Dictionary) -> void:
	for key in ["cap", "min", "seat", "host", "got", "seed"]:
		info[key] = int(info.get(key, 0))
	room = info
	_joined = true
	if phase == Phase.CONNECTING:
		phase = Phase.OPEN
		_unacked = _unacked.filter(func(entry: Array) -> bool: return entry[0] > int(info["got"]))
		for entry in _unacked:
			_ws.send(entry[1])
		link_changed.emit(true)
	room_updated.emit(room)


func _move(packet: PackedByteArray) -> void:
	if packet.size() <= Wire.HEADER:
		return
	var number := packet.decode_u32(1)
	if number <= _seen:
		return
	_seen = number
	var body := packet.slice(Wire.HEADER)
	if packet[0] == Wire.ROOM:
		var info := Wire.parse(body.get_string_from_utf8())
		if info.get("op", "") == "left":
			seat_left.emit(int(info["seat"]), int(info["host"]))
		return
	message.emit(packet[0], Wire.unpack(body))
