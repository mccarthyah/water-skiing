class_name Athlete
extends RefCounted
## Adult proportions, wetsuit and impact vest on the shared rider skeleton.
## Limb profiles run from -0.5 to 0.5 along the joint axis used by Toon.place.

const RUBBER := Color("151d26")
const SUIT := Color("243344")
const PANEL := Color("41576a")
const FLAME := Color("fa541c")
const TRIM := Color("ffab36")
const SHELL := Color("eef0e9")
const SKIN := Color("c3835b")


static func build(parent: Node3D, parts: Dictionary) -> void:
	var torso := ModelMesh.new()
	torso.profile([[-0.09, 0.119, 0.093], [0.02, 0.17, 0.133], [0.21, 0.14, 0.105],
		[0.45, 0.213, 0.123], [0.515, 0.225, 0.108], [0.56, 0.08, 0.075]], SUIT)
	torso.profile([[0.055, 0.166, 0.14], [0.19, 0.169, 0.141], [0.42, 0.218, 0.16],
		[0.51, 0.199, 0.135], [0.555, 0.123, 0.099]], FLAME)
	torso.profile([[0.51, 0.086, 0.081], [0.63, 0.065, 0.067], [0.71, 0.075, 0.07]], SKIN)
	for side: float in [-1, 1]:
		var tilt := Vector3(0.16, side * 0.36, -side * 0.17)
		torso.box(Vector3(side * 0.102, 0.42, 0.129), Vector3(0.059, 0.201, 0.03), RUBBER, tilt)
		torso.box(Vector3(side * 0.11, 0.433, 0.145), Vector3(0.045, 0.078, 0.009), SHELL, tilt)
		torso.box(Vector3(side * 0.085, 0.355, 0.151), Vector3(0.05, 0.024, 0.009), TRIM, tilt)
		torso.oval(Vector3(side * 0.128, 0.516, 0), Vector3(0.051, 0.047, 0.101), RUBBER)
	for h: float in [0.13, 0.258]:
		var w := 0.157 + h * 0.17
		torso.profile([[h, w, 0.155], [h + 0.042, w + 0.006, 0.159]], RUBBER)
		torso.box(Vector3(0, h + 0.021, 0.157), Vector3(0.072, 0.049, 0.019), PANEL)
	torso.box(Vector3(0, 0.394, 0.15), Vector3(0.022, 0.19, 0.024), RUBBER)
	parts.torso = torso.finish(parent)
	parts.head = _helmet(parent)

	var thigh := ModelMesh.new()
	thigh.profile([[-0.5, 0.06, 0.06], [-0.38, 0.092, 0.103], [-0.17, 0.09, 0.098],
		[0.21, 0.072, 0.078], [0.43, 0.062, 0.065], [0.5, 0.044, 0.05]], SUIT)
	thigh.profile([[0.06, 0.082, 0.09], [0.13, 0.08, 0.086]], PANEL)
	var shin := ModelMesh.new()
	shin.profile([[-0.5, 0.052, 0.051], [-0.34, 0.066, 0.07], [-0.13, 0.067, 0.072],
		[0.29, 0.041, 0.049], [0.5, 0.045, 0.047]], RUBBER)
	shin.profile([[-0.18, 0.069, 0.075], [0.18, 0.052, 0.06]], PANEL)
	var upper := ModelMesh.new()
	upper.profile([[-0.5, 0.045, 0.04], [-0.33, 0.074, 0.076], [-0.1, 0.065, 0.067],
		[0.32, 0.048, 0.052], [0.5, 0.037, 0.037]], SUIT)
	upper.profile([[-0.18, 0.071, 0.073], [-0.06, 0.068, 0.069]], FLAME)
	var fore := ModelMesh.new()
	fore.profile([[-0.5, 0.041, 0.043], [-0.23, 0.054, 0.055],
		[0.31, 0.033, 0.036], [0.5, 0.03, 0.031]], PANEL)
	fore.profile([[0.21, 0.04, 0.042], [0.4, 0.037, 0.038]], RUBBER)
	var hand := ModelMesh.new()
	hand.oval(Vector3.ZERO, Vector3(0.049, 0.048, 0.051), RUBBER)
	var boot := ModelMesh.new()
	boot.oval(Vector3(0, -0.006, -0.045), Vector3(0.072, 0.059, 0.147), RUBBER)
	boot.profile([[-0.038, 0.075, 0.105], [0.08, 0.069, 0.078], [0.127, 0.071, 0.074]], SUIT)
	boot.profile([[0.069, 0.073, 0.084], [0.101, 0.073, 0.082]], TRIM)
	boot.box(Vector3(0, -0.052, -0.041), Vector3(0.148, 0.027, 0.283), PANEL)
	var limbs := {"thigh": thigh, "shin": shin, "upper": upper, "fore": fore, "hand": hand, "foot": boot}
	for key: String in limbs:
		var shape: ModelMesh = limbs[key]
		var left := shape.finish(parent)
		parts[key + "_l"] = left
		parts[key + "_r"] = left.duplicate()
		parent.add_child(parts[key + "_r"])
	var grip := ModelMesh.new()
	grip.rail(Vector3.DOWN * 0.5, Vector3.UP * 0.5, 0.018, RUBBER)
	for s: float in [-1, 1]:
		grip.rail(Vector3.UP * s * 0.43, Vector3.UP * s * 0.51, 0.023, TRIM)
	parts.bar = grip.finish(parent)


static func _helmet(parent: Node3D) -> Node3D:
	var head := ModelMesh.new()
	head.profile([[-0.128, 0.046, 0.052, -0.049], [-0.075, 0.081, 0.091, -0.024],
		[0.01, 0.093, 0.111], [0.089, 0.08, 0.09]], SKIN)
	head.oval(Vector3(0, -0.012, -0.114), Vector3(0.019, 0.031, 0.022), SKIN)
	head.oval(Vector3(0, 0.014, -0.082), Vector3(0.102, 0.041, 0.053), Color("162632"))
	head.profile([[-0.044, 0.107, 0.116, 0.032], [0.035, 0.12, 0.143, 0.008],
		[0.093, 0.114, 0.138], [0.144, 0.079, 0.104], [0.159, 0.042, 0.058]], SHELL)
	head.oval(Vector3(0, 0.058, -0.106), Vector3(0.113, 0.015, 0.06), RUBBER)
	for s: float in [-1, 1]:
		head.oval(Vector3(s * 0.107, -0.014, 0.006), Vector3(0.015, 0.048, 0.051), RUBBER)
		head.rail(Vector3(s * 0.105, 0.005, 0), Vector3(s * 0.049, -0.117, -0.07), 0.011, RUBBER)
		head.oval(Vector3(s * 0.041, 0.143, 0.03), Vector3(0.011, 0.014, 0.067), RUBBER)
	head.profile([[-0.014, 0.119, 0.141, 0.02], [0.019, 0.122, 0.146, 0.014]], RUBBER)
	head.box(Vector3(0, 0.0, 0.162), Vector3(0.061, 0.038, 0.008), PANEL)
	return head.finish(parent, 0.35)


static func board(parent: Node3D, ski: bool) -> void:
	var length := 1.73 if ski else 1.46
	var width := 0.185 if ski else 0.45
	var rings := []
	for i in 25:
		var t := i / 12.0 - 1.0
		var tip := absf(t) if not ski or t < 0 else t * 0.4
		var w := width * 0.5 * sqrt(1.0 - 0.96 * pow(tip, 6.0))
		var y := (0.195 if ski else 0.097) * pow(tip, 3.0)
		var z := t * length * 0.5
		var ring := []
		for p: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(1, 0.04), Vector2(0.8, 0.04),
				Vector2(0.56, 0.04), Vector2(-0.56, 0.04), Vector2(-0.8, 0.04), Vector2(-1, 0.04), Vector2(-1, 0)]:
			ring.append(Vector3(p.x * w, y + p.y, z))
		rings.append(ring)
	var shape := Toon.loft(rings, [FLAME, RUBBER, FLAME, SHELL, SUIT, SHELL, FLAME, RUBBER], RUBBER, false)
	Toon.add(parent, shape, Color.WHITE, Vector3.ZERO, Vector3.ZERO, false)
