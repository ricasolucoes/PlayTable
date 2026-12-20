extends "res://shared/casino/CasinoGame.gd"

## Mesmo relógio da roleta. A tela só edita a seleção até o No más.
## Em rede, até os espectadores recebem o par sorteado pelo servidor.
const Roulette := preload("res://games/roleta_americana/RouletteGame.gd")
const CUTOFF := Roulette.CUTOFF
const DEAL_DURATION := 2000
const REVEAL := Roulette.LAND
const CYCLE := Roulette.CYCLE
enum Phase { SYNC, OPEN, CLOSED, RESULT }

var phase := Phase.OPEN
var _network := WalletService.network
var _origin := 0
var _room_id := 1
var _round := -1
var _seats := 1
var _receipt := {}
var _deal := {}
var _winners := []
var _rooms: Button
var _deadline: ProgressBar
var _motion := true


func _ready() -> void:
	_origin = Time.get_ticks_msec()
	if _network:
		phase = Phase.SYNC
		locked = true
	super._ready()
	if not board:
		set_process(false)
		return
	# O texto do resultado pode quebrar em duas linhas. Reservar esse espaço
	# antes da distribuição mantém o tamanho da mesa durante a virada.
	_message.custom_minimum_size.y = _message.get_line_height() * 2 + _message.get_theme_constant("line_spacing")
	_message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var past := WalletService.recent(game_id)
	if not past.is_empty():
		_last = past.front()
	if _network:
		_network.room_changed.connect(_sync)
		_network.join(0, game_id)
	else:
		for entry in past.slice(0, 4):
			_winners.append(entry.result.winner)
	_refresh()


func _exit_tree() -> void:
	if not board:
		return
	if _network:
		_network.leave()
	elif phase == Phase.OPEN and Time.get_ticks_msec() - _origin >= CUTOFF and not bets.is_empty():
		# O toque de saída pode chegar antes do primeiro quadro após o prazo.
		locked = true
		WalletService.play_round(game_id, bets)


func _build_primary(actions: HBoxContainer) -> void:
	_rooms = button("Tables", "", WalletService._panel.bind(self, "tables"))
	_rooms.add_theme_font_size_override("font_size", 25)
	actions.add_child(UIKit.expandir(_rooms))
	_deadline = UIKit.barra(CUTOFF, CUTOFF, Color("#98e4bd"), 8)
	_deadline.name = "Deadline"
	_tray.add_child(_deadline)
	_tray.move_child(_deadline, _message.get_index() + 1)


func _can_edit() -> bool:
	var now := Time.get_ticks_msec()
	return phase == Phase.OPEN and not locked and now - _origin < CUTOFF \
		and (not _network or now - _network.received_at <= 2400) and WalletService.can_play()


func _choose(amount: int) -> void:
	if _can_edit() and not has_node("CasinoPanel") and amount <= WalletService.balance() - _stake():
		_chip = amount
		_refresh()


func selection_changed() -> void:
	if _network:
		_network.select(bets)
	WalletService.play_effect("chip_drop")
	_refresh()


func _wallet_changed() -> void:
	# Em rede o saldo pode chegar antes de room_changed. A mensagem e a
	# faixa de vencedores só revelam o resultado no tempo da mesa.
	if phase == Phase.OPEN:
		_refresh()


func _conceal_result() -> bool:
	return result_pending()


func result_pending() -> bool:
	return phase == Phase.CLOSED or phase == Phase.SYNC or (phase == Phase.OPEN and not _deal.is_empty())


func _refresh() -> void:
	if not locked and _chip > WalletService.balance() - _stake():
		_chip = WalletService.MIN_CHIP
	var was_hidden := _history.disabled
	super._refresh()
	if was_hidden != _history.disabled and has_node("CasinoPanel"):
		get_node("CasinoPanel").refresh_history()
	_rooms.text = (tr("ROULETTE_ROOM") % [_room_id, _seats]) if _network else tr("ROULETTE_LOCAL")
	_rooms.accessibility_name = tr("DRAGON_TABLES") + " · " + _rooms.text
	_rooms.disabled = phase == Phase.SYNC
	_rooms.visible = not _other.visible
	_motion = WalletService.animations_enabled()
	_refresh_recent()
	_caption(maxi(0, Time.get_ticks_msec() - _origin))


func _layout() -> void:
	super._layout()
	_recent.custom_minimum_size.y = 2 * _recent.get_line_height() + _recent.get_theme_constant("line_spacing") if _wide else 0
	_recent.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_refresh_recent()


func _refresh_recent() -> void:
	var recent := PackedStringArray()
	var first := 1 if _network and not _deal.is_empty() and phase != Phase.RESULT else 0
	for winner: String in _winners.slice(first, first + 4):
		recent.append(tr("CARD_" + winner.to_upper()))
	if recent.is_empty() and phase == Phase.OPEN and bets.is_empty():
		_recent.text = tr("BACCARAT_HINT")
	elif _wide and recent.size() > 2:
		_recent.text = tr("CASINO_RECENT") % "   ·   ".join(recent.slice(0, 2))
		_recent.text += "\n" + "   ·   ".join(recent.slice(2))
	else:
		_recent.text = tr("CASINO_RECENT") % ("—" if recent.is_empty() else "   ·   ".join(recent))


func _caption(ms: int) -> void:
	# Manter o trilho também durante a reconexão e a exibição do resultado.
	if phase == Phase.OPEN:
		_deadline.value = CUTOFF - ms if _motion else CUTOFF - (ms / 1000) * 1000
	else:
		_deadline.value = 0
	var label := ""
	match phase:
		Phase.SYNC:
			label = tr("ROULETTE_SYNC")
		Phase.OPEN:
			label = tr("ROULETTE_CLOSING") % maxi(0, ceili((CUTOFF - ms) / 1000.0))
			if _network and _network.pending:
				label += " · " + tr("ROULETTE_SENDING")
		Phase.CLOSED:
			label = tr("ROULETTE_CLOSED")
		Phase.RESULT:
			if not _receipt.is_empty():
				label = UI.round_result(_receipt)
			elif not _deal.is_empty():
				label = UI.summary({"game": game_id, "result": _deal})
			else:
				label = tr("CASINO_REJECTED")
	if not WalletService.is_healthy():
		label = tr("CASINO_INTEGRITY")
	_message.visible = true
	if label != _message.text:
		_message.text = label
		_deadline.accessibility_name = label


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if phase == Phase.SYNC:
		return
	if _network and now - _network.received_at > 2400:
		_lost()
		return
	_tick(maxi(now - _origin, 0))


func _tick(ms: int) -> void:
	# Na mesa online, deixar os versos em repouso por mais que a janela
	# de atualização do relógio (2,4 s), inclusive em aparelhos lentos.
	var landing := CUTOFF - (3000 if _network else 1000)
	var start := landing - DEAL_DURATION
	if phase == Phase.OPEN and ms >= start:
		var travel := minf(1.0, inverse_lerp(start, landing, ms)) if _motion else 1.0
		board.render_deal({}, 0.0, travel)
	if phase == Phase.OPEN and ms >= CUTOFF:
		phase = Phase.CLOSED
		locked = true
		if not _network:
			if bets.is_empty():
				_deal = WalletService.spectator_deal()
			else:
				var receipt := await WalletService.play_round(game_id, bets)
				if not receipt.has("error"):
					_receipt = receipt
					_deal = receipt.result
		_refresh()
	if phase == Phase.CLOSED:
		if ms >= REVEAL and (not _network or not _deal.is_empty()):
			phase = Phase.RESULT
			board.render_deal(_deal, 1.0)
			if not _receipt.is_empty():
				_last = _receipt
				WalletService.vibrate()
			if not _network and not _deal.is_empty():
				_winners.push_front(_deal.winner)
				_winners.resize(mini(4, _winners.size()))
			_refresh()
		elif _motion and not _deal.is_empty():
			board.render_deal(_deal, inverse_lerp(CUTOFF, REVEAL, ms))
	if ms >= CYCLE and not _network:
		_origin += ms - ms % CYCLE
		_reset_round()
		_refresh()
		_tick(ms % CYCLE)
		return
	_caption(ms)


func _reset_round() -> void:
	phase = Phase.OPEN
	locked = false
	bets = {}
	_placements.clear()
	_receipt = {}
	_deal = {}
	board.render_deal({}, 0.0, 0.0)


func _lost() -> void:
	phase = Phase.SYNC
	locked = true
	_refresh()


func _sync() -> void:
	var room := _network.room
	if room.get("game") != game_id:
		_lost()
		return
	_origin = _network.received_at - room.ms
	if _round != room.round or _room_id != room.id or phase == Phase.SYNC:
		_round = room.round
		_room_id = room.id
		_reset_round()
	for row in room.tables:
		if row[0] == _room_id:
			_seats = row[1]
	if not _network.pending and bets != room.bets:
		bets = room.bets.duplicate()
		_placements.clear()
		if not bets.is_empty():
			_placements.append({})
	if room.deal != null:
		_deal = room.deal
	var past := WalletService.recent(game_id)
	if not past.is_empty():
		_last = past.front()
		if _last.get("table_round") == "%d:%d" % [_room_id, _round]:
			_receipt = _last
	_winners = room.recent
	_tick(maxi(0, Time.get_ticks_msec() - _origin))
	_refresh()


func rules() -> Array[String]:
	var lines := super.rules()
	lines.push_front(tr("DRAGON_TABLE_RULE"))
	return lines
