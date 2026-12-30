class_name Rapids
extends Node3D
## A downstream race, measured along the same river as the tow courses.

signal gate(cleared: bool)
signal impact(braced: bool)

const LANES := [0, -4, 3, 6, -2, -6, 2, 5, -3, 4, 0, -6, 3, -4, -1, 6, 0]
const SPACING := 40.0
const LENGTH := 18 * SPACING
const GATE_RADIUS := 3.2
const LABELS := {"raft": "RAFTING", "kayak": "KAYAKING"}
const POOL_SPEED := 3.6
const RAPID_SPEED := 5.4

# A half-metre grid for the entire course. Red stores standing wave height,
# green stores local current strength. Both races use the same riverbed.
const CELLS_PER_M := 2
const HALF_COLS := 20 * CELLS_PER_M
static var _field: Image
static var field_texture: ImageTexture

var craft := PaddleCraft.new()
var kayak := false
var speed := POOL_SPEED
var elapsed := 0.0
var distance := 0.0
var passed := 0
var hits := 0
var intensity := 0.0
var _lateral := 0.0
var _features: Array[Dictionary] = []
var _spray: Array[CPUParticles3D] = []


func time_bonus() -> int:
	return maxi(0, roundi((120.0 - elapsed) * 25))


func build(solo: bool, scenery: Scenery) -> void:
	kayak = solo
	add_child(craft)
	craft.build(kayak)
	var gate_mesh := _poles(GATE_RADIUS, false)
	var rock_mesh := _boulder()
	# Stagger the boulders while keeping a repeatable racing line.
	var rng := RandomNumberGenerator.new()
	rng.seed = 481
	for i in LANES.size():
		var at := (i + 1) * SPACING
		var x: float = LANES[i]
		_feature("gate", gate_mesh, x, at)
		for s: float in [-1, 1]:
			var gap := rng.randf_range(6.4, 8.6)
			_feature("rock", rock_mesh, x + s * gap, at + rng.randf_range(-4, 4), rng.randf_range(1.2, 2.0))
			_feature("rock", rock_mesh, s * rng.randf_range(11.5, 14), at - rng.randf_range(9, 24), rng.randf_range(1.5, 2.6))
		if i > 0:
			var line: float = (x + LANES[i - 1]) * 0.5
			var offset := rng.randf_range(3.8, 5.8) * (-1 if rng.randf() < 0.5 else 1)
			_feature("rock", rock_mesh, line + offset, at - 20.0, rng.randf_range(1.0, 1.6))
	_feature("finish", _poles(13.0, true), 0.0, LENGTH)
	if not _field:
		_build_field()
	for side: float in [-1, 1]:
		var p := CPUParticles3D.new()
		p.amount = 64
		p.lifetime = 0.53
		p.direction = Vector3(side * 0.48, 0.72, 1.0)
		p.spread = 22
		p.gravity = Vector3(0, -9.8, 0)
		p.mesh = Toon.ball(0.043 if kayak else 0.057, 1.25)
		p.material_override = Toon.mat(Color("dbffff"), false)
		p.position = Vector3(side * (0.34 if kayak else 1.05), 0.13, -0.48 if kayak else -0.94)
		craft.add_child(p)
		_spray.append(p)
	_update_features(scenery)


func _feature(kind: String, mesh: Mesh, x: float, at: float, radius := 1.0) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	add_child(node)
	node.hide()
	_features.append({"kind": kind, "node": node, "x": x, "at": at, "radius": radius, "done": false})


func _poles(half_width: float, finish: bool) -> Mesh:
	var m := ModelMesh.new()
	for side: float in [-1, 1]:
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
		for j in 40:
			for k in 2:
				m.box(Vector3(-half_width + (j + 0.5) * 0.65, 3.86 + k * 0.65, 0),
					Vector3(0.65, 0.65, 0.09), Color.WHITE if (j + k) % 2 else Color("102035"))
	var mesh := m.bake()
	var mat := mesh.surface_get_material(0) as StandardMaterial3D
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mesh


func _boulder() -> Mesh:
	var m := ModelMesh.new()
	var stone := Toon.ball(1.0)
	stone.radial_segments = 7
	stone.rings = 4
	m.add(stone, Color("495666"), Vector3(0, -0.04, 0), Basis.from_euler(Vector3(-0.19, 0, 0.24)).scaled(Vector3(1, 0.89, 0.83)))
	m.add(stone, Color("74838b"), Vector3(0.53, -0.05, 0.33), Basis.from_scale(Vector3(0.61, 0.58, 0.7)))
	m.add(stone, Color("293747"), Vector3(-0.54, -0.04, -0.38), Basis.from_scale(Vector3(0.65, 0.51, 0.73)))
	return m.bake()


func _build_field() -> void:
	var rows := int(LENGTH * CELLS_PER_M) + 1
	_field = Image.create(2 * HALF_COLS + 1, rows, false, Image.FORMAT_RGH)
	# Boulders leave narrow, turbulent tongues downstream, even in a pool.
	for rock in _features:
		if rock.kind != "rock":
			continue
		var col := roundi(rock.x * CELLS_PER_M) + HALF_COLS
		var row := roundi(rock.at * CELLS_PER_M)
		var radius := ceili(rock.radius * CELLS_PER_M * 1.8)
		for j in range(maxi(0, row - radius), mini(rows, row + 4 * radius)):
			for i in range(maxi(0, col - radius), mini(_field.get_width(), col + radius + 1)):
				var delta := Vector2(i - col, (j - row - radius) * 0.45) / radius
				var churn := 1.0 - smoothstep(0.1, 1.0, delta.length_squared())
				_field.set_pixel(i, j, Color(0, maxf(churn, _field.get_pixel(i, j).g), 0))

	# Warp each crest sideways and vary its spacing. Long stretches of
	# broken water alternate with smoother pools and sheltered side lanes.
	var noise := FastNoiseLite.new()
	noise.seed = 314
	noise.frequency = 1.0
	noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	for j in rows:
		var d := j / float(CELLS_PER_M)
		var entry := smoothstep(3.0, 18.0, d)
		var reach := 0.56 * sin(d * 0.093 - 1.0) + 0.32 * sin(d * 0.157 - 0.6)
		var phase := d * 1.03 + 2.7 * sin(d * 0.18)
		var angle := 0.46 * sin(d * 0.07)
		for i in _field.get_width():
			var x := (i - HALF_COLS) / float(CELLS_PER_M)
			var lane := noise.get_noise_2d(x * 0.098, d * 0.045)
			var strength := entry * smoothstep(-0.46, 0.62, reach + 0.79 * lane)
			strength = maxf(strength, _field.get_pixel(i, j).g)
			var bend := noise.get_noise_2d(x * 0.16, d * 0.12)
			var chop := noise.get_noise_2d(x * 0.53, d * 0.62)
			var crest := sin(phase + 2.6 * bend + angle * x)
			var h := (0.035 + strength * 0.27) * crest + (0.04 + 0.19 * strength) * chop
			_field.set_pixel(i, j, Color(h, strength, 0))
	field_texture = ImageTexture.create_from_image(_field)


## Match the water shader's linear filtering between riverbed samples.
func _sample(x: float, z: float) -> Color:
	var u := clampf(HALF_COLS + x * CELLS_PER_M, 0.0, 2 * HALF_COLS)
	var v := clampf((distance - z) * CELLS_PER_M, 0.0, _field.get_height() - 1)
	var i := mini(int(u), _field.get_width() - 2)
	var j := mini(int(v), _field.get_height() - 2)
	var a := _field.get_pixel(i, j).lerp(_field.get_pixel(i + 1, j), u - i)
	var b := _field.get_pixel(i, j + 1).lerp(_field.get_pixel(i + 1, j + 1), u - i)
	return a.lerp(b, v - j)


func height(x: float, z: float) -> float:
	return _sample(x, z).r


## Aim along the gap between successive rock formations, looking ahead
## far enough for the slower raft to change direction.
func auto_steer() -> float:
	var progress := (distance + speed * (0.38 if kayak else 0.54)) / SPACING
	var index := clampi(int(progress), 1, LANES.size() - 1)
	var goal := lerpf(LANES[index - 1], LANES[index], smoothstep(0.0, 1.0, progress - index))
	return clampf((goal - craft.position.x) * 0.55, -1, 1)


func step(dt: float, steer: float, power: bool, brace: bool, scenery: Scenery) -> void:
	elapsed += dt
	power = power and not brace
	var strength := _sample(craft.position.x, 0).g
	var current := lerpf(POOL_SPEED, RAPID_SPEED, strength)
	var thrust := (4.6 if kayak else 3.5) if power else 0.0
	var target := current * 0.58 if brace else current + thrust
	speed = lerpf(speed, target, 1.0 - exp(-dt * 1.85))
	distance += speed * dt
	scenery.advance(dt, speed)
	# Cross-currents and inertia move the hull even after the paddle comes up.
	var drift := (0.23 + strength * 0.83) * sin(distance * 0.155) + 0.48 * scenery.turn_acceleration
	var turn_speed := (7.6 if kayak else 6.2) * lerpf(0.65, 1.0, smoothstep(3.5, 8.0, speed))
	var goal := steer * turn_speed + drift * (0.15 if brace else 1.0)
	var response := (5.6 if kayak else 3.2) * (1.7 if brace else 1.0)
	_lateral = lerpf(_lateral, goal, 1.0 - exp(-dt * response))
	craft.position.x = clampf(craft.position.x + _lateral * dt, -11.0, 11.0)
	_update_features(scenery)
	_check_passage(brace)
	_float_hull(dt, brace)
	craft.stroke(dt, power, brace, steer)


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


func _check_passage(brace: bool) -> void:
	# Count one impact per rock, but slide along its face until clear.
	for item in _features:
		var dz: float = item.at - distance
		if absf(dz) > 4.0:
			continue
		var dx: float = craft.position.x - item.x
		if item.kind == "gate" and not item.done and dz <= 0:
			item.done = true
			var ok := absf(dx) <= GATE_RADIUS
			passed += int(ok)
			gate.emit(ok)
		elif item.kind == "rock":
			var radius: float = item.radius + (0.4 if kayak else 1.08)
			if dx * dx + dz * dz >= radius * radius:
				continue
			var side := 1.0 if dx >= 0 else -1.0
			craft.position.x = clampf(item.x + side * sqrt(radius * radius - dz * dz), -11, 11)
			if item.done:
				continue
			item.done = true
			hits += 1
			speed *= 0.78 if brace else 0.34
			_lateral = (1.6 if brace else 5.2) * side
			impact.emit(brace)


func _update_features(scenery: Scenery) -> void:
	for item in _features:
		var z: float = distance - item.at
		var node: MeshInstance3D = item.node
		node.visible = z > -145.0 and z < 4.5
		if not node.visible:
			continue
		var pose := scenery.course_transform(item.x, z)
		if item.kind == "rock":
			pose.basis = pose.basis.rotated(Vector3.UP, item.at).scaled(Vector3.ONE * item.radius)
		node.transform = pose
