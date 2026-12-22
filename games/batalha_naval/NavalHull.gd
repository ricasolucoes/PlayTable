extends MeshInstance3D

## O casco flutua sobre a posição lógica. Cada movimento parte da mesma
## âncora, sem acumular distância nem mover as casas selecionáveis.
const Badge := preload("res://games/batalha_naval/ShipBadge.gd")
const WATERLINE := preload("res://games/batalha_naval/waterline.gdshader")
const STEEL := Color(1.10, 1.08, 1.05)
const WRECK := Color("ae6950")
## O casco para adernado: o bordo de baixo some na água e o convés ainda se
## reconhece. De quilha para cima não daria para saber qual navio era.
const CAPSIZE := 0.55
const BEAMS := {
	"SHIP_CARRIER": 0.92, "SHIP_BATTLESHIP": 0.84, "SHIP_CRUISER": 0.72,
	"SHIP_SUBMARINE": 0.74, "SHIP_DESTROYER": 0.66,
}

var deck := Sprite3D.new()
var _foam: MeshInstance3D
var _anchor: Vector3
var _yaw: float
var _cell: float
var _phase: float
var _age := 0.0
var _kick := 0.0
var _sunk := false


func _ready() -> void:
	set_process(false)


func configure(geo: Dictionary, ship_name: String, preview := false) -> void:
	_cell = geo.cell
	_anchor = geo.center
	_yaw = geo.yaw
	_phase = _anchor.x * 2.1 + _anchor.z * 3.7
	position = _anchor
	rotation.y = _yaw
	var width: float = _cell * BEAMS[ship_name]
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	deck.texture = Badge.ATLAS
	deck.region_enabled = true
	deck.region_rect = Badge.region(ship_name)
	deck.texture_filter = Quality3D.texture_filter()
	deck.shaded = false
	deck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	deck.rotation.x = -PI * 0.5
	# A torre da malha termina a 1,75 alturas do casco.
	deck.position.y = geo.height * 1.76 + 0.003
	deck.pixel_size = geo.length / deck.region_rect.size.x
	deck.scale.y = width / (deck.region_rect.size.y * deck.pixel_size)
	deck.modulate = STEEL
	add_child(deck)
	if preview:
		# A transparência mostra o local de encaixe sem esconder o obstáculo.
		deck.no_depth_test = true
		return
	mesh = MeshBuilder3D.ship_hull(geo.length * 0.74, width * 0.48, geo.height)
	material_override = MaterialFactory3D.get_plastic(Color("afccda"), false)
	deck.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD


func preview_color(valid: bool) -> void:
	deck.modulate = Color(0.55, 1.8, 0.85, 0.82) if valid else Color(2.0, 0.40, 0.34, 0.84)


func launch(delay: float) -> void:
	if Quality3D.reduced_motion():
		return
	if Quality3D.tier() > Quality3D.Tier.LOW:
		_foam = MeshInstance3D.new()
		_foam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var sheet := PlaneMesh.new()
		sheet.size = Vector2(deck.region_rect.size.x * deck.pixel_size * 1.10, _cell * 1.28)
		_foam.mesh = sheet
		var water := ShaderMaterial.new()
		water.shader = WATERLINE
		water.set_shader_parameter("phase", _phase)
		_foam.material_override = water
		add_child(_foam)
	_age = -delay
	set_process(true)
	_process(0.0)


func impact(sunk: bool) -> void:
	_sunk = sunk
	if sunk:
		material_override = MaterialFactory3D.get_plastic(Color("703931"), false)
	if Quality3D.reduced_motion():
		_settle()
		return
	_age = maxf(_age, 1.0)
	_kick = 1.0
	set_process(true)


func _settle() -> void:
	position = _anchor
	rotation = Vector3(CAPSIZE if _sunk else 0.0, _yaw, 0)
	deck.modulate = WRECK if _sunk else STEEL
	if _foam:
		_foam.queue_free()
		_foam = null
	set_process(false)


func _process(delta: float) -> void:
	if Quality3D.reduced_motion():
		_settle()
		return
	_age += delta
	var t := maxf(_age, 0.0)
	var landing := exp(-7.0 * t)
	var heave := sin(2.0 * t + _phase)
	var roll := sin(2.85 * t + _phase)
	_kick = maxf(0.0, _kick - delta / (0.72 if _sunk else 0.38))
	var jolt := _kick * sin((1.0 - _kick) * TAU * 1.5)
	var drift := Vector3(0.0, 0.0, 0.017 * roll).rotated(Vector3.UP, _yaw)
	position = _anchor + drift * _cell
	position.y += _cell * (0.014 * heave + 0.31 * landing * cos(15.0 * t))
	rotation = Vector3(0.075 * roll + 0.28 * landing + 0.34 * jolt, _yaw + 0.009 * heave, 0.013 * heave + 0.032 * jolt)
	if _foam:
		# A espuma acompanha o rumo, mas fica na superfície da água.
		_foam.transform = transform.affine_inverse() * Transform3D(Basis(Vector3.UP, _yaw), _anchor)
		_foam.material_override.set_shader_parameter("surge", maxf(_kick, clampf(1.2 - t * 2.2, 0.0, 1.0)))
	if _sunk:
		deck.modulate = WRECK.lerp(STEEL, _kick)
		# Vira além do ponto de repouso e volta, já sem o balanço das ondas.
		var turned := 1.0 - _kick
		rotation.x = rotation.x * _kick + CAPSIZE * (smoothstep(0.0, 0.68, turned) + 0.30 * sin(PI * turned) * turned)
		if _kick <= 0:
			_settle()
	elif Quality3D.tier() == Quality3D.Tier.LOW and t > 0.7 and _kick <= 0:
		_settle()
