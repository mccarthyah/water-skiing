class_name LakeHouse
extends RefCounted
## The front gable faces the lake (+Z). All fittings including the dock
## are baked together in the house's local frame, one draw per shore chunk.

# Vertex alpha selects the finish in lodge.gdshader. The surface is opaque.
const CEDAR := Color("9c5833ff")
const BEAM := Color("503022ff")
const OAK := Color("bc8756ff")
const FASCIA := Color("e3cda3ff")
const SLATE := Color("28333c00")
const GLASS := Color("38586955")
const STONE := Color("736961aa")


static func build(parent: Node3D, floor_height: float) -> void:
	var m := ModelMesh.new()
	m.box(Vector3(0, -1.59, 0), Vector3(10.1, 3.18, 7.7), STONE)
	m.box(Vector3(0, 1.8, 0), Vector3(10, 3.6, 7.6), BEAM)
	var gable := PrismMesh.new()
	gable.size = Vector3(10, 3.8, 7.6)
	m.add(gable, CEDAR, Vector3(0, 5.5, 0))
	# Horizontal cedar cladding with recessed joints on all four walls.
	for i in 16:
		var shade := CEDAR.lerp(OAK, 0.14 * (i % 3))
		m.box(Vector3(0, 0.112 + i * 0.225, 0), Vector3(10.06, 0.21, 7.68), shade)
	for side: float in [-1, 1]:
		_roof(m, side)
		# Framed side windows, also visible during a wide cut towards the bank.
		for z: float in [-2.27, 0.0, 2.27]:
			m.box(Vector3(side * 5.04, 1.86, z), Vector3(0.1, 2.1, 1.7), FASCIA)
			m.box(Vector3(side * 5.1, 1.86, z), Vector3(0.05, 1.94, 1.53), GLASS)
			m.box(Vector3(side * 5.15, 1.86, z), Vector3(0.055, 1.94, 0.08), BEAM)
		for x: float in [0.87, 2.9, 4.85]:
			m.box(Vector3(x * side, 1.83, 3.94), Vector3(0.2, 3.66, 0.19), BEAM)
		for x: float in [1.87, 3.87]:
			m.box(Vector3(side * x, 1.76, 3.87), Vector3(1.77, 2.79, 0.09), GLASS)
			m.box(Vector3(side * x, 2.713, 3.96), Vector3(1.85, 0.087, 0.09), OAK)
			m.box(Vector3(side * x, 0.39, 3.985), Vector3(1.97, 0.135, 0.21), FASCIA)
	# Glazed loft with exposed rafters under a deep roof overhang.
	var panes := PrismMesh.new()
	panes.size = Vector3(8.24, 3.07, 0.12)
	m.add(panes, GLASS, Vector3(0, 5.25, 3.827))
	for i in range(-3, 4):
		var h := 3.28 - 0.88 * absf(i)
		m.box(Vector3(i * 1.135, 3.65 + h * 0.5, 3.965), Vector3(0.13, h, 0.15), BEAM)
	m.box(Vector3(0, 3.55, 4.02), Vector3(10.64, 0.25, 0.29), BEAM)
	m.box(Vector3(0, 1.39, 3.885), Vector3(1.48, 2.78, 0.13), BEAM)
	m.box(Vector3(0, 1.45, 3.99), Vector3(1.17, 2.34, 0.09), Color("c9853f"))
	m.box(Vector3(0, 1.78, 4.06), Vector3(0.91, 1.23, 0.07), GLASS)
	m.rail(Vector3(0.47, 0.95, 4.12), Vector3(0.47, 1.33, 4.12), 0.036, SLATE)
	for i in 17:
		var brick := STONE.lerp(FASCIA, 0.047 * (i % 3))
		m.box(Vector3(3.55, 0.22 + i * 0.44, -1.37), Vector3(1.24, 0.435, 1.43), brick)
	m.box(Vector3(3.55, 7.53, -1.37), Vector3(1.48, 0.17, 1.67), SLATE)
	_porch(m, floor_height)
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/lodge.gdshader")
	m.finish(parent).material_override = material


static func _roof(m: ModelMesh, side: float) -> void:
	var slope := Vector3(0, 0, -side * atan(0.76))
	var mid := Vector3(side * 2.91, 5.25, 0.47)
	m.box(mid, Vector3(7.4, 0.24, 10.82), SLATE, slope)
	for i in 19:
		var z := -4.72 + i * 0.58
		m.box(Vector3(mid.x, 5.424, z), Vector3(7.4, 0.062, 0.056), Color("36414d00"), slope)
	m.box(Vector3(mid.x, 5.2, 5.92), Vector3(7.39, 0.25, 0.16), FASCIA, slope)
	m.box(Vector3(mid.x, 5.0, 5.6), Vector3(7.23, 0.27, 0.26), BEAM, slope)
	m.box(Vector3(side * 4.84, 1.54, 5.59), Vector3(0.26, 3.28, 0.26), BEAM)


static func _porch(m: ModelMesh, floor_height: float) -> void:
	m.box(Vector3(0, -0.115, 4.87), Vector3(10.7, 0.23, 2.72), OAK)
	for side: float in [-1, 1]:
		for i in 5:
			m.box(Vector3(side * (1.05 + i * 1.04), 0.36, 6.0), Vector3(0.102, 1.12, 0.11), BEAM)
		for y: float in [0.34, 0.87]:
			m.box(Vector3(side * 3.13, y, 6), Vector3(4.32, 0.086, 0.13), OAK)
		for x: float in [1.16, 4.84]:
			m.box(Vector3(side * x, -1.65, 5.85), Vector3(0.41, 3.12, 0.41), STONE)
		m.box(Vector3(side * 3.04, -0.3, 5.85), Vector3(4.5, 0.24, 0.28), BEAM)
	# Step down to the dock, whose deck always stays 0.64 m above water.
	var drop := floor_height - 0.64
	for s: float in [-1, 1]:
		var start := Vector3(s * 0.94, -0.18, 6.18)
		var end := Vector3(s * 0.94, -drop - 0.17, 9.94)
		m.rail(start - Vector3.UP * 0.15, end - Vector3.UP * 0.15, 0.125, BEAM)
		m.rail(start + Vector3.UP, end + Vector3.UP, 0.057, OAK)
		for t: float in [0, 0.5, 1]:
			var post := start.lerp(end, t)
			m.rail(post, post + Vector3.UP, 0.058, BEAM)
	for i in 10:
		m.box(Vector3(0, -drop * (i + 1) / 10.0 - 0.08, 6.39 + i * 0.37), Vector3(2.04, 0.16, 0.39), OAK)
	for i in 35:
		m.box(Vector3(0, -drop - 0.075, 10.0 + i * 0.246), Vector3(2.24, 0.15, 0.236), OAK.lerp(CEDAR, 0.16 * (i % 3)))
	for s: float in [-1, 1]:
		m.box(Vector3(s * 0.98, -drop - 0.18, 14.18), Vector3(0.14, 0.22, 8.6), BEAM)
		for z: float in [10.4, 13.0, 15.6, 18.04]:
			m.rail(Vector3(s * 1.13, -drop - 1.33, z), Vector3(s * 1.13, -drop + 0.43, z), 0.131, BEAM)
			m.box(Vector3(s * 1.13, -drop + 0.44, z), Vector3(0.25, 0.071, 0.25), FASCIA)
