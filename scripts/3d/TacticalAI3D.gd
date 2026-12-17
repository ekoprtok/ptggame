class_name TacticalAI3D
extends RefCounted

static func plan_unit_turn(ai_unit: Node, grid: TacticalGrid3D, all_units: Array) -> Array[Dictionary]:
	var plan: Array[Dictionary] = []
	if not ai_unit.is_alive() or ai_unit.ap <= 0:
		return plan

	var enemies: Array = []
	var occupied: Dictionary = {}
	for u in all_units:
		if not u.is_alive():
			continue
		occupied[u.grid_cell] = u
		if u.team != ai_unit.team:
			enemies.append(u)

	if enemies.is_empty():
		return plan

	var sim_ap: int = ai_unit.ap
	var cur_cell: Vector2i = ai_unit.grid_cell

	if ai_unit.frag_grenades > 0 and sim_ap >= 4:
		var gr := _find_best_grenade(ai_unit, enemies, grid)
		if not gr.is_empty():
			plan.append({ "type": "grenade", "target_cell": gr["cell"] })
			sim_ap -= 4

	var cur_shot := _best_shot_from(cur_cell, ai_unit, enemies, grid, sim_ap)
	var reachable := grid.get_reachable_cells(cur_cell, maxi(0, sim_ap - 3), occupied)

	var stay_score := _score_pos(cur_cell, 0, ai_unit, enemies, grid, sim_ap)
	var best_score := stay_score
	var best_cell := cur_cell
	var best_cost := 0

	for c: Vector2i in reachable.keys():
		var cost: int = reachable[c]
		var s := _score_pos(c, cost, ai_unit, enemies, grid, sim_ap - cost)
		if s > best_score:
			best_score = s
			best_cell = c
			best_cost = cost

	if best_cell != cur_cell and (best_score > stay_score + 6.0 or cur_shot.is_empty()):
		var path := grid.get_path_cells(cur_cell, best_cell, occupied)
		if not path.is_empty():
			plan.append({ "type": "move", "path": path, "cost": best_cost })
			cur_cell = best_cell
			sim_ap -= best_cost

	var shot := _best_shot_from(cur_cell, ai_unit, enemies, grid, sim_ap)
	if not shot.is_empty():
		plan.append(shot)
		sim_ap -= int(shot["ap_cost"])

	var nearest := _nearest_enemy(cur_cell, enemies)
	if nearest != null:
		plan.append({ "type": "face", "target_cell": nearest.grid_cell })
	if sim_ap >= 3:
		plan.append({ "type": "overwatch" })
	elif sim_ap >= 1 and ai_unit.stance == GameState.Stance.STANDING:
		plan.append({ "type": "stance", "stance": GameState.Stance.CROUCHING })

	return plan

static func _score_pos(cell: Vector2i, move_cost: int, ai_unit: Node, enemies: Array, grid: TacticalGrid3D, rem_ap: int) -> float:
	var score := -float(move_cost) * 1.4
	var nearest := _nearest_enemy(cell, enemies)
	if nearest == null:
		return score
	var cov := grid.get_cover_against(cell, nearest.grid_cell)
	if cov == GameState.CoverType.FULL:
		score += 32.0
	elif cov == GameState.CoverType.HALF:
		score += 20.0
	var shot := _best_shot_from(cell, ai_unit, enemies, grid, rem_ap)
	if not shot.is_empty():
		score += 24.0 + float(shot["hit_chance"]) * 0.4
		if shot.get("flanked", false):
			score += 15.0
	else:
		var d := Vector2(cell - nearest.grid_cell).length()
		score -= absf(d - float(ai_unit.weapon.optimal_range)) * 2.2
	return score

static func _best_shot_from(cell: Vector2i, ai_unit: Node, enemies: Array, grid: TacticalGrid3D, avail_ap: int) -> Dictionary:
	var w: WeaponData = ai_unit.weapon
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
		var bd := grid._calc_hit_from(cell, ai_unit.stance, ai_unit.suppressed, w, target.grid_cell, target.stance, mode)
		var hc: int = bd["hit_chance"]
		if hc <= 0:
			continue
		var val := float(hc) + (15.0 if bd["flanked"] else 0.0) + (18.0 if target.hp <= 40 else 0.0)
		if val > best_val:
			best_val = val
			best = { "type": "shoot", "target": target, "mode": mode, "ap_cost": ap_cost, "hit_chance": hc, "flanked": bd["flanked"] }
	return best

static func _find_best_grenade(ai_unit: Node, enemies: Array, grid: TacticalGrid3D) -> Dictionary:
	var best_cell := Vector2i(-1, -1)
	var best_hits := 0
	for t in enemies:
		var d := Vector2(ai_unit.grid_cell - t.grid_cell).length()
		if d > 7.0 or d < 2.2:
			continue
		var hits := 0
		for o in enemies:
			if Vector2(t.grid_cell - o.grid_cell).length() <= 1.8:
				hits += 1
		if hits > best_hits and grid.has_line_of_sight(ai_unit.grid_cell, t.grid_cell):
			best_hits = hits
			best_cell = t.grid_cell
	return { "cell": best_cell } if best_hits >= 2 else {}

static func _nearest_enemy(cell: Vector2i, enemies: Array) -> Node:
	var best: Node = null
	var best_d := 999999.0
	for e in enemies:
		var d := Vector2(cell - e.grid_cell).length()
		if d < best_d:
			best_d = d
			best = e
	return best
