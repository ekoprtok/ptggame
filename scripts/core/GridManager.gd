class_name GridManager
extends RefCounted

class TileInfo:
	var cell: Vector2i
	var terrain: int = GameState.TileType.GRASS
	var cover_type: int = GameState.CoverType.NONE
	var cover_hp: int = 0
	var cover_max_hp: int = 0
	var cover_kind: String = "" # "sandbag", "crate", "wall", "bunker"
	var smoke_turns: int = 0
	var scorch_intensity: float = 0.0

	func is_walkable() -> bool:
		return terrain != GameState.TileType.WATER and cover_type == GameState.CoverType.NONE

	func blocks_los() -> bool:
		return cover_type == GameState.CoverType.FULL or smoke_turns > 0

	func move_cost() -> int:
		return 2 if terrain == GameState.TileType.ROUGH else 1

var width: int = 20
var height: int = 20
var tiles: Dictionary = {} # Vector2i -> TileInfo
var astar: AStarGrid2D = AStarGrid2D.new()
var visible_cells: Dictionary = {} # Vector2i -> true
var explored_cells: Dictionary = {} # Vector2i -> true

func initialize(w: int, h: int) -> void:
	width = w
	height = h
	tiles.clear()
	visible_cells.clear()
	explored_cells.clear()

	for y in range(height):
		for x in range(width):
			var c := Vector2i(x, y)
			var t := TileInfo.new()
			t.cell = c
			tiles[c] = t

	astar = AStarGrid2D.new()
	astar.region = Rect2i(0, 0, width, height)
	astar.cell_size = Vector2(1, 1)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.update()

func is_in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height

func get_tile(cell: Vector2i) -> TileInfo:
	return tiles.get(cell, null)

func set_terrain(cell: Vector2i, terrain_type: int) -> void:
	var t := get_tile(cell)
	if t == null:
		return
	t.terrain = terrain_type
	_sync_astar_cell(cell)

func set_cover(cell: Vector2i, ctype: int, kind: String = "") -> void:
	var t := get_tile(cell)
	if t == null:
		return
	t.cover_type = ctype
	t.cover_kind = kind
	match ctype:
		GameState.CoverType.HALF:
			var hp_val := 80 if kind == "hedgehog" else 45
			t.cover_max_hp = hp_val
			t.cover_hp = hp_val
		GameState.CoverType.FULL:
			var full_hp := 140 if kind == "bunker" else (130 if kind == "wreck" else (70 if kind == "tree" else 95))
			t.cover_max_hp = full_hp
			t.cover_hp = full_hp
		_:
			t.cover_max_hp = 0
			t.cover_hp = 0
	_sync_astar_cell(cell)

func damage_cover(cell: Vector2i, dmg: int) -> bool:
	var t := get_tile(cell)
	if t == null or t.cover_type == GameState.CoverType.NONE:
		return false
	t.cover_hp = maxi(0, t.cover_hp - dmg)
	if t.cover_hp <= 0:
		t.cover_type = GameState.CoverType.NONE
		t.cover_kind = ""
		t.terrain = GameState.TileType.ROUGH
		t.scorch_intensity = maxf(t.scorch_intensity, 0.7)
		_sync_astar_cell(cell)
		return true
	return false

func add_smoke(center: Vector2i, radius: int, turns: int) -> void:
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var c := center + Vector2i(dx, dy)
			if is_in_bounds(c) and Vector2(dx, dy).length() <= float(radius) + 0.35:
				var t := get_tile(c)
				t.smoke_turns = maxi(t.smoke_turns, turns)

func tick_smoke() -> void:
	for t: TileInfo in tiles.values():
		if t.smoke_turns > 0:
			t.smoke_turns -= 1

func _sync_astar_cell(cell: Vector2i) -> void:
	var t := get_tile(cell)
	if t == null:
		return
	astar.set_point_solid(cell, not t.is_walkable())
	astar.set_point_weight_scale(cell, float(t.move_cost()))

func get_path_cells(from_cell: Vector2i, to_cell: Vector2i, occupied_cells: Dictionary) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if not is_in_bounds(from_cell) or not is_in_bounds(to_cell):
		return result
	var target_tile := get_tile(to_cell)
	if target_tile == null or not target_tile.is_walkable() or occupied_cells.has(to_cell):
		return result

	var temp_blocked: Array[Vector2i] = []
	for occ: Vector2i in occupied_cells.keys():
		if occ != from_cell and is_in_bounds(occ) and not astar.is_point_solid(occ):
			astar.set_point_solid(occ, true)
			temp_blocked.append(occ)

	var raw_path: PackedVector2Array = astar.get_point_path(from_cell, to_cell)

	for b in temp_blocked:
		astar.set_point_solid(b, false)

	for i in range(1, raw_path.size()):
		result.append(Vector2i(roundi(raw_path[i].x), roundi(raw_path[i].y)))
	return result

func get_path_ap_cost(path: Array[Vector2i]) -> int:
	var cost: int = 0
	for c in path:
		var t := get_tile(c)
		if t != null:
			cost += t.move_cost()
	return cost

func get_reachable_cells(origin: Vector2i, max_ap: int, occupied_cells: Dictionary) -> Dictionary:
	# Returns Dictionary[Vector2i, int] -> minimum AP cost to reach cell
	var best_cost: Dictionary = { origin: 0 }
	var frontier: Array[Vector2i] = [origin]

	while not frontier.is_empty():
		var current: Vector2i = frontier.pop_front()
		var cur_cost: int = best_cost[current]

		for dy in range(-1, 2):
			for dx in range(-1, 2):
				if dx == 0 and dy == 0:
					continue
				var nxt := current + Vector2i(dx, dy)
				if not is_in_bounds(nxt):
					continue
				if occupied_cells.has(nxt):
					continue
				var nxt_tile := get_tile(nxt)
				if nxt_tile == null or not nxt_tile.is_walkable():
					continue
				# Prevent cutting corners around obstacles
				if dx != 0 and dy != 0:
					var side1 := get_tile(current + Vector2i(dx, 0))
					var side2 := get_tile(current + Vector2i(0, dy))
					if side1 == null or not side1.is_walkable() or side2 == null or not side2.is_walkable():
						continue
				var new_cost: int = cur_cost + nxt_tile.move_cost()
				if new_cost <= max_ap:
					if not best_cost.has(nxt) or new_cost < best_cost[nxt]:
						best_cost[nxt] = new_cost
						frontier.append(nxt)

	best_cost.erase(origin)
	return best_cost

func has_line_of_sight(from_cell: Vector2i, to_cell: Vector2i) -> bool:
	if from_cell == to_cell:
		return true
	var a := Vector2(from_cell)
	var b := Vector2(to_cell)
	var dist := a.distance_to(b)
	var steps := int(ceil(dist * 3.0))
	if steps <= 1:
		return true

	var last_checked := from_cell
	for i in range(1, steps):
		var t_val := float(i) / float(steps)
		var sample := a.lerp(b, t_val)
		var cell := Vector2i(roundi(sample.x), roundi(sample.y))
		if cell == from_cell or cell == to_cell or cell == last_checked:
			continue
		last_checked = cell
		var tile := get_tile(cell)
		if tile != null and tile.blocks_los():
			return false
	return true

func is_in_vision_cone(observer_cell: Vector2i, facing: Vector2i, target_cell: Vector2i, sight_range: int, cone_cos: float = 0.25) -> bool:
	var delta := target_cell - observer_cell
	var dist := Vector2(delta).length()
	if dist > float(sight_range) + 0.35:
		return false
	if not has_line_of_sight(observer_cell, target_cell):
		return false
	# Close peripheral awareness within 2.5 tiles
	if dist <= 2.5:
		return true
	var fvec := Vector2(facing).normalized()
	if fvec.length_squared() < 0.01:
		fvec = Vector2(1, 0)
	var dvec := Vector2(delta).normalized()
	return fvec.dot(dvec) >= cone_cos

func get_cover_against(target_cell: Vector2i, attacker_cell: Vector2i) -> int:
	if IsoGrid.chebyshev_dist(target_cell, attacker_cell) <= 1:
		return GameState.CoverType.NONE
	var to_attacker := Vector2(attacker_cell - target_cell).normalized()
	var best_cover: int = GameState.CoverType.NONE

	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			var cov_cell := target_cell + Vector2i(dx, dy)
			var tile := get_tile(cov_cell)
			if tile == null or tile.cover_type == GameState.CoverType.NONE:
				continue
			var to_cov := Vector2(dx, dy).normalized()
			# Cover protects if it lies between target and attacker (flanking bypasses cover)
			if to_cov.dot(to_attacker) > 0.35:
				best_cover = maxi(best_cover, tile.cover_type)
	return best_cover

func get_adjacent_cover_cells(cell: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			var c := cell + Vector2i(dx, dy)
			var t := get_tile(c)
			if t != null and t.cover_type != GameState.CoverType.NONE:
				out.append(c)
	return out

func recompute_fog(observers: Array) -> void:
	visible_cells.clear()
	for u in observers:
		if not u.is_alive():
			continue
		var r: int = u.get_effective_sight_range()
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var c: Vector2i = u.grid_cell + Vector2i(dx, dy)
				if not is_in_bounds(c):
					continue
				if is_in_vision_cone(u.grid_cell, u.facing, c, r, 0.15):
					visible_cells[c] = true
					explored_cells[c] = true
