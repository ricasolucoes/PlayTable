extends Control

## Retrato redondo do jogador, com a moldura que ele equipou na coleção.
##
## O avatar é um recorte da capa de um jogo do catálogo. O perfil guarda só o
## id, então trocar a arte da capa atualiza o avatar junto.

const CARD := preload("res://core/telas/GameCard.gd")
const UI := preload("res://core/telas/HubUI.gd")

## id -> [jogo de onde sai, recorte em pixels da capa].
const AVATARS := {
	"cavalo": ["xadrez", Rect2(480, 190, 280, 280)],
	"tigre": ["dragon_tiger", Rect2(690, 150, 320, 320)],
	"dragao": ["dragon_tiger", Rect2(20, 160, 330, 330)],
	"dama": ["damas", Rect2(500, 190, 260, 260)],
	"dado": ["batalha_dados", Rect2(260, 90, 360, 360)],
	"dado_ambar": ["dados_blefe", Rect2(545, 250, 250, 250)],
	"esferas": ["solitario", Rect2(330, 130, 310, 310)],
	"torre": ["hanoi", Rect2(330, 160, 290, 290)],
}
const DEFAULT := "cavalo"

const FRAMES := {
	"frame_bronze": Color("b5743f"),
	"frame_silver": Color("cfd4da"),
	"frame_gold": Color("f2bd4b"),
	"frame_legend": Color("e0533d"),
	"frame_streak": Color("ff8b3d"),
	"frame_platina": Color("9fdde3"),
}

var avatar := DEFAULT:
	set(value):
		avatar = value if AVATARS.has(value) else DEFAULT
		_dress()
var frame := "":
	set(value):
		frame = value
		queue_redraw()

var _picture := UI.cover(null, Vector4.ONE * 400.0)


func _init(side := 96.0) -> void:
	custom_minimum_size = Vector2.ONE * side
	size_flags_vertical = SIZE_SHRINK_CENTER
	size_flags_horizontal = SIZE_SHRINK_CENTER
	mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_picture)
	_dress()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED or what == NOTIFICATION_READY:
		_fit()


## O avatar e a moldura do jogador deste aparelho.
static func of_player(side := 96.0) -> Control:
	var out: Control = load("res://core/telas/AvatarBadge.gd").new(side)
	out.avatar = str(PlayerProfile.get_stat("avatar", DEFAULT))
	out.frame = CollectionSystem.equipped("avatar")
	return out


func _dress() -> void:
	var source: Array = AVATARS[avatar]
	var piece := AtlasTexture.new()
	piece.atlas = CARD.art_of(GameCatalog.find_by_id(source[0]))
	piece.region = source[1]
	_picture.texture = piece


func _width() -> float:
	return maxf(3.0, size.x * 0.045)


func _fit() -> void:
	var gap := _width() * 1.6
	_picture.position = Vector2.ONE * gap
	_picture.size = size - Vector2.ONE * gap * 2


func _draw() -> void:
	draw_arc(size * 0.5, size.x * 0.5 - _width() * 0.5, 0, TAU, 72,
		FRAMES.get(frame, UI.LINE), _width(), true)
