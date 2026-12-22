extends "res://shared/casino/CasinoGame.gd"

## Mesmo relógio da roleta. A tela só edita a seleção até o No más.
## Em rede, até os espectadores recebem o par sorteado pelo servidor.
const Roulette := preload("res://games/roleta_americana/RouletteGame.gd")
const CUTOFF := Roulette.CUTOFF
const DEAL_DURATION := 2000
const REVEAL := Roulette.LAND
const CYCLE := Roulette.CYCLE
## Fim do ciclo em que a crupiê recolhe as cartas.
const SWEEP := 350
const RECENT := 5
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
	var past := WalletService.recent(game_id)
	if not past.is_empty():
		_last = past.front()
	if _network:
		_network.room_changed.connect(_sync)
		_network.join(0, game_id)
	else:
		for entry in past.slice(0, RECENT):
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
	_rooms.add_theme_font_size_override("font_size", 26)
	actions.add_child(UIKit.expandir(_rooms))
	_deadline = UIKit.barra(CUTOFF, CUTOFF, Color("#98e4bd"), 8)
	_deadline.name = "Deadline"
	_tray.add_child(_deadline)
	_tray.move_child(_deadline, _status.get_index() + 1)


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


func _refresh_recent() -> void:
	# O servidor já lista a rodada em curso. Ela só entra depois da virada.
	var first := 1 if _network and not _deal.is_empty() and phase != Phase.RESULT else 0
	_recent.hide()
	board.show_recent(_winners.slice(first, first + RECENT))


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
			elif bets.is_empty() and not _low.visible:
				label = tr("BACCARAT_HINT") + "\n" + label
		Phase.CLOSED:
			label = tr("ROULETTE_CLOSED")
		Phase.RESULT:
			if not _receipt.is_empty():
				var summary := UI.summary(_receipt)
				label = UI.round_result(_receipt).replace(summary + "  •  ", summary + "\n")
			elif not _deal.is_empty():
				label = UI.summary({"game": game_id, "result": _deal})
			else:
				label = tr("CASINO_REJECTED")
	if not WalletService.is_healthy():
		label = tr("CASINO_INTEGRITY")
	_message.visible = true
	if label != _message.text:
		_message.text = label
		show_status()
		_deadline.accessibility_name = label


## O resultado ocupa duas linhas e a aposta, uma. Reservar as duas desde o
## começo deixa a mesa parada enquanto as cartas viram.
func _layout() -> void:
	super._layout()
	if _status == null or _message == null:
		return
	var lines := _message.get_line_height() * 2 + _message.get_theme_constant("line_spacing") \
		+ _message.get_theme_stylebox("normal").get_minimum_size().y
	_status.custom_minimum_size.y = maxf(_status.custom_minimum_size.y, lines)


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
				board.settle(_receipt, _motion)
				WalletService.vibrate()
			if not _network and not _deal.is_empty():
				_winners.push_front(_deal.winner)
				_winners.resize(mini(RECENT, _winners.size()))
			_refresh()
		elif _motion and not _deal.is_empty():
			board.render_deal(_deal, inverse_lerp(CUTOFF, REVEAL, ms))
	elif phase == Phase.RESULT and _motion and ms > CYCLE - SWEEP:
		board.sweep(clampf(inverse_lerp(CYCLE - SWEEP, CYCLE, ms), 0.0, 1.0))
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
	board.clear_table()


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
