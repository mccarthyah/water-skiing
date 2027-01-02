class_name Water
extends MeshInstance3D
## Draws the WaveField with half-cell spacing across the wake and a skirt
## that stretches to the horizon.

enum Style { CARTOON, CEL_SHADED, REALISTIC, BIOLUMINESCENT }
const LABELS := ["CARTOON", "CEL-SHADED", "REALISTIC", "BIOLUMINESCENT"]
const OPAQUE := preload("res://shaders/water.gdshader")
const REFRACTIVE := preload("res://shaders/water_refractive.gdshader")

var spray := SpraySheet.new()
var turbulence: ImageTexture
var _mat := ShaderMaterial.new()
var _tex: Array[ImageTexture] = []
## Real whitewater reference textures: foam detail and water tint, baked from
## reference photos by tools/make_water_tex.py. Sampled by the shader to add
## real foam and river colour on top of the solved flow.
var _foam_tex: Texture2D
var _tint_tex: Texture2D
var _sun := Vector3(-0.52, 0.62, -0.58).normalized()
var _sun_color := Color("fff2dc")
var _front := 0
var _seen := -1
var _reflection: SubViewport
var _mirror: Camera3D
var _lake: Mesh
var _river: Mesh
## Wake crests from the paddle craft, packed as x, downstream, strength, age.
var _wake: PackedVector4Array = PackedVector4Array()


func setup(waves: WaveField, banks: Texture2D) -> void:
	# Build a non-uniform grid: fine spacing inside the solver region (with
	# half-cell offsets across the wake for the curling lip), coarse spacing
	# beyond it to the horizon. This keeps vertex count low while resolving
	# the wake and keeps the skirt stretching to the shore.
	var xs := PackedFloat32Array([-600, -250, -110, -60, -36, -25, -21])
	for i in WaveField.COLS:
		var x := WaveField.X0 + i * WaveField.DX
		xs.append(x)
		if x >= -9.25 and x < 9.25:
			xs.append(x + WaveField.DX * 0.5)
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
	# Two triangles per grid cell.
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
	_lake = am

	_mat.shader = OPAQUE
	_mat.set_shader_parameter("banks", banks)
	_mat.set_shader_parameter("bank_period", Scenery.PERIOD)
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
	add_child(spray)
	# One seamless noise field supplies turbulent foam, spray and wind normals.
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.043
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 4
	img = noise.get_seamless_image(256, 256)
	img.generate_mipmaps()
	turbulence = ImageTexture.create_from_image(img)
	_mat.set_shader_parameter("turbulence", turbulence)
	spray.material_override.set_shader_parameter("mist", turbulence)
	img.bump_map_to_normal_map(4.0)
	img.generate_mipmaps()
	_mat.set_shader_parameter("ripples", ImageTexture.create_from_image(img))
	# Real whitewater reference textures: foam detail and river tint, baked
	# from reference photos. The PNGs import as CompressedTexture2D with
	# mipmaps (set in the .import files), so the foam stays readable at distance.
	_foam_tex = load("res://assets/water/foam.png") as Texture2D
	_tint_tex = load("res://assets/water/tint.png") as Texture2D
	_mat.set_shader_parameter("water_foam", _foam_tex)
	_mat.set_shader_parameter("water_tint", _tint_tex)
	_mat.set_shader_parameter("sun_dir", _sun)
	_mat.set_shader_parameter("sun_color", _sun_color)


func _image(waves: WaveField) -> Image:
	return Image.create_from_data(WaveField.LANE, WaveField.ROWS * 2, false, Image.FORMAT_RGBAF, waves.texture_bytes())


func set_sun(dir: Vector3, color: Color) -> void:
	_sun = dir.normalized()
	_sun_color = color
	_mat.set_shader_parameter("sun_dir", _sun)
	_mat.set_shader_parameter("sun_color", _sun_color)


## A long strip for the canyon. The shader clamps its edges to the banks, and
## rows stretch with distance to keep the drops ahead in view.
func _river_mesh() -> Mesh:
	var zs := PackedFloat32Array()
	var z := 14.0
	while z > -330.0:
		zs.append(z)
		z -= 0.4 if z > -28.0 else 0.7 if z > -70.0 else 1.5 if z > -150.0 else 5.0
	const COLS := 59
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	for j in zs.size():
		for i in COLS:
			verts.append(Vector3((i - COLS / 2) * 0.5, 0, zs[j]))
			if j and i:
				var k := j * COLS + i
				idx.append_array(PackedInt32Array([k - COLS - 1, k - 1, k - COLS, k - COLS, k - 1, k]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = idx
	var strip := ArrayMesh.new()
	strip.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	strip.custom_aabb = AABB(Vector3(-300, -60, -340), Vector3(600, 70, 360))
	return strip


func set_rapids(flow: RiverFlow) -> void:
	mesh = _lake
	if flow:
		if not _river:
			_river = _river_mesh()
		mesh = _river
		_mat.set_shader_parameter("rapid_channel", ImageTexture.create_from_image(flow.channel()))
		_mat.set_shader_parameter("rapid_first", float(RiverFlow.FIRST))
		_mat.set_shader_parameter("rapid_field", ImageTexture.create_from_image(flow.field))
		_mat.set_shader_parameter("rapid_foam", ImageTexture.create_from_image(flow.foam))
		_mat.set_shader_parameter("rapid_scale", float(flow.cells_per_m))
		_mat.set_shader_parameter("rapid_height_scale", RiverFlow.SURFACE_SCALE)
	_mat.set_shader_parameter("rapids", flow != null)
	spray.visible = flow == null


## Use the exact same moving frame as the rocks. Each row describes the centre
## and lateral axis every four metres, from 16 m upstream of the paddler.
func align_rapids(canyon: Canyon) -> void:
	var rows := PackedVector4Array()
	rows.resize(89)
	for i in rows.size():
		var pose := canyon.course_transform(0, 16.0 - 4.0 * i)
		rows[i] = Vector4(pose.origin.x, pose.origin.z, pose.basis.x.x, pose.basis.x.z)
	_mat.set_shader_parameter("rapid_rows", rows)


func set_style(weights: Vector4, camera: Camera3D) -> void:
	_mat.set_shader_parameter("styles", weights)
	spray.set_style(weights)
	var enabled := weights.z > 0.0 and get_viewport().scaling_3d_scale >= 0.7
	var shader := REFRACTIVE if enabled else OPAQUE
	if _mat.shader != shader:
		_mat.shader = shader
	if enabled and not _reflection:
		# Share the scene, excluding the water itself from the reflected view.
		layers = 2
		_reflection = SubViewport.new()
		_reflection.gui_disable_input = true
		_reflection.positional_shadow_atlas_size = 0
		add_child(_reflection)
		_mirror = Camera3D.new()
		_mirror.cull_mask = 1
		_mirror.far = camera.far
		_reflection.add_child(_mirror)
		_mat.set_shader_parameter("lake_view", _reflection.get_texture())
	if _reflection:
		_reflection.render_target_update_mode = SubViewport.UPDATE_ALWAYS if enabled else SubViewport.UPDATE_DISABLED
		_mat.set_shader_parameter("reflect_scene", enabled)
		if enabled:
			_sync_reflection(camera)


func _sync_reflection(camera: Camera3D) -> void:
	# On slower devices keep the procedural sky and skip the second render.
	var vp := get_viewport()
	if vp.scaling_3d_scale < 0.7:
		_mat.shader = OPAQUE
		_reflection.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_mat.set_shader_parameter("reflect_scene", false)
		return
	var size := vp.get_visible_rect().size
	_reflection.size = Vector2i(448, roundi(448.0 * size.y / size.x))
	_mirror.fov = camera.fov
	# Mirror across the level water plane.
	var up := global_basis.y
	var pos := camera.global_position.bounce(up)
	var forward := (-camera.global_basis.z).bounce(up)
	_mirror.look_at_from_position(pos, pos + forward, up)


## Push the current wave field, shader parameters and spray sheet to the
## water material every frame. The field textures are double-buffered: only
## uploaded when the solver advanced, so a paused frame costs no update.
## wake carries the paddle craft's wake crests (x, downstream, strength, age).
func sync(waves: WaveField, travel: float, clock: float, shadow: Vector4, boat_shadow: Vector4, camera: Camera3D, bank_frame: Vector4, wake: PackedVector4Array = PackedVector4Array()) -> void:
	if waves.steps != _seen:
		_seen = waves.steps
		_front = 1 - _front ## swap the double-buffered field textures
		_tex[_front].update(_image(waves))
		_mat.set_shader_parameter("field_cur", _tex[_front])
		_mat.set_shader_parameter("field_prev", _tex[1 - _front])
	# Always push the per-frame uniforms the shader needs.
	_mat.set_shader_parameter("phase", waves.phase)
	_mat.set_shader_parameter("crest_scale", waves.crest_scale)
	_mat.set_shader_parameter("travel", travel)
	_mat.set_shader_parameter("clock", clock)
	_mat.set_shader_parameter("bank_frame", bank_frame)
	_mat.set_shader_parameter("wake_crests", wake)
	spray.material_override.set_shader_parameter("clock", clock)
	spray.draw_sheet()
	_mat.set_shader_parameter("rider_shadow", shadow)
	_mat.set_shader_parameter("boat_shadow", boat_shadow)
	_mat.set_shader_parameter("camera_pos", to_local(camera.global_position))
	if _reflection and _reflection.render_target_update_mode == SubViewport.UPDATE_ALWAYS:
		_sync_reflection(camera)
