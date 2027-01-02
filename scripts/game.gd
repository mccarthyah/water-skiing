class_name Game
extends Node3D
## Ties the simulation, rider, course and interface together and keeps score.

enum Phase { MENU, PLAYING, PAUSED, OVER }

const SAVE_PATH := "user://best.cfg"
const WAKE_TIME := 120.0
const ROPES := [17.0, 16.0, 15.0, 14.0, 13.2, 12.6]
const TAU_200 := TAU / 200.0
## How hard the hull works the water; wake height scales with it
const WAKE_BOARD := 3.5 ## 1.15 m crests at the rider
const WAKE_SKI := 1.5
## One sun for the sky, the water and the sky's own disc
const SUN_DIR := Vector3(-0.5223, 0.6227, -0.5826) ## normalize(-0.52, 0.62, -0.58)
const SUN_COLOR := Color("fff2dc")
const SUN_ENERGY := 0.95
const SKY_AMBIENT := 0.45
const FOG_COLOR := Color(0.72, 0.91, 0.97)
const FOG_DENSITY := 0.00002

var waves := WaveField.new()
var rider: Rider
var course: Course
var hud: Hud
var sfx: Sfx
var water: Water
var _river_frame := Node3D.new()
var boat: Boat
var scenery: Scenery
var canyon: Canyon ## built the first time a race starts
var rapids: Rapids
var bot := Bot.new()

var phase := Phase.MENU
var mode := "wake"
var water_style := Water.Style.CARTOON
var water_speed := 10.0
var travel := 0.0
var distance := 0.0
var clock := 0.0
var score := 0
var combo := 1
var combo_left := 0.0
var time_left := WAKE_TIME
var lives := 3
var buoys := 0
var level := 0
var best := {"wake": 0, "slalom": 0, "single": 0, "knee": 0, "tube": 0, "free": 0, "practice": 0, "raft": 0, "kayak": 0}
var headless_test := false ## set by tests: no auto-pause or resolution changes
var bot_override := false ## let the autopilot ride a scored run

var _camera: Camera3D
var _sun: DirectionalLight3D
var _environment := Environment.new()
var _sky := ShaderMaterial.new()
var _wake_light := OmniLight3D.new()
var _style_weights := Vector4.ZERO
var _style_tween: Tween
var _rope: MeshInstance3D
var _rope_mesh := ImmediateMesh.new()
var _spray: Array[CPUParticles3D] = []
var _burst: Array[CPUParticles3D] = []
var _burst_i := 0
var _cam_pos := Vector3(0, 3.6, 25)
var _cam_look := Vector3(0, 1, 0)
var _shake := 0.0
var _slow_for := 0.0
var _respawn_in := -1.0
var _menu_t := 0.0
var _finish_in := -1.0


func _ready() -> void:
	randomize()
	_load()
	_build_world()
	_start_ride("wake")
	waves.warm_up(90)
	phase = Phase.MENU
	hud.show_menu(best)
	_debug_start()


## The sun lights the models, the water and the sky the same way. Shadows are
## the one expensive part, so they are the first thing dropped on a slow device.
func _build_sun() -> DirectionalLight3D:
	var sun := DirectionalLight3D.new()
	sun.light_color = SUN_COLOR
	sun.light_energy = SUN_ENERGY
	sun.shadow_enabled = true
	sun.shadow_blur = 3.0
	return sun


## Placed once the tree exists, so look_at works on a node in the scene.
func _build_sun_node() -> void:
	_sun = _build_sun()
	add_child(_sun)
	_sun.position = SUN_DIR * 150.0
	_sun.look_at(Vector3.ZERO, Vector3.UP)


## Shadow of the boat on the water, offset along the sun. The water shader is
## lit by hand, so it needs the blob spelled out rather than read from the
## shadow map. Returns (x, z, radius, opacity) as a shader-ready Vector4.
func _boat_shadow() -> Vector4:
	var h := maxf(boat.position.y + 0.7, 0.2)
	var off := Vector2(-SUN_DIR.x, -SUN_DIR.z) * (h / SUN_DIR.y)
	return Vector4(boat.position.x + off.x, boat.position.z + off.y, 2.6, 0.42)


## Debug shortcuts, e.g. ?mode=slalom&bot=1&skip=20 (seconds to fast-forward).
func _debug_start() -> void:
	if not OS.has_feature("web") or not str(JavaScriptBridge.eval("location.search")).contains("mode="):
		return
	var arg := func(key: String) -> String:
		return str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('%s')||''" % key))
	if arg.call("mode") not in ["new", "wake", "slalom", "free", "practice", "raft", "kayak"]:
		return
	var gears := {"ski": Rider.Gear.SKIS, "slalom": Rider.Gear.SLALOM, "knee": Rider.Gear.KNEE, "tube": Rider.Gear.TUBE}
	_play(arg.call("mode"), gears.get(arg.call("gear"), Rider.Gear.BOARD))
	bot_override = arg.call("bot") == "1"
	var ticks := int(clampf(float(arg.call("skip")), 0.0, 130.0) * 60.0)
	var began := Time.get_ticks_usec()
	for i in ticks:
		_physics_process(1.0 / 60.0)
	if ticks > 0:
		print("Simulation: %.2f ms per tick" % ((Time.get_ticks_usec() - began) / 1000.0 / ticks))


func _build_world() -> void:
	var env := _environment
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	_sky.shader = preload("res://shaders/sky.gdshader")
	sky.sky_material = _sky
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = SKY_AMBIENT
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	# Distance haze, so the shore and the water meet the sky
	env.fog_enabled = true
	env.fog_light_color = FOG_COLOR
	env.fog_density = FOG_DENSITY
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	add_child(_river_frame)
	scenery = Scenery.new()
	_river_frame.add_child(scenery)
	water = Water.new()
	_river_frame.add_child(water)
	water.setup(waves, scenery.banks)
	_sky.set_shader_parameter("cloud_noise", water.turbulence)
	water.set_sun(SUN_DIR, SUN_COLOR)
	_build_sun_node()
	_wake_light.light_color = Color("70faff")
	_wake_light.omni_range = 5.0
	add_child(_wake_light)
	boat = Boat.new()
	add_child(boat)
	course = Course.new()
	course.scenery = scenery
	add_child(course)
	rider = Rider.new()
	rider.game = self
	add_child(rider)
	_rope = MeshInstance3D.new()
	_rope.mesh = _rope_mesh
	_rope.custom_aabb = AABB(Vector3(-20, -2, -2), Vector3(40, 10, 40))
	_rope.material_override = course.marker(Color("ff9f43"), false)
	add_child(_rope)
	_camera = Camera3D.new()
	_camera.fov = 58.0
	_camera.far = 900.0
	add_child(_camera)
	_camera.make_current()

	for i in 2:
		var p := _particles(80 if i == 0 else 36, 0.34, false)
		p.set_particle_flag(CPUParticles3D.PARTICLE_FLAG_ALIGN_Y_TO_VELOCITY, true)
		p.spread = 14.0
		_spray.append(p)
	for i in 2: # bow spray
		var p := _particles(26, 0.5, false)
		p.position = Vector3(-1.05 if i == 0 else 1.05, 0.15, -1.6)
		p.direction = Vector3(-0.8 if i == 0 else 0.8, 0.42, 0.6)
		p.initial_velocity_min = 3.0
		p.initial_velocity_max = 5.0
		p.scale_amount_min = 0.5
		p.scale_amount_max = 1.1
		p.emitting = true
		_spray.append(p)
	# Low fans of whitewater thrown off the transom into the propeller wash.
	for side: float in [-1.0, 1.0]:
		var p := _particles(72, 0.54, false)
		p.position = Vector3(side * 0.72, 0.06, 2.28)
		p.direction = Vector3(side * 0.32, 0.34, 1.0)
		p.spread = 10.0
		p.initial_velocity_min = 5.5
		p.initial_velocity_max = 9.0
		p.set_particle_flag(CPUParticles3D.PARTICLE_FLAG_ALIGN_Y_TO_VELOCITY, true)
		p.emitting = true
		_spray.append(p)
	for i in 3:
		_burst.append(_particles(40, 0.95, true))

	sfx = Sfx.new()
	add_child(sfx)
	hud = Hud.new()
	add_child(hud)
	hud.play_pressed.connect(_on_play_pressed)
	hud.gear_selected.connect(_play)
	hud.pause_pressed.connect(_pause)
	hud.quit_pressed.connect(_to_menu)
	hud.water_selected.connect(_select_water)
	_apply_water_style(false)
	hud.mute_pressed.connect(func() -> void:
		sfx.muted = not sfx.muted
		hud.set_muted(sfx.muted))
	rider.launched.connect(func() -> void:
		if phase == Phase.PLAYING:
			sfx.shot("pop", -10.0))
	rider.landed.connect(_on_landed)
	rider.wiped_out.connect(_on_wipeout)
	course.buoy_passed.connect(_on_buoy)
	course.pass_finished.connect(_on_pass_finished)
	course.star_taken.connect(_on_star)


func _select_water(style: Water.Style) -> void:
	if water_style == style:
		return
	water_style = style
	_apply_water_style()
	_save()


## Animate the four style weights toward the selected style, so the water
## cross-fades. Called with animate=false for the initial setup.
func _apply_water_style(animate := true) -> void:
	hud.set_water_style(water_style)
	if _style_tween:
		_style_tween.kill()
	var target := Vector4.ZERO
	target[water_style] = 1.0
	if animate:
		# Start from the current blend even if the player cycles again mid-fade.
		_style_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_style_tween.tween_method(_blend_water, _style_weights, target, 0.48)
	else:
		_blend_water(target)


func _blend_water(weights: Vector4) -> void:
	# Apply the four style weights to every system that reads them.
	_style_weights = weights
	water.set_style(weights, _camera)
	var realistic := weights.z
	var detailed := realistic >= 0.5 ## at least half Realistic swaps in detail
	scenery.set_realistic(detailed, water.turbulence)
	if canyon:
		canyon.set_realistic(detailed, water.turbulence)
	boat.set_realistic(detailed)
	if not rapids and rider.model.realistic != detailed:
		rider.model.set_realistic(detailed, rider)
		if phase == Phase.PAUSED:
			_draw_rope() ## paused, so refresh the rope for the new model
	course.set_realistic(detailed)
	_environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY if detailed else Environment.REFLECTION_SOURCE_DISABLED
	_sky.set_shader_parameter("alpine", realistic)
	# Night is the bioluminescent weight; blend sun, fog and ambient to it.
	var night := weights.w
	course.set_night(night)
	_sky.set_shader_parameter("night", night)
	_sun.light_color = SUN_COLOR.lerp(Color("8dafff"), night)
	_sun.light_energy = lerpf(SUN_ENERGY, 0.21, night)
	_environment.fog_light_color = FOG_COLOR.lerp(Color("24275a"), night)
	_environment.fog_sky_affect = clampf(1.0 - night - realistic, 0.0, 1.0)
	_environment.ambient_light_sky_contribution = clampf(1.0 - night - realistic * 0.65, 0.0, 1.0)
	_environment.ambient_light_color = Color("6777cc").lerp(Color("a2c4de"), realistic)
	_environment.ambient_light_energy = lerpf(SKY_AMBIENT, 0.24, night)
	_wake_light.visible = night > 0.0
	_wake_light.light_energy = night * 1.5
	# Finer, faster droplets at the rider's rail in the close chase view.
	var rail := _spray[0]
	_configure_spray()
	for p: CPUParticles3D in _spray + _burst:
		var drop := p.mesh as SphereMesh
		drop.radius = weights.dot(Vector4(0.066, 0.041, 0.021, 0.025))
		if p == rail:
			drop.radius *= 1.0 - 0.61 * realistic
		drop.height = drop.radius * (2.0 + (3.0 if p == rail else 1.4) * realistic)
		p.color = Color.WHITE.lerp(Color("41faff"), night)


func _configure_spray() -> void:
	var rail := _spray[0]
	var count := 148 if _style_weights.z >= 0.5 else 80
	if rider.slalom:
		count *= 2
	if rail.amount != count:
		rail.amount = count
	rail.lifetime = 0.58 if rider.slalom else 0.34


func _particles(count: int, life: float, one_shot: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var m := Toon.ball(0.13)
	m.radial_segments = 6
	m.rings = 3
	p.mesh = m
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.vertex_color_use_as_albedo = true
	p.material_override = sm
	p.amount = count
	p.lifetime = life
	p.one_shot = one_shot
	p.explosiveness = 0.95 if one_shot else 0.0
	p.emitting = false
	p.local_coords = false
	p.gravity = Vector3(0, -9.8, 0)
	p.spread = 22.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.7
	var c := Curve.new()
	c.add_point(Vector2(0, 1))
	c.add_point(Vector2(0.6, 0.8))
	c.add_point(Vector2(1, 0))
	p.scale_amount_curve = c
	var g := Gradient.new()
	g.set_color(0, Color.WHITE)
	g.set_color(1, Color("bdeffa"))
	p.color_ramp = g
	add_child(p)
	return p


# --- Shared surface queries ---------------------------------------------------

## Wind chop, identical to chop() in water.gdshader.
func chop(x: float, z: float) -> float:
	var w := z - travel
	return 0.045 * sin(TAU_200 * (9.0 * x + 14.0 * w) + clock * 1.6) \
		+ 0.035 * sin(TAU_200 * (-17.0 * x + 21.0 * w) + clock * 2.1) \
		+ 0.02 * sin(TAU_200 * (31.0 * x + 40.0 * w) + clock * 3.0)


func surface(x: float, z: float) -> float:
	return waves.height(x, z) + chop(x, z)


func ramp_at(x: float, z: float) -> float:
	return course.ramp_height(x, z)


func splash(at: Vector3, strength: float) -> void:
	# Push a wave crest and foam at the splash point, and fire a particle burst.
	if not rapids:
		waves.push(at.x, at.z, 2.6 * strength, 1.0)
		waves.add_foam(at.x, at.z, 1.15, 0.7 + strength)
	var p := _burst[_burst_i]
	_burst_i = (_burst_i + 1) % _burst.size() ## round-robin the burst emitters
	p.position = Vector3(at.x, at.y + 0.1, at.z)
	p.direction = Vector3(0, 1, 0.9)
	p.spread = 48.0
	p.initial_velocity_min = 2.0 + 2.0 * strength
	p.initial_velocity_max = 4.5 + 5.5 * strength
	p.restart()
	if strength > 0.5:
		_shake = maxf(_shake, strength * 0.3) ## screen shake on big splashes
	if phase == Phase.PLAYING:
		sfx.shot("splash", lerpf(-20.0, -5.0, strength), randf_range(0.85, 1.15))


# --- Flow ---------------------------------------------------------------------

## Both ski setups race the buoy course. The other scored rides use the clock.
func _start_ride(new_mode: String, gear := Rider.Gear.BOARD) -> void:
	water.spray.reset()
	mode = new_mode
	if mode == "new":
		mode = "slalom" if gear in [Rider.Gear.SKIS, Rider.Gear.SLALOM] else "wake"
	score = 0
	combo = 1
	combo_left = 0.0
	time_left = WAKE_TIME
	lives = 3
	buoys = 0
	level = 0
	distance = 0.0
	_respawn_in = -1.0
	_finish_in = -1.0
	bot = Bot.new()
	if rapids:
		rapids.hide()
		rapids.queue_free()
		rapids = null
	var paddling := mode in Rapids.LABELS
	for node: Node3D in [boat, rider, _rope, course]:
		node.visible = not paddling
	for i in _spray.size():
		_spray[i].visible = not paddling
		_spray[i].emitting = not paddling and i >= 2
	hud.touch.paddling = paddling
	if paddling:
		course.start("")
		hud.touch.tubing = false
		hud.touch.slalom = false
		rapids = Rapids.new()
		_river_frame.add_child(rapids)
		if not canyon:
			canyon = Canyon.new()
			_river_frame.add_child(canyon)
			canyon.build(rapids.flow)
			canyon.set_realistic(_style_weights.z >= 0.5, water.turbulence)
		scenery.hide()
		canyon.show()
		canyon.reset_route()
		rapids.build(mode == "kayak", canyon)
		water.set_rapids(rapids.flow)
		rapids.gate.connect(_on_gate)
		rapids.impact.connect(_on_rock)
		travel = 0.0
		water_speed = rapids.speed
		_cam_pos = Vector3(0, 3.3, 7)
		_cam_look = Vector3(0, 0, -4)
		return
	scenery.show()
	if canyon:
		canyon.hide()
	water.set_rapids(null)
	rider.model.set_realistic(_style_weights.z >= 0.5, rider)
	if mode == "wake" and gear in [Rider.Gear.SKIS, Rider.Gear.SLALOM]:
		gear = Rider.Gear.BOARD
	elif mode == "slalom" and gear != Rider.Gear.SLALOM:
		gear = Rider.Gear.SKIS
	rider.setup(gear, mode == "slalom")
	hud.touch.tubing = gear == Rider.Gear.TUBE
	hud.touch.slalom = rider.slalom
	_configure_spray()
	_set_boat(Rider.SPEED[gear])
	course.start("slalom" if mode == "slalom" else "wake")
	if mode == "slalom":
		_next_pass(110.0)


## Set the tow speed and wake strength for the rider's gear, and feed both
## into the wave solver so the wake matches the ride.
func _set_boat(speed: float) -> void:
	water_speed = speed
	var strength := WAKE_SKI if rider.skis else WAKE_BOARD
	if rider.gear == Rider.Gear.KNEE:
		strength = 2.85
	elif rider.gear == Rider.Gear.TUBE:
		strength = 2.35
	waves.configure(speed, strength)


func _play(new_mode: String, gear := Rider.Gear.BOARD) -> void:
	if not headless_test:
		sfx.start_loops()
	sfx.shot("click")
	_go_fullscreen()
	_start_ride(new_mode, gear)
	phase = Phase.PLAYING
	hud.show_play()
	if rapids:
		hud.toast(Rapids.LABELS[mode], "Aim between flags", Hud.SUN)
		return
	waves.reset()
	waves.warm_up(90)
	var tip: String = {"wake": "Carve out wide, then jump the wake", "slalom": "Swing around the outside of each buoy", "free": "Collect stars and ride as far as you like", "practice": "Try the ramps at your own pace"}[mode]
	if rider.gear == Rider.Gear.TUBE:
		tip = "Brace to turn tighter. Release Bounce to hop." if hud.touch.used else "Hold Shift to brace. Release Space to bounce."
	elif rider.slalom:
		tip = "Pass outside each marked buoy. Three lives." if mode == "slalom" else "Carve hard across the wake to throw spray."
	hud.toast(Rider.LABELS[rider.gear], tip, Hud.SUN)


func _pause() -> void:
	if phase != Phase.PLAYING:
		return
	phase = Phase.PAUSED
	sfx.quiet()
	hud.show_panel("PAUSED", "Score  %d" % score, "KEEP RIDING", _resume)


func _resume() -> void:
	phase = Phase.PLAYING
	hud.show_play()


func _on_play_pressed(m: String) -> void:
	if m in Rapids.LABELS:
		_play(m)
		return
	sfx.shot("click")
	if m == "whitewater":
		hud.choose_whitewater()
	else:
		hud.choose_gear(m)


func _to_menu() -> void:
	phase = Phase.MENU
	sfx.quiet()
	sfx.shot("click")
	_start_ride("wake")
	hud.show_menu(best)


func _game_over() -> void:
	phase = Phase.OVER
	sfx.quiet()
	var key: String = Rider.RECORD_KEYS[rider.gear] if mode in ["wake", "slalom"] else mode
	var record: bool = score > best[key] and mode != "practice"
	if record:
		best[key] = score
		if not headless_test:
			_save()
	sfx.shot("big" if record else "good")
	var title: String = Rapids.LABELS[mode] if rapids else Rider.LABELS[rider.gear]
	var body := "%s\nScore  %d\nBest  %d" % [title, score, best[key]]
	if rapids:
		hud.set_stats(score, "Finished", 1)
		hud.hint("")
		body += "\n%.1f s    ·    %d/%d gates    ·    Rock hits  %d" % [rapids.elapsed, rapids.passed, Rapids.LANES.size(), rapids.hits]
		body += "\nTime bonus  +%d" % rapids.time_bonus()
	if mode == "slalom":
		body = "%d buoys, rope down to %.1f m\n%s" % [buoys, rider.rope_length, body]
	hud.show_panel("NEW BEST!" if record and score > 0 else "NICE RIDE!", body, "RIDE AGAIN", _play.bind(mode, rider.gear))


## Phones: fullscreen and landscape lock where the browser allows it.
func _go_fullscreen() -> void:
	if OS.has_feature("web") and hud.touch.used:
		JavaScriptBridge.eval("""(async()=>{try{const e=document.documentElement;
			if(!document.fullscreenElement&&e.requestFullscreen)await e.requestFullscreen({navigationUI:'hide'});
			if(screen.orientation&&screen.orientation.lock)await screen.orientation.lock('landscape');}catch(_){}})()""")


func _next_pass(lead: float) -> void:
	rider.rope_length = ROPES[mini(level, ROPES.size() - 1)]
	course.start_pass(maxf(3.5 - level * 0.12, 2.8), water_speed, lead)


# --- Events -------------------------------------------------------------------

func _on_gate(cleared: bool) -> void:
	if cleared:
		score += 100 * combo
		sfx.shot("star", -8, 0.9 + 0.09 * combo)
		hud.toast("+%d" % (100 * combo), "Gate %d" % rapids.passed, Hud.SUN)
		combo = mini(5, combo + 1)
	else:
		combo = 1
		sfx.shot("miss")
		hud.toast("MISSED", "Aim between the flags", Hud.CORAL)


func _on_rock(braced: bool) -> void:
	combo = 1
	_shake = 0.18 if braced else 0.52
	splash(rapids.craft.position, 0.45)
	hud.toast("BRACED" if braced else "ROCK HIT", "Paddle to regain speed", Hud.CORAL)


func _bump_combo() -> void:
	combo = mini(combo + 1, 5)
	combo_left = 7.0


func _on_landed(info: Dictionary) -> void:
	if phase != Phase.PLAYING or rider.slalom:
		return
	var points := 0.0
	var parts: Array[String] = []
	var spins := absi(info.spin)
	var flips := absi(info.flips)
	if flips > 0:
		points += 350.0 * flips * flips
		parts.append(["", "", "DOUBLE ", "TRIPLE "][mini(flips, 3)] + ("BACKFLIP" if info.flips > 0 else "FRONTFLIP"))
	if spins >= 180:
		points += spins * 0.9 * (1.0 + spins / 720.0)
		parts.append(str(spins))
	if info.grab > 0.3:
		points += 120.0 * info.grab + 60.0
		parts.append("GRAB")
	if info.crossed:
		points += 150.0
		if parts.is_empty():
			parts.append("WAKE TO WAKE")
	elif info.ramp and parts.is_empty():
		parts.append("KICKER")
	if info.ramp:
		points += 100.0
	if parts.is_empty():
		if info.air < 0.75:
			return
		parts.append("BIG AIR" if info.peak > 2.0 else "AIR")
	points += info.air * 60.0
	if info.clean:
		points *= 1.25
	var gained := int(points / 10.0) * 10 * combo
	score += gained
	hud.toast(" ".join(parts), "%s+%d" % ["CLEAN  " if info.clean else "", gained], Color.WHITE if gained < 600 else Hud.SUN)
	sfx.shot("big" if gained >= 600 else "good", -8.0)
	_bump_combo()


func _on_wipeout(reason: String) -> void:
	_respawn_in = 1.9
	if phase != Phase.PLAYING:
		return
	combo = 1
	combo_left = 0.0
	hud.toast("WIPEOUT!", reason, Hud.CORAL)
	sfx.shot("miss", -8.0)
	if mode == "slalom":
		_lose_life()


func _on_star(at: Vector3) -> void:
	if phase != Phase.PLAYING:
		return
	score += 50 * combo
	combo_left = maxf(combo_left, 3.0)
	sfx.shot("star", -9.0, 1.0 + combo * 0.04)
	var p := _burst[_burst_i]
	_burst_i = (_burst_i + 1) % _burst.size()
	p.position = at
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 4.0
	p.restart()


func _on_buoy(cleared: bool) -> void:
	if phase != Phase.PLAYING:
		return
	if cleared:
		buoys += 1
		score += 100 * combo
		_bump_combo()
		sfx.shot("star", -8.0, 0.8 + combo * 0.05)
		hud.toast("BUOY %d" % buoys, "", Color.WHITE)
	elif rider.state != Rider.State.FALLEN and _respawn_in < 0.0:
		combo = 1
		sfx.shot("miss", -8.0)
		hud.toast("MISSED!", "Go wider next time", Hud.CORAL)
		_lose_life()


func _on_pass_finished() -> void:
	if phase == Phase.PLAYING and lives > 0:
		level += 1
		score += 500
		_set_boat(minf(13.0 + level * 0.4, 16.0))
		hud.toast("PASS COMPLETE!", "Shorter rope: %.1f m   +500" % ROPES[mini(level, ROPES.size() - 1)], Hud.SUN)
		sfx.shot("big", -8.0)
	if mode == "slalom":
		_next_pass(125.0)


func _lose_life() -> void:
	lives -= 1
	if lives <= 0:
		_finish_in = 1.5


# --- Per-frame ----------------------------------------------------------------

func _physics_process(dt: float) -> void:
	# Paused, or playing in portrait, skip the simulation entirely.
	if phase == Phase.PAUSED or (hud.portrait() and phase == Phase.PLAYING):
		return
	var playing := phase == Phase.PLAYING
	if rapids:
		if playing:
			_race(dt)
		return
	# Real player reads input; otherwise the autopilot drives the run.
	if playing and not bot_override:
		_read_input()
	else:
		bot.drive(rider, course, mode == "slalom", dt)
	clock = fposmod(clock + dt, TAU * 10.0) ## wraps so shaders cycle cleanly
	distance += water_speed * dt
	travel = fposmod(travel + water_speed * dt, 200.0) ## wraps with the field
	waves.advance(dt)
	rider.step(dt)
	water.spray.step(dt, rider, water_speed, rider.state == Rider.State.RIDING and not rider.on_ramp)
	scenery.advance(dt, water_speed)
	course.advance(dt, water_speed, distance, rider)
	_disturb_water()

	# Respawn timer: when it expires, put the rider back on the water.
	if _respawn_in > 0.0:
		_respawn_in -= dt
		if _respawn_in <= 0.0:
			_respawn_in = -1.0
			rider.respawn()
	if not playing:
		return
	if combo_left > 0.0:
		combo_left -= dt
		if combo_left <= 0.0:
			combo = 1
	if mode == "wake" and _finish_in < 0.0:
		time_left -= dt
		if time_left <= 0.0:
			time_left = 0.0
			_finish_in = 1.2
			hud.toast("TIME!", "", Hud.SUN)
	if _finish_in > 0.0:
		_finish_in -= dt
		if _finish_in <= 0.0:
			_finish_in = -1.0
			_game_over()


func _race(dt: float) -> void:
	var t := hud.touch
	var steer := _steering()
	var power := Input.is_physical_key_pressed(KEY_SPACE) or t.jump
	var brace := Input.is_physical_key_pressed(KEY_SHIFT) or t.grab
	if bot_override:
		steer = rapids.auto_steer()
		power = true
	clock = fposmod(clock + dt, TAU * 10.0)
	rapids.clock = clock
	rapids.step(dt, steer, power, brace, canyon)
	distance = rapids.distance
	travel = distance
	water_speed = rapids.speed
	if distance >= Rapids.LENGTH:
		score += rapids.time_bonus()
		_game_over()


func _steering() -> float:
	var x := Input.get_axis("ui_left", "ui_right")
	if Input.is_physical_key_pressed(KEY_A): x -= 1.0
	if Input.is_physical_key_pressed(KEY_D): x += 1.0
	return clampf(x + hud.touch.stick.x, -1.0, 1.0)


func _read_input() -> void:
	var t := hud.touch
	var y := Input.get_axis("ui_up", "ui_down")
	if Input.is_physical_key_pressed(KEY_W): y -= 1.0
	if Input.is_physical_key_pressed(KEY_S): y += 1.0
	rider.steer = _steering()
	rider.pitch_in = clampf(y + t.stick.y, -1.0, 1.0)
	# A thumb steering hard sideways should not also flip
	if absf(rider.pitch_in) < absf(rider.steer) * 0.9:
		rider.pitch_in = 0.0
	# Stick down (positive) leans back: rotation about +x lifts the nose, a backflip
	rider.crouch_in = Input.is_physical_key_pressed(KEY_SPACE) or t.jump
	rider.grab_in = Input.is_physical_key_pressed(KEY_SHIFT) or t.grab
	t.set_flying(rider.state == Rider.State.FLYING and rider.tricking)


func _disturb_water() -> void:
	# Only push disturbances on the frame the solver stepped, so the rider
	# pushes the water exactly once per solver step.
	if not waves.stepped:
		return
	if rider.state == Rider.State.RIDING and not rider.on_ramp:
		# The rider's hull pushes a wake crest and foam behind it.
		waves.push(rider.pos.x, rider.pos.z + 0.3, 0.35 + rider.spray * 1.1, 0.75)
		waves.add_foam(rider.pos.x, rider.pos.z + 0.5, 0.42 + rider.spray * 0.7, 0.45 + rider.spray * 0.35)
	elif rider.state == Rider.State.FALLEN and rider.pos.y < 0.4:
		# A fallen rider churns foam at the surface.
		waves.add_foam(rider.pos.x, rider.pos.z, 0.7, 0.8)


func _process(dt: float) -> void:
	if phase == Phase.PAUSED:
		return
	if rapids:
		_show_race(dt)
		return
	# Rider contact shadow on the water: position, radius and opacity.
	# Airborne riders cast a larger, darker shadow that grows with height.
	var shadow := Vector4(rider.pos.x, rider.pos.z, 0.75, 0.0)
	var lift := rider.pos.y - surface(rider.pos.x, rider.pos.z)
	if rider.state == Rider.State.FLYING:
		shadow.z = 0.7 + clampf(lift * 0.12, 0.0, 0.4)
		shadow.w = 0.75
	elif rider.state == Rider.State.RIDING:
		shadow.w = 0.4
	if rider.gear == Rider.Gear.TUBE:
		shadow.z += 0.48 ## the tube's shadow is offset toward the tow
	# Boat heaves on the chop and pulls sideways with the rope tension.
	var pull := clampf(rider.pos.x * rider.tension / 9000.0, -1, 1)
	boat.ride(dt, chop(0, -3), chop(0, 2), pull, scenery.turn_acceleration)
	# Both endpoints must use this frame's boat trim and hand positions.
	rider.model.pose(rider, dt)
	_draw_rope()
	_drive_spray()
	_move_camera(dt)
	_wake_light.position = rider.pos + Vector3(0, 1.4, 1.4)
	water.sync(waves, travel, clock, shadow, _boat_shadow(), _camera, scenery.bank_frame())
	if phase == Phase.PLAYING:
		sfx.loops(water_speed / 10.0 + rider.tension / 9000.0, rider.spray if rider.state == Rider.State.RIDING else 0.0)
		var info := ""
		match mode:
			"wake": info = "%d:%02d" % [int(time_left) / 60, int(time_left) % 60]
			"slalom": info = "Lives %d    Rope %.1f m    %d km/h" % [maxi(lives, 0), rider.rope_length, roundi(water_speed * 3.6)]
			"free", "practice": info = "%s   %.1f km" % [Rider.LABELS[rider.gear], distance / 1000.0]
		hud.set_stats(score, info, combo)
		var tip := ""
		if distance < 260.0 and not hud.touch.used:
			tip = "Arrows to carve. Hold Space, release to jump."
			if rider.slalom:
				tip = "Arrows to carve. Pass outside each marked buoy." if mode == "slalom" else "Use the arrows to carve across the wake."
			elif rider.gear == Rider.Gear.TUBE:
				tip = "Arrows to steer. Shift to brace. Hold Space and release to bounce."
		hud.hint(tip)
	_tune_resolution(dt)


func _show_race(dt: float) -> void:
	var pos := rapids.craft.position
	var k := 1.0 - exp(-dt * 6.0)
	var eye := Vector3(pos.x * 0.96, 3.25 + pos.y * 0.32, 6.25)
	if not rapids.kayak:
		eye += Vector3(0, 0.8, 1.45)
	# Follow the river over each drop. Stay clear of the water upstream.
	eye.y += rapids.fall(eye.z) * 0.9
	var ahead := rapids.fall(-9.0) * 0.6
	_cam_pos = _cam_pos.lerp(eye, k)
	_cam_look = _cam_look.lerp(Vector3(pos.x * 0.75, 0.16 + ahead, -4.7), k)
	_shake = maxf(0, _shake - dt)
	_camera.look_at_from_position(_cam_pos + Vector3.UP * sin(clock * 48) * _shake * 0.24, _cam_look)
	_camera.fov = lerpf(_camera.fov, 55.0 + water_speed * 0.52, k)
	_wake_light.position = _river_frame.transform * (pos + Vector3(0, 2, 1))
	var shadow := Vector4(pos.x, pos.z, 0.72 if rapids.kayak else 1.58, 0.6)
	water.align_rapids(canyon)
	water.sync(waves, travel, clock, shadow, Vector4(0, 0, 1, 0), _camera, canyon.bank_frame(), rapids.wake_crests())
	if phase == Phase.PLAYING:
		sfx.loops(0, rapids.intensity)
		var info := "%d m left  %d m down  %.1f s  %d/%d" % [ceili(Rapids.LENGTH - distance), maxi(0, roundi(rapids.flow.level(distance) - rapids.flow.level(Rapids.LENGTH))), rapids.elapsed, rapids.passed, Rapids.LANES.size()]
		hud.set_stats(score, info, combo)
		hud.hint("A/D or arrows to steer. Hold Space to paddle or Shift to brace." if distance < 120 and not hud.touch.used else "")
	_tune_resolution(dt)


func _draw_rope() -> void:
	# The rope is rebuilt every frame as an ImmediateMesh strip: 17 segments
	# between the boat's tow point and the rider's hand, sagging with slack.
	_rope_mesh.clear_surfaces()
	var a := boat.tow_point(rider.anchor)
	var b := rider.handle_point()
	if rider.state == Rider.State.FALLEN and not rider.model.realistic and rider.gear != Rider.Gear.TUBE:
		# Loose handle skips along behind the boat
		b = rider.loose_handle()
	var slack := clampf(1.0 - rider.tension / 250.0, 0.0, 1.0)
	var sag := 0.12 + slack * 0.7 ## deeper sag when the rope is slack
	_rope_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in 17:
		var t := i / 16.0
		# Parabolic sag, deepest at the midpoint.
		var p := a.lerp(b, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
		var width := lerpf(0.03, 0.018, t) ## rope thins toward the hand
		if rider.model.realistic:
			width *= 0.61
		# Cross the rope's direction with the camera direction for the strip's
		# lateral offset, so the rope is always readable from the camera.
		var side := (b - a).cross(_camera.global_position - p).normalized() * width
		_rope_mesh.surface_set_color(Color.WHITE)
		_rope_mesh.surface_set_normal(Vector3(-0.4, 0.8, 0.4))
		_rope_mesh.surface_add_vertex(p - side)
		_rope_mesh.surface_set_color(Color.WHITE)
		_rope_mesh.surface_set_normal(Vector3(-0.4, 0.8, 0.4))
		_rope_mesh.surface_add_vertex(p + side)
	_rope_mesh.surface_end()


func _drive_spray() -> void:
	# Main fan leaves the loaded rail; a thin one trails the tail.
	var on := rider.state == Rider.State.RIDING and not rider.on_ramp
	for i in 2:
		var p := _spray[i]
		# Main fan only when the rail is loaded; the tail always trails.
		p.emitting = on and (rider.spray > 0.14 if i == 0 else true)
		p.position = rider.pos + Vector3(0, 0.05, 0.2 + i * 0.4)
		if i == 0:
			# Match the spray sheet's launch direction and speed.
			var launch := water.spray.launch
			p.spread = 14.0 + 7.0 * water.spray.cut
			p.position = water.spray.origin
			p.direction = launch.normalized()
			p.initial_velocity_min = launch.length() * 0.75
			p.initial_velocity_max = launch.length() * 1.12
		else:
			p.direction = Vector3(0, 0.4, 1)
			p.initial_velocity_min = 2.0
			p.initial_velocity_max = 4.0
			p.scale_amount_max = 0.8


func _move_camera(dt: float) -> void:
	# Smooth the camera toward a wanted position/look, with a menu orbit.
	var r := rider.pos
	var want: Vector3
	var look: Vector3
	if phase == Phase.MENU:
		_menu_t += dt
		var a := sin(_menu_t * 0.12) * 0.55 + 0.5
		# Frame the tow boat and rider between the wordmark and the mode cards.
		want = Vector3(sin(a) * 15.0 + r.x * 0.5, 3.1, 16.0 + cos(a) * 15.0)
		look = Vector3(r.x * 0.5, -2.6 + clampf(r.y, 0.0, 3.5) * 0.8, 11.0)
	else:
		# Chase cam: offset behind and above the rider, rising with air time.
		var z := minf(r.z, 24.0)
		var up := maxf(r.y, 0.0)
		want = Vector3(r.x * 0.86, 2.9 + up * 0.55, z + 6.4 + up * 0.35)
		look = Vector3(r.x * 0.62, 1.15 + up * 0.5, z - 9.0)
	var k := 1.0 - exp(-7.0 * dt) ## exponential smoothing factor
	_cam_pos = _cam_pos.lerp(want, k)
	_cam_look = _cam_look.lerp(look, k)
	_shake = maxf(_shake - dt * 0.7, 0.0)
	var jitter := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * _shake * 0.3
	# Keep the camera above the water surface.
	_cam_pos.y = maxf(_cam_pos.y, surface(_cam_pos.x, _cam_pos.z) + 0.8)
	_camera.look_at_from_position(_cam_pos + jitter, _cam_look, Vector3.UP)
	# Widen the field of view slightly with sideways speed for a sense of pace.
	_camera.fov = lerpf(_camera.fov, 58.0 + clampf(absf(rider.vel.x) * 0.7, 0.0, 9.0), k * 0.4)


## Drops 3D resolution on devices that cannot hold the frame rate.
## First reduces 3D render scale, then turns off shadows entirely.
func _tune_resolution(dt: float) -> void:
	if headless_test:
		return
	# Accumulate slow-frame time; ease down when the rate recovers.
	_slow_for = _slow_for + dt if Engine.get_frames_per_second() < 48.0 else maxf(_slow_for - dt, 0.0)
	var vp := get_viewport()
	if _slow_for > 2.0 and vp.scaling_3d_scale > 0.5:
		vp.scaling_3d_scale = maxf(vp.scaling_3d_scale - 0.15, 0.5)
		_slow_for = 0.0
	elif _slow_for > 4.0 and _sun.shadow_enabled:
		_sun.shadow_enabled = false
		_slow_for = 0.0


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.physical_keycode == KEY_V and not event.is_command_or_control_pressed():
		_select_water((water_style + 1) % Water.LABELS.size() as Water.Style)
	elif event.physical_keycode in [KEY_P, KEY_ESCAPE]:
		if phase == Phase.PLAYING:
			_pause()
		elif phase == Phase.PAUSED:
			_resume()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and not headless_test and hud:
		_pause()


func _load() -> void:
	var c := ConfigFile.new()
	var result := c.load(SAVE_PATH)
	var migrated := false
	if result == ERR_FILE_NOT_FOUND and not OS.has_feature("web"):
		var legacy := OS.get_user_data_dir().get_base_dir().path_join("Wake Riders/best.cfg")
		migrated = c.load(legacy) == OK
	if result == OK or migrated:
		var previous := Water.Style.REALISTIC if c.get_value("settings", "realistic_water", false) else Water.Style.CARTOON
		var value := int(c.get_value("settings", "water_style", previous))
		if value >= 0 and value < Water.LABELS.size():
			water_style = value as Water.Style
		for m: String in best:
			best[m] = int(c.get_value("best", m, 0))
		if migrated:
			_save()


func _save() -> void:
	var c := ConfigFile.new()
	c.set_value("settings", "water_style", water_style)
	for m: String in best:
		c.set_value("best", m, best[m])
	c.save(SAVE_PATH)
