class_name RiderModel
extends Node3D
## Both rider models share the same joints, solved from the physics state.

const SKIN := Color("f2b48c")
const SUIT := Color("23344d")
const VEST := Color("ff5a5f")
const TRIM := Color("ffd84a")

var handle := Vector3(0, 1, 17)
var realistic := false
var athlete: Athlete

var _parts := {}
var _boards: Array[Node3D] = []
var _gear := Rider.Gear.BOARD
var _lean := Vector3.ZERO
var _chest_dir := Vector3.FORWARD
var _t := 0.0


func set_realistic(active: bool, rider: Rider) -> void:
	if realistic == active:
		return
	realistic = active
	if not _boards.is_empty():
		build(rider.gear)
		pose(rider, 0.0) # The regular pose update may be paused.


func build(gear: Rider.Gear) -> void:
	for c in get_children():
		c.hide()
		c.queue_free()
	_parts.clear()
	athlete = null
	_boards.clear()
	if gear != _gear:
		_lean = Vector3.ZERO
	_gear = gear
	var skis := gear == Rider.Gear.SKIS
	var count := 2 if skis else 1
	for i in count:
		var holder := Node3D.new()
		add_child(holder)
		_boards.append(holder)
		if gear == Rider.Gear.SLALOM:
			TowGear.single_ski(holder, realistic)
		elif gear == Rider.Gear.KNEE:
			TowGear.kneeboard(holder)
		elif gear == Rider.Gear.TUBE:
			TowGear.tube(holder, realistic)
		elif realistic:
			Athlete.board(holder, skis)
		elif skis:
			Toon.add(holder, Toon.plank(1.75, 0.2, 0.26, false), Color("ffd84a"))
			Toon.add(holder, Toon.box(Vector3(0.1, 0.012, 0.85)), Color("ff5a5f"), Vector3(0, 0.05, 0.1), Vector3.ZERO, false)
		else:
			Toon.add(holder, Toon.plank(1.45, 0.46, 0.13, true), Color("7be0a6"))
			Toon.add(holder, Toon.box(Vector3(0.42, 0.012, 0.13)), Color("ffffff"), Vector3(0, 0.052, 0), Vector3.ZERO, false)
			Toon.add(holder, Toon.box(Vector3(0.36, 0.012, 0.1)), Color("ff5a5f"), Vector3(0, 0.075, 0.52), Vector3(-9, 0, 0), false)
			Toon.add(holder, Toon.box(Vector3(0.36, 0.012, 0.1)), Color("ff5a5f"), Vector3(0, 0.075, -0.52), Vector3(9, 0, 0), false)
	if realistic:
		athlete = Athlete.new()
		add_child(athlete)
		if gear == Rider.Gear.TUBE:
			athlete.hide_grip()
		return
	for s: String in ["l", "r"]:
		_parts["foot_" + s] = Toon.add(self, Toon.box(Vector3(0.14, 0.13, 0.28)), SUIT)
		_parts["shin_" + s] = Toon.limb(self, 0.07, SKIN)
		_parts["thigh_" + s] = Toon.limb(self, 0.095, Color("3f7fd1"))
		_parts["upper_" + s] = Toon.limb(self, 0.058, SKIN)
		_parts["fore_" + s] = Toon.limb(self, 0.05, SKIN)
		_parts["hand_" + s] = Toon.add(self, Toon.ball(0.07), SKIN)
	_parts["torso"] = Toon.limb(self, 0.19, VEST)
	_parts["belt"] = Toon.limb(self, 0.2, TRIM)
	var head := Node3D.new()
	add_child(head)
	Toon.add(head, Toon.ball(0.2), SKIN)
	var helmet := Toon.ball(0.225)
	helmet.is_hemisphere = true
	helmet.height = 0.225
	Toon.add(head, helmet, TRIM if not skis else Color("ff9f43"), Vector3(0, 0.02, 0.0))
	Toon.add(head, Toon.box(Vector3(0.3, 0.09, 0.06)), SUIT, Vector3(0, 0.03, -0.17), Vector3.ZERO, false)
	_parts["head"] = head
	if gear != Rider.Gear.TUBE:
		_parts["bar"] = Toon.add(self, Toon.tube(0.022, 0.022, 0.42, 6), Color("23344d"))


func pose(r: Rider, dt: float) -> void:
	if _boards.is_empty():
		return
	_t += dt
	var b := r.body_basis()
	var up := b.y
	var flying := r.state == Rider.State.FLYING
	var fallen := r.state == Rider.State.FALLEN
	# Rotate about the middle of the body, not the board
	var base := r.pos
	if flying or fallen:
		base += (Vector3.UP - up) * 0.75 ## lift the pivot to the body centre
	# Direction to the boat, ignoring the vertical (horizontal pull only).
	var to_boat := (r.anchor - r.pos) * Vector3(1, 0, 1)
	to_boat = to_boat.normalized()

	# Lean away from the pull, and into the turn
	var want := Vector3.ZERO
	if r.state == Rider.State.RIDING:
		# Lean back against the rope and sideways into the carve, scaled by grip.
		want = -to_boat * (0.22 + 0.25 * absf(r.edge)) + Vector3(r.edge * 0.75, 0, 0)
		want *= 0.35 + 0.65 * r.get_up ## ease the lean in as the rider recovers
	_lean = _lean.lerp(want, 1.0 - exp(-10.0 * dt))

	# Kneeboard and tube pose from the deck; the rest build a standing pose.
	if _gear == Rider.Gear.KNEE or _gear == Rider.Gear.TUBE:
		_pose_low(r, b)
		return
	var _skis := r.skis
	var roll := Basis(b.z, -r.edge * 0.62) ## bank the board/skis into the turn
	var feet: Array[Vector3] = []
	for i in 2:
		var sgn := -1.0 if i == 0 else 1.0
		var at := base + b * (Vector3(sgn * 0.17, 0, 0.08 - sgn * 0.12) if _skis else Vector3(0, 0, sgn * 0.27))
		if _gear == Rider.Gear.SLALOM:
			at = base + roll * b * Vector3(0, 0.02, 0.03 + sgn * 0.19)
		elif _skis:
			_boards[i].transform = Transform3D(roll * b, at + Vector3(0, 0.02 + sgn * r.edge * 0.05, 0))
		if not realistic:
			feet.append(at + (roll * b).y * 0.12)
	if _gear != Rider.Gear.SKIS:
		_boards[0].transform = Transform3D(roll * b, base + Vector3(0, 0.02, 0))

	if realistic:
		handle = athlete.pose(r, b, base, _lean, _boards, _t)
		return

	var squat := clampf(r.crouch, 0.0, 1.0)
	var hip_h := lerpf(0.78, 0.42, squat) ## hips lower as the rider crouches
	var hips := base + up * hip_h + _lean * 0.42
	if _skis:
		hips += b.z * squat * 0.22 ## skiers shift forward into the squat
	else:
		hips -= b.x * squat * 0.12
	var spine := (up + _lean * 0.6 + to_boat * (0.22 + 0.4 * squat) * (0.0 if fallen else 1.0)).normalized()
	var chest := hips + spine * 0.5

	# Shoulders: skiers square to the boat, boarders stay half side-on
	var across := to_boat.cross(Vector3.UP).normalized()
	if not _skis:
		across = across.lerp(-b.z * signf(-b.z.dot(across) + 0.001), 0.45).normalized()
	if flying or fallen:
		across = across.lerp(b.x if _skis else b.z, 0.6).normalized()
	_chest_dir = up.cross(across)
	if _chest_dir.dot(to_boat) < 0.0 and not flying:
		_chest_dir = -_chest_dir

	# Hands reach toward the tow line, more when the rope is taut.
	var reach := chest + to_boat * lerpf(0.34, 0.56, clampf(r.tension / 900.0, 0.0, 1.0)) - up * 0.12
	if flying:
		reach = chest + to_boat * 0.38 - up * 0.2
	if not fallen:
		handle = reach

	for i in 2:
		var s := "l" if i == 0 else "r"
		var sgn := -1.0 if i == 0 else 1.0
		var hip := hips + (b.x if _skis else b.z) * sgn * 0.1
		var bend := (b.x if not _skis else -b.z) * (1.0 if _skis else -1.0) + up * 0.2
		if not _skis:
			bend = to_boat * 0.4 - b.x + b.z * sgn * 0.5
		var knee := solve_joint(hip, feet[i], 0.42, 0.42, bend)
		Toon.place(_parts["thigh_" + s], hip, knee)
		Toon.place(_parts["shin_" + s], knee, feet[i])
		var boot_angle := -1.2 ## boarders' feet are angled inward
		_parts["foot_" + s].transform = Transform3D(roll * b * (Basis.IDENTITY if _skis else Basis(Vector3.UP, boot_angle)), feet[i])
		var shoulder := chest + across * sgn * 0.21 + up * 0.02
		var hand := handle + across * sgn * 0.12 ## hands straddle the bar
		if fallen:
			# Arms flail out and up while tumbling.
			hand = shoulder + across * sgn * 0.35 + up * (0.25 + 0.2 * sin(_t * 13.0 + sgn))
		elif flying and r.grab_in and i == 1:
			# Grab: the right hand reaches the board.
			hand = base + b * Vector3(0.24 if not _skis else 0.2, 0.08, 0.05)
		elif flying and i == 0 and (absf(r.spin) > 2.0):
			# Trick spin: the left arm flies out for balance.
			hand = shoulder + across * sgn * 0.4 + up * 0.25
		# Two-bone IK: solve the elbow between shoulder and hand.
		var elbow := solve_joint(shoulder, hand, 0.31, 0.31, -up + across * sgn * 0.5)
		Toon.place(_parts["upper_" + s], shoulder, elbow, 0.05)
		Toon.place(_parts["fore_" + s], elbow, hand, 0.04)
		_parts["hand_" + s].position = hand
	Toon.place(_parts["torso"], hips, chest + up * 0.04, 0.16)
	Toon.place(_parts["belt"], hips - spine * 0.04, hips + spine * 0.1, 0.1)
	# Head looks along the chosen direction, orthogonalised to the spine.
	var look := (to_boat if not flying and not fallen else _chest_dir)
	var hz := -(look - spine * look.dot(spine)).normalized()
	var neck := 0.36
	_parts["head"].transform = Transform3D(Basis(spine.cross(hz), spine, hz), chest + spine * neck + to_boat * 0.03)
	Toon.place(_parts["bar"], handle - across * 0.2, handle + across * 0.2, 0.0)


## Both skins use the same deck-space contact points. A kneeboard pivots
## about the strapped knees. On a tube the tow eye replaces the hand bar.
func _pose_low(r: Rider, b: Basis) -> void:
	var tube := _gear == Rider.Gear.TUBE
	var fallen := r.state == Rider.State.FALLEN
	var flying := r.state == Rider.State.FLYING
	var bank := 0.16 if tube else 0.38 ## how much the deck banks into the turn
	# Deck frame: the rider's basis tilted about the back axis by the edge.
	var frame := b * Basis(Vector3.BACK, -r.edge * bank)
	var base := r.pos
	if flying or fallen:
		base += (Vector3.UP - frame.y) * 0.42 ## lift the pivot to the body centre
	var deck := Transform3D(frame, base)
	_boards[0].transform = deck
	var fold := r.crouch
	# Hips sit on the deck, folding forward as the rider crouches.
	var hips := deck * Vector3(0, 0.55 - fold * 0.103, 0.064 + fold * 0.095)
	if tube:
		hips = deck * Vector3(0, 0.35 - fold * 0.042, 0.073)
	var forward := -frame.z
	var up := frame.y
	var reach := 0.27 + 0.35 * fold ## torso lean forward over the deck
	if tube:
		reach = -0.18 + 0.28 * fold + (0.22 if r.grab_in else 0.0)
	var spine := (up + forward * reach + frame.x * r.edge * 0.23).normalized()
	var chest := hips + spine * 0.5
	var across := frame.x.slide(spine).normalized()
	var face := spine.cross(across)
	if realistic:
		athlete.joint("pelvis", hips, frame)
		athlete.joint("torso", hips, Basis(across, spine, -face))
		var gaze := face.lerp(forward, 0.68).normalized()
		athlete.joint("head", chest + spine * 0.23 + gaze * 0.04, Basis(across, across.cross(gaze), -gaze))
	else:
		Toon.place(_parts.torso, hips, chest + spine * 0.04, 0.16)
		Toon.place(_parts.belt, hips - spine * 0.04, hips + spine * 0.1, 0.1)
		_parts.head.transform = Transform3D(frame, chest + spine * 0.32)
	var aim := forward if flying else forward.lerp(base.direction_to(r.anchor), 0.55).normalized()
	var bar := chest + aim * 0.47 - up * 0.16
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var s := "l" if i == 0 else "r"
		var hip := hips + frame.x * side * 0.1
		var knee := deck * Vector3(side * 0.108, 0.22, -0.193)
		var foot := deck * Vector3(side * 0.108, 0.247, 0.225)
		if tube:
			foot = deck * Vector3(side * 0.176, 0.575, -0.646)
			knee = solve_joint(hip, foot, 0.42, 0.42, up + frame.x * side * 0.12)
		var boot := frame * Basis(Vector3.RIGHT, 0.68 if tube else -2.18)
		var shoulder := chest + across * side * 0.211
		var hand := bar + across * side * 0.12
		if tube:
			hand = deck * (TowGear.GRIP * Vector3(side, 1, 1))
		elif fallen:
			hand = shoulder + across * side * 0.42 + up * 0.21
		elif flying and r.grab_in and i == 1:
			hand = shoulder + (deck * Vector3(0.265, 0.09, -0.15) - shoulder).limit_length(0.61)
		var bend := across * side + (frame.z if tube else -up)
		var elbow := solve_joint(shoulder, hand, 0.31, 0.31, bend)
		if realistic:
			athlete.limb("thigh_" + s, hip, knee, frame.x)
			athlete.limb("shin_" + s, knee, foot, frame.x)
			athlete.joint("foot_" + s, foot, boot)
			athlete.limb("upper_" + s, shoulder, elbow, across)
			var fore := athlete.limb("fore_" + s, elbow, hand, across)
			athlete.joint("hand_" + s, hand, fore)
		else:
			Toon.place(_parts["thigh_" + s], hip, knee)
			Toon.place(_parts["shin_" + s], knee, foot)
			_parts["foot_" + s].transform = Transform3D(boot, foot)
			Toon.place(_parts["upper_" + s], shoulder, elbow, 0.05)
			Toon.place(_parts["fore_" + s], elbow, hand, 0.04)
			_parts["hand_" + s].position = hand
	if realistic:
		athlete.apply_pose()
	if tube:
		# The tow eye is where the rope attaches to the inflatable.
		handle = deck * TowGear.HITCH
	else:
		if fallen:
			bar = r.loose_handle()
			across = Vector3.RIGHT
		# The handle the rope is drawn to; the athlete rig builds the bar itself.
		handle = athlete.grip(bar, across, r.anchor) if realistic else bar
		if not realistic:
			Toon.place(_parts.bar, bar - across * 0.2, bar + across * 0.2, 0.0)


## Two-bone inverse kinematics: given a start point `a`, end point `c`, bone
## lengths `l1`/`l2`, and a preferred `bend` direction, return the joint (knee
## or elbow) position. Clamps the distance so the bones can't invert.
static func solve_joint(a: Vector3, c: Vector3, l1: float, l2: float, bend: Vector3) -> Vector3:
	var d := c - a
	var l := clampf(d.length(), 0.05, l1 + l2 - 0.005)
	var n := d.normalized()
	var x := (l1 * l1 - l2 * l2 + l * l) / (2.0 * l)
	var side := (bend - n * bend.dot(n)).normalized()
	return a + n * x + side * sqrt(maxf(l1 * l1 - x * x, 0.0))
