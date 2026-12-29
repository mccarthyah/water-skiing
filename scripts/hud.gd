class_name Hud
extends CanvasLayer
## Menus, score read-outs and touch controls.

signal play_pressed(mode: String)
signal pause_pressed
signal resume_pressed
signal quit_pressed
signal mute_pressed
signal water_selected(realistic: bool)

const INK := Color("16304f")
const CORAL := Color("ff5a5f")
const SUN := Color("ffd84a")

var touch: TouchPad

var _root: Control
var _menu: Control
var _play: Control
var _panel: Control
var _panel_title: Label
var _panel_body: Label
var _panel_main: Button
var _panel_alt: Button
var _rotate: Control
var _score: Label
var _info: Label
var _combo: Label
var _toast: Label
var _sub: Label
var _hint: Label
var _best := {}
var _mute_buttons: Array[Button] = []
var _water_groups: Array[ButtonGroup] = []
var _toast_tween: Tween
var _panel_action := Callable()
var _panel_alt_action := Callable()
var _font: Font


func _ready() -> void:
	var f := FontVariation.new()
	f.base_font = ThemeDB.fallback_font
	f.variation_embolden = 0.9
	_font = f
	_root = _full(self)
	var theme := Theme.new()
	theme.default_font = _font
	_root.theme = theme
	touch = TouchPad.new()
	touch.set_anchors_preset(Control.PRESET_FULL_RECT)
	touch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	touch.font = _font
	_root.add_child(touch)
	_build_play()
	_build_menu()
	_build_panel()
	_build_rotate()
	get_viewport().size_changed.connect(_on_resize)
	_on_resize()


func portrait() -> bool:
	return _rotate.visible


func show_menu(best: Dictionary) -> void:
	_menu.visible = true
	_play.visible = false
	_panel.visible = false
	touch.active = false
	for mode: String in best:
		if _best.has(mode):
			_best[mode].text = "BEST  %d" % best[mode] if best[mode] > 0 else "Not ridden yet"


func show_play() -> void:
	_menu.visible = false
	_panel.visible = false
	_play.visible = true
	touch.active = true
	_toast.modulate.a = 0.0
	_sub.modulate.a = 0.0


func show_panel(title: String, body: String, button: String, action: Callable) -> void:
	_panel.visible = true
	_panel_title.text = title
	_panel_body.text = body
	_panel_main.text = button
	_panel_alt.visible = false
	_panel_action = action
	touch.active = false
	_panel_main.grab_focus()


## Two-choice prompt: the main button and the alternate one each run their own
## action. show_panel() hides the alternate button again.
func ask(title: String, body: String, left: String, right: String, a: Callable, b: Callable) -> void:
	_panel.visible = true
	_panel_title.text = title
	_panel_body.text = body
	_panel_main.text = left
	_panel_alt.text = right
	_panel_alt.visible = true
	_panel_action = a
	_panel_alt_action = b
	touch.active = false
	_panel_main.grab_focus()


func set_stats(score: int, info: String, combo: int) -> void:
	_score.text = str(score)
	_info.text = info
	_combo.text = "x%d" % combo if combo > 1 else ""


func set_muted(muted: bool) -> void:
	for b in _mute_buttons:
		b.text = "SOUND OFF" if muted else "SOUND ON"


func set_water_style(realistic: bool) -> void:
	for group in _water_groups:
		group.get_buttons()[int(realistic)].button_pressed = true


func hint(text: String) -> void:
	_hint.text = text


func toast(text: String, sub := "", color := Color.WHITE) -> void:
	_toast.text = text
	_toast.add_theme_color_override("font_color", color)
	_sub.text = sub
	if _toast_tween:
		_toast_tween.kill()
	_toast.modulate.a = 1.0
	_sub.modulate.a = 1.0
	_toast.pivot_offset = _toast.size * 0.5
	_toast.scale = Vector2.ONE * 0.5
	_toast_tween = create_tween()
	_toast_tween.tween_property(_toast, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_toast_tween.tween_interval(0.9)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.35)
	_toast_tween.parallel().tween_property(_sub, "modulate:a", 0.0, 0.35)


func _on_resize() -> void:
	var s := get_viewport().get_visible_rect().size
	_rotate.visible = s.x < s.y


func _build_play() -> void:
	_play = _full(_root)
	_score = _label(_play, "0", 54, Color.WHITE)
	_score.position = Vector2(34, 14)
	_info = _label(_play, "", 25, Color.WHITE)
	_info.position = Vector2(36, 80)
	_combo = _label(_play, "", 44, SUN)
	_combo.position = Vector2(34, 112)
	_toast = _label(_play, "", 60, Color.WHITE)
	_wide(_toast, 0.17, 80)
	_sub = _label(_play, "", 30, SUN)
	_wide(_sub, 0.17, 40, 82)
	_hint = _label(_play, "", 24, Color.WHITE)
	_hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_left = 0
	_hint.offset_right = 0
	_hint.offset_top = -46
	_hint.offset_bottom = -10
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var pause := _button("II", INK, 26)
	pause.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	pause.offset_left = -100
	pause.offset_right = -28
	pause.offset_top = 20
	pause.offset_bottom = 86
	pause.pressed.connect(func() -> void: pause_pressed.emit())
	_play.add_child(pause)


func _build_menu() -> void:
	_menu = _full(_root)
	var title := _label(_menu, "WAKE RIDERS", 104, Color.WHITE)
	title.add_theme_constant_override("outline_size", 26)
	_wide(title, 0.07, 130)
	var tag := _label(_menu, "Every wave is simulated. Every wipeout is yours.", 26, SUN)
	_wide(tag, 0.07, 40, 126)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 26)
	row.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	row.offset_top = -296
	row.offset_bottom = -92
	_menu.add_child(row)
	var w := _card_width()
	_card(row, "wake", "WAKEBOARD", "Tricks, 2 minutes", CORAL, w)
	_card(row, "slalom", "WATER SKI", "Slalom, 3 lives", Color("2f7fd6"), w)
	_card(row, "free", "FREE RIDE", "No clock", Color("21a179"), w)
	_card(row, "practice", "PRACTICE", "Board or ski", Color("8e63d6"), w, false)
	var mute := _button("SOUND ON", INK, 20)
	mute.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	mute.offset_left = -190
	mute.offset_right = -28
	mute.offset_top = -72
	mute.offset_bottom = -20
	mute.pressed.connect(func() -> void: mute_pressed.emit())
	_mute_buttons.append(mute)
	_menu.add_child(mute)
	var styles := _water_picker()
	styles.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	styles.offset_left = -562
	styles.offset_right = -208
	styles.offset_top = -72
	styles.offset_bottom = -20
	_menu.add_child(styles)
	var keys := _label(_menu, "Touch: stick to carve, buttons to jump and grab\nKeys: arrows or WASD, Space jump, Shift grab, P pause, V water", 18, Color.WHITE)
	keys.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	keys.offset_left = 30
	keys.offset_top = -72
	keys.offset_bottom = -16
	keys.offset_right = 690


func _water_picker() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	_label(row, "WATER", 19, Color.WHITE)
	var group := ButtonGroup.new()
	_water_groups.append(group)
	for realistic in [false, true]:
		var b := _button("REALISTIC" if realistic else "CARTOON", INK, 18)
		b.custom_minimum_size = Vector2(126, 52)
		b.toggle_mode = true
		b.button_group = group
		var selected := b.get_theme_stylebox("pressed") as StyleBoxFlat
		selected.bg_color = SUN
		b.add_theme_stylebox_override("hover_pressed", selected)
		b.add_theme_color_override("font_pressed_color", INK)
		b.add_theme_color_override("font_hover_pressed_color", INK)
		b.pressed.connect(water_selected.emit.bind(realistic))
		row.add_child(b)
	return row


## Cards shrink to the viewport, so four of them still fit a phone landscape.
func _card_width() -> float:
	var s := get_viewport().get_visible_rect().size
	return minf(340.0, maxf((s.x - 80.0 - 26.0 * 3.0) / 4.0, 158.0))


func _card(row: Control, mode: String, title: String, text: String, color: Color,
		width: float, show_best := true) -> void:
	var b := _button("", color, 30)
	b.custom_minimum_size = Vector2(width, 200)
	b.pressed.connect(func() -> void: play_pressed.emit(mode))
	row.add_child(b)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(box)
	var specs := [[title, mini(38, width * 0.17), Color.WHITE], [text, 20, Color.WHITE]]
	if show_best:
		specs.append(["", 20, SUN])
	for spec: Array in specs:
		var l := _label(box, spec[0], spec[1], spec[2])
		l.add_theme_constant_override("outline_size", 0)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if spec[0] == "":
			_best[mode] = l


func _build_panel() -> void:
	_panel = _full(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.16, 0.3, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.add_child(dim)
	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("fdfcf4")
	sb.set_corner_radius_all(34)
	sb.set_border_width_all(6)
	sb.border_color = INK
	sb.set_content_margin_all(34)
	card.add_theme_stylebox_override("panel", sb)
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	card.grow_vertical = Control.GROW_DIRECTION_BOTH
	card.custom_minimum_size = Vector2(620, 0)
	_panel.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	card.add_child(box)
	_panel_title = _label(box, "", 60, CORAL)
	_panel_body = _label(box, "", 28, INK)
	for l: Label in [_panel_title, _panel_body]:
		l.add_theme_constant_override("outline_size", 0)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	box.add_child(row)
	_panel_main = _button("", CORAL, 32)
	_panel_main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_panel_main.custom_minimum_size.y = 84
	_panel_main.pressed.connect(func() -> void: _panel_action.call())
	row.add_child(_panel_main)
	_panel_alt = _button("", CORAL, 32)
	_panel_alt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_panel_alt.custom_minimum_size.y = 84
	_panel_alt.pressed.connect(func() -> void: _panel_alt_action.call())
	row.add_child(_panel_alt)
	box.add_child(_water_picker())
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 18)
	box.add_child(row2)
	var quit := _button("MENU", INK, 24)
	quit.pressed.connect(func() -> void: quit_pressed.emit())
	var mute := _button("SOUND ON", INK, 24)
	mute.pressed.connect(func() -> void: mute_pressed.emit())
	_mute_buttons.append(mute)
	for b: Button in [quit, mute]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 68
		row2.add_child(b)


func _build_rotate() -> void:
	_rotate = _full(_root)
	_rotate.mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color("1590b8")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rotate.add_child(bg)
	var l := _label(_rotate, "Turn your phone\nsideways to ride", 92, Color.WHITE)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func _full(parent: Node) -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	return c


func _wide(l: Label, anchor_y: float, height: float, offset := 0.0) -> void:
	l.set_anchors_preset(Control.PRESET_TOP_WIDE)
	l.offset_left = 0
	l.offset_right = 0
	l.anchor_top = anchor_y
	l.anchor_bottom = anchor_y
	l.offset_top = offset
	l.offset_bottom = offset + height
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _label(parent: Node, text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", INK)
	l.add_theme_constant_override("outline_size", maxi(8, size / 4))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _button(text: String, color: Color, size: int) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = color
		sb.set_corner_radius_all(24)
		sb.set_border_width_all(5)
		sb.border_color = INK
		sb.border_width_bottom = 11
		if state == "hover":
			sb.bg_color = color.lightened(0.12)
		elif state == "pressed":
			sb.bg_color = color.darkened(0.12)
			sb.border_width_bottom = 5
		elif state == "focus":
			sb.draw_center = false
			sb.border_color = SUN
		b.add_theme_stylebox_override(state, sb)
	for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, Color.WHITE)
	return b
