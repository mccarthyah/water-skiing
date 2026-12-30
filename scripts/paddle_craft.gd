class_name PaddleCraft
extends Node3D
## Hull and paddlers share the pitch and roll of the local surface.

const DARK := Color("14243b")
const GOLD := Color("ffb617")
const RED := Color("ed3521")
const BLUE := Color("008bbf")
const SKIN := Color("bd7351")

var _crew: Array[Dictionary] = []
var _phase := 0.0


func build(kayak: bool) -> void:
	var hull := ModelMesh.new()
	if kayak:
		_kayak(hull)
		_paddler(Vector3(0, 0.19, 0.08), 0, BLUE, RED)
	else:
		_raft(hull)
		for side: float in [-1, 1]:
			for row in 2:
				_paddler(Vector3(side * 0.62, 0.41, -0.71 + row * 1.42), side, GOLD, RED if row else BLUE)
				hull.rail(Vector3(side * 0.57, 0.35, -0.72 + row * 1.42),
					Vector3(side * 0.42, 0.16, -1.37 + row * 1.42), 0.115, DARK)
	hull.finish(self, 0.48)
	stroke(0, false, false, 0)


func _kayak(hull: ModelMesh) -> void:
	var rings := []
	for j in 25:
		var t := j / 12.0 - 1.0
		var w := sqrt(maxf(0.003, 1.0 - t * t)) * (1.0 - 0.42 * t * t)
		var ring := []
		for i in 17:
			var a := TAU * i / 16.0
			ring.append(Vector3(0.405 * w * cos(a), 0.05 + 0.22 * pow(absf(t), 3.0) + 0.2 * w * sin(a), t * 1.49))
		rings.append(ring)
	hull.add(Toon.loft(rings, [Color.WHITE]), GOLD)
	hull.oval(Vector3(0, 0.226, 0.03), Vector3(0.315, 0.082, 0.54), DARK)
	for side: float in [-1, 1]:
		hull.rail(Vector3(side * 0.21, 0.244, 0.53), Vector3(-side * 0.14, 0.24, 0.91), 0.014, DARK)
		hull.rail(Vector3(side * 0.062, 0.288, 1.22), Vector3(side * 0.062, 0.35, 1.33), 0.021, DARK)
		hull.rail(Vector3(side * 0.38, 0.08, 0.29), Vector3(side * 0.28, 0.13, 0.85), 0.022, RED)
	hull.rail(Vector3(-0.062, 0.35, 1.33), Vector3(0.062, 0.35, 1.33), 0.021, DARK)


func _raft(hull: ModelMesh) -> void:
	# Sweep the inflatable collar round a rounded rectangle with a raised bow.
	var rings := []
	for j in 49:
		var a := TAU * j / 48.0
		var center := Vector3(0.87 * signf(cos(a)) * pow(absf(cos(a)), 0.58),
			0.19 + 0.22 * pow(absf(sin(a)), 6), 1.78 * sin(a))
		var normal := Vector3(cos(a), 0, 0.49 * sin(a)).normalized()
		var ring := []
		for i in 13:
			var b := TAU * i / 12.0
			ring.append(center + 0.305 * (cos(b) * normal + sin(b) * Vector3.UP))
		rings.append(ring)
		if j > 0:
			hull.rail(rings[j - 1][1], ring[1], 0.021, DARK)
		if j % 4 == 0:
			hull.oval(ring[1], Vector3(0.071, 0.06, 0.071), GOLD)
	hull.add(Toon.loft(rings, [Color.WHITE]), RED)
	hull.oval(Vector3(0, 0.05, 0), Vector3(0.95, 0.14, 1.85), DARK)
	for z: float in [-0.7, 0.7]:
		hull.rail(Vector3(-0.74, 0.24, z), Vector3(0.74, 0.24, z), 0.21, Color("44566a"))
	hull.rail(Vector3(-0.26, 0.52, 2.04), Vector3(0.26, 0.52, 2.04), 0.038, DARK)


func _paddler(seat: Vector3, side: float, helmet: Color, vest: Color) -> void:
	var torso := Node3D.new()
	add_child(torso)
	torso.position = seat
	var m := ModelMesh.new()
	m.profile([[0, 0.16, 0.13], [0.17, 0.19, 0.14], [0.47, 0.232, 0.16], [0.53, 0.15, 0.12]], vest)
	m.oval(Vector3(0, 0.65, -0.03), Vector3(0.126, 0.155, 0.135), SKIN)
	m.oval(Vector3(0, 0.733, -0.02), Vector3(0.157, 0.136, 0.172), helmet)
	m.oval(Vector3(0, 0.69, -0.113), Vector3(0.158, 0.032, 0.128), helmet)
	m.oval(Vector3(0, 0.646, -0.114), Vector3(0.127, 0.048, 0.057), DARK)
	for s: float in [-1, 1]:
		m.rail(Vector3(s * 0.088, 0.12, 0.118), Vector3(s * 0.136, 0.494, 0.129), 0.025, DARK)
		m.oval(Vector3(s * 0.068, 0.803, 0.099), Vector3(0.017, 0.023, 0.024), DARK)
		m.oval(Vector3(s * 0.215, 0.425, 0), Vector3(0.085, 0.098, 0.1), DARK)
	for y: float in [0.18, 0.29]:
		m.box(Vector3(0, y, 0.137), Vector3(0.35, 0.037, 0.044), DARK)
	m.box(Vector3(0, 0.407, 0.154), Vector3(0.162, 0.058, 0.02), Color.WHITE)
	m.finish(torso)
	var paddle := ModelMesh.new()
	paddle.rail(Vector3(-0.91 if side == 0 else -0.38, 0, 0), Vector3(0.91, 0, 0), 0.022, DARK)
	for s: float in [-1, 1]:
		if s < 0 and side != 0:
			paddle.rail(Vector3(-0.38, 0, -0.07), Vector3(-0.38, 0, 0.07), 0.027, GOLD)
			continue
		paddle.oval(Vector3(s * 0.934, 0, 0), Vector3(0.258, 0.103, 0.026), GOLD if side != 0 else RED)
		paddle.rail(Vector3(s * 0.71, 0, 0), Vector3(s * 0.97, 0, 0), 0.03, DARK)
	for s: float in [-1, 1]:
		paddle.oval(Vector3(0.34 * s, 0, 0), Vector3(0.064, 0.061, 0.061), SKIN)
	var arms := []
	for i in 4:
		arms.append(Toon.limb(torso, 0.064 if i % 2 == 0 else 0.051, DARK))
	_crew.append({"body": torso, "side": side, "shaft": paddle.finish(torso), "arms": arms})


func stroke(dt: float, power: bool, brace: bool, steer: float) -> void:
	_phase += dt * (6.8 if power else 3.8)
	for person in _crew:
		var side: float = person.side
		var body: Node3D = person.body
		var shaft: Node3D = person.shaft
		var t := _phase + body.position.z * 0.23
		var dip := 0.0 if brace else sin(t)
		var reach := 0.0 if brace else cos(t)
		body.rotation = Vector3(-0.16 - 0.11 * reach, -0.19 * reach * (side if side else 1.0), -0.12 * steer)
		if side == 0:
			shaft.position = Vector3(0, 0.31 if brace else 0.39, -0.35)
			shaft.rotation = Vector3(0, 0.49 * reach, -0.77 * dip if not brace else -0.36 * steer)
		else:
			shaft.position = Vector3(side * 0.19, 0.36, -0.30 - 0.27 * reach)
			shaft.rotation = Vector3(0, PI if side < 0 else 0.0, -0.78 - 0.36 * dip)
		# Hands are fixed to the paddle. Bend each elbow out from its grip.
		for i in 2:
			var s := 2.0 * i - 1.0
			var shoulder := Vector3(s * 0.214, 0.424, 0)
			var hand := shaft.transform * Vector3(s * (-0.34 if side < 0 else 0.34), 0, 0)
			var elbow := shoulder.lerp(hand, 0.5) + Vector3(s * 0.1, -0.13, 0.04)
			Toon.place(person.arms[2 * i], shoulder, elbow)
			Toon.place(person.arms[2 * i + 1], elbow, hand)
