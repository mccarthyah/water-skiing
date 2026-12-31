class_name Canyon
extends Node3D
## The whitewater valley. The world stays level and the river descends through
## it. Move the land past the paddler, who stays near the origin.

const DS := [-2.6, 0.0, 0.9, 2.2, 4.0, 7.0, 13.0, 24.0, 42.0, 70.0]
const STEP := 2 # metres between bank sections
const SEGMENT := 60 # metres in each separately culled mesh

var flow: RiverFlow
var turn_acceleration := 0.0
var _distance := 0.0
var _points := PackedVector2Array() # map position at each metre, starting at RiverFlow.FIRST
var _headings := PackedFloat32Array()
var _land := Node3D.new()
var _far := Node3D.new()
var _drawn: Array[Node3D] = []
var _alpine: AlpineLake
var _detailed: Array[Node3D] = []
var _realistic := false


func build(river: RiverFlow) -> void:
	flow = river
	var at := Vector2.ZERO
	for i in flow.levels.size():
		var turn := _bend(i + RiverFlow.FIRST)
		_headings.append(turn)
		_points.append(at)
		at += Vector2(-sin(turn), -cos(turn))
	add_child(_far)
	add_child(_land)
	var drawn := Node3D.new()
	_land.add_child(drawn)
	_drawn.append(drawn)
	for start in range(RiverFlow.FIRST, RiverFlow.FIRST + flow.levels.size() - SEGMENT, SEGMENT):
		var banks := MeshInstance3D.new()
		banks.mesh = _banks(start, false)
		banks.material_override = Toon.mat(Color.WHITE, false)
		drawn.add_child(banks)
	_plant(drawn)
	_stones(drawn)
	_vista()
	advance(0.0, 0.0)


func reset_route() -> void:
	_distance = 0.0
	advance(0.0, 0.0)


func set_realistic(enabled: bool, noise: Texture2D) -> void:
	_realistic = enabled
	if enabled and not _alpine:
		_alpine = AlpineLake.new()
		add_child(_alpine)
		_alpine.prepare(noise)
		_detail()
	for node in _drawn:
		node.visible = not enabled
	for node in _detailed:
		node.visible = enabled
	if _alpine:
		_alpine.visible = enabled
	_place()


func advance(dt: float, speed: float) -> void:
	_distance += speed * dt
	# Signed curvature over a short stretch of river, positive for a left turn.
	var bend := (_heading(_distance + 4.0) - _heading(_distance - 4.0)) / 8.0
	turn_acceleration = speed * speed * bend
	_place()


func _place() -> void:
	var p := _point(_distance)
	var frame := Basis(Vector3.UP, -_heading(_distance))
	_land.transform = Transform3D(frame, frame * -Vector3(p.x, flow.level(_distance), p.y))
	# Distant ground sits at the height of the finish pool. It is far below
	# the launch, and rises to meet the paddler over the course of the race.
	_far.position.y = -flow.level(_distance)
	_far.rotation.y = -_heading(_distance)
	if _alpine:
		_alpine.position.y = _far.position.y * 0.6


## Exact transform of a point on the river, relative to the paddler. Height
## is left to the caller, which adds the waves.
func course_transform(x: float, z: float) -> Transform3D:
	var s := _distance - z
	var turn := _heading(s) - _heading(_distance)
	var offset := _point(s) - _point(_distance)
	var center := Basis(Vector3.UP, -_heading(_distance)) * Vector3(offset.x, 0, offset.y)
	var frame := Basis(Vector3.UP, turn)
	return Transform3D(frame, center + frame.x * x)


## The wide river's shoreline map is not used here. See water_surface.gdshaderinc.
func bank_frame() -> Vector4:
	return Vector4(0, 0, 1, 0)


func _bend(s: float) -> float:
	# Straight at the launch, then swinging between the canyon walls.
	return smoothstep(0.0, 70.0, s) * (0.42 * sin(s / 41.0) + 0.24 * sin(s / 23.0 + 1.1))


func _heading(s: float) -> float:
	return flow._along(_headings, s)


func _point(s: float) -> Vector2:
	var at := clampf(s - RiverFlow.FIRST, 0.0, _points.size() - 1.001)
	var i := int(at)
	return _points[i].lerp(_points[i + 1], at - i)


## A point on the bank, d metres beyond the waterline. Sections leave the
## river at right angles, then straighten out so tight bends cannot fold.
func _bank(s: float, side: float, d: float) -> Vector3:
	var turn := _heading(s)
	var p := _point(s)
	var across := Vector2(cos(turn), -sin(turn))
	var x := flow.half_width(s) + d
	var near := minf(x, 14.0)
	p += across * side * near + Vector2(side * (x - near), 0)
	return Vector3(p.x, flow.level(s) + _rise(s, d, side), p.y)


## Ground height above the river beside it.
func _rise(s: float, d: float, side: float) -> float:
	if d <= 0.0:
		return -0.75 + d * 0.8
	var crag := 0.75 + 0.45 * sin(s * 0.19 + side * 1.3) * sin(s * 0.071 - side)
	var wall := 2.6 * crag * smoothstep(0.0, 3.4, d)
	var hill := 0.34 + 0.13 * sin(s * 0.031 + side * 2.0) + 0.05 * sin(s * 0.11 + side)
	return -0.75 + 1.1 * minf(d, 1.0) + wall + maxf(d - 3.0, 0.0) * hill


func _banks(start: int, detail: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0 if detail else -1)
	var rock := [Color("6f757b"), Color("877e76"), Color("5f5a5c"), Color("978a78")]
	var turf := [Color("9ddc6c"), Color("7ccb5b"), Color("62b957"), Color("4fa65a")]
	for s in range(start, start + SEGMENT, STEP):
		for side: float in [-1, 1]:
			for k in DS.size() - 1:
				if not detail:
					# Level strata in the walls show how far the river has cut down.
					var height := _bank(s, side, 0.5 * (DS[k] + DS[k + 1])).y
					st.set_color(rock[posmod(floori(height * 0.8), 4)] if k < 4 else turf[mini(k - 4, 3)])
				var order := [0, 1, 2, 0, 2, 3] if side < 0.0 else [0, 2, 1, 0, 3, 2]
				if detail:
					order.reverse() # bank.gdshader lights the front face
				for corner: int in order:
					var at := s + (STEP if corner in [1, 2] else 0)
					var d: float = DS[k + int(corner >= 2)]
					if detail:
						# Red marks bare rock for bank.gdshader. UV2 is height above the river.
						st.set_color(Color(0.86, 0, 0) if d < 3.0 else Color.WHITE)
						st.set_uv(Vector2(d + 3.0, at))
						st.set_uv2(Vector2(_rise(at, d, side), 0))
					st.add_vertex(_bank(at, side, d))
	st.generate_normals()
	return st.commit()


func _plant(parent: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var shapes := [Scenery._pine(), Scenery._round_tree()]
	for start in range(RiverFlow.FIRST, RiverFlow.FIRST + flow.levels.size() - SEGMENT, SEGMENT):
		for kind in 2:
			var count: int = [44, 10][kind]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = shapes[kind]
			mm.instance_count = count
			for i in count:
				var s := start + rng.randf() * SEGMENT
				var side := -1.0 if i % 2 else 1.0
				var d := 5.5 + pow(rng.randf(), 1.4) * 50.0
				var size := rng.randf_range(0.75, 1.55)
				var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(size, size * rng.randf_range(0.9, 1.35), size))
				mm.set_instance_transform(i, Transform3D(b, _bank(s, side, d) - Vector3(0, 0.25, 0)))
			var n := MultiMeshInstance3D.new()
			n.multimesh = mm
			n.material_override = Toon.mat(Color.WHITE)
			parent.add_child(n)


## Boulders along the waterline, crowded beside each drop.
func _stones(parent: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 19
	var shape := Toon.ball(1.0, 0.8)
	shape.radial_segments = 7
	shape.rings = 3
	for start in range(RiverFlow.FIRST, RiverFlow.FIRST + flow.levels.size() - SEGMENT, SEGMENT):
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = shape
		mm.instance_count = 36
		for i in 36:
			var t := _stone(rng, start, i)
			mm.set_instance_transform(i, t)
			mm.set_instance_color(i, Color("59636d").lerp(Color("8b8880"), rng.randf()))
		var n := MultiMeshInstance3D.new()
		n.multimesh = mm
		n.material_override = Toon.mat(Color.WHITE, false)
		parent.add_child(n)


func _stone(rng: RandomNumberGenerator, start: int, i: int) -> Transform3D:
	var s := start + rng.randf() * SEGMENT
	if flow.level(s - 3.0) - flow.level(s + 3.0) < 0.35:
		s = start + rng.randf() * SEGMENT
	var size := rng.randf_range(0.45, 1.5)
	var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(size, size * rng.randf_range(0.7, 1.1), size * 1.25))
	return Transform3D(b, _bank(s, -1.0 if i % 2 else 1.0, rng.randf_range(0.1, 2.6)))


## Level country beyond the river: the valley floor at the finish and peaks.
func _vista() -> void:
	var cartoon := Node3D.new()
	_far.add_child(cartoon)
	_drawn.append(cartoon)
	var floor_mesh := Toon.tube(950.0, 950.0, 1.0, 24)
	Toon.add(cartoon, floor_mesh, Color("6fb86a"), Vector3(0, -4.5, 0), Vector3.ZERO, false)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 19:
		var angle := (i - 9) * 0.17 + rng.randf_range(-0.04, 0.04)
		var h := rng.randf_range(85, 150) * (0.6 + 0.4 * absf(i - 9) / 9.0)
		var r := 520.0 + rng.randf() * 90.0
		var m := Toon.tube(h * 1.1, h * 0.05, h, 7)
		var n := Toon.add(cartoon, m, Color.WHITE, Vector3(sin(angle) * r, h * 0.5 - 5.0, -cos(angle) * r), Vector3(0, rng.randf() * 90, 0), false)
		var haze := Toon.mat(Color("8cc6e0").lerp(Color("a9d9ea"), rng.randf()), false)
		haze.disable_fog = true
		n.material_override = haze


func _detail() -> void:
	var land := Node3D.new()
	_land.add_child(land)
	_detailed.append(land)
	var ground: ShaderMaterial = _alpine._land.duplicate()
	ground.set_shader_parameter("canyon", true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 349
	for start in range(RiverFlow.FIRST, RiverFlow.FIRST + flow.levels.size() - SEGMENT, SEGMENT):
		_alpine._mesh(land, _banks(start, true), ground)
		var forest := _alpine._instances(land, _alpine._pine, _alpine._trees, 190)
		for i in 190:
			var s := start + rng.randf() * SEGMENT
			var h := rng.randf_range(5.0, 15.0) * (0.45 if i < 34 else 1.0)
			var at := _bank(s, -1.0 if i % 2 else 1.0, rng.randf_range(4.5, 64.0))
			at.y += h * 0.5 - 0.6
			forest.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(h * rng.randf_range(0.30, 0.57), h, 1)), at))
			forest.set_instance_color(i, Color(rng.randf(), rng.randf(), (i % 4) / 4.0))
		var stones := _alpine._instances(land, _alpine._stone, ground, 60)
		for i in 60:
			stones.set_instance_transform(i, _stone(rng, start, i))
			stones.set_instance_color(i, Color(0.5 + 0.48 * rng.randf(), 0, 0))
