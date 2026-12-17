@tool
class_name WW2Terrain3D
extends MeshInstance3D

const MAP_SIZE: float = 80.0
const HALF_SIZE: float = 40.0
const GRID_RES: int = 200

var _noise: FastNoiseLite = FastNoiseLite.new()
var _detail_noise: FastNoiseLite = FastNoiseLite.new()
var _craters: Array[Dictionary] = [
	{ "x": -11.5, "z": 3.5, "r": 3.3, "d": 0.95 },
	{ "x": 7.5, "z": -4.0, "r": 3.7, "d": 1.05 },
	{ "x": -4.0, "z": -8.5, "r": 2.6, "d": 0.72 },
	{ "x": 14.5, "z": 5.5, "r": 3.0, "d": 0.85 },
	{ "x": -18.5, "z": -6.0, "r": 2.9, "d": 0.80 },
	{ "x": -1.5, "z": 8.0, "r": 2.3, "d": 0.62 },
	{ "x": 19.5, "z": -17.0, "r": 3.2, "d": 0.90 }
]

func _ready() -> void:
	_setup_noise()
	rebuild_terrain()

func _setup_noise() -> void:
	_noise.seed = 1944
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.032
	_noise.fractal_octaves = 3

	_detail_noise.seed = 6644
	_detail_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_detail_noise.frequency = 0.16
	_detail_noise.fractal_octaves = 2

func _road_center_z(x: float) -> float:
	return -0.32 * x + 5.0 * sin(x * 0.085)

func _road_distance(x: float, z: float) -> float:
	var rz := _road_center_z(x)
	var dz := absf(z - rz)
	if x > -4.0 and z > -2.0:
		var branch_x := 4.5 + sin(z * 0.11) * 2.5
		dz = minf(dz, absf(x - branch_x))
	return dz

func _trench_factor(x: float, z: float) -> Dictionary:
	var best_depth: float = 0.0
	var best_berm: float = 0.0

	# Leave a clean crossing where the main branch road passes through
	var road_gap := smoothstep(2.2, 4.2, _road_distance(x, z))

	# Allied SW trench: x in [-23, 0] and [9, 17]
	if (x >= -23.5 and x <= 0.5) or (x >= 8.5 and x <= 18.0):
		var tz := 14.5 + sin(x * 0.36) * 1.35
		var d := absf(z - tz)
		var end_fade := 1.0
		if x <= 0.5:
			end_fade = clampf(minf(x + 23.5, 0.5 - x) / 1.8, 0.0, 1.0)
		else:
			end_fade = clampf(minf(x - 8.5, 18.0 - x) / 1.8, 0.0, 1.0)
		end_fade *= road_gap
		if d < 1.55:
			best_depth = maxf(best_depth, (1.0 - smoothstep(0.50, 1.55, d)) * end_fade)
		if d >= 1.15 and d < 3.2:
			var b := sin(((d - 1.15) / 2.05) * PI)
			best_berm = maxf(best_berm, b * end_fade)

	# Axis NE trench: x in [-16, -2] and [4, 24]
	if (x >= -16.5 and x <= -2.0) or (x >= 3.5 and x <= 24.5):
		var tz2 := -14.5 + cos(x * 0.35) * 1.35
		var d2 := absf(z - tz2)
		var end_fade2 := 1.0
		if x <= -2.0:
			end_fade2 = clampf(minf(x + 16.5, -2.0 - x) / 1.8, 0.0, 1.0)
		else:
			end_fade2 = clampf(minf(x - 3.5, 24.5 - x) / 1.8, 0.0, 1.0)
		end_fade2 *= road_gap
		if d2 < 1.55:
			best_depth = maxf(best_depth, (1.0 - smoothstep(0.50, 1.55, d2)) * end_fade2)
		if d2 >= 1.15 and d2 < 3.2:
			var b2 := sin(((d2 - 1.15) / 2.05) * PI)
			best_berm = maxf(best_berm, b2 * end_fade2)

	return { "depth": best_depth, "berm": best_berm }

func sample_height(x: float, z: float) -> float:
	var n := _noise.get_noise_2d(x, z)
	var d := _detail_noise.get_noise_2d(x, z)

	var dist_center := Vector2(x, z).length()
	var hill_weight := smoothstep(10.0, 38.0, dist_center)
	var base_h := (n * 1.35 + d * 0.16) * (0.32 + hill_weight * 1.45)

	var edge_dist := maxf(absf(x), absf(z))
	base_h += smoothstep(28.0, 40.0, edge_dist) * 1.85

	var r_dist := _road_distance(x, z)
	var road_t := 1.0 - smoothstep(1.8, 3.8, r_dist)
	base_h = lerpf(base_h, base_h * 0.55 - 0.10, road_t)

	var tr := _trench_factor(x, z)
	base_h -= float(tr["depth"]) * 0.95
	base_h += float(tr["berm"]) * 0.30

	for cr: Dictionary in _craters:
		var cd := Vector2(x - float(cr["x"]), z - float(cr["z"])).length()
		var r := float(cr["r"])
		if cd < r * 1.35:
			if cd < r * 0.85:
				var bowl := 1.0 - (cd / (r * 0.85))
				base_h -= (bowl * bowl) * float(cr["d"])
			var rim := sin(clampf((cd - r * 0.65) / (r * 0.70), 0.0, 1.0) * PI)
			base_h += rim * 0.24

	return base_h

func sample_normal(x: float, z: float) -> Vector3:
	var eps := 0.32
	var hL := sample_height(x - eps, z)
	var hR := sample_height(x + eps, z)
	var hD := sample_height(x, z - eps)
	var hU := sample_height(x, z + eps)
	return Vector3(hL - hR, 2.0 * eps, hD - hU).normalized()

func _sample_color(x: float, z: float) -> Color:
	# Rich WW2 Normandy palette: deep olive, mossy green, dark mud brown, ash grey
	var grass_olive := Color(0.18, 0.25, 0.12)
	var grass_moss := Color(0.13, 0.19, 0.09)
	var mud_brown := Color(0.24, 0.18, 0.11)
	var road_mud := Color(0.29, 0.23, 0.15)
	var ash_grey := Color(0.14, 0.13, 0.12)

	var v := clampf(_detail_noise.get_noise_2d(x * 1.5, z * 1.5) * 0.5 + 0.5, 0.0, 1.0)
	var col := grass_olive.lerp(grass_moss, v)

	var r_dist := _road_distance(x, z)
	var road_t := 1.0 - smoothstep(1.3, 3.1, r_dist)
	col = col.lerp(road_mud, road_t)

	# Central village packed dirt / rubble ground
	var center_t := 1.0 - smoothstep(5.0, 13.0, Vector2(x, z).length())
	col = col.lerp(mud_brown, center_t * 0.55)

	# Trench muddy floor & earthen parapet
	var tr := _trench_factor(x, z)
	col = col.lerp(mud_brown.darkened(0.28), clampf(float(tr["depth"]) * 1.25, 0.0, 1.0))
	col = col.lerp(mud_brown, clampf(float(tr["berm"]) * 0.85, 0.0, 1.0))

	# Crater charred earth
	for cr: Dictionary in _craters:
		var cd := Vector2(x - float(cr["x"]), z - float(cr["z"])).length()
		var r := float(cr["r"])
		if cd < r * 1.2:
			var ct := 1.0 - smoothstep(r * 0.25, r * 1.15, cd)
			col = col.lerp(ash_grey, ct * 0.92)

	return col

func rebuild_terrain() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var step := MAP_SIZE / float(GRID_RES)
	var verts: Array[Vector3] = []
	var norms: Array[Vector3] = []
	var cols: Array[Color] = []
	var uvs: Array[Vector2] = []

	verts.resize((GRID_RES + 1) * (GRID_RES + 1))
	norms.resize((GRID_RES + 1) * (GRID_RES + 1))
	cols.resize((GRID_RES + 1) * (GRID_RES + 1))
	uvs.resize((GRID_RES + 1) * (GRID_RES + 1))

	for iz in range(GRID_RES + 1):
		var wz := -HALF_SIZE + float(iz) * step
		for ix in range(GRID_RES + 1):
			var wx := -HALF_SIZE + float(ix) * step
			var idx := iz * (GRID_RES + 1) + ix
			verts[idx] = Vector3(wx, sample_height(wx, wz), wz)
			norms[idx] = sample_normal(wx, wz)
			cols[idx] = _sample_color(wx, wz)
			uvs[idx] = Vector2(float(ix) / float(GRID_RES), float(iz) / float(GRID_RES))

	for iz in range(GRID_RES):
		for ix in range(GRID_RES):
			var i00 := iz * (GRID_RES + 1) + ix
			var i10 := i00 + 1
			var i01 := (iz + 1) * (GRID_RES + 1) + ix
			var i11 := i01 + 1

			if (ix + iz) % 2 == 0:
				_add_tri(st, i00, i10, i11, verts, norms, cols, uvs)
				_add_tri(st, i00, i11, i01, verts, norms, cols, uvs)
			else:
				_add_tri(st, i00, i10, i01, verts, norms, cols, uvs)
				_add_tri(st, i10, i11, i01, verts, norms, cols, uvs)

	var new_mesh := st.commit()

	# Subtle organic ground shader for tactile micro-variation (no flat plastic look)
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

varying vec3 world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float n1 = vnoise(world_pos.xz * 1.6);
	float n2 = vnoise(world_pos.xz * 5.5);
	float grain = (n1 * 0.65 + n2 * 0.35) - 0.5;
	ALBEDO = clamp(COLOR.rgb * (1.0 + grain * 0.24), vec3(0.02), vec3(0.95));
	ROUGHNESS = clamp(0.88 + grain * 0.10, 0.72, 0.98);
	METALLIC = 0.0;
}
"""
	var smat := ShaderMaterial.new()
	smat.shader = shader
	new_mesh.surface_set_material(0, smat)
	mesh = new_mesh

	var sb := get_node_or_null("TerrainCollider") as StaticBody3D
	if sb == null:
		sb = StaticBody3D.new()
		sb.name = "TerrainCollider"
		add_child(sb)
	var cs := sb.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if cs == null:
		cs = CollisionShape3D.new()
		cs.name = "CollisionShape3D"
		sb.add_child(cs)
	cs.shape = new_mesh.create_trimesh_shape()

func _add_tri(
	st: SurfaceTool,
	a: int, b: int, c: int,
	verts: Array[Vector3], norms: Array[Vector3], cols: Array[Color], uvs: Array[Vector2]
) -> void:
	for idx in [a, b, c]:
		st.set_color(cols[idx])
		st.set_normal(norms[idx])
		st.set_uv(uvs[idx])
		st.add_vertex(verts[idx])
