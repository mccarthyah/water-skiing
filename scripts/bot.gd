class_name Bot
extends RefCounted
## Simple autopilot: rides the title screen and drives the physics tests.

var side := 1.0
var trick := 0
var _hold := 0.0
var _wait := 0.0


func drive(r: Rider, course: Course, slalom: bool, dt: float) -> void:
	r.pitch_in = 0.0
	r.crouch_in = false
	r.grab_in = false
	if r.state == Rider.State.FALLEN:
		r.steer = 0.0
		return
	if slalom:
		var b := course.next_buoy()
		var goal := 0.0
		if not b.is_empty() and b.z > -120.0:
			goal = signf(b.x) * (absf(b.x) + 1.3)
		r.steer = clampf((goal - r.pos.x - r.vel.x * 0.28) * 0.55, -1.0, 1.0)
		return
	if r.state == Rider.State.FLYING:
		_hold += dt
		var rising := _hold < 0.5
		r.steer = side * 1.0 if trick % 3 == 1 and _hold < 0.36 else 0.0
		r.pitch_in = 1.0 if trick % 3 == 2 and _hold < 0.72 and r.vel.y > -3.0 else 0.0
		r.grab_in = trick % 3 == 0 and rising
		return
	if _hold > 0.0:
		_hold = 0.0
		trick += 1
	_wait -= dt
	if _wait > 0.0:
		r.steer = clampf(-r.vel.x * 0.2, -1.0, 1.0)
		return
	if r.pos.x * side > 8.0:
		side = -side
		_wait = 0.5
	r.steer = side * 0.95
	# Load on the way up the wake face, release at the lip
	var approach := -r.pos.x * side
	r.crouch_in = approach > 4.3 and approach < 7.5
