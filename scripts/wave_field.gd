class_name WaveField
extends RefCounted
## Real-time water surface, solved on the CPU in the boat's moving frame.
##
## Linear dispersive long-wave (Boussinesq-type) equation:
##
##     (1 - B*lap) h_tt = c^2 * lap(h + p)
##
## p is the pressure footprint of the hull. Because of the dispersion term, long
## waves outrun short ones, so the V-shaped wake with its curling side crests
## comes out of the solver; nothing about the wake is drawn or keyframed.
##
## Tricks that keep this cheap enough for single-threaded GDScript on a phone:
##  * One step is taken each time the boat advances exactly one cell, so moving
##    with the boat is a lossless one-row array shift (no numerical diffusion).
##  * The implicit operator is factorised into x and z. Each factor is an exact
##    pair of recursive (forward/backward) filters instead of an iterative solve.
##  * Four 20-column strips are packed in the lanes of a Vector4 and solved at
##    once. The GPU unpacks the same layout, so uploads need no conversion.
##  * A step is split in three stages spread over the frames between two steps.
##
## Rider physics and the water shader read this same field.

const DX := 0.5
const LANE := 20
const COLS := LANE * 4
const ROWS := 72
const N := LANE * ROWS
const X0 := -19.75 ## x of column 0
const Z0 := -5.5 ## z of row 0; the tow pylon is z = 0, +z points backwards

const DEPTH := 1.0
const DISPERSION := 0.25
const DAMPING := 0.1
const FOAM_LIFE := 0.9

var speed := 10.0
var crest_scale := 1.0
var prev := PackedVector4Array()
var cur := PackedVector4Array()
var prev_foam := PackedVector4Array()
var cur_foam := PackedVector4Array()
var phase := 0.0
var steps := 0
var stepped := false ## true during the frame in which cur changed

var _h := PackedVector4Array()
var _v := PackedVector4Array()
var _a := PackedVector4Array()
var _f := PackedVector4Array()
var _src := PackedVector4Array()
var _fwd_end := PackedVector4Array()
var _back_end := PackedVector4Array()
var _edge := PackedVector4Array()
var _blank := PackedVector4Array()
var _stage := 0
var _r := 0.0
var _hits: Array[Vector4] = []
var _foam_hits: Array[Vector4] = []


func _init() -> void:
	for arr: PackedVector4Array in [prev, cur, prev_foam, cur_foam, _h, _v, _a, _f, _src]:
		arr.resize(N)
	_fwd_end.resize(ROWS)
	_back_end.resize(ROWS)
	_blank.resize(LANE)
	_edge.resize(LANE)
	for i in LANE:
		var e := Vector4.ONE
		if i < 8:
			e.x = lerpf(0.72, 1.0, i / 8.0)
		if i >= LANE - 8:
			e.w = lerpf(0.72, 1.0, (LANE - 1 - i) / 8.0)
		_edge[i] = e
	var b := DISPERSION / (DX * DX)
	_r = ((1.0 + 2.0 * b) - sqrt(1.0 + 4.0 * b)) / (2.0 * b)


## Sets boat speed (m/s) and how hard the hull works the water.
func configure(boat_speed: float, wake_strength: float) -> void:
	speed = boat_speed
	# Approximate crest at rope length. Normalize whitewater across gears
	# and slalom speeds without changing the simulated height or velocity.
	crest_scale = maxf(0.25, 1.15 * (wake_strength / 3.5) * (10.0 / speed))
	var p := PackedFloat32Array()
	p.resize(COLS * ROWS)
	for j in ROWS:
		var zz := (j * DX - 5.0) / 2.0
		for i in COLS:
			p[j * COLS + i] = -wake_strength * exp(-zz * zz) / (1.0 + exp((absf(X0 + i * DX) - 1.2) / 0.25))
	var k := 9.81 * DEPTH / (DX * DX)
	for j in ROWS:
		for i in COLS:
			var c := p[j * COLS + i]
			var l := p[j * COLS + maxi(i - 1, 0)] + p[j * COLS + mini(i + 1, COLS - 1)] \
				+ p[maxi(j - 1, 0) * COLS + i] + p[mini(j + 1, ROWS - 1) * COLS + i] - 4.0 * c
			_poke(_src, i, j, l * k)


func reset() -> void:
	for arr: PackedVector4Array in [prev, cur, prev_foam, cur_foam, _h, _v, _a, _f, _fwd_end, _back_end]:
		arr.fill(Vector4.ZERO)
	_hits.clear()
	_foam_hits.clear()
	phase = 0.0
	_stage = 0


## Runs steps without interpolation, to have a developed wake at start-up.
func warm_up(count: int) -> void:
	for n in count:
		_finish_step()


func advance(dt: float) -> void:
	stepped = false
	phase += dt * speed / DX
	while phase >= 1.0:
		phase -= 1.0
		_finish_step()
	# One stage per frame at most, unless frames are long.
	if _stage < 3 and phase > _stage * 0.25 + 0.1:
		_run_stage()


## Pushes water down at a point (and up around it, so volume is conserved).
func push(x: float, z: float, strength: float, radius: float) -> void:
	_hits.append(Vector4(x, z, strength, radius))


func add_foam(x: float, z: float, amount: float, radius: float) -> void:
	_foam_hits.append(Vector4(x, z, amount, radius))


func height(x: float, z: float) -> float:
	var fx := (x - X0) / DX
	var fz := (z - Z0) / DX
	if fx < 0.0 or fz < 0.0 or fx >= COLS - 1 or fz >= ROWS - 1:
		return 0.0
	var i := int(fx)
	var j := int(fz)
	fx -= i
	fz -= j
	var i2 := i + 1
	var la := i / LANE
	var lb := i2 / LANE
	var a := j * LANE + i % LANE
	var b := j * LANE + i2 % LANE
	var h0 := lerpf(lerpf(prev[a][la], prev[b][lb], fx), lerpf(prev[a + LANE][la], prev[b + LANE][lb], fx), fz)
	var h1 := lerpf(lerpf(cur[a][la], cur[b][lb], fx), lerpf(cur[a + LANE][la], cur[b + LANE][lb], fx), fz)
	return lerpf(h0, h1, phase)


## Height then foam, laid out as an RGBAF image LANE wide and 2*ROWS high.
func texture_bytes() -> PackedByteArray:
	var all := cur.duplicate()
	all.append_array(cur_foam)
	return all.to_byte_array()


func _finish_step() -> void:
	while _stage < 3:
		_run_stage()
	_stage = 0
	prev = cur
	cur = _h.duplicate()
	prev_foam = cur_foam
	cur_foam = _f.duplicate()
	steps += 1
	stepped = true


func _run_stage() -> void:
	match _stage:
		0: _stage_laplacian()
		1: _stage_filter()
		2: _stage_integrate()
	_stage += 1


func _shift(arr: PackedVector4Array) -> PackedVector4Array:
	var out := _blank.duplicate()
	out.append_array(arr.slice(0, N - LANE))
	return out


## Advect one row, then a = c^2 lap(h + p), with the forward x filter inline.
func _stage_laplacian() -> void:
	_h = _shift(_h)
	_v = _shift(_v)
	_f = _shift(_f)
	_apply_hits()
	var h := _h
	var a := _a
	var src := _src
	var k := 9.81 * DEPTH / (DX * DX)
	var r := _r
	var s := 1.0 - r
	var last := LANE - 1
	for j in ROWS:
		var o := j * LANE
		var up := maxi(j - 1, 0) * LANE
		var dn := mini(j + 1, ROWS - 1) * LANE
		var e := h[o + last]
		var left := Vector4(h[o].x, e.x, e.y, e.z)
		var c := h[o]
		e = h[o]
		var wrap := Vector4(e.y, e.z, e.w, h[o + last].w)
		e = _fwd_end[j]
		var f := Vector4(0.0, e.x, e.y, e.z)
		for i in last:
			var right := h[o + i + 1]
			f = ((left + right + h[up + i] + h[dn + i] - c * 4.0) * k + src[o + i]) * s + f * r
			a[o + i] = f
			left = c
			c = right
		f = ((left + wrap + h[up + last] + h[dn + last] - c * 4.0) * k + src[o + last]) * s + f * r
		a[o + last] = f
		_fwd_end[j] = f


## Backward x filter and forward z filter.
func _stage_filter() -> void:
	var a := _a
	var r := _r
	var s := 1.0 - r
	for j in ROWS:
		var o := j * LANE
		var e := _back_end[j]
		var g := Vector4(e.y, e.z, e.w, 0.0)
		if j == 0:
			for i in range(LANE - 1, -1, -1):
				g = a[o + i] * s + g * r
				a[o + i] = g * s
		else:
			for i in range(LANE - 1, -1, -1):
				g = a[o + i] * s + g * r
				a[o + i] = g * s + a[o + i - LANE] * r
		_back_end[j] = g


## Backward z filter, then symplectic Euler for velocity and height.
func _stage_integrate() -> void:
	var a := _a
	var v := _v
	var h := _h
	var f := _f
	var r := _r
	var s := 1.0 - r
	var dt := DX / speed
	var damp := exp(-DAMPING * dt)
	var fade := exp(-dt / FOAM_LIFE)
	var crest_start := Vector4.ONE * (0.73 * crest_scale)
	var aeration := 0.38 / crest_scale
	var below := _blank.duplicate()
	for j in range(ROWS - 1, -1, -1):
		var o := j * LANE
		for i in LANE:
			var q := o + i
			var acc := a[q] * s + below[i] * r
			below[i] = acc
			var vel := (v[q] + acc * dt) * _edge[i] * damp
			v[q] = vel
			h[q] = (h[q] + vel * dt) * _edge[i]
			# Whitewater shed by high crests travels downstream, decaying
			# independently of the wave that formed it. Only the foam changes.
			var breaking := ((h[q] - crest_start) * aeration).clampf(0.0, 0.17)
			f[q] = (f[q] * fade).max(breaking)


func _apply_hits() -> void:
	# Propeller wash
	_stamp_foam(0.0, 2.6, 1.0, 0.8)
	_stamp_foam(-0.8, 2.6, 0.7, 0.5)
	_stamp_foam(0.8, 2.6, 0.7, 0.5)
	for hit in _hits:
		var rad := hit.w
		var ci := int(round((hit.x - X0) / DX))
		var cj := int(round((hit.y - Z0) / DX))
		var reach := int(ceil(rad * 2.2 / DX))
		for j in range(maxi(cj - reach, 0), mini(cj + reach, ROWS - 1) + 1):
			for i in range(maxi(ci - reach, 0), mini(ci + reach, COLS - 1) + 1):
				var dx := (X0 + i * DX - hit.x) / rad
				var dz := (Z0 + j * DX - hit.y) / rad
				var d2 := dx * dx + dz * dz
				_poke(_v, i, j, _peek(_v, i, j) - hit.z * (1.0 - d2) * exp(-d2))
	_hits.clear()
	for hit in _foam_hits:
		_stamp_foam(hit.x, hit.y, hit.z, hit.w)
	_foam_hits.clear()


func _stamp_foam(x: float, z: float, amount: float, rad: float) -> void:
	var ci := int(round((x - X0) / DX))
	var cj := int(round((z - Z0) / DX))
	var reach := int(ceil(rad * 1.6 / DX))
	for j in range(maxi(cj - reach, 0), mini(cj + reach, ROWS - 1) + 1):
		for i in range(maxi(ci - reach, 0), mini(ci + reach, COLS - 1) + 1):
			var dx := (X0 + i * DX - x) / rad
			var dz := (Z0 + j * DX - z) / rad
			_poke(_f, i, j, maxf(_peek(_f, i, j), amount * exp(-dx * dx - dz * dz)))


func _peek(arr: PackedVector4Array, i: int, j: int) -> float:
	return arr[j * LANE + i % LANE][i / LANE]


func _poke(arr: PackedVector4Array, i: int, j: int, value: float) -> void:
	var q := j * LANE + i % LANE
	var c := arr[q]
	c[i / LANE] = value
	arr[q] = c
