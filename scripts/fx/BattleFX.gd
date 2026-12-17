class_name BattleFX
extends Node2D

class FloatingLabel extends Node2D:
	var text: String = ""
	var color: Color = Color.WHITE
	var life: float = 1.05
	var age: float = 0.0

	func _process(delta: float) -> void:
		age += delta
		position.y -= 28.0 * delta
		if age >= life:
			queue_free()
		else:
			queue_redraw()

	func _draw() -> void:
		var alpha := clampf(1.0 - (age / life), 0.0, 1.0)
		var font := ThemeDB.fallback_font
		var col := Color(color.r, color.g, color.b, alpha)
		var shadow := Color(0.04, 0.04, 0.05, alpha * 0.9)
		draw_string(font, Vector2(-39, 1), text, HORIZONTAL_ALIGNMENT_CENTER, 80, 15, shadow)
		draw_string(font, Vector2(-40, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 80, 15, col)

class Tracer extends Node2D:
	var p1: Vector2
	var p2: Vector2
	var age: float = 0.0
	var life: float = 0.14

	func _process(delta: float) -> void:
		age += delta
		if age >= life:
			queue_free()
		else:
			queue_redraw()

	func _draw() -> void:
		var t := age / life
		var a := p1.lerp(p2, clampf(t * 1.4 - 0.4, 0.0, 1.0))
		var b := p1.lerp(p2, clampf(t * 1.4, 0.0, 1.0))
		draw_line(a, b, Color(1.0, 0.90, 0.45, 1.0 - t * 0.6), 3.0, true)

class ExplosionRing extends Node2D:
	var radius: float = 75.0
	var is_smoke: bool = false
	var age: float = 0.0
	var life: float = 0.45
	var _light: PointLight2D

	func _ready() -> void:
		if not is_smoke:
			_light = PointLight2D.new()
			_light.color = Color(1.0, 0.65, 0.22)
			_light.energy = 2.6
			_light.texture_scale = 4.5
			var grad := Gradient.new()
			grad.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
			var tex := GradientTexture2D.new()
			tex.gradient = grad
			tex.fill = GradientTexture2D.FILL_RADIAL
			tex.fill_from = Vector2(0.5, 0.5)
			tex.fill_to = Vector2(0.5, 0.0)
			_light.texture = tex
			add_child(_light)

	func _process(delta: float) -> void:
		age += delta
		if _light != null:
			_light.energy = maxf(0.0, 2.6 * (1.0 - age / life))
		if age >= life:
			queue_free()
		else:
			queue_redraw()

	func _draw() -> void:
		var t := age / life
		var r := lerpf(10.0, radius, t)
		var alpha := 1.0 - t
		if is_smoke:
			draw_circle(Vector2.ZERO, r * 0.9, Color(0.84, 0.86, 0.88, alpha * 0.55))
		else:
			draw_circle(Vector2.ZERO, r * 0.55, Color(1.0, 0.65, 0.18, alpha * 0.75))
			draw_arc(Vector2.ZERO, r, 0, TAU, 28, Color(1.0, 0.86, 0.42, alpha * 0.95), 4.0 * alpha)

func spawn_tracer(from_world: Vector2, to_world: Vector2) -> void:
	var tr := Tracer.new()
	tr.p1 = from_world + Vector2(0, -16)
	tr.p2 = to_world + Vector2(0, -16)
	tr.z_index = 2000
	add_child(tr)

func spawn_explosion(world_pos: Vector2, is_smoke: bool = false) -> void:
	var ex := ExplosionRing.new()
	ex.position = world_pos
	ex.is_smoke = is_smoke
	ex.z_index = 2000
	add_child(ex)

func spawn_text(world_pos: Vector2, msg: String, col: Color = Color.WHITE) -> void:
	var lbl := FloatingLabel.new()
	lbl.position = world_pos + Vector2(0, -44)
	lbl.text = msg
	lbl.color = col
	lbl.z_index = 2500
	add_child(lbl)
