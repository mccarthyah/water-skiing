class_name Scenery
extends Node3D
## The river repeats along -Z. Rotate the landscape into the boat's frame
## so the wake solver and rider can keep travelling straight ahead.

const CHUNK := 80.0
const COUNT := 10
const PERIOD := CHUNK * COUNT
const SECTIONS := 20
const STEP := CHUNK / SECTIONS

var banks: ImageTexture
var turn_acceleration := 0.0
var _route := Curve2D.new()
var _distance := 0.0
var _boat: Vector2
var _chunks: Array[Node3D] = []
var _clouds: Array[Node3D] = []
var _drawn := Node3D.new()
var _alpine: AlpineLake


func _ready() -> void:
	# Bake distance along the bends so boat speed stays constant through turns.
	for i in int(PERIOD) + 1:
		_route.add_point(Vector2(_center(-i), -i))
	# Store both edges in one repeating texture. Linear filtering matches the
	# triangles connecting successive shoreline cross-sections.
	var edges := Image.create(COUNT * SECTIONS, 1, false, Image.FORMAT_RGH)
	for i in edges.get_width():
		var z := i * STEP
		edges.set_pixel(i, 0, Color(-_bank(z, -1.0), _bank(z, 1.0), 0.0))
	banks = ImageTexture.create_from_image(edges)
	add_child(_drawn)
	var pine := _pine()
	var round_tree := _round_tree()
	for i in COUNT:
		var c := Node3D.new()
		_drawn.add_child(c)
		_chunks.append(c)
		for side: float in [-1.0, 1.0]:
			_shore(c, side, i)
			_trees(c, pine, side, 24, i * 7 + 1)
			_trees(c, round_tree, side, 13, i * 7 + 2)
			_rocks(c, side, i)
		if i % 3 == 1:
			_cabin(c, -1.0 if i % 2 == 0 else 1.0, i)
	_far_hills()
	_make_clouds()
	reset_route()


func reset_route() -> void:
	_distance = 60.0
	advance(0.0, 0.0)


func set_realistic(enabled: bool, noise: Texture2D) -> void:
	if enabled and not _alpine:
		_alpine = AlpineLake.new()
		add_child(_alpine)
		_alpine.build(self, noise)
	_drawn.visible = not enabled
	if _alpine:
		_alpine.visible = enabled
		if enabled:
			_alpine.align_banks(_chunks)


func advance(dt: float, speed: float) -> void:
	_distance = fposmod(_distance + speed * dt, _route.get_baked_length())
	_boat = _route.sample_baked(_distance)
	rotation.y = -_heading(_boat.y)
	# Signed curvature over a short stretch of river, positive for a left turn.
	var bend := _heading(_boat.y - STEP) - _heading(_boat.y + STEP)
	turn_acceleration = speed * speed * bend * cos(rotation.y) / (2.0 * STEP)
	for i in COUNT:
		var z := wrapf(-i * CHUNK - _boat.y, 160.0 - PERIOD, 160.0)
		_chunks[i].position = Vector3(-_boat.x, 0, z)
	for c in _clouds:
		c.position.x = wrapf(c.position.x + dt * 1.5, -380.0, 380.0) ## drift sideways
	if _alpine and _alpine.visible:
		_alpine.align_banks(_chunks) ## keep Realistic banks in sync with the chunks


## Map boat-relative water vertices back to the river using the boat's
## position and the direction of the river map's X axis in the scene.
func bank_frame() -> Vector4:
	return Vector4(_boat.x, _boat.y, basis.x.x, basis.x.z)


## Bend distant features with the river, blending into the straight wake
## before reaching the boat. At the rider, lanes match hit tests exactly.
func course_transform(x: float, z: float) -> Transform3D:
	var lane := Vector3(x, 0, z)
	if z >= 0.0:
		return Transform3D(Basis.IDENTITY, lane)
	var s := _distance - z
	var length := _route.get_baked_length()
	var point := _route.sample_baked(fposmod(s, length))
	point.y -= floorf(s / length) * PERIOD
	var offset := point - _boat
	var turn := rotation.y + _heading(point.y)
	var center := basis * Vector3(offset.x, 0, offset.y)
	var target := center + Basis(Vector3.UP, turn).x * x
	var blend := smoothstep(0.0, 24.0, -z)
	return Transform3D(Basis(Vector3.UP, turn * blend), lane.lerp(target, blend))


func _center(z: float) -> float:
	var a := z / PERIOD * TAU
	return 23.0 * sin(3.0 * a + 0.35) + 9.0 * sin(2.0 * a - 0.7) + 3.0 * sin(5.0 * a + 1.4)


func _heading(z: float) -> float:
	return atan(_center(z + 0.5) - _center(z - 0.5))


func _bank(z: float, side: float) -> float:
	# Widen oblique cross-sections to preserve carving room on the bends.
	var a := z / PERIOD * TAU
	var width := 33.0 + 8.0 * sin(4.0 * a + 0.8) + 4.0 * sin(7.0 * a - 0.4)
	width += 1.4 * sin(13.0 * a + side)
	return side * _center(z) + width / cos(_heading(z))


func _ground(z: float, d: float, side: float) -> float:
	var a := z / PERIOD * TAU
	var hill := 0.55 + 0.3 * sin(a * 7.0 + side * 1.7) + 0.15 * sin(a * 16.0)
	return -0.6 + minf(d, 6.0) * 0.28 + maxf(d - 6.0, 0.0) * 0.3 * hill


func _shore(c: Node3D, side: float, index: int) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var ds := [0.0, 2.5, 5.0, 9.0, 20.0, 42.0, 75.0]
	var cols := [Color("f7dfa0"), Color("f2d388"), Color("9ddc6c"), Color("7ccb5b"), Color("62b957"), Color("4fa65a")]
	var z0 := -index * CHUNK
	for r in SECTIONS:
		for k in ds.size() - 1:
			var q := []
			for o: Array in [[r, k], [r + 1, k], [r + 1, k + 1], [r, k + 1]]:
				var z: float = o[0] * STEP - CHUNK * 0.5
				var d: float = ds[o[1]]
				q.append(Vector3(side * (_bank(z0 + z, side) + d), _ground(z0 + z, d, side), z))
			st.set_color(cols[k])
			# Shader is two-sided, so only the normal direction matters
			var order := [0, 1, 2, 0, 2, 3] if side < 0.0 else [0, 2, 1, 0, 3, 2]
			for i: int in order:
				st.add_vertex(q[i])
	st.generate_normals()
	Toon.add(c, st.commit(), Color.WHITE, Vector3.ZERO, Vector3.ZERO, false)


func _trees(c: Node3D, mesh: Mesh, side: float, count: int, rng_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed * 31 + int(side)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	var z0 := -_chunks.find(c) * CHUNK
	for i in count:
		var z := rng.randf_range(-0.5, 0.5) * CHUNK
		var d := 8.0 + pow(rng.randf(), 1.5) * 45.0
		var s := rng.randf_range(0.8, 1.6)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.9, 1.3), s))
		mm.set_instance_transform(i, Transform3D(b, Vector3(side * (_bank(z0 + z, side) + d), _ground(z0 + z, d, side) - 0.2, z)))
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.material_override = Toon.mat(Color.WHITE)
	c.add_child(n)


func _rocks(c: Node3D, side: float, index: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = index * 91 + int(side * 7.0)
	var z0 := -index * CHUNK
	for i in 2:
		var z := rng.randf_range(-35, 35)
		var m := Toon.ball(rng.randf_range(0.7, 1.7), 0.75)
		m.radial_segments = 7
		m.rings = 3
		Toon.add(c, m, Color("a9b4bd"), Vector3(side * (_bank(z0 + z, side) + 0.6), 0.0, z), Vector3(0, rng.randf() * 360.0, 8))


func _cabin(c: Node3D, side: float, index: int, alpine := false) -> void:
	var z0 := -index * CHUNK
	var x := _bank(z0, side)
	var n := Node3D.new()
	n.position = Vector3(side * (x + 11.0), _ground(z0, 11.0, side) - 0.3, 0)
	n.rotation.y = side * -PI / 2.0
	c.add_child(n)
	if alpine:
		n.position.y += 0.64
		LakeHouse.build(n, n.position.y)
		return
	Toon.add(n, Toon.box(Vector3(6, 3, 5)), Color("d9824f"), Vector3(0, 1.5, 0))
	var roof := PrismMesh.new()
	roof.size = Vector3(7.2, 2.4, 6)
	Toon.add(n, roof, Color("b8433f"), Vector3(0, 4.2, 0))
	Toon.add(n, Toon.box(Vector3(1.1, 1.9, 0.1)), Color("6d3f2a"), Vector3(0, 0.95, 2.55))
	for w: float in [-1.9, 1.9]:
		Toon.add(n, Toon.box(Vector3(1.0, 1.0, 0.1)), Color("bdeffa"), Vector3(w, 1.7, 2.55))
	# Dock
	Toon.add(c, Toon.box(Vector3(9, 0.18, 2)), Color("c99a6b"), Vector3(side * (x - 3.0), 0.55, 0))
	for px: float in [-7.0, -3.5, 0.0]:
		for pz: float in [-0.9, 0.9]:
			Toon.add(c, Toon.tube(0.13, 0.13, 1.8, 6), Color("8a6748"), Vector3(side * (x + px), 0.2, pz))


static func _pine() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append(st, Toon.tube(0.28, 0.22, 1.4, 6), Color("8a6748"), Vector3(0, 0.7, 0))
	_append(st, Toon.tube(1.7, 0.5, 2.0, 8), Color("2f8f5b"), Vector3(0, 2.0, 0))
	_append(st, Toon.tube(1.35, 0.35, 1.8, 8), Color("38a066"), Vector3(0, 3.4, 0))
	_append(st, Toon.tube(0.95, 0.0, 1.9, 8), Color("45b374"), Vector3(0, 4.8, 0))
	return st.commit()


static func _round_tree() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append(st, Toon.tube(0.28, 0.2, 2.0, 6), Color("8a6748"), Vector3(0, 1.0, 0))
	_append(st, Toon.ball(1.5, 0.9), Color("7cc84f"), Vector3(0, 3.0, 0))
	_append(st, Toon.ball(1.0), Color("92d862"), Vector3(0.8, 3.8, 0.2))
	return st.commit()


static func _append(st: SurfaceTool, mesh: PrimitiveMesh, color: Color, at: Vector3) -> void:
	var a := mesh.get_mesh_arrays()
	var colors := PackedColorArray()
	colors.resize(a[Mesh.ARRAY_VERTEX].size())
	colors.fill(color)
	a[Mesh.ARRAY_COLOR] = colors
	a[Mesh.ARRAY_TANGENT] = null
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	st.append_from(am, 0, Transform3D(Basis.IDENTITY, at))


func _far_hills() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 15:
		var x := (i - 7) * 62.0 + rng.randf_range(-18, 18)
		var h := rng.randf_range(45, 95) * (0.55 + 0.45 * absf(i - 7) / 7.0)
		var m := Toon.tube(h * 1.25, h * 0.06, h, 7)
		var n := Toon.add(_drawn, m, Color("5b9fc4"), Vector3(x, h * 0.5 - 6.0, -480 - rng.randf() * 80), Vector3(0, rng.randf() * 90, 0), false)
		n.material_override = _haze_free(Color("8cc6e0").lerp(Color("a9d9ea"), rng.randf()))


func _make_clouds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var m := _haze_free(Color.WHITE)
	for i in 9:
		var c := Node3D.new()
		_drawn.add_child(c)
		c.position = Vector3(rng.randf_range(-380, 380), rng.randf_range(75, 165), -430)
		_clouds.append(c)
		var n := rng.randi_range(3, 5)
		for k in n:
			var b := Toon.add(c, Toon.ball(rng.randf_range(11, 19), 0.7), Color.WHITE, Vector3((k - n / 2.0) * 15.0, rng.randf_range(-3, 4), 0))
			b.material_override = m


## Far hills and clouds are drawn against the sky, so the distance haze is left
## to their own colour rather than the scene fog.
func _haze_free(color: Color) -> StandardMaterial3D:
	var m := Toon.mat(color, false)
	m.disable_fog = true
	return m
