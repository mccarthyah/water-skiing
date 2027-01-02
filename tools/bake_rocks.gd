extends SceneTree
## Bake the canyon's rock shapes and stone texture into assets/. Run
## godot --headless --path . --script res://tools/bake_rocks.gd

const SHAPES := 4
const TEXELS := 256

var _noise := FastNoiseLite.new()
var _planes: Array[Plane] = []
var _bedding := Vector3.UP


func _initialize() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 73
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.fractal_octaves = 4
	_noise.frequency = 1.0
	# Items 0-3 are the shapes up close, 4-7 and 8-11 coarser copies.
	var library := MeshLibrary.new()
	for i in SHAPES:
		_fracture(rng, i)
		for detail in 3:
			var id := detail * SHAPES + i
			library.create_item(id)
			library.set_item_mesh(id, _rock(2 - detail))
	var failed := ResourceSaver.save(library, "res://assets/rocks.res", ResourceSaver.FLAG_COMPRESS)
	failed = maxi(failed, ResourceSaver.save(_stone(), "res://assets/stone.res", ResourceSaver.FLAG_COMPRESS))
	quit(failed)


## Choose the joints that split this block from the cliff. Two near-parallel
## bedding faces and a few steep ones make a slab rather than a ball.
func _fracture(rng: RandomNumberGenerator, seed_offset: int) -> void:
	_noise.seed = 90 + seed_offset
	_planes.clear()
	_bedding = Vector3(rng.randf_range(-0.25, 0.25), 1, rng.randf_range(-0.25, 0.25)).normalized()
	_planes.append(Plane(_bedding, rng.randf_range(0.6, 0.78)))
	_planes.append(Plane(-_bedding, 0.8))
	var turn := rng.randf() * TAU
	for i in 5:
		turn += TAU / 5.0 + rng.randf_range(-0.35, 0.35)
		_planes.append(Plane(Vector3(cos(turn), rng.randf_range(-0.12, 0.35), sin(turn)).normalized(), rng.randf_range(0.7, 0.95)))
	for i in 5:
		# Smaller chips off the corners.
		var chip := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.2, 1), rng.randf_range(-1, 1)).normalized()
		_planes.append(Plane(chip, rng.randf_range(0.82, 0.98)))


## Distance to the surface along a direction from the middle of the block.
func _radius(dir: Vector3) -> float:
	# A smooth minimum over the joints wears the edges round.
	var sum := 0.0
	for plane in _planes:
		var facing := dir.dot(plane.normal)
		if facing > 0.02:
			sum += pow(facing / plane.d, 14.0)
	var r := pow(sum, -1.0 / 14.0)
	var p := dir * r
	r *= 1.0 + 0.12 * _noise.get_noise_3dv(p * 0.9) + 0.05 * _noise.get_noise_3dv(p * 3.1)
	# Softer beds weather back and leave ledges on the steep faces.
	var layer := p.dot(_bedding) * 3.4 + 0.5 * _noise.get_noise_3dv(p * 0.6)
	var steep := 1.0 - absf(dir.dot(_bedding))
	r -= 0.075 * steep * smoothstep(0.55, 0.9, absf(fposmod(layer, 1.0) - 0.5) * 2.0)
	return r


func _surface(dir: Vector3) -> Vector3:
	return dir.normalized() * _radius(dir.normalized())


func _rock(splits: int) -> ArrayMesh:
	var points: Array[Vector3] = []
	var faces: Array[Vector3i] = []
	_ball(splits, points, faces)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for dir in points:
		# Normals come from the full shape, so coarse copies are lit the same.
		var side := dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).normalized()
		var other := dir.cross(side)
		var step := 0.09
		var a := _surface(dir + side * step) - _surface(dir - side * step)
		var b := _surface(dir + other * step) - _surface(dir - other * step)
		var n := a.cross(b).normalized()
		vertices.append(_surface(dir))
		normals.append(n if n.dot(dir) > 0.0 else -n)
	for f in faces:
		# Godot's front faces wind clockwise.
		var out := (vertices[f.y] - vertices[f.x]).cross(vertices[f.z] - vertices[f.x]).dot(points[f.x])
		indices.append_array([f.x, f.z, f.y] if out > 0.0 else [f.x, f.y, f.z])
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Icosahedron with each face split into four, sharing vertices.
func _ball(splits: int, points: Array[Vector3], faces: Array[Vector3i]) -> void:
	var g := (1.0 + sqrt(5.0)) * 0.5
	for a: float in [-1, 1]:
		for b: float in [-g, g]:
			for p in [Vector3(a, b, 0), Vector3(0, a, b), Vector3(b, 0, a)]:
				points.append(p.normalized())
	for i in 12:
		for j in range(i + 1, 12):
			for k in range(j + 1, 12):
				if points[i].dot(points[j]) > 0.4 and points[j].dot(points[k]) > 0.4 and points[i].dot(points[k]) > 0.4:
					faces.append(Vector3i(i, j, k))
	for split in splits:
		var middles := {}
		var finer: Array[Vector3i] = []
		for f in faces:
			var m := []
			for edge: Vector2i in [Vector2i(f.x, f.y), Vector2i(f.y, f.z), Vector2i(f.z, f.x)]:
				var key := Vector2i(mini(edge.x, edge.y), maxi(edge.x, edge.y))
				if not middles.has(key):
					middles[key] = points.size()
					points.append((points[edge.x] + points[edge.y]).normalized())
				m.append(middles[key])
			finer.append_array([Vector3i(f.x, m[0], m[2]), Vector3i(m[0], f.y, m[1]), Vector3i(m[2], m[1], f.z), Vector3i(m[0], m[1], m[2])])
		faces.assign(finer)


## Seamless stone. Red and green hold the slope, blue the height and alpha
## the broad stains and lichen.
func _stone() -> ImageTexture:
	var grain := FastNoiseLite.new()
	grain.seed = 8
	grain.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	grain.fractal_octaves = 6
	grain.fractal_gain = 0.62
	grain.frequency = 0.016
	var rough := grain.get_seamless_image(TEXELS, TEXELS)
	grain.seed = 21
	grain.fractal_octaves = 4
	grain.frequency = 0.012
	var stains := grain.get_seamless_image(TEXELS, TEXELS)
	var joints := FastNoiseLite.new()
	joints.seed = 5
	joints.noise_type = FastNoiseLite.TYPE_CELLULAR
	joints.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	joints.fractal_type = FastNoiseLite.FRACTAL_NONE
	joints.frequency = 0.021
	joints.domain_warp_enabled = true
	joints.domain_warp_amplitude = 26.0
	joints.domain_warp_frequency = 0.02
	var cells := joints.get_seamless_image(TEXELS, TEXELS)
	var height := PackedFloat32Array()
	for y in TEXELS:
		for x in TEXELS:
			var crack := 1.0 - smoothstep(0.0, 0.09, cells.get_pixel(x, y).r)
			height.append(clampf(rough.get_pixel(x, y).r * 0.9 + 0.08 - 0.32 * crack, 0, 1))
	var img := Image.create(TEXELS, TEXELS, false, Image.FORMAT_RGBA8)
	for y in TEXELS:
		for x in TEXELS:
			var dx := height[y * TEXELS + (x + 1) % TEXELS] - height[y * TEXELS + posmod(x - 1, TEXELS)]
			var dy := height[((y + 1) % TEXELS) * TEXELS + x] - height[posmod(y - 1, TEXELS) * TEXELS + x]
			img.set_pixel(x, y, Color(clampf(0.5 - dx * 2.6, 0, 1), clampf(0.5 - dy * 2.6, 0, 1), height[y * TEXELS + x], stains.get_pixel(x, y).r))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
