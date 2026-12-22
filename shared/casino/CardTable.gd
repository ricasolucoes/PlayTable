extends Control

## O feltro de Baccarat e Dragão x Tigre: as duas mãos em cima, as áreas de
## aposta desenhadas embaixo. A seleção pertence à tela compartilhada, inclusive
## ao desfazer ou repetir. A distribuição pode anteceder o resultado.
const Stage := preload("res://shared/casino/CardStage.gd")
const Art := preload("res://shared/casino/TableArt.gd")
const Flight := preload("res://shared/casino/ChipFlight.gd")
const COLORS := {
	"player": Color("#1c5fa6"), "banker": Color("#a32a40"), "tie": Color("#0f7a52"),
	"dragon": Color("#a62c3a"), "tiger": Color("#1f62a0"),
}
const GAP := 8.0
## Tempo de cada etapa do acerto: a casa recolhe, paga e a pessoa recebe.
const PAY_AT := 0.30
const COLLECT_AT := 0.95


## Últimos vencedores, do mais recente para o mais antigo. A letra ou a figura
## acompanha a cor: o histórico não depende só dela.
class Beads extends Control:
	const COUNT := 5
	const PITCH := 42.0
	var winners := []
	var icons := {}

	func _init() -> void:
		name = "Beads"
		mouse_filter = MOUSE_FILTER_IGNORE
		size.y = 88

	func show_winners(ids: Array) -> void:
		winners = ids.slice(0, COUNT)
		size.x = maxf(140.0, PITCH * winners.size() + 20.0)
		queue_redraw()

	func _draw() -> void:
		draw_style_box(TableStyle.plate(), Rect2(Vector2.ZERO, size))
		var font := get_theme_default_font()
		draw_string(font, Vector2(0, 32), tr("CASINO_RECENT").get_slice("•", 0).strip_edges(),
			HORIZONTAL_ALIGNMENT_CENTER, size.x, 26, TableStyle.MUTED)
		var left := (size.x - PITCH * winners.size()) * 0.5
		for i in winners.size():
			var id: String = winners[i]
			var center := Vector2(left + PITCH * (i + 0.5), 62)
			var fill: Color = COLORS[id] if WalletService.show_colors() else Color("3a3034")
			draw_circle(center, 18, TableStyle.CREAM if i == 0 else TableStyle.BRASS, true, -1, true)
			draw_circle(center, 16, fill, true, -1, true)
			if icons.has(id):
				draw_texture_rect(icons[id], Rect2(center - Vector2.ONE * 15, Vector2.ONE * 30), false)
				continue
			var letter := "=" if id == "tie" else tr("CARD_" + id.to_upper()).left(1)
			draw_string(font, center + Vector2(-18, (font.get_ascent(26) - font.get_descent(26)) * 0.5),
				letter, HORIZONTAL_ALIGNMENT_CENTER, 36, 26, Color.WHITE)


var _host: Control
var _baccarat: bool
var _stage: Stage
var _beads := Beads.new()
var _flights: Flight
var _positions := {}
var _config: Dictionary
var _winner := ""
var _target := ""
var _dealing := false

## Centavos devolvidos por moeda, por aposta e por vencedor. Sai das mesmas
## tabelas que a ajuda mostra.
var _returns := {}
## Centavos em cada área durante o acerto. Fora dele valem as apostas da tela.
var _felt := {}
var _air := {}
var _settling := false
var _settlement: Tween

var _crown := 0.0
var _floor := 0.0


func setup(host: Control, config: Dictionary) -> void:
	_host = host
	_config = config
	_baccarat = host.game_id == "baccarat"
	name = "CardTable"
	size_flags_vertical = SIZE_EXPAND_FILL
	custom_minimum_size.y = 470
	mouse_filter = MOUSE_FILTER_PASS
	host._drag.preview_above = true
	host._drag.moved.connect(_drag_moved)
	host._drag.canceled.connect(_set_target.bind(""))
	host._drag.dropped.connect(_set_target.bind("").unbind(2))
	_stage = Stage.new()
	_stage.name = "Hands"
	add_child(_stage)
	_stage.setup(_baccarat)
	add_child(_beads)
	_beads.hide()
	for id: String in (["player", "tie", "banker"] if _baccarat else ["dragon", "tie", "tiger"]):
		var b: Button = host.button("Bet_" + id, "", host.place.bind(id))
		add_child(b)
		for state in ["normal", "disabled", "hover", "pressed", "hover_pressed", "focus"]:
			b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		b.draw.connect(_draw_bet.bind(b, id))
		_positions[id] = b
		if not _baccarat and id != "tie":
			_beads.icons[id] = load("res://shared/casino/art/%s.png" % id)
	for section: Dictionary in WalletService.odds(host.game_id, 1, {}):
		var row := {}
		for outcome: Dictionary in section.rows:
			row[outcome.event] = int(outcome.cents)
		_returns[section.id] = row
	_flights = Flight.new()
	host.add_child(_flights)
	resized.connect(_layout)


## A tela mede o salão pintado e diz onde o feltro começa e acaba.
func set_frame(dealer_side: float, crown: float, bottom: float) -> void:
	if _stage.dealer_side == dealer_side and _crown == crown and _floor == bottom:
		return
	_stage.dealer_side = dealer_side
	_crown = crown
	_floor = bottom
	_layout()


func _layout() -> void:
	if size.x < 120 or size.y < 200:
		return
	var bottom := minf(_floor, size.y) if _floor > 0.0 else size.y
	var felt := bottom - _crown
	var bets := clampf(felt * 0.39, 120.0, 260.0)
	var hands := felt - bets - GAP
	_stage.crown = _crown
	_stage.position = Vector2.ZERO
	_stage.size = Vector2(size.x, _crown + hands)
	_stage._layout()
	_stage.queue_redraw()
	var ids := _positions.keys()
	var width := floorf((size.x - GAP * (ids.size() - 1)) / ids.size())
	for i in ids.size():
		var b: Button = _positions[ids[i]]
		b.position = Vector2(i * (width + GAP), bottom - bets).round()
		b.size = Vector2(width, bets)
		b.queue_redraw()
	_flights.radius = _spot(_positions[ids[0]].size)[1]
	# O histórico fica no salão, ao lado da crupiê. Se as placas das mãos
	# subiram para lá, ele vai para o alto.
	_beads.position = Vector2(0, 4.0 if _stage.labels_up() else maxf(4.0, _stage.dealer_side * 0.94 - _beads.size.y))
	_refresh_beads()


func hint() -> String:
	if not _baccarat:
		return ""
	return tr("POKER_DEALING" if _dealing else "BACCARAT_HINT")


func show_recent(winners: Array) -> void:
	_beads.show_winners(winners)
	var names := PackedStringArray()
	for id: String in _beads.winners:
		names.append(tr("CARD_" + id.to_upper()))
	_beads.accessibility_name = tr("CASINO_RECENT") % " · ".join(names)
	_refresh_beads()


func _refresh_beads() -> void:
	var room := size.x * 0.5 - _stage.dealer_side * 0.34
	var tall := _stage.dealer_side - (Stage.LABEL if _stage.labels_up() else 0.0)
	_beads.visible = not _beads.winners.is_empty() and _beads.size.x <= room and _beads.size.y <= tall


func format_results(recent: Label, message: Label, summaries: PackedStringArray, _last: Dictionary) -> void:
	recent.hide()
	split_result(message, summaries)
	var winners := []
	for receipt: Dictionary in WalletService.recent(_host.game_id).slice(0, Beads.COUNT):
		winners.append(receipt.result.winner)
	show_recent(winners)


## O placar na primeira linha da placa, os valores na segunda.
static func split_result(message: Label, summaries: PackedStringArray) -> void:
	if not summaries.is_empty() and message.text.begins_with(summaries[0] + "  •  "):
		message.text = summaries[0] + "\n" + message.text.substr(summaries[0].length() + 5)


func begin_selection() -> void:
	if not _winner.is_empty() or _settling:
		_end_settlement()
		_winner = ""
		_stage.clear(WalletService.animations_enabled())


## Fim da rodada na mesa contínua.
func clear_table() -> void:
	_end_settlement()
	_winner = ""
	_stage.render_deal({}, 0.0, 0.0)
	refresh()


func _drag_moved(_amount: int, point: Vector2) -> void:
	_set_target(bet_at(point))
	if _target != "":
		var preview: Control = _host._drag._preview
		preview.global_position.y = _positions[_target].global_position.y - preview.size.y - 12


func _set_target(id: String) -> void:
	if _target != id:
		_target = id
		refresh()


func bet_at(point: Vector2) -> String:
	for id: String in _positions:
		var button: Button = _positions[id]
		if not button.disabled and button.get_global_rect().has_point(point):
			return id
	return ""


func _odds(id: String) -> String:
	var percent: int = _config.returns_percent[id] - 100
	@warning_ignore("integer_division")
	var value := str(percent / 100)
	if percent % 100:
		var separator := "." if TranslationServer.get_locale().begins_with("en") else ","
		value += separator + "%02d" % (percent % 100)
	return value + ":1"


## O que está escrito na área. Em Dragão x Tigre o empate devolve metade, e a
## regra precisa estar à vista de quem aposta.
func _terms(id: String) -> String:
	if _baccarat or id == "tie":
		return _odds(id)
	return "%s  ·  %s %d%%" % [_odds(id), tr("CARD_TIE"), _returns[id].tie]


## Lugar da ficha na área: centro e raio.
func _spot(extent: Vector2) -> Array:
	if extent.y >= 168.0:
		var radius := clampf(extent.y * 0.19, 34.0, 46.0)
		return [Vector2(extent.x * 0.5, extent.y - radius - 28.0), radius]
	return [Vector2(extent.x - 56.0, extent.y * 0.5 + 4.0), 38.0]


func spot_point(id: String) -> Vector2:
	var button: Button = _positions[id]
	return button.get_global_transform() * (_spot(button.size)[0] as Vector2)


func _shown_cents(id: String) -> int:
	if _settling:
		return _felt.get(id, 0)
	return maxi(0, int(_host.bets.get(id, 0)) * 100 - int(_air.get(id, 0)))


## As três áreas formam uma faixa só, curva como a borda da mesa.
func _outline(button: Button, inset: float) -> PackedVector2Array:
	var bow := minf(16.0, button.size.y * 0.1)
	var points := PackedVector2Array()
	for edge in 2:
		for i in 9:
			var x := lerpf(inset, button.size.x - inset, (i if edge == 0 else 8 - i) / 8.0)
			var u := (button.position.x + x) / size.x * 2.0 - 1.0
			var y := bow * (1.0 - u * u)
			points.append(Vector2(x, y + inset if edge == 0 else button.size.y - bow + y - inset))
	points.append(points[0])
	return points


func _draw_bet(button: Button, id: String) -> void:
	# O botão pode desenhar antes da primeira medida da mesa.
	if button.size.x < 100.0 or button.size.y < 100.0:
		return
	var amount: int = _host.bets.get(id, 0)
	var won := id == _winner
	var color: Color = COLORS[id] if WalletService.show_colors() else Color("4a4046")
	var target := _target == id
	if target or won:
		color = color.lightened(0.16)
	elif button.is_hovered() and not button.disabled:
		color = color.lightened(0.07)
	var points := _outline(button, 2.0)
	button.draw_colored_polygon(points.slice(0, -1), Color(color, 0.90 if won or target else 0.80))
	var line := TableStyle.CREAM if target else (TableStyle.GOLD if won or amount else Color("e9dcae"))
	button.draw_polyline(points, line, 6.0 if won or target else (4.0 if amount else 2.5), true)
	if button.has_focus(true):
		button.draw_polyline(_outline(button, 9.0), Color.WHITE, 2.0, true)

	var tall := button.size.y >= 168.0
	var text := tr("CARD_" + id.to_upper())
	if won:
		text = "✓ " + text
	var spot := _spot(button.size)
	var center: Vector2 = spot[0]
	var radius: float = spot[1]
	if tall:
		var top := 16.0
		_print(button, text, Vector2(button.size.x * 0.5, top + 28.0), button.size.x - 16.0, 32, Color.WHITE)
		_print(button, _terms(id), Vector2(button.size.x * 0.5, top + 61.0), button.size.x - 14.0, 26, TableStyle.GOLD)
	else:
		# Em área baixa a ficha fica à direita e o texto em linhas ao lado.
		var lines := PackedStringArray([text]) + _terms(id).split("  ·  ")
		var room := center.x - radius - 14.0
		for i in lines.size():
			_print(button, lines[i], Vector2(room * 0.5 + 8.0, center.y + (i - (lines.size() - 1) * 0.5) * 33.0),
				room, 30 if i == 0 else 26, TableStyle.GOLD if i else Color.WHITE)
	button.draw_circle(center, radius + 5.0, Color("001a1448"), true, -1, true)
	button.draw_circle(center, radius + 5.0, Color("f3e6bc80"), false, 2.0, true)
	var cents := _shown_cents(id)
	if cents > 0:
		Art.draw_pile(button, center + Vector2(0, 4), radius, cents)


func _print(canvas: Control, text: String, center: Vector2, width: float, px: int, color: Color) -> void:
	var font := get_theme_default_font()
	var needed := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	if needed > width:
		px = floori(px * width / needed)
	var at := center + Vector2(-width * 0.5, (font.get_ascent(px) - font.get_descent(px)) * 0.5)
	canvas.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, width + 1, px, 5, Color(0, 0, 0, 0.5))
	canvas.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, width + 1, px, color)


func refresh() -> void:
	for id: String in _positions:
		var b: Button = _positions[id]
		b.disabled = _host.locked
		b.accessibility_name = "%s · %s · %s" % [tr("CARD_" + id.to_upper()), _odds(id),
			tr("ROULETTE_CHIP") % WalletService.format_coins(_host.bets.get(id, 0))]
		b.tooltip_text = b.accessibility_name
		b.queue_redraw()


## Mostra de onde a ficha veio ou para onde voltou depois de uma edição. Quem
## arrastou a ficha já a deixou no lugar.
func chips_moved(before: Dictionary, thrown: bool) -> void:
	if not thrown or not WalletService.animations_enabled():
		return
	for id: String in _positions:
		var change: int = (int(_host.bets.get(id, 0)) - int(before.get(id, 0))) * 100
		if change > 0:
			_air[id] = int(_air.get(id, 0)) + change
			_flights.send(change, _host.chip_point(), spot_point(id), 0.0, _chip_landed.bind(id, change))
		elif change < 0:
			_flights.send(-change, spot_point(id), _host.chip_point())
	refresh()


func _chip_landed(id: String, cents: int) -> void:
	_air[id] = maxi(0, int(_air.get(id, 0)) - cents)
	_positions[id].queue_redraw()


func present(receipt: Dictionary, motion: bool) -> void:
	_end_settlement()
	_winner = ""
	_dealing = true
	_host.show_status()
	refresh()
	var scroll := get_parent() as ScrollContainer
	if scroll:
		scroll.ensure_control_visible(_stage)
	await _stage.present(receipt.result, motion)
	_dealing = false
	settle(receipt, motion)


## Recolhe o que perdeu, paga o que ganhou e devolve à pilha da pessoa. Os
## valores já foram lançados pela carteira.
func settle(receipt: Dictionary, motion: bool) -> void:
	_end_settlement()
	_winner = receipt.result.winner
	_settling = true
	if not motion:
		refresh()
		return
	var tray := _stage.tray_point()
	for id: String in receipt.bets:
		var staked := int(receipt.bets[id]) * 100
		var back: int = int(receipt.bets[id]) * int(_returns[id][_winner])
		_felt[id] = mini(staked, back)
		if back < staked:
			_flights.send(staked - back, spot_point(id), tray)
		elif back > staked:
			_flights.send(back - staked, tray, spot_point(id), PAY_AT, _add_to_felt.bind(id, back - staked))
	_settlement = create_tween()
	_settlement.tween_interval(COLLECT_AT)
	_settlement.tween_callback(_collect)
	refresh()


func _add_to_felt(id: String, cents: int) -> void:
	_felt[id] = int(_felt.get(id, 0)) + cents
	WalletService.play_effect("chip_drop")
	_positions[id].queue_redraw()


func _collect() -> void:
	for id: String in _felt:
		if _felt[id] > 0:
			_flights.send(_felt[id], spot_point(id), _host.chip_point())
	_felt.clear()
	refresh()


func _end_settlement() -> void:
	if _settlement:
		_settlement.kill()
		_settlement = null
	_flights.clear()
	_felt.clear()
	_air.clear()
	_settling = false


func render_deal(result: Dictionary, progress: float, travel: float = 1.0) -> void:
	var winner: String = result.winner if progress >= 1.0 and not result.is_empty() else ""
	_stage.render_deal(result, progress, travel)
	if _winner != winner:
		_winner = winner
		refresh()


## Na mesa contínua o relógio da rodada também recolhe as cartas.
func sweep(amount: float) -> void:
	_stage.sweep(amount)


func _gui_input(event: InputEvent) -> void:
	var pressed: bool = (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed
	if _dealing and pressed:
		_stage.finish()


func rules() -> Array[String]:
	var lines: Array[String] = [tr("CARD_DECK")]
	if _baccarat:
		lines.append(tr("BACCARAT_HAND"))
		lines.append(tr("BACCARAT_DRAW"))
		lines.append("0–2  →  0–9\n3  →  0–7, 9\n4  →  2–7\n5  →  4–7\n6  →  6–7\n7  →  —")
		lines.append(tr("BACCARAT_PAID"))
		lines.append(tr("BACCARAT_NOTE"))
	else:
		lines.append(tr("DRAGON_HAND"))
		lines.append(tr("DRAGON_NOTE"))
	return lines
