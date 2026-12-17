extends Camera3D

signal ground_clicked(world_pos: Vector3, collider: Object)

@export var pan_speed: float = 22.0
@export var zoom_step: float = 3.5
@export var min_height: float = 12.0
@export var max_height: float = 48.0
@export var bounds_xz: float = 38.0

var _target_height: float = 28.0
var _target_pos: Vector3 = Vector3.ZERO
var _auto_focusing: bool = false
var _press_pos: Vector2 = Vector2.ZERO
var _is_dragging: bool = false
var _shake_strength: float = 0.0

func _ready() -> void:
	fov = 35.0
	rotation_degrees = Vector3(-50.0, 45.0, 0.0)
	_target_height = clampf(position.y, min_height, max_height)
	_target_pos = position

func focus_on(world_target: Vector3, instant: bool = false) -> void:
	# Keep pitch -50 / yaw 45 framing offset so world_target lands near center of screen
	var forward := -global_transform.basis.z
	var dist := -position.y / minf(forward.y, -0.1)
	var desired_cam := world_target - forward * dist
	desired_cam.y = position.y
	desired_cam.x = clampf(desired_cam.x, -bounds_xz, bounds_xz + 20.0)
	desired_cam.z = clampf(desired_cam.z, -bounds_xz, bounds_xz + 20.0)
	if instant:
		position = desired_cam
		_target_pos = desired_cam
		_auto_focusing = false
	else:
		_target_pos = desired_cam
		_auto_focusing = true

func add_shake(amount: float) -> void:
	_shake_strength = maxf(_shake_strength, amount)

func _process(delta: float) -> void:
	var input_vec := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		input_vec.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		input_vec.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		input_vec.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		input_vec.x += 1.0

	if input_vec.length_squared() > 0.0:
		_auto_focusing = false
		input_vec = input_vec.normalized()
		var forward := Vector3(-global_transform.basis.z.x, 0.0, -global_transform.basis.z.z).normalized()
		var right := Vector3(global_transform.basis.x.x, 0.0, global_transform.basis.x.z).normalized()
		var move_dir := (right * input_vec.x - forward * input_vec.y) * pan_speed * delta
		position += move_dir
		position.x = clampf(position.x, -bounds_xz, bounds_xz + 20.0)
		position.z = clampf(position.z, -bounds_xz, bounds_xz + 20.0)
	elif _auto_focusing:
		position = position.lerp(_target_pos, clampf(delta * 7.5, 0.0, 1.0))
		if position.distance_to(_target_pos) < 0.15:
			position = _target_pos
			_auto_focusing = false

	if absf(position.y - _target_height) > 0.05:
		var desired_dy := _target_height - position.y
		var fwd_y := -global_transform.basis.z.y
		if absf(fwd_y) > 0.1:
			var dist := desired_dy / fwd_y
			position += (-global_transform.basis.z) * dist * clampf(delta * 10.0, 0.0, 1.0)

	if _shake_strength > 0.01:
		h_offset = randf_range(-_shake_strength, _shake_strength)
		v_offset = randf_range(-_shake_strength, _shake_strength)
		_shake_strength = lerpf(_shake_strength, 0.0, delta * 12.0)
	else:
		_shake_strength = 0.0
		h_offset = 0.0
		v_offset = 0.0

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_target_height = clampf(_target_height - zoom_step, min_height, max_height)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_target_height = clampf(_target_height + zoom_step, min_height, max_height)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_press_pos = mb.position
				_is_dragging = false
			else:
				if not _is_dragging:
					_raycast_click(mb.position)
				_is_dragging = false
	elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		var mm := event as InputEventMouseMotion
		if mm.position.distance_to(_press_pos) > 10.0:
			_is_dragging = true
			_auto_focusing = false
			var forward := Vector3(-global_transform.basis.z.x, 0.0, -global_transform.basis.z.z).normalized()
			var right := Vector3(global_transform.basis.x.x, 0.0, global_transform.basis.x.z).normalized()
			var pan := (-right * mm.relative.x + forward * mm.relative.y) * (position.y * 0.0014)
			position += pan
			position.x = clampf(position.x, -bounds_xz, bounds_xz + 20.0)
			position.z = clampf(position.z, -bounds_xz, bounds_xz + 20.0)

func _raycast_click(screen_pos: Vector2) -> void:
	var origin := project_ray_origin(screen_pos)
	var dir := project_ray_normal(screen_pos)
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * 200.0)
	var hit := space.intersect_ray(query)
	if not hit.is_empty():
		ground_clicked.emit(hit["position"], hit["collider"])
