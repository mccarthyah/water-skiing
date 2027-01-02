class_name Toon
extends RefCounted
## Small kit for building the low-poly models in code. Materials are lit by the
## scene's sun, with vertex colours as albedo and an ink outline on top.

const OUTLINE := preload("res://shaders/outline.gdshader")

static var _cache := {}


static func mat(color: Color, outline := true) -> StandardMaterial3D:
	var key := [color, outline]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.vertex_color_use_as_albedo = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	m.roughness = 0.62
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if outline:
		var o := ShaderMaterial.new()
		o.shader = OUTLINE
		m.next_pass = o
	_cache[key] = m
	return m


static func add(parent: Node3D, mesh: Mesh, color: Color, at := Vector3.ZERO, rot_deg := Vector3.ZERO, outline := true) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = mat(color, outline)
	n.position = at
	n.rotation_degrees = rot_deg
	parent.add_child(n)
	return n


static func box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


static func ball(radius: float, squash := 1.0) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0 * squash
	m.radial_segments = 14
	m.rings = 7
	return m


static func tube(bottom: float, top: float, length: float, sides := 10) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.bottom_radius = bottom
	m.top_radius = top
	m.height = length
	m.radial_segments = sides
	m.rings = 1
	return m


## Unit-height capsule, stretched between two joints by place().
## Used for limbs and torso; place() sets its transform and length.
static func limb(parent: Node3D, radius: float, color: Color) -> MeshInstance3D:
	var m := CapsuleMesh.new()
	m.radius = radius
	m.height = 1.0
	m.radial_segments = 10
	m.rings = 3
	return add(parent, m, color)


## Stretch a unit-height capsule from point `a` to point `b`, with a little
## extra length so the joints overlap at the ends.
static func place(node: Node3D, a: Vector3, b: Vector3, extra := 0.08) -> void:
	var d := b - a
	var l := maxf(d.length(), 0.001)
	var y := d / l
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	node.transform = Transform3D(Basis(x, y * (l + extra), x.cross(y)), (a + b) * 0.5)


## Closed skin over a list of equal-length rings. Smooth by default, so a hull
## or ramp keeps its curve under the light; pass flat for crisp-edged shapes.
## Each ring's colour comes from the matching entry in `colors`.
static func loft(rings: Array, colors: Array, cap_color := Color.WHITE, smooth := true) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(1 if smooth else -1)
	var n: int = rings[0].size()
	for r in rings.size() - 1:
		var mid := (_centre(rings[r]) + _centre(rings[r + 1])) * 0.5
		for i in n - 1:
			st.set_color(colors[i % colors.size()])
			_facing(st, rings[r][i], rings[r + 1][i], rings[r + 1][i + 1], mid)
			_facing(st, rings[r][i], rings[r + 1][i + 1], rings[r][i + 1], mid)
	var middle := (_centre(rings[0]) + _centre(rings[-1])) * 0.5
	for ring: Array in [rings[0], rings[-1]]:
		# Fan around the centre, so star shapes fill correctly
		var hub := _centre(ring)
		for i in n - 1:
			st.set_color(cap_color)
			_facing(st, hub, ring[i], ring[i + 1], middle)
	st.generate_normals()
	return st.commit()


static func _centre(ring: Array) -> Vector3:
	var c := Vector3.ZERO
	for i in ring.size() - 1: # the last point repeats the first
		c += ring[i]
	return c / (ring.size() - 1)


## Adds a triangle wound so that its front faces away from inside.
static func _facing(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, inside: Vector3) -> void:
	var out := (a + b + c) / 3.0 - inside
	var flip := (c - a).cross(b - a).dot(out) < 0.0
	for p: Vector3 in ([a, c, b] if flip else [a, b, c]):
		st.add_vertex(p)


## Board or ski: rounded plan, upturned tips. Long axis is z.
static func plank(length: float, width: float, rocker: float, twin_tip: bool) -> ArrayMesh:
	var rings := []
	for s in 13:
		var t := s / 12.0 * 2.0 - 1.0 # -1 nose .. 1 tail
		var tip := t if twin_tip or t < 0.0 else t * 0.35
		var w := width * 0.5 * pow(maxf(1.0 - pow(absf(t) if twin_tip or t < 0.0 else t * 0.8, 5.0), 0.02), 0.5)
		var y := rocker * pow(absf(tip), 2.6)
		var z := t * length * 0.5
		rings.append([Vector3(-w, y, z), Vector3(w, y, z), Vector3(w, y + 0.045, z), Vector3(-w, y + 0.045, z), Vector3(-w, y, z)])
	return loft(rings, [Color.WHITE], Color.WHITE, false)
