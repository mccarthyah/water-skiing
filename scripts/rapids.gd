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

var craft := PaddleCraft.new()
var kayak := false
var speed := 7.0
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
	for i in LANES.size():
		var at := (i + 1) * SPACING
		var x: float = LANES[i]
		_feature("gate", gate_mesh, x, at)
		# Two broken banks of rock funnel the current through each gate.
		for s: float in [-1, 1]:
			_feature("rock", rock_mesh, x + s * 6.2, at + s * 2.0, 1.4 + 0.25 * (i % 3))
			_feature("rock", rock_mesh, s * (12.5 + sin(i)), at - 13.0, 2.25)
		if i > 0:
			var line: float = (x + LANES[i - 1]) * 0.5
			_feature("rock", rock_mesh, line + (-3.8 if i % 2 else 3.8), at - 20.0, 1.32)
	_feature("finish", _poles(13.0, true), 0.0, LENGTH)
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


## Same standing-wave train as rapid_height in water_surface.gdshaderinc.
func height(x: float, z: float) -> float:
	var a := (z - distance) * TAU / 200.0
	var surge := 0.5 + 0.5 * sin(3.0 * a + 0.45 * sin(x * 0.34))
	return (0.14 + 0.22 * surge) * sin(35.0 * a + 1.2 * sin(x * 0.8 + 4.0 * a)) \
		+ 0.107 * sin(63.0 * a - x * 1.72) + 0.064 * sin(92.0 * a + x * 2.5)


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
	var current := 7.4 + 1.35 * sin(distance * 0.09)
	var thrust := (4.6 if kayak else 3.5) if power else 0.0
	speed = lerpf(speed, current + thrust - (2.2 if brace else 0.0), 1.0 - exp(-dt * 1.85))
	distance += speed * dt
	scenery.advance(dt, speed)
	# Cross-currents and inertia move the hull even after the paddle comes up.
	var drift := 1.3 * sin(distance * 0.155) + 0.48 * scenery.turn_acceleration
	var goal := steer * (7.6 if kayak else 6.2) + drift * (0.15 if brace else 1.0)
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
	intensity = clampf(0.28 + absf(bow - aft) + absf(_lateral) * 0.04, 0, 1)
	for p in _spray:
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
