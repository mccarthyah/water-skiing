class_name RiderModel
extends Node3D
## Both rider models share the same joints, solved from the physics state.

const SKIN := Color("f2b48c")
const SUIT := Color("23344d")
const VEST := Color("ff5a5f")
const TRIM := Color("ffd84a")

var handle := Vector3(0, 1, 17)
var realistic := false

var _parts := {}
var _boards: Array[Node3D] = []
var _skis := false
var _lean := Vector3.ZERO
var _chest_dir := Vector3.FORWARD
var _t := 0.0


func set_realistic(active: bool, rider: Rider) -> void:
	if realistic == active:
		return
	realistic = active
	if not _parts.is_empty():
		build(_skis)
		pose(rider, 0.0) # The regular pose update may be paused.


func build(skis: bool) -> void:
	for c in get_children():
		c.hide()
		c.queue_free()
	_parts.clear()
	_boards.clear()
	_skis = skis
	var count := 2 if skis else 1
	for i in count:
		var holder := Node3D.new()
		add_child(holder)
		_boards.append(holder)
		if realistic:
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
		Athlete.build(self, _parts)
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
	_parts["bar"] = Toon.add(self, Toon.tube(0.022, 0.022, 0.42, 6), Color("23344d"))


func pose(r: Rider, dt: float) -> void:
	if _parts.is_empty():
		return
	_t += dt
	var b := r.body_basis()
	var up := b.y
	var flying := r.state == Rider.State.FLYING
	var fallen := r.state == Rider.State.FALLEN
	# Rotate about the middle of the body, not the board
	var base := r.pos
	if flying or fallen:
		base += (Vector3.UP - up) * 0.75
	var to_boat := (r.anchor - r.pos) * Vector3(1, 0, 1)
	to_boat = to_boat.normalized()

	# Lean away from the pull, and into the turn
	var want := Vector3.ZERO
	if r.state == Rider.State.RIDING:
		want = -to_boat * (0.22 + 0.25 * absf(r.edge)) + Vector3(r.edge * 0.75, 0, 0)
		want *= 0.35 + 0.65 * r.get_up
	_lean = _lean.lerp(want, 1.0 - exp(-10.0 * dt))

	var squat := clampf(r.crouch, 0.0, 1.0)
	var hip_h := lerpf(0.78, 0.42, squat)
	var hips := base + up * hip_h + _lean * 0.42
	if _skis:
		hips += b.z * squat * 0.22
	else:
		hips -= b.x * squat * 0.12
	var spine := (up + _lean * 0.6 + to_boat * (0.22 + 0.4 * squat) * (0.0 if fallen else 1.0)).normalized()
	var chest := hips + spine * 0.5

	# Boards and feet
	var roll := Basis(b.z, -r.edge * 0.62)
	var feet: Array[Vector3] = []
	for i in 2:
		var sgn := -1.0 if i == 0 else 1.0
		var at := base + b * (Vector3(sgn * 0.17, 0, 0.08 - sgn * 0.12) if _skis else Vector3(0, 0, sgn * 0.27))
		if _skis:
			_boards[i].transform = Transform3D(roll * b, at + Vector3(0, 0.02 + sgn * r.edge * 0.05, 0))
		if realistic:
			# Keep the boot soles on the bindings as each ski banks separately.
			var mount := _boards[i].position if _skis else at + Vector3.UP * 0.02
			feet.append(mount + (roll * b).y * (0.103 if _skis else 0.111))
		else:
			feet.append(at + (roll * b).y * 0.12)
	if not _skis:
		_boards[0].transform = Transform3D(roll * b, base + Vector3(0, 0.02, 0))

	# Shoulders: skiers square to the boat, boarders stay half side-on
	var across := to_boat.cross(Vector3.UP).normalized()
	if not _skis:
		across = across.lerp(-b.z * signf(-b.z.dot(across) + 0.001), 0.45).normalized()
	if flying or fallen:
		across = across.lerp(b.x if _skis else b.z, 0.6).normalized()
	_chest_dir = up.cross(across)
	if _chest_dir.dot(to_boat) < 0.0 and not flying:
		_chest_dir = -_chest_dir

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
		var knee := _joint(hip, feet[i], 0.42, 0.42, bend)
		Toon.place(_parts["thigh_" + s], hip, knee)
		Toon.place(_parts["shin_" + s], knee, feet[i])
		var boot_angle := PI * 0.5 + sgn * 0.21 if realistic else -1.2
		_parts["foot_" + s].transform = Transform3D(roll * b * (Basis.IDENTITY if _skis else Basis(Vector3.UP, boot_angle)), feet[i])
		var shoulder := chest + across * sgn * 0.21 + up * 0.02
		var hand := handle + across * sgn * 0.12
		if fallen:
			hand = shoulder + across * sgn * 0.35 + up * (0.25 + 0.2 * sin(_t * 13.0 + sgn))
		elif flying and r.grab_in and i == 1:
			hand = base + b * Vector3(0.24 if not _skis else 0.2, 0.08, 0.05)
		elif flying and i == 0 and (absf(r.spin) > 2.0):
			hand = shoulder + across * sgn * 0.4 + up * 0.25
		var elbow := _joint(shoulder, hand, 0.31, 0.31, -up + across * sgn * 0.5)
		Toon.place(_parts["upper_" + s], shoulder, elbow, 0.05)
		Toon.place(_parts["fore_" + s], elbow, hand, 0.04)
		_parts["hand_" + s].position = hand
	if realistic:
		var back := across.cross(spine).normalized()
		_parts.torso.transform = Transform3D(Basis(spine.cross(back), spine, back), hips)
	else:
		Toon.place(_parts["torso"], hips, chest + up * 0.04, 0.16)
		Toon.place(_parts["belt"], hips - spine * 0.04, hips + spine * 0.1, 0.1)
	var look := (to_boat if not flying and not fallen else _chest_dir)
	var hz := -(look - spine * look.dot(spine)).normalized()
	var neck := 0.247 if realistic else 0.36
	_parts["head"].transform = Transform3D(Basis(spine.cross(hz), spine, hz), chest + spine * neck + to_boat * 0.03)
	Toon.place(_parts["bar"], handle - across * 0.2, handle + across * 0.2, 0.0)


func _joint(a: Vector3, c: Vector3, l1: float, l2: float, bend: Vector3) -> Vector3:
	var d := c - a
	var l := clampf(d.length(), 0.05, l1 + l2 - 0.005)
	var n := d.normalized()
	var x := (l1 * l1 - l2 * l2 + l * l) / (2.0 * l)
	var side := (bend - n * bend.dot(n)).normalized()
	return a + n * x + side * sqrt(maxf(l1 * l1 - x * x, 0.0))
