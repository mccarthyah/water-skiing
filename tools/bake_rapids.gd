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
	data.grade = 0.068
	data.rocks = _rocks()
	var bed := _riverbed(data.rocks)
	var input := FileAccess.open("res://build/bed.txt", FileAccess.WRITE)
	input.store_line("%d %d %f %f" % [WIDTH, ROWS, 1.0 / SCALE, data.grade])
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
	# Staggered clusters along the edges of the paddling line. Keep the
	# original seeded rocks in place. Each row covers one leg of the race.
	rocks.append_array(PackedVector3Array([
		Vector3(-6.6, 20, 1.35), Vector3(5.1, 24, 1.25), Vector3(9.9, 32.4, 1.5),
		Vector3(4.6, 54, 1.6), Vector3(9.3, 58, 1.25), Vector3(2.4, 65, 1.85), Vector3(-8.8, 69, 1.25),
		Vector3(3.9, 94, 1.4), Vector3(7.8, 100, 1.85), Vector3(-8.6, 109, 1.25),
		Vector3(-5.7, 132, 1.45), Vector3(10.1, 134, 1.25), Vector3(0, 149, 1.45), Vector3(10.9, 152, 1.8),
		Vector3(8.9, 179, 1.55), Vector3(-6.4, 187, 1.25),
		Vector3(2.6, 207, 1.4), Vector3(-9.8, 212, 1.8), Vector3(3.6, 215, 1.65), Vector3(0.1, 223, 1.25),
		Vector3(-8.2, 255, 1.5), Vector3(8, 263, 1.45), Vector3(-4.8, 266, 1.15),
		Vector3(8.4, 291, 1.7), Vector3(-6, 298, 1.4), Vector3(10, 306, 1.2),
		Vector3(-1.4, 330, 1.45), Vector3(9.1, 334, 1.85), Vector3(5.9, 346, 1.25), Vector3(-7.6, 349, 1.45),
		Vector3(-6.5, 376, 1.7), Vector3(9.9, 381, 1.2), Vector3(-3.5, 386, 1.4),
		Vector3(9, 409, 1.8), Vector3(-1.9, 411, 1.2), Vector3(8, 418, 1.45), Vector3(6.6, 427, 1.2),
		Vector3(-9.1, 454, 1.45), Vector3(6.7, 460, 1.65), Vector3(-10.9, 467, 1.25),
		Vector3(-9.7, 494, 1.85), Vector3(-5.8, 502, 1.3), Vector3(7.9, 504, 1.4),
		Vector3(7.1, 532, 1.65), Vector3(-6.2, 535, 1.4), Vector3(-8.4, 542, 1.25), Vector3(2.3, 551, 1.5),
		Vector3(-7.4, 581, 1.2), Vector3(5.9, 589, 1.65),
		Vector3(5, 609, 1.25), Vector3(-6.7, 611, 1.85), Vector3(-2.9, 619, 1.35), Vector3(13.7, 623.1, 1.45), Vector3(-0.1, 628, 1.25),
		Vector3(10.3, 652, 1.35), Vector3(7.8, 665, 1.6), Vector3(-4.8, 670, 1.15),
		Vector3(-10.6, 692, 1.65), Vector3(5.4, 695, 1.3), Vector3(-4.9, 701, 1.5), Vector3(9.3, 705, 1.85),
	]))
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
			# Keep the bed rough in the deep reaches between shoals too. Slow
			# water over a smooth bed settles into flat, glassy shelves.
			var rough := 0.65 * lerpf(0.7, 1.0, shoal) * ledge
			var relief := shelf + 0.39 * bar + rough + 0.25 * (shoal - 0.6)
			bed[j * WIDTH + i] = -1.55 + entry * relief
	# Short, angled rock shelves lift the flow into wave trains between
	# clusters. Leave breaks along the course for quieter recovery pools.
	for sill in [
		Vector3(-2, 65, -0.34), Vector3(5, 146, 0.42),
		Vector3(-4, 213, -0.23), Vector3(1, 345, 0.5),
		Vector3(3, 415, -0.39), Vector3(-2, 542, 0.26),
		Vector3(2, 617, -0.45), Vector3(4, 665, 0.3),
	]:
		_raise_sill(bed, sill.x, sill.y, sill.z)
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


func _raise_sill(bed: PackedFloat32Array, x: float, d: float, skew: float) -> void:
	for j in range(int((d - 7) * SCALE), int((d + 7) * SCALE) + 1):
		for i in WIDTH:
			var across := float(i - WIDTH / 2) / SCALE - x
			var along := float(j) / SCALE - d - skew * across
			var span := 1.0 - smoothstep(2.0, 8.0, absf(across))
			var ridge := 1.0 - smoothstep(0.0, 2.6 if along < 0 else 1.3, absf(along))
			var k := j * WIDTH + i
			bed[k] = minf(-0.25, bed[k] + 0.3 * span * ridge)
