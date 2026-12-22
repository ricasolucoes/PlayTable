class_name TableRoom
extends Control

## O salão atrás da mesa, o mesmo cenário do Hold'em. Cada jogo escolhe o tampo:
## a cor do feltro ou uma madeira. A área vem da HUD medida, nunca de um número
## escrito à mão, e o salão ocupa o que o tabuleiro não usa.

const PAINTING := preload("res://shared/assets/poker/sala_holdem.png")
const SHADER := preload("res://shared/table/table_room.gdshader")

## Fração da pintura até logo depois da borda distante da mesa.
const RIM := 0.36
const RAIL := 0.10

const FELT_GREEN := Color(0, 0, 0, 0)
const FELT_WINE := Color("6d1a28")
const FELT_NAVY := Color("173a6b")
const FELT_PLUM := Color("4a2360")
const FELT_TEAL := Color("0f5a5e")
const FELT_SAND := Color("a9854c")
const FELT_SLATE := Color("38424f")
const FELT_AMBER := Color("8a5a1e")

## Como fundo de menu, o salão ocupa o controle inteiro abaixo da barra.
@export var fill := false
@export var fill_top := 132.0

var _picture := TextureRect.new()
var _paint := ShaderMaterial.new()

## Altura da faixa do salão, em fração da área. O jogo com tabuleiro baixo pode
## mostrar mais; o que precisa de espaço mostra menos.
@export var room_share := 0.20:
	set(value):
		room_share = value
		_update()


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	# É fundo: tudo na tela fica por cima dele de propósito.
	set_meta("allow_overlay", true)
	_paint.shader = SHADER
	_picture.texture = PAINTING
	_picture.material = _paint
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_picture)


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	if fill:
		resized.connect(_fill)
		_fill()


func _fill() -> void:
	var top := fill_top + JogosSafeArea.top(get_viewport())
	arrange(Rect2(0, top, size.x, maxf(0.0, size.y - top)))


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), TableStyle.ROOM)


## Feltro na cor pedida. `FELT_GREEN` conserva a pintura original.
func set_felt(color: Color) -> void:
	_paint.set_shader_parameter("felt", color)
	_paint.set_shader_parameter("grain_mix", 0.0)


## Tampo de madeira ou pedra a partir de uma textura que se repete.
func set_surface(texture: Texture2D, tint := Color.WHITE, tile := 3.0) -> void:
	_paint.set_shader_parameter("grain", texture)
	_paint.set_shader_parameter("grain_tint", tint)
	_paint.set_shader_parameter("grain_scale", tile)
	_paint.set_shader_parameter("grain_mix", 1.0)


func arrange(area: Rect2) -> void:
	_picture.position = area.position
	_picture.size = area.size
	_update()


## Onde o tampo começa, abaixo da borda de latão.
func table_top() -> float:
	return _picture.position.y + _picture.size.y * room_share * 0.90


func _update() -> void:
	var extent := _picture.size
	if extent.x < 1.0 or extent.y < 1.0:
		return
	var source := PAINTING.get_size()
	var room := extent.y * room_share
	# Escala uniforme no salão: em tela larga a pintura inteira cabe e o alto
	# dos arcos é o que sai; em retrato saem as laterais.
	var scale_px := maxf(room / (RIM * source.y), extent.x / source.x)
	_paint.set_shader_parameter("extent", extent)
	_paint.set_shader_parameter("room_px", room)
	_paint.set_shader_parameter("rail_px", minf(RAIL * source.y * scale_px, extent.y * 0.09))
	_paint.set_shader_parameter("view", extent.x / (source.x * scale_px))
	_paint.set_shader_parameter("room_top", RIM - room / (source.y * scale_px))
