class_name ModelMesh
extends RefCounted
## Batch the fittings on one rigid part into a single vertex-coloured mesh.
## Dimensions are in metres. Frames are local to the part (e.g. one boot).

var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _indices := PackedInt32Array()
var _colours := PackedColorArray()

static var _cube := BoxMesh.new()
static var _ball := Toon.ball(1.0)
static var _rod := Toon.tube(1.0, 1.0, 1.0, 10)


func add(shape: Mesh, colour: Color, at := Vector3.ZERO, frame := Basis.IDENTITY) -> void:
	var arrays := shape.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices = arrays[Mesh.ARRAY_INDEX]
	var offset := _vertices.size()
	var normal_frame := frame.inverse().transposed()
	for i in points.size():
		_vertices.append(at + frame * points[i])
		_normals.append((normal_frame * normals[i]).normalized())
		_colours.append(colour)
	if indices == null:
		for i in points.size():
			_indices.append(offset + i)
	else:
		for index: int in indices:
			_indices.append(offset + index)


func box(at: Vector3, size: Vector3, colour: Color, rotation := Vector3.ZERO) -> void:
	add(_cube, colour, at, Basis.from_euler(rotation) * Basis.from_scale(size))


func oval(at: Vector3, radii: Vector3, colour: Color) -> void:
	add(_ball, colour, at, Basis.from_scale(radii))


func rail(a: Vector3, b: Vector3, radius: float, colour: Color) -> void:
	var frame := Basis(Quaternion(Vector3.UP, a.direction_to(b)))
	add(_rod, colour, (a + b) * 0.5, frame * Basis.from_scale(Vector3(radius, a.distance_to(b), radius)))


## Elliptical sections [height, lateral radius, depth radius, optional z offset].
func profile(rows: Array, colour: Color, at := Vector3.ZERO) -> void:
	var rings := []
	for row: Array in rows:
		var ring := []
		for i in 16:
			var angle := i * TAU / 16.0
			ring.append(Vector3(cos(angle) * row[1], row[0], sin(angle) * row[2] + (row[3] if row.size() > 3 else 0.0)))
		ring.append(ring[0])
		rings.append(ring)
	add(Toon.loft(rings, [Color.WHITE]), colour, at)


func bake(roughness := 0.72, metallic := 0.0) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colours
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	# The same features as Toon.mat, so both share one compiled shader.
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = roughness
	mat.metallic = metallic
	mesh.surface_set_material(0, mat)
	return mesh


func finish(parent: Node3D, roughness := 0.72, metallic := 0.0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = bake(roughness, metallic)
	parent.add_child(node)
	return node
