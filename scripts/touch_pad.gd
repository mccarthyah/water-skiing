class_name TouchPad
extends Control
## Multi-touch controls: a stick that appears under the left thumb, and two
## round buttons under the right one. Hidden until the screen is touched.

const STICK_RADIUS := 92.0
const DEAD := 0.12

var active := false:
	set(v):
		active = v
		if not v:
			_release_all()
		queue_redraw()
var stick := Vector2.ZERO
var jump := false
var grab := false
var used := false
var flying := false
var tubing := false
var slalom := false
var paddling := false
var font: Font

var _stick_id := -1
var _origin := Vector2.ZERO
var _fingers := {} ## finger index -> "jump" or "grab"


func _ready() -> void:
	used = DisplayServer.is_touchscreen_available()
	resized.connect(queue_redraw)


func set_flying(v: bool) -> void:
	if v != flying:
		flying = v
		queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_release_all()


func _release_all() -> void:
	_stick_id = -1
	_fingers.clear()
	stick = Vector2.ZERO
	jump = false
	grab = false
	queue_redraw()


func _jump_at() -> Vector2:
	return size - Vector2(138, 142)


func _grab_at() -> Vector2:
	return size - Vector2(318, 100)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		used = true
		if not active:
			return
		var at: Vector2 = event.position
		if event.pressed:
			if at.x < size.x * 0.5:
				# Left half: the steering stick. Only one finger at a time.
				if _stick_id < 0:
					_stick_id = event.index
					_origin = at.clamp(Vector2(STICK_RADIUS, STICK_RADIUS), size - Vector2(STICK_RADIUS, STICK_RADIUS * 0.6))
					_set_stick(at)
			elif not slalom and at.y > size.y * 0.3:
				# Right half, lower third: JUMP or GRAB, whichever is nearer.
				_fingers[event.index] = "grab" if at.distance_to(_grab_at()) < at.distance_to(_jump_at()) else "jump"
		else:
			# Lift: release the stick if that finger held it, else drop a button.
			if event.index == _stick_id:
				_stick_id = -1
				stick = Vector2.ZERO
			_fingers.erase(event.index)
		_update_buttons()
	elif event is InputEventScreenDrag and active and event.index == _stick_id:
		_set_stick(event.position)


## Recompute the button states from which fingers currently hold them.
func _update_buttons() -> void:
	jump = "jump" in _fingers.values()
	grab = "grab" in _fingers.values()
	queue_redraw()


## Convert a raw touch offset from the stick origin into a normalised,
## deadzone-curved stick vector in the range -1..1.
func _set_stick(at: Vector2) -> void:
	var v := (at - _origin) / STICK_RADIUS
	stick = Vector2(_curve(v.x), _curve(v.y))
	queue_redraw()


func _curve(v: float) -> float:
	return signf(v) * clampf((absf(v) - DEAD) / (1.0 - DEAD), 0.0, 1.0)


func _draw() -> void:
	if not active or not used:
		return
	var base := _origin if _stick_id >= 0 else Vector2(180, size.y - 165)
	var lit := 0.42 if _stick_id >= 0 else 0.22
	draw_circle(base, STICK_RADIUS, Color(1, 1, 1, lit * 0.6))
	draw_arc(base, STICK_RADIUS, 0, TAU, 48, Color(0.09, 0.19, 0.31, 0.6), 5.0, true)
	draw_circle(base + stick.limit_length(1.0) * STICK_RADIUS * 0.62, 42, Color(1, 1, 1, lit + 0.35))
	var action := "FLIP / SPIN" if flying and not slalom else "CARVE"
	_word(base + Vector2(0, -STICK_RADIUS - 14), "STEER" if paddling else action, 20)
	if slalom:
		return
	var jump_label := "BOUNCE" if tubing else "JUMP"
	_round(_jump_at(), 84, Color("ff5a5f"), "PADDLE" if paddling else jump_label, jump)
	_round(_grab_at(), 62, Color("2f7fd6"), "BRACE" if tubing or paddling else "GRAB", grab)


func _round(at: Vector2, radius: float, color: Color, text: String, down: bool) -> void:
	color.a = 0.95 if down else 0.68
	draw_circle(at, radius * (0.92 if down else 1.0), color)
	draw_arc(at, radius, 0, TAU, 48, Color(0.09, 0.19, 0.31, 0.75), 6.0, true)
	_word(at + Vector2(0, 9), text, 26)


func _word(at: Vector2, text: String, px: int) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	draw_string_outline(font, at - Vector2(w * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 8, Color("16304f"))
	draw_string(font, at - Vector2(w * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color.WHITE)
