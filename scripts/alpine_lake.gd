class_name AlpineLake
extends Node3D
## Realistic scenery shares the moving banks and docks' locations with Scenery.
## The distant ridges stay fixed while the near banks recycle with the boat.

var _banks: Array[Node3D] = []
var _rng := RandomNumberGenerator.new()
var _land := ShaderMaterial.new()
var _trees := ShaderMaterial.new()
var _pine := QuadMesh.new()
var _stone := SphereMesh.new()
const BANK_WIDTHS := [0.0, 2.5, 4.5, 7.0, 15.0, 28.0, 52.0, 90.0]


func build(shore: Scenery, noise: Texture2D) -> void:
	prepare(noise)
	for i in Scenery.COUNT:
		var chunk := Node3D.new()
		_banks.append(chunk)
		add_child(chunk)
		_populate(chunk, shore, i)


## Materials, shared shapes and the distant ranges, without any banks.
func prepare(noise: Texture2D) -> void:
	_rng.seed = 349
	_land.shader = preload("res://shaders/bank.gdshader")
	_land.set_shader_parameter("detail", noise)
	_trees.shader = preload("res://shaders/pines.gdshader")
	_trees.set_shader_parameter("branches", _needles())
	_stone.radial_segments = 7
	_stone.rings = 3
	_mountains(noise)


func align_banks(chunks: Array[Node3D]) -> void:
	for i in _banks.size():
		_banks[i].position = chunks[i].position


func _mesh(parent: Node3D, shape: Mesh, material: Material) -> void:
	var node := MeshInstance3D.new()
	node.mesh = shape
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)


func _mountains(noise: Texture2D) -> void:
	# A fan of real terrain, with a low wooded range in front of granite
	# peaks. The two ranges also appear in the mirrored camera.
	var ridges := FastNoiseLite.new()
	ridges.seed = 56
	ridges.frequency = 0.008
	ridges.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	ridges.fractal_octaves = 5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const COLS := 352
	const ROWS := 46
	for row in ROWS:
		var r := 305.0 + row * 10.0
		for col in COLS:
			var a := (col / float(COLS - 1) - 0.5) * 3.8
			var x := sin(a) * r
			var z := -cos(a) * r
			var ridge := ridges.get_noise_2d(x, z * 0.82)
			var summit := 655.0 + sin(a * 9.0) * 29.0 + ridge * 27.0
			var profile := 123.0 + 34.0 * cos(8.0 * a + 2.1) + 18.0 * sin(16.0 * a)
			profile += 61.0 * maxf(0.0, 1.0 - absf(a + 0.23) * 8.0)
			profile -= 36.0 * maxf(0.0, 1.0 - absf(a - 0.5) * 3.0)
			var rock := profile - absf(r - summit) * 0.81 + ridge * 49.0
			var hills := 38.0 + 19.0 * sin(a * 6.0 + 0.2) + 16.0 * ridge
			hills -= 24.0 * maxf(0.0, 1.0 - absf(a - 0.05) * 5.0)
			hills -= absf(r - 437.0 - 25.0 * sin(7.0 * a)) * 0.58
			var y := maxf(rock, hills)
			st.add_vertex(Vector3(x, y, z))
			if row and col:
				var k := row * COLS + col
				for index in [k - COLS - 1, k - COLS, k, k - COLS - 1, k, k - 1]:
					st.add_index(index)
	st.generate_normals()
	var stone := ShaderMaterial.new()
	stone.shader = preload("res://shaders/ranges.gdshader")
	stone.set_shader_parameter("detail", noise)
	_mesh(self, st.commit(), stone)


# Spruce cutouts are drawn once. A single texture holds four crowns with
# irregular branch tips and gaps. The red channel encodes light on each bough.
func _needles() -> ImageTexture:
	var img := Image.create(512, 256, false, Image.FORMAT_RGBA8)
	for variety in 4:
		var x := 128 * variety + 64
		img.fill_rect(Rect2i(x - 2, 7, 5, 249), Color(0.18, 0.5, 0.0))
		var base := _rng.randi_range(205, 226)
		for i in 145:
			var y := lerpf(base, 4.0, i / 144.0) + _rng.randf_range(-2, 2)
			var side := 1 if i % 2 == 0 else -1
			var length := int((3.0 + pow(y / base, 0.77) * 53.0) * _rng.randf_range(0.28, 1.0))
			var slope := _rng.randf_range(0.16, 0.61)
			var light := _rng.randf_range(0.33, 0.98)
			for j in length:
				var t := j / float(length)
				var mid := y + j * (slope + 0.36 * (1.0 - t)) + _rng.randf_range(-2.1, 2.1)
				var h := int((1.2 + 0.21 * length * (1.0 - t)) * _rng.randf_range(0.52, 1.5))
				var pixel := Color(light * (0.7 + t * 0.3), 0.0, 0.0)
				img.fill_rect(Rect2i(x + side * j, int(mid) - h / 2, 2, h + 1), pixel)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _instances(parent: Node3D, mesh: Mesh, material: Material, count: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = count
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return mm


func _populate(chunk: Node3D, shore: Scenery, index: int) -> void:
	var ground := SurfaceTool.new()
	ground.begin(Mesh.PRIMITIVE_TRIANGLES)
	var forest := _instances(chunk, _pine, _trees, 300)
	var stones := _instances(chunk, _stone, _land, 96)
	var z0 := -index * Scenery.CHUNK
	for bank in 2:
		var side := -1.0 if bank == 0 else 1.0
		var cabin := index % 3 == 1 and side == (-1.0 if index % 2 == 0 else 1.0)
		for row in Scenery.SECTIONS:
			var z := -Scenery.CHUNK * 0.5 + row * Scenery.STEP
			for k in BANK_WIDTHS.size() - 1:
				for corner in [0, 1, 2, 0, 2, 3]:
					var zz := z + (Scenery.STEP if corner in [1, 2] else 0.0)
					var d: float = BANK_WIDTHS[k + int(corner >= 2)]
					var y := shore._ground(z0 + zz, d, side)
					var x := shore._bank(z0 + zz, side) + d
					ground.set_color(Color.WHITE)
					ground.set_uv(Vector2(d, z0 + zz))
					ground.add_vertex(Vector3(side * x, y, zz))
		for i in 150:
			var z := _rng.randf_range(-40.0, 40.0)
			var d := _rng.randf_range(5.0, 78.0)
			if cabin and absf(z) < 9.0:
				d += 20.0
			var x := shore._bank(z0 + z, side) + d
			var y := shore._ground(z0 + z, d, side) - 0.6
			var stand := sin((z0 + z) * 0.11 + d * 0.045)
			var h := _rng.randf_range(5.0, 16.5) * (1.0 + 0.22 * stand)
			if i < 25:
				h *= 0.42
			var scale := Vector3(h * _rng.randf_range(0.30, 0.57), h, 1.0)
			var at := Vector3(side * x, y + h * 0.5, z)
			var tree := bank * 150 + i
			forest.set_instance_transform(tree, Transform3D(Basis.from_scale(scale), at))
			forest.set_instance_color(tree, Color(_rng.randf(), _rng.randf(), (i % 4) / 4.0))
		for i in 48:
			var z := _rng.randf_range(-40.0, 40.0)
			var d := _rng.randf_range(0.7, 5.1)
			if cabin and absf(z) < 2.8:
				z += 6.0
			var x := shore._bank(z0 + z, side) + d
			var y := shore._ground(z0 + z, d, side)
			var r := _rng.randf_range(0.44, 2.9)
			var b := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(r, r * 0.63, r * 1.36))
			stones.set_instance_transform(bank * 48 + i, Transform3D(b, Vector3(side * x, y, z)))
			stones.set_instance_color(bank * 48 + i, Color(0.5 + 0.48 * _rng.randf(), 0, 0))
		_reeds(ground, shore, side, z0, cabin)
		if cabin:
			shore._cabin(chunk, side, index, true)
	ground.generate_normals()
	_mesh(chunk, ground.commit(), _land)


# Clumps of sedge share the bank mesh and its draw call. The red channel
# increases from root to tip, the blue channel distinguishes reeds from soil.
func _reeds(ground: SurfaceTool, shore: Scenery, side: float, z0: float, cabin: bool) -> void:
	for i in 38:
		var z := _rng.randf_range(-39.0, 39.0)
		if cabin and absf(z) < 2.0:
			continue
		var d := _rng.randf_range(2.0, 6.5)
		var x := shore._bank(z0 + z, side) + d
		var base := Vector3(side * x, shore._ground(z0 + z, d, side) - 0.16, z)
		var size := _rng.randf_range(0.48, 1.42)
		for blade in 15:
			var angle := _rng.randf() * TAU
			var lean := Vector3(cos(angle), 0, sin(angle)) * size
			var width := Vector3(-lean.z, 0, lean.x) * 0.11
			var root := base + lean * _rng.randf_range(0.0, 0.56)
			ground.set_color(Color(0, 1, 0))
			ground.add_vertex(root - width)
			ground.add_vertex(root + width)
			ground.set_color(Color(_rng.randf_range(0.46, 1.0), 1, 0))
			ground.add_vertex(root + lean * 0.45 + Vector3.UP * size * _rng.randf_range(0.43, 1.0))
