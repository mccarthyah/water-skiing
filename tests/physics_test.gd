extends SceneTree
## godot --headless --path . --script res://tests/physics_test.gd
## Checks the wake, rider dynamics and that both modes can be ridden by a bot.

class RampBot extends Bot:
	func drive(r: Rider, _course: Course, _slalom: bool, _dt: float) -> void:
		# Hands off in the air: holding the stick there is a spin
		var aim := clampf((7.6 - r.pos.x - r.vel.x * 0.3) * 0.6, -1.0, 1.0)
		r.steer = 0.0 if r.state == Rider.State.FLYING and r.tricking else aim


const DT := 1.0 / 60.0
var failures := 0


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func _initialize() -> void:
	await process_frame
	seed(7)
	_test_waves()
	var game: Game = load("res://main.tscn").instantiate()
	game.headless_test = true
	root.add_child(game)
	await process_frame
	game.set_physics_process(false)
	game.set_process(false)
	game.sfx.muted = true
	_test_menu(game)
	_test_new_game(game)
	_test_water_styles(game)
	_test_river(game.scenery)
	_test_whitewater(game)
	_test_equipment(game)
	seed(7) # after Game._ready, which randomizes
	_test_wakeboard(game)
	_test_practice(game)
	_test_slalom(game, Rider.Gear.SKIS)
	_test_slalom(game, Rider.Gear.SLALOM)
	_test_kicker(game)
	_test_failures(game)
	game.queue_free()
	await process_frame
	print("FAILED: %d" % failures if failures else "All tests passed")
	quit(1 if failures else 0)


func _test_menu(game: Game) -> void:
	print("Menu")
	var hud := game.hud
	hud.show_menu({"wake": 1200, "slalom": 0, "free": 0})
	check(hud._title.is_visible_in_tree() and not hud._menu.find_child("wake", true, false)
		and not hud._menu.find_child("slalom", true, false), "home has no individual sport buttons")
	hud._show_controls()
	check(not hud._menu.visible and not hud._panel_styles.visible, "controls hide menu buttons")
	hud._panel_main.pressed.emit()
	check(hud._menu.visible and not hud._panel.visible, "back returns to menu")
	for mode in ["new", "free", "practice"]:
		var card: Button = hud._menu.find_child(mode, true, false)
		card.pressed.emit()
		var options := 0
		for button: Button in hud._gear_row.get_children():
			options += int(button.is_visible_in_tree())
		check(options == 5, "gear choices for " + mode)
		check(hud._best.wake.is_visible_in_tree() == (mode == "new")
			and not hud._best.slalom.visible, "records displayed only in New Game")
		if mode != "practice":
			hud._panel_main.pressed.emit()
	hud._gear_row.get_child(Rider.Gear.SKIS).pressed.emit()
	check(game.mode == "practice" and game.rider.skis and hud._play.visible, "ski choice starts practice")
	game._pause()
	check(hud._panel_styles.is_visible_in_tree() and not hud._gear_row.visible,
		"pause restores single action and water options")
	game._to_menu()


func _test_new_game(game: Game) -> void:
	var r := game.rider
	for gear in Rider.LABELS.size():
		game.hud.choose_gear("new")
		game.hud._gear_row.get_child(gear).pressed.emit()
		var ski := gear in [Rider.Gear.SKIS, Rider.Gear.SLALOM]
		check(game.phase == Game.Phase.PLAYING and r.gear == gear
			and game.mode == ("slalom" if ski else "wake"), "scored " + Rider.LABELS[gear])
		if ski:
			r._take_off(true)
			r.grab_in = true
			r.pitch_in = 1.0
			r.crouch_in = true
			r.step(DT)
			game._on_landed({"air": 1.0, "spin": 360, "flips": 1, "grab": 0.7,
				"peak": 2.0, "clean": true, "crossed": true, "ramp": true})
			check(not r.tricking and not r.grab_in and not r.crouch_in and game.hud.touch.slalom
				and game.score == 0 and game.combo == 1, "slalom ignores tricks and landing bonuses")
			game._on_buoy(true)
			check(game.score == 100, "buoys still score")
		else:
			game._physics_process(DT)
			check(game.time_left < Game.WAKE_TIME and not game.hud.touch.slalom, "timer and actions active")
		game._to_menu()
	game._start_ride("free", Rider.Gear.SLALOM)
	r._take_off(true)
	check(not r.tricking, "single ski stays carve-only outside the course")
	r.respawn()
	var sheet := game.water.spray
	r.edge = 1.0
	r.heading = 0.95
	r.spray = 1.0
	for i in 16:
		sheet.step(DT, r, 13.0, true)
	sheet.draw_sheet()
	check(sheet.cut > 0.9 and sheet.launch.y > 12.0 and sheet.launch.x < 0.0
		and sheet._mist.visible_instance_count > 0, "hard right cut throws high mist left")
	r.heading = -0.95
	r.edge = -1.0
	sheet.step(DT, r, 13.0, true)
	check(sheet.launch.x > 0.0, "spray switches sides")
	for i in 40:
		sheet.step(DT, r, 13.0, false)
	sheet.draw_sheet()
	check(sheet.cut < 0.01 and sheet._mist.visible_instance_count == 0, "plume dissipates on release")
	game._to_menu()


func _test_river(shore: Scenery) -> void:
	print("River")
	var length := shore._route.get_baked_length()
	var start := shore.course_transform(7.4, -170.0)
	var narrow := INF
	var wide := 0.0
	var left := false
	var right := false
	var clearance := INF
	for i in 500:
		shore.advance(length / 500.0 / 10.0, 10.0)
		var z := shore._boat.y
		var width := (shore._bank(z, -1) + shore._bank(z, 1)) * cos(shore.rotation.y)
		narrow = minf(narrow, width)
		wide = maxf(wide, width)
		left = left or shore.turn_acceleration > 1.0
		right = right or shore.turn_acceleration < -1.0
		# Test both sides at a wide cut and at the outermost star lane ahead.
		for side: float in [-1, 1]:
			for lane in [Vector3(side * 16, 0, 16), shore.course_transform(side * 10.5, -180).origin]:
				var p: Vector3 = lane * shore.basis
				var map_pos := shore._boat + Vector2(p.x, p.z)
				for bank: float in [-1, 1]:
					clearance = minf(clearance, shore._bank(map_pos.y, bank) - bank * map_pos.x)
	check(left and right and narrow < 50 and wide > 80, "river turns both ways and changes width")
	check(clearance > 1.0, "wide cuts and distant stars stay inside the banks")
	check(start.origin.distance_to(shore.course_transform(7.4, -170).origin) < 0.001,
		"course returns to the same position after a full loop")
	check(shore.course_transform(7.4, 16).origin == Vector3(7.4, 0, 16),
		"ramp lines up with its collision lane at the rider")


func _test_whitewater(game: Game) -> void:
	print("Whitewater")
	var hud := game.hud
	var first_turn := 0.0
	for i in 2:
		var mode: String = ["raft", "kayak"][i]
		game.best[mode] = 0
		hud._menu.find_child("whitewater", true, false).pressed.emit()
		check(hud._paddle_row.is_visible_in_tree() and not hud._gear_row.visible, "whitewater picker")
		hud._paddle_row.get_child(i).pressed.emit()
		var race := game.rapids
		check(game.mode == mode and not game.boat.visible and not game.rider.visible
			and not game._rope.visible and hud.touch.paddling, mode + " starts without a tow")
		check(_plain_materials(race), mode + " needs no extra lit shaders")
		if i == 0:
			_test_rapid_field(race)
		for tick in 120:
			game._physics_process(DT)
		check(race.distance > 6 and race.distance < 9, mode + " starts at a gentle drift")
		var coast := race.speed
		hud.touch.stick.x = 1
		hud.touch.jump = true
		for tick in 45:
			game._physics_process(DT)
		if i == 0:
			first_turn = race.craft.position.x
		else:
			check(race.craft.position.x > first_turn and first_turn > 1, "kayak turns faster than raft")
		var speed := race.speed
		check(speed > coast + 2, mode + " gains speed under paddle power")
		hud.touch.stick.x = 0
		hud.touch.jump = false
		hud.touch.grab = true
		for tick in 35:
			game._physics_process(DT)
		check(speed > race.speed + 1, "brace checks paddle speed")
		game._pause()
		var pos := race.craft.position
		var before := race.elapsed
		game._physics_process(DT)
		check(before == race.elapsed and pos == race.craft.position, "pause freezes the race")
		game._resume()
		var rock: Dictionary = race._features.filter(func(item): return item.kind == "rock").front()
		race.distance = rock.at - 1.0
		race.craft.position.x = rock.x
		game._physics_process(DT)
		check(race.hits == 1 and race.speed < 4, "boulder slows the " + mode)
		game._play(mode)
		game.bot_override = true
		race = game.rapids
		var finite := true
		var reach := 0.0
		for tick in 60 * 125:
			game._physics_process(DT)
			for person: Paddler in race.craft._crew:
				reach = maxf(reach, person.stretch())
			finite = finite and race.craft.transform.is_finite()
			if game.phase == Game.Phase.OVER:
				break
		print("        ", mode, " ", race.elapsed, " s, gates ", race.passed, ", hits ", race.hits)
		check(reach > 0.3 and reach < 0.62, mode + " crew hold their paddles without stretching")
		check(finite and game.phase == Game.Phase.OVER and race.passed >= 14, mode + " can finish and clear gates")
		check(game.score > 1500 and game.best[mode] == game.score, mode + " high score")
		hud._panel_main.pressed.emit()
		check(game.mode == mode and game.distance == 0 and game.rapids.passed == 0, "race restarts")
		game.bot_override = false
		game._to_menu()
		check(not game.rapids and game.boat.visible and game.rider.visible and game._rope.visible
			and game.water.spray.visible and not hud.touch.paddling, "tow ride restored")
		check(game.water.global_basis.is_equal_approx(Basis.IDENTITY), "tow water is level again")


## Browsers freeze for seconds while they compile each new lit shader. Apart
## from the rock, everything in a race must share the ones in Toon and ModelMesh.
func _plain_materials(race: Rapids) -> bool:
	for node: GeometryInstance3D in race.find_children("*", "GeometryInstance3D", true, false):
		var used: Array[Material] = [node.material_override]
		if not node.material_override and node is MeshInstance3D:
			used.clear()
			for i in node.get_surface_override_material_count():
				used.append(node.get_active_material(i))
		for mat in used:
			var plain := mat as StandardMaterial3D
			if not plain:
				continue
			var lit := plain.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL
			if not plain.vertex_color_use_as_albedo or plain.vertex_color_is_srgb or plain.transparency \
					or plain.normal_enabled or plain.clearcoat_enabled or plain.uv1_triplanar \
					or lit != (plain.cull_mode == BaseMaterial3D.CULL_DISABLED):
				return false
	return true


func _test_rapid_field(race: Rapids) -> void:
	var flow := race.flow
	_test_river_profile(race)
	_test_flat_water(flow)
	var blocked := 0
	var split := 0
	var open := 0
	var head_drop := 0.0
	var bypass := 0.0
	for rock in flow.rocks:
		var x := rock.x
		var d := rock.y
		var r := rock.z + 0.65
		var center := flow.sample(x, d)
		if center.g == 0 and center.b == 0 and center.a == 0:
			blocked += 1
		var wake := flow.sample(x, d + r)
		head_drop += flow.sample(x, d - r).r - wake.r
		bypass += (flow.sample(x - r, d).a + flow.sample(x + r, d).a) * 0.5 - wake.a
		# Water can only pass one side of a boulder resting on the canyon wall.
		if absf(x) + r + 1.0 >= flow.half_width(d):
			continue
		open += 1
		# Strong cross-currents can divert both streams to one side.
		if flow.sample(x - 0.8 * r, d - 0.7 * r).b < 0 and flow.sample(x + 0.8 * r, d - 0.7 * r).b > 0:
			split += 1
	var count := flow.rocks.size()
	check(count > 0 and blocked == count, "every boulder blocks water")
	check(open > 30 and split > 0.8 * open, "approaching current splits around boulders")
	check(head_drop > 0.5 * count, "water piles up on the upstream faces")
	check(bypass > 1.5 * count, "side currents outrun the sheltered wakes")

	var calm := INF
	var rough := 0.0
	var difference := 0.0
	for start in range(0, 500, 10):
		var energy := 0.0
		for j in 20:
			var z := -start - j * 0.5
			var h := race._wave(0, -z)
			# A flat pool can sit above or below the local mean level.
			energy += pow(h - race._wave(0, 0.5 - z), 2)
			difference += absf(h - race._wave(0, 200 - z))
		calm = minf(calm, energy)
		rough = maxf(rough, energy)
	check(rough > 0.5 and calm < 0.08, "rough stretches alternate with calm pools")
	check(difference / 1000 > 0.08, "rapids do not repeat every 200 metres")


## Look for glassy shelves in the race lanes, and for level plates left
## inside the boulders where the surface has no solution of its own.
func _test_flat_water(flow: RiverFlow) -> void:
	var field := flow.field
	var width := field.get_width()
	var rows := field.get_height()
	var half := 2 * flow.cells_per_m # each window is four metres square
	var middle := width / 2
	var reach := 8 * flow.cells_per_m
	var windows := 0
	var flat := 0
	for j in range(20 * flow.cells_per_m + half, rows - half, half):
		for i in range(middle - reach + half, middle + reach - half + 1, half):
			var wet := true
			var levels := PackedFloat32Array()
			var bubbles := 0.0
			for q in range(-half, half + 1):
				for p in range(-half, half + 1):
					var c := field.get_pixel(i + p, j + q)
					wet = wet and c.g > 0.0
					levels.append(c.r * RiverFlow.SURFACE_SCALE)
					bubbles += flow.foam.get_pixel(i + p, j + q).r
			if not wet:
				continue
			windows += 1
			flat += int(_roughness(levels, half) < 0.03 and bubbles / levels.size() < 0.1)
	print("        flat water %.1f%%" % (100.0 * flat / windows))
	check(flat < 0.1 * windows, "few glassy shelves between the rapids")

	var worst := 0.0
	for rock in flow.rocks:
		var col := middle + roundi(rock.x * flow.cells_per_m)
		var row := roundi(rock.y * flow.cells_per_m)
		var span := ceili((rock.z + 1.0) * flow.cells_per_m)
		var low := INF
		var high := -INF
		var inside := PackedFloat32Array()
		for j in range(maxi(row - span, 0), mini(row + span + 1, rows)):
			for i in range(maxi(col - span, 0), mini(col + span + 1, width)):
				var c := field.get_pixel(i, j)
				if c.g > 0.0:
					low = minf(low, c.r)
					high = maxf(high, c.r)
				elif Vector2(i - col, j - row).length() <= rock.z * flow.cells_per_m:
					inside.append(c.r)
		for level in inside:
			worst = maxf(worst, maxf(low - level, level - high))
	check(worst < 0.05, "water inside the boulders meets the river around them")


## RMS height left after removing the best-fitting plane from a window.
func _roughness(levels: PackedFloat32Array, half: int) -> float:
	var side := 2 * half + 1
	var mean := 0.0
	var tilt := Vector2.ZERO
	var spread := 0.0
	for k in levels.size():
		var at := Vector2(k % side - half, k / side - half)
		mean += levels[k] / levels.size()
		tilt += at * levels[k]
		spread += at.x * at.x
	tilt /= spread
	var sum := 0.0
	for k in levels.size():
		var at := Vector2(k % side - half, k / side - half)
		sum += pow(levels[k] - mean - tilt.dot(at), 2)
	return sqrt(sum / levels.size())


func _test_river_profile(race: Rapids) -> void:
	var flow := race.flow
	var largest_step := 0.0
	var previous := race.height(0, 0)
	for j in range(1, 15 * flow.cells_per_m + 1):
		var z := -float(j) / flow.cells_per_m
		var level := race.height(0, z)
		largest_step = maxf(largest_step, level - previous)
		previous = level
	check(largest_step < 0.05, "no hydraulic jump in the open launch pool")
	# Measure the drawn water, averaged across the paddling lanes.
	var heights := PackedFloat32Array()
	for d in range(0, int(Rapids.LENGTH) + 1, 5):
		var sum := 0.0
		for x in range(-3, 4):
			sum += race.height(x, -d) / 7.0
		heights.append(sum)
	var least := INF
	for i in range(6, heights.size()):
		least = minf(least, heights[i - 6] - heights[i])
	print("        falls %.1f m, at least %.2f m in every thirty" % [heights[0] - heights[-1], least])
	check(heights[0] - heights[-1] > 40.0, "the river falls over 40 metres from start to finish")
	check(least > 0.5, "every thirty-metre reach descends")
	var widest := 0.0
	for d in int(Rapids.LENGTH):
		widest = maxf(widest, 2.0 * flow.half_width(d))
	check(widest < 25.0, "the canyon stays narrow")
	var still := 0.0
	var swing := 0.0
	var now := race.clock
	for d in range(0, 400, 2):
		race.clock = 0.0
		var before := race.height(0, -d)
		race.clock = 0.7
		var moved := absf(race.height(0, -d) - before)
		if d <= 12:
			still = maxf(still, moved)
		else:
			swing = maxf(swing, moved)
	race.clock = now
	check(still == 0.0 and swing > 0.25, "rapids heave below a smooth launch")
	var canyon: Canyon = race.get_parent().find_children("*", "Node3D", false, false).filter(func(n): return n is Canyon).front()
	var gap := 0.0
	for d in range(0, 200, 7):
		for side: float in [-1, 1]:
			var bank := canyon._land.transform * canyon._bank(d, side, 0.0)
			var edge := canyon.course_transform(side * flow.half_width(d), -d).origin
			gap = maxf(gap, Vector2(bank.x - edge.x, bank.z - edge.z).length())
	check(gap < 0.05, "the water meets the canyon walls around every bend")

	# A wave can rise as a fast current slows. Across a whole reach, the
	# flow-weighted total head (elevation plus kinetic head) should fall.
	var heads := PackedFloat32Array()
	var levels := PackedFloat32Array()
	var worst_gain := -INF
	var largest_rise := 0.0
	var span := 2 * flow.cells_per_m
	var reach := 10 * flow.cells_per_m
	for j in flow.field.get_height():
		var flux := 0.0
		var energy_flux := 0.0
		var surface := 0.0
		var wet := 0
		for i in flow.field.get_width():
			var c := flow.field.get_pixel(i, j)
			if c.g <= 0.0:
				continue
			surface += c.r
			wet += 1
			var discharge := c.g * c.a
			flux += discharge
			energy_flux += discharge * (c.r + (c.b * c.b + c.a * c.a) / (2.0 * 9.81))
		var fall := (flow.level(0) - flow.level(float(j) / flow.cells_per_m)) / RiverFlow.SURFACE_SCALE
		var head := energy_flux / flux - fall
		heads.append(head)
		levels.append((surface / wet - fall) * RiverFlow.SURFACE_SCALE)
		if j >= span:
			largest_rise = maxf(largest_rise, levels[j] - levels[j - span])
		if j >= reach:
			worst_gain = maxf(worst_gain, head - heads[j - reach])
	check(largest_rise < 0.3, "no channel-wide step over 30 cm in two metres")
	check(worst_gain < 0.0, "the river loses energy over every ten-metre reach")


func _test_equipment(game: Game) -> void:
	var r := game.rider
	for gear in Rider.LABELS.size():
		game.hud.choose_gear("free")
		game.hud._gear_row.get_child(gear).pressed.emit()
		check(game.mode == "free" and r.gear == gear and game.water_speed == Rider.SPEED[gear],
			"free ride starts with " + Rider.LABELS[gear])
		var stable := true
		var widest := 0.0
		for style in [0, 2, 1, 3]:
			game.water_style = style as Water.Style
			game._apply_water_style(false)
			# Start with a sustained turn to the ramp lane, then alternate
			# shorter cuts and loaded jumps while swapping water styles.
			for i in (210 if style == 0 else 90):
				r.steer = 1.0 if style in [0, 1] else -1.0
				r.grab_in = style != 0 and i < 30
				r.crouch_in = style != 0 and i > 38 and i < 60
				game.waves.advance(DT)
				r.step(DT)
				r.model.pose(r, DT)
				widest = maxf(widest, absf(r.pos.x))
				stable = stable and r.pos.is_finite() and r.handle_point().is_finite()
				if gear == Rider.Gear.TUBE:
					stable = stable and not r.tricking and r.handle_point().is_equal_approx(
						r.model._boards[0].transform * TowGear.HITCH)
			check(r.model._boards.size() == (2 if gear == Rider.Gear.SKIS else 1),
				"gear retained in " + Water.LABELS[style])
		check(widest > 7.0, "can reach ramp lane on " + Rider.LABELS[gear])
		check(stable, "stays attached on " + Rider.LABELS[gear])
		game._start_ride("practice", gear)
		check(r.gear == gear and game.mode == "practice", "practice accepts " + Rider.LABELS[gear])
	game._start_ride("slalom", Rider.Gear.SLALOM)
	check(r.gear == Rider.Gear.SLALOM and game.course.mode == "slalom", "single ski on buoy course")
	game.water_style = Water.Style.CARTOON
	game._apply_water_style(false)
	game._to_menu()


func _test_water_styles(game: Game) -> void:
	print("Water styles")
	var position := game.rider.pos
	var steps := game.waves.steps
	var surface := game.surface(3.5, 18.0)
	var ramp := game.course._ramp_node()
	game.course._add("ramp", 7.4, 0.0, ramp)
	var height := game.course.ramp_height(7.4, 0.0)
	for style in Water.LABELS.size():
		game.water_style = style as Water.Style
		game._apply_water_style()
		game._style_tween.custom_step(0.24)
		var blend := game._style_weights
		check(is_equal_approx(blend.dot(Vector4.ONE), 1.0), "transition weights sum to one")
		game._style_tween.custom_step(0.5)
		var selected := true
		for group in game.hud._water_groups:
			selected = selected and group.get_buttons()[style].button_pressed
		check(selected and game._style_weights[style] == 1.0, "both selectors match " + Water.LABELS[style])
		var alpine := style == Water.Style.REALISTIC
		var showing := game.scenery._alpine != null and game.scenery._alpine.visible
		check(showing == alpine and game.scenery._drawn.visible != alpine, "scenery matches " + Water.LABELS[style])
		check(game.rider.model.realistic == alpine and game.boat._original.visible != alpine
			and game.boat._body.visible, "rider and boat match " + Water.LABELS[style])
		check(ramp.get_node("Deck" if alpine else "Painted").visible
			and game.course.ramp_height(7.4, 0.0) == height, "ramp changes style in place")
		if alpine:
			var next := game.course._ramp_node()
			check(next.get_node("Deck").mesh == ramp.get_node("Deck").mesh, "new ramps share the detailed deck")
			next.free()
	check(game.water._reflection.render_target_update_mode == SubViewport.UPDATE_DISABLED, "mirror disabled after leaving Realistic")
	check(game.waves.steps == steps and game.surface(3.5, 18.0) == surface and game.rider.pos == position, "style leaves the ride intact")
	game.water_style = Water.Style.REALISTIC
	game._apply_water_style(false)
	_test_athlete(game)
	game.water_style = Water.Style.CARTOON
	game._apply_water_style(false)


func _test_athlete(game: Game) -> void:
	var r := game.rider
	for mode: String in ["slalom", "wake"]:
		game._start_ride(mode)
		var athlete := r.model.athlete
		var rig := athlete.skeleton
		var stable := true
		var attached := true
		var held := true
		check(r.model._boards.size() == (2 if r.skis else 1), "bindings match " + mode)
		for frame in 120:
			r.state = Rider.State.RIDING if frame < 60 else Rider.State.FLYING
			r.crouch = frame / 120.0
			r.edge = sin(frame * 0.13)
			r.heading = r.edge * 1.1
			r.grab_in = frame >= 85
			if frame >= 60:
				r.spin = (frame - 60) * TAU / 60
				r.flip = -r.spin
			r.model.pose(r, DT)
			for i in rig.get_bone_count():
				var bone := rig.get_bone_global_pose(i)
				stable = stable and bone.is_finite() and absf(bone.basis.determinant() - 1.0) < 0.001
			for i in 2:
				var suffix := "_l" if i == 0 else "_r"
				var board := r.model._boards[i if r.skis else 0]
				var foot := rig.get_bone_global_pose(rig.find_bone("foot" + suffix)).origin
				var offset := board.transform.affine_inverse() * foot
				var target := Vector3(0, 0.1, 0) if r.skis else Vector3(0, 0.105, 0.27 if i == 0 else -0.27)
				attached = attached and offset.distance_to(target) < 0.001
			var left := rig.get_bone_global_pose(rig.find_bone("hand_l")).origin
			var right := rig.get_bone_global_pose(rig.find_bone("hand_r")).origin
			var bar := athlete._bar.position
			held = held and absf(minf(left.distance_to(bar), right.distance_to(bar)) - 0.12) < 0.001
		check(stable and attached and held, mode + " rig stays finite, planted and holding the bar through turns and tricks")
		r.state = Rider.State.FALLEN
		r.model.pose(r, DT)
		check(athlete._bar.position.distance_to(r.loose_handle()) < 0.001, "handle releases after a fall")
	r.grab_in = false
	game._start_ride("wake")


func _crest(w: WaveField, z: float) -> Vector2:
	var top := Vector2(0, -9)
	for i in 100:
		var x := i * 0.1
		if x > 1.5 and w.height(x, z) > top.y:
			top = Vector2(x, w.height(x, z))
	return top


func _test_waves() -> void:
	print("Wave solver")
	var w := WaveField.new()
	w.configure(10.0, Game.WAKE_BOARD)
	var t := Time.get_ticks_usec()
	w.warm_up(120)
	print("        %.2f ms per full solver step" % ((Time.get_ticks_usec() - t) / 120000.0))
	var near := _crest(w, 10.0)
	var far := _crest(w, 18.0)
	print("        crest 10 m back %s, 18 m back %s (x, height)" % [near, far])
	check(far.y > 0.9 and far.y < 1.4, "wake crest is big but rideable at rope length")
	check(far.x > near.x + 0.8, "wake spreads in a V behind the boat")
	var skew := 0.0
	for i in 100:
		skew = maxf(skew, absf(w.height(i * 0.15, 18.0) - w.height(-i * 0.15, 18.0)))
	check(skew < 0.03, "wake is symmetric (max skew %.3f)" % skew)
	w.warm_up(2000)
	check(absf(_crest(w, 18.0).y - far.y) < 0.05, "wake is steady after 2000 more steps")
	for speed: float in [13.0, 16.0]:
		w.configure(speed, Game.WAKE_SKI)
		w.reset()
		w.warm_up(120)
		var x := _crest(w, 18.0).x
		var col := roundi((x - WaveField.X0) / WaveField.DX)
		var row := roundi((18.0 - WaveField.Z0) / WaveField.DX)
		check(w._peek(w.cur_foam, col, row) > 0.04, "ski crest leaves foam at %d m/s" % speed)
	# A splash in open water must ripple outwards and die away
	w.configure(10.0, 0.0)
	w.reset()
	w.push(0, 0, 3.0, 1.0)
	w.warm_up(16)
	var peak := 0.0
	var total := 0.0
	for v in w.cur:
		for k in 4:
			peak = maxf(peak, absf(v[k]))
			total += v[k]
	check(peak > 0.02 and peak < 1.0, "splash makes ripples (peak %.2f m)" % peak)
	check(absf(total) * 0.25 < 0.6, "splash conserves volume (net %.2f m3)" % (total * 0.25))
	w.warm_up(100)
	peak = 0.0
	for v in w.cur:
		peak = maxf(peak, absf(v.x) + absf(v.y) + absf(v.z) + absf(v.w))
	check(peak < 0.01, "ripples leave the window without reflecting")


func _test_wakeboard(game: Game) -> void:
	print("Wakeboard, 120 s with bot")
	game._start_ride("wake")
	game.waves.reset()
	game.waves.warm_up(90)
	game.phase = Game.Phase.PLAYING
	var stats := {"landed": 0, "falls": 0, "air": 0.0, "peak": 0.0, "crossed": 0}
	var reasons := {}
	var on_land := func(i: Dictionary) -> void:
		stats.landed += 1
		stats.air = maxf(stats.air, i.air)
		stats.peak = maxf(stats.peak, i.peak)
		stats.crossed += int(i.crossed)
	var on_fall := func(r: String) -> void:
		stats.falls += 1
		reasons[r] = reasons.get(r, 0) + 1
	game.rider.landed.connect(on_land)
	game.rider.wiped_out.connect(on_fall)
	var widest := 0.0
	var fastest := 0.0
	var stretch := 0.0
	var finite := true
	for n in 60 * 118:
		_tick(game, "wake")
		var r := game.rider
		finite = finite and r.pos.is_finite() and r.vel.is_finite()
		if r.state != Rider.State.FALLEN:
			widest = maxf(widest, absf(r.pos.x))
			fastest = maxf(fastest, absf(r.vel.x))
			stretch = maxf(stretch, r.anchor.distance_to(r.pos + Vector3.UP) - r.rope_length)
	print("        ", stats, " ", reasons, " score ", game.score)
	print("        widest %.1f m, fastest cut %.1f m/s, rope stretch %.2f m" % [widest, fastest, stretch])
	check(finite, "state stays finite")
	check(widest > 7.5 and widest < 16.0, "rider can cut out wide of the wake")
	check(stats.landed >= 12, "jumps get landed")
	check(stats.crossed >= 4, "wake-to-wake jumps are possible")
	check(stats.air > 0.9 and stats.air < 2.8, "air time is fun, not orbital (%.2f s)" % stats.air)
	check(stretch < 1.2, "rope holds")
	check(game.score > 1500, "tricks score")
	game.rider.landed.disconnect(on_land)
	game.rider.wiped_out.disconnect(on_fall)


func _test_practice(game: Game) -> void:
	print("Practice, both gears")
	seed(7)
	var board := 0.0
	var ski := 0.0
	for skis in [false, true]:
		game._start_ride("practice", Rider.Gear.SKIS if skis else Rider.Gear.BOARD)
		game.waves.reset()
		game.waves.warm_up(90)
		game.phase = Game.Phase.PLAYING
		var crest := _crest(game.waves, 18.0)
		if skis:
			ski = crest.y
		else:
			board = crest.y
		check(game.rider.skis == skis, "practice rides %s" % ("water skis" if skis else "a wakeboard"))
		check(absf(game.water_speed - (13.0 if skis else 10.0)) < 0.01, "practice boat speed matches the gear")
		check(game.time_left == Game.WAKE_TIME, "practice has no clock")
		check(game.mode == "practice", "practice stays in practice")
		var landed := {"n": 0}
		var on_land := func(_i: Dictionary) -> void: landed.n += 1
		game.rider.landed.connect(on_land)
		var n := 0
		var finite := true
		while game.phase == Game.Phase.PLAYING and n < 60 * 60:
			_tick(game, "practice")
			finite = finite and game.rider.pos.is_finite() and game.rider.vel.is_finite()
			n += 1
		game.rider.landed.disconnect(on_land)
		check(finite, "practice %s stays finite" % ("ski" if skis else "board"))
		check(landed.n >= 5, "practice %s lands its jumps (%d)" % [("ski" if skis else "board"), landed.n])
	check(board > 1.0, "practice board wake is the big one (%.2f m)" % board)
	check(ski > 0.35, "practice ski wake is the smaller one (%.2f m)" % ski)
	check(board > ski * 1.8, "the gear choice changes the water")
	game._start_ride("wake")
	check(not game.rider.skis and game.water_speed == 10.0 and game.waves.crest_scale > 1.0,
		"leaving ski practice restores the wakeboard wake")


func _test_slalom(game: Game, gear: Rider.Gear) -> void:
	print("Slalom with bot on ", Rider.LABELS[gear])
	seed(7)
	game._start_ride("slalom", gear)
	game.clock = 0.0
	game.travel = 0.0
	game.waves.reset()
	game.waves.warm_up(90)
	game.phase = Game.Phase.PLAYING
	var n := 0
	while game.phase == Game.Phase.PLAYING and n < 60 * 200:
		_tick(game, "slalom")
		n += 1
	print("        %d buoys, %d passes, %d lives left after %.0f s" % [game.buoys, game.level, game.lives, n * DT])
	check(game.buoys >= 18, "at least three passes can be cleared")


func _test_kicker(game: Game) -> void:
	print("Kicker ramp, 40 different water states")
	game.bot_override = true
	var jumps: Array[Dictionary] = []
	var on_land := func(i: Dictionary) -> void:
		if i.ramp:
			jumps.append(i)
	game.rider.landed.connect(on_land)
	for run in 40:
		game._start_ride("wake")
		game.phase = Game.Phase.PLAYING
		game.bot = RampBot.new()
		game.clock = run * TAU / 4.0
		game.course._add("ramp", 7.4, -60.0, Node3D.new())
		for n in 60 * 10:
			game._physics_process(DT)
	game.rider.landed.disconnect(on_land)
	check(jumps.size() == 40, "every launch off the kicker is landed (%d/40)" % jumps.size())
	var sane := jumps.all(func(i: Dictionary) -> bool: return i.air > 0.8 and i.air < 2.6)
	check(sane, "kicker air time is sensible")


func _test_failures(game: Game) -> void:
	print("Wipeout and respawn")
	game._start_ride("wake")
	game.phase = Game.Phase.PLAYING
	game.bot_override = false
	game.rider.wipe_out("TEST")
	for n in 60 * 4:
		game.rider.steer = 0.0
		game._physics_process(DT)
	check(game.rider.state == Rider.State.RIDING, "rider is back up after a fall")
	check(absf(game.rider.pos.x) < 2.0, "rider restarts behind the boat")


func _tick(game: Game, mode: String) -> void:
	game.bot_override = true
	game._physics_process(DT)
	assert(game.mode == mode)
