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

var scenery: Scenery
var items: Array[Dictionary] = []
var mode := ""
var _next_at := 0.0
var _pattern := 0
var _t := 0.0
var _markers := {}
var _night := 0.0
var _realistic := false
var _deck_mesh: Mesh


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


func set_realistic(active: bool) -> void:
	if _realistic == active:
		return
	_realistic = active
	for it in items:
		if it.type == "ramp":
			_style_ramp(it.node)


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
	# Spawn the next wake feature when the boat reaches the next marker.
	if mode == "wake" and distance > _next_at:
		_spawn_feature()
		_next_at = distance + 62.0
	var pointed := false
	for it in items:
		it.z += speed * dt ## items stream towards +z with the boat
		var node: Node3D = it.node
		var y := 0.0
		match it.type:
			"star":
				# Stars bob and spin; collected when the rider passes close.
				y = it.y + sin(_t * 3.0 + it.z * 0.2) * 0.12
				if not it.done and rider.state != Rider.State.FALLEN:
					if Vector3(it.x, y, it.z).distance_to(rider.pos + Vector3(0, 0.8, 0)) < 1.45:
						it.done = true
						node.visible = false
						star_taken.emit(Vector3(it.x, y, it.z))
			"buoy":
				if not it.done and it.z >= rider.pos.z:
					it.done = true
					# Cleared if the rider passed outside the buoy's x.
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
		_place(it, y)
	# Remove items that have streamed past the rider.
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
				return _deck_height(t)
	return -99.0


static func _deck_height(t: float) -> float:
	return -0.1 + (RAMP_HEIGHT + 0.1) * pow(t, 1.35)


func _place(it: Dictionary, y: float) -> void:
	var pose := scenery.course_transform(it.x, it.z)
	if it.type == "star":
		pose.basis = Basis(Vector3.UP, _t * 3.0)
	elif it.type in ["gate", "buoy"] and it.z > -60.0:
		y = get_parent().surface(pose.origin.x, pose.origin.z)
	pose.origin.y = y
	it.node.transform = pose


func _add(type: String, x: float, z: float, node: Node3D, extra := {}) -> void:
	add_child(node)
	var it := {"type": type, "x": x, "z": z, "node": node, "done": false}
	it.merge(extra)
	_place(it, it.get("y", 0.0))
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
	var root := Node3D.new()
	_style_ramp(root)
	return root


func _style_ramp(root: Node3D) -> void:
	var drawn := root.get_node_or_null("Painted")
	var deck := root.get_node_or_null("Deck")
	if _realistic and not deck:
		if not _deck_mesh:
			_deck_mesh = _floating_ramp()
		deck = MeshInstance3D.new()
		deck.mesh = _deck_mesh
		deck.name = "Deck"
		root.add_child(deck)
	elif not _realistic and not drawn:
		drawn = _painted_ramp()
		drawn.name = "Painted"
		root.add_child(drawn)
	if deck:
		deck.visible = _realistic
	if drawn:
		drawn.visible = not _realistic


func _floating_ramp() -> Mesh:
	var m := ModelMesh.new()
	var steel := Color("8897a0")
	var orange := Color("e74b16")
	var rubber := Color("1a2e3c")
	var white := Color("f6f3e7")
	var w := RAMP_WIDTH * 0.5
	# Lay the panels along exactly the same curve as the collision surface.
	for i in 16:
		var t := i / 16.0
		var y := _deck_height(t)
		var rise := _deck_height(t + 1.0 / 16.0) - y
		var run := RAMP_LEN / 16.0
		var length := Vector2(run, rise).length()
		var rot := Vector3(atan2(rise, run), 0, 0)
		var normal := Basis.from_euler(rot).y
		var centre := Vector3(0, y + rise * 0.5, RAMP_LEN * (0.5 - t) - run * 0.5)
		m.box(centre - normal * 0.072, Vector3(RAMP_WIDTH - 0.08, 0.144, length + 0.003), rubber, rot)
		var paint := Color("a4aeb1") if i % 2 else Color("98a3a9")
		m.box(centre, Vector3(RAMP_WIDTH - 0.34, 0.015, length - 0.006), paint, rot)
		for s: float in [-1, 1]:
			m.box(centre + Vector3(s * (w - 0.09), -0.057, 0), Vector3(0.18, 0.14, length), orange, rot)
			m.box(centre + Vector3(s * (w - 0.28), 0.013, 0), Vector3(0.062, 0.012, length), white, rot)
			if i in [6, 10, 14]:
				var arrow := Basis.from_euler(rot) * Basis(Vector3.UP, s * 0.96)
				m.box(centre + Vector3(s * 0.307, 0.023, 0), Vector3(0.132, 0.016, 0.78), orange, arrow.get_euler())
	for s: float in [-1, 1]:
		var x := s * (w - 0.22)
		m.box(Vector3(x, -0.063, -0.76), Vector3(0.41, 0.41, 4.12), rubber)
		m.box(Vector3(x, 0.104, -0.76), Vector3(0.43, 0.061, 4.12), orange)
		for i in range(3, 9):
			var t := i / 8.0
			var foot := Vector3(x, 0.085, RAMP_LEN * (0.5 - t))
			var top := Vector3(x, _deck_height(t) - 0.1, foot.z)
			m.rail(foot, top, 0.058, steel)
			m.rail(foot + Vector3.BACK * RAMP_LEN / 8.0, top, 0.038, steel)
			if i % 2 == 0:
				m.rail(top, Vector3(0, 0.1, top.z), 0.036, steel)
	return m.bake(0.56)


func _painted_ramp() -> Node3D:
	var n := Node3D.new()
	var rings := []
	for i in 7:
		var t := i / 6.0
		var y := _deck_height(t)
		var z := RAMP_LEN * (0.5 - t)
		var w := RAMP_WIDTH * 0.5
		rings.append([Vector3(-w, -0.4, z), Vector3(w, -0.4, z), Vector3(w, y, z), Vector3(w * 0.72, y, z), Vector3(-w * 0.72, y, z), Vector3(-w, y, z), Vector3(-w, -0.4, z)])
	Toon.add(n, Toon.loft(rings, [Color("23344d"), Color("ff5a5f"), Color.WHITE, Color("ffd84a"), Color.WHITE, Color("ff5a5f")]), Color.WHITE)
	for i in 3:
		var t := 0.3 + i * 0.2
		for s: float in [-1.0, 1.0]:
			Toon.add(n, Toon.box(Vector3(0.75, 0.04, 0.2)), Color("ff5a5f"),
				Vector3(s * 0.26, _deck_height(t) + 0.04, RAMP_LEN * (0.5 - t)), Vector3(17, s * -35, 0), false)
	return n
