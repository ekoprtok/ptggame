class_name Soldier
extends Node2D

var profile: UnitProfile
var hp: int = 100
var max_hp: int = 100
var ap: int = 10
var max_ap: int = 10
var stance: int = GameState.Stance.STANDING
var grid_cell: Vector2i = Vector2i.ZERO
var facing: Vector2i = Vector2i(1, 0)

var overwatch_ap: int = 0
var suppressed: bool = false
var frag_grenades: int = 1
var smoke_grenades: int = 0
var is_selected: bool = false
var is_spotted: bool = true

var _flash_timer: float = 0.0
var _recoil_offset: Vector2 = Vector2.ZERO
var _muzzle_light: PointLight2D

func setup(p: UnitProfile) -> void:
	profile = p
	max_hp = p.max_hp
	hp = p.max_hp
	max_ap = p.max_ap
	ap = p.max_ap
	frag_grenades = p.frag_grenades
	smoke_grenades = p.smoke_grenades
	grid_cell = p.spawn_cell
	facing = p.initial_facing
	position = IsoGrid.grid_to_world(grid_cell)
	z_index = int(position.y) + 10
	_ensure_muzzle_light()
	queue_redraw()

func _ensure_muzzle_light() -> void:
	if _muzzle_light != null:
		return
	_muzzle_light = PointLight2D.new()
	_muzzle_light.energy = 0.0
	_muzzle_light.color = Color(1.0, 0.78, 0.35, 1.0)
	_muzzle_light.texture_scale = 2.6
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 128
	tex.height = 128
	_muzzle_light.texture = tex
	add_child(_muzzle_light)

func _process(delta: float) -> void:
	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)
		if _muzzle_light != null:
			_muzzle_light.energy = (_flash_timer / 0.14) * 1.8
		_recoil_offset = _recoil_offset.lerp(Vector2.ZERO, delta * 18.0)
		queue_redraw()

func is_alive() -> bool:
	return hp > 0

func get_effective_sight_range() -> int:
	var bonus: int = 1 if stance == GameState.Stance.STANDING else 0
	return profile.sight_range + bonus

func begin_turn() -> void:
	if not is_alive():
		return
	overwatch_ap = 0
	ap = max_ap
	if suppressed:
		ap = maxi(3, max_ap - 4)
		suppressed = false
	EventBus.unit_ap_changed.emit(self)
	queue_redraw()

func spend_ap(amount: int) -> void:
	ap = maxi(0, ap - amount)
	EventBus.unit_ap_changed.emit(self)
	queue_redraw()

func set_stance(new_stance: int) -> void:
	stance = new_stance
	queue_redraw()

func set_facing_toward(target_cell: Vector2i) -> void:
	var d := IsoGrid.clamp_dir(target_cell - grid_cell)
	if d != Vector2i.ZERO:
		facing = d
		queue_redraw()

func activate_overwatch() -> bool:
	if ap < 3:
		return false
	overwatch_ap = ap
	ap = 0
	EventBus.unit_ap_changed.emit(self)
	queue_redraw()
	return true

func apply_damage(amount: int, suppress_hit: bool = false) -> void:
	if not is_alive():
		return
	hp = maxi(0, hp - amount)
	if suppress_hit and is_alive():
		suppressed = true
	EventBus.unit_hp_changed.emit(self)
	if hp <= 0:
		overwatch_ap = 0
		ap = 0
		EventBus.unit_died.emit(self)
	queue_redraw()

func trigger_muzzle_flash(target_world: Vector2) -> void:
	var dir := (target_world - position).normalized()
	_flash_timer = 0.14
	_recoil_offset = -dir * 5.0
	if _muzzle_light != null:
		_muzzle_light.position = dir * 24.0 + Vector2(0, -18)
		_muzzle_light.energy = 1.8
	queue_redraw()

func set_selected_state(selected: bool) -> void:
	is_selected = selected
	queue_redraw()

func set_spotted_state(spotted: bool) -> void:
	is_spotted = spotted
	visible = is_alive() and (profile.team == GameState.Team.ALLY or spotted)

func _draw() -> void:
	if not is_alive():
		_draw_fallen()
		return

	var is_ally := profile.team == GameState.Team.ALLY
	var base_col := Color(0.38, 0.50, 0.31) if is_ally else Color(0.45, 0.48, 0.50)
	var helmet_col := Color(0.28, 0.38, 0.22) if is_ally else Color(0.30, 0.33, 0.36)
	var accent_col := Color(0.95, 0.80, 0.28) if is_ally else Color(0.92, 0.34, 0.30)

	var f_world := IsoGrid.facing_world_dir(facing)

	# Selection / Team ground ring (isometric ellipse)
	var ring_col := Color(0.98, 0.84, 0.32, 0.95) if is_selected else Color(accent_col.r, accent_col.g, accent_col.b, 0.45)
	var ring_width := 3.0 if is_selected else 1.8
	_draw_iso_ring(Vector2(0, 2), 26.0, 13.0, ring_col, ring_width)

	# Facing chevron on ground ring
	var chev_pos := Vector2(0, 2) + Vector2(f_world.x * 26.0, f_world.y * 13.0)
	draw_circle(chev_pos, 4.0, accent_col)

	# Soft ground shadow
	_draw_iso_filled_ellipse(Vector2(2, 4), 17.0, 8.5, Color(0, 0, 0, 0.42))

	# Stance vertical adjustments
	var body_offset := Vector2.ZERO
	var body_h := 22.0
	if stance == GameState.Stance.CROUCHING:
		body_offset = Vector2(0, 6)
		body_h = 15.0
	elif stance == GameState.Stance.PRONE:
		body_offset = Vector2(0, 11)
		body_h = 8.0

	var center := body_offset + _recoil_offset

	if stance == GameState.Stance.PRONE:
		# Prone horizontal silhouette
		var back := -f_world * 12.0 + Vector2(0, -3)
		var front := f_world * 10.0 + Vector2(0, -3)
		draw_line(back, front, base_col, 9.0, true)
		draw_circle(front + f_world * 3.0 + Vector2(0, -2), 7.5, helmet_col)
		draw_arc(front + f_world * 3.0 + Vector2(0, -2), 7.5, 0, TAU, 16, Color(0.1, 0.12, 0.1, 0.8), 1.5)
	else:
		# Legs / boots
		draw_line(center + Vector2(-4, -2), Vector2(-5, 3), Color(0.16, 0.17, 0.14), 4.0, true)
		draw_line(center + Vector2(4, -2), Vector2(5, 3), Color(0.16, 0.17, 0.14), 4.0, true)

		# Torso
		var torso_rect := Rect2(center + Vector2(-8, -body_h), Vector2(16, body_h - 2))
		draw_rect(torso_rect, base_col, true)
		draw_rect(torso_rect, Color(0.1, 0.12, 0.1, 0.85), false, 1.5)

		# Shoulder strap / webbing detail
		draw_line(center + Vector2(-7, -body_h + 2), center + Vector2(7, -5), Color(0.24, 0.22, 0.16), 2.2)

		# Head & Helmet
		var head_pos := center + Vector2(0, -body_h - 5)
		draw_circle(head_pos + Vector2(0, 2), 6.2, Color(0.84, 0.70, 0.58))
		draw_circle(head_pos, 7.8, helmet_col)
		draw_arc(head_pos, 7.8, PI * 0.9, TAU + 0.3, 14, Color(0.12, 0.14, 0.12), 1.6)

	# Weapon barrel oriented toward facing
	var gun_origin := center + Vector2(0, -body_h * 0.55)
	var gun_len := 18.0 if profile.weapon.id in ["rifle", "sniper", "kar98", "mg", "mg42"] else 13.0
	var gun_tip := gun_origin + f_world * gun_len
	draw_line(gun_origin - f_world * 4.0, gun_tip, Color(0.15, 0.16, 0.18), 3.6, true)
	draw_line(gun_origin - f_world * 4.0, gun_origin + f_world * 5.0, Color(0.36, 0.24, 0.15), 3.8, true)

	# Muzzle flash visual
	if _flash_timer > 0.0:
		draw_circle(gun_tip + f_world * 4.0, 6.5, Color(1.0, 0.88, 0.42, 0.95))
		draw_circle(gun_tip + f_world * 4.0, 3.0, Color(1.0, 1.0, 0.95, 1.0))

	# Floating overhead HP bar + status badges
	var bar_y := -body_h - 24.0
	var bar_w := 34.0
	var bar_rect := Rect2(Vector2(-bar_w * 0.5, bar_y), Vector2(bar_w, 5.0))
	draw_rect(bar_rect.grow(1.0), Color(0.06, 0.07, 0.08, 0.88), true)
	var hp_ratio := clampf(float(hp) / float(max_hp), 0.0, 1.0)
	var hp_col := Color(0.32, 0.86, 0.44) if is_ally else Color(0.92, 0.30, 0.28)
	draw_rect(Rect2(bar_rect.position, Vector2(bar_w * hp_ratio, 5.0)), hp_col, true)

	# Status dots above HP bar (Overwatch = Cyan, Suppressed = Orange)
	if overwatch_ap > 0:
		draw_circle(Vector2(-10, bar_y - 6), 4.0, Color(0.28, 0.88, 0.98))
	if suppressed:
		draw_circle(Vector2(10, bar_y - 6), 4.0, Color(0.98, 0.55, 0.18))

func _draw_fallen() -> void:
	_draw_iso_filled_ellipse(Vector2(0, 2), 18.0, 8.0, Color(0.25, 0.08, 0.08, 0.45))
	draw_line(Vector2(-10, -1), Vector2(10, 3), Color(0.26, 0.28, 0.26, 0.7), 6.0, true)

func _draw_iso_ring(center: Vector2, rx: float, ry: float, col: Color, width: float) -> void:
	var pts := PackedVector2Array()
	for i in range(25):
		var a := float(i) / 24.0 * TAU
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	draw_polyline(pts, col, width, true)

func _draw_iso_filled_ellipse(center: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(20):
		var a := float(i) / 20.0 * TAU
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, col)
