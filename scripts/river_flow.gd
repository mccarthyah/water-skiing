class_name RiverFlow
extends Resource
## Fixed course baked by tools/bake_rapids.gd. Keep the obstacles, channel and
## their solution together so the race cannot draw a different river.
const SURFACE_SCALE := 0.55 # Keep rock crowns visible above the bow waves.
const FIRST := -80 # downstream distance of the first channel section

@export var rocks: PackedVector3Array # lateral position, downstream distance, radius
@export var cells_per_m: int
@export var levels: PackedFloat32Array # displayed river level at each metre
@export var widths: PackedFloat32Array # half the width at each metre
@export var field: Image # surface above the river level, depth, lateral and downstream m/s
@export var foam: Image


## Bilinear sampling matches the shader. RGBA holds elevation, water depth
## and the two velocity components in course coordinates.
func sample(x: float, downstream: float) -> Color:
	var u := clampf((field.get_width() - 1) * 0.5 + x * cells_per_m, 0, field.get_width() - 1)
	var v := clampf(downstream * cells_per_m, 0, field.get_height() - 1)
	var i := mini(int(u), field.get_width() - 2)
	var j := mini(int(v), field.get_height() - 2)
	var a := field.get_pixel(i, j).lerp(field.get_pixel(i + 1, j), u - i)
	var b := field.get_pixel(i, j + 1).lerp(field.get_pixel(i + 1, j + 1), u - i)
	return a.lerp(b, v - j)


## Mean height of the river above the finish pool, always falling downstream.
func level(downstream: float) -> float:
	return _along(levels, downstream)


func half_width(downstream: float) -> float:
	return _along(widths, downstream)


func _along(values: PackedFloat32Array, downstream: float) -> float:
	var at := clampf(downstream - FIRST, 0.0, values.size() - 1.001)
	var i := int(at)
	return lerpf(values[i], values[i + 1], at - i)


## Level and half width for the water shader. Full precision avoids terraces
## that half floats would cut into the tall end of the river.
func channel() -> Image:
	var data := PackedFloat32Array()
	for i in levels.size():
		data.append(levels[i])
		data.append(widths[i])
	return Image.create_from_data(levels.size(), 1, false, Image.FORMAT_RGF, data.to_byte_array())
