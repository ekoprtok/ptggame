class_name TacticalGrid3D
extends Node3D

const GRID_W: int = 32
const GRID_H: int = 32
const CELL_SIZE: float = 2.0
const ORIGIN_XZ: float = -32.0

var terrain: WW2Terrain3D
var astar: AStarGrid2D = AStarGrid2D.new()
var solid_cells: Dictionary = {} # Vector2i -> int (CoverType: HALF or FULL)
var trench_cells: Dictionary = {} # Vector2i -> true
var smoke_cells: Dictionary = {} # Vector2i -> int (turns left)

var reachable_cells: Dictionary = {}
var preview_path: Array[Vector2i] = []
var preview_goal: Vector2i = Vector2i(-1, -1)
var preview_aoe: Array[Vector2i] = []
var aim_from: Vector3 = Vector3.ZERO
var aim_to: Vector3 = Vector3.ZERO
var show_aim: bool = false
var overwatch_cells: Array[Vector2i] = []
var objective_zone_cells: Array[Vector2i] = []

var _overlay_mesh: MeshInstance3D

func _ready() -> void:
	_overlay_mesh = MeshInstance3D.new()
	_overlay_mesh.name = "TacticalOverlayMesh"
	_overlay_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = false
	_overlay_mesh.material_override = mat
	add_child(_overlay_mesh)

func initialize_from_world(p_terrain: WW2Terrain3D) -> void:
	terrain = p_terrain
	solid_cells.clear()
	trench_cells.clear()
	smoke_cells.clear()

	astar = AStarGrid2D.new()
	astar.region = Rect2i(0, 0, GRID_W, GRID_H)
	astar.cell_size = Vector2(1, 1)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.update()

	var space := get_world_3d().direct_space_state
	var probe_shape := BoxShape3D.new()
	probe_shape.size = Vector3(1.15, 2.6, 1.15)

	for gz in range(GRID_H):
		for gx in range(GRID_W):
			var c := Vector2i(gx, gz)
			var w := cell_to_world(c)
			if w.y < -0.45:
				trench_cells[c] = true

			var qp := PhysicsShapeQueryParameters3D.new()
			qp.shape = probe_shape
			qp.transform = Transform3D(Basis(), w + Vector3(0.0, 1.35, 0.0))
			var hits := space.intersect_shape(qp, 8)
			var cov := GameState.CoverType.NONE
			for h in hits:
				var col_obj: Object = h["collider"]
				if not (col_obj is Node):
					continue
				var n := col_obj as Node
				if n.name == "TerrainCollider":
					continue
				var owner_prop := n.get_parent()
				if owner_prop == null:
					continue
				var pname := owner_prop.name
				# Soldiers don't bake into static grid
				if pname.begins_with("AllySoldier") or pname.begins_with("AxisSoldier"):
					continue
				if pname.begins_with("Ruined") or pname.contains("Tank") or pname.begins_with("Tree") or pname.begins_with("Rock"):
					cov = maxi(cov, GameState.CoverType.FULL)
				else:
					cov = maxi(cov, GameState.CoverType.HALF)

			if cov != GameState.CoverType.NONE:
				solid_cells[c] = cov
				astar.set_point_solid(c, true)

func is_in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < GRID_W and c.y < GRID_H

func cell_to_world(c: Vector2i) -> Vector3:
	var wx := ORIGIN_XZ + (float(c.x) + 0.5) * CELL_SIZE
	var wz := ORIGIN_XZ + (float(c.y) + 0.5) * CELL_SIZE
	var wy := terrain.sample_height(wx, wz) if terrain != null else 0.0
	return Vector3(wx, wy, wz)

func world_to_cell(pos: Vector3) -> Vector2i:
	return Vector2i(
		floori((pos.x - ORIGIN_XZ) / CELL_SIZE),
		floori((pos.z - ORIGIN_XZ) / CELL_SIZE)
	)

func is_walkable(c: Vector2i) -> bool:
	return is_in_bounds(c) and not solid_cells.has(c)

func find_nearest_walkable(c: Vector2i, occupied: Dictionary = {}) -> Vector2i:
	if is_walkable(c) and not occupied.has(c):
		return c
	for r in range(1, 6):
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var test := c + Vector2i(dx, dz)
				if is_walkable(test) and not occupied.has(test):
					return test
	return c

func get_path_cells(from_cell: Vector2i, to_cell: Vector2i, occupied: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if not is_walkable(to_cell) or occupied.has(to_cell):
		return out
	var temp: Array[Vector2i] = []
	for occ: Vector2i in occupied.keys():
		if occ != from_cell and is_in_bounds(occ) and not astar.is_point_solid(occ):
			astar.set_point_solid(occ, true)
			temp.append(occ)
	var raw := astar.get_point_path(from_cell, to_cell)
	for b in temp:
		astar.set_point_solid(b, false)
	for i in range(1, raw.size()):
		out.append(Vector2i(roundi(raw[i].x), roundi(raw[i].y)))
	return out

func get_reachable_cells(origin: Vector2i, max_ap: int, occupied: Dictionary) -> Dictionary:
	var best: Dictionary = { origin: 0 }
	var frontier: Array[Vector2i] = [origin]
	while not frontier.is_empty():
		var cur: Vector2i = frontier.pop_front()
		var cur_cost: int = best[cur]
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				if dx == 0 and dz == 0:
					continue
				var nxt := cur + Vector2i(dx, dz)
				if not is_walkable(nxt) or occupied.has(nxt):
					continue
				if dx != 0 and dz != 0:
					if not is_walkable(cur + Vector2i(dx, 0)) or not is_walkable(cur + Vector2i(0, dz)):
						continue
				var nc := cur_cost + 1
				if nc <= max_ap and (not best.has(nxt) or nc < best[nxt]):
					best[nxt] = nc
					frontier.append(nxt)
	best.erase(origin)
	return best

func has_line_of_sight(from_cell: Vector2i, to_cell: Vector2i) -> bool:
	if from_cell == to_cell:
		return true
	var a := Vector2(from_cell)
	var b := Vector2(to_cell)
	var steps := int(ceil(a.distance_to(b) * 3.0))
	var last := from_cell
	for i in range(1, steps):
		var c := Vector2i(a.lerp(b, float(i) / float(steps)).round())
		if c == from_cell or c == to_cell or c == last:
			continue
		last = c
		if solid_cells.get(c, GameState.CoverType.NONE) == GameState.CoverType.FULL:
			return false
		if smoke_cells.get(c, 0) > 0:
			return false
	return true

func is_in_vision_cone(observer: Vector2i, facing: Vector2i, target: Vector2i, sight_range: int, cone_cos: float = 0.22) -> bool:
	var delta := target - observer
	var dist := Vector2(delta).length()
	if dist > float(sight_range) + 0.35:
		return false
	if not has_line_of_sight(observer, target):
		return false
	if dist <= 2.5:
		return true
	var fv := Vector2(facing).normalized()
	if fv.length_squared() < 0.01:
		fv = Vector2(0, -1)
	return fv.dot(Vector2(delta).normalized()) >= cone_cos

func get_cover_against(target_cell: Vector2i, attacker_cell: Vector2i) -> int:
	if IsoGrid.chebyshev_dist(target_cell, attacker_cell) <= 1:
		return GameState.CoverType.NONE
	var to_att := Vector2(attacker_cell - target_cell).normalized()
	var best := GameState.CoverType.HALF if trench_cells.has(target_cell) else GameState.CoverType.NONE
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			if dx == 0 and dz == 0:
				continue
			var cov_c := target_cell + Vector2i(dx, dz)
			var ctype: int = solid_cells.get(cov_c, GameState.CoverType.NONE)
			if ctype != GameState.CoverType.NONE:
				if Vector2(dx, dz).normalized().dot(to_att) > 0.35:
					best = maxi(best, ctype)
	return best

func calculate_hit_breakdown(attacker: Node, target: Node, mode: int) -> Dictionary:
	return _calc_hit_from(attacker.grid_cell, attacker.stance, attacker.suppressed, attacker.weapon, target.grid_cell, target.stance, mode)

func _calc_hit_from(att_cell: Vector2i, att_stance: int, att_supp: bool, w: WeaponData, tgt_cell: Vector2i, tgt_stance: int, mode: int) -> Dictionary:
	var dist := Vector2(att_cell - tgt_cell).length()
	var los := has_line_of_sight(att_cell, tgt_cell)
	var cov := get_cover_against(tgt_cell, att_cell)

	var acc: int = w.base_accuracy
	if mode == GameState.ActionMode.AIMED_SHOT:
		acc += 18
	elif mode == GameState.ActionMode.SUPPRESS:
		acc -= 12
	if att_stance == GameState.Stance.CROUCHING:
		acc += 8
	if dist > float(w.optimal_range):
		acc -= int(round((dist - float(w.optimal_range)) * 6.5))

	var cov_pen := 0
	if cov == GameState.CoverType.HALF:
		cov_pen = 28
	elif cov == GameState.CoverType.FULL:
		cov_pen = 52
	var stance_def := 10 if tgt_stance == GameState.Stance.CROUCHING else 0
	var supp_pen := 20 if att_supp else 0
	var final_hc := clampi(acc - cov_pen - stance_def - supp_pen, 8, 95)
	if not los or dist > float(w.max_range) + 1.5:
		final_hc = 0

	return {
		"hit_chance": final_hc,
		"has_los": los,
		"cover": cov,
		"flanked": cov == GameState.CoverType.NONE,
		"crit_chance": clampi(w.crit_chance + (12 if cov == GameState.CoverType.NONE else 0), 5, 75)
	}

func add_smoke(center: Vector2i, radius: int, turns: int) -> void:
	for dz in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var c := center + Vector2i(dx, dz)
			if is_in_bounds(c) and Vector2(dx, dz).length() <= float(radius) + 0.35:
				smoke_cells[c] = maxi(smoke_cells.get(c, 0), turns)

func tick_smoke() -> void:
	for c: Vector2i in smoke_cells.keys():
		smoke_cells[c] -= 1
		if smoke_cells[c] <= 0:
			smoke_cells.erase(c)

func register_dynamic_cover(c: Vector2i, cover_type: int) -> void:
	if not is_in_bounds(c):
		return
	solid_cells[c] = cover_type
	astar.set_point_solid(c, true)

func rebuild_overlays(selected_ap: int) -> void:
	if _overlay_mesh == null or terrain == null:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Reachable tiles
	for c: Vector2i in reachable_cells.keys():
		var cost: int = reachable_cells[c]
		var col := Color(0.22, 0.78, 0.96, 0.24) if cost <= maxi(0, selected_ap - 3) else Color(0.96, 0.76, 0.26, 0.22)
		_add_ground_quad(st, c, 0.84, col, 0.07)

	# Overwatch cells
	for oc: Vector2i in overwatch_cells:
		_add_ground_quad(st, oc, 0.80, Color(0.25, 0.88, 0.98, 0.16), 0.06)

	# Objective extraction zone
	for zc: Vector2i in objective_zone_cells:
		_add_ground_quad(st, zc, 0.92, Color(0.96, 0.80, 0.24, 0.34), 0.08)

	# Grenade AoE
	for ac: Vector2i in preview_aoe:
		_add_ground_quad(st, ac, 0.88, Color(0.98, 0.38, 0.18, 0.38), 0.09)

	# Path preview ribbon
	if not preview_path.is_empty():
		for pc: Vector2i in preview_path:
			var is_goal := (pc == preview_goal)
			var pcol := Color(0.32, 0.96, 0.48, 0.45) if is_goal else Color(0.98, 0.86, 0.26, 0.34)
			_add_ground_quad(st, pc, 0.65 if is_goal else 0.34, pcol, 0.10)

	# Aim line
	if show_aim and aim_from.distance_to(aim_to) > 0.2:
		var dir := (aim_to - aim_from).normalized()
		var side := dir.cross(Vector3.UP).normalized() * 0.06
		var p1 := aim_from + Vector3(0, 1.1, 0)
		var p2 := aim_to + Vector3(0, 1.1, 0)
		_add_quad_pts(st, p1 - side, p1 + side, p2 + side, p2 - side, Color(0.98, 0.26, 0.22, 0.85))

	_overlay_mesh.mesh = st.commit()

func _add_ground_quad(st: SurfaceTool, c: Vector2i, ratio: float, col: Color, y_lift: float) -> void:
	var half := CELL_SIZE * 0.5 * ratio
	var wx := ORIGIN_XZ + (float(c.x) + 0.5) * CELL_SIZE
	var wz := ORIGIN_XZ + (float(c.y) + 0.5) * CELL_SIZE
	var p0 := Vector3(wx - half, terrain.sample_height(wx - half, wz - half) + y_lift, wz - half)
	var p1 := Vector3(wx + half, terrain.sample_height(wx + half, wz - half) + y_lift, wz - half)
	var p2 := Vector3(wx + half, terrain.sample_height(wx + half, wz + half) + y_lift, wz + half)
	var p3 := Vector3(wx - half, terrain.sample_height(wx - half, wz + half) + y_lift, wz + half)
	_add_quad_pts(st, p0, p1, p2, p3, col)

func _add_quad_pts(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, col: Color) -> void:
	for v in [p0, p1, p2, p0, p2, p3]:
		st.set_color(col)
		st.set_normal(Vector3.UP)
		st.add_vertex(v)
