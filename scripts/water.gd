class_name Water
extends MeshInstance3D
## Draws the WaveField: one mesh vertex per solver cell, plus a skirt that
## stretches to the horizon.

var _mat := ShaderMaterial.new()
var _tex: Array[ImageTexture] = []
var _sun := Vector3(-0.52, 0.62, -0.58).normalized()
var _sun_color := Color("fff2dc")
var _front := 0
var _seen := -1


func setup(waves: WaveField) -> void:
	var xs := PackedFloat32Array([-600, -250, -110, -60, -36, -25, -21])
	for i in WaveField.COLS:
		xs.append(WaveField.X0 + i * WaveField.DX)
	xs.append_array(PackedFloat32Array([21, 25, 36, 60, 110, 250, 600]))
	var zs := PackedFloat32Array([-700, -350, -180, -100, -60, -38, -25, -16, -10.5, -7.5])
	for j in WaveField.ROWS:
		zs.append(WaveField.Z0 + j * WaveField.DX)
	zs.append_array(PackedFloat32Array([32, 40, 60]))
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	for z in zs:
		for x in xs:
			verts.append(Vector3(x, 0, z))
	var w := xs.size()
	for j in zs.size() - 1:
		for i in w - 1:
			var a := j * w + i
			idx.append_array(PackedInt32Array([a, a + 1, a + w, a + 1, a + w + 1, a + w]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	am.custom_aabb = AABB(Vector3(-600, -3, -700), Vector3(1200, 6, 800))
	mesh = am

	_mat.shader = preload("res://shaders/water.gdshader")
	material_override = _mat
	for t in 2:
		_tex.append(ImageTexture.create_from_image(_image(waves)))
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	noise.frequency = 0.05
	var img := noise.get_seamless_image(128, 128, true)
	img.convert(Image.FORMAT_L8)
	img.generate_mipmaps()
	_mat.set_shader_parameter("cells", ImageTexture.create_from_image(img))
	_mat.set_shader_parameter("sun_dir", _sun)
	_mat.set_shader_parameter("sun_color", _sun_color)


func _image(waves: WaveField) -> Image:
	return Image.create_from_data(WaveField.LANE, WaveField.ROWS * 2, false, Image.FORMAT_RGBAF, waves.texture_bytes())


func set_sun(dir: Vector3, color: Color) -> void:
	_sun = dir.normalized()
	_sun_color = color
	_mat.set_shader_parameter("sun_dir", _sun)
	_mat.set_shader_parameter("sun_color", _sun_color)


func sync(waves: WaveField, travel: float, clock: float, shadow: Vector4, boat_shadow: Vector4, cam: Vector3) -> void:
	if waves.steps != _seen:
		_seen = waves.steps
		_front = 1 - _front
		_tex[_front].update(_image(waves))
		_mat.set_shader_parameter("field_cur", _tex[_front])
		_mat.set_shader_parameter("field_prev", _tex[1 - _front])
	_mat.set_shader_parameter("phase", waves.phase)
	_mat.set_shader_parameter("travel", travel)
	_mat.set_shader_parameter("clock", clock)
	_mat.set_shader_parameter("rider_shadow", shadow)
	_mat.set_shader_parameter("boat_shadow", boat_shadow)
	_mat.set_shader_parameter("camera_pos", cam)
