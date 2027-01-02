class_name Rapids
extends Node3D
## A downstream race, measured along the same river as the tow courses.
## Gate lanes are generated at run time so every race takes a different,
## realistic slalom line through the same baked river.

signal gate(cleared: bool)
signal impact(braced: bool)

## Reference lane count and spacing. The lateral positions of the gates are
## generated per run by _make_lanes(); these constants fix the structure that
## the baked flow field (tools/bake_rapids.gd) and the race share.
const LANES := [0.0, -2.4, 2.0, 3.6, -1.2, -3.6, 1.2, 3.0, -2.0, 2.4, 0.0, -3.6, 2.0, -2.4, -0.6, 3.6, 0.0]
const SPACING := 40.0
const LENGTH := 18 * SPACING
## Half the gate width for the raft. The kayak takes a narrower gate.
const GATE_RADIUS := 3.2
const KAYAK_GATE := 2.0
const LABELS := {"raft": "RAFTING", "kayak": "KAYAKING"}
const POOL_SPEED := 3.6
const RAPID_SPEED := 6.0
const DRIFT_FACTOR := 0.88 # Keep average free drift near 3.6 m/s.
## How many wake crests the craft leaves behind, and how long they persist.
const WAKE_MAX := 10
const WAKE_LIFE := 3.2

var flow: RiverFlow = load("res://assets/rapids.res")
var craft := PaddleCraft.new()
var kayak := false
var speed := POOL_SPEED
var elapsed := 0.0
var clock := 0.0 ## seconds, wrapped with Game.clock
var distance := 0.0
var passed := 0
var hits := 0
var intensity := 0.0
var _lateral := 0.0
var _features: Array[Dictionary] = []
var _spray: Array[CPUParticles3D] = []
## Generated gate lane x-positions, one per gate, in river-local metres.
var _lanes: PackedFloat32Array = PackedFloat32Array()
## Half the gate width for the current craft (raft or kayak).
var _gate_radius := GATE_RADIUS
## Wake crests behind the craft: x, downstream distance, strength, age.
var _wake: Array[Vector4] = []
var _wake_t := 0.0


func time_bonus() -> int:
	return maxi(0, roundi((120.0 - elapsed) * 25))


## Generate a realistic slalom line through the river for this run.
## Starts near the centre of the launch pool, then swings left and right
## down the canyon like a real gate course. Each lane stays a safe margin
## inside the channel and avoids the boulders baked into the flow field, so
## no gate sits inside a rock. A per-run seed makes every race different
## while the structure (count and spacing) matches the baked river.
func _make_lanes() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = (Time.get_ticks_msec() ^ 0x9e3779b9) & 0xffffffff
	var lanes := PackedFloat32Array()
	lanes.resize(LANES.size())
	var side := 1.0 ## start swinging to the right
	var amp := 0.0
	for i in lanes.size():
		var d := (i + 1) * SPACING
		var half := flow.half_width(d)
		# Alternate sides, but let the amplitude breathe so the line is not
		# a rigid zig-zag. Wider channels allow wider swings.
		if i > 0 and rng.randf() < 0.72:
			side = -side
		amp = lerpf(amp, rng.randf_range(0.25, 0.78) * half, 0.55)
		var x := clampf(side * amp, -half + 2.6, half - 2.6)
		# Keep the gate clear of any boulder at this downstream distance.
		for rock: Vector3 in flow.rocks:
			if absf(rock.y - d) > 9.0:
				continue
			var clear := rock.z + _gate_radius + 1.4
			if absf(x - rock.x) < clear:
				# Nudge to the nearer open side of the boulder.
				x = clampf(rock.x + signf(x - rock.x) * clear, -half + 2.6, half - 2.6)
		lanes[i] = x
	return lanes


## The lane the autopilot aims for at a given downstream distance.
func _lane_at(d: float) -> float:
	var leg := clampf(d / SPACING - 1.0, 0.0, float(_lanes.size()) - 1.001)
	return lerpf(_lanes[int(leg)], _lanes[int(leg) + 1], smoothstep(0.0, 1.0, leg - int(leg)))


func build(solo: bool, canyon: Canyon) -> void:
	kayak = solo
	add_child(craft)
	craft.build(kayak)
	craft.position.y = height(0, 0) + 0.069
	# Kayak gates are narrower than the raft's, so a solo paddler has to
	# thread a tighter line through the same river.
	_gate_radius = KAYAK_GATE if kayak else GATE_RADIUS
	_lanes = _make_lanes()
	var posts := [_poles(0.0, -1.0), _poles(0.0, 1.0)]
	var stones: Array[ShaderMaterial] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	for i in 4:
		var tint := Canyon.rock_tint(rng)
		tint.a = 0.06 # centres sit about a quarter of a metre above the river
		stones.append(Canyon.rock_material(false))
		stones[i].set_shader_parameter("tint", tint)
	for i in _lanes.size():
		var pair := _feature("gate", null, _lanes[i], (i + 1) * SPACING)
		for mesh in posts:
			var post := MeshInstance3D.new()
			post.mesh = mesh
			pair.add_child(post)
	for i in flow.rocks.size():
		var rock := flow.rocks[i]
		var node := _feature("rock", Canyon.rock_shape(i, 0), rock.x, rock.y, rock.z)
		node.material_override = stones[(i / 3) % stones.size()]
		_features.back().shape = i
		_features.back().detail = 0
	_feature("finish", _poles(flow.half_width(LENGTH) - 1.0), 0.0, LENGTH)
	for side: float in [-1, 1]:
		var p := CPUParticles3D.new()
		p.amount = 170
		p.lifetime = 0.53
		p.direction = Vector3(side * 0.48, 0.72, 1.0)
		p.spread = 22
		p.gravity = Vector3(0, -9.8, 0)
		p.mesh = _droplet(0.017 if kayak else 0.021)
		var mist := StandardMaterial3D.new()
		# The same features as the tow spray, so no new shader is compiled.
		mist.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mist.vertex_color_use_as_albedo = true
		mist.albedo_color = Color(0.88, 0.96, 1.0)
		p.material_override = mist
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.randomness = 0.6
		p.position = Vector3(side * (0.34 if kayak else 1.05), 0.13, -0.48 if kayak else -0.94)
		craft.add_child(p)
		_spray.append(p)
	_update_features(canyon)


## Mean height of the river at z compared with the paddler's position.
func fall(z: float) -> float:
	return flow.level(distance - z) - flow.level(distance)


## A coarse droplet, stretched a little along its flight.
func _droplet(radius: float) -> Mesh:
	var drop := Toon.ball(radius, 1.7)
	drop.radial_segments = 6
	drop.rings = 3
	return drop


func _feature(kind: String, mesh: Mesh, x: float, at: float, radius := 1.0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	add_child(node)
	node.hide()
	# Anchor the rock between its upstream pool and its wake. The dry
	# cells at its centre have no water level to sample.
	var level := 0.0
	if kind == "rock":
		var edge := radius + 0.5
		level = 0.5 * (_wave(x, at - edge) + _wave(x, at + edge))
	elif kind == "finish":
		level = _wave(x, at)
	_features.append({"kind": kind, "node": node, "x": x, "at": at, "radius": radius,
		"level": level, "done": false})
	return node


func _poles(half_width: float, single_side := 0.0) -> Mesh:
	var m := ModelMesh.new()
	var finish := single_side == 0.0
	for side: float in [-1, 1]:
		if not finish and side != single_side:
			continue
		var x := side * half_width
		var color := Color("ff3b13") if side < 0 else Color("04ce81")
		m.oval(Vector3(x, 0, 0), Vector3(0.37, 0.55, 0.37), color)
		for j in 7:
			var y := j * 0.52
			m.rail(Vector3(x, y, 0), Vector3(x, y + 0.52, 0), 0.117, color if j % 2 == 0 else Color.WHITE)
		if not finish:
			m.box(Vector3(x + side * 0.59, 3.17, 0), Vector3(1.2, 0.79, 0.06), color)
			for sign_y: float in [-1, 1]:
				m.rail(Vector3(x + side * 0.85, 3.17 + sign_y * 0.23, 0.05),
					Vector3(x + side * 0.43, 3.17, 0.05), 0.072, Color.WHITE)
	if finish:
		var checks := roundi(2.0 * half_width / 0.65)
		for j in checks:
			for k in 2:
				m.box(Vector3(-half_width + (j + 0.5) * 0.65, 3.86 + k * 0.65, 0),
					Vector3(0.65, 0.65, 0.09), Color.WHITE if (j + k) % 2 else Color("102035"))
	var mesh := m.bake()
	var mat := mesh.surface_get_material(0) as StandardMaterial3D
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	return mesh


func height(x: float, z: float) -> float:
	return fall(z) + _wave(x, distance - z) + heave(x, distance - z)


## Restless motion on top of the solved flow, tallest in the fast water. Keep
## identical to heave() in water_surface.gdshaderinc. The launch stays smooth.
func heave(x: float, at: float) -> float:
	var water := flow.sample(x, at)
	var n := 0.45 * sin(1.25 * at + 0.5 * x - 3.1 * clock) \
		+ 0.33 * sin(0.9 * at - 1.1 * x + 2.3 * clock) \
		+ 0.22 * sin(2.1 * at + 1.3 * x - 4.7 * clock)
	var size := 0.1 + 0.28 * smoothstep(1.5, 5.5, Vector2(water.b, water.a).length())
	return size * (n + 0.4 * n * n - 0.07) * smoothstep(12.0, 30.0, at)


## Water height above the mean river level. The waves end with the solved field.
func _wave(x: float, at: float) -> float:
	var end := (flow.field.get_height() - 1.0) / flow.cells_per_m
	return flow.sample(x, at).r * RiverFlow.SURFACE_SCALE * (1.0 - smoothstep(end - 20.0, end, at))


## Aim along the generated slalom line, looking ahead far enough for the
## slower raft to change direction.
func auto_steer() -> float:
	var progress := (distance + speed * (0.38 if kayak else 0.54)) / SPACING
	var goal := _lane_at(progress * SPACING)
	return clampf((goal - craft.position.x) * 0.55, -1, 1)


func step(dt: float, steer: float, power: bool, brace: bool, canyon: Canyon) -> void:
	elapsed += dt
	power = power and not brace
	var water := flow.sample(craft.position.x, distance)
	# Keep the race moving even in the recirculating pocket behind a rock.
	var current := clampf(water.a * DRIFT_FACTOR, 0.9, RAPID_SPEED)
	# Ease into the local current as the paddler leaves the launch.
	current = lerpf(POOL_SPEED, current, smoothstep(0, 12, distance))
	var thrust := (4.6 if kayak else 3.5) if power else 0.0
	var target := current * 0.58 if brace else current + thrust
	speed = lerpf(speed, target, 1.0 - exp(-dt * 1.85))
	distance += speed * dt
	canyon.advance(dt, speed)
	# Cross-currents and inertia move the hull even after the paddle comes up.
	var drift := water.b + 0.24 * canyon.turn_acceleration
	var turn_speed := (7.6 if kayak else 6.2) * lerpf(0.65, 1.0, smoothstep(3.5, 8.0, speed))
	var goal := steer * turn_speed + drift * (0.15 if brace else 1.0)
	var response := (5.6 if kayak else 3.2) * (1.7 if brace else 1.0)
	_lateral = lerpf(_lateral, goal, 1.0 - exp(-dt * response))
	var reach := _reach()
	craft.position.x = clampf(craft.position.x + _lateral * dt, -reach, reach)
	_update_features(canyon)
	_check_passage(brace)
	_float_hull(dt, brace)
	_wake_step(dt, water.a)
	craft.stroke(dt, power, brace, steer)


## Keep the hull off the rocks piled along the shore.
func _reach() -> float:
	return flow.half_width(distance) - (1.3 if kayak else 2.0)


func _float_hull(dt: float, brace: bool) -> void:
	var x := craft.position.x
	var len := 0.88 if kayak else 1.24
	var bow := height(x, -len)
	var aft := height(x, len)
	var center := height(x, 0)
	var roll := atan2(height(x + 0.65, 0) - height(x - 0.65, 0), 1.3)
	var k := 1.0 - exp(-dt * (14.0 if kayak else 10.0))
	var level := 0.5 * center + 0.25 * (bow + aft)
	craft.position.y = maxf(center - 0.085, lerpf(craft.position.y, level + 0.069, k))
	craft.rotation.x = lerpf(craft.rotation.x, atan2(bow - aft, 2.0 * len), k)
	craft.rotation.y = lerpf(craft.rotation.y, -atan2(_lateral, speed + 3.0), k * 0.46)
	var tilt := roll * (0.76 if kayak else 0.45) - _lateral * (0.034 if kayak else 0.012)
	craft.rotation.z = lerpf(craft.rotation.z, tilt * (0.38 if brace else 1.0), k)
	intensity = clampf(0.08 + speed * 0.024 + absf(bow - aft) + absf(_lateral) * 0.04, 0, 1)
	for p in _spray:
		p.scale_amount_min = 0.18 + intensity * 0.45
		p.scale_amount_max = 0.28 + intensity * 0.78
		p.initial_velocity_min = 1.6 + intensity
		p.initial_velocity_max = 2.2 + intensity * 3.6


## Advance the wake crests the craft leaves on the water. A new crest is
## dropped behind the hull each step, strongest when the paddler works hard
## and the hull is moving fast. Existing crests ride the downstream current,
## spread apart and fade, so the wake is a trailing plume rather than a
## static mark. The crests are read by the water shader as a uniform array.
func _wake_step(dt: float, current: float) -> void:
	_wake_t += dt
	# Drop a crest every couple of frames, scaled by how hard the craft is
	# working the water. Bracing and idle drift leave a weaker wake.
	var spawn := _wake_t > 0.03
	_wake_t = 0.0 if spawn else _wake_t
	if spawn:
		var strength := clampf(0.25 + intensity * 0.9 + (speed - POOL_SPEED) * 0.05, 0.0, 1.0)
		_wake.append(Vector4(craft.position.x, distance, strength, 0.0))
	var keep: Array[Vector4] = []
	for crest: Vector4 in _wake:
		var age := crest.w + dt
		# Ride the downstream current, spreading laterally with age.
		var d := crest.y + (current + 1.5) * dt
		var x := crest.x + randf_range(-0.06, 0.06) * dt * 2.0
		var strength := crest.z * (1.0 - age / WAKE_LIFE)
		if age < WAKE_LIFE and strength > 0.02:
			keep.append(Vector4(x, d, strength, age))
	_wake = keep


## Wake crests as a shader-ready array: x, downstream distance, strength,
## age for each active crest. Padded to a fixed size so the uniform is
## stable across frames.
func wake_crests() -> PackedVector4Array:
	var out := PackedVector4Array()
	out.resize(WAKE_MAX)
	for i in WAKE_MAX:
		if i < _wake.size():
			out[i] = _wake[i]
		else:
			out[i] = Vector4(0.0, -1e9, 0.0, 0.0)
	return out


func _check_passage(brace: bool) -> void:
	# Count one impact per rock, but slide along its face until clear.
	for item in _features:
		var dz: float = item.at - distance
		if absf(dz) > 4.0:
			continue
		var dx: float = craft.position.x - item.x
		if item.kind == "gate" and not item.done and dz <= 0:
			item.done = true
			var ok := absf(dx) <= _gate_radius
			passed += int(ok)
			gate.emit(ok)
		elif item.kind == "rock":
			var radius: float = item.radius + (0.4 if kayak else 1.08)
			if dx * dx + dz * dz >= radius * radius:
				continue
			var side := 1.0 if dx >= 0 else -1.0
			craft.position.x = clampf(item.x + side * sqrt(radius * radius - dz * dz), -_reach(), _reach())
			if item.done:
				continue
			item.done = true
			hits += 1
			speed *= 0.78 if brace else 0.34
			_lateral = (1.6 if brace else 5.2) * side
			impact.emit(brace)


## Matches the distance fade in water_surface.gdshaderinc.
func _near(z: float) -> float:
	return 1.0 - smoothstep(70.0, 150.0, -z)


func _update_features(canyon: Canyon) -> void:
	for item in _features:
		var z: float = distance - item.at
		var node: MeshInstance3D = item.node
		node.visible = z > -240.0 and z < 9.0
		if not node.visible:
			continue
		var pose := canyon.course_transform(item.x, z)
		pose.origin.y = fall(z) + item.level * _near(z)
		if item.kind == "rock":
			pose.basis = pose.basis.rotated(Vector3.UP, item.at).scaled(Vector3(1.2, 1.15, 1.2) * item.radius)
			pose.origin.y += 0.2 * item.radius # stand clear of the waves
			var detail := 0 if z > -45.0 else 1
			if item.detail != detail:
				item.detail = detail
				node.mesh = Canyon.rock_shape(item.shape, detail)
		elif item.kind == "gate":
			# The buoys can sit on opposite sides of a standing wave. The
			# kayak's narrower gate brings the two posts closer together.
			for i in 2:
				var dx := (2 * i - 1) * _gate_radius
				var x: float = item.x + dx
				var post := node.get_child(i) as MeshInstance3D
				post.position = Vector3(dx, (_wave(x, item.at) + heave(x, item.at)) * _near(z), 0)
		node.transform = pose
