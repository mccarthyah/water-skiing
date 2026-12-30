class_name Rider
extends Node3D
## Rider dynamics in the boat's frame (inertial while the boat holds speed).
## Water streams past at +z, so every board force is relative to that flow.
## The rider is a point mass with a hull below and a rope that can only pull.

signal launched
signal landed(info: Dictionary)
signal wiped_out(reason: String)

enum State { RIDING, FLYING, FALLEN }

const MASS := 75.0
const GRAVITY := 9.81
const FLOAT_GRAVITY := 7.6 ## cartoon hang time
const HULL_SPRING := 7600.0
const HULL_DAMP := 850.0
const ROPE_SPRING := 5200.0
const ROPE_DAMP := 700.0
const SPIN_RATE := 7.4
const FLIP_RATE := 7.8
const LAND_TOLERANCE := deg_to_rad(58.0)

var game: Node ## provides surface(x, z), ramp_at(x, z), water_speed
var model: RiderModel
var skis := false

var state := State.RIDING
var pos := Vector3(0, 0, 18)
var vel := Vector3.ZERO
var rope_length := 18.0
var anchor := Vector3(0, 2.2, 0)
var tension := 0.0

var steer := 0.0 ## -1..1, set by input or bot
var pitch_in := 0.0
var crouch_in := false
var grab_in := false

var heading := 0.0 ## board yaw relative to straight ahead, + is right
var edge := 0.0
var spin := 0.0 ## yaw gathered in this jump
var flip := 0.0
var crouch := 0.0
var spray := 0.0
var air_time := 0.0
var peak := 0.0
var grab_time := 0.0
var stance := 0.0 ## 0 or PI: which tip leads
var on_ramp := false
var fallen_for := 0.0
var get_up := 1.0

var _takeoff_x := 0.0
var tricking := false ## popped or left a kicker, so the stick spins and flips
var _from_ramp := false
var _since_ramp := 9.0
var _last_surface := 0.0
var _spin_vel := 0.0
var _flip_vel := 0.0
var _was_crouching := false
var _tumble := Vector3.ZERO
var _tumble_basis := Basis.IDENTITY
var _normal := Vector3.UP


func _ready() -> void:
	model = RiderModel.new()
	add_child(model)


func setup(use_skis: bool, rope: float) -> void:
	skis = use_skis
	rope_length = rope
	anchor = Vector3(0, 1.25, 0.1) if skis else Vector3(0, 2.35, 0.1)
	model.build(skis)
	respawn()


func respawn() -> void:
	state = State.RIDING
	pos = Vector3(0, 0, sqrt(rope_length * rope_length - 1.0))
	vel = Vector3.ZERO
	heading = 0.0
	edge = 0.0
	spin = 0.0
	flip = 0.0
	stance = 0.0
	crouch = 1.0
	get_up = 0.0
	_was_crouching = false
	_last_surface = game.surface(pos.x, pos.z)
	pos.y = _last_surface


func step(dt: float) -> void:
	get_up = minf(get_up + dt / 0.9, 1.0)
	for s in 2:
		_substep(dt * 0.5)


func _substep(dt: float) -> void:
	var ground: float = game.surface(pos.x, pos.z)
	var ramp: float = game.ramp_at(pos.x, pos.z)
	if state != State.FALLEN and ramp > pos.y + 0.55:
		wipe_out("RAMP EDGE!")
	if ramp > ground:
		ground = ramp
		on_ramp = true
		_since_ramp = 0.0
	else:
		on_ramp = false
		_since_ramp += dt
	var climb := clampf((ground - _last_surface) / dt, -9.0, 9.0)
	_last_surface = ground
	var depth := ground - pos.y
	var force := Vector3.ZERO
	var flow := Vector3(vel.x, 0.0, vel.z - game.water_speed)

	if state == State.FALLEN:
		_fallen(dt, depth, flow)
		return

	# --- Rope: a stiff spring that goes slack rather than push
	var arm := anchor - (pos + Vector3(0, 1.0, 0))
	var dist := arm.length()
	var dir := arm / dist
	tension = 0.0
	if dist > rope_length:
		tension = maxf(ROPE_SPRING * (dist - rope_length) - ROPE_DAMP * vel.dot(dir), 0.0)
		tension = minf(tension, 4200.0)
		force += dir * tension

	if state == State.RIDING:
		_ride(dt, ground, climb, depth, flow, force)
	else:
		_fly(dt, ground, climb, force)


func _ride(dt: float, ground: float, climb: float, depth: float, flow: Vector3, force: Vector3) -> void:
	var g := 0.35
	var hx: float = (game.surface(pos.x + g, pos.z) - game.surface(pos.x - g, pos.z)) / (2.0 * g)
	var hz: float = (game.surface(pos.x, pos.z + g) - game.surface(pos.x, pos.z - g)) / (2.0 * g)
	_normal = Vector3(-hx, 1.0, -hz).normalized() if not on_ramp else Vector3(0, 0.95, 0.3)

	# --- Steering sets where the board points; the fins do the rest
	var control := get_up if skis else get_up * 0.95
	var max_yaw := 1.12 if skis else 0.98
	heading = lerp_angle(heading, steer * max_yaw * control, 1.0 - exp(-(4.6 if skis else 3.8) * dt))
	edge = lerpf(edge, clampf(heading / max_yaw, -1.0, 1.0), 1.0 - exp(-8.0 * dt))

	# --- Planing lift along the local surface normal, so wake faces kick
	var lift := 0.0
	if depth > 0.0:
		lift = clampf(HULL_SPRING * depth + HULL_DAMP * (climb - vel.y), 0.0, MASS * 75.0)
		force += _normal * lift
		if not on_ramp:
			var wet := clampf(lift / (MASS * GRAVITY), 0.0, 1.6)
			var fwd := Vector3(sin(heading), 0, -cos(heading))
			var side := Vector3(cos(heading), 0, sin(heading))
			var slip := flow.dot(side)
			var grip := (2.6 + 3.2 * absf(edge)) * (1.25 if skis else 1.0)
			var fin := clampf(-slip * grip, -30.0, 30.0) * MASS * wet
			force += side * fin
			force -= fwd * flow.dot(fwd) * 0.16 * MASS * wet
			spray = clampf(absf(fin) / (MASS * 16.0), 0.0, 1.0)
	force.y -= MASS * GRAVITY

	# --- Load the legs while holding jump, pop on release
	crouch = move_toward(crouch, 1.0 if crouch_in else 1.0 - get_up, dt * (3.2 if crouch_in else 5.0))
	if _was_crouching and not crouch_in and get_up >= 1.0 and depth > -0.12:
		vel.y = maxf(vel.y, climb * 0.85) + lerpf(1.3, 2.5, crouch) * (0.75 if skis else 1.0)
		pos.y = maxf(pos.y, ground + 0.02)
		_was_crouching = false
		_take_off(true)
		return
	_was_crouching = crouch_in

	vel += force / MASS * dt
	pos += vel * dt
	if pos.y - ground < -0.45:
		pos.y = ground - 0.45
	# Clear of the surface and still rising relative to it: airborne
	if pos.y > ground + 0.16 and vel.y > 0.3:
		_take_off(_since_ramp < 0.15)


func _take_off(can_trick: bool) -> void:
	tricking = can_trick
	state = State.FLYING
	air_time = 0.0
	peak = 0.0
	spin = 0.0
	flip = 0.0
	grab_time = 0.0
	spray = 0.0
	_spin_vel = 0.0
	_flip_vel = 0.0
	_takeoff_x = pos.x
	_from_ramp = _since_ramp < 0.15
	launched.emit()


func _fly(dt: float, ground: float, climb: float, force: Vector3) -> void:
	force.y -= MASS * FLOAT_GRAVITY
	force -= vel * Vector3(1, 0, 1) * 6.0
	vel += force / MASS * dt
	pos += vel * dt
	air_time += dt
	peak = maxf(peak, pos.y - ground)
	edge = lerpf(edge, 0.0, 1.0 - exp(-4.0 * dt))
	crouch = move_toward(crouch, 0.85 if grab_in or absf(_flip_vel) > 2.0 else 0.25, dt * 5.0)

	if not tricking:
		# A plain hop over the wake: keep carving, land wherever you point
		var max_yaw := 1.12 if skis else 0.98
		heading = lerp_angle(heading, steer * max_yaw, 1.0 - exp(-2.5 * dt))
		if pos.y <= ground and vel.y <= climb + 0.5:
			_touch_down(climb)
		return
	_spin_vel = lerpf(_spin_vel, steer * SPIN_RATE, 1.0 - exp(-9.0 * dt))
	_flip_vel = lerpf(_flip_vel, pitch_in * FLIP_RATE, 1.0 - exp(-9.0 * dt))
	var total := heading + spin
	# Let go and the rider spots the landing: ease to the nearest clean angle
	var snap := TAU if skis else PI
	if absf(steer) < 0.25:
		var target: float = round(total / snap) * snap
		if absf(target - total) < deg_to_rad(75.0):
			_spin_vel += (target - total) * 9.0 * minf(dt * 12.0, 1.0)
	if absf(pitch_in) < 0.25:
		var level: float = round(flip / TAU) * TAU
		if absf(level - flip) < deg_to_rad(110.0):
			_flip_vel += (level - flip) * 9.0 * minf(dt * 12.0, 1.0)
	spin += _spin_vel * dt
	flip += _flip_vel * dt
	if grab_in and air_time > 0.1:
		grab_time += dt

	if pos.y <= ground and vel.y <= climb + 0.5:
		_touch_down(climb)


func _touch_down(climb: float) -> void:
	var snap := TAU if skis else PI
	var total := heading + spin
	var target: float = round(total / snap) * snap if tricking else 0.0
	var yaw_err := total - target
	var level: float = round(flip / TAU) * TAU
	var impact := climb - vel.y
	if absf(flip - level) > LAND_TOLERANCE:
		wipe_out("NOT ENOUGH ROTATION!")
		return
	# Small hops always land; big ones need the board pointing along the flow
	if tricking and absf(yaw_err) > LAND_TOLERANCE + (0.0 if air_time > 0.35 else 0.6):
		wipe_out("CAUGHT AN EDGE!")
		return
	var info := {
		"air": air_time, "peak": peak, "impact": impact,
		"spin": roundi(target / PI) * 180, "flips": roundi(flip / TAU),
		"grab": grab_time, "crossed": signf(_takeoff_x) != signf(pos.x) and absf(_takeoff_x) > 1.5 and absf(pos.x) > 1.5,
		"ramp": _from_ramp, "clean": absf(yaw_err) < 0.25 and absf(flip - level) < 0.3,
		"switch": false,
	}
	stance = fposmod(stance + (target if not skis else 0.0), TAU)
	info["switch"] = absf(stance - PI) < 0.1
	heading = clampf(yaw_err, -1.12, 1.12)
	spin = 0.0
	flip = 0.0
	state = State.RIDING
	crouch = 0.7
	_was_crouching = false
	game.splash(pos, clampf(impact / 7.0, 0.15, 1.0))
	landed.emit(info)


func wipe_out(reason: String) -> void:
	if state == State.FALLEN:
		return
	state = State.FALLEN
	fallen_for = 0.0
	tension = 0.0
	spray = 0.0
	_tumble_basis = body_basis()
	_tumble = Vector3(randf_range(-9, -5), randf_range(-4, 4), randf_range(-6, 6))
	vel.y = maxf(vel.y * -0.3, 2.2)
	game.splash(pos, 1.0)
	wiped_out.emit(reason)


## Let go of the rope: skip once or twice, then float while the boat leaves.
func _fallen(dt: float, depth: float, flow: Vector3) -> void:
	fallen_for += dt
	var force := Vector3(0, -GRAVITY, 0)
	if depth > 0.0:
		force.y += clampf(depth * 38.0, 0.0, 30.0) - vel.y * 3.0
		force -= flow * 1.5
		_tumble *= exp(-3.0 * dt)
	vel += force * dt
	pos += vel * dt
	if _tumble.length() > 0.1:
		_tumble_basis = Basis(_tumble.normalized(), _tumble.length() * dt) * _tumble_basis


func body_basis() -> Basis:
	if state == State.FALLEN and fallen_for > 0.0:
		return _tumble_basis.orthonormalized()
	var b := Basis(Vector3.UP, -(heading + spin + stance))
	if state == State.RIDING:
		var tilt := Quaternion(Vector3.UP, Vector3.UP.lerp(_normal, 0.8).normalized())
		var nose_up := Basis(Vector3.RIGHT, 0.12 + 0.25 * (1.0 - get_up))
		return Basis(tilt) * nose_up * b
	return Basis(Vector3.RIGHT, flip) * b


func handle_point() -> Vector3:
	return model.handle


func loose_handle() -> Vector3:
	var z := minf(rope_length, 14.0 + fallen_for * 4.0)
	return Vector3(sin(game.clock * 3.0) * 0.5, game.surface(0, z) + 0.12, z)
