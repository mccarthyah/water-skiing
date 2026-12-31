extends SceneTree
## Compile tools/river_flow.cpp into build/river_flow, then run
## godot --headless --path . --script res://tools/bake_rapids.gd

const Flow := preload("res://scripts/river_flow.gd")
const SCALE := 2
const WIDTH := 40 * SCALE + 1
const ROWS := int(Rapids.LENGTH * SCALE) + 1


func _initialize() -> void:
	var data := Flow.new()
	data.cells_per_m = SCALE
	data.rocks = _rocks()
	var bed := _riverbed(data.rocks)
	var input := FileAccess.open("res://build/bed.txt", FileAccess.WRITE)
	input.store_line("%d %d %f" % [WIDTH, ROWS, 1.0 / SCALE])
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


func _rocks() -> PackedVector3Array:
	var rocks := PackedVector3Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 481
	for i in Rapids.LANES.size():
		var at := (i + 1) * Rapids.SPACING
		var x: float = Rapids.LANES[i]
		for s: float in [-1, 1]:
			var gap := rng.randf_range(6.4, 8.6)
			rocks.append(Vector3(x + s * gap, at + rng.randf_range(-4, 4), rng.randf_range(1.2, 2.0)))
			rocks.append(Vector3(s * rng.randf_range(11.5, 14), at - rng.randf_range(9, 24), rng.randf_range(1.5, 2.6)))
		if i > 0:
			var line: float = (x + Rapids.LANES[i - 1]) * 0.5
			var offset := rng.randf_range(3.8, 5.8) * (-1 if rng.randf() < 0.5 else 1)
			rocks.append(Vector3(line + offset, at - 20.0, rng.randf_range(1.0, 1.6)))
	return rocks


func _riverbed(rocks: PackedVector3Array) -> PackedFloat32Array:
	var bed := PackedFloat32Array()
	bed.resize(WIDTH * ROWS)
	var noise := FastNoiseLite.new()
	noise.seed = 314
	noise.frequency = 1.0
	noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	for j in ROWS:
		var d := float(j) / SCALE
		var entry := smoothstep(7.0, 24.0, d)
		var shoal := smoothstep(-0.55, 0.75, sin(0.093 * d - 1.0) + 0.57 * sin(0.157 * d))
		var channel := 4.0 * sin(0.052 * d)
		for i in WIDTH:
			var x := float(i - WIDTH / 2) / SCALE
			# Gravel bars, a winding deeper channel, shallow margins and
			# submerged ledges. No waves are prescribed on the surface.
			var shelf := 0.52 * smoothstep(11.0, 21.0, absf(x - channel))
			var bar := noise.get_noise_2d(0.078 * x, 0.053 * d)
			var ledge := noise.get_noise_2d(0.2 * x, 0.32 * d)
			var relief := shelf + 0.39 * bar + 0.51 * shoal * ledge + 0.44 * (shoal - 0.6)
			bed[j * WIDTH + i] = -1.55 + entry * relief
	for rock in rocks:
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
