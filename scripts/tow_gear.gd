class_name TowGear
extends RefCounted
## Local coordinates in metres, nose towards -Z. The model and the rope
## spring use the same tow eye, and both rigs use the handle centres.

const HITCH := Vector3(0, 0.24, -0.89)
const GRIP := Vector3(0.46, 0.565, -0.17)
const NAVY := Color("102343")
const RUBBER := Color("202733")
const GOLD := Color("ffbf18")
const FIRE := Color("ff451e")
const LIME := Color("b7ec23")


static func single_ski(parent: Node3D, realistic: bool) -> void:
	var mesh := ModelMesh.new()
	if realistic:
		Athlete.board(parent, true)
	else:
		Toon.add(parent, Toon.plank(1.75, 0.2, 0.27, false), FIRE)
	for z: float in [-0.16, 0.22]:
		mesh.box(Vector3(0, 0.056, z), Vector3(0.162, 0.035, 0.32), RUBBER)
		mesh.box(Vector3(0, 0.077, z - 0.12), Vector3(0.16, 0.01, 0.026), GOLD)
	mesh.box(Vector3(0, 0.059, 0.61), Vector3(0.065, 0.012, 0.35), FIRE)
	mesh.box(Vector3(0, -0.045, 0.68), Vector3(0.014, 0.112, 0.19), NAVY)
	mesh.finish(parent)


static func kneeboard(parent: Node3D) -> void:
	var mesh := ModelMesh.new()
	# Broad rounded rails, raised nose and two moulded knee channels.
	mesh.profile([[-0.018, 0.244, 0.545], [0.017, 0.283, 0.62], [0.042, 0.294, 0.63]], NAVY)
	mesh.profile([[0.042, 0.295, 0.63], [0.076, 0.286, 0.62], [0.095, 0.258, 0.6]], LIME)
	mesh.oval(Vector3(0, 0.092, -0.465), Vector3(0.18, 0.05, 0.165), LIME)
	for side: float in [-1, 1]:
		mesh.oval(Vector3(side * 0.108, 0.092, 0.065), Vector3(0.113, 0.048, 0.39), RUBBER)
		mesh.rail(Vector3(side * 0.215, 0.105, -0.13), Vector3(side * 0.215, 0.11, 0.26), 0.016, NAVY)
		mesh.box(Vector3(side * 0.208, 0.219, -0.11), Vector3(0.036, 0.292, 0.1), RUBBER, Vector3(0, 0, side * 0.14))
	mesh.box(Vector3(0, 0.36, -0.11), Vector3(0.407, 0.038, 0.108), RUBBER)
	mesh.box(Vector3(0, 0.382, -0.11), Vector3(0.116, 0.012, 0.08), FIRE)
	mesh.finish(parent, 0.51)


static func tube(parent: Node3D, realistic: bool) -> void:
	var mesh := ModelMesh.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.312
	ring.outer_radius = 0.865
	ring.rings = 64 if realistic else 32
	ring.ring_segments = 32 if realistic else 16
	var centre := Vector3.UP * 0.245
	var body := Toon.add(parent, ring, Color.WHITE, centre, Vector3.ZERO, not realistic)
	body.scale.y = 0.91
	# Sewn panels and contrasting side stripe follow the inflated surface.
	var arrays := ring.get_mesh_arrays()
	var colours := PackedColorArray()
	for v: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
		var panel := roundi(atan2(v.z, v.x) * 16.0 / TAU)
		var top := GOLD if panel % 4 != 0 else FIRE
		colours.append(NAVY if v.y < 0.0 else (FIRE if v.y < 0.085 else top))
	arrays[Mesh.ARRAY_COLOR] = colours
	var skin := ArrayMesh.new()
	skin.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	body.mesh = skin
	mesh.profile([[0.055, 0.48, 0.48], [0.17, 0.45, 0.45], [0.206, 0.34, 0.34]], NAVY)
	mesh.box(HITCH + Vector3.BACK * 0.046, Vector3(0.16, 0.15, 0.08), RUBBER)
	mesh.rail(HITCH + Vector3.LEFT * 0.06, HITCH + Vector3.RIGHT * 0.06, 0.021, Color.WHITE)
	for side: float in [-1, 1]:
		var grip := GRIP * Vector3(side, 1, 1)
		for end: float in [-1, 1]:
			var tip := grip + Vector3.BACK * 0.113 * end
			mesh.oval(tip - Vector3.UP * 0.085, Vector3(0.07, 0.032, 0.074), NAVY)
			mesh.rail(tip, tip - Vector3.UP * 0.094, 0.025, RUBBER)
		mesh.rail(grip - Vector3.BACK * 0.12, grip + Vector3.BACK * 0.12, 0.029, RUBBER)
		mesh.rail(grip - Vector3.BACK * 0.07, grip + Vector3.BACK * 0.07, 0.031, Color("405071"))
	# White piping around the widest point.
	var piping := TorusMesh.new()
	piping.inner_radius = 0.854
	piping.outer_radius = 0.875
	piping.rings = ring.rings
	piping.ring_segments = 6
	mesh.add(piping, Color.WHITE, centre)
	mesh.finish(parent, 0.54)
