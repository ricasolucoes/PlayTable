extends Node

## Um único pedido em trânsito. Edições usam o relógio e a versão do servidor.
## A fila de partidas é o próprio diário autenticado, não uma lista em Settings.
signal snapshot(data: Dictionary)
signal connection_lost
signal page_loaded(offset: int)
signal room_changed
signal round_done(receipt: Dictionary)
signal bluff_changed(view: Dictionary)
signal bluff_retrying

# O proxy aguarda a leitura por 6 s. O turno dura 20 s e o assento passa
# a um robô após 40 s sem notícias.
const BLUFF_TIMEOUT_SECONDS := 8
const BLUFF_RETRY_MS := 450
const BLUFF_RETRY_LIMIT_MS := 1800
var _bluff_retry_ms := BLUFF_RETRY_MS
var _bluff := {}
const ROULETTE := "roleta_americana"
var _game := ROULETTE
var _departure := {}
var _play := {}
var room := {}
var status := {}
var pages := {}
var recent := {}
var received_at := 0
var watching := false
var pending := false
var automatic := false
var _http := HTTPRequest.new()
var _backend: RefCounted
var _url: String
var _token: String
var _request := {}
var _command := {}
var _notice := 0
var _page := 0
var _next := 0
var _sent := 0
var _edits := {}
var _failed := false
var _resume := 0
var _retry_ms := 900
var _fetch_requested := false


func start(backend: RefCounted, url: String, by_installation: bool = false) -> void:
	_backend = backend
	automatic = by_installation
	_token = _backend.installation_token() if automatic else OS.get_environment("PLAYTABLE_TOKEN")
	var local := url.begins_with("http://127.0.0.1:") and url.trim_prefix("http://127.0.0.1:").is_valid_int()
	if not (url.begins_with("https://") or local) or _token.length() != 64 \
			or (not automatic and OS.get_environment("PLAYTABLE_DEVICE_KEY").length() != 64):
		set_process(false)
		Log.error("casino", "invalid_server_config")
		return
	_url = url + "/api/v1/casino/sync"
	add_child(_http)
	_http.timeout = 4
	_http.max_redirects = 0
	_http.body_size_limit = 1024 * 1024
	_http.request_completed.connect(_completed)


func join(table: int = 0, game: String = ROULETTE) -> void:
	_game = game
	watching = true
	pending = false
	_edits.clear()
	_command = {"action":"join", "table":table}
	_next = 0


## Mesma fila autenticada das mesas. Só o servidor conhece os outros copos.
func bluff(action: String, id: int = 0, version: int = 0) -> void:
	# Uma jogada pode ultrapassar uma consulta. Outra consulta, nunca a
	# jogada. Entrar ou sair explicitamente cancela as intenções anteriores.
	if action not in ["join", "leave"]:
		for prior: Dictionary in [_request.get("bluff", {}), _bluff]:
			if not prior.is_empty() and (action == "watch" or prior.action != "watch"):
				return
	_bluff = {"action":action, "id":id, "version":version}
	_next = 0


func leave() -> void:
	watching = false
	pending = false
	_edits.clear()
	_command = {}
	_queue_departure()
	_next = 0


func _queue_departure() -> void:
	# Uma mudança rápida de jogo não pode sobrescrever a saída da mesa
	# anterior e deixar a seleção ainda ativa até o fechamento.
	if not room.is_empty():
		_departure = {"action":"leave", "table":room.id}
		if room.get("game", ROULETTE) != ROULETTE:
			_departure.game = room.game


func select(bets: Dictionary) -> void:
	_edits = {"action":"set", "table":room.id, "round":room.round, "bets":bets.duplicate()}
	pending = true
	_next = 0


func accept(version: int) -> void:
	_notice = version
	_next = 0


func fetch(offset: int) -> void:
	_fetch_requested = true
	_page = offset
	_next = 0


func play(ticket: Dictionary) -> Dictionary:
	if not _play.is_empty() or watching or _url.is_empty() or status.is_empty():
		return {"error": "Busy"}
	_play = ticket.duplicate(true)
	_next = 0
	return await round_done


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if _url.is_empty() or not _request.is_empty() or now < _next:
		return
	if automatic and not watching and not _fetch_requested and _departure.is_empty() and _play.is_empty() and _bluff.is_empty():
		return
	var body := ""
	if automatic and status.is_empty():
		if _backend.online_profile():
			_request = {"action":"state"}
		else:
			# O JSON nativo mantém inteiros e recibos exatamente como no diário.
			var batch: String = _backend.installation_batch(_resume)
			if batch.is_empty():
				_error()
				return
			_request = {"action":"install"}
			body = '{"action":"install","batch":' + batch + '}'
	elif not _departure.is_empty():
		_request = _departure
		_departure = {}
	elif not _command.is_empty():
		_request = _command
		_command = {}
	elif not _play.is_empty():
		_request = {"action": "play", "play": _play}
	elif not _bluff.is_empty():
		_request = {"action": "bluff", "bluff": _bluff}
		_bluff = {}
	elif not _edits.is_empty():
		_request = _edits
		_request.edit = room.edit
		_edits = {}
	else:
		_request = {"action":"watch" if watching else "state"}
	if _game != ROULETTE and _request.action in ["join", "watch", "set"]:
		_request.game = _game
	if _notice:
		_request.notice = _notice
	if not status.is_empty():
		if pages.has(0):
			_request.revision = status.revision
		if _page:
			_request.page = _page
		var proof: String = "" if _request.has("play") else _backend.report(status.matches, automatic)
		if not proof.is_empty():
			_request.proof = WalletService._decode(proof)
	_sent = now
	var scheme := "Installation " if automatic else "Bearer "
	var headers := PackedStringArray(["Content-Type: application/json", "Authorization: " + scheme + _token])
	if body.is_empty():
		body = JSON.stringify(_request)
	_http.timeout = BLUFF_TIMEOUT_SECONDS if _request.has("bluff") else 4
	if _http.request(_url, headers, HTTPClient.METHOD_POST, body) != OK:
		_error()


## O aplicativo voltou do fundo: a espera acumulada sem rede não vale mais.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and _request.is_empty():
		_retry_ms = 900
		_next = 0


func _error(code: int = 0) -> void:
	if _request.has("bluff"):
		# O servidor valida id e versão juntos. Mesmo que a resposta se perca
		# depois da jogada, repetir a intenção original não a aplica duas vezes.
		if _bluff.is_empty():
			_bluff = _request.bluff
		_request = {}
		_next = Time.get_ticks_msec() + _bluff_retry_ms
		_bluff_retry_ms = mini(BLUFF_RETRY_LIMIT_MS, _bluff_retry_ms * 2)
		bluff_retrying.emit()
		return
	# A saída que se perdeu no caminho deixaria a aposta valendo. Repetir é
	# seguro: o servidor confere a mesa e o jogo. Recusa definitiva não volta.
	if _request.get("action") == "leave" and _departure.is_empty() and code not in [400, 401, 404, 409, 422]:
		_departure = {"action":"leave", "table":_request.table}
		if _request.has("game"):
			_departure.game = _request.game
	_request = {}
	_edits.clear()
	_failed = true
	pending = false
	_next = Time.get_ticks_msec() + _retry_ms
	_retry_ms = mini(30000, _retry_ms * 2)
	connection_lost.emit()


func _completed(result: int, code: int, _headers: PackedStringArray, bytes: PackedByteArray) -> void:
	# Falhas de transporte preservam exatamente o mesmo pedido e a revisão
	# original. Rejeições definitivas liberam o controle e pedem o saldo atual.
	if _request.has("bluff") and code in [400, 401, 403, 404, 409, 422]:
		# Um servidor que ainda não conhece o jogo não pode prender a fila.
		var notify: bool = _request.bluff.action != "leave" and _bluff.is_empty()
		_request = {}
		_bluff_retry_ms = BLUFF_RETRY_MS
		_next = 0
		if notify:
			bluff_changed.emit({"error":"Rejected"})
		return
	if _request.has("play") and code in [400, 401, 403, 409, 422]:
		_play = {}
		_request = {}
		_next = 0
		# Sem isto a revisão velha ficaria aqui, e toda jogada seria recusada.
		_fetch_requested = true
		round_done.emit({"error": "Rejected"})
		return
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		if not _failed and (not _request.has("bluff") or _bluff_retry_ms == BLUFF_RETRY_MS):
			Log.warn("casino", "sync_failed", {"http":code, "result":result})
		_error(code)
		return
	var data: Variant = WalletService._decode(bytes.get_string_from_utf8())
	if _request.action == "install" and data is Dictionary and data.get("resume") is int:
		_resume = data.resume
		_request = {}
		_next = Time.get_ticks_msec() + 80
		return
	if not data is Dictionary or not data.has("status"):
		_error()
		return
	if _request.has("bluff") and not data.get("bluff") is Dictionary:
		_error()
		return
	if _request.has("play") and (not data.has("receipt") or data.receipt.request_id != _play.request_id):
		_error()
		return
	var now := Time.get_ticks_msec()
	var visible: Dictionary = data.status
	if automatic:
		var saved: String = _backend.remember(JSON.stringify(data.status))
		if saved.is_empty():
			_error()
			return
		visible = WalletService._decode(saved)
		_fetch_requested = _page > 0 or not _backend.report(data.status.matches, true).is_empty()
	_retry_ms = 900
	var old_matches: int = status.get("matches", 0)
	var different: bool = status != data.status
	var changed: bool = _failed or different
	_failed = false
	status = data.status
	if status.notice_version == _notice:
		_notice = 0
	if different:
		pages.clear()
	if data.has("recent"):
		recent = data.recent
	if data.has("page"):
		pages[data.page] = {"history":data.history, "transactions":data.transactions}
		if data.page == _page:
			_page = 0
	if changed:
		snapshot.emit(visible)
	if data.has("page"):
		page_loaded.emit(data.page)
	if data.has("room"):
		room = data.room
		received_at = now - mini(350, (now - _sent) >> 1)
		if not watching or room.get("game", ROULETTE) != _game:
			_queue_departure()
		elif _command.is_empty() and _departure.is_empty():
			if _edits.get("round", room.round) != room.round or _edits.get("table", room.id) != room.id \
					or not room.pocket.is_empty() or room.get("deal") != null:
				_edits.clear()
			pending = not _edits.is_empty()
			room_changed.emit()
	elif _request.action == "leave":
		room = {}
	if _request.has("play"):
		_play = {}
		round_done.emit(data.receipt)
	var notify_bluff := false
	if _request.has("bluff"):
		_bluff_retry_ms = BLUFF_RETRY_MS
		# Se saiu enquanto o join viajava, a sala só é conhecida agora.
		if _bluff.get("action") == "leave" and _bluff.id == 0:
			_bluff.id = data.bluff.get("id", 0)
		# Não confirme uma ação enfileirada com a resposta ao watch anterior.
		notify_bluff = _request.bluff.action != "leave" and _bluff.is_empty()
	_request = {}
	_next = now + (450 if watching else 4000)
	if (automatic and _fetch_requested) or _notice or _page or not _departure.is_empty() or not _command.is_empty() or not _edits.is_empty() or not _play.is_empty() or not _bluff.is_empty() \
			or status.matches > old_matches or not pages.has(0):
		_next = now + 60
	if notify_bluff:
		bluff_changed.emit(data.bluff)
