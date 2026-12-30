class_name Hud
extends CanvasLayer
## Menus, score read-outs and touch controls.

signal play_pressed(mode: String)
signal gear_selected(mode: String, gear: Rider.Gear)
signal pause_pressed
signal resume_pressed
signal quit_pressed
signal mute_pressed
signal water_selected(style: Water.Style)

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
var _gear_row: HBoxContainer
var _paddle_row: HBoxContainer
var _gear_mode: String
var _rotate: Control
var _score: Label
var _info: Label
var _combo: Label
var _toast: Label
var _sub: Label
var _hint: Label
var _best := {}
var _gear_details: Array[Label] = []
var _mute_buttons: Array[Button] = []
var _water_groups: Array[ButtonGroup] = []
var _toast_tween: Tween
var _panel_action := Callable()
var _font: Font
var _display: FontVariation
var _title: TextureRect
var _panel_options: HBoxContainer
var _panel_styles: HBoxContainer


func _ready() -> void:
	var f := FontVariation.new()
	f.base_font = ThemeDB.fallback_font
	f.variation_embolden = 0.9
	_font = f
	_display = f.duplicate()
	_display.variation_embolden = 1.12
	_display.variation_transform = Transform2D(Vector2(1, 0.16), Vector2.DOWN, Vector2.ZERO)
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
	for key: String in _best:
		var label: Label = _best[key]
		var points: int = best.get(key, 0)
		label.text = "BEST  %d" % points if points > 0 else ""


func show_play() -> void:
	_menu.visible = false
	_panel.visible = false
	_play.visible = true
	touch.active = true
	# Keep gate feedback above the horizon so the next flags stay visible.
	var top := 0.012 if touch.paddling else 0.17
	_wide(_toast, top, 80)
	_wide(_sub, top, 40, 82)
	_toast.modulate.a = 0.0
	_sub.modulate.a = 0.0


func show_panel(title: String, body: String, button: String, action: Callable) -> void:
	_menu.hide()
	_panel_options.show()
	_panel_styles.show()
	_panel.visible = true
	_panel_title.text = title
	_panel_body.text = body
	_panel_main.text = button
	_gear_row.hide()
	_paddle_row.hide()
	_panel_action = action
	touch.active = false
	_panel_main.grab_focus()


func choose_whitewater() -> void:
	show_panel("WHITEWATER", "Race 720 m through 17 gates. Dodge the rocks for a faster finish.", "BACK", _close_prompt)
	_panel_options.hide()
	_panel_styles.hide()
	_paddle_row.show()
	for key in Rapids.LABELS:
		_best[key].visible = not _best[key].text.is_empty()
	_paddle_row.get_child(0).grab_focus()


func choose_gear(mode: String) -> void:
	_gear_mode = mode
	var titles := {"new": "NEW GAME", "free": "FREE RIDE", "practice": "PRACTICE"}
	var hints := {
		"new": "Choose a ride to beat your best score.",
		"free": "Choose your ride. Collect stars and ride without a time limit.",
		"practice": "Choose your ride and try the ramps at your own pace.",
	}
	show_panel(titles[mode], hints[mode], "BACK", _close_prompt)
	_panel_options.hide()
	_panel_styles.hide()
	_gear_row.show()
	var details := ["Tricks & grabs", "Two skis", "One ski", "Low turns", "Bounce & drift"]
	if mode == "new":
		details = ["Tricks · 2 min", "Buoys · 3 lives", "Buoys · 3 lives", "Tricks · 2 min", "Stars · 2 min"]
	for i in Rider.LABELS.size():
		_gear_details[i].text = details[i]
		_gear_row.get_child(i).accessibility_name = Rider.LABELS[i] + ". " + details[i]
		var badge: Label = _best[Rider.RECORD_KEYS[i]]
		badge.visible = mode == "new" and not badge.text.is_empty()
	_gear_row.get_child(0).grab_focus()


func _build_gear(parent: Control) -> void:
	_gear_row = HBoxContainer.new()
	_gear_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_gear_row.add_theme_constant_override("separation", 14)
	parent.add_child(_gear_row)
	var colours := ["ff7656", "52ceff", "ffcf45", "9ee64e", "bf9bff"]
	for i in Rider.LABELS.size():
		var b := Button.new()
		b.custom_minimum_size = Vector2(222, 202)
		_gear_row.add_child(b)
		MenuArt.banner(b, MenuArt.equipment(i), Color(colours[i]), 222, true)
		MenuArt.lift(b)
		var heading := _label(b, Rider.LABELS[i], 25, Color.WHITE)
		heading.add_theme_font_override("font", _display)
		var detail := _label(b, "", 19, MenuArt.CLOUD)
		_gear_details.append(detail)
		_score_badge(b, Rider.RECORD_KEYS[i])
		for l: Label in [heading, detail]:
			l.add_theme_constant_override("outline_size", 0)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.size.x = 222
			l.position.y = 121 if l == heading else 159
		b.pressed.connect(_choose.bind(i))


func _choose(id: Rider.Gear) -> void:
	gear_selected.emit(_gear_mode, id)


func set_stats(score: int, info: String, combo: int) -> void:
	_score.text = str(score)
	_info.text = info
	_combo.text = "x%d" % combo if combo > 1 else ""


func set_muted(muted: bool) -> void:
	for b in _mute_buttons:
		b.text = "SOUND OFF" if muted else "SOUND ON"
		b.icon = MenuArt.glyph(MenuArt.Glyph.MUTED if muted else MenuArt.Glyph.SOUND)


func set_water_style(style: Water.Style) -> void:
	for group in _water_groups:
		group.get_buttons()[style].button_pressed = true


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
	_sub = _label(_play, "", 30, SUN)
	_hint = _label(_play, "", 24, Color.WHITE)
	_hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_left = 0
	_hint.offset_right = 0
	_hint.offset_top = -46
	_hint.offset_bottom = -10
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var pause := MenuArt.button("", MenuArt.Glyph.PAUSE)
	pause.accessibility_name = "Pause"
	pause.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	pause.offset_left = -100
	pause.offset_right = -28
	pause.offset_top = 20
	pause.offset_bottom = 86
	pause.pressed.connect(func() -> void: pause_pressed.emit())
	_play.add_child(pause)


func _build_menu() -> void:
	_menu = _full(_root)
	MenuArt.backdrop(_menu)
	_title = MenuArt.picture(_menu, MenuArt.wordmark(), Rect2(0, 0, 720, 162))
	_title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_title.position = Vector2((_menu.size.x - 720) * 0.5, 24)

	var help := MenuArt.button("CONTROLS", MenuArt.Glyph.PAD, 18)
	help.position = Vector2(32, 26)
	help.size = Vector2(174, 58)
	help.pressed.connect(_show_controls)
	_menu.add_child(help)
	var sound := _sound_button()
	sound.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	sound.offset_left = -206
	sound.offset_right = -32
	sound.offset_top = 26
	sound.offset_bottom = 84
	_menu.add_child(sound)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 20)
	row.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	row.offset_top = -337
	row.offset_bottom = -103
	_menu.add_child(row)
	_card(row, "new", "NEW GAME", "Play for a high score", SUN, MenuArt.NEW_GAME)
	_card(row, "whitewater", "WHITEWATER", "Raft or kayak", CORAL, MenuArt.whitewater(0))
	_card(row, "free", "FREE RIDE", "Ride without a timer", Color("45e7bc"), MenuArt.artwork(2))
	_card(row, "practice", "PRACTICE", "Try all 5 tow rides", Color("bf9bff"), MenuArt.artwork(3))
	var styles := _water_picker()
	styles.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	styles.offset_top = -84
	styles.offset_bottom = -24
	_menu.add_child(styles)


func _sound_button() -> Button:
	var b := MenuArt.button("SOUND ON", MenuArt.Glyph.SOUND, 18)
	b.pressed.connect(func() -> void: mute_pressed.emit())
	_mute_buttons.append(b)
	return b


func _show_controls() -> void:
	var keys := "Arrows or WASD    Carve, spin or flip\nSpace    Hold to crouch, release to jump\nShift    Grab in the air\nTubing    Release Space to bounce, hold Shift to brace\nP or Esc    Pause     ·     V    Change water"
	if touch.used:
		keys = "Drag on the left to carve, spin or flip.\nHold Jump, then release to launch.\nHold Grab in the air.\nTubing    Release Bounce to hop, hold Brace to turn tighter.\nTap pause to change the water style."
	keys += "\nSlalom    Steer only. Cut hard to throw spray."
	keys += "\nWhitewater    Steer, hold Paddle to speed up or Brace to steady." if touch.used else "\nWhitewater    Steer with A/D, hold Space to paddle or Shift to brace."
	show_panel("CONTROLS", keys, "BACK", _close_prompt)
	_panel_options.hide()
	_panel_styles.hide()


func _close_prompt() -> void:
	_panel.hide()
	_menu.show()


func _unhandled_input(event: InputEvent) -> void:
	if _panel.visible and not _panel_options.visible and event.is_action_pressed("ui_cancel"):
		_close_prompt()
		get_viewport().set_input_as_handled()


func _water_picker() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	var label := _label(row, "WATER  ", 19, Color.WHITE)
	label.add_theme_constant_override("outline_size", 4)
	var group := ButtonGroup.new()
	_water_groups.append(group)
	for style in Water.LABELS.size():
		var b := MenuArt.button(Water.LABELS[style], MenuArt.Glyph.WAVE + style, 18)
		b.custom_minimum_size = Vector2([161, 185, 164, 230][style], 60)
		b.toggle_mode = true
		b.button_group = group
		var selected := MenuArt.box(SUN, 17, Color("fff39f"), 2)
		selected.content_margin_left = 15
		selected.content_margin_right = 15
		for state: String in ["pressed", "hover_pressed"]:
			b.add_theme_stylebox_override(state, selected)
			b.add_theme_color_override("font_" + state + "_color", MenuArt.NAVY)
			b.add_theme_color_override("icon_" + state + "_color", MenuArt.NAVY)
		b.pressed.connect(water_selected.emit.bind(style))
		row.add_child(b)
	return row


func _card(row: Control, mode: String, title: String, description: String, accent: Color, art: Texture2D) -> void:
	const WIDTH := 288
	var button := Button.new()
	button.name = mode
	button.accessibility_name = title + ". " + description
	button.custom_minimum_size = Vector2(WIDTH, 234)
	button.pressed.connect(play_pressed.emit.bind(mode))
	row.add_child(button)
	MenuArt.banner(button, art, accent, WIDTH)
	MenuArt.lift(button)
	var heading := _label(button, title, 28, Color.WHITE)
	heading.add_theme_font_override("font", _display)
	heading.add_theme_constant_override("outline_size", 0)
	heading.position = Vector2(17, 151)
	var detail := _label(button, description, 18, MenuArt.CLOUD)
	detail.add_theme_constant_override("outline_size", 0)
	detail.position = Vector2(19, 189)
	if mode in Rapids.LABELS:
		_score_badge(button, mode)


func _score_badge(button: Button, key: String) -> void:
	var best := _label(button, "", 18, SUN)
	best.position = Vector2(9, 71)
	var pill := MenuArt.box(Color("071832ec"), 12)
	pill.content_margin_left = 35
	pill.content_margin_right = 12
	pill.content_margin_top = 4
	pill.content_margin_bottom = 4
	best.add_theme_stylebox_override("normal", pill)
	best.add_theme_constant_override("outline_size", 0)
	_best[key] = best
	var icon := MenuArt.picture(best, MenuArt.glyph(MenuArt.Glyph.CUP), Rect2(8, 6, 22, 22))
	icon.modulate = SUN


func _build_panel() -> void:
	_panel = _full(_root)
	var dim := ColorRect.new()
	dim.color = Color("041630af")
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.add_child(dim)
	var card := PanelContainer.new()
	var sb := MenuArt.box(Color("0a203def"), 32, Color("87d9ff"), 3)
	sb.set_content_margin_all(32)
	sb.shadow_color = Color("04132688")
	sb.shadow_offset = Vector2(0, 10)
	sb.shadow_size = 16
	card.add_theme_stylebox_override("panel", sb)
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	card.grow_vertical = Control.GROW_DIRECTION_BOTH
	card.custom_minimum_size = Vector2(930, 0)
	_panel.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 20)
	card.add_child(box)
	_panel_title = _label(box, "", 56, Color.WHITE)
	_panel_title.add_theme_font_override("font", _display)
	_panel_body = _label(box, "", 25, MenuArt.CLOUD)
	_panel_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for l: Label in [_panel_title, _panel_body]:
		l.add_theme_constant_override("outline_size", 0)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_build_gear(box)
	_paddle_row = HBoxContainer.new()
	_paddle_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_paddle_row.add_theme_constant_override("separation", 22)
	box.add_child(_paddle_row)
	_card(_paddle_row, "raft", "RAFTING", "Four crew · steady", CORAL, MenuArt.whitewater(1))
	_card(_paddle_row, "kayak", "KAYAKING", "Solo · quick turns", SUN, MenuArt.whitewater(2))
	_panel_main = MenuArt.button("", -1, 29, true)
	_panel_main.pressed.connect(func() -> void: _panel_action.call())
	_panel_main.custom_minimum_size.y = 80
	box.add_child(_panel_main)
	_panel_styles = _water_picker()
	box.add_child(_panel_styles)
	_panel_options = HBoxContainer.new()
	_panel_options.add_theme_constant_override("separation", 18)
	box.add_child(_panel_options)
	var quit := MenuArt.button("MENU", MenuArt.Glyph.HOME)
	quit.pressed.connect(func() -> void: quit_pressed.emit())
	for button: Button in [quit, _sound_button()]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 62
		_panel_options.add_child(button)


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
