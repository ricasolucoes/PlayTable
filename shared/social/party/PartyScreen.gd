extends "res://shared/social/SocialScreen.gd"

## Base de Dados do Blefe, Batalha de Dados e Purrinha: um quadro que ocupa a
## área livre, o elenco sentado e a placa de estado. Cada jogo posiciona as
## próprias peças em `_place()`, chamado sempre que a área muda.

const ART := preload("res://shared/social/party/PartyArt.gd")
const PLATES := preload("res://shared/social/truco/TrucoPlates.gd")
const Persona := TableSeat.Persona
const Kind := TableSeat.Kind
const CAST := {"Yumi": Persona.YUMI, "Léo": Persona.LEO, "Clara": Persona.CLARA, "Raul": Persona.RAUL}
const GAP := 10.0

var _board: Control
var _balloon: PLATES.Balloon


## Em tela larga a mesa usa a largura toda, não só a coluna central.
func _insets() -> void:
	super._insets()
	var inset := JogosSafeArea.insets(get_viewport())
	var side := maxi(20, int((size.x - 1240) * 0.5))
	_safe.add_theme_constant_override("margin_left", side + ceili(inset.x))
	_safe.add_theme_constant_override("margin_right", side + ceili(inset.z))


## Os controles ficam na beira de baixo. O corrimão da pintura desce para fora
## da tela em vez de passar por trás deles.
func _arrange_room() -> void:
	if room == null or not is_inside_tree():
		return
	var area := get_mobile_hud_metrics().content_rect
	area.end.y = get_viewport_rect().size.y
	room.room_share = 0.30 if area.size.x > area.size.y * 1.15 else 0.22
	area.size.y *= 1.09
	room.arrange(area)


func _make_board() -> Control:
	_board = Control.new()
	_board.name = "Board"
	_board.mouse_filter = MOUSE_FILTER_PASS
	_board.size_flags_horizontal = SIZE_EXPAND_FILL
	_board.size_flags_vertical = SIZE_EXPAND_FILL
	body.add_child(_board)
	_board.resized.connect(_place)
	return _board


func _place() -> void:
	pass


func _is_wide() -> bool:
	return _board.size.x > _board.size.y * 1.15


func _add(part: Control) -> Control:
	_board.add_child(part)
	return part


func _add_balloon() -> void:
	_balloon = PLATES.Balloon.new()
	_balloon.z_index = 5
	_board.add_child(_balloon)


static func put(part: Control, rect: Rect2) -> void:
	part.position = rect.position
	part.size = rect.size
	part.pivot_offset = rect.size * 0.5


## Quem o motor chamar pelo nome do elenco usa o próprio retrato. Pessoas e
## robôs sem nome recebem os retratos livres, sem repetir enquanto houver.
func _personas(names: Array) -> Array:
	var free := [Persona.YUMI, Persona.LEO, Persona.CLARA, Persona.RAUL]
	for one: String in names:
		free.erase(CAST.get(one, Persona.NONE))
	var out := []
	for i in names.size():
		if CAST.has(names[i]):
			out.append(CAST[names[i]])
		elif not free.is_empty():
			out.append(free.pop_front())
		else:
			out.append(Persona.YUMI + i % 4)
	return out


func _new_seat(title: String, persona: int) -> TableSeat:
	var seat := TableSeat.new()
	seat.persona = persona
	seat.title = title
	seat.custom_minimum_size = Vector2.ZERO
	return seat


## Senta a pessoa com o retrato inteiro dentro de `rect`, apoiada embaixo.
func _sit(seat: TableSeat, rect: Rect2) -> void:
	var side := minf(rect.size.x, rect.size.y - TableSeat.PLATE * 0.62)
	var extent := Vector2(maxf(side, minf(rect.size.x, 150.0)), side + TableSeat.PLATE * 0.62)
	put(seat, Rect2(Vector2(rect.get_center().x - extent.x * 0.5, rect.end.y - extent.y), extent))


## A placa não cresce com o texto: a letra diminui até a linha mais longa caber.
class Status extends Label:
	func _init() -> void:
		clip_text = true
		draw.connect(_fit)

	func _fit() -> void:
		var font := get_theme_font("font")
		var lines := text.split("\n")
		var px := 28 if lines.size() == 1 else mini(28, floori((size.y - 10.0) / lines.size() * 0.72))
		for line in lines:
			var width := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			if width > size.x - 28.0:
				px = floori(px * (size.x - 28.0) / width)
		px = maxi(px, 16)
		if px != get_theme_font_size("font_size"):
			add_theme_font_size_override.call_deferred("font_size", px)


func _status_plate() -> Label:
	var plate := Status.new()
	plate.add_theme_color_override("font_color", TableStyle.GOLD)
	plate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	plate.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	plate.mouse_filter = MOUSE_FILTER_IGNORE
	plate.add_theme_constant_override("line_spacing", -4)
	plate.add_theme_stylebox_override("normal", TableStyle.plate())
	return plate


func _animated() -> bool:
	return WalletService.animations_enabled() and not Quality3D.reduced_motion()


static func smooth_ivory() -> StandardMaterial3D:
	return enamel(Color("e6d7ba"))


static func enamel(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.32
	mat.metallic_specular = 0.55
	return mat
