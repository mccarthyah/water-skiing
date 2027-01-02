class_name PaddleCraft
extends Node3D
## Hull and paddlers share the pitch and roll of the local surface.

const RUBBER := Color("14181c")
const WEBBING := Color("22282e")
const STEEL := Color("aab2b8")
const GOLD := Color("f2a900")
const RED := Color("b3200f")
const CARBON := Color("1b1e22")
# Vest, helmet and skin for each seat.
const CREW := [
	[Color("d9480f"), Color("e9ecec"), Color("dd9c76")],
	[Color("1769aa"), Color("d7261e"), Color("8d5a3c")],
	[Color("c9a400"), Color("20262c"), Color("e8b48f")],
	[Color("2b7a3d"), Color("f0b400"), Color("b87850")],
]
const SOLO := [Color("c22f1b"), Color("1e6fb0"), Color("dd9c76")]

var _crew: Array[Paddler] = []
var _phase := 0.0


func build(kayak: bool) -> void:
	if kayak:
		_kayak()
		_paddler(Vector3(0, 0.115, 0.12), 0, SOLO)
	else:
		_raft()
		for row in 2:
			for side: float in [-1, 1]:
				_paddler(Vector3(side * 0.74, 0.59, -0.60 + row * 1.2), side, CREW[_crew.size()])
	stroke(0, false, false, 0)


## Browsers can take seconds to compile each new lit shader, so every part
## here uses the plain material from ModelMesh.
func _part(parent: Node3D, m: ModelMesh, roughness: float, metallic := 0.0) -> void:
	var node := m.finish(parent, roughness, metallic)
	if metallic > 0.0:
		# Rings, bolts and valves are too small for their shadows to show.
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Round cord or webbing swept through a list of points, as one thin tube.
static func _cord(m: ModelMesh, path: Array, radius: float, color: Color) -> void:
	const SIDES := 6
	var last := path.size() - 1
	var looped := (path[0] as Vector3).is_equal_approx(path[last])
	var rings := []
	var across := Vector3.ZERO
	for i in path.size():
		var before: Vector3 = path[i - 1] if i else path[last - 1] if looped else path[0]
		var after: Vector3 = path[i + 1] if i < last else path[1] if looped else path[last]
		var along := before.direction_to(after)
		# Carry the last frame round each bend, so the tube never twists.
		if i == 0:
			across = along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT)
		across = (across - along * across.dot(along)).normalized()
		var up := across.cross(along)
		var ring := []
		for k in SIDES + 1:
			var a := TAU * k / SIDES
			ring.append(path[i] + radius * (cos(a) * across + sin(a) * up))
		rings.append(ring)
	m.add(Toon.loft(rings, [Color.WHITE]), color)


## Half width, keel depth and deck height of the creek boat at t from -1 to 1.
static func _lines(t: float) -> Vector3:
	var a := absf(t)
	var plan := pow(maxf(0.0, 1.0 - pow(a, 2.5)), 0.62)
	var rocker := 0.27 * pow(a, 2.7) if t < 0.0 else 0.2 * pow(a, 2.9)
	var deck := 0.215 + (0.12 if t < 0.0 else 0.06) * smoothstep(0.1, 0.75, a) + 0.05 * exp(-pow((t + 0.36) * 4.0, 2.0))
	# Round the ends off in profile as well as in plan.
	var keel := -0.145 + rocker
	var middle := lerpf(keel, deck, 0.52)
	var blunt := sqrt(maxf(0.0, 1.0 - pow(a, 12.0)))
	return Vector3(0.352 * plan, lerpf(middle, keel, blunt), lerpf(middle, deck, blunt))


static func _deck_height(x: float, z: float) -> float:
	var line := _lines(z / 1.42)
	var across := clampf(x / maxf(line.x, 0.01), -1.0, 1.0)
	return lerpf(_seam(line), line.z, pow(1.0 - across * across, 0.62))


static func _seam(line: Vector3) -> float:
	return lerpf(line.y, line.z, 0.52)


## A rotomoulded creek boat: hard chines, domed deck and rounded ends.
func _kayak() -> void:
	const RINGS := 44
	const SIDES := 32
	var shell := ModelMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hull := []
	for j in RINGS + 1:
		var t := -cos(PI * j / RINGS)
		var line := _lines(clampf(t, -0.9985, 0.9985))
		var seam := _seam(line)
		for i in SIDES + 1:
			var a := TAU * i / SIDES
			var c := cos(a)
			var s := sin(a)
			# Boxy below the seam, domed above it.
			var x := line.x * signf(c) * pow(absf(c), 0.55 if s < 0.0 else 0.9)
			var y := seam + ((line.z - seam) * pow(s, 1.1) if s > 0.0 else (line.y - seam) * pow(-s, 0.72))
			hull.append(Vector3(x, y, t * 1.42))
			# Moulded swirl from yellow to orange at both ends.
			var fade := smoothstep(0.32, 0.86, absf(t) + 0.10 * sin(a * 2.0 + t * 9.0))
			var color := GOLD.lerp(Color("d1420c"), fade)
			if s < -0.72:
				color = color.darkened(0.25) # scuffed underside
			st.set_color(color)
			st.set_smooth_group(0)
			st.add_vertex(hull.back())
	for j in RINGS:
		for i in SIDES:
			var k := j * (SIDES + 1) + i
			for index in [k, k + 1, k + SIDES + 1, k + 1, k + SIDES + 2, k + SIDES + 1]:
				st.add_index(index)
	st.generate_normals()
	var skin := st.commit()
	shell.add(skin, Color.WHITE)
	shell._colours = skin.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	_part(self, shell, 0.3)

	# Cockpit coaming and a stretched neoprene spray deck.
	var soft := ModelMesh.new()
	var rings := []
	for row: Array in [[1.0, 0.012], [1.07, 0.03], [1.05, 0.052], [0.99, 0.058], [0.84, 0.066], [0.72, 0.078], [0.59, 0.11], [0.585, 0.15]]:
		var ring := []
		for i in 33:
			var a := TAU * i / 32.0
			var p := Vector3(0.235 * row[0] * cos(a), 0, 0.06 + 0.375 * row[0] * sin(a))
			if row[0] < 0.6:
				# The waist tunnel, just below the vest.
				p.x = 0.212 * cos(a)
				p.z = 0.10 + 0.178 * sin(a)
			p.y = lerpf(_deck_height(p.x, p.z), 0.235, smoothstep(1.05, 0.7, row[0])) + row[1]
			ring.append(p)
		rings.append(ring)
	soft.add(Toon.loft(rings, [Color.WHITE]), Color("1d2329"))
	var rim := []
	for i in 33:
		var a := TAU * i / 32.0
		var x := 0.252 * cos(a)
		var z := 0.06 + 0.402 * sin(a)
		rim.append(Vector3(x, _deck_height(x, z) + 0.035, z))
	_cord(soft, rim, 0.013, RUBBER)
	# Pull tab on the front of the spray deck.
	_cord(soft, [Vector3(-0.022, 0.31, -0.29), Vector3(-0.026, 0.335, -0.40), Vector3(0.026, 0.335, -0.40), Vector3(0.022, 0.31, -0.29)], 0.008, Color("d1420c"))
	_part(self, soft, 0.82)

	var gear := ModelMesh.new()
	var metal := ModelMesh.new()
	# Bolted grab handles at each end, and a safety bar behind the cockpit.
	for z: float in [-1.08, 1.08, 0.62]:
		var wide := 0.0 if absf(z) > 1.0 else 0.07
		var run := 0.085 if wide == 0.0 else 0.0
		var a := Vector3(-wide, _deck_height(-wide, z - run), z - run)
		var b := Vector3(wide, _deck_height(wide, z + run), z + run)
		var lift := Vector3(0, 0.045, 0)
		_cord(gear if wide == 0.0 else metal, [a, a.lerp(b, 0.18) + lift, a.lerp(b, 0.82) + lift, b], 0.011, RUBBER if wide == 0.0 else STEEL)
		for p: Vector3 in [a, b]:
			metal.oval(p, Vector3(0.017, 0.009, 0.017), STEEL)
	# Elastic deck lines crossing through four eyelets, holding a throw bag.
	var eyes := []
	for z: float in [0.60, 0.92]:
		for x: float in [-0.17, 0.17]:
			eyes.append(Vector3(x, _deck_height(x, z) + 0.012, z))
			metal.oval(eyes.back(), Vector3(0.014, 0.011, 0.014), STEEL)
	for pair: Array in [[0, 3], [1, 2]]:
		var middle: Vector3 = eyes[pair[0]].lerp(eyes[pair[1]], 0.5)
		middle.y = _deck_height(0, middle.z) + 0.115
		_cord(gear, [eyes[pair[0]], middle, eyes[pair[1]]], 0.006, Color("333b42"))
	var bag := Vector3(0, _deck_height(0, 0.77) + 0.052, 0.77)
	gear.rail(bag - Vector3(0.125, 0, 0), bag + Vector3(0.10, 0, 0), 0.052, Color("b3200f"))
	gear.rail(bag + Vector3(0.10, 0, 0), bag + Vector3(0.135, 0, 0), 0.043, Color("e4dfd0"))
	# Mould seam and the hip-pad bolts through the hull.
	for x: float in [-1, 1]:
		var seam := []
		for j in range(2, 39):
			var t := -cos(PI * j / 40.0)
			var line := _lines(t)
			seam.append(Vector3(x * line.x * 1.003, _seam(line), t * 1.42))
		_cord(gear, seam, 0.005, Color("8d4a06"))
		for z: float in [-0.12, 0.02, 0.30]:
			var line := _lines(z / 1.42)
			metal.oval(Vector3(x * line.x, _seam(line) + 0.035, z), Vector3(0.006, 0.012, 0.012), STEEL)
	_part(self, gear, 0.7)
	_part(self, metal, 0.3, 0.85)


## Centre line of the raft's tube. Both ends kick up over the waves.
static func _collar(a: float) -> Vector3:
	return Vector3(0.80 * signf(cos(a)) * pow(absf(cos(a)), 0.50),
		0.20 + 0.25 * pow(absf(sin(a)), 7.0), 1.72 * signf(sin(a)) * pow(absf(sin(a)), 0.86))


## Outward direction of the tube, level with the water.
static func _outward(a: float) -> Vector3:
	var along := _collar(a + 0.01) - _collar(a - 0.01)
	return Vector3(along.z, 0, -along.x).normalized()


func _raft() -> void:
	const TUBE := 0.265
	const TURNS := 120
	const SIDES := 24
	var fabric := ModelMesh.new()
	var bands := []
	var colors := []
	# Coated fabric panels, with taped seams and a dark rubbing strip outside.
	for j in TURNS + 1:
		var a := TAU * j / TURNS
		var seam := j % 10 == 5
		var ring := []
		for i in SIDES + 1:
			var b := TAU * i / SIDES
			var r := TUBE + (0.004 if seam else 0.0)
			ring.append(_collar(a) + r * (cos(b) * _outward(a) + sin(b) * Vector3.UP))
		bands.append(ring)
	for i in SIDES:
		var b := (i + 0.5) / SIDES * 360.0
		colors.append(Color("22272b") if b < 22.0 or b > 300.0 else Color("c9301a") if b < 115.0 or b > 200.0 else Color("a92616"))
	var tube := Toon.loft(bands, colors)
	fabric.add(tube, Color.WHITE)
	fabric._colours = tube.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	for j in 12:
		var a := TAU * (j * 10 + 5) / TURNS
		var tape := []
		for i in 17:
			var b := TAU * i / 16.0
			tape.append(_collar(a) + (TUBE + 0.002) * (cos(b) * _outward(a) + sin(b) * Vector3.UP))
		_cord(fabric, tape, 0.007, Color("8f1f11"))
	# Two inflated thwarts with a collar where each meets the tubes.
	for z: float in [-0.36, 0.84]:
		fabric.rail(Vector3(-0.66, 0.27, z), Vector3(0.66, 0.27, z), 0.175, Color("3a434b"))
		for x: float in [-1, 1]:
			fabric.rail(Vector3(x * 0.55, 0.27, z), Vector3(x * 0.60, 0.27, z), 0.186, Color("2a3137"))
	_part(self, fabric, 0.52)

	# Drop-stitched floor with inflated ribs, laced to the tubes.
	var floor_mesh := ModelMesh.new()
	floor_mesh.oval(Vector3(0, 0.05, 0), Vector3(0.80, 0.10, 1.62), Color("30383f"))
	for i in 7:
		var x := (i - 3) * 0.17
		var end := 1.42 - 0.9 * x * x
		floor_mesh.add(Toon.ball(1.0), Color("4b565f"), Vector3(x, 0.115, 0), Basis.from_scale(Vector3(0.088, 0.062, end)))
	_part(self, floor_mesh, 0.75)

	var gear := ModelMesh.new()
	var metal := ModelMesh.new()
	# Safety line through D-rings, sagging a little between them.
	var line := []
	const RINGS := 14
	for j in RINGS:
		for k in 4:
			var a := TAU * (j + k / 4.0) / RINGS
			var sag := 0.16 * k * (4 - k) / 16.0
			var angle := 0.30 - sag * 1.7
			var p := _collar(a) + (TUBE + 0.020 + 0.015 * sin(k * PI / 4.0)) * (cos(angle) * _outward(a) + sin(angle) * Vector3.UP)
			line.append(p)
			if k == 0:
				var out := _outward(a)
				var up := (cos(0.42) * out + sin(0.42) * Vector3.UP).normalized()
				var along := Vector3.UP.cross(out)
				var frame := Basis(along, up, along.cross(up))
				gear.add(Toon.ball(1.0), Color("1f2428"), _collar(a) + up * TUBE, frame * Basis.from_scale(Vector3(0.075, 0.012, 0.06)))
				var ring := []
				for n in 9:
					var turn := TAU * n / 8.0
					ring.append(p + along * 0.026 * cos(turn) + Vector3.UP * 0.026 * sin(turn))
				_cord(metal, ring, 0.0045, STEEL)
	line.append(line[0])
	_cord(gear, line, 0.0085, Color("d8c25a"))
	# Webbing handles at bow and stern, and on both sides.
	for a: float in [PI * 0.5 - 0.22, PI * 0.5 + 0.22, -PI * 0.5 - 0.22, -PI * 0.5 + 0.22]:
		var centre := _collar(a) + Vector3.UP * TUBE
		var along := Vector3.UP.cross(_outward(a))
		_cord(gear, [centre - along * 0.11, centre - along * 0.07 + Vector3.UP * 0.045, centre + along * 0.07 + Vector3.UP * 0.045, centre + along * 0.11], 0.013, WEBBING)
	# Inflation valves, a throw bag and a strapped-down dry bag.
	for a: float in [0.62, PI - 0.62, -0.62, PI + 0.62]:
		var up := (Vector3.UP * 0.9 - _outward(a) * 0.45).normalized()
		var at := _collar(a) + up * TUBE
		gear.rail(at - up * 0.01, at + up * 0.014, 0.036, RUBBER)
		metal.rail(at + up * 0.014, at + up * 0.02, 0.021, STEEL)
	gear.rail(Vector3(-0.27, 0.27, 1.24), Vector3(0.24, 0.27, 1.24), 0.125, Color("c98a00"))
	gear.oval(Vector3(-0.27, 0.27, 1.24), Vector3(0.05, 0.125, 0.125), Color("a87200"))
	gear.rail(Vector3(0.24, 0.27, 1.24), Vector3(0.33, 0.27, 1.24), 0.07, Color("a87200"))
	for x: float in [-0.13, 0.12]:
		gear.rail(Vector3(x - 0.013, 0.27, 1.24), Vector3(x + 0.013, 0.27, 1.24), 0.129, WEBBING)
	gear.rail(Vector3(-0.13, 0.22, -1.08), Vector3(0.10, 0.22, -1.08), 0.07, Color("1769aa"))
	gear.rail(Vector3(0.10, 0.22, -1.08), Vector3(0.14, 0.22, -1.08), 0.058, Color("e4dfd0"))
	_part(self, gear, 0.72)
	_part(self, metal, 0.28, 0.85)


func _paddler(seat: Vector3, side: float, kit: Array) -> void:
	var person := Paddler.new()
	add_child(person)
	person.dress(kit)
	person.seat = seat
	person.side = side
	person.paddle = Node3D.new()
	person.add_child(person.paddle)
	_crew.append(person)
	var shaft := ModelMesh.new()
	var blades := ModelMesh.new()
	if side == 0.0:
		shaft.rail(Vector3(-0.80, 0, 0), Vector3(0.80, 0, 0), 0.0155, CARBON)
		for s: float in [-1, 1]:
			shaft.rail(Vector3(s * 0.24, 0, 0), Vector3(s * 0.42, 0, 0), 0.0172, Color("2d3339"))
			shaft.rail(Vector3(s * 0.56, 0, 0), Vector3(s * 0.575, 0, 0), 0.026, RUBBER) # drip ring
			_blade(blades, s, 0.60, 0.46, 0.105, Color("d1420c"))
	else:
		shaft.rail(Vector3.ZERO, Vector3(1.06, 0, 0), 0.0165, Color("b9bec2"))
		shaft.rail(Vector3(0.50, 0, 0), Vector3(0.80, 0, 0), 0.0185, Color("2d3339"))
		shaft.rail(Vector3(0, 0, -0.055), Vector3(0, 0, 0.055), 0.017, RUBBER)
		shaft.oval(Vector3(0.02, 0, 0), Vector3(0.035, 0.018, 0.024), RUBBER)
		_blade(blades, 1.0, 1.0, 0.48, 0.10, GOLD)
	_part(person.paddle, shaft, 0.34)
	_part(person.paddle, blades, 0.42)
	# Too thin to shade itself without speckling.
	(person.paddle.get_child(1) as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## A cupped blade with a rounded tip and a spine running out of the shaft.
static func _blade(m: ModelMesh, dir: float, start: float, length: float, half: float, color: Color) -> void:
	const ROWS := 14
	const SIDES := 16
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for j in ROWS + 1:
		var t := float(j) / ROWS
		var width := half * pow(sin(PI * clampf(0.07 + 0.80 * pow(t, 0.8), 0, 1)), 0.55)
		width *= sqrt(maxf(0.0, 1.0 - pow(maxf(0.0, t - 0.72) / 0.28, 2.0)))
		var spine := 0.017 * (1.0 - smoothstep(0.0, 0.8, t))
		for i in SIDES + 1:
			var a := TAU * i / SIDES
			var across := cos(a) * cos(a)
			var cup := 0.028 * (across - 0.4) * sin(PI * t)
			var thick := (0.006 + spine * pow(1.0 - across, 3.0)) * (1.0 if j < ROWS else 0.0)
			st.add_vertex(Vector3(dir * (start + length * t), width * cos(a), cup + thick * sin(a)))
	# A cupped shape has no inside point to face away from, so wind it by hand.
	for j in ROWS:
		for i in SIDES:
			var k := j * (SIDES + 1) + i
			var next := k + SIDES + 1
			for index: int in [k, k + 1, next, k + 1, next + 1, next] if dir > 0.0 else [k, next, k + 1, k + 1, next, next + 1]:
				st.add_index(index)
	st.generate_normals()
	m.add(st.commit(), color)
	m.rail(Vector3(dir * (start - 0.05), 0, 0), Vector3(dir * (start + 0.05), 0, 0), 0.0175, CARBON)


func stroke(dt: float, power: bool, brace: bool, steer: float) -> void:
	_phase += dt * (6.8 if power else 3.8)
	for person in _crew:
		# The raft paddles in time, with the stern pair a beat behind.
		person.row(_phase - maxf(person.seat.z, 0.0) * 0.3, 1.0 if power else 0.0, brace, steer)
