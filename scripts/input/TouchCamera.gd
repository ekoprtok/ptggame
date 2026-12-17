class_name TouchCamera
extends Camera2D

signal cell_tapped(world_pos: Vector2)

@export var min_zoom: float = 0.65
@export var max_zoom: float = 2.0
@export var pan_bounds: Rect2 = Rect2(-1500, -350, 3200, 1900)

var _touches: Dictionary = {}
var _drag_active: bool = false
var _press_pos: Vector2 = Vector2.ZERO
var _last_pinch_dist: float = 0.0
var _shake_strength: float = 0.0
var _target_pos: Vector2 = Vector2.ZERO
var _auto_focusing: bool = false

func _ready() -> void:
	zoom = Vector2(0.86, 0.86)
	_target_pos = position

func _process(delta: float) -> void:
	if _auto_focusing:
		position = position.lerp(_target_pos, clampf(delta * 8.0, 0.0, 1.0))
		if position.distance_to(_target_pos) < 2.0:
			position = _target_pos
			_auto_focusing = false

	if _shake_strength > 0.2:
		offset = Vector2(randf_range(-_shake_strength, _shake_strength), randf_range(-_shake_strength, _shake_strength))
		_shake_strength = lerpf(_shake_strength, 0.0, delta * 12.0)
	else:
		_shake_strength = 0.0
		offset = Vector2.ZERO

func add_shake(amount: float) -> void:
	_shake_strength = maxf(_shake_strength, amount)

func focus_on(world_pos: Vector2, instant: bool = false) -> void:
	var clamped := _clamp_to_bounds(world_pos)
	if instant:
		position = clamped
		_target_pos = clamped
		_auto_focusing = false
	else:
		_target_pos = clamped
		_auto_focusing = true

func _clamp_to_bounds(pos: Vector2) -> Vector2:
	return Vector2(
		clampf(pos.x, pan_bounds.position.x, pan_bounds.end.x),
		clampf(pos.y, pan_bounds.position.y, pan_bounds.end.y)
	)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_touches[st.index] = st.position
			if _touches.size() == 1:
				_press_pos = st.position
				_drag_active = false
			elif _touches.size() == 2:
				_drag_active = true
				_last_pinch_dist = _get_pinch_dist()
		else:
			var was_single := _touches.size() == 1 and not _drag_active
			_touches.erase(st.index)
			if was_single:
				var world_p := get_canvas_transform().affine_inverse() * st.position
				cell_tapped.emit(world_p)
			if _touches.is_empty():
				_drag_active = false

	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_touches[sd.index] = sd.position
		if _touches.size() == 1:
			if sd.position.distance_to(_press_pos) > 14.0:
				_drag_active = true
			if _drag_active:
				_auto_focusing = false
				position = _clamp_to_bounds(position - sd.relative / zoom.x)
		elif _touches.size() == 2:
			_auto_focusing = false
			_drag_active = true
			var dist := _get_pinch_dist()
			if _last_pinch_dist > 10.0 and dist > 10.0:
				var factor := dist / _last_pinch_dist
				var new_z := clampf(zoom.x * factor, min_zoom, max_zoom)
				zoom = Vector2(new_z, new_z)
			_last_pinch_dist = dist

	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				var z_up := clampf(zoom.x * 1.1, min_zoom, max_zoom)
				zoom = Vector2(z_up, z_up)
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				var z_dn := clampf(zoom.x / 1.1, min_zoom, max_zoom)
				zoom = Vector2(z_dn, z_dn)

func _get_pinch_dist() -> float:
	if _touches.size() < 2:
		return 0.0
	var keys := _touches.keys()
	var p1: Vector2 = _touches[keys[0]]
	var p2: Vector2 = _touches[keys[1]]
	return p1.distance_to(p2)
