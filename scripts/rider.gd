class_name Rider
extends Node3D
## Rider dynamics in the boat's frame (inertial while the boat holds speed).
## Water streams past at +z, so every board force is relative to that flow.
## The rider is a point mass with a hull below and a rope that can only pull.

signal launched
signal landed(info: Dictionary)
signal wiped_out(reason: String)

enum State { RIDING, FLYING, FALLEN }
enum Gear { BOARD, SKIS, SLALOM, KNEE, TUBE }
const LABELS := ["WAKEBOARD", "WATER SKIS", "SLALOM SKI", "KNEEBOARD", "TUBING"]
# Preserve the original board and paired-ski save keys.
const RECORD_KEYS := ["wake", "slalom", "single", "knee", "tube"]

## Per-gear tuning tables, indexed by Gear. SPEED/ROPE set the tow setup;
## MAX_YAW is how far the board can edge before it loses grip; RESPONSE is
## how quickly steering is reached; GRIP scales fin force; POP scales jump
## height; SPRAY_RADIUS is where the spray sheet leaves the rail.
const SPEED := [10.0, 13.0, 13.0, 9.5, 9.0]
const ROPE := [18.5, 17.0, 17.0, 17.5, 16.5]
const MAX_YAW := [0.98, 1.12, 1.06, 0.94, 0.84]
const RESPONSE := [3.8, 4.6, 5.2, 3.55, 2.4]
const GRIP := [1.0, 1.25, 1.38, 0.9, 0.58]
const POP := [1.0, 0.75, 0.72, 0.87, 0.68]
const SPRAY_RADIUS := [0.14, 0.22, 0.1, 0.24, 0.67]

const MASS := 75.0
const GRAVITY := 9.81
const FLOAT_GRAVITY := 7.6 ## cartoon hang time
const HULL_SPRING := 7600.0 ## planing lift stiffness (depth -> upward force)
const HULL_DAMP := 850.0 ## damps vertical velocity relative to surface climb
const ROPE_SPRING := 5200.0 ## rope stiffness; goes slack rather than push
const ROPE_DAMP := 700.0
const SPIN_RATE := 7.4 ## yaw radians per second while tricking
const FLIP_RATE := 7.8 ## pitch radians per second while tricking
const LAND_TOLERANCE := deg_to_rad(58.0) ## max rotation error still a clean landing

var game: Node ## provides surface(x, z), ramp_at(x, z), water_speed
var model: RiderModel
var gear := Gear.BOARD
var slalom := false
var skis: bool:
	get: return gear == Gear.SKIS or gear == Gear.SLALOM

var state := State.RIDING
var pos := Vector3(0, 0, 18)
var vel := Vector3.ZERO
var rope_length := 18.0
var anchor := Vector3(0, 2.2, 0)
var tension := 0.0 ## rope force magnitude; zero when the rope is slack

var steer := 0.0 ## -1..1, set by input or bot
var pitch_in := 0.0 ## -1..1 flip input (stick down leans back)
var crouch_in := false ## hold-jump input; released to pop
var grab_in := false ## hold-grab input in the air

var heading := 0.0 ## board yaw relative to straight ahead, + is right
var edge := 0.0 ## normalised heading, drives fin grip
var spin := 0.0 ## yaw gathered in this jump
var flip := 0.0 ## pitch (rotations) gathered in this jump
var crouch := 0.0 ## 1 fully loaded, eased down when not holding
var spray := 0.0 ## 0..1 rail load, drives the spray sheet and wash
var air_time := 0.0
var peak := 0.0
var grab_time := 0.0
var stance := 0.0 ## 0 or PI: which tip leads
var on_ramp := false
var fallen_for := 0.0 ## how long the rider has been in the water
var get_up := 1.0 ## 0..1 respawn recovery; 1 = fully ready

var _takeoff_x := 0.0 ## rider x at launch, for wake-to-wake detection
var tricking := false ## popped or left a kicker, so the stick spins and flips
var _from_ramp := false
var _since_ramp := 9.0 ## seconds since leaving a ramp; reset on ramp contact
var _last_surface := 0.0 ## surface height last step, for climb estimate
var _spin_vel := 0.0
var _flip_vel := 0.0
var _was_crouching := false
var _tumble := Vector3.ZERO
var _tumble_basis := Basis.IDENTITY
var _normal := Vector3.UP


func _ready() -> void:
	model = RiderModel.new()
	add_child(model)


func setup(equipment: Gear, buoy_course := false) -> void:
	gear = equipment
	slalom = buoy_course or gear == Gear.SLALOM
	rope_length = ROPE[gear]
	anchor = Vector3(0, 2.35 if gear == Gear.BOARD else 1.25, 0.1)
	model.build(gear)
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
	_since_ramp = 9.0
	_normal = Vector3.UP
	spray = 0.0
	tension = 0.0
	tricking = false
	_last_surface = game.surface(pos.x, pos.z)
	pos.y = _last_surface


func step(dt: float) -> void:
	# Applies to game input and the autopilot. Natural wake hops still steer.
	if slalom:
		pitch_in = 0.0
		crouch_in = false
		grab_in = false
	# Two half-steps keep the spring-damper integration stable at 60 Hz.
	get_up = minf(get_up + dt / 0.9, 1.0)
	for s in 2:
		_substep(dt * 0.5)


func _substep(dt: float) -> void:
	# Ground height is the water field plus any ramp deck under the rider.
	var ground: float = game.surface(pos.x, pos.z)
	var ramp: float = game.ramp_at(pos.x, pos.z)
	# Hitting a ramp edge while riding means the rider has overshot sideways.
	if state != State.FALLEN and ramp > pos.y + 0.55:
		wipe_out("RAMP EDGE!")
	if ramp > ground:
		ground = ramp
		on_ramp = true
		_since_ramp = 0.0
	else:
		on_ramp = false
		_since_ramp += dt
	# Climb rate is the surface's rate of change, clamped to avoid spikes.
	var climb := clampf((ground - _last_surface) / dt, -9.0, 9.0)
	_last_surface = ground
	var depth := ground - pos.y ## how far below the surface the hull sits
	var force := Vector3.ZERO
	# Flow is the water moving past the rider in the boat's frame.
	var flow := Vector3(vel.x, 0.0, vel.z - game.water_speed)

	if state == State.FALLEN:
		_fallen(dt, depth, flow)
		return

	# --- Rope: a stiff spring that goes slack rather than push
	# The hitch is where the rope attaches to the rider; tube and kneeboard
	# attach at a different point on the body, so the anchor offset differs.
	var hitch := Vector3(0, 1.0, 0)
	if gear == Gear.TUBE:
		hitch = body_basis() * TowGear.HITCH
	elif gear == Gear.KNEE:
		hitch.y = 0.72
	var arm := anchor - (pos + hitch)
	var dist := arm.length()
	var dir := arm / dist
	tension = 0.0
	# Only pull when the rope is stretched; never push.
	if dist > rope_length:
		tension = maxf(ROPE_SPRING * (dist - rope_length) - ROPE_DAMP * vel.dot(dir), 0.0)
		tension = minf(tension, 4200.0)
		force += dir * tension

	if state == State.RIDING:
		_ride(dt, ground, climb, depth, flow, force)
	else:
		_fly(dt, ground, climb, force)


func _ride(dt: float, ground: float, climb: float, depth: float, flow: Vector3, force: Vector3) -> void:
	# Surface normal from a finite-difference gradient of the height field.
	# On a ramp the deck is a known slope, so use its fixed normal instead.
	var g := 0.35
	var hx: float = (game.surface(pos.x + g, pos.z) - game.surface(pos.x - g, pos.z)) / (2.0 * g)
	var hz: float = (game.surface(pos.x, pos.z + g) - game.surface(pos.x, pos.z - g)) / (2.0 * g)
	_normal = Vector3(-hx, 1.0, -hz).normalized() if not on_ramp else Vector3(0, 0.95, 0.3)

	# --- Steering sets where the board points; the fins do the rest
	# Skiers recover slightly slower from a respawn than boarders.
	var control := get_up if skis else get_up * 0.95
	var max_yaw: float = MAX_YAW[gear]
	# Exponential approach to the steered heading at the gear's response rate.
	heading = lerp_angle(heading, steer * max_yaw * control, 1.0 - exp(-RESPONSE[gear] * dt))
	# Edge is the normalised heading; it drives fin grip and visual tilt.
	edge = lerpf(edge, clampf(heading / max_yaw, -1.0, 1.0), 1.0 - exp(-8.0 * dt))

	# --- Planing lift along the local surface normal, so wake faces kick
	var lift := 0.0
	# An unloaded ski skimming over a trough should stop throwing water.
	if slalom:
		spray = 0.0
	if depth > 0.0:
		# Hull spring pushes up with how far the rider is sunk; the damper
		# opposes vertical velocity relative to the surface climb.
		lift = clampf(HULL_SPRING * depth + HULL_DAMP * (climb - vel.y), 0.0, MASS * 75.0)
		force += _normal * lift
		if not on_ramp:
			# Only apply fin and drag forces while the hull is wet.
			var wet := clampf(lift / (MASS * GRAVITY), 0.0, 1.6)
			var fwd := Vector3(sin(heading), 0, -cos(heading))
			var side := Vector3(cos(heading), 0, sin(heading))
			# Slip is how much water flows across the board's edge.
			var slip := flow.dot(side)
			var grip: float = (2.6 + 3.2 * absf(edge)) * GRIP[gear]
			if gear == Gear.TUBE and grab_in:
				grip *= 1.55 # Brace against the outside grip to tighten the turn.
			# Fin force opposes slip and is clamped to a sane range.
			var fin := clampf(-slip * grip, -30.0, 30.0) * MASS * wet
			force += side * fin
			# Drag along the flow; tubes drag more because they are broad.
			force -= fwd * flow.dot(fwd) * (0.29 if gear == Gear.TUBE else 0.16) * MASS * wet
			spray = clampf(absf(fin) / (MASS * 16.0), 0.0, 1.0)
	force.y -= MASS * GRAVITY

	# --- Load the legs while holding jump, pop on release
	# crouch eases toward 1 while holding, toward 0 (minus recovery) on release.
	crouch = move_toward(crouch, 1.0 if crouch_in else 1.0 - get_up, dt * (3.2 if crouch_in else 5.0))
	# Pop: released after loading, rider is on the water, so launch upward.
	if _was_crouching and not crouch_in and get_up >= 1.0 and depth > -0.12:
		vel.y = maxf(vel.y, climb * 0.85) + lerpf(1.3, 2.5, crouch) * POP[gear]
		pos.y = maxf(pos.y, ground + 0.02)
		_was_crouching = false
		_take_off(true)
		return
	_was_crouching = crouch_in

	vel += force / MASS * dt
	pos += vel * dt
	# Don't sink more than 0.45 m below the surface (planing hull).
	if pos.y - ground < -0.45:
		pos.y = ground - 0.45
	# Clear of the surface and still rising relative to it: airborne
	if pos.y > ground + 0.16 and vel.y > 0.3:
		_take_off(_since_ramp < 0.15)


func _take_off(can_trick: bool) -> void:
	tricking = can_trick and not slalom and gear != Gear.TUBE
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
	# Cartoon hang time: lighter gravity in the air, plus drag so jumps settle.
	force.y -= MASS * FLOAT_GRAVITY
	force -= vel * Vector3(1, 0, 1) * 6.0
	vel += force / MASS * dt
	pos += vel * dt
	air_time += dt
	peak = maxf(peak, pos.y - ground)
	edge = lerpf(edge, 0.0, 1.0 - exp(-4.0 * dt))
	crouch = move_toward(crouch, 0.85 if grab_in or absf(_flip_vel) > 2.0 else 0.25, dt * 5.0)

	if not tricking:
		# A plain hop over the wake: keep carving, land wherever you point.
		var max_yaw: float = MAX_YAW[gear]
		heading = lerp_angle(heading, steer * max_yaw, 1.0 - exp(-2.5 * dt))
		if pos.y <= ground and vel.y <= climb + 0.5:
			_touch_down(climb)
		return
	# Tricking: stick input spins (yaw) and flips (pitch), smoothed in rate.
	_spin_vel = lerpf(_spin_vel, steer * SPIN_RATE, 1.0 - exp(-9.0 * dt))
	_flip_vel = lerpf(_flip_vel, pitch_in * FLIP_RATE, 1.0 - exp(-9.0 * dt))
	var total := heading + spin
	# Let go and the rider spots the landing: ease to the nearest clean angle.
	# A wakeboard snaps to 180 degrees, skis to a full 360.
	var snap := PI if gear == Gear.BOARD else TAU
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
	# Where the board should point to land cleanly: 180 for a board, 360 for skis.
	var snap := PI if gear == Gear.BOARD else TAU
	var total := heading + spin
	var target: float = round(total / snap) * snap if tricking else 0.0
	var yaw_err := total - target
	var level: float = round(flip / TAU) * TAU
	var impact := climb - vel.y ## how hard the rider lands (negative = soft)
	# A flip that didn't complete a rotation is a wipeout.
	if absf(flip - level) > LAND_TOLERANCE:
		wipe_out("NOT ENOUGH ROTATION!")
		return
	# Small hops always land; big ones need the board pointing along the flow.
	if tricking and absf(yaw_err) > LAND_TOLERANCE + (0.0 if air_time > 0.35 else 0.6):
		wipe_out("CAUGHT AN EDGE!")
		return
	# Build the scoring dictionary emitted to the game.
	var info := {
		"air": air_time, "peak": peak, "impact": impact,
		"spin": roundi(target / PI) * 180, "flips": roundi(flip / TAU),
		"grab": grab_time, "crossed": signf(_takeoff_x) != signf(pos.x) and absf(_takeoff_x) > 1.5 and absf(pos.x) > 1.5,
		"ramp": _from_ramp, "clean": absf(yaw_err) < 0.25 and absf(flip - level) < 0.3,
		"switch": false,
	}
	# Boarders swap tip lead on a 180; skis keep their stance.
	stance = fposmod(stance + (target if gear == Gear.BOARD else 0.0), TAU)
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
	# A random tumbling axis and upward kick give a lively fall.
	_tumble = Vector3(randf_range(-9, -5), randf_range(-4, 4), randf_range(-6, 6))
	vel.y = maxf(vel.y * -0.3, 2.2)
	game.splash(pos, 1.0)
	wiped_out.emit(reason)


## Let go of the rope: skip once or twice, then float while the boat leaves.
func _fallen(dt: float, depth: float, flow: Vector3) -> void:
	fallen_for += dt
	var force := Vector3(0, -GRAVITY, 0)
	if depth > 0.0:
		# Float up toward the surface and drift with the flow while tumbling.
		force.y += clampf(depth * 38.0, 0.0, 30.0) - vel.y * 3.0
		force -= flow * 1.5
		_tumble *= exp(-3.0 * dt)
	vel += force * dt
	pos += vel * dt
	# Spin the tumble basis each step for a rolling fall.
	if _tumble.length() > 0.1:
		_tumble_basis = Basis(_tumble.normalized(), _tumble.length() * dt) * _tumble_basis


## The body's orientation in world space, used to place the model and hitch.
func body_basis() -> Basis:
	if state == State.FALLEN and fallen_for > 0.0:
		return _tumble_basis.orthonormalized()
	# Base yaw from heading plus accumulated spin and stance.
	var b := Basis(Vector3.UP, -(heading + spin + stance))
	if state == State.RIDING:
		var tilt := Quaternion(Vector3.UP, Vector3.UP.lerp(_normal, 0.8).normalized())
		var nose_up := Basis(Vector3.RIGHT, 0.12 + 0.25 * (1.0 - get_up))
		return Basis(tilt) * nose_up * b
	# Flying: roll the body by the accumulated flip angle.
	return Basis(Vector3.RIGHT, flip) * b


## Where the rider's hands are; the rope is drawn to this point.
func handle_point() -> Vector3:
	return model.handle


## A fallen rider's hand trails behind the boat on a shortening rope.
func loose_handle() -> Vector3:
	var z := minf(rope_length, 14.0 + fallen_for * 4.0)
	return Vector3(sin(game.clock * 3.0) * 0.5, game.surface(0, z) + 0.12, z)
