class_name Course
extends Node3D
## Things that float past: slalom buoys, gates, kicker ramps and stars.
## Everything lives in the boat's frame and streams towards +z.

signal buoy_passed(cleared: bool)
signal pass_finished
signal star_taken(at: Vector3)

const RAMP_LEN := 5.6
const RAMP_WIDTH := 3.4
const RAMP_HEIGHT := 1.45
const SPAWN_Z := -170.0
const BUOY_X := 7.6
const BUOYS_PER_PASS := 6

var items: Array[Dictionary] = []
var mode := ""
var _next_at := 0.0
var _pattern := 0
var _t := 0.0
var _markers := {}
var _night := 0.0


## Keep the rope and course markers readable against dark water. Duplicate
## the shared toon materials so matching colours in the scenery stay dark.
func marker(color: Color, outline := true) -> StandardMaterial3D:
	var key := [color, outline]
	if not _markers.has(key):
		var material := Toon.mat(color, outline).duplicate() as StandardMaterial3D
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = _night * 0.84
		_markers[key] = material
	return _markers[key]


func set_night(amount: float) -> void:
	_night = amount
	for material: StandardMaterial3D in _markers.values():
		material.emission_energy_multiplier = amount * 0.84


func start(new_mode: String) -> void:
	for it in items:
		it.node.queue_free()
	items.clear()
	mode = new_mode
	_next_at = 60.0
	_pattern = 0


func start_pass(seconds_apart: float, speed: float, first: float) -> void:
	var gap := seconds_apart * speed
	var side := 1.0 if randf() < 0.5 else -1.0
	for x: float in [-1.3, 1.3]:
		_add("gate", x, -first + gap * 0.62, _buoy(Color("ffd84a"), 0.2))
	for i in BUOYS_PER_PASS:
		var node := _buoy(Color("ff5a5f") if i % 2 == 0 else Color("ff9f43"), 0.34)
		var arrow := Toon.add(node, Toon.tube(0.0, 0.5, 0.9, 4), Color("ffd84a"), Vector3(0, 2.3, 0), Vector3(0, 45, 0))
		arrow.name = "Arrow"
		arrow.material_override = marker(Color("ffd84a"))
		_add("buoy", side * BUOY_X, -first - gap * i, node, {"last": i == BUOYS_PER_PASS - 1})
		side = -side
	for x: float in [-1.3, 1.3]:
		_add("gate", x, -first - gap * (BUOYS_PER_PASS - 0.4), _buoy(Color("ffd84a"), 0.2))


func advance(dt: float, speed: float, distance: float, rider: Rider) -> void:
	_t += dt
	if mode == "wake" and distance > _next_at:
		_spawn_feature()
		_next_at = distance + 62.0
	var pointed := false
	for it in items:
		it.z += speed * dt
		var node: Node3D = it.node
		var y := 0.0
		match it.type:
			"star":
				y = it.y + sin(_t * 3.0 + it.z * 0.2) * 0.12
				node.rotation.y = _t * 3.0
				if not it.done and rider.state != Rider.State.FALLEN:
					if Vector3(it.x, y, it.z).distance_to(rider.pos + Vector3(0, 0.8, 0)) < 1.45:
						it.done = true
						node.visible = false
						star_taken.emit(Vector3(it.x, y, it.z))
			"buoy":
				y = _bob(it)
				if not it.done and it.z >= rider.pos.z:
					it.done = true
					var ok: bool = rider.state != Rider.State.FALLEN and rider.pos.x * signf(it.x) > absf(it.x) - 0.35
					node.get_node("Arrow").visible = false
					buoy_passed.emit(ok)
					if it.last:
						pass_finished.emit()
				elif not it.done:
					# Only the next buoy gets the bouncing arrow
					var arrow: Node3D = node.get_node("Arrow")
					arrow.visible = not pointed
					arrow.position.y = 2.3 + absf(sin(_t * 5.0)) * 0.5
					pointed = true
			"gate":
				y = _bob(it)
		node.position = Vector3(it.x, y, it.z)
	for i in range(items.size() - 1, -1, -1):
		if items[i].z > 46.0:
			items[i].node.queue_free()
			items.remove_at(i)


func next_buoy() -> Dictionary:
	for it in items:
		if it.type == "buoy" and not it.done:
			return it
	return {}


func next_ramp() -> Dictionary:
	for it in items:
		if it.type == "ramp" and it.z < 12.0:
			return it
	return {}


## Height of ramp deck at a point, or a large negative number.
func ramp_height(x: float, z: float) -> float:
	for it in items:
		if it.type == "ramp" and absf(x - it.x) < RAMP_WIDTH * 0.5:
			var t: float = (it.z + RAMP_LEN * 0.5 - z) / RAMP_LEN
			if t > 0.0 and t < 1.0:
				return -0.1 + (RAMP_HEIGHT + 0.1) * pow(t, 1.35)
	return -99.0


func _bob(it: Dictionary) -> float:
	return get_parent().surface(it.x, it.z) if it.z > -60.0 else 0.0


func _add(type: String, x: float, z: float, node: Node3D, extra := {}) -> void:
	add_child(node)
	node.position = Vector3(x, 0, z)
	var it := {"type": type, "x": x, "z": z, "node": node, "done": false}
	it.merge(extra)
	items.append(it)


func _spawn_feature() -> void:
	var side := 1.0 if _pattern % 2 == 0 else -1.0
	match _pattern % 4:
		0: # arc over the wake
			for i in 3:
				_star(side * (4.6 - i * 4.6), [1.6, 2.3, 1.6][i], SPAWN_Z - i * 5.0)
		1:
			var x := side * 7.4
			_add("ramp", x, SPAWN_Z, _ramp_node())
			_star(x, 3.3, SPAWN_Z - 7.5)
			_star(x, 3.5, SPAWN_Z - 11.5)
		2: # wide cut
			for i in 3:
				_star(side * (8.5 + i), 0.9, SPAWN_Z - i * 5.0)
		3:
			for i in 4:
				_star(side * (-7.5 + i * 5.0), 0.9 if i in [0, 3] else 2.2, SPAWN_Z - i * 5.0)
	_pattern += 1


func _star(x: float, y: float, z: float) -> void:
	var n := Node3D.new()
	var rings := []
	for depth: float in [-0.09, 0.09]:
		var ring := []
		for i in 11:
			var a := i / 10.0 * TAU
			var rad := 0.46 if i % 2 == 0 else 0.21
			ring.append(Vector3(sin(a) * rad, cos(a) * rad, depth))
		rings.append(ring)
	var star := Toon.add(n, Toon.loft(rings, [Color.WHITE]), Color("ffd84a"))
	star.material_override = marker(Color("ffd84a"))
	_add("star", x, z, n, {"y": y})


func _buoy(color: Color, radius: float) -> Node3D:
	var n := Node3D.new()
	var buoy := Toon.add(n, Toon.ball(radius, 0.95), color, Vector3(0, radius * 0.45, 0))
	buoy.material_override = marker(color)
	return n


func _ramp_node() -> Node3D:
	var n := Node3D.new()
	var rings := []
	for i in 7:
		var t := i / 6.0
		var y := -0.1 + (RAMP_HEIGHT + 0.1) * pow(t, 1.35)
		var z := RAMP_LEN * (0.5 - t)
		var w := RAMP_WIDTH * 0.5
		rings.append([Vector3(-w, -0.4, z), Vector3(w, -0.4, z), Vector3(w, y, z), Vector3(w * 0.72, y, z), Vector3(-w * 0.72, y, z), Vector3(-w, y, z), Vector3(-w, -0.4, z)])
	Toon.add(n, Toon.loft(rings, [Color("23344d"), Color("ff5a5f"), Color.WHITE, Color("ffd84a"), Color.WHITE, Color("ff5a5f")]), Color.WHITE)
	for i in 3:
		var t := 0.3 + i * 0.2
		for s: float in [-1.0, 1.0]:
			Toon.add(n, Toon.box(Vector3(0.75, 0.04, 0.2)), Color("ff5a5f"),
				Vector3(s * 0.26, -0.06 + (RAMP_HEIGHT + 0.1) * pow(t, 1.35), RAMP_LEN * (0.5 - t)), Vector3(17, s * -35, 0), false)
	return n
