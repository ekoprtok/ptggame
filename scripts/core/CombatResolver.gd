class_name CombatResolver
extends RefCounted

static func calculate_hit_breakdown(
	grid: GridManager,
	attacker_cell: Vector2i,
	attacker_stance: int,
	attacker_suppressed: bool,
	weapon: WeaponData,
	target_cell: Vector2i,
	target_stance: int,
	shot_mode: int
) -> Dictionary:
	var dist := IsoGrid.grid_dist(attacker_cell, target_cell)
	var has_los := grid.has_line_of_sight(attacker_cell, target_cell)
	var cover := grid.get_cover_against(target_cell, attacker_cell)

	var acc: int = weapon.base_accuracy
	if shot_mode == GameState.ActionMode.AIMED_SHOT:
		acc += 18
	elif shot_mode == GameState.ActionMode.SUPPRESS:
		acc -= 12

	# Stance accuracy bonus
	if attacker_stance == GameState.Stance.CROUCHING:
		acc += 6
	elif attacker_stance == GameState.Stance.PRONE:
		acc += 12

	# Distance falloff beyond optimal range
	var range_penalty: int = 0
	if dist > float(weapon.optimal_range):
		range_penalty = int(round((dist - float(weapon.optimal_range)) * 8.0))
	acc -= range_penalty

	# Cover & target stance defense
	var cover_penalty: int = 0
	if cover == GameState.CoverType.HALF:
		cover_penalty = 30
	elif cover == GameState.CoverType.FULL:
		cover_penalty = 55

	# Target crouching/prone behind cover gets extra defense
	var stance_def: int = 0
	if target_stance == GameState.Stance.CROUCHING:
		stance_def = 10 if cover != GameState.CoverType.NONE else 5
	elif target_stance == GameState.Stance.PRONE:
		stance_def = 18 if cover != GameState.CoverType.NONE else 12

	var supp_penalty: int = 20 if attacker_suppressed else 0

	var final_chance := clampi(acc - cover_penalty - stance_def - supp_penalty, 5, 95)
	if not has_los or dist > float(weapon.max_range) + 0.35:
		final_chance = 0

	return {
		"hit_chance": final_chance,
		"has_los": has_los,
		"distance": dist,
		"cover": cover,
		"flanked": cover == GameState.CoverType.NONE,
		"cover_penalty": cover_penalty,
		"range_penalty": range_penalty,
		"suppression_penalty": supp_penalty,
		"crit_chance": clampi(weapon.crit_chance + (10 if cover == GameState.CoverType.NONE else 0), 5, 75)
	}

static func find_blocking_cover_near_target(grid: GridManager, attacker_cell: Vector2i, target_cell: Vector2i) -> Vector2i:
	var to_attacker := Vector2(attacker_cell - target_cell).normalized()
	var best_cell := Vector2i(-1, -1)
	var best_dot: float = 0.35
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			var c := target_cell + Vector2i(dx, dy)
			var t := grid.get_tile(c)
			if t != null and t.cover_type != GameState.CoverType.NONE:
				var d := Vector2(dx, dy).normalized().dot(to_attacker)
				if d > best_dot:
					best_dot = d
					best_cell = c
	return best_cell
