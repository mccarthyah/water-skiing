extends SceneTree
## Compile tools/river_flow.cpp into build/river_flow, then run
## godot --headless --path . --script res://tools/bake_rapids.gd

const Flow := preload("res://scripts/river_flow.gd")
const SCALE := 2
const WIDTH := 24 * SCALE + 1
const SOLVED := int(Rapids.LENGTH) + 24 # carry the waves past the banner
const ROWS := SOLVED * SCALE + 1
const POOL_GRADE := 0.03 # gentlest displayed fall per metre
const RAMP := 17.0 # half the length of each drop


func _initialize() -> void:
	var data := Flow.new()
	data.cells_per_m = SCALE
	_channel(data)
	data.rocks = _rocks(data)
	var bed := _riverbed(data)
	var input := FileAccess.open("res://build/bed.txt", FileAccess.WRITE)
	input.store_line("%d %d %f" % [WIDTH, ROWS, 1.0 / SCALE])
	# The solver works at full scale. Waves and falls shrink together on screen.
	for y in ROWS:
		var d := float(y) / SCALE
		input.store_line("%f" % (_grade(d) / Flow.SURFACE_SCALE))
	for y in ROWS:
		var line := PackedStringArray()
		for x in WIDTH:
			line.append(str(bed[y * WIDTH + x]))
		input.store_line(" ".join(line))
	input.close()
	var path := ProjectSettings.globalize_path("res://build/")
	var exe := "river_flow.exe" if OS.get_name() == "Windows" else "river_flow"
	var output := []
	var code := OS.execute(path + exe, [path + "bed.txt", path + "flow.bin"], output, true)
	if code != 0:
		printerr("Flow bake failed (", code, ") ", output)
		quit(1)
		return
	var result := FileAccess.open("res://build/flow.bin", FileAccess.READ)
	if not result or result.get_length() != WIDTH * ROWS * 20:
		printerr("Unexpected flow map size")
		quit(1)
		return
	data.field = Image.create_from_data(WIDTH, ROWS, false, Image.FORMAT_RGBAF, result.get_buffer(WIDTH * ROWS * 16))
	data.field.convert(Image.FORMAT_RGBAH)
	data.foam = Image.create_from_data(WIDTH, ROWS, false, Image.FORMAT_RF, result.get_buffer(WIDTH * ROWS * 4))
	data.foam.convert(Image.FORMAT_R8)
	quit(ResourceSaver.save(data, "res://assets/rapids.res", ResourceSaver.FLAG_COMPRESS))


## Strength of the drop at a point: 1 in the middle of a ramp, 0 in a pool.
## One ramp leads into each gate, with a clear pool before the banner.
func _drop(d: float) -> float:
	var leg := floorf(d / Rapids.SPACING)
	if leg < 0 or leg >= Rapids.LANES.size():
		return 0.0
	var half := RAMP
	var middle := leg * Rapids.SPACING + 23.0
	if leg == 0:
		# Leave the launch pool clear, with a shorter first drop below it.
		half = 11.0
		middle = 29.0
	var along := (d - middle) / half
	return pow(cos(along * PI / 2), 2) if absf(along) < 1.0 else 0.0


## Displayed fall per metre. The river never runs level before the finish.
func _grade(d: float) -> float:
	var size := 0.105 + 0.03 * sin(floorf(d / Rapids.SPACING) * 2.1)
	return POOL_GRADE * (1.0 - smoothstep(Rapids.LENGTH, SOLVED + 20.0, d)) + size * _drop(d)


func _channel(data: Resource) -> void:
	var levels := PackedFloat32Array()
	var widths := PackedFloat32Array()
	var level := 0.0
	for i in 1100:
		var d := float(i + Flow.FIRST)
		levels.append(level)
		for part in 4:
			level -= 0.25 * _grade(d + (part + 0.5) * 0.25)
		# Pinch the canyon at each drop.
		widths.append(9.7 + 1.2 * sin(d / 37.0) + 0.6 * sin(d / 17.0 + 1.0) - 1.3 * _drop(d))
	for i in levels.size():
		levels[i] -= level
	data.levels = levels
	data.widths = widths


## Centre of the paddling line, the same curve that Rapids.auto_steer follows.
func _line(d: float) -> float:
	var leg := clampf(d / Rapids.SPACING - 1.0, 0.0, Rapids.LANES.size() - 1.001)
	return lerpf(Rapids.LANES[int(leg)], Rapids.LANES[int(leg) + 1], smoothstep(0.0, 1.0, leg - int(leg)))


## Scatter boulders over each drop and its run-out. Leave the paddling line
## open, and gaps between boulders so they cannot dam the narrow channel.
func _rocks(data: Resource) -> PackedVector3Array:
	var rocks := PackedVector3Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 493
	for leg in Rapids.LANES.size():
		var placed := 0
		for attempt in 900:
			if placed == 11:
				break
			var d := leg * Rapids.SPACING + rng.randf_range(8.0, 48.0)
			var r := rng.randf_range(0.8, 1.6)
			var x: float = rng.randf_range(-1.0, 1.0) * (data.half_width(d) + 0.3)
			var clear := absf(x - _line(d)) > r + 2.1 and d < Rapids.LENGTH - 8.0
			for gate in Rapids.LANES.size():
				for side: float in [-1, 1]:
					var post := Vector2(Rapids.LANES[gate] + side * (Rapids.GATE_RADIUS + 0.4), (gate + 1) * Rapids.SPACING)
					clear = clear and post.distance_to(Vector2(x, d)) > r + 0.9
			var blocked := 2.0 * r
			for other in rocks:
				clear = clear and Vector2(other.x, other.y).distance_to(Vector2(x, d)) > r + other.z + 1.3
				if absf(other.y - d) < r + other.z + 1.0:
					blocked += 2.0 * other.z
			clear = clear and blocked < 0.55 * data.half_width(d)
			if clear:
				rocks.append(Vector3(x, d, r))
				placed += 1
	# Keep the launch pool calm, without a bow wave across it.
	var kept := PackedVector3Array()
	for rock in rocks:
		if rock.y > 22.0:
			kept.append(rock)
	return kept


func _riverbed(data: Resource) -> PackedFloat32Array:
	var bed := PackedFloat32Array()
	bed.resize(WIDTH * ROWS)
	var noise := FastNoiseLite.new()
	noise.seed = 314
	noise.frequency = 1.0
	noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	for j in ROWS:
		var d := float(j) / SCALE
		var entry := smoothstep(13.0, 27.0, d)
		var wide: float = data.half_width(d)
		var channel := 2.0 * sin(0.052 * d)
		for i in WIDTH:
			var x := float(i - WIDTH / 2) / SCALE
			# Gravel bars, a winding deeper channel, shallow margins, ledges
			# and cobbles. No waves are prescribed on the surface. Slow water over
			# a smooth bed turns glassy, so the pools have a rough bed too.
			var shelf := 0.45 * smoothstep(0.55 * wide, wide, absf(x - channel))
			var bar := 0.3 * noise.get_noise_2d(0.078 * x, 0.053 * d)
			var ledge := 0.7 * noise.get_noise_2d(0.2 * x, 0.32 * d)
			var cobble := 0.4 * noise.get_noise_2d(0.42 * x + 50.0, 0.55 * d)
			bed[j * WIDTH + i] = minf(-0.2, -1.3 + entry * (shelf + bar + ledge + cobble))
			if absf(x) > wide:
				bed[j * WIDTH + i] = 1.0 # canyon wall
	for rock: Vector3 in data.rocks:
		var col := WIDTH / 2 + roundi(rock.x * SCALE)
		var row := roundi(rock.y * SCALE)
		var span := ceili(2.0 * rock.z * SCALE)
		for j in range(maxi(row - span, 0), mini(row + span + 1, ROWS)):
			for i in range(maxi(col - span, 0), mini(col + span + 1, WIDTH)):
				var r := Vector2(i - WIDTH / 2, j).distance_to(Vector2(rock.x, rock.y) * SCALE) / (rock.z * SCALE)
				var k := j * WIDTH + i
				if r <= 1.0:
					bed[k] = 1.0 # impermeable column
				elif bed[k] < 0:
					bed[k] = minf(-0.25, bed[k] + 0.43 * (1.0 - smoothstep(1.0, 1.9, r)))
	return bed
