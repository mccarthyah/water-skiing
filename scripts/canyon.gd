class_name Canyon
extends Node3D
## The whitewater valley. The world stays level and the river descends through
## it. Move the land past the paddler, who stays near the origin.

const DS := [-2.6, 0.0, 0.9, 2.2, 4.0, 7.0, 13.0, 24.0, 42.0, 70.0]
const STEP := 2 # metres between bank sections
const SEGMENT := 60 # metres in each separately culled mesh
const CLOSE := 26.0 # sections this near use the finest rocks
const AHEAD := 300.0 # draw the land this far downstream, about as far as the water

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
var _sorted_at := -1 # metre at which the sections were last shown or hidden
var _sections: Array[Dictionary] = [] # start distance and node of everything on the land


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
	# Every style shares the rock. Only the trees and the view beyond change.
	var stone := rock_material(true)
	for start in range(RiverFlow.FIRST, RiverFlow.FIRST + flow.levels.size() - SEGMENT, SEGMENT):
		var banks := MeshInstance3D.new()
		banks.mesh = _banks(start)
		banks.material_override = stone
		_section(_land, start, banks)
	_stones(_land)
	var drawn := Node3D.new()
	_land.add_child(drawn)
	_drawn.append(drawn)
	_plant(drawn)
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


## Track a piece of the land, so only the stretch near the paddler is drawn.
## Detail 1 is drawn up close and detail 2 beyond it. Detail 0 is always drawn.
func _section(parent: Node3D, start: int, node: Node3D, detail := 0) -> void:
	parent.add_child(node)
	_sorted_at = -1
	_sections.append({"start": start, "node": node, "detail": detail})


func _place() -> void:
	var p := _point(_distance)
	var frame := Basis(Vector3.UP, -_heading(_distance))
	_land.transform = Transform3D(frame, frame * -Vector3(p.x, flow.level(_distance), p.y))
	# Distant ground sits at the height of the finish pool. It is far below
	# the launch, and rises to meet the paddler over the course of the race.
	_far.position.y = -flow.level(_distance)
	_far.rotation.y = -_heading(_distance)
	# Sections are 60 m long, so sorting them once a metre is plenty.
	if int(_distance) != _sorted_at:
		_sorted_at = int(_distance)
		_sort_sections()
	if _alpine:
		_alpine.position.y = _far.position.y * 0.6


func _sort_sections() -> void:
	for item in _sections:
		var start: float = item.start - _distance
		var near := start < CLOSE and start + SEGMENT > -CLOSE
		item.node.visible = start < AHEAD and start + SEGMENT > -25.0 \
			and (item.detail == 0 or near == (item.detail == 1))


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
	var wall := 3.3 * crag * smoothstep(0.0, 3.6, d)
	var broken := 0.8 * sin(s * 0.9 + d * 1.7) * sin(s * 0.53 - d * 0.8 + side) * smoothstep(0.8, 5.0, d)
	var hill := 0.34 + 0.13 * sin(s * 0.031 + side * 2.0) + 0.05 * sin(s * 0.11 + side)
	return -0.75 + 1.1 * minf(d, 1.0) + wall + broken + maxf(d - 3.0, 0.0) * hill


static func rock_material(wall: bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/rock.gdshader")
	mat.set_shader_parameter("stone", preload("res://assets/stone.res"))
	mat.set_shader_parameter("wall", wall)
	return mat


func _banks(start: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for s in range(start, start + SEGMENT, STEP):
		for side: float in [-1, 1]:
			for k in DS.size() - 1:
				for corner: int in ([0, 1, 2, 0, 2, 3] if side < 0.0 else [0, 2, 1, 0, 3, 2]):
					var at := s + (STEP if corner in [1, 2] else 0)
					var d: float = DS[k + int(corner >= 2)]
					var point := _bank(at, side, d)
					# Level beds in the walls show how far the river has cut
					# down. The ground between the piled rocks stays in shade.
					var bed := 0.5 + 0.5 * sin(point.y * 1.9 + 0.7 * sin(at * 0.05))
					var tone := Color("565a5d").lerp(Color("77716a"), bed) * (0.6 if d < 9.0 else 0.92)
					st.set_color(tone)
					st.set_uv2(Vector2(_rise(at, d, side), 0))
					st.add_vertex(point)
	st.generate_normals()
	return st.commit()


func _plant(parent: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var shape := Scenery._pine()
	for start in range(RiverFlow.FIRST, RiverFlow.FIRST + flow.levels.size() - SEGMENT, SEGMENT):
		var count := 40
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = shape
		mm.instance_count = count
		for i in count:
			var s := start + rng.randf() * SEGMENT
			var side := -1.0 if i % 2 else 1.0
			var d := 13.0 + pow(rng.randf(), 1.2) * 50.0
			var size := rng.randf_range(0.75, 1.55)
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(size, size * rng.randf_range(0.9, 1.35), size))
			mm.set_instance_transform(i, Transform3D(b, _bank(s, side, d) - Vector3(0, 0.25, 0)))
		var n := MultiMeshInstance3D.new()
		n.multimesh = mm
		n.material_override = Toon.mat(Color.WHITE)
		_section(parent, start, n)


## Rock piled along both shores, from below the waterline to the pines. Each
## row is [distance from the waterline, metres between rocks, radius].
const PILE := [
	[-0.5, 1.5, 1.0], [0.5, 1.4, 1.05], [1.7, 1.6, 1.15], [3.1, 1.9, 1.3],
	[4.8, 2.4, 1.5], [7.0, 3.2, 1.7], [10.0, 4.5, 1.8], [14.0, 7.0, 1.9],
]


func _stones(parent: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 19
	var material := rock_material(false)
	for start in range(RiverFlow.FIRST, RiverFlow.FIRST + flow.levels.size() - SEGMENT, SEGMENT):
		# One pile of each shape near the water, and one of each above it.
		var piles := [[], [], [], [], [], [], [], []]
		for side: float in [-1, 1]:
			for row: Array in PILE:
				for i in int(SEGMENT / row[1]):
					var s: float = start + (i + rng.randf_range(0.1, 0.9)) * row[1]
					var d: float = row[0] + rng.randf_range(-0.4, 0.4) * (1.0 + 0.12 * row[0])
					# Mostly rubble, with a few big blocks among it.
					var size: float = row[2] * (0.66 + 1.0 * pow(rng.randf(), 2.2))
					var kind := rng.randi() % 4 + (0 if row[0] < 2.0 else 4)
					piles[kind].append(_stone(rng, s, side, d, size))
		for kind in piles.size():
			var pile: Array = piles[kind]
			var upper := int(kind >= 4)
			for far in 2:
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.use_colors = true
				mm.mesh = rock_shape(kind % 4, upper + far)
				mm.instance_count = pile.size()
				for i in pile.size():
					mm.set_instance_transform(i, pile[i][0])
					mm.set_instance_color(i, pile[i][1])
				var n := MultiMeshInstance3D.new()
				n.multimesh = mm
				n.material_override = material
				if far:
					n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_section(parent, start, n, far + 1)


## Baked blocks, finest at detail 0.
static func rock_shape(kind: int, detail: int) -> Mesh:
	return (preload("res://assets/rocks.res") as MeshLibrary).get_item_mesh(mini(detail, 2) * 4 + kind % 4)


## Greys and browns of one weathered cliff.
static func rock_tint(rng: RandomNumberGenerator) -> Color:
	return Color("666a6e").lerp(Color("7f776c"), rng.randf()) * rng.randf_range(0.72, 1.08)


## A transform, with a colour whose alpha is the height above the river.
func _stone(rng: RandomNumberGenerator, s: float, side: float, d: float, size: float) -> Array:
	var at := _bank(s, side, d)
	if d < 1.0:
		# Stand the first rocks in the river, with their crowns above its waves.
		var x := side * (flow.half_width(s) - 0.5)
		var wave := flow.sample(x, s).r * RiverFlow.SURFACE_SCALE if s > 0.0 else 0.0
		at.y = maxf(at.y, flow.level(s) + wave - 0.3 * size)
	var turn := Basis.from_euler(Vector3(rng.randf_range(-0.35, 0.35), rng.randf() * TAU, rng.randf_range(-0.35, 0.35)))
	var shape := Vector3(rng.randf_range(0.95, 1.35), rng.randf_range(0.75, 1.1), rng.randf_range(0.95, 1.4))
	var tint := rock_tint(rng)
	tint.a = clampf((at.y - flow.level(s)) / 4.0, 0.0, 1.0)
	return [Transform3D(turn.scaled_local(shape * size), at), tint]


## Level country beyond the river: the valley floor at the finish and peaks.
func _vista() -> void:
	var cartoon := Node3D.new()
	_far.add_child(cartoon)
	_drawn.append(cartoon)
	var floor_mesh := Toon.tube(950.0, 950.0, 1.0, 24)
	Toon.add(cartoon, floor_mesh, Color("6c8a6a"), Vector3(0, -4.5, 0), Vector3.ZERO, false)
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
	var rng := RandomNumberGenerator.new()
	rng.seed = 349
	for start in range(RiverFlow.FIRST, RiverFlow.FIRST + flow.levels.size() - SEGMENT, SEGMENT):
		var piece := Node3D.new()
		_section(land, start, piece)
		var forest := _alpine._instances(piece, _alpine._pine, _alpine._trees, 190)
		for i in 190:
			var s := start + rng.randf() * SEGMENT
			var h := rng.randf_range(5.0, 15.0) * (0.45 if i < 34 else 1.0)
			var at := _bank(s, -1.0 if i % 2 else 1.0, rng.randf_range(12.0, 66.0))
			at.y += h * 0.5 - 0.6
			forest.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(h * rng.randf_range(0.30, 0.57), h, 1)), at))
			forest.set_instance_color(i, Color(rng.randf(), rng.randf(), (i % 4) / 4.0))
