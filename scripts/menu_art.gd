class_name MenuArt
extends RefCounted
## Menu artwork is independent of labels, scores and input hit areas.

enum Glyph { PAD, SOUND, MUTED, WAVE, CEL, LAKE, MOON, PLAY, PAUSE, CUP, HOME }

const ICONS := preload("res://assets/menu/icons.svg")
const TITLES := preload("res://assets/menu/titles.png")
const MODES := preload("res://assets/menu/modes.png")
const GEAR := preload("res://assets/menu/gear.png")
const NEW_GAME := preload("res://assets/menu/new_game.png")
const WHITEWATER := preload("res://assets/menu/whitewater.png")
const NAVY := Color("091d39")
const SLATE := Color("173759")
const CLOUD := Color("cbe7fc")
const SUN := Color("ffda4c")


static func region(source: Texture2D, rect: Rect2) -> AtlasTexture:
	var texture := AtlasTexture.new()
	texture.atlas = source
	texture.region = rect
	texture.filter_clip = true
	return texture


static func glyph(id: int) -> AtlasTexture:
	return region(ICONS, Rect2(id * 96, 0, 96, 96))


static func wordmark() -> AtlasTexture:
	return region(TITLES, Rect2(0, 476, 1774, 400))


static func equipment(id: int) -> AtlasTexture:
	if id < 2:
		return artwork(id)
	return region(GEAR, Rect2(4, 5 + (id - 2) * 512, 1016, 502))


static func artwork(index: int) -> AtlasTexture:
	# Leave a small inset at the two internal seams for mipmapped sampling.
	return region(MODES, Rect2(4 + (index % 2) * 887, 4 + (index / 2) * 444, 879, 435))


static func whitewater(row: int) -> AtlasTexture:
	return region(WHITEWATER, Rect2(4, 5 + row * 512, 1016, 502))


static func box(fill: Color, radius: int, border := Color.TRANSPARENT, thickness := 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(thickness)
	sb.border_color = border
	sb.set_content_margin_all(0)
	sb.corner_detail = 10
	return sb


static func button(text: String, glyph_id := -1, size := 20, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	b.add_theme_font_size_override("font_size", size)
	if glyph_id >= 0:
		b.icon = glyph(glyph_id)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER if text.is_empty() else HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_constant_override("icon_max_width", 34 if text.is_empty() else 28)
		b.add_theme_constant_override("h_separation", 9)
		b.expand_icon = true
	var fg := NAVY if primary else Color.WHITE
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var fill := SUN if primary else NAVY
		var rim := Color("ffe68a") if primary else Color("50749c")
		if state == "hover":
			fill = fill.lightened(0.14)
			rim = Color.WHITE
		elif "pressed" in state:
			fill = fill.darkened(0.12)
		elif state == "focus":
			fill = Color.TRANSPARENT
			rim = Color.WHITE
		var sb := box(fill, 17, rim, 3 if state == "focus" else 2)
		if state == "focus":
			sb.set_expand_margin_all(3)
		elif state == "normal" or state == "hover":
			sb.shadow_color = Color("04152a90")
			sb.shadow_offset = Vector2(0, 4)
			sb.shadow_size = 2
		if primary or not text.is_empty():
			sb.content_margin_left = 15
			sb.content_margin_right = 15
		b.add_theme_stylebox_override(state, sb)
		var key := "" if state == "normal" else "_" + state
		b.add_theme_color_override("font" + key + "_color", fg)
		b.add_theme_color_override("icon" + key + "_color", Color.WHITE)
	return b


static func backdrop(parent: Control) -> void:
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.36, 1.0])
	fade.colors = PackedColorArray([Color("04193300"), Color("04193366"), Color("04152afa")])
	var tex := GradientTexture2D.new()
	tex.gradient = fade
	tex.fill_to = Vector2.DOWN
	var shade := TextureRect.new()
	shade.texture = tex
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	shade.offset_top = -440
	parent.add_child(shade)


static func picture(parent: Control, art: Texture2D, rect: Rect2) -> TextureRect:
	var image := TextureRect.new()
	image.texture = art
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.position = rect.position
	image.size = rect.size
	image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(image)
	return image


static func banner(parent: Button, art: Texture2D, accent: Color, width: float, compact := false) -> void:
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var base := NAVY if state != "hover" else SLATE
		var stroke := SUN if state == "pressed" else Color.WHITE
		var sb := box(base, 19, stroke, 3)
		if state == "focus":
			sb.draw_center = false
			sb.border_color = SUN
			sb.set_expand_margin_all(3)
		else:
			sb.shadow_color = Color("021531ad")
			sb.shadow_size = 6
			sb.shadow_offset = Vector2(0, 6)
		parent.add_theme_stylebox_override(state, sb)
	var mask := Panel.new()
	mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	mask.position = Vector2(3, 3)
	mask.size = Vector2(width - 6, (width - 6) * 0.5)
	var corners := box(Color.WHITE, 16)
	corners.corner_radius_bottom_left = 0
	corners.corner_radius_bottom_right = 0
	mask.add_theme_stylebox_override("panel", corners)
	parent.add_child(mask)
	picture(mask, art, Rect2(Vector2.ZERO, mask.size))
	var trim := ColorRect.new()
	trim.color = accent
	trim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	trim.position = Vector2(3, mask.size.y + 2)
	trim.size = Vector2(width - 6, 5)
	parent.add_child(trim)
	if compact:
		return
	var disc := Panel.new()
	disc.position = Vector2(width - 62, mask.size.y + 28)
	disc.size = Vector2(42, 42)
	disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	disc.add_theme_stylebox_override("panel", box(accent, 21))
	parent.add_child(disc)
	picture(disc, glyph(Glyph.PLAY), Rect2(8, 7, 28, 28)).modulate = NAVY


static func lift(b: Button) -> void:
	# Scale from the bottom edge. The container still owns the hit area.
	b.resized.connect(func() -> void: b.pivot_offset = b.size * Vector2(0.5, 1))
	var animate := func() -> void:
		var target := 0.98 if b.button_pressed else (1.042 if b.is_hovered() or b.has_focus() else 1.0)
		if b.has_meta("lift"):
			b.get_meta("lift").kill()
		var tween := b.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_property(b, "scale", Vector2.ONE * target, 0.12)
		b.set_meta("lift", tween)
	b.mouse_entered.connect(animate)
	b.mouse_exited.connect(animate)
	b.focus_entered.connect(animate)
	b.focus_exited.connect(animate)
	b.button_down.connect(animate)
	b.button_up.connect(animate)
