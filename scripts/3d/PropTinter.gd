@tool
extends Node3D

@export var tint_color: Color = Color.WHITE:
	set(value):
		tint_color = value
		_apply_tint()

@export var tint_strength: float = 0.0:
	set(value):
		tint_strength = clampf(value, 0.0, 1.0)
		_apply_tint()

func _ready() -> void:
	_apply_tint()

func _apply_tint() -> void:
	if tint_strength <= 0.001:
		return
	_tint_recursive(self)

func _tint_recursive(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var base_mat: Material = mi.get_active_material(s)
				if base_mat is StandardMaterial3D:
					var dup := (base_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					dup.albedo_color = dup.albedo_color.lerp(tint_color, tint_strength)
					dup.roughness = maxf(dup.roughness, 0.78)
					mi.set_surface_override_material(s, dup)
				else:
					var mat := StandardMaterial3D.new()
					mat.albedo_color = tint_color
					mat.roughness = 0.85
					mi.set_surface_override_material(s, mat)
	for c in node.get_children():
		_tint_recursive(c)
