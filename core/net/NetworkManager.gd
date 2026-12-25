extends Node

## Partidas em rede: de dois a oito aparelhos na mesma mesa.
##
## Há duas portas para a mesma sala:
##
##   - **Rede local** (`Transport.LAN`): um aparelho abre a sala nele mesmo
##     (`LanHub`) e os outros a encontram na lista ou digitam o endereço. Não
##     precisa de servidor nem de internet; serve o hotspot do celular.
##   - **Internet** (`Transport.RELAY`): o servidor `rust/rooms` guarda a sala.
##     Dá para entrar por código, pela lista de salas abertas ou pela partida
##     rápida. Sem servidor o estado vira `ONLINE_UNAVAILABLE` e o resto do
##     aplicativo segue inteiro (`docs/server/salas.md`).
##
## As duas falam o mesmo contrato por `RoomLink`, e o jogo não sabe por onde a
## jogada viajou: `send_move()` de um lado vira `move_received` nos outros, na
## mesma ordem para todos.
##
## Lugares vão de 1 a N. O anfitrião (`host_seat`) é o 1 até sair; depois, o
## primeiro que ficou. É ele quem calcula a máquina e abre a próxima rodada.
##
## A fila de entrada (`_inbox`) espera a cena estar pronta e parada
## (`BaseGame.net_busy()`): sem ela, a jogada que chega durante a troca de cena
## ou no meio de uma animação se perderia, e os aparelhos discordariam.

signal state_changed(state: int)
signal rooms_changed(rooms: Array)
signal public_rooms_changed(rooms: Array)
signal match_started(game_id: String)
signal room_ready(code: String)
signal players_changed
signal move_received(payload: Dictionary)
signal restart_received
## Alguém saiu, e a mesa continua sem essa pessoa.
signal player_left(seat: int)
## A partida acabou: não sobrou com quem jogar, ou a sala fechou.
signal peer_left
signal link_changed(online: bool)
signal failed(reason_key: String)

## `HOSTING` e `WAITING` são a sala antes do começo, para quem abriu e para
## quem entrou.
enum State { OFFLINE, HOSTING, JOINING, CONNECTED, ONLINE_UNAVAILABLE, WAITING }
enum Transport { LAN, RELAY }

const Wire := preload("res://core/net/RoomWire.gd")
const RoomLink := preload("res://core/net/RoomLink.gd")
const LanHub := preload("res://core/net/LanHub.gd")
const LanBeacon := preload("res://core/net/LanBeacon.gd")
const NetNotice := preload("res://core/net/NetNotice.gd")

const PROTOCOL := Wire.PROTOCOL
const PORT := 47474
const API_BASE := "https://games.ricasolucoes.com.br/api/v2"
const LIST_TIMEOUT := 10.0
## Tempo para o aviso de saída terminar de deixar o aparelho.
const PARTING := 1.5

const REASONS := {
	"room_not_found": "NET_ROOM_NOT_FOUND",
	"room_full": "NET_ROOM_FULL",
	"room_started": "NET_ROOM_STARTED",
	"version": "NET_VERSION_MISMATCH",
	"idle": "NET_ROOM_EXPIRED",
	"lost": "NET_CONNECTION_LOST",
	"host_left": "NET_HOST_LEFT",
}

var state: int = State.OFFLINE
var transport: int = Transport.LAN
var game_id: String = ""
var local_seat: int = 0
var host_seat: int = 1
var room_code: String = ""
## `{"name", "on", "gone"}` por lugar; o lugar 1 é o índice 0.
var players: Array = []
var room: Dictionary = {}

## A rodada em andamento e o sorteio dela, iguais em todos os aparelhos.
var round_number: int = 0
var round_seed: int = 0

## Quem mandou a jogada que `move_received` está entregando.
var move_sender: int = 0

## O nome de quem está do outro lado, nas partidas de duas pessoas.
var opponent_name: String:
	get:
		for seat in range(1, players.size() + 1):
			if seat != local_seat:
				return player_name_of(seat)
		return ""

## Por que a partida terminou, quando não foi a saída de alguém.
var end_reason_key: String = ""

## Jogadas enviadas sem ligação nenhuma -- só na suíte, com `_test_activate()`.
var sent_moves: Array[Dictionary] = []

var _link: RoomLink = null
var _hub: LanHub = null
var _beacon: LanBeacon = null
var _table: BaseGame = null
var _inbox: Array[Dictionary] = []
var _parting: Array = []   # [WebSocketPeer, tempo]
var _http: HTTPRequest = null
## Um convidado pediu outra partida.
var _again := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(NetNotice.new())


func _process(delta: float) -> void:
	# Cópias locais: um aviso no meio da leitura pode fechar a sala e soltar
	# o objeto que ainda está rodando.
	var hub := _hub
	var link := _link
	var beacon := _beacon
	if hub != null:
		hub.poll(delta)
	if link != null:
		link.poll(delta)
	if beacon != null:
		beacon.poll(delta)
	_deliver()
	for i in range(_parting.size() - 1, -1, -1):
		var ws: WebSocketPeer = _parting[i][0]
		ws.poll()
		_parting[i][1] -= delta
		if ws.get_ready_state() == WebSocketPeer.STATE_CLOSED:
			_parting.remove_at(i)
		elif _parting[i][1] <= 0.0:
			ws.close(-1)
			_parting.remove_at(i)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED:
		if _hub != null and OS.get_name() == "iOS":
			_hub.relisten()
			# A escuta por UDP cai junto, e a sala sumiria da lista dos outros.
			if _beacon != null:
				_beacon.announce(_announcement)
		if _link != null:
			_link.refresh()


# ----------------------------------------------------------------- consultas

## Verdadeiro durante uma partida em rede: é o que o jogo consulta no `_ready`.
func is_active() -> bool:
	return state == State.CONNECTED and game_id != ""


## Dentro de uma sala que ainda não começou.
func in_lobby() -> bool:
	return state == State.HOSTING or state == State.WAITING


func is_host() -> bool:
	return local_seat != 0 and local_seat == host_seat


func can_start() -> bool:
	return state == State.HOSTING and players.size() >= int(room.get("min", 2))


## Lugares com gente, inclusive quem está reconectando.
func humans() -> int:
	return players.filter(func(p: Dictionary) -> bool: return not p.get("gone", false)).size()


func has_human(seat: int) -> bool:
	return seat >= 1 and seat <= players.size() and not players[seat - 1].get("gone", false)


func is_online(seat: int) -> bool:
	return has_human(seat) and bool(players[seat - 1].get("on", true))


## O lado deste aparelho numa partida de duas pessoas: o 1 abre. Alterna a cada
## rodada, para a revanche não ser sempre de quem abriu a sala.
func local_side() -> int:
	return local_seat if round_number < 1 or round_number % 2 == 1 else 3 - local_seat


## O outro lado de uma partida de duas pessoas.
func remote_side() -> int:
	return 3 - local_side()


## De quem é a vez, na convenção de lados: `player` é 1 ou 2.
func is_my_turn(player: int) -> bool:
	return player == local_side()


func player_name() -> String:
	if PlayGamesManager != null and PlayGamesManager.is_logged_in():
		var nome: String = Wire.clean_name(PlayGamesManager.player_name())
		if nome != "":
			return nome
	return tr("NET_PLAYER_DEFAULT")


## O nome na mesa. Sem Play Games todos se chamam "Jogador", e quatro iguais
## não dizem de quem é a vez: nome repetido ou vazio ganha o número do lugar.
func player_name_of(seat: int) -> String:
	if seat < 1 or seat > players.size():
		return tr("NET_OPPONENT")
	var nome: String = str(players[seat - 1].get("name", ""))
	var iguais := players.filter(func(p: Dictionary) -> bool: return str(p.get("name", "")) == nome).size()
	if nome == "":
		return "%s %d" % [tr("NET_PLAYER_DEFAULT"), seat]
	return "%s %d" % [nome, seat] if iguais > 1 else nome


## O endereço deste aparelho na rede local, ou "" fora de uma.
func local_address() -> String:
	var all := LanBeacon.local_addresses()
	return all[0] if not all.is_empty() else ""


func rooms() -> Array:
	return _beacon.rooms() if _beacon != null else []


# ---------------------------------------------------------------- rede local

## Abre uma sala neste aparelho e passa a responder a quem procura.
## `seats` é o tamanho da mesa; zero usa o máximo do jogo.
func host(p_game_id: String, seats: int = 0) -> bool:
	var def := GameCatalog.net_game(p_game_id)
	if def == null:
		failed.emit("NET_ERROR_HOST")
		return false
	leave()
	var hub := LanHub.new()
	if not hub.open(PORT, p_game_id, _seats(def, seats), def.net_min):
		_fail("NET_ERROR_HOST")
		return false
	_hub = hub
	transport = Transport.LAN
	game_id = p_game_id
	room_code = _shown_address()
	_beacon = LanBeacon.new()
	_beacon.announce(_announcement)
	_set_state(State.JOINING)
	_open_link("ws://127.0.0.1:%d" % hub.port, {"op": "create", "name": player_name()})
	return true


## Entra na sala de `address`: "192.168.1.5" ou "192.168.1.5:47475".
func join(address: String) -> bool:
	leave()
	transport = Transport.LAN
	var parts := address.strip_edges().split(":")
	var port := int(parts[1]) if parts.size() == 2 else PORT
	if parts.size() > 2 or not parts[0].is_valid_ip_address() or port < 1 or port > 65535:
		_fail("NET_ERROR_ADDRESS")
		return false
	room_code = parts[0]
	_set_state(State.JOINING)
	_open_link("ws://%s:%d" % [parts[0], port], {"op": "join", "name": player_name()})
	return true


## Procura salas na rede; o que achar sai em `rooms_changed`.
func start_scan() -> void:
	if state != State.OFFLINE and state != State.ONLINE_UNAVAILABLE:
		return
	_beacon = LanBeacon.new()
	_beacon.changed.connect(func(found: Array) -> void: rooms_changed.emit(found))
	_beacon.scan()


func stop_scan() -> void:
	if _hub == null and _beacon != null:
		_beacon.close()
		_beacon = null


func _announcement() -> String:
	if _hub == null or not _hub.joinable():
		return ""
	return LanBeacon.build(player_name(), _hub.game, _hub.port, _hub.players(), _hub.cap)


## O endereço que o amigo digita. A porta só aparece quando não é a de sempre.
func _shown_address() -> String:
	var ip := local_address()
	if ip == "" or _hub == null or _hub.port == PORT:
		return ip
	return "%s:%d" % [ip, _hub.port]


# ------------------------------------------------------------------ internet

## O endereço da API. A variável de ambiente existe para a suíte e para testes
## com um servidor local; no aparelho ela nunca está definida.
static func api_base() -> String:
	var chosen := OS.get_environment("PLAYTABLE_API")
	return chosen if chosen != "" else API_BASE


## Sem código, abre uma sala; com código, entra na de um amigo. `public` põe a
## sala na lista que qualquer jogador vê.
func connect_online(p_game_id: String, code: String = "", seats: int = 0, public: bool = false) -> void:
	var clean := code.strip_edges().to_upper()
	if clean != "":
		_go_online("", {"op": "join", "code": clean})
		return
	var def := GameCatalog.net_game(p_game_id)
	if def == null:
		failed.emit("NET_ERROR_JOIN")
		return
	_go_online(p_game_id, {"op": "create", "game": p_game_id, "seats": _seats(def, seats),
		"min": def.net_min, "public": public})


## Partida rápida: senta na primeira mesa aberta do jogo ou abre uma e espera.
func quick_match(p_game_id: String, seats: int = 0) -> void:
	var def := GameCatalog.net_game(p_game_id)
	if def == null:
		failed.emit("NET_ERROR_JOIN")
		return
	_go_online(p_game_id, {"op": "quick", "game": p_game_id, "seats": _seats(def, seats), "min": def.net_min})


func _go_online(p_game_id: String, hello: Dictionary) -> void:
	leave()
	transport = Transport.RELAY
	game_id = p_game_id
	room_code = str(hello.get("code", ""))
	hello["name"] = player_name()
	_set_state(State.JOINING)
	_open_link(api_base().replace("http", "ws") + "/rooms/play", hello)


## Pede a lista de salas públicas, de todos os jogos ou de um só; sai em
## `public_rooms_changed`. Sem servidor a lista vem vazia e nada mais acontece.
func fetch_public_rooms(p_game_id := "") -> void:
	if _http == null:
		_http = HTTPRequest.new()
		_http.timeout = LIST_TIMEOUT
		add_child(_http)
		_http.request_completed.connect(_on_list)
	_http.cancel_request()
	_http.request(api_base() + "/rooms?v=%d" % PROTOCOL + ("" if p_game_id == "" else "&game=" + p_game_id.uri_encode()))


func _on_list(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var found: Array = []
	if result == HTTPRequest.RESULT_SUCCESS and code == 200:
		var raw: Variant = Wire.parse(body.get_string_from_utf8()).get("rooms", [])
		for entry in (raw if raw is Array else []):
			if entry is Dictionary and GameCatalog.net_game(str(entry.get("game", ""))) != null:
				found.append({"code": str(entry.get("code", "")), "game_id": str(entry["game"]),
					"name": Wire.clean_name(str(entry.get("host", ""))),
					"players": int(entry.get("players", 0)), "cap": int(entry.get("cap", 0))})
	public_rooms_changed.emit(found)


# ---------------------------------------------------------------------- sala

static func _seats(def: GameDefinition, wanted: int) -> int:
	return clampi(wanted if wanted > 0 else def.net_max, def.net_min, def.net_max)


func _open_link(url: String, hello: Dictionary) -> void:
	_link = RoomLink.new()
	_link.room_updated.connect(_on_room)
	_link.message.connect(_on_message)
	_link.seat_presence.connect(_on_presence)
	_link.seat_left.connect(_on_seat_left)
	_link.link_changed.connect(func(online: bool) -> void: link_changed.emit(online))
	_link.ended.connect(_on_ended)
	_link.open(url, hello)


## Quem abriu a sala começa sem esperar a mesa encher.
func start_match() -> void:
	if can_start() and _link != null:
		_link.start()


func _on_room(info: Dictionary) -> void:
	var fresh := room.is_empty()
	room = info
	var listed: Array = info["players"] if info.get("players") is Array else []
	if state == State.CONNECTED:
		# A volta de uma queda no meio da partida. Quem saiu nesse meio-tempo
		# chega pela ordem das jogadas; daqui só interessa a presença.
		for i in mini(listed.size(), players.size()):
			players[i]["on"] = bool(listed[i].get("on", false))
		players_changed.emit()
		return
	var def := GameCatalog.net_game(str(info.get("game", "")))
	var seat: int = info["seat"]
	if def == null or seat < 1 or seat > listed.size() or listed.size() > def.net_max:
		_fail("NET_ERROR_JOIN")
		return
	game_id = str(info["game"])
	local_seat = seat
	host_seat = info["host"]
	players = listed
	for p in players:
		p["name"] = Wire.clean_name(str(p.get("name", "")))
	if str(info.get("code", "")) != "":
		room_code = str(info["code"])
	if bool(info.get("started", false)):
		_begin(info["seed"])
		return
	_set_state(State.HOSTING if is_host() else State.WAITING)
	if fresh:
		room_ready.emit(room_code)
	players_changed.emit()


func _begin(seed_value: int) -> void:
	round_number = 1
	round_seed = seed_value
	_inbox.clear()
	_table = null
	if _beacon != null:
		_beacon.close()
		_beacon = null
	_set_state(State.CONNECTED)
	players_changed.emit()
	match_started.emit(game_id)
	if SceneManager != null:
		SceneManager.goto_scene(GameCatalog.net_game(game_id).scene_path)


func _on_presence(seat: int, on: bool) -> void:
	if seat >= 1 and seat <= players.size():
		players[seat - 1]["on"] = on
		players_changed.emit()


func _on_ended(reason: String) -> void:
	if is_active():
		var why: String = REASONS.get(reason, "NET_CONNECTION_LOST")
		if not _inbox.is_empty():
			# Atrás das jogadas que já chegaram: a que decide a partida pode ainda
			# estar esperando a animação da anterior.
			_inbox.append({"ended": why})
			return
		end_reason_key = why
		_table_over()
	elif transport == Transport.RELAY and reason in ["unavailable", "busy", "rate"]:
		_close_all()
		_set_state(State.ONLINE_UNAVAILABLE)
	else:
		_fail(REASONS.get(reason, "NET_ERROR_JOIN"))


## Sai da sala, seja qual for o estado. Os outros são avisados.
func leave() -> void:
	var before := state
	_close_all()
	state = State.OFFLINE
	game_id = ""
	local_seat = 0
	host_seat = 1
	players = []
	room_code = ""
	round_number = 0
	round_seed = 0
	_again = false
	if before != State.OFFLINE:
		state_changed.emit(state)


func _close_all() -> void:
	if _link != null:
		_part(_link.leave())
		_link = null
	if _hub != null:
		for ws in _hub.close():
			_part(ws)
		_hub = null
	if _beacon != null:
		_beacon.close()
		_beacon = null
	_inbox.clear()
	room = {}


func _part(ws: WebSocketPeer) -> void:
	if ws != null:
		_parting.append([ws, PARTING])


# ------------------------------------------------------------------- partida

## A cena da partida se apresenta: só depois disso as jogadas começam a sair
## da fila.
func attach(table: BaseGame) -> void:
	_table = table


func detach(table: BaseGame) -> void:
	if _table == table:
		_table = null


## Manda a jogada aos outros aparelhos. O formato é do jogo: um dicionário de
## tipos simples. `to` escolhe um lugar só.
func send_move(payload: Dictionary, to: int = Wire.OTHERS) -> void:
	if not is_active():
		return
	if _link == null:
		sent_moves.append(payload.duplicate(true))
		return
	_link.send({"k": "m", "r": round_number, "p": payload}, to)


## Manda uma ação que este aparelho também só aplica quando ela voltar, na
## mesma ordem para todos. É o caminho dos jogos em que várias pessoas agem ao
## mesmo tempo.
func send_ordered(payload: Dictionary) -> void:
	if is_active() and _link == null:
		sent_moves.append(payload.duplicate(true))
		_inbox.append({"from": local_seat, "r": round_number, "p": payload.duplicate(true)})
		return
	send_move(payload, Wire.EVERYONE)


## Pede uma rodada nova. Quem abre é sempre o anfitrião: dois toques ao mesmo
## tempo em aparelhos diferentes viram uma rodada só.
func request_restart() -> void:
	if not is_active():
		return
	if is_host():
		var seed_value := maxi(1, randi())
		# Volta pela ordem da sala, também para cá: se alguém sai neste instante,
		# a saída cai do mesmo lado da rodada em todos os aparelhos.
		if _link != null:
			_link.send({"k": "round", "r": round_number + 1, "s": seed_value}, Wire.EVERYONE)
		else:
			_open_round(round_number + 1, seed_value)
	elif _link != null:
		# Se o anfitrião sair sem abrir, o pedido vale para quem o substituir,
		# que pode ser este aparelho.
		_again = true
		_link.send({"k": "again", "r": round_number}, host_seat)


func _open_round(number: int, seed_value: int) -> void:
	round_number = number
	round_seed = seed_value
	_again = false
	restart_received.emit()


func _on_message(from: int, payload: Dictionary) -> void:
	if not is_active():
		return
	var number := int(payload.get("r", 0))
	match str(payload.get("k", "")):
		"m":
			var move: Variant = payload.get("p")
			if move is Dictionary:
				_inbox.append({"from": from, "r": number, "p": move})
		"round":
			# Na fila, como as jogadas: um aparelho atrasado termina de ver a
			# rodada anterior, e conta o resultado dela, antes de abrir a nova.
			_inbox.append({"from": from, "round": number, "seed": int(payload.get("s", 1))})
		"again":
			# Pedido repetido ou de outra rodada não vale. O certo espera a
			# partida acabar também na mesa daqui (`_deliver`).
			_again = _again or (is_host() and number == round_number)


func _on_seat_left(seat: int, new_host: int) -> void:
	_inbox.append({"left": seat, "host": new_host})


func _deliver() -> void:
	if _again and is_host() and _inbox.is_empty() and is_instance_valid(_table) and _table.game_over:
		_again = false
		request_restart()
		return
	while not _inbox.is_empty() and is_active():
		if not is_instance_valid(_table) or _table.net_busy():
			return
		var item: Dictionary = _inbox.pop_front()
		if item.has("ended"):
			end_reason_key = item["ended"]
			_table_over()
		elif item.has("left"):
			_drop_player(item["left"], item["host"])
		elif item.has("round"):
			if item["from"] == host_seat and item["round"] == round_number + 1:
				_open_round(item["round"], item["seed"])
		elif item["r"] == round_number:
			move_sender = item["from"]
			move_received.emit(item["p"])
			move_sender = 0


func _drop_player(seat: int, new_host: int) -> void:
	if not has_human(seat):
		return
	players[seat - 1]["gone"] = true
	players[seat - 1]["on"] = false
	var old_host := host_seat
	host_seat = new_host
	if _again and new_host != old_host and not is_host() and _link != null:
		_link.send({"k": "again", "r": round_number}, host_seat)
	var def := GameCatalog.net_game(game_id)
	if def != null and def.net_bots:
		players_changed.emit()
		player_left.emit(seat)
	else:
		_table_over()


## A mesa espera por este aparelho? É o que o aviso de demora pergunta.
func table_waits_for_me() -> bool:
	return is_active() and is_instance_valid(_table) and not _table.game_over and _table.net_waiting_me()


## Quem parou de jogar na própria vez devolve o lugar, e a mesa segue.
func leave_idle() -> void:
	end_reason_key = "NET_IDLE_LEFT"
	_table_over()


func _table_over() -> void:
	var names := players
	var seat := local_seat
	leave()
	# O aviso na mesa ainda precisa do nome de quem saiu.
	players = names
	local_seat = seat
	peer_left.emit()
	players = []
	local_seat = 0
	end_reason_key = ""


func _fail(reason_key: String) -> void:
	leave()
	failed.emit(reason_key)


func _set_state(next: int) -> void:
	if state != next:
		state = next
		state_changed.emit(state)


# ---------------------------------------------------------------- para a suíte

## Põe o gerente em partida sem ligação nenhuma: `send_move()` guarda em
## `sent_moves`, e a suíte entrega jogadas remotas emitindo `move_received`.
func _test_activate(p_game_id: String, seat: int, seats: int = 2) -> void:
	leave()
	game_id = p_game_id
	local_seat = seat
	for i in seats:
		players.append({"name": "Teste" if i != seat - 1 else "Eu", "on": true, "gone": false})
	round_number = 1
	round_seed = 12345
	sent_moves.clear()
	_set_state(State.CONNECTED)


## Entrega uma jogada como se viesse do lugar `from`, sem passar pela fila.
func _test_receive(payload: Dictionary, from: int) -> void:
	move_sender = from
	move_received.emit(payload)
	move_sender = 0
