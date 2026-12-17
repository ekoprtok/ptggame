class_name BattleScene
extends Node2D

var grid: GridManager = GridManager.new()
var allies: Array[Soldier] = []
var enemies: Array[Soldier] = []
var all_units: Array[Soldier] = []

var selected_unit: Soldier = null
var active_mode: int = GameState.ActionMode.MOVE
var pending_move_path: Array[Vector2i] = []
var pending_move_cost: int = 0
var pending_target_unit: Soldier = null
var pending_grenade_cell: Vector2i = Vector2i(-1, -1)

@onready var world_renderer: IsoWorldRenderer = $WorldRenderer
@onready var cover_layer: Node2D = $CoverLayer
@onready var units_layer: Node2D = $UnitsLayer
@onready var fx_layer: BattleFX = $FXLayer
@onready var cam: TouchCamera = $TouchCamera
@onready var hud: TacticalHUD = $TacticalHUD

func _ready() -> void:
	_setup_hud_connections()
	cam.cell_tapped.connect(_on_world_tapped)
	start_mission()

func _setup_hud_connections() -> void:
	hud.squad_unit_clicked.connect(_on_squad_unit_clicked)
	hud.mode_requested.connect(_on_mode_requested)
	hud.stance_requested.connect(_on_stance_requested)
	hud.overwatch_requested.connect(_on_overwatch_requested)
	hud.confirm_action_requested.connect(_on_confirm_action_requested)
	hud.cancel_action_requested.connect(_on_cancel_action_requested)
	hud.end_turn_requested.connect(_on_end_turn_requested)
	hud.restart_requested.connect(_on_restart_requested)

func start_mission() -> void:
	GameState.reset()
	_clear_units()
	pending_move_path.clear()
	pending_target_unit = null
	pending_grenade_cell = Vector2i(-1, -1)
	hud.hide_confirm()
	hud._end_modal.visible = false

	var mission := MissionBuilder.build_skirmish_mission(grid)
	for p: UnitProfile in mission["allies"]:
		var s := Soldier.new()
		units_layer.add_child(s)
		s.setup(p)
		allies.append(s)
		all_units.append(s)

	for p: UnitProfile in mission["enemies"]:
		var s := Soldier.new()
		units_layer.add_child(s)
		s.setup(p)
		enemies.append(s)
		all_units.append(s)

	world_renderer.setup(grid, all_units, cover_layer)
	_refresh_visibility()

	hud.rebuild_squad_bar(allies)
	EventBus.turn_started.emit(GameState.Team.ALLY, 1)
	if not allies.is_empty():
		_select_unit(allies[0], false)
		cam.focus_on(IsoGrid.grid_to_world(Vector2i(7, 9)), true)
	EventBus.status_message.emit("Normandy Crossroads: Eliminate enemy garrison")

func _clear_units() -> void:
	for u in all_units:
		if is_instance_valid(u):
			u.queue_free()
	allies.clear()
	enemies.clear()
	all_units.clear()
	selected_unit = null

func _get_occupied_map(exclude: Soldier = null) -> Dictionary:
	var occ: Dictionary = {}
	for u in all_units:
		if u.is_alive() and u != exclude:
			occ[u.grid_cell] = u
	return occ

func _get_unit_at(cell: Vector2i) -> Soldier:
	for u in all_units:
		if u.is_alive() and u.grid_cell == cell:
			return u
	return null

func _refresh_visibility() -> void:
	grid.recompute_fog(allies)
	for e in enemies:
		var spotted := e.is_alive() and grid.visible_cells.has(e.grid_cell)
		e.set_spotted_state(spotted)
	world_renderer.refresh()

func _select_unit(u: Soldier, focus_cam: bool = false) -> void:
	if selected_unit != null and is_instance_valid(selected_unit):
		selected_unit.set_selected_state(false)
	selected_unit = u
	if selected_unit != null:
		selected_unit.set_selected_state(true)
		if focus_cam:
			cam.focus_on(selected_unit.position)
	_clear_previews()
	active_mode = GameState.ActionMode.MOVE
	_recompute_reachable()
	hud.update_unit_controls(selected_unit, active_mode, GameState.active_team == GameState.Team.ALLY)

func _recompute_reachable() -> void:
	world_renderer.selected_unit = selected_unit
	if selected_unit == null or not selected_unit.is_alive() or active_mode != GameState.ActionMode.MOVE or GameState.active_team != GameState.Team.ALLY:
		world_renderer.reachable_cells.clear()
	else:
		world_renderer.reachable_cells = grid.get_reachable_cells(selected_unit.grid_cell, selected_unit.ap, _get_occupied_map(selected_unit))
	world_renderer.queue_redraw()

func _clear_previews() -> void:
	pending_move_path.clear()
	pending_move_cost = 0
	pending_target_unit = null
	pending_grenade_cell = Vector2i(-1, -1)
	world_renderer.preview_path.clear()
	world_renderer.preview_goal = Vector2i(-1, -1)
	world_renderer.preview_aoe_cells.clear()
	world_renderer.hovered_enemy = null
	hud.hide_confirm()
	world_renderer.queue_redraw()

func _on_squad_unit_clicked(u: Soldier) -> void:
	if GameState.is_busy or GameState.active_team != GameState.Team.ALLY or not u.is_alive():
		return
	_select_unit(u, true)

func _on_mode_requested(mode: int) -> void:
	if GameState.is_busy or selected_unit == null or GameState.active_team != GameState.Team.ALLY:
		return
	_clear_previews()
	active_mode = mode
	_recompute_reachable()
	hud.update_unit_controls(selected_unit, active_mode, true)
	match mode:
		GameState.ActionMode.MOVE:
			EventBus.status_message.emit("Tap a highlighted tile to preview move")
		GameState.ActionMode.SNAP_SHOT, GameState.ActionMode.AIMED_SHOT, GameState.ActionMode.SUPPRESS:
			EventBus.status_message.emit("Tap a visible enemy to target")
		GameState.ActionMode.FRAG_GRENADE, GameState.ActionMode.SMOKE_GRENADE:
			EventBus.status_message.emit("Tap target tile within throw range (6 tiles)")
		GameState.ActionMode.ROTATE:
			EventBus.status_message.emit("Tap any direction tile to turn facing (0 AP)")

func _on_stance_requested(new_stance: int) -> void:
	if GameState.is_busy or selected_unit == null or GameState.active_team != GameState.Team.ALLY:
		return
	if selected_unit.stance == new_stance or selected_unit.ap < 1:
		return
	selected_unit.spend_ap(1)
	selected_unit.set_stance(new_stance)
	_refresh_visibility()
	_recompute_reachable()
	hud.update_unit_controls(selected_unit, active_mode, true)

func _on_overwatch_requested() -> void:
	if GameState.is_busy or selected_unit == null or GameState.active_team != GameState.Team.ALLY:
		return
	if selected_unit.activate_overwatch():
		_clear_previews()
		_recompute_reachable()
		hud.update_unit_controls(selected_unit, active_mode, true)
		fx_layer.spawn_text(selected_unit.position, "OVERWATCH", Color(0.32, 0.90, 0.98))
		EventBus.status_message.emit("%s is on Overwatch" % selected_unit.profile.unit_name)

func _on_world_tapped(world_pos: Vector2) -> void:
	if GameState.is_busy or GameState.active_team != GameState.Team.ALLY:
		return
	var cell := IsoGrid.world_to_grid(world_pos)
	if not grid.is_in_bounds(cell):
		return

	var tapped_unit := _get_unit_at(cell)
	if tapped_unit != null and tapped_unit.profile.team == GameState.Team.ALLY:
		_select_unit(tapped_unit, false)
		return

	if selected_unit == null or not selected_unit.is_alive():
		return

	if active_mode == GameState.ActionMode.ROTATE:
		selected_unit.set_facing_toward(cell)
		_refresh_visibility()
		active_mode = GameState.ActionMode.MOVE
		_recompute_reachable()
		hud.update_unit_controls(selected_unit, active_mode, true)
		return

	# If player taps a spotted enemy while in MOVE mode, automatically switch to Snap Shot preview
	if tapped_unit != null and tapped_unit.profile.team == GameState.Team.ENEMY and tapped_unit.is_spotted:
		if active_mode == GameState.ActionMode.MOVE:
			active_mode = GameState.ActionMode.SNAP_SHOT
			_recompute_reachable()
			hud.update_unit_controls(selected_unit, active_mode, true)
		_preview_shot_at(tapped_unit)
		return

	match active_mode:
		GameState.ActionMode.MOVE:
			_handle_move_tap(cell)
		GameState.ActionMode.FRAG_GRENADE, GameState.ActionMode.SMOKE_GRENADE:
			_preview_grenade_at(cell)

func _handle_move_tap(cell: Vector2i) -> void:
	if not world_renderer.reachable_cells.has(cell):
		_clear_previews()
		return
	# Tap same preview tile a second time -> execute immediately!
	if not pending_move_path.is_empty() and pending_move_path[-1] == cell:
		_on_confirm_action_requested()
		return
	var path := grid.get_path_cells(selected_unit.grid_cell, cell, _get_occupied_map(selected_unit))
	if path.is_empty():
		return
	pending_move_path = path
	pending_move_cost = world_renderer.reachable_cells[cell]
	world_renderer.preview_path = path
	world_renderer.preview_goal = cell
	world_renderer.queue_redraw()
	var adj_cov := grid.get_adjacent_cover_cells(cell).size()
	var cov_note := " | Near Cover" if adj_cov > 0 else " | Exposed"
	hud.show_confirm("Move: %d AP%s" % [pending_move_cost, cov_note], "MOVE")

func _preview_shot_at(target: Soldier) -> void:
	var w := selected_unit.profile.weapon
	var ap_needed := w.snap_ap
	var mode_label := "Snap Shot"
	if active_mode == GameState.ActionMode.AIMED_SHOT:
		ap_needed = w.aimed_ap
		mode_label = "Aimed Shot"
	elif active_mode == GameState.ActionMode.SUPPRESS:
		ap_needed = w.suppress_ap
		mode_label = "Suppress"

	if selected_unit.ap < ap_needed:
		EventBus.status_message.emit("Not enough AP (%d needed)" % ap_needed)
		return

	var bd := CombatResolver.calculate_hit_breakdown(
		grid, selected_unit.grid_cell, selected_unit.stance, selected_unit.suppressed,
		w, target.grid_cell, target.stance, active_mode
	)
	if bd["hit_chance"] <= 0:
		EventBus.status_message.emit("No Line of Sight or out of range")
		_clear_previews()
		return

	pending_target_unit = target
	world_renderer.hovered_enemy = target
	world_renderer.queue_redraw()
	var cov_txt := "Flanked!" if bd["flanked"] else ("Full Cover" if bd["cover"] == GameState.CoverType.FULL else "Half Cover")
	hud.show_confirm("%s (%d AP) | Hit: %d%% | %s" % [mode_label, ap_needed, bd["hit_chance"], cov_txt], "FIRE")

func _preview_grenade_at(cell: Vector2i) -> void:
	var dist := IsoGrid.grid_dist(selected_unit.grid_cell, cell)
	if dist > 6.5:
		EventBus.status_message.emit("Target out of throw range (max 6 tiles)")
		return
	var is_smoke := active_mode == GameState.ActionMode.SMOKE_GRENADE
	var ap_need := 3 if is_smoke else 4
	if selected_unit.ap < ap_need:
		EventBus.status_message.emit("Not enough AP (%d needed)" % ap_need)
		return

	pending_grenade_cell = cell
	var aoe: Array[Vector2i] = []
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var c := cell + Vector2i(dx, dy)
			if grid.is_in_bounds(c) and Vector2(dx, dy).length() <= 1.5:
				aoe.append(c)
	world_renderer.preview_aoe_cells = aoe
	world_renderer.queue_redraw()
	var g_name := "Smoke Grenade" if is_smoke else "Frag Grenade"
	hud.show_confirm("%s (%d AP) | Radius 1.5" % [g_name, ap_need], "THROW")

func _on_confirm_action_requested() -> void:
	if GameState.is_busy or selected_unit == null:
		return
	if not pending_move_path.is_empty():
		var path_copy := pending_move_path.duplicate()
		var cost_copy := pending_move_cost
		_clear_previews()
		await _execute_move_with_overwatch(selected_unit, path_copy, cost_copy)
	elif pending_target_unit != null:
		var tgt := pending_target_unit
		var mode := active_mode
		_clear_previews()
		await _execute_shot(selected_unit, tgt, mode)
	elif grid.is_in_bounds(pending_grenade_cell):
		var g_cell := pending_grenade_cell
		var is_smoke := active_mode == GameState.ActionMode.SMOKE_GRENADE
		_clear_previews()
		await _execute_grenade(selected_unit, g_cell, is_smoke)

	if selected_unit != null and selected_unit.is_alive():
		active_mode = GameState.ActionMode.MOVE
		_recompute_reachable()
		hud.update_unit_controls(selected_unit, active_mode, GameState.active_team == GameState.Team.ALLY)
	_check_battle_outcome()

func _on_cancel_action_requested() -> void:
	_clear_previews()

func _execute_move_with_overwatch(unit: Soldier, path: Array[Vector2i], _total_cost: int) -> void:
	GameState.is_busy = true
	hud.update_unit_controls(selected_unit, active_mode, GameState.active_team == GameState.Team.ALLY)

	for step_cell: Vector2i in path:
		if not unit.is_alive():
			break
		var step_tile := grid.get_tile(step_cell)
		var step_cost := step_tile.move_cost() if step_tile != null else 1
		if unit.ap < step_cost:
			break

		unit.set_facing_toward(step_cell)
		unit.spend_ap(step_cost)
		unit.grid_cell = step_cell

		var target_world := IsoGrid.grid_to_world(step_cell)
		var tw := create_tween()
		tw.tween_property(unit, "position", target_world, 0.16)
		await tw.finished
		unit.z_index = int(unit.position.y) + 10

		_refresh_visibility()

		# Check Overwatch triggers from opposing team
		var interrupted := await _check_overwatch_triggers(unit)
		if interrupted and not unit.is_alive():
			break
		if interrupted and unit.suppressed:
			fx_layer.spawn_text(unit.position, "PINNED!", Color(0.98, 0.55, 0.20))
			break

	GameState.is_busy = false

func _check_overwatch_triggers(mover: Soldier) -> bool:
	var any_triggered := false
	for watcher in all_units:
		if not watcher.is_alive() or watcher.profile.team == mover.profile.team:
			continue
		if watcher.overwatch_ap <= 0:
			continue
		var w := watcher.profile.weapon
		if watcher.overwatch_ap < w.snap_ap:
			continue
		if IsoGrid.grid_dist(watcher.grid_cell, mover.grid_cell) > float(w.max_range) + 0.35:
			continue
		if not grid.is_in_vision_cone(watcher.grid_cell, watcher.facing, mover.grid_cell, watcher.get_effective_sight_range(), 0.25):
			continue

		any_triggered = true
		watcher.overwatch_ap = maxi(0, watcher.overwatch_ap - w.snap_ap)
		watcher.set_spotted_state(true)
		fx_layer.spawn_text(watcher.position, "OVERWATCH!", Color(0.32, 0.90, 0.98))
		EventBus.status_message.emit("%s fires Overwatch at %s!" % [watcher.profile.unit_name, mover.profile.unit_name])
		cam.focus_on(mover.position)
		await _perform_shot_animation_and_damage(watcher, mover, GameState.ActionMode.SNAP_SHOT)
		if not mover.is_alive():
			break
	return any_triggered

func _execute_shot(attacker: Soldier, target: Soldier, mode: int) -> void:
	var w := attacker.profile.weapon
	var ap_cost := w.snap_ap
	if mode == GameState.ActionMode.AIMED_SHOT:
		ap_cost = w.aimed_ap
	elif mode == GameState.ActionMode.SUPPRESS:
		ap_cost = w.suppress_ap
	if attacker.ap < ap_cost:
		return

	GameState.is_busy = true
	attacker.spend_ap(ap_cost)
	await _perform_shot_animation_and_damage(attacker, target, mode)
	GameState.is_busy = false

func _perform_shot_animation_and_damage(attacker: Soldier, target: Soldier, mode: int) -> void:
	attacker.set_facing_toward(target.grid_cell)
	var bd := CombatResolver.calculate_hit_breakdown(
		grid, attacker.grid_cell, attacker.stance, attacker.suppressed,
		attacker.profile.weapon, target.grid_cell, target.stance, mode
	)
	attacker.trigger_muzzle_flash(target.position)
	fx_layer.spawn_tracer(attacker.position, target.position)
	cam.add_shake(4.5 if mode == GameState.ActionMode.SUPPRESS else 2.5)
	await get_tree().create_timer(0.18).timeout

	var roll := randi_range(1, 100)
	var w := attacker.profile.weapon
	if roll <= bd["hit_chance"]:
		var crit_threshold: int = bd["crit_chance"]
		var is_crit: bool = randi_range(1, 100) <= crit_threshold
		var dmg := w.base_damage + randi_range(-w.damage_variance, w.damage_variance)
		if mode == GameState.ActionMode.SUPPRESS:
			dmg = int(round(float(dmg) * 0.6))
		if is_crit:
			dmg = int(round(float(dmg) * 1.45))
		target.apply_damage(dmg, mode == GameState.ActionMode.SUPPRESS)
		var label := "CRIT -%d" % dmg if is_crit else "-%d" % dmg
		fx_layer.spawn_text(target.position, label, Color(1.0, 0.35, 0.28) if is_crit else Color(1.0, 0.85, 0.35))
		if mode == GameState.ActionMode.SUPPRESS and target.is_alive():
			fx_layer.spawn_text(target.position + Vector2(0, -18), "SUPPRESSED", Color(0.98, 0.56, 0.18))
	else:
		fx_layer.spawn_text(target.position, "MISSED", Color(0.75, 0.78, 0.80))
		# Missed shot damages cover between attacker and target!
		var cov_cell := CombatResolver.find_blocking_cover_near_target(grid, attacker.grid_cell, target.grid_cell)
		if grid.is_in_bounds(cov_cell):
			var destroyed := grid.damage_cover(cov_cell, w.cover_damage)
			if destroyed:
				fx_layer.spawn_text(IsoGrid.grid_to_world(cov_cell), "COVER DESTROYED!", Color(0.98, 0.66, 0.22))
			_refresh_visibility()

	_refresh_visibility()
	await get_tree().create_timer(0.18).timeout

func _execute_grenade(thrower: Soldier, center_cell: Vector2i, is_smoke: bool) -> void:
	var ap_need := 3 if is_smoke else 4
	if thrower.ap < ap_need:
		return
	GameState.is_busy = true
	thrower.set_facing_toward(center_cell)
	thrower.spend_ap(ap_need)
	if is_smoke:
		thrower.smoke_grenades = maxi(0, thrower.smoke_grenades - 1)
	else:
		thrower.frag_grenades = maxi(0, thrower.frag_grenades - 1)

	var target_world := IsoGrid.grid_to_world(center_cell)
	cam.focus_on(target_world)
	await get_tree().create_timer(0.22).timeout

	fx_layer.spawn_explosion(target_world, is_smoke)
	cam.add_shake(2.0 if is_smoke else 11.0)

	if is_smoke:
		grid.add_smoke(center_cell, 1, 2)
		fx_layer.spawn_text(target_world, "SMOKE DEPLOYED", Color(0.88, 0.90, 0.92))
	else:
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var c := center_cell + Vector2i(dx, dy)
				if not grid.is_in_bounds(c):
					continue
				var d := Vector2(dx, dy).length()
				if d > 1.55:
					continue
				var t := grid.get_tile(c)
				if t != null:
					t.scorch_intensity = maxf(t.scorch_intensity, 0.85 if d < 0.5 else 0.5)
					if t.cover_type != GameState.CoverType.NONE:
						var destroyed := grid.damage_cover(c, 55 if d < 0.5 else 40)
						if destroyed:
							fx_layer.spawn_text(IsoGrid.grid_to_world(c), "COVER DESTROYED!", Color(0.98, 0.66, 0.22))
				var u := _get_unit_at(c)
				if u != null:
					var dmg := 48 if d < 0.5 else 32
					u.apply_damage(dmg, true)
					fx_layer.spawn_text(u.position, "-%d BLAST" % dmg, Color(1.0, 0.45, 0.22))

	_refresh_visibility()
	await get_tree().create_timer(0.35).timeout
	GameState.is_busy = false

func _on_end_turn_requested() -> void:
	if GameState.is_busy or GameState.active_team != GameState.Team.ALLY:
		return
	_clear_previews()
	await _run_enemy_turn()

func _run_enemy_turn() -> void:
	GameState.active_team = GameState.Team.ENEMY
	GameState.is_busy = true
	EventBus.turn_started.emit(GameState.Team.ENEMY, GameState.current_turn)
	EventBus.status_message.emit("Enemy forces are maneuvering...")
	hud.update_unit_controls(selected_unit, active_mode, false)
	_recompute_reachable()

	for e in enemies:
		if not e.is_alive():
			continue
		e.begin_turn()
		var plan := TacticalAI.plan_unit_turn(e, grid, all_units)
		for step in plan:
			if not e.is_alive():
				break
			match step["type"]:
				"move":
					if e.is_spotted:
						cam.focus_on(e.position)
					await _execute_move_with_overwatch(e, step["path"], step["cost"])
				"shoot":
					var tgt: Soldier = step["target"]
					if tgt.is_alive():
						cam.focus_on(tgt.position)
						await _execute_shot(e, tgt, step["mode"])
				"grenade":
					await _execute_grenade(e, step["target_cell"], false)
				"face":
					e.set_facing_toward(step["target_cell"])
				"stance":
					if e.ap >= 1:
						e.spend_ap(1)
						e.set_stance(step["stance"])
				"overwatch":
					e.activate_overwatch()
			if _check_battle_outcome():
				GameState.is_busy = false
				return
			await get_tree().create_timer(0.18).timeout

	# Back to Player Turn
	grid.tick_smoke()
	GameState.current_turn += 1
	GameState.active_team = GameState.Team.ALLY
	GameState.is_busy = false
	for a in allies:
		if a.is_alive():
			a.begin_turn()
	_refresh_visibility()
	EventBus.turn_started.emit(GameState.Team.ALLY, GameState.current_turn)

	if selected_unit == null or not selected_unit.is_alive():
		for a in allies:
			if a.is_alive():
				_select_unit(a, true)
				break
	else:
		_select_unit(selected_unit, true)
	EventBus.status_message.emit("Allied Turn %d" % GameState.current_turn)

func _check_battle_outcome() -> bool:
	var allies_alive := 0
	for a in allies:
		if a.is_alive():
			allies_alive += 1
	var enemies_alive := 0
	for e in enemies:
		if e.is_alive():
			enemies_alive += 1

	if enemies_alive == 0:
		EventBus.battle_ended.emit(true)
		return true
	if allies_alive == 0:
		EventBus.battle_ended.emit(false)
		return true
	return false

func _on_restart_requested() -> void:
	GameState.reset()
	get_tree().reload_current_scene()
