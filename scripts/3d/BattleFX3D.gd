class_name BattleFX3D
extends Node3D

class Tracer3D extends MeshInstance3D:
	var start_pos: Vector3
	var end_pos: Vector3
	var age: float = 0.0
	var life: float = 0.14

	func _ready() -> void:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var s := 0.05
		var l := 0.9
		var pts := [
			Vector3(-s, 0, 0), Vector3(0, s, 0), Vector3(0, 0, l),
			Vector3(0, s, 0), Vector3(s, 0, 0), Vector3(0, 0, l),
			Vector3(s, 0, 0), Vector3(0, -s, 0), Vector3(0, 0, l),
			Vector3(0, -s, 0), Vector3(-s, 0, 0), Vector3(0, 0, l),
		]
		for v in pts:
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
		mesh = st.commit()
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0, 0.88, 0.38)
		material_override = mat
		look_at_from_position(start_pos, end_pos, Vector3.UP)

	func _process(delta: float) -> void:
		age += delta
		var t := clampf(age / life, 0.0, 1.0)
		global_position = start_pos.lerp(end_pos, t)
		if age >= life:
			queue_free()

class Explosion3D extends Node3D:
	var is_smoke: bool = false
	var age: float = 0.0
	var life: float = 0.55
	var _sphere: MeshInstance3D
	var _light: OmniLight3D

	func _ready() -> void:
		_sphere = MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.5
		sm.height = 1.0
		_sphere.mesh = sm
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.85, 0.88, 0.90, 0.65) if is_smoke else Color(1.0, 0.55, 0.16, 0.85)
		_sphere.material_override = mat
		add_child(_sphere)

		if not is_smoke:
			_light = OmniLight3D.new()
			_light.light_color = Color(1.0, 0.62, 0.22)
			_light.light_energy = 7.0
			_light.omni_range = 12.0
			add_child(_light)

	func _process(delta: float) -> void:
		age += delta
		var t := clampf(age / life, 0.0, 1.0)
		var sc := lerpf(0.8, 5.2 if is_smoke else 4.2, t)
		_sphere.scale = Vector3(sc, sc * 0.7, sc)
		var mat := _sphere.material_override as StandardMaterial3D
		mat.albedo_color.a = (1.0 - t) * (0.65 if is_smoke else 0.85)
		if _light != null:
			_light.light_energy = (1.0 - t) * 7.0
		if age >= life:
			queue_free()

class FloatingText3D extends Label3D:
	var age: float = 0.0
	var life: float = 1.15

	func _ready() -> void:
		billboard = BaseMaterial3D.BILLBOARD_ENABLED
		font_size = 44
		pixel_size = 0.014
		outline_size = 8
		outline_modulate = Color(0.04, 0.04, 0.05)

	func _process(delta: float) -> void:
		age += delta
		position.y += 1.4 * delta
		modulate.a = clampf(1.0 - age / life, 0.0, 1.0)
		if age >= life:
			queue_free()

func spawn_tracer(from_world: Vector3, to_world: Vector3) -> void:
	var tr := Tracer3D.new()
	tr.start_pos = from_world + Vector3(0.0, 1.35, 0.0)
	tr.end_pos = to_world + Vector3(0.0, 1.15, 0.0)
	add_child(tr)

func spawn_explosion(world_pos: Vector3, is_smoke: bool = false) -> void:
	var ex := Explosion3D.new()
	ex.position = world_pos + Vector3(0.0, 0.4, 0.0)
	ex.is_smoke = is_smoke
	add_child(ex)

func spawn_text(world_pos: Vector3, msg: String, col: Color = Color.WHITE) -> void:
	var lbl := FloatingText3D.new()
	lbl.position = world_pos + Vector3(0.0, 2.75, 0.0)
	lbl.text = msg
	lbl.modulate = col
	add_child(lbl)
