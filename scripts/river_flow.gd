class_name RiverFlow
extends Resource
## Fixed course baked by tools/bake_rapids.gd. Keep the obstacles and their
## solution together so the race cannot draw a different set of boulders.
const SURFACE_SCALE := 0.65 # Keep rock crowns visible above the bow waves.

@export var rocks: PackedVector3Array # lateral position, downstream distance, radius
@export var cells_per_m: int
@export var grade: float # fall per metre of channel
@export var field: Image # local surface elevation, depth, lateral and downstream m/s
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
