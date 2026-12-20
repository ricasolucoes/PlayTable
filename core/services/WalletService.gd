extends Node

## Única ponte do perfil local para a economia. O saldo não passa por Stats:
## o merge por máximo do Play Games ressuscitaria moedas já usadas em outro aparelho.
signal changed
signal coins_earned(amount: int, unlocked_now: bool)
signal settings_changed

const UNLOCK_AT := 10
const MIN_CHIP := 1
const EXTENSION := "res://casino_native/casino.gdextension"
const Connection := preload("res://core/services/CasinoConnection.gd")
const CASINO_SERVER := "https://games.ricasolucoes.com.br"
const SETTINGS_SECTION := "Casino"
const DEFAULTS := {"volume": 80, "sound": true, "animations": true,
	"reduced_motion": false, "vibration": false, "colors": true}

var _backend: RefCounted
var _status: Dictionary = {}
var _config: Dictionary = {}
var _test_profile := false
var _journal_ready := false
var _game: WeakRef
var _pending: Dictionary = {}
var _busy := false
var network: Connection


func _ready() -> void:
	# A extensão está incluída nos pacotes assinados de produção e nos builds
	# internos. Sua disponibilidade depende do artefato, nunca de flags remotas.
	if not FileAccess.file_exists(EXTENSION):
		return
	if not ClassDB.class_exists("PlayTableWallet"):
		GDExtensionManager.load_extension(EXTENSION)
	if not ClassDB.class_exists("PlayTableWallet"):
		Log.error("wallet", "extension_unavailable")
		return
	_backend = ClassDB.instantiate("PlayTableWallet")
	_config = _decode(_backend.config())
	if _config.threshold != UNLOCK_AT:
		Log.error("wallet", "invalid_config")
		_backend = null
		return
	var server := OS.get_environment("PLAYTABLE_CASINO_URL")
	if not server.is_empty() and not OS.get_environment("PLAYTABLE_TOKEN").is_empty():
		_start_connection(server, false)
	use_profile("")
	GameEventBus.achievement_unlocked.connect(_on_achievement)
	GameEventBus.quest_completed.connect(_on_quest)


func _start_connection(server: String, automatic: bool) -> void:
	network = Connection.new()
	add_child(network)
	network.snapshot.connect(_synced)
	network.start(_backend, server, automatic)


## SaveManager é de perfil único. Testes abrem um diretório separado do perfil.
func use_profile(path: String) -> bool:
	if not is_available() or _busy:
		return false
	if not path.is_empty() and (not OS.has_feature("editor") or not path.begins_with("user://test_")
			or path.contains("..") or path.contains("\\")):
		return false
	_test_profile = not path.is_empty()
	_game = null
	_pending.clear()
	var dir := path if _test_profile else SaveManager.save_path + ".wallet"
	if network and not network.automatic:
		if _test_profile:
			return false
		dir += ".device-" + OS.get_environment("PLAYTABLE_TOKEN").sha256_text()
	_journal_ready = _backend.open_profile(ProjectSettings.globalize_path(dir))
	_refresh()
	return is_healthy()


func is_available() -> bool:
	return _backend != null


func is_healthy() -> bool:
	return is_available() and not _status.is_empty()


func balance() -> int:
	return int(_status.get("balance", 0))


func revision() -> int:
	return int(_status.get("revision", 0))


func is_unlocked() -> bool:
	return is_healthy() and _status.unlocked_at != null


func can_play() -> bool:
	return is_unlocked() and _status.notice_version == _config.notice


func accept_notice() -> bool:
	if _busy or not is_unlocked():
		return false
	if network:
		network.accept(_config.notice)
		return true
	var ok: bool = _backend.confirm_notice()
	_refresh()
	return ok and can_play()


func _refresh() -> void:
	if network and not network.automatic:
		network.fetch(0)
		return
	var snapshot: String = _backend.snapshot()
	_status = _decode(snapshot) if not snapshot.is_empty() else {}
	if _status.is_empty():
		Log.error("wallet", "profile_unavailable")
	elif not network and not _test_profile and can_play():
		# Uma instalação usa o mesmo diário de antes da atualização. Não há
		# login nem tráfego durante os clássicos. O lobby inicia a conexão.
		var server := OS.get_environment("PLAYTABLE_CASINO_URL")
		if not OS.has_feature("editor"):
			_start_connection(CASINO_SERVER, true)
		elif server.begins_with("http://127.0.0.1:"):
			_start_connection(server, true)
	changed.emit()


func _synced(status: Dictionary) -> void:
	var delta: int = status.earned - _status.get("earned", status.earned)
	var locked := not is_unlocked()
	_status = status
	changed.emit()
	if delta > 0:
		coins_earned.emit(delta, locked and is_unlocked())


## JSON do Godot lê números como float. A ponte só recebe inteiros dentro da
## faixa exata. Reconverte inclusive as fichas aninhadas antes de Repetir.
func _decode(raw: String) -> Variant:
	return _integers(JSON.parse_string(raw))


func _integers(value: Variant) -> Variant:
	if value is float:
		return int(value)
	if value is Dictionary:
		for k in value:
			value[k] = _integers(value[k])
	elif value is Array:
		for i in value.size():
			value[i] = _integers(value[i])
	return value


func _active(scene: Node) -> bool:
	return scene.is_inside_tree() and not scene.is_queued_for_deletion() and (
		_test_profile or (scene.get_parent() == get_tree().root and
		get_tree().current_scene in [null, scene]))


func begin_game(scene: Node) -> void:
	if not _journal_ready or _busy or not _active(scene):
		return
	var id := GameCatalog.id_from_scene_path(scene.scene_file_path)
	var def := GameCatalog.find_by_id(id)
	if def == null:
		# Cenas clássicas existentes ainda fora do menu público.
		if scene.scene_file_path not in ["res://games/copas/HeartsGame.tscn",
				"res://games/general/GeneralGame.tscn", "res://games/trilha/MorrisGame.tscn",
				"res://games/xadrez/ChessGame.tscn"]:
			return
	elif def.category == &"casino" or def.scene_path != scene.scene_file_path:
		return
	_game = weakref(scene)
	_pending.clear()
	_backend.start_match(id)


## Chamado só por BaseGame, antes que GamificationManager avance os recordes.
## Um evento avulso do barramento, reload ou abandono não abre uma partida.
func prepare_result(scene: Node, result: Dictionary) -> void:
	if _game == null or _game.get_ref() != scene or not _pending.is_empty() or not _active(scene):
		return
	if not result.get("win") is bool or result.get("assisted", false) or result.get("abandoned", false):
		_game = null
		return
	var id := GameCatalog.id_from_scene_path(scene.scene_file_path)
	var win: bool = result.win
	var score: Variant = result.get("score", 0)
	# As fichas locais do Poker e as penalidades de Copas não são pontos ganhos.
	if id in ["poker", "copas"]:
		score = 0
	var level: Variant = result.get("level", 0)
	var moves: Variant = result.get("moves", 0)
	var duration: Variant = result.get("time", 0)
	if not score is int or not level is int or not moves is int or not (duration is int or duration is float):
		_game = null
		return
	if score < 0 or score > 100000 or level < 0 or level > 100000 or moves < 0 or not is_finite(duration):
		_game = null
		return
	var prior: Dictionary = PlayerProfile.per_game.get(id, {})
	var high := int(prior.get("best_score", 0))
	var record: bool = high > 0 and score > high
	if win:
		record = record or (moves > 0 and moves < int(prior.get("best_moves", 0)))
		var seconds := roundi(duration)
		record = record or (seconds > 0 and seconds < int(prior.get("best_time", 0)))
	_pending = {"game": id, "win": win, "points": score, "stage": level,
		"record": record, "achievements": [], "objectives": []}


func _on_achievement(id: String) -> void:
	if not _pending.is_empty() and not AchievementEngine.definition(id).is_empty() \
			and id in PlayerProfile.unlocked_achievements:
		_pending.achievements.append(id)


func _on_quest(id: String) -> void:
	if not _pending.is_empty() and QuestEngine.quests.get(id, {}).get("completed", false):
		_pending.objectives.append(id)


func finish_result(scene: Node) -> void:
	if _game == null or _game.get_ref() != scene or _pending.is_empty() or not _active(scene):
		return
	var was_locked := not is_unlocked()
	var before := balance()
	_busy = true
	_game = null
	var ok: bool = _backend.end_match(JSON.stringify(_pending))
	_pending.clear()
	_refresh()
	_busy = false
	if ok and (not network or network.automatic):
		coins_earned.emit(balance() - before, was_locked and is_unlocked())
	elif not ok:
		Log.warn("wallet", "match_rejected")


func bet_options() -> Dictionary:
	return _config.get("bets", {}).duplicate()


func odds(game: String, stake: int, bets: Dictionary) -> Array:
	if not is_available():
		return []
	return _decode(_backend.odds(game, stake, JSON.stringify(bets)))


func game_config(game: String) -> Dictionary:
	return _config.get("games", {}).get(game, {}).duplicate(true)


func play_round(game: String, bets: Dictionary, picks: Array = []) -> Dictionary:
	var config := game_config(game)
	if _busy or not can_play() or config.is_empty() or game == "roleta_americana" \
			or (network and game == "dragon_tiger"):
		return {"error": "Locked"}
	for key in bets:
		if not key is String or not bets[key] is int or bets[key] < MIN_CHIP:
			return {"error": "Invalid"}
	for pick in picks:
		if not pick is int:
			return {"error": "Invalid"}
	var ticket := {"game": game, "revision": revision(), "bets": bets, "picks": picks,
		"rules_version": config.rules_version, "paytable_version": config.paytable_version,
		"request_id": Crypto.new().generate_random_bytes(16).hex_encode()}
	if network:
		return await network.play(ticket)
	_busy = true
	var receipt: Dictionary = _decode(_backend.play(JSON.stringify(ticket)))
	_refresh()
	_busy = false
	return receipt


func recent(game: String) -> Array:
	if not can_play():
		return []
	if network:
		return network.recent.get(game, [])
	return _decode(_backend.recent(game))


func spin(bets: Dictionary, expected_revision: int) -> Dictionary:
	if network or _busy or not can_play() or bets.is_empty() or bets.size() > _config.bets.size():
		return {}
	for id in bets:
		if not id is String or not _config.bets.has(id) or not bets[id] is int \
				or bets[id] < MIN_CHIP:
			return {}
	_busy = true
	var receipt: Dictionary = _decode(_backend.spin(JSON.stringify(bets), expected_revision))
	_refresh()
	_busy = false
	if receipt.has("error"):
		Log.warn("wallet", "spin_rejected", {"reason": receipt.error})
		return {}
	return receipt


func statistics() -> Dictionary:
	return _status.duplicate()


func history(offset: int = 0) -> Array:
	if network:
		return network.pages.get(offset, {}).get("history", [])
	return _decode(_backend.page(true, offset)) if can_play() else []


func transactions(offset: int = 0) -> Array:
	if network:
		return network.pages.get(offset, {}).get("transactions", [])
	return _decode(_backend.page(false, offset)) if is_healthy() else []


func spectator_pocket() -> String:
	return _backend.draw_empty() if can_play() and not network else ""


func spectator_deal() -> Dictionary:
	return _decode(_backend.spectator_deal()) if can_play() and not network else {}


func format_coins(value: int) -> String:
	var sep := "," if TranslationServer.get_locale().begins_with("en") else "."
	var digits := str(absi(value))
	var i := digits.length() - 3
	while i > 0:
		digits = digits.insert(i, sep)
		i -= 3
	return ("−" if value < 0 else "") + digits


func format_cents(value: int) -> String:
	var fraction := absi(value) % 100
	@warning_ignore("integer_division")
	var whole := format_coins(absi(value) / 100)
	if fraction:
		var sep := "." if TranslationServer.get_locale().begins_with("en") else ","
		whole += sep + "%02d" % fraction
	return ("−" if value < 0 else "") + whole


func format_balance() -> String:
	return format_cents(balance() * 100 + int(_status.get("fraction", 0)))


func preference(key: String) -> Variant:
	var fallback: Variant = DEFAULTS.get(key)
	var val: Variant = SaveManager.get_setting(key, fallback, SETTINGS_SECTION)
	if key == "volume" and (val is int or val is float):
		return clampi(int(val), 0, 100)
	return val if typeof(val) == typeof(fallback) else fallback


func set_preference(key: String, value: Variant) -> void:
	if not DEFAULTS.has(key) or typeof(value) != typeof(DEFAULTS[key]):
		return
	if key == "volume" and (value < 0 or value > 100):
		return
	SaveManager.set_setting(key, value, SETTINGS_SECTION)
	settings_changed.emit()


func animations_enabled() -> bool:
	return preference("animations") and not preference("reduced_motion") \
		and not AppSettings.reduced_motion() and not Quality3D.reduced_motion()


func show_colors() -> bool:
	return preference("colors")


func sound_enabled() -> bool:
	return preference("sound") and preference("volume") > 0 and AudioManager.sound_enabled


func play_effect(effect: String) -> void:
	if sound_enabled():
		AudioManager.play_sound(effect, linear_to_db(float(preference("volume")) / 100.0))


func vibrate() -> void:
	if preference("vibration"):
		JogosHaptics.vibrate("light")


func show_history(host: Node) -> void:
	if can_play():
		_panel(host, "rounds")


func show_rules(host: Node) -> void:
	if can_play():
		_panel(host, "rules")


func show_transactions(host: Node) -> void:
	if is_healthy():
		_panel(host, "transactions")


func show_settings(host: Node) -> void:
	if is_healthy():
		_panel(host, "settings")


func _panel(host: Node, mode: String) -> void:
	if host.has_node("CasinoPanel"):
		return
	var panel: CanvasLayer = load("res://core/telas/CasinoPanel.gd").new()
	panel.name = "CasinoPanel"
	host.add_child(panel)
	panel.open(mode)
