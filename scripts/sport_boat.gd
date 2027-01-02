class_name SportBoat
extends RefCounted
## Planing inboard, aligned with the existing bow, transom and both tow points.

const NAVY := Color("103047")
const BLUE := Color("197587")
const RUBBER := Color("131c23")
const PEARL := Color("f5f4e9")
const VINYL := Color("d4cec1")
const STEEL := Color("abbcc6")
const AMBER := Color("ec7126")


static func build(parent: Node3D) -> void:
	var hull := []
	# z, half-beam, keel height, chine height, sheer height
	for row: Array in [[-4.06,0.045,0.71,0.77,0.91], [-3.91,0.43,0.45,0.56,0.9],
			[-3.55,0.77,0.17,0.38,0.86], [-2.9,0.98,-0.04,0.21,0.83],
			[-2.0,1.13,-0.22,0.065,0.8], [-0.7,1.21,-0.31,-0.04,0.79],
			[0.65,1.22,-0.3,-0.065,0.81], [1.78,1.2,-0.25,-0.04,0.8],
			[2.1,1.16,-0.24,-0.03,0.77], [2.32,1.03,-0.19,-0.02,0.73]]:
		var z: float = row[0]
		var w: float = row[1]
		var chine: float = row[3]
		var top: float = row[4]
		var ring := [Vector3(0, row[2], z)]
		# A hard chine, two-tone gelcoat, pinstripe and raised rub rail.
		for p: Vector2 in [Vector2(0.85,0), Vector2(0.93,0.23), Vector2(0.976,0.53),
				Vector2(0.98,0.58), Vector2(1,0.87), Vector2(1.008,0.93),
				Vector2(0.99,1.0), Vector2(0.86,1.0)]:
			ring.append(Vector3(-w * p.x, lerpf(chine, top, p.y), z))
		for i in range(ring.size() - 1, -1, -1):
			ring.append(ring[i] * Vector3(-1, 1, 1))
		hull.append(ring)
	var stripe := [RUBBER, NAVY, BLUE, AMBER, NAVY, RUBBER, PEARL, PEARL]
	var colours := stripe + [VINYL]
	stripe.reverse()
	colours.append_array(stripe)
	var skin := Toon.add(parent, Toon.loft(hull, colours, NAVY), Color.WHITE, Vector3.ZERO, Vector3.ZERO, false)
	skin.material_override = skin.material_override.duplicate()
	skin.material_override.roughness = 0.24
	skin.material_override.metallic_specular = 0.29

	var deck := ModelMesh.new()
	var trim := ModelMesh.new()
	deck.box(Vector3(0, 0.807, 0.32), Vector3(2.04, 0.04, 2.43), RUBBER)
	deck.box(Vector3(0, 0.835, 1.66), Vector3(2.06, 0.145, 0.87), VINYL)
	deck.box(Vector3(0, 0.825, -1.15), Vector3(1.86, 0.18, 0.46), NAVY)
	deck.oval(Vector3(0, 0.85, -2.53), Vector3(0.746, 0.052, 1.05), NAVY)
	deck.oval(Vector3(0, 0.886, -2.54), Vector3(0.684, 0.041, 0.986), VINYL)
	for x: float in [-0.21, 0.21]:
		deck.box(Vector3(x, 0.923, -2.45), Vector3(0.023, 0.014, 1.43), NAVY)
	# Tinted raked windscreen with stainless framing.
	var glass := Color("315769")
	trim.box(Vector3(0, 1.1, -1.37), Vector3(1.58, 0.68, 0.032), glass, Vector3(0.72, 0, 0))
	trim.rail(Vector3(-0.8, 1.36, -1.145), Vector3(0.8, 1.36, -1.145), 0.027, STEEL)
	for s: float in [-1, 1]:
		trim.rail(Vector3(s * 0.99, 0.86, -1.89), Vector3(s * 0.76, 0.97, -3.11), 0.029, STEEL)
		trim.rail(Vector3(s * 0.76, 0.97, -3.11), Vector3(s * 0.75, 0.84, -3.15), 0.028, STEEL)
		trim.rail(Vector3(s * 0.24, 0.84, -1.61), Vector3(s * 0.24, 1.36, -1.15), 0.024, STEEL)
		trim.rail(Vector3(s * 0.79, 0.84, -1.61), Vector3(s * 0.79, 1.36, -1.15), 0.032, STEEL)
		trim.rail(Vector3(s * 0.79, 1.36, -1.15), Vector3(s * 1.09, 0.86, -0.12), 0.032, STEEL)
		trim.box(Vector3(s * 0.93, 1.005, -0.92), Vector3(0.03, 0.325, 1.19), glass, Vector3(0.18, 0.23 * s, 0))
		deck.box(Vector3(s * 0.94, 0.91, 0.68), Vector3(0.21, 0.24, 1.69), VINYL)
		deck.box(Vector3(s * 0.48, 0.924, 1.82), Vector3(0.92, 0.062, 0.52), PEARL)
		deck.box(Vector3(s * 0.794, 0.958, 1.82), Vector3(0.065, 0.009, 0.51), BLUE)
		deck.box(Vector3(s * 0.47, 0.943, 1.28), Vector3(0.91, 0.32, 0.22), VINYL, Vector3(0.18, 0, 0))
		deck.box(Vector3(s * 0.47, 1.094, 1.31), Vector3(0.92, 0.076, 0.24), NAVY)
		_crew(deck, s)
		_tower(trim, s)
	# Walk-through stern, grab rail, vents, cleats and teak swim step.
	deck.box(Vector3(0, 0.675, 2.286), Vector3(2.08, 0.172, 0.12), PEARL)
	deck.box(Vector3(0, 0.44, 2.333), Vector3(1.54, 0.225, 0.035), RUBBER)
	trim.rail(Vector3(-0.56, 0.684, 2.43), Vector3(0.56, 0.684, 2.43), 0.032, STEEL)
	for s: float in [-1, 1]:
		trim.rail(Vector3(s * 0.52, 0.684, 2.43), Vector3(s * 0.52, 0.684, 2.29), 0.029, STEEL)
		trim.rail(Vector3(s * 0.78, 0.79, 2.14), Vector3(s * 0.96, 0.79, 2.14), 0.03, STEEL)
		for j in 5:
			trim.box(Vector3(s * (0.38 + j * 0.073), 0.435, 2.356), Vector3(0.022, 0.124, 0.019), STEEL, Vector3(0, 0, s * 0.4))
		trim.oval(Vector3(s * 0.9, 0.49, 2.333), Vector3(0.089, 0.043, 0.03), AMBER)
	deck.box(Vector3(0, 0.201, 2.5), Vector3(1.95, 0.094, 0.58), RUBBER)
	for i in 13:
		deck.box(Vector3((i - 6) * 0.147, 0.256, 2.5), Vector3(0.138, 0.026, 0.54), Color("af7847"))
	trim.rail(Vector3(0, 0.84, 0.1), Vector3(0, 1.27, 0.1), 0.049, STEEL)
	trim.rail(Vector3(-0.78, 2.28, 0.1), Vector3(0.78, 2.28, 0.1), 0.055, RUBBER)
	trim.rail(Vector3(0, 2.28, 0.1), Vector3(0, 2.39, 0.1), 0.046, STEEL)
	deck.finish(parent)
	trim.finish(parent, 0.24, 0.32)


static func _tower(trim: ModelMesh, side: float) -> void:
	var top := Vector3(side * 0.77, 2.28, 0.1)
	var bend := Vector3(side * 0.934, 1.99, 0.45)
	trim.rail(Vector3(side * 1.102, 0.8, 0.92), bend, 0.082, RUBBER)
	trim.rail(bend, top, 0.078, RUBBER)
	trim.rail(Vector3(side * 1.106, 0.8, 0.34), top, 0.052, STEEL)
	trim.rail(Vector3(side * 1.105, 0.89, 0.32), Vector3(side * 1.105, 0.89, 0.88), 0.071, RUBBER)
	# Rear-facing speaker pod and grille.
	var pod := Vector3(side * 0.498, 2.12, 0.125)
	trim.rail(pod - Vector3.BACK * 0.18, pod + Vector3.BACK * 0.14, 0.133, RUBBER)
	trim.rail(pod + Vector3.BACK * 0.14, pod + Vector3.BACK * 0.17, 0.131, STEEL)
	trim.rail(pod + Vector3.BACK * 0.17, pod + Vector3.BACK * 0.177, 0.096, RUBBER)


static func _crew(deck: ModelMesh, side: float) -> void:
	var seat := Vector3(side * 0.49, 0.87, -0.49)
	var shirt := Color("31758a") if side > 0 else Color("bf4822")
	var skin := Color("bc815c")
	deck.box(seat + Vector3(0, 0.15, side * 0.19), Vector3(0.49, 0.34, 0.1), VINYL)
	deck.profile([[0.07,0.157,0.119], [0.34,0.188,0.128], [0.449,0.216,0.124], [0.51,0.091,0.071]], shirt, seat)
	deck.rail(seat + Vector3.UP * 0.46, seat + Vector3.UP * 0.64, 0.066, skin)
	deck.oval(seat + Vector3(0, 0.645, 0), Vector3(0.104, 0.143, 0.116), skin)
	deck.oval(seat + Vector3(0, 0.711, side * 0.024), Vector3(0.11, 0.104, 0.122), Color("503728"))
	deck.oval(seat + Vector3(0, 0.655, -side * 0.08), Vector3(0.111, 0.033, 0.055), RUBBER)
	deck.oval(seat + Vector3(0, 0.74, -side * 0.068), Vector3(0.12, 0.019, 0.114), NAVY)
	for x: float in [-1, 1]:
		var knee := seat + Vector3(x * 0.129, 0.084, -side * 0.428)
		deck.rail(seat + Vector3(x * 0.084, 0.085, 0), knee, 0.089, NAVY)
		var shoulder := seat + Vector3(x * 0.188, 0.41, 0)
		var elbow := seat + Vector3(x * 0.237, 0.208, -side * 0.123)
		var hand := knee + Vector3.UP * (0.216 if side > 0 else 0.097)
		deck.rail(shoulder, elbow, 0.067, shirt)
		deck.rail(elbow, hand, 0.044, skin)
		deck.oval(hand, Vector3(0.043, 0.046, 0.06), skin)
	if side > 0:
		for i in 12:
			var wheel := seat + Vector3(0, 0.286, -0.43)
			var a := i * TAU / 12.0
			var b := (i + 1) * TAU / 12.0
			deck.rail(wheel + Vector3(cos(a), sin(a), 0) * 0.15, wheel + Vector3(cos(b), sin(b), 0) * 0.15, 0.018, RUBBER)
