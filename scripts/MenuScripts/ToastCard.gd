extends PanelContainer

signal dismiss_requested

var _touch_index := -1
var _touch_start := Vector2.ZERO
var _mouse_start := Vector2.ZERO
var _mouse_dragging := false
var _dismissed := false

func dismiss():
	if _dismissed: return
	_dismissed = true
	dismiss_requested.emit()

func _input(event: InputEvent):
	if not is_visible_in_tree() or _dismissed: return
	if event is InputEventScreenTouch:
		if event.pressed and _touch_index == -1 and get_global_rect().has_point(event.position):
			_touch_index = event.index
			_touch_start = event.position
		elif not event.pressed and event.index == _touch_index:
			_touch_index = -1
	elif event is InputEventScreenDrag and event.index == _touch_index:
		if _is_dismiss_swipe(event.position - _touch_start):
			get_viewport().set_input_as_handled()
			dismiss()

func _gui_input(event: InputEvent):
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_mouse_dragging = event.pressed
		_mouse_start = event.global_position
	elif event is InputEventMouseMotion and _mouse_dragging:
		if _is_dismiss_swipe(event.global_position - _mouse_start):
			accept_event()
			dismiss()

func _is_dismiss_swipe(distance: Vector2) -> bool:
	return distance.x >= 72.0 and absf(distance.y) <= distance.x * 0.6
