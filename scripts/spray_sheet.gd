class_name SpraySheet
extends MeshInstance3D
## Each tick adds one cross-section of water thrown off the loaded rail.
## Older sections travel backwards in the boat's frame and fall under gravity.

const LIFE := 0.36
const STRIPS := 4

class Section:
	var origin: Vector3
	var velocity: Vector3
	var load: float
	var age := 0.0

var _sections: Array[Section] = []
var _dry_time := LIFE
var launch := Vector3.ZERO
var origin := Vector3.ZERO
var _sheet := ImmediateMesh.new()
var _material := ShaderMaterial.new()


func _ready() -> void:
	mesh = _sheet
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	_material.shader = preload("res://shaders/spray.gdshader")
	_material.render_priority = 1
	material_override = _material


func set_style(weights: Vector4) -> void:
	_material.set_shader_parameter("styles", weights)


func reset() -> void:
	_dry_time = LIFE
	launch = Vector3.ZERO
	_sections.clear()
	_sheet.clear_surfaces()


func step(dt: float, rider: Rider, speed: float, wet: bool) -> void:
	# Age and drift existing sections backwards in the boat's frame.
	for section in _sections:
		section.age += dt
		section.origin.z += speed * 0.68 * dt
	while not _sections.is_empty() and _sections[0].age >= LIFE:
		_sections.pop_front()

	# The sheet leaves the opposite side from the force applied by the fin.
	var side := Vector3(cos(rider.heading), 0.0, sin(rider.heading))
	var slip := (rider.vel - Vector3.BACK * speed).dot(side)
	# Load is the rail's spray strength; zero when not riding or dry.
	var load := smoothstep(0.025, 0.75, rider.spray) if wet else 0.0
	_dry_time = _dry_time + dt if load == 0.0 else 0.0
	if _dry_time >= LIFE:
		_sections.clear() ## gone dry, drop the whole sheet
		return
	var s := Section.new()
	# The spray leaves the loaded side of the rail.
	var rail := side * signf(slip)
	var radius: float = Rider.SPRAY_RADIUS[rider.gear]
	origin = rider.pos + rail * radius + Vector3(0, 0.095, 0.12)
	s.origin = origin
	# Water thrown from the board retains some forward motion. Use the
	# same initial velocity for the sheet and the escaping droplets.
	s.velocity = rail * (3.3 + load * 6.8)
	s.velocity.y = 2.6 + load * 4.9 + maxf(rider.vel.y, 0.0) * 0.5
	launch = s.velocity + Vector3.BACK * speed * 0.68 ## for the particle spray
	s.load = load
	_sections.append(s)


## Rebuild the spray as a triangle strip: a grid of sections, each row
## sampled across the sheet's life. Older sections fall further and fade.
func draw_sheet() -> void:
	_sheet.clear_surfaces()
	if _sections.size() < 2:
		return
	for row in STRIPS:
		_sheet.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for s in _sections:
			for j in [row, row + 1]:
				var u := float(j) / STRIPS ## 0 at the trailing edge, 1 at the lip
				var t := s.age
				var progress := t / LIFE
				# Faster spray at the ragged lip, drag slows the outward flight.
				var reach := (1.0 - exp(-3.0 * t)) / 3.0
				var p := s.origin + s.velocity * reach * (0.15 + 0.85 * u * u)
				p.y = s.origin.y + t * (s.velocity.y * u - 4.9 * t)
				_sheet.surface_set_uv(Vector2(progress, u))
				_sheet.surface_set_color(Color(1, 1, 1, s.load))
				_sheet.surface_add_vertex(p)
		_sheet.surface_end()
