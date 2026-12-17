class_name TacticalAI
extends RefCounted

# Returns an Array of action dictionaries for a single AI unit to execute sequentially
static func plan_unit_turn(ai_unit: Soldier, grid: GridManager, all_units: Array) -> Array[Dictionary]:
	var plan: Array[Dictionary] = []
	if not ai_unit.is_alive() or ai_unit.ap <= 0:
		return plan

	var allies: Array[Soldier] = []
	var enemies: Array[Soldier] = []
	var occupied: Dictionary = {}

	for u: Soldier in all_units:
		if not u.is_alive():
			continue
		occupied[u.grid_cell] = u
		if u.profile.team == ai_unit.profile.team:
			if u != ai_unit:
				allies.append(u)
		else:
			enemies.append(u)

	if enemies.is_empty():
		return plan

	# Find visible targets from current or reachable tiles
	var sim_ap := ai_unit.ap
	var cur_cell := ai_unit.grid_cell

	# Evaluate best grenade cluster if available
	if ai_unit.frag_grenades > 0 and sim_ap >= 4:
		var best_grenade := _find_best_grenade_target(ai_unit, enemies, grid)
		if not best_grenade.is_empty():
			plan.append({ "type": "grenade", "target_cell": best_grenade["cell"] })
			sim_ap -= 4

	# Check best shot from current cell first
	var current_shot := _best_shot_from(cur_cell, ai_unit, enemies, grid, sim_ap)
	var reachable := grid.get_reachable_cells(cur_cell, maxi(0, sim_ap - 3), occupied)

	var best_move_score := -9999.0
	var best_move_cell := cur_cell
	var best_move_cost := 0

	# Score staying put
	best_move_score = _score_position(cur_cell, 0, ai_unit, enemies, grid, sim_ap)

	for cell: Vector2i in reachable.keys():
		var cost: int = reachable[cell]
		var s := _score_position(cell, cost, ai_unit, enemies, grid, sim_ap - cost)
		if s > best_move_score:
			best_move_score = s
			best_move_cell = cell
			best_move_cost = cost

	# Move if a clearly better position exists (or no current shot)
	if best_move_cell != cur_cell and (best_move_score > _score_position(cur_cell, 0, ai_unit, enemies, grid, sim_ap) + 8.0 or current_shot.is_empty()):
		var path := grid.get_path_cells(cur_cell, best_move_cell, occupied)
		if not path.is_empty():
			plan.append({ "type": "move", "path": path, "cost": best_move_cost })
			cur_cell = best_move_cell
			sim_ap -= best_move_cost

	# After moving (or staying), attempt to shoot or suppress
	var shot := _best_shot_from(cur_cell, ai_unit, enemies, grid, sim_ap)
	if not shot.is_empty():
		plan.append(shot)
		sim_ap -= shot["ap_cost"]

	# If enough AP remains, crouch or set Overwatch facing nearest enemy
	var nearest := _nearest_enemy(cur_cell, enemies)
	if nearest != null:
		plan.append({ "type": "face", "target_cell": nearest.grid_cell })
	if sim_ap >= 3:
		plan.append({ "type": "overwatch" })
	elif sim_ap >= 1 and ai_unit.stance == GameState.Stance.STANDING:
		plan.append({ "type": "stance", "stance": GameState.Stance.CROUCHING })

	return plan

static func _score_position(cell: Vector2i, move_cost: int, ai_unit: Soldier, enemies: Array[Soldier], grid: GridManager, rem_ap: int) -> float:
	var score: float = -float(move_cost) * 1.5
	var nearest := _nearest_enemy(cell, enemies)
	if nearest == null:
		return score

	# Cover bonus against nearest/visible enemies
	var cov := grid.get_cover_against(cell, nearest.grid_cell)
	if cov == GameState.CoverType.FULL:
		score += 34.0
	elif cov == GameState.CoverType.HALF:
		score += 22.0

	# Check shooting opportunity from this cell
	var shot := _best_shot_from(cell, ai_unit, enemies, grid, rem_ap)
	if not shot.is_empty():
		score += 25.0 + float(shot["hit_chance"]) * 0.4
		if shot.get("flanked", false):
			score += 18.0
	else:
		# Prefer moving closer into optimal range if no LoS yet
		var d := IsoGrid.grid_dist(cell, nearest.grid_cell)
		score -= absf(d - float(ai_unit.profile.weapon.optimal_range)) * 2.5

	return score

static func _best_shot_from(cell: Vector2i, ai_unit: Soldier, enemies: Array[Soldier], grid: GridManager, avail_ap: int) -> Dictionary:
	var w := ai_unit.profile.weapon
	if avail_ap < w.snap_ap:
		return {}

	var best: Dictionary = {}
	var best_val := -1.0

	for target in enemies:
		var mode := GameState.ActionMode.AIMED_SHOT if avail_ap >= w.aimed_ap else GameState.ActionMode.SNAP_SHOT
		var ap_cost := w.aimed_ap if mode == GameState.ActionMode.AIMED_SHOT else w.snap_ap
		if w.can_suppress and avail_ap >= w.suppress_ap and randf() < 0.35:
			mode = GameState.ActionMode.SUPPRESS
			ap_cost = w.suppress_ap

		var bd := CombatResolver.calculate_hit_breakdown(
			grid, cell, ai_unit.stance, ai_unit.suppressed, w, target.grid_cell, target.stance, mode
		)
		var hc: int = bd["hit_chance"]
		if hc <= 0:
			continue
		var val := float(hc) + (15.0 if bd["flanked"] else 0.0) + (20.0 if target.hp <= 40 else 0.0)
		if val > best_val:
			best_val = val
			best = {
				"type": "shoot",
				"target": target,
				"mode": mode,
				"ap_cost": ap_cost,
				"hit_chance": hc,
				"flanked": bd["flanked"]
			}
	return best

static func _find_best_grenade_target(ai_unit: Soldier, enemies: Array[Soldier], grid: GridManager) -> Dictionary:
	var best_cell := Vector2i(-1, -1)
	var best_hits := 0
	for target in enemies:
		var dist := IsoGrid.grid_dist(ai_unit.grid_cell, target.grid_cell)
		if dist > 6.5 or dist < 2.2:
			continue
		var hits := 0
		for other in enemies:
			if IsoGrid.grid_dist(target.grid_cell, other.grid_cell) <= 1.6:
				hits += 1
		if hits > best_hits and grid.has_line_of_sight(ai_unit.grid_cell, target.grid_cell):
			best_hits = hits
			best_cell = target.grid_cell
	if best_hits >= 2:
		return { "cell": best_cell, "hits": best_hits }
	return {}

static func _nearest_enemy(cell: Vector2i, enemies: Array[Soldier]) -> Soldier:
	var best: Soldier = null
	var best_d := 999999.0
	for e in enemies:
		var d := IsoGrid.grid_dist(cell, e.grid_cell)
		if d < best_d:
			best_d = d
			best = e
	return best
