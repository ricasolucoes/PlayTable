extends Node

## Amigos: conta deste aparelho, pedidos, quem está online e convites.
##
## A conta só nasce quando a pessoa toca em ativar. O RicaGames guarda contas e
## amizades (`/api/v1/players`, `/api/v1/friends`); o servidor de salas diz quem
## está online e entrega convites, em memória (`/api/v2/friends`). Sem servidor o
## resto do aplicativo segue inteiro.
##
## O segredo fica fora do `PlayerProfile`: o perfil sobe para o Saved Games, e a
## conta é deste aparelho.

signal changed
signal failed(reason_key: String)
signal invited(invite: Dictionary)

const API_BASE := "https://games.ricasolucoes.com.br/api/v1"
const SECTION := "Friends"
const TIMEOUT := 10.0
## O servidor esquece quem passa 50 s sem chamar.
const BEAT := 15.0
## Renova o passe antes de ele vencer no meio de uma chamada.
const MARGIN := 60.0

const ERRORS := {
	"codigo_nao_encontrado": "FRIENDS_ERR_CODE",
	"codigo_proprio": "FRIENDS_ERR_OWN",
	"limite": "FRIENDS_ERR_LIMIT",
	"pedido_nao_encontrado": "FRIENDS_ERR_GONE",
}

var me: Dictionary = {}
var friends: Array = []
var received: Array = []
var sent: Array = []
var blocked: Array = []
## id -> jogo aberto agora, ou "" nos menus.
var online: Dictionary = {}
var invites: Array = []
var busy := false
## A última chamada não chegou ao servidor.
var unreachable := false

## Só a suíte troca: `func(method, url, headers, body) -> [status, texto]`.
var transport: Callable = Callable()

var _token := ""
var _ticket := ""
var _ticket_until := 0.0
var _beat := Timer.new()
var _beating := false
var _dismissed: Dictionary = {}
var _seen: Dictionary = {}


static func enabled() -> bool:
	var forced := OS.get_environment("PLAYTABLE_FRIENDS")
	return forced == "1" if forced != "" else LiveOpsManager.is_feature_enabled("friends")


static func api_base() -> String:
	var chosen := OS.get_environment("PLAYTABLE_FRIENDS_API")
	return chosen if chosen != "" else API_BASE


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_beat.wait_time = BEAT
	_beat.timeout.connect(beat)
	add_child(_beat)
	_token = str(SaveManager.get_setting("token", "", SECTION))
	if enabled() and has_account():
		refresh.call_deferred()


func _notification(what: int) -> void:
	if not is_node_ready() or not has_account() or not enabled():
		return
	if what == NOTIFICATION_APPLICATION_PAUSED:
		_beat.stop()
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		beat()


func has_account() -> bool:
	return _token != ""


func is_online(id: String) -> bool:
	return online.has(id)


func waiting() -> int:
	return received.size()


# -------------------------------------------------------------------- conta

func activate() -> bool:
	return await _call(HTTPClient.METHOD_POST, "/players", {"avatar": _avatar()})


func refresh() -> bool:
	return await _call(HTTPClient.METHOD_GET, "/players/me")


func new_handle() -> bool:
	return await _call(HTTPClient.METHOD_PATCH, "/players/me", {"new_handle": true})


## Leva o avatar escolhido no perfil para quem é amigo.
func sync_avatar() -> void:
	if enabled() and has_account() and me.get("avatar", "") != _avatar():
		await _call(HTTPClient.METHOD_PATCH, "/players/me", {"avatar": _avatar()})


## Apaga no servidor e só então esquece aqui: falhar no meio não pode deixar
## uma conta que ninguém mais consegue apagar.
func delete_account() -> bool:
	if not await _call(HTTPClient.METHOD_DELETE, "/players/me"):
		return false
	_forget()
	return true


func _avatar() -> String:
	return str(PlayerProfile.get_stat("avatar", "cavalo"))


func _forget() -> void:
	_token = ""
	_ticket = ""
	SaveManager.erase_setting("token", SECTION)
	SaveManager.flush()
	me = {}
	for list: Array in [friends, received, sent, blocked, invites]:
		list.clear()
	online.clear()
	_beat.stop()
	changed.emit()


# ------------------------------------------------------------------- amigos

func add(code: String) -> bool:
	return await _call(HTTPClient.METHOD_POST, "/friends", {"code": code})


func accept(id: String) -> bool:
	return await _call(HTTPClient.METHOD_POST, "/friends/%s/accept" % id.uri_encode())


## Recusa, cancela ou desfaz.
func remove(id: String) -> bool:
	return await _call(HTTPClient.METHOD_DELETE, "/friends/" + id.uri_encode())


func block(id: String) -> bool:
	return await _call(HTTPClient.METHOD_PUT, "/blocks/" + id.uri_encode())


func unblock(id: String) -> bool:
	return await _call(HTTPClient.METHOD_DELETE, "/blocks/" + id.uri_encode())


func _call(method: int, path: String, body: Variant = null) -> bool:
	if busy:
		return false
	busy = true
	changed.emit()
	var headers := PackedStringArray(["Content-Type: application/json", "Accept: application/json"])
	if has_account():
		headers.append("Authorization: Bearer " + _token)
	var answer: Array = await _send(method, api_base() + path, headers, "" if body == null else JSON.stringify(body))
	busy = false
	var status := int(answer[0])
	var parsed: Variant = JSON.parse_string(str(answer[1])) if str(answer[1]) != "" else null
	var data: Dictionary = parsed if parsed is Dictionary else {}
	unreachable = status == 0 or status >= 500
	if status >= 200 and status < 300 and (data.get("data") is Array or data.get("data") is Dictionary):
		if data["data"] is Dictionary and data["data"].has("me"):
			_take(data["data"])
		changed.emit()
		return true
	if status == 401:
		# A conta não existe mais no servidor.
		_forget()
	changed.emit()
	var error: Variant = data.get("erro")
	var slug := str(error.get("codigo", "")) if error is Dictionary else ""
	failed.emit(ERRORS.get(slug, "FRIENDS_ERR_RATE" if status == 429 else "FRIENDS_ERR_SERVER"))
	return false


func _take(data: Dictionary) -> void:
	if data.has("token"):
		_token = str(data["token"])
		SaveManager.set_setting("token", _token, SECTION)
		SaveManager.flush()
	me = data["me"]
	friends = _people(data.get("friends"))
	received = _people(data.get("received"))
	sent = _people(data.get("sent"))
	blocked = _people(data.get("blocked"))
	for id: String in online.keys():
		if not _knows(id):
			online.erase(id)
	_ticket = str(data.get("ticket", ""))
	_ticket_until = _now() + float(data.get("ticket_seconds", 0))
	# A lista mudou, e o passe novo leva essa mudança para a presença.
	beat.call_deferred()


static func _people(raw: Variant) -> Array:
	var out: Array = []
	for entry: Variant in raw if raw is Array else []:
		if entry is Dictionary and entry.has("id"):
			out.append({"id": str(entry["id"]), "handle": str(entry.get("handle", "")).left(40),
				"avatar": str(entry.get("avatar", ""))})
	return out


func _knows(id: String) -> bool:
	return friends.any(func(friend: Dictionary) -> bool: return friend["id"] == id)


# ----------------------------------------------------------------- presença

## Diz que este aparelho está aqui e busca amigos online e convites.
func beat() -> void:
	await _presence({})


## Chama um amigo online para a sala aberta. Devolve se o convite foi entregue.
func invite(id: String, code: String, game_id: String) -> bool:
	var answer: Dictionary = await _presence({"invite": {"to": id, "code": code, "game": game_id}})
	return bool(answer.get("sent", false))


func dismiss(entry: Dictionary) -> void:
	_dismissed[_key(entry)] = true
	invites = invites.filter(func(other: Dictionary) -> bool: return _key(other) != _key(entry))
	changed.emit()


func _presence(extra: Dictionary) -> Dictionary:
	if not enabled() or not has_account() or not is_inside_tree():
		return {}
	while _beating:
		if extra.is_empty():
			return {}
		await get_tree().process_frame
	_beating = true
	_beat.start()
	if _now() > _ticket_until - MARGIN and not busy:
		_ticket_until = INF   # uma renovação por vez
		if not await refresh():
			_ticket_until = _now() + MARGIN * 2
	var out := {}
	if _ticket != "":
		var body := {"ticket": _ticket, "game": _playing()}
		body.merge(extra)
		var answer: Array = await _send(HTTPClient.METHOD_POST, NetworkManager.api_base() + "/friends",
			PackedStringArray(["Content-Type: application/json"]), JSON.stringify(body))
		var parsed: Variant = JSON.parse_string(str(answer[1])) if int(answer[0]) == 200 else null
		if parsed is Dictionary:
			out = parsed
			_around(out)
		elif not online.is_empty():
			# Sem notícia, ninguém aparece online por engano.
			online.clear()
			changed.emit()
	_beating = false
	return out


func _around(data: Dictionary) -> void:
	var now := {}
	for entry: Variant in data.get("online", []):
		if entry is Dictionary and _knows(str(entry.get("id", ""))):
			now[str(entry["id"])] = str(entry.get("game", ""))
	var open: Array = []
	for entry: Variant in data.get("invites", []):
		if not entry is Dictionary or not _knows(str(entry.get("from", ""))) \
				or GameCatalog.net_game(str(entry.get("game", ""))) == null or _dismissed.has(_key(entry)):
			continue
		open.append(entry)
		if not _seen.has(_key(entry)):
			_seen[_key(entry)] = true
			invited.emit(entry)
	if now != online or open != invites:
		online = now
		invites = open
		changed.emit()


static func _key(entry: Dictionary) -> String:
	return "%s/%s" % [entry.get("from", ""), entry.get("code", "")]


func _playing() -> String:
	var id := GameCatalog.id_from_scene_path(SceneManager.current_path)
	return id if GameCatalog.find_by_id(id) != null else ""


static func _now() -> float:
	return Time.get_unix_time_from_system()


func _send(method: int, url: String, headers: PackedStringArray, body: String) -> Array:
	if transport.is_valid():
		return await transport.call(method, url, headers, body)
	var http := HTTPRequest.new()
	http.timeout = TIMEOUT
	add_child(http)
	if http.request(url, headers, method, body) != OK:
		http.queue_free()
		return [0, ""]
	var result: Array = await http.request_completed
	http.queue_free()
	if result[0] != HTTPRequest.RESULT_SUCCESS:
		return [0, ""]
	return [result[1], (result[3] as PackedByteArray).get_string_from_utf8()]
