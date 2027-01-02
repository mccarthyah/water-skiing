class_name Boat
extends Node3D
## Tow boat model. The tow pylon is at the origin; the bow points to -z.

var tower_tip := Vector3(0, 2.35, 0.1)
var _body: Node3D
var _original: Node3D
var _sport: Node3D
var _t := 0.0


func _ready() -> void:
	_body = Node3D.new()
	_original = _body
	add_child(_body)
	# half width, keel y, chine y, gunwale y at each station
	var stations := [
		[-4.0, 0.06, 0.62, 0.70, 0.86], [-3.5, 0.48, 0.25, 0.48, 0.84], [-2.7, 0.86, -0.02, 0.28, 0.80],
		[-1.5, 1.10, -0.16, 0.12, 0.76], [0.0, 1.18, -0.2, 0.04, 0.72], [2.3, 1.12, -0.2, 0.02, 0.70],
	]
	var rings := []
	for s: Array in stations:
		var z: float = s[0]
		var w: float = s[1]
		var mid := lerpf(s[3], s[4], 0.5)
		rings.append([
			Vector3(0, s[2], z), Vector3(-w * 0.86, s[3], z), Vector3(-w * 0.97, mid, z), Vector3(-w, s[4], z),
			Vector3(-w * 0.78, s[4] + 0.03, z), Vector3(w * 0.78, s[4] + 0.03, z),
			Vector3(w, s[4], z), Vector3(w * 0.97, mid, z), Vector3(w * 0.86, s[3], z), Vector3(0, s[2], z)])
	var white := Color("fdfcf4")
	var red := Color("ff5a5f")
	var navy := Color("23344d")
	Toon.add(_body, Toon.loft(rings, [navy, red, white, white, Color("e9dfc8"), white, white, red, navy]), Color.WHITE)
	Toon.add(_body, Toon.box(Vector3(1.55, 0.12, 2.9)), Color("6d5444"), Vector3(0, 0.71, 0.35))
	Toon.add(_body, Toon.box(Vector3(1.6, 0.42, 0.55)), white, Vector3(0, 0.92, 1.75))
	Toon.add(_body, Toon.box(Vector3(1.4, 0.12, 0.45)), red, Vector3(0, 1.16, 1.75))
	Toon.add(_body, Toon.box(Vector3(1.5, 0.08, 0.5)), Color("c99a6b"), Vector3(0, 0.12, 2.5))
	for x: float in [-0.42, 0.42]:
		Toon.add(_body, Toon.box(Vector3(0.5, 0.5, 0.14)), red, Vector3(x, 0.98, -0.1), Vector3(8, 0, 0))
	# Windscreen
	Toon.add(_body, Toon.box(Vector3(1.6, 0.42, 0.05)), Color("a8e6f5"), Vector3(0, 1.0, -1.25), Vector3(28, 0, 0))
	for x: float in [-1.0, 1.0]:
		Toon.add(_body, Toon.box(Vector3(0.05, 0.36, 1.0)), Color("a8e6f5"), Vector3(x * 0.92, 0.95, -0.75), Vector3(0, x * 7.0, 0))
	# Tower
	for x: float in [-1.0, 1.0]:
		for z: float in [-0.7, 0.75]:
			var leg := Toon.limb(_body, 0.05, navy)
			Toon.place(leg, Vector3(x * 1.05, 0.75, z), Vector3(x * 0.62, 2.25, 0.1), 0.0)
		Toon.add(_body, Toon.tube(0.13, 0.13, 0.4), red, Vector3(x * 0.62, 2.42, 0.1), Vector3(90, 0, 0))
	var bar := Toon.limb(_body, 0.06, navy)
	Toon.place(bar, Vector3(-0.68, 2.28, 0.1), Vector3(0.68, 2.28, 0.1), 0.0)
	Toon.add(_body, Toon.ball(0.09), Color("ffd84a"), tower_tip)
	Toon.add(_body, Toon.tube(0.05, 0.04, 0.7), Color("9fb3c8"), Vector3(0, 0.95, 0.1))
	_crew(Vector3(0.42, 0.95, -0.3), Color("3f7fd1"), Color("6b3e26"), 0.0)
	_crew(Vector3(-0.42, 0.95, -0.25), Color("ffd84a"), Color("f0d06a"), PI)
	# Flag
	Toon.add(_body, Toon.tube(0.02, 0.02, 0.9, 6), Color("9fb3c8"), Vector3(0.95, 1.1, 2.1))
	Toon.add(_body, Toon.box(Vector3(0.02, 0.26, 0.42)), Color("ff9f43"), Vector3(0.95, 1.4, 2.32))


func _crew(at: Vector3, shirt: Color, hair: Color, yaw: float) -> void:
	var n := Node3D.new()
	n.position = at
	n.rotation.y = yaw
	_body.add_child(n)
	Toon.place(Toon.limb(n, 0.18, shirt), Vector3.ZERO, Vector3(0, 0.38, 0), 0.2)
	Toon.add(n, Toon.ball(0.17), Color("f2b48c"), Vector3(0, 0.7, 0))
	Toon.add(n, Toon.ball(0.18, 0.8), hair, Vector3(0, 0.76, 0.04))
	for x: float in [-1.0, 1.0]:
		Toon.place(Toon.limb(n, 0.05, Color("f2b48c")), Vector3(x * 0.2, 0.36, 0), Vector3(x * 0.16, 0.2, -0.36))


func set_realistic(active: bool) -> void:
	if active and not _sport:
		_sport = Node3D.new()
		add_child(_sport)
		SportBoat.build(_sport)
	var next := _sport if active else _original
	if next != _body:
		next.transform = _body.transform
		_body.hide()
		next.show()
		_body = next


func tow_point(anchor: Vector3) -> Vector3:
	return _body.transform * anchor


## A planing hull heaves and trims a little as it crosses the chop.
## The hull leans into bends while the rider pulls on the tower.
func ride(dt: float, chop_bow: float, chop_stern: float, side_pull: float, turn_acceleration: float) -> void:
	_t += dt
	var k := 1.0 - exp(-6.0 * dt) ## exponential smoothing factor
	_body.position.y = lerpf(_body.position.y, (chop_bow + chop_stern) * 0.6 + 0.02 * sin(_t * 9.0), k)
	_body.rotation.x = lerpf(_body.rotation.x, 0.045 + (chop_bow - chop_stern) * 0.12, k)
	var bank := clampf(turn_acceleration * 0.035, -0.11, 0.11)
	_body.rotation.z = lerpf(_body.rotation.z, bank - side_pull * 0.05, k)
