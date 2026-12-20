extends CanvasLayer

## A seleção só altera a partida ao confirmar. Abrir e cancelar mantém
## intactos o histórico, o lado e o nível do jogador.
signal start_requested(level: int, side: int)

var _box: VBoxContainer
var _level := 0
var _side := ChessRules.WHITE
var _level_label: Label
var _levels: Array[Button] = []
var _sides: Dictionary = {}
var showing_history := false


func _ready() -> void:
	layer = 72
	set_meta("allow_overlay", true)
	hide()


func _open(title: String) -> void:
	for old in get_children():
		old.queue_free()
	var veil := ColorRect.new()
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.color = Color(0.01, 0.02, 0.04, 0.72)
	add_child(veil)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.add_child(center)
	var card := UIKit.cartao()
	card.custom_minimum_size.x = 568
	center.add_child(card)
	_box = UIKit.vbox(16)
	card.add_child(_box)
	var heading := UIKit.rotulo(title, UIKit.FONTE_SECAO, UIKit.OURO)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(heading)
	show()


func settings(level: int, side: int) -> void:
	showing_history = false
	_open(tr("XADREZ_SETTINGS"))
	_level_label = UIKit.rotulo("")
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(_level_label)
	_levels.clear()
	var line := UIKit.hbox()
	_box.add_child(line)
	for n in 11:
		if n == 1 or n == 6:
			line = UIKit.hbox()
			_box.add_child(line)
		var btn := UIKit.chip(str(n) if n else "0 · " + tr("XADREZ_TRAINING"))
		btn.name = "Level%d" % n
		UIKit.conectar_toque(btn, _select_level.bind(n))
		line.add_child(UIKit.expandir(btn))
		_levels.append(btn)
	_box.add_child(UIKit.rotulo(tr("XADREZ_COLOR"), UIKit.FONTE_MIUDA, UIKit.TEXTO_FRACO))
	_sides.clear()
	var colors := UIKit.hbox()
	_box.add_child(colors)
	for color in [ChessRules.WHITE, ChessRules.BLACK]:
		var btn := UIKit.chip(tr("XADREZ_WHITE") if color == ChessRules.WHITE else tr("XADREZ_BLACK"))
		btn.name = "White" if color == ChessRules.WHITE else "Black"
		UIKit.conectar_toque(btn, _select_side.bind(color))
		colors.add_child(UIKit.expandir(btn))
		_sides[color] = btn
	_select_level(level)
	_select_side(side)
	var actions := UIKit.hbox()
	_box.add_child(actions)
	var cancel := UIKit.botao(tr("BTN_CANCEL"))
	UIKit.conectar_toque(cancel, hide)
	actions.add_child(UIKit.expandir(cancel))
	var start := UIKit.botao(tr("XADREZ_START"))
	start.name = "Start"
	UIKit.conectar_toque(start, _start)
	actions.add_child(UIKit.expandir(start))


func _select_level(level: int) -> void:
	_level = level
	_level_label.text = tr("DIFF_LABEL") % [level, 10, tr(DifficultyManager.tier_name(level))]
	for n in _levels.size():
		_mark(_levels[n], n == level)


func _select_side(side: int) -> void:
	_side = side
	for color in _sides:
		_mark(_sides[color], color == side)


func _mark(btn: Button, active: bool) -> void:
	var style := btn.get_theme_stylebox("normal").duplicate() as StyleBoxFlat
	style.bg_color = UIKit.OURO if active else UIKit.FUNDO_TRILHO
	style.border_color = UIKit.OURO if active else UIKit.COLOR_BORDER
	btn.add_theme_stylebox_override("normal", style)
	btn.add_theme_stylebox_override("hover", style)
	btn.add_theme_color_override("font_color", UIKit.COLOR_SURFACE if active else UIKit.TEXTO)
	btn.add_theme_color_override("font_hover_color", UIKit.COLOR_SURFACE if active else UIKit.TEXTO)
	btn.focus_mode = Control.FOCUS_NONE


func _start() -> void:
	hide()
	start_requested.emit(_level, _side)


func history(moves: PackedStringArray) -> void:
	showing_history = true
	_open(tr("XADREZ_MOVES"))
	var scroll := UIKit.rolagem()
	_box.add_child(scroll)
	var rows := UIKit.vbox()
	scroll.add_child(UIKit.expandir(rows))
	for i in range(0, moves.size(), 2):
		var row := UIKit.hbox()
		rows.add_child(row)
		var number := UIKit.rotulo("%d." % (1 + (i >> 1)), UIKit.FONTE_MIUDA, UIKit.OURO)
		number.custom_minimum_size.x = 88
		row.add_child(number)
		row.add_child(UIKit.expandir(UIKit.rotulo(moves[i])))
		row.add_child(UIKit.expandir(UIKit.rotulo(moves[i+1] if i+1 < moves.size() else "")))
	var limit := minf(510.0, get_viewport().get_visible_rect().size.y * 0.5)
	scroll.custom_minimum_size.y = clampf(rows.get_combined_minimum_size().y, 88.0, limit)
	var close := UIKit.botao(tr("BTN_BACK"))
	UIKit.conectar_toque(close, hide)
	_box.add_child(close)
	await get_tree().process_frame
	if is_instance_valid(scroll):
		scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)
