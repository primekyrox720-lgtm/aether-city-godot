extends Control
## Contrôles tactiles multi-doigts : joystick flottant (moitié gauche), zone de regard
## (moitié droite) et boutons ronds. Le joystick alimente les actions d'Input
## avec leur intensité, donc le gameplay lit les mêmes actions qu'au clavier/manette.

signal look(delta: Vector2)

const STICK_RADIUS := 90.0
var _stick_touch := -1
var _stick_origin := Vector2.ZERO
var _stick_pos := Vector2.ZERO
var _look_touch := -1
var _look_last := Vector2.ZERO
var _button_touch := {}   # index du doigt -> action
var buttons := [
	{"action": "jump", "label": "Sauter", "alt": "Frein", "offset": Vector2(-110, -120), "r": 58.0},
	{"action": "interact", "label": "Monter", "alt": "Sortir", "offset": Vector2(-250, -80), "r": 46.0},
	{"action": "sprint", "label": "Courir", "alt": "", "offset": Vector2(-120, -270), "r": 42.0},
	{"action": "attack", "label": "Frapper", "alt": "", "offset": Vector2(-265, -215), "r": 54.0},
	{"action": "switch_weapon", "label": "Arme", "alt": "", "offset": Vector2(-390, -95), "r": 38.0},
]
var driving := false

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _button_center(b: Dictionary) -> Vector2:
	return size + b["offset"]

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			for b in buttons:
				if driving and b["alt"] == "":
					continue
				if t.position.distance_to(_button_center(b)) <= b["r"] * 1.15:
					_button_touch[t.index] = b["action"]
					Input.action_press(b["action"])
					queue_redraw()
					return
			if t.position.x < size.x * 0.45 and _stick_touch == -1:
				_stick_touch = t.index
				_stick_origin = t.position
				_stick_pos = t.position
			elif _look_touch == -1:
				_look_touch = t.index
				_look_last = t.position
		else:
			if _button_touch.has(t.index):
				Input.action_release(_button_touch[t.index])
				_button_touch.erase(t.index)
			elif t.index == _stick_touch:
				_stick_touch = -1
				_apply_stick(Vector2.ZERO)
			elif t.index == _look_touch:
				_look_touch = -1
		queue_redraw()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _stick_touch:
			_stick_pos = d.position
			var v := (_stick_pos - _stick_origin) / STICK_RADIUS
			if v.length() > 1.0:
				v = v.normalized()
				_stick_origin = _stick_pos - v * STICK_RADIUS  # le joystick suit le doigt
			_apply_stick(v)
			queue_redraw()
		elif d.index == _look_touch:
			look.emit(d.position - _look_last)
			_look_last = d.position

func _apply_stick(v: Vector2) -> void:
	var dz := 0.12
	var m := v.length()
	if m < dz:
		v = Vector2.ZERO
	else:
		v = v.normalized() * ((m - dz) / (1.0 - dz))
	_set_axis("move_left", "move_right", v.x)
	_set_axis("move_forward", "move_back", v.y)

func _set_axis(neg: String, pos: String, value: float) -> void:
	if value < 0.0:
		Input.action_press(neg, -value); Input.action_release(pos)
	elif value > 0.0:
		Input.action_press(pos, value); Input.action_release(neg)
	else:
		Input.action_release(neg); Input.action_release(pos)

func _draw() -> void:
	var font := ThemeDB.fallback_font
	if _stick_touch != -1:
		draw_circle(_stick_origin, STICK_RADIUS, Color(1, 1, 1, 0.12))
		draw_arc(_stick_origin, STICK_RADIUS, 0, TAU, 48, Color(1, 1, 1, 0.35), 3.0)
		var knob := _stick_origin + (_stick_pos - _stick_origin).limit_length(STICK_RADIUS)
		draw_circle(knob, 38, Color(1, 1, 1, 0.45))
	else:
		var hint := Vector2(150, size.y - 150)
		draw_arc(hint, STICK_RADIUS, 0, TAU, 48, Color(1, 1, 1, 0.22), 3.0)
		draw_circle(hint, 38, Color(1, 1, 1, 0.18))
	for b in buttons:
		if driving and b["alt"] == "":
			continue
		var c := _button_center(b)
		var pressed: bool = b["action"] in _button_touch.values()
		draw_circle(c, b["r"], Color(0.05, 0.07, 0.1, 0.55 if not pressed else 0.8))
		draw_arc(c, b["r"], 0, TAU, 48, Color(1, 1, 1, 0.6), 3.0)
		var label: String = b["alt"] if driving and b["alt"] != "" else b["label"]
		var fs := 20
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_CENTER, -1, fs).x
		draw_string(font, c + Vector2(-w * 0.5, fs * 0.35), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)

func set_label(action: String, text: String) -> void:
	for b in buttons:
		if b["action"] == action and b["label"] != text:
			b["label"] = text
			queue_redraw()

func set_driving(v: bool) -> void:
	driving = v
	queue_redraw()
