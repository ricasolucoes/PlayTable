class_name Card3D
extends TableItem3D

## Card3D: Carta de baralho com espessura, face impressa e peso no movimento.
##
## A carta e uma malha de duas superficies compartilhada por todo o baralho; o
## que muda de uma carta para outra e apenas o material da face, que aponta
## para uma celula do CardAtlas3D. Ver CardAtlas3D para o porque do atlas.
##
## De frente para cima a face olha para +Y. Virar e girar 180 graus em Z, o que
## mantem o eixo maior da carta parado -- girar em X faria a carta "rolar" para
## a frente, que nao e como se vira uma carta na mao.

signal card_clicked(card: Card3D)

@export var rank: String = "A"
@export var suit: String = CardArt2D.SUIT_SPADE
@export var is_face_up: bool = false

## De onde saem as faces. Trocado pelo Cartas Coloridas por UnoCardAtlas3D: o
## baralho dele nao tem naipe nem figura, e pedir uma carta de UNO ao atlas
## frances devolvia um 7 de espadas onde devia estar um 7 vermelho. Os dois
## atlas tem a mesma interface (ensure_built, is_ready, back_uv, rim_uv,
## face_material, body_material), entao aqui nada mais precisa saber qual e.
##
## Trocar so vale ANTES de a carta entrar na arvore.
var atlas: Object = CardAtlas3D

@onready var mesh_instance: MeshInstance3D = $MeshInstance3D
@onready var contact_shadow: MeshInstance3D = $ContactShadow
@onready var picker: Area3D = $Picker
@onready var picker_shape: CollisionShape3D = $Picker/CollisionShape3D

var custom_data: Dictionary = {}

var _move_tween: Tween
var _ready_done: bool = false
static var _warned_atlas_failures: Dictionary = {}

func _ready() -> void:
	_setup_collision()
	_setup_contact_shadow()
	apply_fallback_visuals()
	var atlas_ready: bool = await atlas.ensure_built(self)
	if not is_instance_valid(self):
		return
	_ready_done = true
	if atlas_ready:
		_update_visuals()
	else:
		_warn_atlas_failure()

func setup(p_rank: String, p_suit: String, p_face_up: bool = false) -> void:
	rank = p_rank
	suit = CardArt2D.suit_code(p_suit) if atlas == CardAtlas3D else p_suit
	is_face_up = p_face_up
	if _ready_done:
		if atlas.is_ready():
			_update_visuals()
		else:
			apply_fallback_visuals()
	else:
		rotation_degrees.z = 0.0 if is_face_up else 180.0

func apply_fallback_visuals() -> void:
	if mesh_instance == null:
		return
	mesh_instance.mesh = MeshBuilder3D.card_mesh(
		Tokens3D.CARD_WIDTH, Tokens3D.CARD_LENGTH, Tokens3D.CARD_THICKNESS,
		Rect2(0.0, 0.0, 1.0, 1.0), Rect2(0.25, 0.25, 0.5, 0.5))
	# Até o atlas carregar, o baralho inteiro compartilha só dois materiais.
	var paper := Color(0.96, 0.97, 0.99) if is_face_up else Color(0.08, 0.18, 0.32)
	mesh_instance.set_surface_override_material(0, MaterialFactory3D.get_paper(paper))
	mesh_instance.set_surface_override_material(1, MaterialFactory3D.get_ivory())
	rotation_degrees.z = 0.0 if is_face_up else 180.0

func has_visible_visual() -> bool:
	return mesh_instance != null and mesh_instance.mesh != null \
		and mesh_instance.get_surface_override_material(0) != null

func _warn_atlas_failure() -> void:
	var key := "uno" if atlas == UnoCardAtlas3D else "standard"
	if _warned_atlas_failures.has(key):
		return
	_warned_atlas_failures[key] = true
	var detail: String = str(atlas.last_error()) if atlas.has_method("last_error") else "erro desconhecido"
	push_warning("Card3D manteve o fallback porque o atlas %s falhou: %s" % [key, detail])

func _update_visuals() -> void:
	if mesh_instance == null or not atlas.is_ready():
		return
	mesh_instance.mesh = MeshBuilder3D.card_mesh(
		Tokens3D.CARD_WIDTH, Tokens3D.CARD_LENGTH, Tokens3D.CARD_THICKNESS,
		atlas.back_uv(), atlas.rim_uv())
	mesh_instance.set_surface_override_material(0, atlas.face_material(rank, suit))
	mesh_instance.set_surface_override_material(1, atlas.body_material())
	rotation_degrees.z = 0.0 if is_face_up else 180.0

func _setup_collision() -> void:
	if picker_shape == null:
		return
	var box := BoxShape3D.new()
	box.size = Vector3(Tokens3D.CARD_WIDTH, maxf(Tokens3D.CARD_THICKNESS, 0.05), Tokens3D.CARD_LENGTH)
	picker_shape.shape = box

func _setup_contact_shadow() -> void:
	_apply_contact_shadow(contact_shadow,
		Vector2(Tokens3D.CARD_WIDTH * 1.30, Tokens3D.CARD_LENGTH * 1.22),
		-Tokens3D.CARD_THICKNESS * 0.5 - 0.002)

# ---------------------------------------------------------------------------
# Movimento
# ---------------------------------------------------------------------------

## Vira a carta. O pequeno salto no meio existe porque virar uma carta na mesa
## exige levanta-la da superficie -- sem ele a carta atravessa a mesa.
func flip(face_up: bool, duration: float = Tokens3D.DUR_NORMAL) -> void:
	if is_face_up == face_up:
		return
	is_face_up = face_up
	var target_z: float = 0.0 if is_face_up else 180.0
	var d := Quality3D.duration(duration)
	if d <= 0.0:
		rotation_degrees.z = target_z
		return

	var spin := create_tween()
	spin.tween_property(self, "rotation_degrees:z", target_z, d) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)

	var base_y := position.y
	var hop := create_tween()
	hop.tween_property(self, "position:y", base_y + Tokens3D.ARC_SHORT * 0.5, d * 0.5) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	hop.tween_property(self, "position:y", base_y, d * 0.5) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

## Distribuicao: a carta viaja da mao do carteador ate o lugar dela, com um
## arco baixo e uma leve inclinacao -- nao teleporta nem desliza reta.
func deal_to(target_pos: Vector3, target_rot_y: float = 0.0,
		duration: float = Tokens3D.DUR_SLOW) -> void:
	_kill(_move_tween)
	var d := Quality3D.duration(duration)
	if d <= 0.0:
		position = target_pos
		rotation_degrees.y = target_rot_y
		return

	_move_tween = create_tween()
	_move_tween.set_parallel(true)
	_move_tween.tween_property(self, "position:x", target_pos.x, d).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_move_tween.tween_property(self, "position:z", target_pos.z, d).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_move_tween.tween_property(self, "rotation_degrees:y", target_rot_y, d).set_trans(Tween.TRANS_SINE)

	var peak: float = maxf(position.y, target_pos.y) + Tokens3D.ARC_SHORT
	var arc := create_tween()
	arc.tween_property(self, "position:y", peak, d * 0.42) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	arc.tween_property(self, "position:y", target_pos.y, d * 0.58) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

func reject() -> void:
	# A raiz ainda pode estar indo para o novo lugar na mão.
	if mesh_instance:
		_shake(mesh_instance, 0.0)


## Deslocamento sem arco: reorganizar a mao, empilhar, encaixar na fundacao.
func move_to(target_pos: Vector3, duration: float = Tokens3D.DUR_NORMAL) -> void:
	_kill(_move_tween)
	var d := Quality3D.duration(duration)
	if d <= 0.0:
		position = target_pos
		return
	_move_tween = create_tween()
	Tokens3D.ease_travel(_move_tween)
	_move_tween.tween_property(self, "position", target_pos, d)

# ---------------------------------------------------------------------------
# Estados
# ---------------------------------------------------------------------------

## Levanta a carta da mesa. Quem sobe e a malha, nao o no raiz: assim a sombra
## de contato fica no lugar onde a carta estava, cresce e clareia -- que e o que
## comunica altura. Se a raiz subisse, a sombra subiria junto e a carta pareceria
## apenas maior.
func set_lift(amount: float, duration: float = Tokens3D.DUR_FAST) -> void:
	if is_equal_approx(_lift, amount):
		return
	_lift = amount
	var spread: float = 1.0 + amount * 1.8
	var d := Quality3D.duration(duration)

	if d <= 0.0:
		if mesh_instance:
			mesh_instance.position.y = amount
		if contact_shadow:
			contact_shadow.scale = Vector3(spread, 1.0, spread)
			contact_shadow.transparency = clampf(amount * 1.4, 0.0, 0.6)
		return

	var tw := create_tween()
	tw.set_parallel(true)
	Tokens3D.ease_lift(tw)
	if mesh_instance:
		tw.tween_property(mesh_instance, "position:y", amount, d)
	if contact_shadow:
		tw.tween_property(contact_shadow, "scale", Vector3(spread, 1.0, spread), d)
		tw.tween_property(contact_shadow, "transparency", clampf(amount * 1.4, 0.0, 0.6), d)

func _on_picker_input_event(_camera: Node, event: InputEvent, _pos: Vector3, _normal: Vector3, _shape: int) -> void:
	var pressed := false
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		pressed = mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT
	elif event is InputEventScreenTouch:
		pressed = (event as InputEventScreenTouch).pressed
	if pressed:
		card_clicked.emit(self)
