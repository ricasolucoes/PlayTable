class_name ConnectFourLayout
extends RefCounted

## Medidas do painel do Quatro em Linha, na unidade do desenho: a casa tem 88 e
## a origem é o canto da grade. O painel inteiro é escalado para a tela.
##
## Fundo, frente, fichas e jogo leem daqui; cada um tinha a própria cópia.
## As dimensões em casas ficam em ConnectFourRules: são regra, não desenho.

const RACK_SHADER := preload("res://games/quatro_em_linha/rack.gdshader")

## Lado da casa.
const CELL_SIZE := 88.0

## Raio do furo.
const HOLE_RADIUS := 35.0

## A ficha é maior que o furo: a borda dela some atrás da frente do painel.
const DISC_RADIUS := 39.0

## Tudo que o painel ocupa, dos montantes aos pés, sem a ficha erguida.
const RACK := Rect2(-28, -34, 672, 614)

## A boca por onde a ficha entra.
const MOUTH := -20.0

## A travessa de madeira embaixo da grade.
const RAIL := Rect2(-28, 532, 672, 34)


static func cell_center(row: int, col: int) -> Vector2:
	return Vector2(col + 0.5, row + 0.5) * CELL_SIZE


static func rack_paint(front: bool, area: Rect2) -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = RACK_SHADER
	paint.set_shader_parameter("front", front)
	paint.set_shader_parameter("area", Vector4(area.position.x, area.position.y, area.size.x, area.size.y))
	paint.set_shader_parameter("cell", CELL_SIZE)
	paint.set_shader_parameter("hole", HOLE_RADIUS)
	paint.set_shader_parameter("grid", Vector2(ConnectFourRules.COLS, ConnectFourRules.ROWS))
	return paint
