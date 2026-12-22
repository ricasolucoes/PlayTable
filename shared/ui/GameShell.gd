class_name GameShell
extends Control

## Unified UI shell to be used by all games, replacing decentralized UI nodes.

signal restart_requested()

@onready var status_label: Label = $VBoxContainer/StatusLabel
@onready var level_label: Label = $VBoxContainer/LevelLabel
@onready var btn_restart: Button = $ActionRail/BtnRestart
@onready var timer: GameTimer = $GameTimer

func _ready() -> void:
	btn_restart.pressed.connect(func(): restart_requested.emit())
	btn_restart.hide()
	TableStyle.style_button(btn_restart, true)
	var lines := $VBoxContainer as VBoxContainer
	lines.draw.connect(_draw_plate)
	lines.minimum_size_changed.connect(lines.queue_redraw)
	level_label.draw.connect(lines.queue_redraw)
	status_label.draw.connect(lines.queue_redraw)
	var game := _find_base_game()
	if game != null:
		game.register_mobile_band($VBoxContainer, &"content", 12.0)
		game.register_mobile_band($ActionRail, &"bottom", 12.0)
		# O trilho só ocupa lugar quando tem botão: escondido, deixava uma
		# faixa preta embaixo dos controles do jogo.
		$ActionRail.set_meta("collapse_when_hidden", true)
		btn_restart.visibility_changed.connect(_sync_rail.bind(game))
		$ActionRail.child_entered_tree.connect(_watch_rail_child.bind(game))
		_sync_rail(game)


## O trilho aparece enquanto algum filho quiser aparecer: há jogo que pendura
## nele os próprios botões, além do reiniciar.
func _sync_rail(game: BaseGame) -> void:
	var rail := $ActionRail as Control
	var needed := rail.get_children().any(func(child: Node) -> bool: return child is Control and child.visible)
	if rail.visible == needed:
		return
	rail.visible = needed
	game._recompute_mobile_hud_metrics()
	game._schedule_refit()


func _watch_rail_child(child: Node, game: BaseGame) -> void:
	if child is Control:
		child.visibility_changed.connect(_sync_rail.bind(game))
	_sync_rail.call_deferred(game)


func _find_base_game() -> BaseGame:
	var node := get_parent()
	while node != null:
		if node is BaseGame:
			return node as BaseGame
		node = node.get_parent()
	return null

## Linha de dificuldade vazia não reserva altura acima do estado. Os jogos
## escrevem direto no rótulo, e escondido ele não avisa que o texto mudou.
func _process(_delta: float) -> void:
	var needed := level_label.text != ""
	if level_label.visible != needed:
		level_label.visible = needed
		($VBoxContainer as VBoxContainer).queue_redraw()


## Placa atrás da linha de dificuldade e da de status, justa no texto para o
## salão continuar à vista dos lados.
func _draw_plate() -> void:
	var lines := $VBoxContainer as VBoxContainer
	var height := lines.get_combined_minimum_size().y
	var width := 0.0
	for line: Label in [level_label, status_label]:
		if line.visible and line.text:
			var font := line.get_theme_font("font")
			width = maxf(width, font.get_string_size(line.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
				line.get_theme_font_size("font_size")).x)
	if width < 8.0:
		return
	width = minf(width + 44.0, lines.size.x + 8.0)
	lines.draw_style_box(TableStyle.plate(), Rect2((lines.size.x - width) * 0.5, -7, width, height + 14))


func set_status(text: String) -> void:
	status_label.text = text

func set_level(text: String) -> void:
	level_label.text = text

func show_restart() -> void:
	btn_restart.show()

func hide_restart() -> void:
	btn_restart.hide()
