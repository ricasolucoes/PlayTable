extends Control

## Folha que abre por cima da tela: página do jogo, filtros, escolha de jogo e
## edição do perfil. No telefone sobe do rodapé; em tela larga fica no centro.
##
## Uso:
##
##     var sheet := SHEET.new()
##     sheet.title = tr("BTN_FILTERS")
##     sheet.content.add_child(...)
##     sheet.open(self)

signal closed

const UI := preload("res://core/telas/HubUI.gd")
const PAD := 28
const HEAD := 88.0

var title := ""
## Largura em tela larga; no telefone a folha usa a tela toda.
var span := 760.0
## A folha que a tela guarda para reabrir só some; a outra é liberada.
var keep := false
var content := UIKit.vbox(20)
## Fica parado embaixo da área que rola: é onde vai a ação principal.
var footer := UIKit.hbox(12)

var _veil := ColorRect.new()
var _panel := Panel.new()
var _scroll: ScrollContainer
var _title: Label
var _close: Button
var _built := false
var _armed := false
var _slide: Tween


func _init() -> void:
	name = "Folha"
	set_anchors_preset(PRESET_FULL_RECT)
	set_meta("allow_overlay", true)
	mouse_filter = MOUSE_FILTER_STOP
	visible = false


## Monta ao entrar na árvore, e não ao abrir: a folha guardada fechada já tem
## os filhos no lugar.
func _ready() -> void:
	_build()


func open(host: Node) -> void:
	if get_parent() == null:
		host.add_child(self)
	host.move_child(self, -1)
	_title.text = title
	_armed = false
	visible = true
	_place()
	_place.call_deferred()
	_behind(false)
	if not Quality3D.reduced_motion():
		if _slide:
			_slide.kill()
		_veil.modulate.a = 0.0
		_panel.modulate.a = 0.0
		_slide = create_tween().set_parallel()
		_slide.tween_property(_veil, "modulate:a", 1.0, 0.16)
		_slide.tween_property(_panel, "modulate:a", 1.0, 0.16)


func close_sheet() -> void:
	if not visible:
		return
	visible = false
	_behind(true)
	closed.emit()
	if not keep:
		queue_free()


## Fecha a folha aberta mais em cima. O Voltar do aparelho chama antes de sair.
static func dismiss(host: Node) -> bool:
	for i in range(host.get_child_count() - 1, -1, -1):
		var child := host.get_child(i)
		if child.has_method("close_sheet") and (child as Control).visible and not child.is_queued_for_deletion():
			child.close_sheet()
			return true
	return false


func _exit_tree() -> void:
	if visible:
		_behind(true)


## O que está atrás não recebe foco de teclado enquanto a folha está aberta.
func _behind(enabled: bool) -> void:
	if get_parent() == null:
		return
	for sibling in get_parent().get_children():
		if sibling is Control and sibling != self and not sibling.has_method("close_sheet"):
			(sibling as Control).focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED if enabled \
				else Control.FOCUS_BEHAVIOR_DISABLED


func _build() -> void:
	if _built:
		return
	_built = true
	_veil.color = Color(0.03, 0.02, 0.025, 0.72)
	_veil.set_anchors_preset(PRESET_FULL_RECT)
	_veil.gui_input.connect(_on_veil_input)
	add_child(_veil)
	_panel.mouse_filter = MOUSE_FILTER_STOP
	add_child(_panel)

	_title = UI.trimmed("", UI.FONT_SECTION)
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_panel.add_child(_title)
	_close = UI.icon_button(TableGlyph.Kind.CLOSE, tr("HUB_CLOSE"), close_sheet, UI.Look.QUIET)
	_close.name = "BtnFechar"
	_panel.add_child(_close)

	_scroll = UIKit.rolagem()
	_scroll.follow_focus = true
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_panel.add_child(_scroll)
	content.size_flags_horizontal = SIZE_EXPAND_FILL
	_scroll.add_child(content)
	_panel.add_child(footer)
	content.minimum_size_changed.connect(_place)
	footer.minimum_size_changed.connect(_place)
	resized.connect(_place)


## Só fecha o toque que começou no véu: o dedo que abriu a folha ainda vai
## soltar, e soltaria em cima dele.
func _on_veil_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton or event is InputEventScreenTouch):
		return
	if event.pressed:
		_armed = true
	elif _armed:
		_armed = false
		close_sheet()


## A folha tem a altura do conteúdo, até quase a tela toda. Depois disso rola.
func _place() -> void:
	if not is_inside_tree() or not _built:
		return
	var cut := JogosSafeArea.insets(get_viewport())
	var wide := size.x >= UI.WIDE
	var width := minf(span, size.x - 96) if wide else size.x
	var foot := footer.get_combined_minimum_size().y if footer.get_child_count() > 0 else 0.0
	var tail := PAD + (foot + 20 if foot > 0 else 0.0) + (0.0 if wide else cut.w)
	var ceiling := size.y - cut.y - (64.0 if wide else 40.0)
	var inner := minf(content.get_combined_minimum_size().y, ceiling - HEAD - 20 - tail)
	var height := HEAD + 20 + inner + tail
	_panel.size = Vector2(width, height)
	_panel.position = Vector2((size.x - width) / 2,
		(size.y - height + cut.y) / 2 if wide else size.y - height)
	var shape := UI.box(UI.SURFACE, 28)
	if not wide:
		shape.corner_radius_bottom_left = 0
		shape.corner_radius_bottom_right = 0
	_panel.add_theme_stylebox_override("panel", shape)
	_title.position = Vector2(PAD, 14)
	_title.size = Vector2(width - 2 * PAD - HEAD, HEAD)
	_close.position = Vector2(width - HEAD - 14, 14)
	_close.size = Vector2.ONE * UIKit.TOQUE_MIN
	_scroll.position = Vector2(PAD, HEAD + 20)
	_scroll.size = Vector2(width - 2 * PAD, inner)
	footer.position = Vector2(PAD, HEAD + 20 + inner + 20)
	footer.size = Vector2(width - 2 * PAD, foot)
