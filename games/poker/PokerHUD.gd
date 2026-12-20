extends Control

## Controles da mesa e consulta de prêmios. A mão continua no mundo 3D.
signal stake_selected(amount: int)

const Chips := preload("res://games/roleta_americana/RouletteTable.gd")
const UI := preload("res://core/telas/CasinoUI.gd")
const PRESETS := {5: Color("ae2c2d"), 10: Color("20518b"), 25: Color("187258"), 50: Color("512577"), 100: Color("231d26")}
const GOLD := Color("ffda88")
const CREAM := Color("fff6db")
const DARK := Color("22151a")

@onready var prizes: Button = $Prizes
@onready var title: Label = $HandName
@onready var status: Label = $Status
@onready var bet: Label = $Controls/Bet
@onready var hold: Button = $Controls/BtnHold

var markers: Array[Label] = []
var table_button := UIKit.botao("")
var sheet := ColorRect.new()
var _panel := PanelContainer.new()
var _heading: Label
var _close: Button
var _chips := UIKit.hbox(4)
var _stake := 0
var _rows := {}


func _ready() -> void:
	table_button.name = "HoldemButton"
	table_button.text = tr("HE_TITLE") + "\n" + tr("HE_TABLE")
	table_button.custom_minimum_size = Vector2(218, 88)
	_style_button(table_button)
	table_button.add_theme_font_size_override("font_size", 26)
	table_button.add_theme_color_override("font_color", GOLD)
	add_child(table_button)
	_style_button($Controls/BtnAction, true)
	for button in [$Controls/BtnBetMinus, $Controls/BtnBetPlus, hold, prizes]:
		_style_button(button)
	hold.add_theme_font_size_override("font_size", 26)
	bet.add_theme_color_override("font_color", GOLD)
	for label in [title, status]:
		label.add_theme_color_override("font_color", GOLD if label == title else CREAM)
		label.add_theme_color_override("font_outline_color", Color("061d19"))
		label.add_theme_constant_override("outline_size", 6)
	for i in 5:
		var marker := UIKit.rotulo(tr("POKER_HOLD_MARK"), 26, DARK)
		marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		marker.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		marker.mouse_filter = MOUSE_FILTER_IGNORE
		marker.add_theme_stylebox_override("normal", _plate(GOLD, CREAM, 10))
		marker.add_theme_constant_override("shadow_offset_y", 0)
		marker.hide()
		add_child(marker)
		markers.append(marker)
	_build_chips()
	_build_sheet()


func style_chrome(bar: GameTopBar) -> void:
	# Na sala já há uma faixa escura, sem o véu sobre o rosto da crupiê.
	bar.get_node("Veu").hide()
	var line := bar.get_node("Linha") as HBoxContainer
	line.add_theme_constant_override("separation", 10)
	prizes.reparent(line, false)
	line.move_child(prizes, line.get_child_count() - 2)
	bar.get_node("Linha/BtnBack").custom_minimum_size.x = 126
	for button in [bar.get_node("Linha/BtnBack"), bar.get_node("Linha/BtnRules")]:
		_style_button(button)
	var name_label := bar.get_node("Linha/Titulo") as Label
	name_label.add_theme_color_override("font_color", GOLD)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.show.call_deferred()


func _build_chips() -> void:
	_chips.name = "Stakes"
	_chips.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(_chips)
	for amount in PRESETS:
		var chip := UIKit.botao("")
		chip.name = "Chip%d" % amount
		chip.accessibility_name = "%d %s" % [amount, tr("SCORE_CHIPS")]
		chip.custom_minimum_size = Vector2.ONE * UIKit.TOQUE_MIN
		for state in ["normal", "pressed", "hover", "disabled", "focus"]:
			chip.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		chip.draw.connect(_draw_chip.bind(chip, amount))
		UI.connect_action(chip, stake_selected.emit.bind(amount))
		_chips.add_child(chip)


func set_stake(amount: int, available: int, can_bet: bool) -> void:
	_stake = amount
	bet.text = "%s\n%d" % [tr("SCORE_BET").capitalize(), amount]
	for i in PRESETS.size():
		var chip := _chips.get_child(i) as Button
		var value: int = PRESETS.keys()[i]
		chip.disabled = not can_bet or value > available
		chip.modulate.a = 1.0 if not chip.disabled or value == amount else 0.45
		chip.queue_redraw()


func _draw_chip(chip: Button, amount: int) -> void:
	var selected := _stake == amount
	var center := chip.size * 0.5
	if selected:
		center.y -= 5
	Chips.draw_chip(chip, center, 44 if selected else 38, PRESETS[amount], str(amount), selected)


static func _plate(fill: Color, rim: Color, radius := 16) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = rim
	style.set_border_width_all(2)
	style.set_corner_radius_all(radius)
	style.shadow_color = Color(0, 0, 0, 0.42)
	style.shadow_size = 5
	style.shadow_offset = Vector2(0, 3)
	return style


static func _style_button(button: Button, primary := false) -> void:
	var normal := _plate(Color("f6bc52") if primary else Color("27181bef"),
		GOLD if primary else Color("a57946"), 20)
	normal.border_width_bottom = 5
	normal.content_margin_left = 9
	normal.content_margin_right = 9
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = normal.bg_color.lightened(0.10)
	hover.border_color = CREAM
	var down := normal.duplicate() as StyleBoxFlat
	down.bg_color = normal.bg_color.darkened(0.17)
	down.border_width_bottom = 2
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("focus", hover)
	button.add_theme_stylebox_override("pressed", down)
	button.add_theme_stylebox_override("disabled", _plate(Color("241e20"), Color("4d4132")))
	for state in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color"]:
		button.add_theme_color_override(state, DARK if primary else CREAM)
	button.add_theme_color_override("font_disabled_color", Color("b2a696"))
	button.add_theme_font_size_override("font_size", 32 if primary else 28)


## Em paisagem, use o espaço ao lado dos controles para as fichas.
## O ajuste de cinco em cinco continua disponível em qualquer proporção.
func arrange(metrics: MobileHudMetrics, tray_end: float) -> Vector2:
	var area := metrics.content_rect
	table_button.position = area.position + Vector2(16, 14)
	var center := area.get_center().x
	var wide := area.size.x >= 1180
	var tall := area.end.y - tray_end >= 490
	var foot := area.end.y - area.size.y * 0.075
	var parent: Control = $Controls if wide else self
	if _chips.get_parent() != parent:
		_chips.reparent(parent, false)
		if wide:
			parent.move_child(_chips, 0)
	_chips.visible = tall or wide
	if tall and not wide:
		_chips.size = Vector2(area.size.x, 94)
		_chips.position = Vector2(area.position.x, foot - 100)
		foot = _chips.position.y - 4
	title.add_theme_font_size_override("font_size", 36 if tall else 30)
	var extra := maxf(0, foot - tray_end - 430) * 0.34
	title.position = Vector2(area.position.x, tray_end + 2 + extra)
	title.size = Vector2(area.size.x, 60 if tall else 46)
	var status_h := 76.0 if tall else 48.0
	status.position = Vector2(area.position.x + 12, foot - status_h - extra)
	status.size = Vector2(area.size.x - 24, status_h)
	var panel_size := Vector2(minf(660, area.size.x - 32), minf(782, metrics.viewport_size.y - metrics.safe_insets.y - metrics.safe_insets.w - 32))
	_panel.position = Vector2(center, (metrics.viewport_size.y + metrics.safe_insets.y - metrics.safe_insets.w) * 0.5) - panel_size * 0.5
	_panel.size = panel_size
	return Vector2(title.get_rect().end.y + 6, status.position.y - 32)


func project_markers(camera: Camera3D, slots: Array[Card3D]) -> void:
	for i in slots.size():
		var point := camera.unproject_position(slots[i].global_position + Vector3.BACK * Tokens3D.CARD_LENGTH * 0.5)
		var half := camera.unproject_position(slots[i].global_position + Vector3.RIGHT * 0.33)
		var marker := markers[i]
		var width := clampf(absf(half.x - camera.unproject_position(slots[i].global_position).x) * 1.9, 84, 152)
		marker.size = Vector2(width, 38)
		marker.position = point - Vector2(width * 0.5, 14)


func _build_sheet() -> void:
	sheet.name = "PayTable"
	sheet.color = Color(0.015, 0.009, 0.018, 0.76)
	sheet.z_index = 5
	sheet.set_meta("allow_overlay", true)
	sheet.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	sheet.hide()
	var layer := CanvasLayer.new()
	layer.layer = RulesPanel.CAMADA + 1
	add_child(layer)
	layer.add_child(sheet)
	sheet.gui_input.connect(_on_backdrop)
	sheet.add_child(_panel)
	var style := _plate(Color("11211e"), Color("c5954a"), 26)
	style.set_content_margin_all(24)
	_panel.add_theme_stylebox_override("panel", style)
	var content := UIKit.vbox(12)
	_panel.add_child(content)
	_heading = UIKit.rotulo("", 34, GOLD)
	_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(_heading)
	var info := UIKit.rotulo(tr("POKER_RETURN"), 26, CREAM)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(info)
	var scroll := UIKit.rolagem()
	content.add_child(scroll)
	var list := UIKit.vbox(4)
	list.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(list)
	for key in PokerEvaluator.PAYOUTS:
		var row := UIKit.hbox(12)
		row.custom_minimum_size.y = 54
		list.add_child(row)
		var hand := UIKit.rotulo(tr(key), 26, CREAM)
		row.add_child(UIKit.expandir(hand))
		row.add_child(UIKit.rotulo("%d×" % PokerEvaluator.PAYOUTS[key], 26, Color("bddacc")))
		var value := UIKit.rotulo("", 28, GOLD)
		value.custom_minimum_size.x = 125
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(value)
		_rows[key] = row
	_close = UIKit.botao(tr("FILTER_CLOSE"))
	_style_button(_close, true)
	UI.connect_action(_close, close_prizes)
	content.add_child(_close)


func _on_backdrop(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		close_prizes()


func show_prizes(stake: int, current_hand: String) -> void:
	_heading.text = "%s   ·   %d %s" % [tr("POKER_PAYOUT_TABLE"), stake, tr("SCORE_CHIPS")]
	for key in _rows:
		var row: HBoxContainer = _rows[key]
		var active: bool = key == current_hand
		row.get_child(0).text = ("›  " if active else "") + tr(key)
		row.get_child(0).add_theme_color_override("font_color", GOLD if active else CREAM)
		row.get_child(2).text = str(stake * int(PokerEvaluator.PAYOUTS[key]))
	sheet.show()
	_close.grab_focus()


func close_prizes() -> void:
	sheet.hide()
	prizes.grab_focus()
