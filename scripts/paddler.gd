class_name Paddler
extends Athlete
## The realistic athlete, seated in a raft or kayak and gripping a paddle.
## Poses are in the craft's frame with the nose towards -Z.

const SUIT_SKIN := Color("dd9c76")
const VEST := Color("ff812e")
const VEST_EDGE := Color("c73f22")
const VEST_MARK := Color("ffc248")
const SHELL := Color("f5f7f6")

static var _kits := {}

var seat := Vector3.ZERO
var side := 0.0 # raft paddling side, 0 for a double-bladed kayak paddle
var paddle: Node3D


## Kit colours are vest, helmet and skin.
func dress(kit: Array) -> void:
	hide_grip()
	var key := str(kit)
	if not _kits.has(key):
		_kits[key] = _dye(kit)
	(skeleton.get_node("Summit") as MeshInstance3D).mesh = _kits[key]


## Repaint the shared model. Its colours are stored on the vertices.
func _dye(kit: Array) -> ArrayMesh:
	var vest: Color = kit[0]
	var swaps := {VEST: vest, VEST_EDGE: vest.darkened(0.42), VEST_MARK: Color("d9dde0"),
		SHELL: kit[1], SUIT_SKIN: kit[2], Color("a46046"): (kit[2] as Color).darkened(0.35)}
	var source: Mesh = (skeleton.get_node("Summit") as MeshInstance3D).mesh
	var out := ArrayMesh.new()
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		for i in colors.size():
			for from: Color in swaps:
				var linear := Color(pow(from.r, 2.2), pow(from.g, 2.2), pow(from.b, 2.2))
				var c := colors[i]
				if absf(c.r - linear.r) + absf(c.g - linear.g) + absf(c.b - linear.b) < 0.03:
					var to: Color = swaps[from]
					colors[i] = Color(pow(to.r, 2.2), pow(to.g, 2.2), pow(to.b, 2.2))
					break
		arrays[Mesh.ARRAY_COLOR] = colors
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(surface, source.surface_get_material(surface))
	return out


## Furthest either hand sits from its shoulder. Beyond 0.62 it leaves the arm.
func stretch() -> float:
	var worst := 0.0
	for s in ["l", "r"]:
		worst = maxf(worst, _poses[_indices["upper_" + s]].origin.distance_to(_poses[_indices["hand_" + s]].origin))
	return worst


## One frame of the stroke. t is its phase, drive how hard the crew pulls.
func row(t: float, drive: float, brace: bool, steer: float) -> void:
	var reach := 0.0 if brace else cos(t) # 1 at the catch, -1 at the exit
	var dip := 0.0 if brace else sin(t)
	var kayak := side == 0.0
	var lean := (0.2 if kayak else 0.26) + reach * (0.05 if kayak else 0.17) * (0.7 + 0.3 * drive) + (0.16 if brace else 0.0)
	# Wind the shoulders up for each stroke, reaching with the lower hand.
	var twist := (-0.42 * reach) if kayak else (side * 0.36 * reach)
	var tilt := -0.13 * steer - (0.0 if kayak else side * (0.12 + 0.06 * dip))
	var spine := Vector3(-tilt, 1, -lean).normalized()
	var across := Vector3.RIGHT.rotated(Vector3.UP, twist).slide(spine).normalized()
	var forward := spine.cross(across)
	joint("pelvis", seat, Basis(Vector3.UP, twist * 0.25) * Basis(Vector3.RIGHT, 0.12))
	joint("torso", seat, Basis(across, spine, -forward))
	# Watch the river, not the paddle.
	var chest := seat + spine * 0.5
	var gaze := Vector3(0.22 * steer, -0.12, -1).normalized()
	var neck := (spine + Vector3.UP).normalized()
	gaze = gaze.slide(neck).normalized()
	joint("head", chest + spine * 0.233, Basis(gaze.cross(neck), neck, -gaze))

	var grips := _hold(chest, reach, dip, brace, steer)
	# Draw the paddle in until both hands can hold it.
	for pass_over in 4:
		for i in 2:
			var shoulder := chest + across * (2.0 * i - 1.0) * 0.211
			var pull := grips[i] - shoulder
			var excess := pull.length() - 0.6
			if excess > 0.0:
				var shift := pull.normalized() * -excess
				paddle.position += shift
				grips[0] += shift
				grips[1] += shift
	var shaft: Vector3 = grips[0].direction_to(grips[1])
	for i in 2:
		var s := "l" if i == 0 else "r"
		var out := -1.0 if i == 0 else 1.0
		var shoulder := chest + across * out * 0.211
		var hand: Vector3 = grips[i]
		var elbow := RiderModel.solve_joint(shoulder, hand, 0.31, 0.31, -Vector3.UP + across * out * 0.75 - forward * 0.25)
		limb("upper_" + s, shoulder, elbow, across)
		limb("fore_" + s, elbow, hand, across)
		# Curl the fingers around the shaft itself.
		var wrist := hand.direction_to(elbow).slide(shaft).normalized()
		joint("hand_" + s, hand, Basis(shaft, wrist, shaft.cross(wrist)))
		_leg(s, out, kayak)
	apply_pose()


func _leg(s: String, out: float, kayak: bool) -> void:
	var hip := seat + Vector3(out * 0.1, 0, 0)
	var foot: Vector3
	var bend: Vector3
	if kayak:
		# Knees braced under the deck, feet on the pegs inside the bow.
		foot = seat + Vector3(out * 0.09, -0.07, -0.81)
		bend = Vector3(out, -0.1, 0)
	else:
		# Sit on the tube with both feet wedged in on the raft floor.
		foot = Vector3(seat.x - side * 0.4 + out * 0.09, 0.27, seat.z - 0.30 + out * side * 0.14)
		bend = Vector3(0, 1, -0.55)
	var knee := RiderModel.solve_joint(hip, foot, 0.42, 0.42, bend)
	limb("thigh_" + s, hip, knee, Vector3.RIGHT)
	limb("shin_" + s, knee, foot, Vector3.RIGHT)
	var sole := Basis(Vector3.RIGHT, -1.25) if kayak else Basis(Vector3.UP, side * 0.35)
	joint("foot_" + s, foot, sole)


## Place the paddle and return where the left and right hands hold it.
func _hold(chest: Vector3, reach: float, dip: float, brace: bool, steer: float) -> Array[Vector3]:
	if side == 0.0:
		var middle := chest + Vector3(0, -0.17 if not brace else -0.24, -0.42)
		var frame := Basis.from_euler(Vector3(0, 0.42 * reach, -0.62 * dip if not brace else -0.3 * steer))
		# Drop the wrist to square each blade as it enters.
		paddle.transform = Transform3D(frame * Basis(Vector3.RIGHT, 0.35 * reach), middle)
		return [middle - frame.x * 0.33, middle + frame.x * 0.33]
	# The inner hand caps the T-grip. The outer hand slides past the hip.
	var top := chest + Vector3(side * 0.02, 0.02, -0.36 - 0.10 * reach)
	var blade := Vector3(seat.x + side * 0.46, -0.10 + 0.34 * maxf(0.0, -dip) + 0.03 * dip, seat.z - 0.42 - 0.50 * reach)
	if brace:
		top = chest + Vector3(-side * 0.02, -0.12, -0.36)
		blade = Vector3(seat.x + side * 0.72, 0.13, seat.z - 0.25)
	var down := top.direction_to(blade)
	# Shaft along local X, blade face turned square to the pull.
	var face := Vector3.FORWARD.slide(down).normalized()
	paddle.transform = Transform3D(Basis(down, face.cross(down), face), top)
	var lower := top + down * 0.62
	var hands: Array[Vector3] = [top, lower]
	if side < 0.0:
		hands.reverse()
	return hands
