class_name Athlete
extends Node3D
## Retarget the shared joint solver onto the Blender skin. Joint positions are
## in the boat frame. Skeleton3D expects a local transform for each bone.

const MODEL := preload("res://assets/athlete.glb")
const RUBBER := Color("151d26")
const FLAME := Color("fa541c")
const TEAL := Color("13c5c2")

var skeleton: Skeleton3D
var _indices := {}
var _rest: Array[Basis] = []
var _poses: Array[Transform3D] = []
var _bar: MeshInstance3D
var _bridle: Array[MeshInstance3D] = []


func _ready() -> void:
	var model := MODEL.instantiate()
	add_child(model)
	skeleton = model.get_node("Athlete/Skeleton3D")
	for i in skeleton.get_bone_count():
		_indices[skeleton.get_bone_name(i)] = i
		_rest.append(skeleton.get_bone_global_rest(i).basis)
		_poses.append(Transform3D.IDENTITY)
	var grip := ModelMesh.new()
	grip.rail(Vector3.DOWN * 0.5, Vector3.UP * 0.5, 0.018, RUBBER)
	for s: float in [-1, 1]:
		grip.rail(Vector3.UP * s * 0.42, Vector3.UP * s * 0.51, 0.023, FLAME)
		grip.rail(Vector3.UP * s * 0.37, Vector3.UP * s * 0.4, 0.019, TEAL)
		_bridle.append(Toon.add(self, Toon.tube(0.009, 0.009, 1.0, 6), FLAME, Vector3.ZERO, Vector3.ZERO, false))
	_bar = grip.finish(self)


## Rotate the pelvis with the bindings and the shoulders towards the tow line.
## Keep both boots planted even when the two skis bank at different heights.
## Returns the hand position the rope is drawn to.
func pose(r: Rider, b: Basis, base: Vector3, lean: Vector3, boards: Array[Node3D], time: float) -> Vector3:
	var flying := r.state == Rider.State.FLYING
	var fallen := r.state == Rider.State.FALLEN
	var grabbing := flying and r.grab_in
	# Horizontal direction to the boat (the rope pull).
	var to_boat := (r.anchor - r.pos).slide(Vector3.UP).normalized()
	# Boarders stand side-on to the boat; skiers face forward.
	var pelvis := b if r.skis else b * Basis(Vector3.UP, PI * 0.5)
	var squat := clampf(r.crouch, 0.0, 1.0)
	var tuck := smoothstep(0.25, 0.8, squat) if grabbing else 0.0
	var hips := base + b.y * (lerpf(0.78, 0.42, squat) - 0.14 * tuck) + lean * 0.42
	hips += pelvis.z * squat * (0.22 if r.skis else 0.12)
	var spine := b.y + lean * 0.6
	if not flying and not fallen:
		spine += to_boat * (0.22 + 0.4 * squat)
	# Tuck the spine slightly when grabbing.
	spine = (spine + (pelvis.x * 0.52 - pelvis.z * 0.93) * tuck).normalized()
	var chest := hips + spine * 0.5
	var across := pelvis.x.slide(spine).normalized()
	if not flying and not fallen:
		# Twist the shoulders toward the tow line while riding.
		var toward := to_boat.cross(Vector3.UP).slide(spine).normalized()
		var twist := clampf(across.signed_angle_to(toward, spine), -1.02, 1.02)
		across = across.rotated(spine, twist * 0.83)
	var forward := spine.cross(across)
	joint("pelvis", hips, pelvis)
	joint("torso", hips, Basis(across, spine, -forward))
	# Head gaze blends forward stance with looking at the boat.
	var gaze := forward.lerp(to_boat, 0.12 if flying or fallen else 0.68).slide(spine).normalized()
	joint("head", chest + spine * 0.233 + gaze * 0.038, Basis(gaze.cross(spine), spine, -gaze))

	var pull := clampf(r.tension / 900.0, 0.0, 1.0)
	var aim := forward.lerp(to_boat, 0.23 if flying else 0.68).normalized()
	var handle := chest + aim * lerpf(0.39, 0.54, pull) - spine * (0.21 if flying else 0.15)
	for i in 2:
		var s := "l" if i == 0 else "r"
		var side := -1.0 if i == 0 else 1.0
		var board := boards[i] if r.gear == Rider.Gear.SKIS else boards[0]
		var hip := hips + pelvis.x * side * 0.1
		# Foot placement on the board, in the board's local frame.
		var foot := board.transform * (Vector3.UP * 0.1 if r.skis else Vector3(0, 0.105, -side * 0.27))
		if r.gear == Rider.Gear.SLALOM:
			foot = board.transform * Vector3(0, 0.129, 0.03 + side * 0.19)
		var yaw := -side * 0.047 if r.skis else PI * 0.5 - side * 0.21
		var boot := board.basis * Basis(Vector3.UP, yaw)
		# Two-bone IK for the knee, bending along the boot's side.
		var knee := RiderModel.solve_joint(hip, foot, 0.42, 0.42, -boot.z + pelvis.x * side * 0.18)
		limb("thigh_" + s, hip, knee, boot.x)
		limb("shin_" + s, knee, foot, boot.x)
		joint("foot_" + s, foot, boot)

		var shoulder := chest + across * side * 0.211
		var hand := handle + across * side * 0.12 ## hands straddle the bar
		if fallen:
			hand = shoulder + across * side * 0.35 + b.y * (0.25 + 0.2 * sin(time * 13.0 + side))
		elif grabbing and i == 1:
			# Grab: the right hand reaches a point on the board.
			var edge := Vector3(0.087, 0.054, -0.18) if r.skis else Vector3(-0.217, 0.054, -0.095)
			hand = shoulder + (board.transform * edge - shoulder).limit_length(0.61)
		elif flying and not grabbing and i == 0 and absf(r.spin) > 2.0:
			# Trick spin: the left arm flies out for balance.
			hand = shoulder + across * side * 0.4 + b.y * 0.25
		var elbow := RiderModel.solve_joint(shoulder, hand, 0.31, 0.31, -spine + across * side * 0.5)
		limb("upper_" + s, shoulder, elbow, across)
		var fore := limb("fore_" + s, elbow, hand, across)
		joint("hand_" + s, hand, fore)
	apply_pose()
	if fallen:
		handle = r.loose_handle()
	return grip(handle, Vector3.RIGHT if fallen else across, r.anchor)


## Set a bone's pose: the desired frame applied to its rest basis, positioned
## at `origin` in the boat's frame. The actual transform is computed in
## apply_pose(), which converts to local space for the Skeleton3D.
func joint(key: StringName, origin: Vector3, frame: Basis) -> void:
	var i: int = _indices[key]
	_poses[i] = Transform3D(frame * _rest[i], origin)


## Write all solved poses into the skeleton. Converts each bone's global
## pose to a local transform relative to its parent bone.
func apply_pose() -> void:
	for i in _poses.size():
		var parent := skeleton.get_bone_parent(i)
		var pose := _poses[i]
		if parent >= 0:
			pose = _poses[parent].inverse() * pose
		skeleton.set_bone_pose(i, pose)


## The rest limbs point down. Share a hinge axis across the bend to prevent
## a half-turn of the sleeve or trouser leg when the limb straightens.
## `lateral` is the shared hinge axis; returns the limb's frame at `a`.
func limb(key: StringName, a: Vector3, b: Vector3, lateral: Vector3) -> Basis:
	var y := b.direction_to(a) ## the limb's long axis points from b back to a
	var z := lateral.cross(y)
	if z.length_squared() < 0.0001:
		z = (Vector3.UP if absf(y.y) < 0.9 else Vector3.RIGHT).cross(y)
	z = z.normalized()
	var frame := Basis(y.cross(z), y, z)
	joint(key, a, frame)
	return frame


## Tube rider: hide the hand bar and its bridle lines.
func hide_grip() -> void:
	_bar.hide()
	for line in _bridle:
		line.hide()


## Place the tow bar across the grip, with bridle lines converging to a knot
## on the tow line. Returns the knot position the rope is drawn to.
func grip(centre: Vector3, across: Vector3, tow: Vector3) -> Vector3:
	var left := centre - across * 0.206
	var right := centre + across * 0.206
	Toon.place(_bar, left, right, 0.0)
	var knot := centre + centre.direction_to(tow) * 0.58
	Toon.place(_bridle[0], left, knot, 0.0)
	Toon.place(_bridle[1], right, knot, 0.0)
	return knot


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
		rings.append([Vector3(-w, y, z), Vector3(w, y, z), Vector3(w, y + 0.04, z),
			Vector3(-w, y + 0.04, z), Vector3(-w, y, z)])
	var deck := MeshInstance3D.new()
	deck.mesh = Toon.loft(rings, [Color.WHITE], Color.WHITE, false)
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://shaders/bindings.gdshader")
	paint.set_shader_parameter("half_size", Vector2(width, length) * 0.5)
	paint.set_shader_parameter("twin_tip", not ski)
	deck.material_override = paint
	parent.add_child(deck)
