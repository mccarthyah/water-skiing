class_name SpraySheet
extends MeshInstance3D
## Each tick adds one cross-section of water thrown off the loaded rail.
## Older sections travel backwards in the boat's frame and fall under gravity.

const LIFE := 0.36
const CUT_LIFE := 0.6
const STRIPS := 4

class Section:
	var origin: Vector3
	var velocity: Vector3
	var load: float
	var cut: float
	var side: float
	var age := 0.0

var _sections: Array[Section] = []
var _dry_time := LIFE
var _life := LIFE
var cut := 0.0
var launch := Vector3.ZERO
var origin := Vector3.ZERO
var _sheet := ImmediateMesh.new()
var _material := ShaderMaterial.new()
var _mist := MultiMesh.new()
var _mist_material := ShaderMaterial.new()


func _ready() -> void:
	mesh = _sheet
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	_material.shader = preload("res://shaders/spray.gdshader")
	_material.render_priority = 1
	material_override = _material
	_build_mist()


## One batch of camera-facing flecks per section, with the ballistic
## motion evaluated in the shader. No independent particle clocks on pause.
func _build_mist() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 197
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 64:
		st.set_uv2(Vector2(rng.randf(), rng.randf()))
		var seed_z := rng.randf()
		for uv: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.DOWN]:
			st.set_uv(uv)
			st.add_vertex(Vector3(uv.x * 2.0 - 1.0, uv.y * 2.0 - 1.0, seed_z))
	_mist.transform_format = MultiMesh.TRANSFORM_3D
	_mist.use_custom_data = true
	_mist.mesh = st.commit()
	_mist.instance_count = ceili(CUT_LIFE * Engine.physics_ticks_per_second) + 1
	_mist.visible_instance_count = 0
	var plume := MultiMeshInstance3D.new()
	plume.multimesh = _mist
	plume.extra_cull_margin = 9.0
	plume.cast_shadow = SHADOW_CASTING_SETTING_OFF
	_mist_material.shader = preload("res://shaders/slalom_mist.gdshader")
	_mist_material.render_priority = 2
	plume.material_override = _mist_material
	add_child(plume)


func set_style(weights: Vector4) -> void:
	_material.set_shader_parameter("styles", weights)
	_mist_material.set_shader_parameter("styles", weights)


func reset() -> void:
	_dry_time = CUT_LIFE
	cut = 0.0
	launch = Vector3.ZERO
	_mist.visible_instance_count = 0
	_sections.clear()
	_sheet.clear_surfaces()


func step(dt: float, rider: Rider, speed: float, wet: bool) -> void:
	_life = CUT_LIFE if rider.slalom else LIFE
	# Age and drift existing sections backwards in the boat's frame.
	for section in _sections:
		section.age += dt
		section.origin.z += speed * (0.68 - 0.24 * section.cut) * dt
	while not _sections.is_empty() and _sections[0].age >= _life:
		_sections.pop_front()

	# The sheet leaves the opposite side from the force applied by the fin.
	var side := Vector3(cos(rider.heading), 0.0, sin(rider.heading))
	var slip := (rider.vel - Vector3.BACK * speed).dot(side)
	# Load is the rail's spray strength; zero when not riding or dry.
	var load := smoothstep(0.025, 0.75, rider.spray) if wet else 0.0
	# A loaded ski cuts a high plume. Feathering the edge or releasing
	# the line drops the plume without erasing the water already in flight.
	var pressure := smoothstep(0.24, 0.83, absf(rider.edge)) * sqrt(load)
	cut = lerpf(cut, pressure if rider.slalom else 0.0, 1.0 - exp(-22.0 * dt))
	_dry_time = _dry_time + dt if load == 0.0 else 0.0
	if _dry_time >= _life:
		_sections.clear() ## gone dry, drop the whole sheet
		return
	var s := Section.new()
	# The spray leaves the loaded side of the rail.
	var rail := side * signf(slip)
	s.side = signf(slip)
	s.cut = cut
	var radius: float = Rider.SPRAY_RADIUS[rider.gear]
	var tail := Vector3(-sin(rider.heading), 0, cos(rider.heading))
	origin = rider.pos + rail * radius + Vector3(0, 0.095, 0.12) + tail * (0.36 * cut)
	s.origin = origin
	# Water thrown from the board retains some forward motion. Use the
	# same initial velocity for the sheet and the escaping droplets.
	var boost := cut * clampf(speed / 13.0, 0.85, 1.22)
	rail = rail.lerp(Vector3.RIGHT * s.side, 0.46 * cut)
	s.velocity = rail * (3.3 + load * 6.8 + 6.0 * boost)
	s.velocity.y = 2.6 + load * 4.9 + 6.4 * boost + maxf(rider.vel.y, 0.0) * 0.5
	launch = s.velocity + Vector3.BACK * speed * 0.68 ## for the particle spray
	s.load = load
	_sections.append(s)


## Rebuild the spray as a triangle strip: a grid of sections, each row
## sampled across the sheet's life. Older sections fall further and fade.
func draw_sheet() -> void:
	_sheet.clear_surfaces()
	var visible_count := 0
	for s in _sections:
		var strength := s.cut * s.load
		if strength < 0.025 or visible_count >= _mist.instance_count:
			continue
		var v := s.velocity
		_mist.set_instance_transform(visible_count, Transform3D(Basis.from_scale(Vector3.ONE * strength), s.origin))
		_mist.set_instance_custom_data(visible_count, Color(v.x, v.y, v.z, s.age / CUT_LIFE))
		visible_count += 1
	_mist.visible_instance_count = visible_count
	if _sections.size() < 2:
		return
	for row in STRIPS:
		_sheet.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		var previous := 0.0
		var last := Vector3.ZERO
		for s in _sections:
			for j in [row, row + 1]:
				var u := float(j) / STRIPS ## 0 at the trailing edge, 1 at the lip
				var t := s.age
				var progress := t / LIFE
				# Faster spray at the ragged lip, drag slows the outward flight.
				var reach := (1.0 - exp(-3.0 * t)) / 3.0
				var p := s.origin + s.velocity * reach * (0.15 + 0.85 * u * u)
				p.y = s.origin.y + t * (s.velocity.y * u * (1.0 - s.cut * 0.24) - 4.9 * t)
				# Duplicate strip endpoints on edge changes so a reversal
				# cannot draw a curtain of spray straight through the skier.
				if j == row and previous * s.side < 0.0:
					_sheet.surface_add_vertex(last)
					_sheet.surface_add_vertex(p)
				_sheet.surface_set_uv(Vector2(progress, u))
				_sheet.surface_set_uv2(Vector2(s.cut, 0.0))
				_sheet.surface_set_color(Color(1, 1, 1, s.load))
				_sheet.surface_add_vertex(p)
				last = p
			previous = s.side
		_sheet.surface_end()
