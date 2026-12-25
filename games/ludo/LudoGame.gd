extends BaseGame

## LudoGame: Ludo 3D com Tabuleiro em Cruz Colorido, Peões Esculpidos e Dado 3D Físico

const START_OFFSETS = [0, 7, 14, 21]
const OPPONENTS: Array[String] = ["Yumi", "Léo", "Clara"]

const Pieces := preload("res://games/ludo/LudoPieces.gd")

## A cruz tem nove casas de lado: três de braço e três de miolo, o que dá as
## vinte e oito casas da volta.
const CELL := 0.73
const BOARD_SIDE := 6.95
const PAWN_Y := 0.17
## Tampo em que o tabuleiro apoia, e onde o dado para.
const FLOOR_Y := -0.20
const DICE_SIZE := 1.05

const HOP_TIME := 0.13
const HOP_HEIGHT := 0.34
const FINISHED_SCALE := 0.48
## Peões da mesma cor na mesma casa: menores e em diagonal, para caberem nela.
const PAIR_SCALE := 0.66
const PAIR_OFFSET := 0.165
const CROWD_SCALE := 0.50
const CROWD_OFFSET := 0.17

## Mais deitada que o padrão, para o peão mostrar o corpo e não só a cabeça.
const CAMERA_TILT := 65.0

const TRACK_LENGTH = 28

## Um quarto da volta, da largada da cor até a casa antes da largada seguinte,
## em casas a partir do centro. Os outros três são o mesmo, girados.
const QUARTER: Array[Vector2] = [
	Vector2(0, 4), Vector2(-1, 4), Vector2(-1, 3), Vector2(-1, 2),
	Vector2(-2, 1), Vector2(-3, 1), Vector2(-4, 1),
]
const PAWNS_PER_PLAYER = 4

## Quantas vezes se rola o dado quando TODOS os peoes estao na base. E a regra
## oficial, e nao um favor: sair da base exige 6, entao com uma tirada so o
## jogador via "sem jogadas" em 5 de 6 rodadas de abertura e o tabuleiro nao se
## mexia -- que foi exatamente o defeito relatado.
const TENTATIVAS_NA_BASE = 3

var players_pawns = [
	[-1, -1, -1, -1], # Jogador
	[-1, -1, -1, -1], # IA Azul
	[-1, -1, -1, -1], # IA Verde
	[-1, -1, -1, -1]  # IA Amarelo
]

## Tiradas que ainda restam nesta vez, para a regra das tentativas na base.
var tentativas_restantes: int = 1

var current_turn: int = 0:
	set(value):
		current_turn = value
		_refresh_seats()
var last_roll: int = 0
var can_roll: bool = true

## Degrau de 1 a 10 do DifficultyManager, o mesmo para as tres IAs.
var ai_level: int = DifficultyManager.DEFAULT_LEVEL

## Dois no mesmo aparelho. O Ludo tem quatro assentos; a mesa de dois usa os
## dois opostos -- vermelho e verde --, que e como se joga um Ludo de dois de
## verdade. Os outros dois nao entram na roda e os peoes deles somem da mesa,
## porque peao parado na base parece peao esquecido, nao cadeira vazia.
var vs_ai: bool = true

## Partida com outros aparelhos. As quatro cores jogam: as pessoas sentam na
## ordem dos lugares da sala e a máquina fica com as cores que sobram.
var em_rede: bool = false
var table: SeatTable = null
var sync: MatchSync = null

## O que a mesa espera em rede. Em `NADA` há dado no ar, e o lance que chegar
## aguarda na fila (`net_busy`).
enum Espera { NADA, DADO, PEAO }
var _espera: int = Espera.NADA

## Só o último pedido à máquina vale: a saída de alguém pede de novo.
var _pedido_da_maquina: int = 0

var pawns_3d = [[], [], [], []]

## Anel na casa de destino de cada peao que pode andar, e o arrasto do peao
## ate la. Levantar o peao dizia QUAL pode andar; nada dizia para ONDE, e a
## unica maneira de escolher era uma tira de botoes "Peao 1".."Peao 4" no pe da
## tela -- um rotulo que nao aponta para peao nenhum do tabuleiro, e que obriga
## a olhar para baixo no meio da jogada. Os botoes sairam: escolhe-se o peao
## tocando NELE, ou no anel da casa de destino, ou arrastando um ate o outro.
## O anel e o mesmo do Board3D; o arrasto e o mesmo `DragPicker3D` das Damas e
## do Gamao.
var halos: CellHalo3D = null
var picker: DragPicker3D = null

## Os peoes do jogador que podem andar com a tirada corrente (vazio fora da
## escolha), e o que esta na mao.
var _movable_atual: Array = []
var _drag_idx: int = -1

const ALTURA_DA_CASA := 0.18
var _choices: Array[Button] = []
var _badges: Array[Label3D] = []

## Os três adversários, na ordem da vez a partir de quem está no aparelho.
var seats: Array[TableSeat] = []
var _home_frames: Array[MeshInstance3D] = []
var _goal: Node3D = null
var _varnish: StandardMaterial3D = null

## A última casa que cada peão mostrou: a diferença para `players_pawns` é o
## caminho que ele ainda tem de saltar.
var _shown := [[-1, -1, -1, -1], [-1, -1, -1, -1], [-1, -1, -1, -1], [-1, -1, -1, -1]]
## O peão que o dedo já levou até a casa: só assenta, não refaz o caminho.
var _dropped: Node3D = null
## Onde cada peão descansa: muda sem ele andar quando outro divide a casa.
var _spots: Dictionary = {}

var _dice_tray := Control.new()
var _dice_shadow := MeshInstance3D.new()
var _dice_slide: Tween = null


@onready var board_root: Node3D = $BoardRoot
@onready var pawns_root: Node3D = $PawnsRoot
@onready var dice_3d: Dice3D = $Dice3D
@onready var btn_dice: Button = $UI/DiceArea/BtnDice
@onready var shell: GameShell = $GameShell

func _ready() -> void:
	env_3d = $TabletopEnvironment3D
	status_label = shell.status_label
	btn_restart = shell.btn_restart
	shell.restart_requested.connect(_on_btn_restart_pressed)
	ai_level = DifficultyManager.get_level(game_id)
	_setup_3d_ludo_board()
	_setup_3d_pawns()
	halos = CellHalo3D.new()
	board_root.add_child(halos)
	halos.setup(PAWNS_PER_PLAYER, 0.30)
	for i in 2:
		var choice := Button.new()
		choice.custom_minimum_size = Vector2(156, 88)
		choice.hide()
		$UI/DiceArea.add_child(choice)
		_choices.append(choice)
	TableStyle.style_button(btn_dice, true)
	for choice in _choices:
		TableStyle.style_button(choice, true)
	_setup_seats()
	_setup_dice()
	_setup_picker()
	if top_bar != null:
		top_bar.oferecer_modo(vs_ai)
		top_bar.mode_pressed.connect(_on_modo_trocado)
	register_mobile_band($UI/DiceArea, &"bottom", 12.0)
	dice_3d.roll_finished.connect(_on_dice_roll_finished)
	# O tabuleiro tem 6,5 unidades; sem isto a camera usava as 6x6 padrao com a
	# area util errada e sobrava meia tela de feltro vazio.
	# Sem tema proprio a cena herda o `casino_green`, mesa de carteado, cujo teto de
	# inclinacao de camera e 56 graus para a face da carta nao achatar. Isto aqui e
	# tabuleiro: em retrato quem manda e a largura, a camera quer deitar mais para
	# aproveitar a altura que sobra, e batia nesse teto. Os outros temas herdam os
	# 74 graus do padrao.
	env_3d.apply_theme(GameTheme3D.bright_playroom())

	fit_table(Vector2(BOARD_SIDE, BOARD_SIDE), Vector3.ZERO, CAMERA_TILT)
	_start_new_game()

func _side_controls() -> bool:
	var vp := get_viewport_rect().size
	return vp.x >= 960 and vp.x > vp.y


func _bottom_band_height() -> float:
	return 0.0 if _side_controls() else super()


func _layout_mobile_bands() -> void:
	super()
	if mobile_hud_metrics == null or not is_node_ready():
		return
	var area := $UI/DiceArea as HBoxContainer
	var side := _side_controls()
	area.set_meta("mobile_hud_band", "content" if side else "bottom")
	btn_dice.custom_minimum_size.x = 210 if side else 320
	btn_dice.add_theme_font_size_override("font_size", 21 if side else 28)
	for choice in _choices:
		choice.custom_minimum_size.x = 100 if side else 156
		choice.add_theme_font_size_override("font_size", 17 if side else 26)
	if side:
		var rect := mobile_hud_metrics.content_rect
		area.size = Vector2(218, 88)
		area.position = Vector2(rect.end.x - 230, rect.end.y - 100)
	_dice_tray.visible = not side
	_arrange_seats(side)


# ------------------------------------------------------------- adversários

func _setup_seats() -> void:
	for i in 3:
		var seat := TableSeat.new()
		seat.persona = (i + 1) as TableSeat.Persona
		$UI.add_child(seat)
		$UI.move_child(seat, i)
		seats.append(seat)
		var mark := Control.new()
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		seat.add_child(mark)
		mark.draw.connect(_draw_seat_mark.bind(mark, i))


## Quem está no aparelho; os assentos contam a partir dele.
func _home_color() -> int:
	return table.local_index() if em_rede else 0


func _seat_color(slot: int) -> int:
	return (_home_color() + slot + 1) % 4


## A forma da cor no canto da placa, a mesma da cabeça dos peões.
func _draw_seat_mark(mark: Control, slot: int) -> void:
	var color := _seat_color(slot)
	var at := Vector2(24, mark.size.y - TableSeat.PLATE - 4)
	mark.draw_circle(at, 23, TableStyle.BRASS, true, -1.0, true)
	mark.draw_circle(at, 21, Pieces.COLORS[color], true, -1.0, true)
	var shape := Pieces.outline(color, 12.0)
	for i in shape.size():
		shape[i] += at
	mark.draw_colored_polygon(shape, Pieces.CREAM)


func _refresh_seats() -> void:
	for p in _home_frames.size():
		_home_frames[p].material_override = MaterialFactory3D.get_ceramic(TableStyle.GOLD) if p == current_turn and not game_over \
			else _lacquer()
	for i in seats.size():
		var color := _seat_color(i)
		var seat := seats[i]
		seat.visible = vs_ai
		seat.title = table.display_name(color, self) if em_rede else OPPONENTS[i]
		seat.caption = "%s · %d/%d" % [_cor_por_extenso(color), players_pawns[color].count(32), PAWNS_PER_PLAYER]
		seat.active = vs_ai and not game_over and color == current_turn
		seat.get_child(0).queue_redraw()


func _seat_of(color: int) -> TableSeat:
	var slot := posmod(color - _home_color() - 1, 4)
	return seats[slot] if vs_ai and slot < seats.size() else null


## Em retrato os três ficam lado a lado acima do tabuleiro; deitado, em coluna
## à esquerda. O tabuleiro vem primeiro: eles usam o que ele não ocupa.
func _arrange_seats(side: bool) -> void:
	if seats.is_empty():
		return
	var area := mobile_hud_metrics.content_rect
	var top := maxf(area.position.y, _game_header_end())
	if side:
		var tall := (area.end.y - area.position.y - 24.0) / 3.0
		for i in 3:
			_place(seats[i], Rect2(area.position.x + 12.0, area.position.y + 6.0 + i * (tall + 6.0),
				minf(230.0, tall + 20.0), tall), 0.5)
	else:
		var spare := area.end.y - top - area.size.x * 0.95
		var tall := clampf(spare, 150.0, 250.0)
		var wide := minf((area.size.x - 32.0) / 3.0, tall + 40.0)
		var gap := (area.size.x - wide * 3.0) / 4.0
		for i in 3:
			_place(seats[i], Rect2(area.position.x + gap + i * (wide + gap), top + 4.0, wide, tall), 0.0)
	if room != null:
		var floor_height := get_viewport_rect().size.y - area.position.y
		room.room_share = 0.24 if side or not vs_ai else clampf(
			(seats[0].offset_bottom - area.position.y) / (floor_height * 0.90), 0.14, 0.34)


## A âncora diz ao enquadramento o que o bloco ocupa: 0 reserva o topo, e no
## meio ele fica ao lado do tabuleiro sem tirar altura.
func _place(control: Control, rect: Rect2, anchor: float) -> void:
	control.anchor_left = 0.0
	control.anchor_right = 0.0
	control.anchor_top = anchor
	control.anchor_bottom = anchor
	var base := get_viewport_rect().size.y * anchor
	control.offset_left = rect.position.x
	control.offset_right = rect.end.x
	control.offset_top = rect.position.y - base
	control.offset_bottom = rect.end.y - base


## Em perspectiva o fundo encolhe: declarar a profundidade inteira deixava uma
## faixa de feltro em volta do tabuleiro. Deitado, quem manda é a altura.
func _apply_fit() -> void:
	var side := _side_controls()
	_fit_size.y = BOARD_SIDE * (1.0 if side else 0.92)
	_fit_center.z = 0.10
	_fit_max_tilt = -1.0 if side else CAMERA_TILT
	super()


## O tampo desce até o fim da tela: o dado e o botão ficam sobre ele.
func _arrange_room() -> void:
	super()
	if room == null or not is_inside_tree():
		return
	var area := get_mobile_hud_metrics().content_rect
	area.end.y = get_viewport_rect().size.y
	room.arrange(area)


# -------------------------------------------------------------------- dado

func _setup_dice() -> void:
	dice_3d.dice_size = DICE_SIZE
	_dice_tray.custom_minimum_size = Vector2(150, 88)
	_dice_tray.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$UI/DiceArea.add_child(_dice_tray)
	$UI/DiceArea.move_child(_dice_tray, 0)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * DICE_SIZE * 1.9
	_dice_shadow.mesh = plane
	_dice_shadow.material_override = MaterialFactory3D.get_contact_shadow()
	add_child(_dice_shadow)
	env_3d.framing_changed.connect(func(_size: Vector2) -> void: _rest_dice())


## Onde o dado descansa: ao lado do botão, no ponto do tampo que fica atrás
## daquele lugar da tela.
func _dice_home() -> Vector3:
	var at := _dice_tray.get_global_rect().get_center()
	if _side_controls():
		at = btn_dice.get_global_rect().get_center() - Vector2(0, 130)
	var y := FLOOR_Y + DICE_SIZE * 0.5
	var ray := env_3d.camera.project_ray_normal(at)
	var from := env_3d.camera.project_ray_origin(at)
	var home := from + ray * ((y - from.y) / ray.y)
	if not _side_controls():
		# Em tela larga o tabuleiro desce até perto do botão; o dado não monta nele.
		home.z = maxf(home.z, (BOARD_SIDE + DICE_SIZE) * 0.5 + 0.12)
	return home


func _rest_dice() -> void:
	if _dice_slide != null and _dice_slide.is_running():
		return
	dice_3d.position = _dice_home()
	_follow_dice()


func _follow_dice() -> void:
	_dice_shadow.position = Vector3(dice_3d.position.x, FLOOR_Y + 0.006, dice_3d.position.z)


## O dado vem do lado de quem joga e assenta no lugar dele. A altura e o giro
## são do Dice3D; aqui anda só o plano da mesa.
func _throw_dice(value: int, duration: float) -> void:
	if _dice_slide != null:
		_dice_slide.kill()
	var home := _dice_home()
	dice_3d.position.y = home.y
	dice_3d.show()
	dice_3d.roll(value, duration)
	if Quality3D.reduced_motion():
		_rest_dice()
		return
	var from := home + Vector3(1.9, 0, -1.3)
	if not _vez_humana():
		from = pawns_root.to_global(_yard_center(current_turn)) * 0.55
	_dice_slide = create_tween()
	_dice_slide.tween_method(func(t: float) -> void:
		dice_3d.position.x = lerpf(from.x, home.x, t)
		dice_3d.position.z = lerpf(from.z, home.z, t)
		_follow_dice(), 0.0, 1.0, duration * 0.85).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _setup_3d_ludo_board() -> void:
	for c in board_root.get_children(): c.queue_free()

	var surface := _new_visual_layer(&"BoardSurface")
	var walnut := MaterialFactory3D.get_wood_walnut()
	_add_mesh(surface, MeshBuilder3D.rounded_box(Vector3(BOARD_SIDE, 0.30, BOARD_SIDE), 0.07),
		Vector3(0, -0.05, 0), _lacquer())
	_add_box(surface, Vector3(9.16 * CELL, 0.02, 9.16 * CELL), Vector3(0, 0.10, 0), MaterialFactory3D.get_gold())
	_add_box(surface, Vector3(9.08 * CELL, 0.02, 9.08 * CELL), Vector3(0, 0.105, 0), walnut)

	var homes := _new_visual_layer(&"HomeZones")
	_home_frames.clear()
	for p in range(4):
		var zone := Node3D.new()
		zone.name = "Home%d" % p
		zone.position = _yard_center(p)
		homes.add_child(zone)
		_home_frames.append(_add_mesh(zone, MeshBuilder3D.rounded_box(Vector3(2.94 * CELL, 0.06, 2.94 * CELL), 0.025),
			Vector3(0, 0.125, 0), _lacquer()))
		_add_mesh(zone, MeshBuilder3D.rounded_box(Vector3(2.72 * CELL, 0.06, 2.72 * CELL), 0.025),
			Vector3(0, 0.133, 0), MaterialFactory3D.get_ceramic(_pale(p, 0.62)))
		for idx in PAWNS_PER_PLAYER:
			var spot := _get_track_position_3d(p, -1, idx) - zone.position
			_add_mesh(zone, MeshBuilder3D.disc_token(0.40, 0.02), Vector3(spot.x, 0.150, spot.z),
				MaterialFactory3D.get_ceramic(Pieces.COLORS[p]))
			_add_mesh(zone, MeshBuilder3D.disc_token(0.37, 0.02), Vector3(spot.x, 0.152, spot.z),
				MaterialFactory3D.get_ceramic(Pieces.CREAM))
		_add_mesh(zone, Pieces.inlay(Pieces.outline(p, 0.20)), Vector3(0, 0.166, 0),
			MaterialFactory3D.get_ceramic(Pieces.COLORS[p]))

	_desenhar_pista()
	_refresh_seats()


## A cor do pátio, clareada para o peão da mesma cor aparecer sobre ela.
func _pale(p: int, amount: float) -> Color:
	return Pieces.COLORS[p].lerp(Pieces.CREAM, amount)


## O mogno da casa sob verniz: mais claro e com reflexo.
func _lacquer() -> StandardMaterial3D:
	if _varnish == null:
		_varnish = MaterialFactory3D.get_wood_mahogany().duplicate()
		_varnish.albedo_color = Color(1.75, 1.25, 1.05)
		_varnish.roughness = 0.24
		_varnish.clearcoat_enabled = true
		_varnish.clearcoat = 0.8
		_varnish.clearcoat_roughness = 0.08
	return _varnish


func _add_mesh(parent: Node3D, mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	node.material_override = material
	parent.add_child(node)
	return node


func _add_box(parent: Node3D, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	return _add_mesh(parent, box, at, material)


## O canto de cada cor, no sentido da volta: perto à esquerda, longe à esquerda,
## longe à direita, perto à direita.
func _corner(p: int) -> Vector3:
	return Vector3(-1 if p < 2 else 1, 0, 1 if p in [0, 3] else -1)


func _yard_center(p: int) -> Vector3:
	return _corner(p) * CELL * 3.0


func _new_visual_layer(layer_name: StringName) -> Node3D:
	var layer := Node3D.new()
	layer.name = str(layer_name)
	board_root.add_child(layer)
	return layer


func visual_layer(layer_name: StringName) -> Node:
	return board_root.get_node_or_null(NodePath(str(layer_name)))


## As vinte e oito casas da volta, encostadas umas nas outras em cruz, e as
## quatro retas finais. As casas que ninguém captura são só as da reta: elas
## levam o desenho da cor. A largada leva a seta do sentido, porque nela o peão
## ainda pode ser capturado.
func _desenhar_pista() -> void:
	var track := _new_visual_layer(&"Track")
	var lanes := _new_visual_layer(&"FinishLanes")
	var tile := MeshBuilder3D.rounded_box(Vector3(CELL * 0.94, 0.06, CELL * 0.94), 0.022)
	var ink := MaterialFactory3D.get_paper(Pieces.CREAM)
	for i in range(TRACK_LENGTH):
		var at := _get_track_position_3d(0, i, 0)
		var owner_color := START_OFFSETS.find(i)
		var cell := _add_mesh(track, tile, Vector3(at.x, 0.134, at.z), MaterialFactory3D.get_ceramic(
			Pieces.COLORS[owner_color] if owner_color >= 0 else Color("e9d7ae")))
		cell.name = "TrackCell%02d" % i
		if owner_color >= 0:
			_add_mesh(cell, Pieces.inlay(Pieces.arrow(0.22)), Vector3(0, 0.032, 0), ink) \
				.rotation.y = PI - owner_color * PI / 2.0

	for p in range(4):
		var along := p % 2 == 1
		var plank := Vector3(0.70 if along else 0.94, 0.0, 0.94 if along else 0.70) * CELL
		var lane_tile := MeshBuilder3D.rounded_box(Vector3(plank.x, 0.06, plank.z), 0.022)
		for passo in range(1, 5):
			var at := _get_track_position_3d(p, 27 + passo, 0)
			var cell := _add_mesh(lanes, lane_tile, Vector3(at.x, 0.134, at.z),
				MaterialFactory3D.get_ceramic(Pieces.COLORS[p]))
			cell.name = "Finish%d_%d" % [p, passo]
			_add_mesh(cell, Pieces.inlay(Pieces.outline(p, 0.17)), Vector3(0, 0.032, 0), ink)
		# O canto do miolo é o pódio da cor: quem chega fica ali até o fim.
		var podium := _corner(p) * CELL
		_add_mesh(lanes, tile, Vector3(podium.x, 0.134, podium.z),
			MaterialFactory3D.get_ceramic(_pale(p, 0.62)))

	_goal = Node3D.new()
	_goal.name = "GoalMedallion"
	_new_visual_layer(&"Goal").add_child(_goal)
	_add_mesh(_goal, MeshBuilder3D.disc_token(0.33, 0.05), Vector3(0, 0.13, 0), MaterialFactory3D.get_ceramic(TableStyle.GOLD))
	_add_mesh(_goal, MeshBuilder3D.disc_token(0.27, 0.05), Vector3(0, 0.134, 0),
		MaterialFactory3D.get_ceramic(Color("4a1518")))
	_add_mesh(_goal, Pieces.inlay(Pieces.outline(3, 0.20)), Vector3(0, 0.187, 0), MaterialFactory3D.get_ceramic(TableStyle.GOLD))


func _setup_3d_pawns() -> void:
	for c in pawns_root.get_children(): c.queue_free()
	pawns_3d = [[], [], [], []]
	
	for p in range(4):
		for idx in range(PAWNS_PER_PLAYER):
			var pawn := preload("res://shared/3d/Token3D.tscn").instantiate()
			pawn.token_type = "pawn"
			pawns_root.add_child(pawn)
			pawn.mesh_instance.mesh = Pieces.pawn(p)
			pawn.mesh_instance.material_override = null
			pawns_3d[p].append(pawn)

## Os alvos do toque, projetados da propria mesa: os quatro peoes do jogador
## onde estao, e a casa de destino de cada um que pode andar (`"dest_N"`).
## `PawnsRoot` e `BoardRoot` ficam na origem e so giram em rede, para a cor de
## quem joga ficar perto; o picker recebe a posicao no mundo.
## Os assentos que uma pessoa controla neste aparelho.
func _assentos_humanos() -> Array:
	if em_rede:
		return [table.local_index()]
	return [0] if vs_ai else [0, 2]


## Verdadeiro quando quem joga agora esta com o aparelho na mao.
func _vez_humana() -> bool:
	return current_turn in _assentos_humanos()


## O assento que o toque comanda agora.
func _assento() -> int:
	return current_turn if em_rede or _vez_humana() else 0


## De quantos em quantos a vez anda: de um em um com tres maquinas na mesa, de
## dois em dois quando so os quadrantes opostos jogam.
func _passo_da_vez() -> int:
	return 1 if vs_ai else 2


## O assento como numero de jogador, para as frases da mesa compartilhada.
func _numero_do_assento(assento: int) -> int:
	return 1 if assento == 0 else 2


## O jogador trocou o modo: a partida recomeca.
func _on_modo_trocado(novo_vs_ai: bool) -> void:
	vs_ai = novo_vs_ai
	restart_game()


func _setup_picker() -> void:
	picker = DragPicker3D.new()
	add_child(picker)
	picker.attach(env_3d, ALTURA_DA_CASA)
	picker.target_tapped.connect(_on_peao_tocado)
	picker.drag_started.connect(_on_peao_pego)
	picker.drag_moved.connect(_on_peao_movido)
	picker.drag_ended.connect(_on_peao_solto)
	_refresh_picker_targets()


func _refresh_picker_targets() -> void:
	if picker == null:
		return
	var alvos: Dictionary = {}
	var assento := _assento()
	# O anel está no chão. Se outra peça ocupar a casa, o corpo dela
	# continua selecionável acima do anel sem roubar o fim do arrasto.
	for idx in _movable_atual:
		alvos["dest_%d" % int(idx)] = board_root.to_global(_destino_do_peao(int(idx), last_roll))
	for idx in range(PAWNS_PER_PLAYER):
		if players_pawns[assento][idx] >= 32:
			continue
		var base := board_root.to_global(_rest_position(assento, players_pawns[assento][idx], idx))
		var height: float = pawns_3d[assento][idx].token_radius * 2.6 * _rest_scale(assento, players_pawns[assento][idx])
		alvos[idx] = [base + Vector3.UP * height * 0.5, base + Vector3.UP * height, base]
	# O proprio dado rola quando e a vez de rolar: e o objeto da mesa que
	# corresponde ao gesto, e nao so a barra de 320 px no pe da tela.
	if can_roll and _vez_humana() and not game_over:
		alvos["dado"] = _dice_home()
	picker.set_targets(alvos)


## Onde o peao do jogador para com esta tirada: da base entra na casa 0, na
## pista anda o valor do dado.
func _destino_do_peao(idx: int, roll: int) -> Vector3:
	var assento := _assento()
	var pos: int = int(players_pawns[assento][idx])
	var passo: int = 0 if pos == -1 else pos + roll
	return _get_track_position_3d(assento, passo, idx)


## Tocou alguma coisa da mesa. Tres alvos valem: o peao levantado, o anel da
## casa onde ele pararia, e o dado quando e a vez de rolar.
func _on_peao_tocado(id: Variant) -> void:
	if id is int and int(id) in _movable_atual:
		var origin: int = players_pawns[_assento()][id]
		for incoming in _movable_atual:
			if origin >= 0 and _get_track_position_3d(_assento(), origin, id).is_equal_approx(_destino_do_peao(incoming, last_roll)):
				_show_choices(incoming, id)
				return
		_on_pawn_choice_selected(int(id), last_roll)
		return
	if id is String:
		var texto := str(id)
		if texto == "dado":
			_on_btn_dice_pressed()
		elif texto.begins_with("dest_"):
			var idx := int(texto.substr(5))
			if idx in _movable_atual:
				for other in _movable_atual:
					var origin: int = players_pawns[_assento()][other]
					if origin >= 0 and _get_track_position_3d(_assento(), origin, other).is_equal_approx(_destino_do_peao(idx, last_roll)):
						_show_choices(idx, other)
						return
				_on_pawn_choice_selected(idx, last_roll)


func _hide_choices() -> void:
	for button in _choices:
		button.hide()
		for connection in button.pressed.get_connections():
			button.pressed.disconnect(connection.callable)
	btn_dice.show()


func _show_choices(incoming: int, outgoing: int) -> void:
	_hide_choices()
	btn_dice.hide()
	for i in 2:
		var idx := incoming if i == 0 else outgoing
		var start: int = players_pawns[_assento()][idx]
		var button := _choices[i]
		button.text = "⌂ → 0" if start < 0 else "%d → %d" % [start, start + last_roll]
		button.pressed.connect(_on_pawn_choice_selected.bind(idx, last_roll))
		button.show()


func _on_peao_pego(id: Variant) -> void:
	if id is String and str(id) == "dado":
		picker.cancel_drag()
		_on_btn_dice_pressed()
		return
	if not (id is int) or not (int(id) in _movable_atual):
		picker.cancel_drag()
		return
	_drag_idx = int(id)
	var pawn = pawns_3d[_assento()][_drag_idx]
	if pawn and pawn.has_method("set_lift"):
		pawn.set_lift(Tokens3D.LIFT_DRAG)


func _on_peao_movido(_from: Variant, _over: Variant, world: Vector3) -> void:
	if _drag_idx < 0 or world == Vector3.INF:
		return
	var pawn: Node3D = pawns_3d[_assento()][_drag_idx]
	var ponto := pawns_root.to_local(world)
	pawn.position = Vector3(ponto.x, pawn.position.y, ponto.z)


func _on_peao_solto(_from: Variant, to: Variant) -> void:
	var idx: int = _drag_idx
	_drag_idx = -1
	if idx < 0:
		return
	var same_cell := false
	if to is int and idx in _movable_atual:
		var seat := _assento()
		var pos := _get_track_position_3d(seat, players_pawns[seat][to], to)
		same_cell = pos.is_equal_approx(_destino_do_peao(idx, last_roll))
	elif to is String and to.begins_with("dest_"):
		var other := int(to.substr(5))
		same_cell = other in _movable_atual and _destino_do_peao(other, last_roll).is_equal_approx(_destino_do_peao(idx, last_roll))
	if idx in _movable_atual and same_cell:
		_dropped = pawns_3d[_assento()][idx]
		_on_pawn_choice_selected(idx, last_roll)
		return
	# Soltou fora do destino: o peao volta para a casa, continua levantado e a
	# escolha fica de pe, para quem prefere o botao ou um toque.
	var assento := _assento()
	var pawn = pawns_3d[assento][idx]
	pawn.jump_to(_rest_position(assento, players_pawns[assento][idx], idx), 0.3, 0.2)
	if pawn.has_method("set_lift"):
		pawn.set_lift(Tokens3D.LIFT_SELECTED)


func _get_track_position_3d(p: int, step_val: int, pawn_idx: int) -> Vector3:
	if step_val == -1: # Na base
		return _yard_center(p) + Vector3(-0.45 + (pawn_idx % 2) * 0.90, PAWN_Y, -0.45 + (pawn_idx / 2) * 0.90)
	if step_val >= 32:
		return Vector3(0, PAWN_Y, 0)
	var cell := Vector2(0, 0.85 + (31 - step_val) * 0.75)
	var turns := p
	if step_val < TRACK_LENGTH:
		var abs_idx: int = (step_val + START_OFFSETS[p]) % TRACK_LENGTH
		cell = QUARTER[abs_idx % QUARTER.size()]
		turns = abs_idx / QUARTER.size()
	for i in turns:
		cell = Vector2(-cell.y, cell.x)
	return Vector3(cell.x * CELL, PAWN_Y, cell.y * CELL)


## Onde o peão fica desenhado: igual à casa, menos quem a divide com outro da
## cor e quem chegou, que sai do centro para o pódio.
func _rest_position(p: int, step: int, idx: int) -> Vector3:
	if step < 32:
		var at := _get_track_position_3d(p, step, idx)
		var count: int = players_pawns[p].count(step)
		if step < 0 or count < 2:
			return at
		var place: int = players_pawns[p].slice(0, idx).count(step)
		if count == 2:
			return at + Vector3(-1, 0, -1) * PAIR_OFFSET * (1.0 if place == 0 else -1.0)
		return at + Vector3(-1 + (place % 2) * 2, 0, -1 + (place / 2) * 2) * CROWD_OFFSET
	return _corner(p) * CELL + Vector3(-0.17 + (idx % 2) * 0.34, PAWN_Y, -0.17 + (idx / 2) * 0.34)


func _rest_scale(p: int, step: int) -> float:
	if step >= 32:
		return FINISHED_SCALE
	var count: int = players_pawns[p].count(step)
	if step < 0 or count < 2:
		return 1.0
	return PAIR_SCALE if count == 2 else CROWD_SCALE


func _start_new_game() -> void:
	picker.cancel_drag()
	_hide_choices()
	game_over = false
	current_turn = 0
	last_roll = 0
	can_roll = true
	ai_level = DifficultyManager.get_level(game_id)
	btn_restart.hide()
	shell.timer.reset()
	shell.timer.start()
	_sentar()
	
	players_pawns = [
		[-1, -1, -1, -1],
		[-1, -1, -1, -1],
		[-1, -1, -1, -1],
		[-1, -1, -1, -1]
	]
	tentativas_restantes = TENTATIVAS_NA_BASE
	_movable_atual = []
	_drag_idx = -1
	if halos:
		halos.clear()
	
	# Peao de assento que nao joga sai da mesa: parado na base ele parece peao
	# esquecido, e nao cadeira vazia.
	var jogando := _assentos_humanos() if not vs_ai else [0, 1, 2, 3]
	for assento in range(4):
		for pawn in pawns_3d[assento]:
			if pawn:
				pawn.visible = assento in jogando

	dice_3d.show()
	dice_3d.cancel_roll()
	if _dice_slide != null:
		_dice_slide.kill()
	_rest_dice()
	dice_3d.set_value_immediate(6)
	for seat in seats:
		seat.winner = false
		seat.play(TableSeat.Kind.REST)
	btn_dice.text = tr("LUDO_BTN_ROLL")
	btn_dice.disabled = false
	set_status(tr("LUDO_YOUR_TURN") if vs_ai else tr("TURN_PLAYER") % 1)
	_sync_pawns_positions(true)
	_refresh_picker_targets()
	if em_rede:
		_net_pedir_dado()


## Quem senta em cada cor. Fora da rede o tabuleiro fica como sempre; em rede
## ele gira até a base da pessoa daqui ficar perto dela, à esquerda.
func _sentar() -> void:
	em_rede = net_active()
	_espera = Espera.NADA
	_pedido_da_maquina += 1
	if em_rede:
		vs_ai = true
	table = SeatTable.for_game(self, 4, vs_ai)
	sync = MatchSync.new(self, table)
	sync.start()
	if top_bar != null:
		if em_rede:
			top_bar.esconder_modo()
		else:
			top_bar.oferecer_modo(vs_ai)
	board_root.rotation.y = table.local_index() * PI / 2.0 if em_rede else 0.0
	pawns_root.rotation.y = board_root.rotation.y
	_refresh_seats()


## Peoes que chegaram ao centro, o unico placar que o Ludo tem -- e o unico
## jogo da casa que nao mostrava numero nenhum na tela ate agora. Sao quatro
## cores, mas a barra tem dois lados: do outro vai a cor da IA que esta na
## frente, que e com quem o jogador esta perdendo ou ganhando.
func _pintar_placar() -> void:
	var em_casa := func(p: int) -> int:
		var n := 0
		for idx in range(PAWNS_PER_PLAYER):
			if players_pawns[p][idx] >= 32:
				n += 1
		return n
	var time_str := "%02d:%02d" % [shell.timer.get_time() / 60, shell.timer.get_time() % 60]
	if em_rede:
		var eu := table.local_index()
		var rival := table.next(eu)
		for p in range(4):
			if p != eu and em_casa.call(p) > em_casa.call(rival):
				rival = p
		set_duel_score("%d/%d" % [em_casa.call(eu), PAWNS_PER_PLAYER],
			"%d/%d" % [em_casa.call(rival), PAWNS_PER_PLAYER],
			"SCORE_YOU", table.display_name(rival, self))
		shell.set_level(tr("NET_TITLE") + "  •  " + time_str)
		return
	if not vs_ai:
		# Mesa de dois: o placar e vermelho contra verde, nao voce contra a maquina.
		set_duel_score("%d/%d" % [em_casa.call(0), PAWNS_PER_PLAYER],
			"%d/%d" % [em_casa.call(2), PAWNS_PER_PLAYER],
			"SCORE_PLAYER_1", "SCORE_PLAYER_2")
		shell.set_level(tr("MODE_LABEL") % tr("MODE_TWO_PLAYERS") + "  •  " + time_str)
		return
	var melhor_ia := 0
	for p in range(1, 4):
		melhor_ia = maxi(melhor_ia, em_casa.call(p))
	set_duel_score("%d/%d" % [em_casa.call(0), PAWNS_PER_PLAYER],
		"%d/%d" % [melhor_ia, PAWNS_PER_PLAYER])
	shell.set_level(DifficultyManager.label_for(game_id) + "  •  " + time_str)

func _badge(text: String, at: Vector3) -> void:
	var label := Label3D.new()
	label.text = text
	label.position = at
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 64
	label.outline_size = 16
	label.pixel_size = 0.0048
	board_root.add_child(label)
	_badges.append(label)


func _refresh_badges() -> void:
	for label in _badges:
		label.queue_free()
	_badges.clear()
	for p in range(4):
		if not vs_ai and p not in [0, 2]:
			continue
		if not vs_ai:
			_badge(tr("SCORE_PLAYER_1").left(1).to_upper() + str(_numero_do_assento(p)),
				_yard_center(p) + Vector3(0, 0.2, 0.82))
	var marked := []
	for idx in _movable_atual:
		var dest := _destino_do_peao(idx, last_roll)
		if dest in marked:
			continue
		marked.append(dest)
		var symbol := "↑" if players_pawns[_assento()][idx] < 0 else "•"
		if dest == Vector3(0, PAWN_Y, 0):
			symbol = "★"
		for p in 4:
			for step in players_pawns[p]:
				if step >= 0 and step < 32 and dest.is_equal_approx(_get_track_position_3d(p, step, 0)):
					symbol = "+" if p == _assento() else "×"
		_badge(symbol, dest)


func _sync_pawns_positions(immediate: bool = false) -> void:
	_pintar_placar()
	_refresh_badges()
	_refresh_seats()
	var arrival := 0.0
	var sent_home := []
	var crowded := []
	for p in range(4):
		for idx in range(PAWNS_PER_PLAYER):
			var step: int = players_pawns[p][idx]
			var before: int = _shown[p][idx]
			_shown[p][idx] = step
			var pawn: Token3D = pawns_3d[p][idx]
			pawn.visible = vs_ai or p in [0, 2]
			var spot := _rest_position(p, step, idx)
			var moved_over: bool = _spots.get(pawn, spot) != spot
			_spots[pawn] = spot
			if immediate:
				pawn.slide_to(spot, 0.0)
				pawn.scale = Vector3.ONE * _rest_scale(p, step)
				pawn.set_lift(0.0, 0.0)
			elif step > before:
				arrival = maxf(arrival, _walk(p, idx, before, step))
			elif step < before:
				sent_home.append([p, idx])
			elif moved_over:
				crowded.append([p, idx])
	# Quem foi capturado só sai da casa quando o outro cai em cima.
	for who: Array in sent_home:
		_send_home(who[0], who[1], arrival)
	for who: Array in crowded:
		_make_room(who[0], who[1], arrival)
	_dropped = null
	_refresh_picker_targets()


## Quem já estava na casa cede ou retoma o lugar quando o outro chega ou sai.
func _make_room(p: int, idx: int, delay: float) -> void:
	var pawn: Token3D = pawns_3d[p][idx]
	var step: int = players_pawns[p][idx]
	var size := Vector3.ONE * _rest_scale(p, step)
	if Quality3D.reduced_motion():
		pawn.slide_to(_rest_position(p, step, idx), 0.0)
		pawn.scale = size
		return
	pawn.slide_to(pawn.position, 0.0)
	var tween := pawn.create_tween()
	pawn._move_tween = tween
	tween.tween_interval(maxf(0.0, delay - 0.14))
	tween.tween_property(pawn, "position", _rest_position(p, step, idx), 0.14)
	tween.parallel().tween_property(pawn, "scale", size, 0.14)


## O peão salta casa a casa. Devolve em quanto tempo ele chega.
func _walk(p: int, idx: int, from: int, to: int) -> float:
	var pawn: Token3D = pawns_3d[p][idx]
	pawn.set_lift(0.0)
	var stops: Array[Vector3] = []
	if pawn != _dropped:
		for step in range(from + 1, to):
			stops.append(_get_track_position_3d(p, step, idx))
	stops.append(_get_track_position_3d(p, to, idx) if to >= 32 else _rest_position(p, to, idx))
	if Quality3D.reduced_motion():
		pawn.slide_to(_rest_position(p, to, idx), 0.0)
		pawn.scale = Vector3.ONE * _rest_scale(p, to)
		return 0.0
	pawn.slide_to(pawn.position, 0.0)
	var tween := pawn.create_tween()
	pawn._move_tween = tween
	var at := pawn.position
	var time := 0.0
	for i in stops.size():
		var stop := stops[i]
		var leaving := from < 0 or pawn == _dropped
		var beat := 0.34 if leaving else HOP_TIME
		tween.tween_method(_hop.bind(pawn, at, stop, 0.8 if from < 0 else HOP_HEIGHT), 0.0, 1.0, beat)
		var size := _rest_scale(p, to) if i == stops.size() - 1 and to < 32 else 1.0
		tween.parallel().tween_property(pawn, "scale", Vector3.ONE * size, beat)
		time += beat
		at = stop
	if to >= 32:
		tween.tween_callback(_cheer_arrival.bind(p))
		tween.tween_interval(0.22)
		tween.tween_method(_hop.bind(pawn, at, _rest_position(p, to, idx), 0.7), 0.0, 1.0, 0.36)
		tween.parallel().tween_property(pawn, "scale", Vector3.ONE * FINISHED_SCALE, 0.36)
	return time


func _hop(t: float, pawn: Node3D, from: Vector3, to: Vector3, height: float) -> void:
	pawn.position = from.lerp(to, t) + Vector3.UP * height * 4.0 * t * (1.0 - t)


func _send_home(p: int, idx: int, delay: float) -> void:
	var pawn: Token3D = pawns_3d[p][idx]
	var home := _rest_position(p, -1, idx)
	pawn.scale = Vector3.ONE
	var victim := _seat_of(p)
	if victim != null:
		victim.play(TableSeat.Kind.LOSS, delay)
	var hunter := _seat_of(current_turn)
	if hunter != null:
		hunter.play(TableSeat.Kind.WIN, delay)
	if Quality3D.reduced_motion():
		pawn.slide_to(home, 0.0)
		return
	pawn.slide_to(pawn.position, 0.0)
	var tween := pawn.create_tween()
	pawn._move_tween = tween
	tween.tween_interval(maxf(0.0, delay - 0.05))
	tween.tween_method(_hop.bind(pawn, pawn.position, home, 1.5), 0.0, 1.0, 0.5)


## A chegada: a medalha pula e um aro da cor se abre sobre o miolo.
func _cheer_arrival(p: int) -> void:
	var beat := _goal.create_tween()
	beat.tween_property(_goal, "scale", Vector3(1.35, 1.6, 1.35), 0.12)
	beat.tween_property(_goal, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.30
	torus.outer_radius = 0.40
	var wave := _add_mesh(board_root, torus, Vector3(0, 0.24, 0),
		MaterialFactory3D.get_ceramic(Pieces.COLORS[p].lightened(0.15)))
	var spread := wave.create_tween()
	spread.tween_property(wave, "scale", Vector3(3.6, 1.0, 3.6), 0.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	spread.parallel().tween_property(wave, "transparency", 1.0, 0.5).set_ease(Tween.EASE_IN)
	spread.tween_callback(wave.queue_free)
	var seat := _seat_of(p)
	if seat != null:
		seat.play(TableSeat.Kind.WIN)


func _on_btn_dice_pressed() -> void:
	if not can_roll or game_over or not _vez_humana(): return
	if em_rede:
		_net_jogar({"roll": randi_range(1, 6)})
		return
	can_roll = false
	btn_dice.disabled = true
	_refresh_picker_targets()
	
	var rolled := randi_range(1, 6)
	set_status(tr("LUDO_ROLLING"))
	_throw_dice(rolled, 0.75)

func _on_dice_roll_finished(val: int) -> void:
	# A partida em rede pode acabar com o dado no ar.
	if game_over:
		return
	last_roll = val
	btn_dice.text = tr("LUDO_DICE_VALUE") % last_roll
	
	if em_rede:
		_net_dado_parou()
	elif _vez_humana():
		_handle_player_roll(last_roll)
	else:
		_handle_ai_roll(last_roll)

## Peoes do jogador que podem andar com este dado. Base so sai no 6, e o peao
## que ja anda nao pode passar da casa 32.
func _movable_pawns(p: int, roll: int) -> Array:
	var movable: Array = []
	for idx in range(PAWNS_PER_PLAYER):
		var pos = players_pawns[p][idx]
		if pos == -1 and roll == 6: movable.append(idx)
		elif pos >= 0 and pos + roll <= 32: movable.append(idx)
	return movable


## Verdadeiro quando os quatro peoes do lado ainda estao na base -- e so nesse
## caso a regra das tres tiradas vale.
func _todos_na_base(p: int) -> bool:
	for idx in range(PAWNS_PER_PLAYER):
		if players_pawns[p][idx] != -1:
			return false
	return true


func _handle_player_roll(roll: int) -> void:
	var round_id := _round_serial
	last_roll = roll
	var assento := _assento()
	var movable: Array = _movable_pawns(assento, roll)

	if movable.is_empty():
		# Tudo na base e o dado nao deu 6: a regra oficial da mais uma tirada,
		# ate tres. Sem isto a abertura travava rodada apos rodada sem que nada
		# se mexesse na tela.
		tentativas_restantes -= 1
		if _todos_na_base(assento) and tentativas_restantes > 0:
			set_status(tr("LUDO_TRY_AGAIN") % [roll, tentativas_restantes])
			can_roll = true
			btn_dice.disabled = false
			_refresh_picker_targets()
			return
		set_status(tr("NO_MOVES_WITH") % roll)
		await get_tree().create_timer(0.9).timeout
		if not _same_round(round_id):
			return
		_next_turn()
	elif movable.size() == 1:
		_move_player_pawn(movable[0], roll)
	else:
		set_status(tr("LUDO_PICK_PAWN"))
		# Quem pode andar levanta e acende o anel na casa de destino: e o
		# tabuleiro que faz a pergunta, e a resposta e um toque nele.
		_levantar_peoes(movable)

## Levanta os peoes do jogador que podem andar e baixa o resto; acende o anel
## na casa onde cada um deles pararia, e poe essas casas entre os alvos do
## arrasto.
func _levantar_peoes(indices: Array) -> void:
	_hide_choices()
	_movable_atual = indices.duplicate()
	_refresh_badges()
	var assento := _assento()
	for idx in range(PAWNS_PER_PLAYER):
		var pawn = pawns_3d[assento][idx]
		if pawn and pawn.has_method("set_lift"):
			pawn.set_lift(Tokens3D.LIFT_SELECTED if idx in indices else 0.0)
		if halos == null:
			continue
		if idx in indices:
			var casa := _destino_do_peao(idx, last_roll)
			halos.move_target(idx, Vector3(casa.x, ALTURA_DA_CASA, casa.z))
			halos.light(idx, Tokens3D.COLOR_VALID)
		else:
			halos.light(idx, Color.TRANSPARENT)
	_refresh_picker_targets()

func _on_pawn_choice_selected(pawn_idx: int, roll: int) -> void:
	_levantar_peoes([])
	if em_rede:
		_net_jogar({"pawn": pawn_idx})
		return
	_move_player_pawn(pawn_idx, roll)

func _move_player_pawn(idx: int, roll: int) -> void:
	var assento := _assento()
	var pos = players_pawns[assento][idx]
	if pos == -1: players_pawns[assento][idx] = 0
	else: players_pawns[assento][idx] += roll
	
	if AudioManager:
		AudioManager.play_piece_place()
	var notice := _check_captures(assento, idx)
	_sync_pawns_positions()
	
	if _check_win(assento): return
	
	if roll == 6:
		set_status(notice + tr("LUDO_ROLLED_SIX"))
		can_roll = true
		btn_dice.disabled = false
		_refresh_picker_targets()
	else:
		_next_turn(notice)

func _next_turn(notice := "") -> void:
	var round_id := _round_serial
	current_turn = (current_turn + _passo_da_vez()) % 4
	if _vez_humana():
		set_status(notice + (tr("LUDO_YOUR_TURN") if vs_ai else tr("TURN_PLAYER") % _numero_do_assento(current_turn)))
		tentativas_restantes = TENTATIVAS_NA_BASE
		can_roll = true
		btn_dice.disabled = false
		_refresh_picker_targets()
	else:
		set_status(notice + tr("NET_THEIR_TURN") % OPPONENTS[current_turn - 1])
		can_roll = false
		btn_dice.disabled = true
		await get_tree().create_timer(0.6).timeout
		if not _same_round(round_id):
			return
		var ai_roll := randi_range(1, 6)
		_throw_dice(ai_roll, 0.6)

func _handle_ai_roll(roll: int) -> void:
	var round_id := _round_serial
	var p := current_turn
	var chosen := LudoAI.choose_pawn(players_pawns, p, roll, START_OFFSETS, ai_level)

	var notice := ""
	if chosen >= 0:
		if players_pawns[p][chosen] == -1: players_pawns[p][chosen] = 0
		else: players_pawns[p][chosen] += roll
		notice = _check_captures(p, chosen)
		_sync_pawns_positions()
		
	if _check_win(p): return
	
	if roll == 6:
		set_status(notice + tr("LUDO_ROLLED_SIX_AGAIN") % OPPONENTS[p - 1])
		await get_tree().create_timer(0.6).timeout
		if not _same_round(round_id):
			return
		var ai_roll := randi_range(1, 6)
		_throw_dice(ai_roll, 0.6)
	else:
		_next_turn(notice)

func _check_captures(active_p: int, active_idx: int) -> String:
	var notice := ""
	var active_pos = players_pawns[active_p][active_idx]
	if active_pos < 0 or active_pos >= 28: return ""
	
	var active_abs = (active_pos + START_OFFSETS[active_p]) % TRACK_LENGTH
	
	for other_p in range(4):
		if other_p == active_p: continue
		for other_idx in range(PAWNS_PER_PLAYER):
			var other_pos = players_pawns[other_p][other_idx]
			if other_pos >= 0 and other_pos < 28:
				var other_abs = (other_pos + START_OFFSETS[other_p]) % TRACK_LENGTH
				if active_abs == other_abs:
					# Captura! Peão adversário volta para a base
					players_pawns[other_p][other_idx] = -1
					notice = tr("LUDO_CAPTURED") + " "
					if AudioManager:
						AudioManager.play_capture()
	return notice

func _check_win(p: int) -> bool:
	var all_finished: bool = true
	for idx in range(PAWNS_PER_PLAYER):
		if players_pawns[p][idx] < 32:
			all_finished = false
			break
	if all_finished:
		shell.timer.stop()
		for i in seats.size():
			seats[i].react(1 if _seat_color(i) == p else -1, 0.8)
		if em_rede:
			var venci := table.is_local(p)
			finish_game(tr("RESULT_YOU_WIN") if venci else tr("NET_OPPONENT_WINS") % _nome_da_cor(p),
				venci, {"time": shell.timer.get_time(), "mode": "online"})
			return true
		if not vs_ai:
			# Os dois estao na mesma mesa: o cartao anuncia o lado.
			var numero := _numero_do_assento(p)
			finish_game(tr("PLAYER_WINS") % numero, numero == 1,
				{"time": shell.timer.get_time(), "mode": "versus"})
			return true
		if p == 0:
			finish_game(tr("LUDO_WIN"), true, {"time": shell.timer.get_time(), "xp": 100})
		else:
			finish_game(tr("LUDO_LOSE") % OPPONENTS[p - 1])
		return true
	return false


# ------------------------------------------------------------ partida em rede
#
# Uma jogada são até duas mensagens: `{"roll": 1..6}`, o dado de quem joga, e
# `{"pawn": 0..3}` quando mais de um peão pode andar. Com um só, ou nenhum,
# todos os aparelhos chegam à mesma conta e nada mais viaja. As quatro cores
# seguem a mesma regra, inclusive as três tiradas com tudo na base, para a
# máquina que assume uma cadeira continuar do ponto em que a pessoa parou.

## A jogada produzida aqui, da pessoa ou da máquina: sai pela rede e entra na
## mesa pelo mesmo caminho das que chegam.
func _net_jogar(lance: Dictionary) -> void:
	sync.send(current_turn, lance)
	_net_aplicar(current_turn, lance)


func _on_net_move(payload: Dictionary) -> void:
	if not em_rede:
		return
	var act := sync.accept(payload)
	if not act.is_empty():
		_net_aplicar(act["seat"], act["a"])


## Fora da vez, dado que não existe ou peão que não pode andar: nada muda.
func _net_aplicar(cor: int, lance: Dictionary) -> void:
	if game_over or cor != current_turn:
		return
	var dado: Variant = lance.get("roll")
	var peao: Variant = lance.get("pawn")
	if _espera == Espera.DADO and dado is int and dado >= 1 and dado <= 6:
		_espera = Espera.NADA
		can_roll = false
		btn_dice.disabled = true
		_refresh_picker_targets()
		dice_3d.show()
		if _vez_humana():
			set_status(tr("LUDO_ROLLING"))
		_throw_dice(dado, 0.75)
	elif _espera == Espera.PEAO and peao is int and peao in _movable_pawns(cor, last_roll):
		_net_mover(peao)


func _net_dado_parou() -> void:
	var podem := _movable_pawns(current_turn, last_roll)
	if podem.size() == 1:
		_net_mover(podem[0])
		return
	if podem.size() > 1:
		_espera = Espera.PEAO
		if _vez_humana():
			set_status(tr("LUDO_PICK_PAWN"))
			_levantar_peoes(podem)
		_net_chamar_maquina()
		return
	tentativas_restantes -= 1
	if _todos_na_base(current_turn) and tentativas_restantes > 0:
		_net_pedir_dado(tr("LUDO_TRY_AGAIN") % [last_roll, tentativas_restantes] if _vez_humana() else "")
		return
	set_status(tr("NO_MOVES_WITH") % last_roll)
	var round_id := _round_serial
	await get_tree().create_timer(0.9).timeout
	if _same_round(round_id) and not game_over:
		_net_passar_a_vez()


func _net_mover(peao: int) -> void:
	var cor := current_turn
	_espera = Espera.NADA
	players_pawns[cor][peao] = LudoAI.destino(players_pawns[cor][peao], last_roll)
	if AudioManager:
		AudioManager.play_piece_place()
	var aviso := _check_captures(cor, peao)
	_sync_pawns_positions()
	if _check_win(cor):
		return
	if last_roll == 6:
		_net_pedir_dado(aviso + (tr("LUDO_ROLLED_SIX") if _vez_humana()
			else tr("LUDO_ROLLED_SIX_AGAIN") % _nome_da_cor(cor)))
	else:
		_net_passar_a_vez(aviso)


func _net_passar_a_vez(aviso := "") -> void:
	current_turn = table.next(current_turn)
	tentativas_restantes = TENTATIVAS_NA_BASE
	_net_pedir_dado(aviso + _net_frase_da_vez())


func _net_pedir_dado(frase := "") -> void:
	_espera = Espera.DADO
	can_roll = _vez_humana()
	btn_dice.disabled = not can_roll
	if can_roll:
		btn_dice.text = tr("LUDO_BTN_ROLL")
	set_status(frase if frase != "" else _net_frase_da_vez())
	_refresh_picker_targets()
	_net_chamar_maquina()


## A máquina só pensa no aparelho do anfitrião; nos outros a jogada dela chega
## pela rede.
func _net_chamar_maquina() -> void:
	_pedido_da_maquina += 1
	if game_over or _espera == Espera.NADA or not table.ai_runs_here(current_turn):
		return
	var pedido := _pedido_da_maquina
	await get_tree().create_timer(0.6).timeout
	if pedido != _pedido_da_maquina or game_over or not is_inside_tree():
		return
	if _espera == Espera.DADO:
		_net_jogar({"roll": randi_range(1, 6)})
	else:
		_net_jogar({"pawn": LudoAI.choose_pawn(players_pawns, current_turn, last_roll, START_OFFSETS, ai_level)})


func net_busy() -> bool:
	return em_rede and not game_over and _espera == Espera.NADA


## A máquina assume a cor de quem saiu. Se quem saiu era o anfitrião, este
## aparelho pode ter passado a responder por qualquer cor da máquina.
func _on_net_player_left(seat: int) -> void:
	if not em_rede:
		return
	table.seat_left(seat - 1)
	if game_over:
		return
	_pintar_placar()
	_refresh_badges()
	set_status(tr("NET_AI_TOOK_OVER") % net_name(seat))
	_net_chamar_maquina()


func _net_frase_da_vez() -> String:
	if _vez_humana():
		return "%s (%s)" % [tr("NET_YOUR_TURN"), _cor_por_extenso(current_turn)]
	return tr("NET_THEIR_TURN") % _nome_da_cor(current_turn)


func _cor_por_extenso(cor: int) -> String:
	return tr(["COLOR_RED", "COLOR_BLUE", "COLOR_GREEN", "COLOR_YELLOW"][cor])


func _nome_da_cor(cor: int) -> String:
	return "%s (%s)" % [table.display_name(cor, self), _cor_por_extenso(cor)]


func net_waiting_me() -> bool:
	return _vez_humana() and _espera != Espera.NADA
