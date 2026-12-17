class_name BattleManager3D
extends Node3D

const SCENE_SOLDIER: PackedScene = preload("res://scenes/props/Soldier3D.tscn")
const SCENE_SANDBAG: PackedScene = preload("res://scenes/props/SandbagWall.tscn")

@onready var terrain: WW2Terrain3D = $"../Terrain"
@onready var soldiers_root: Node3D = $"../Soldiers"
@onready var cam: Camera3D = $"../TacticalCamera"
@onready var tactical_grid: TacticalGrid3D = $"../TacticalGrid"
@onready var fx_layer: BattleFX3D = $"../FXLayer"
@onready var hud: TacticalHUD = $"../TacticalHUD"
@onready var sun_light: DirectionalLight3D = $"../SunLight"
@onready var world_env: WorldEnvironment = $"../WorldEnvironment"

var allies: Array = []
var enemies: Array = []
var all_units: Array = []
var active_mission: Dictionary = {}
var _battle_finished: bool = false

var selected_unit: Node = null
var active_mode: int = GameState.ActionMode.MOVE
var pending_move_path: Array[Vector2i] = []
var pending_move_cost: int = 0
var pending_target_unit: Node = null
var pending_grenade_cell: Vector2i = Vector2i(-1, -1)
var pending_skill_unit: Node = null
var pending_skill_cell: Vector2i = Vector2i(-1, -1)
var pending_shot_is_skill: bool = false

func _ready() -> void:
	GameState.reset()
	_battle_finished = false
	active_mission = MissionCatalog3D.get_mission(CampaignManager.active_mission_id)
	_apply_mission_atmosphere()
	_wire_hud()
	cam.ground_clicked.connect(_on_ground_clicked)
	# Wait one physics frame so StaticBody3D colliders are registered in the physics space
	await get_tree().physics_frame
	tactical_grid.initialize_from_world(terrain)
	_setup_objective_zone()
	_setup_soldiers()
	_refresh_visibility()
	hud.rebuild_squad_bar(allies)
	EventBus.turn_started.emit(GameState.Team.ALLY, 1)
	if not allies.is_empty():
		_select_unit(allies[0], true)
	EventBus.status_message.emit("Misi %d: %s — %s" % [int(active_mission["id"]), active_mission["title"], active_mission["briefing"]])

func _apply_mission_atmosphere() -> void:
	if sun_light != null and active_mission.has("sun_pitch"):
		sun_light.rotation_degrees.x = float(active_mission["sun_pitch"])
		sun_light.light_color = active_mission["sun_color"]
	if world_env != null and world_env.environment != null:
		world_env.environment.fog_density = float(active_mission.get("fog_density", 0.0028))
		world_env.environment.ambient_light_energy = float(active_mission.get("ambient_energy", 0.65))

func _setup_objective_zone() -> void:
	tactical_grid.objective_zone_cells.clear()
	if active_mission.get("objective_type", "eliminate") == "reach_zone":
		var oc: Vector2i = active_mission.get("objective_cell", Vector2i(23, 7))
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var c := oc + Vector2i(dx, dz)
				if tactical_grid.is_walkable(c):
					tactical_grid.objective_zone_cells.append(c)

func _wire_hud() -> void:
	hud.squad_unit_clicked.connect(_on_squad_unit_clicked)
	hud.mode_requested.connect(_on_mode_requested)
	hud.stance_requested.connect(_on_stance_requested)
	hud.overwatch_requested.connect(_on_overwatch_requested)
	hud.swap_weapon_requested.connect(_on_swap_weapon_requested)
	hud.confirm_action_requested.connect(_on_confirm_action_requested)
	hud.cancel_action_requested.connect(_on_cancel_action_requested)
	hud.end_turn_requested.connect(_on_end_turn_requested)
	hud.restart_requested.connect(_on_restart_requested)
	hud.next_mission_requested.connect(_on_next_mission_requested)
	hud.main_menu_requested.connect(_on_main_menu_requested)

func _setup_soldiers() -> void:
	allies.clear()
	enemies.clear()
	all_units.clear()

	for child in soldiers_root.get_children():
		soldiers_root.remove_child(child)
		child.queue_free()

	var squad_ids: Array[String] = CampaignManager.selected_squad_ids
	if squad_ids.is_empty():
		squad_ids = SoldierRoster.get_default_squad_ids()

	var ally_spawns: Array = active_mission.get("ally_spawns", [Vector2i(9, 24), Vector2i(12, 23), Vector2i(15, 22), Vector2i(11, 19)])
	for i in range(squad_ids.size()):
		var spec := SoldierRoster.get_soldier_by_id(squad_ids[i])
		if spec.is_empty():
			continue
		var raw_c: Vector2i = ally_spawns[i % ally_spawns.size()]
		var cell := tactical_grid.find_nearest_walkable(raw_c, _get_occupied())
		var s := SCENE_SOLDIER.instantiate()
		s.name = "AllySoldier_%02d" % (i + 1)
		soldiers_root.add_child(s)
		s.global_position = tactical_grid.cell_to_world(cell)
		s.setup_tactical(
			GameState.Team.ALLY,
			str(spec["name"]), str(spec["role"]), str(spec["tag"]), str(spec["weapon"]),
			int(spec["hp"]), int(spec["ap"]), int(spec["sight"]), int(spec["frags"]),
			cell, int(spec["smokes"])
		)
		s.configure_skill(spec)
		s.configure_secondary_weapon(CampaignManager.get_secondary_for(str(spec["id"])))
		s.facing = Vector2i(0, -1)
		s.rotation.y = atan2(float(s.facing.x), float(s.facing.y))
		allies.append(s)
		all_units.append(s)

	var enemy_list: Array = active_mission.get("enemies", [])
	for j in range(enemy_list.size()):
		var em: Dictionary = enemy_list[j]
		var raw_ec: Vector2i = em.get("cell", Vector2i(16, 10))
		var ecell := tactical_grid.find_nearest_walkable(raw_ec, _get_occupied())
		var es := SCENE_SOLDIER.instantiate()
		es.name = "AxisSoldier_%02d" % (j + 1)
		soldiers_root.add_child(es)
		es.global_position = tactical_grid.cell_to_world(ecell)
		es.setup_tactical(
			GameState.Team.ENEMY,
			str(em["name"]), str(em["role"]), str(em["tag"]), str(em["weapon"]),
			int(em["hp"]), int(em["ap"]), int(em["sight"]), int(em["frags"]),
			ecell, 0
		)
		es.facing = em.get("facing", Vector2i(0, 1))
		es.rotation.y = atan2(float(es.facing.x), float(es.facing.y))
		enemies.append(es)
		all_units.append(es)

func _get_occupied(exclude: Node = null) -> Dictionary:
	var occ: Dictionary = {}
	for u in all_units:
		if u.is_alive() and u != exclude:
			occ[u.grid_cell] = u
	return occ

func _get_unit_at(cell: Vector2i) -> Node:
	for u in all_units:
		if u.is_alive() and u.grid_cell == cell:
			return u
	return null

func _refresh_visibility() -> void:
	for e in enemies:
		if not e.is_alive():
			e.set_spotted_state(false)
			continue
		var seen := false
		for a in allies:
			if a.is_alive() and tactical_grid.is_in_vision_cone(a.grid_cell, a.facing, e.grid_cell, a.get_effective_sight_range(), -0.25):
				seen = true
				break
		e.set_spotted_state(seen)

	tactical_grid.overwatch_cells.clear()
	for a in allies:
		if a.is_alive() and a.overwatch_ap > 0:
			var r := mini(a.get_effective_sight_range(), 8)
			for dz in range(-r, r + 1):
				for dx in range(-r, r + 1):
					var c: Vector2i = a.grid_cell + Vector2i(dx, dz)
					if tactical_grid.is_in_bounds(c) and tactical_grid.is_in_vision_cone(a.grid_cell, a.facing, c, r, 0.25):
						tactical_grid.overwatch_cells.append(c)

func _select_unit(u: Node, focus_cam: bool = false) -> void:
	if selected_unit != null and is_instance_valid(selected_unit):
		selected_unit.set_selected_state(false)
	selected_unit = u
	if selected_unit != null:
		selected_unit.set_selected_state(true)
		if focus_cam:
			cam.focus_on(selected_unit.global_position)
	_clear_previews()
	active_mode = GameState.ActionMode.MOVE
	_recompute_reachable()
	hud.update_unit_controls(selected_unit, active_mode, GameState.active_team == GameState.Team.ALLY)

func _recompute_reachable() -> void:
	if selected_unit == null or not selected_unit.is_alive() or active_mode != GameState.ActionMode.MOVE or GameState.active_team != GameState.Team.ALLY:
		tactical_grid.reachable_cells.clear()
	else:
		tactical_grid.reachable_cells = tactical_grid.get_reachable_cells(selected_unit.grid_cell, selected_unit.ap, _get_occupied(selected_unit))
	tactical_grid.rebuild_overlays(selected_unit.ap if selected_unit != null else 0)

func _clear_previews() -> void:
	pending_move_path.clear()
	pending_move_cost = 0
	pending_target_unit = null
	pending_grenade_cell = Vector2i(-1, -1)
	pending_skill_unit = null
	pending_skill_cell = Vector2i(-1, -1)
	pending_shot_is_skill = false
	tactical_grid.preview_path.clear()
	tactical_grid.preview_goal = Vector2i(-1, -1)
	tactical_grid.preview_aoe.clear()
	tactical_grid.show_aim = false
	hud.hide_confirm()
	tactical_grid.rebuild_overlays(selected_unit.ap if selected_unit != null else 0)

func _on_squad_unit_clicked(u: Node) -> void:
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
			EventBus.status_message.emit("Click a highlighted ground tile to preview move")
		GameState.ActionMode.SNAP_SHOT, GameState.ActionMode.AIMED_SHOT, GameState.ActionMode.SUPPRESS:
			EventBus.status_message.emit("Click a visible enemy soldier to target")
		GameState.ActionMode.FRAG_GRENADE, GameState.ActionMode.SMOKE_GRENADE:
			EventBus.status_message.emit("Click ground within 7 cells to throw")
		GameState.ActionMode.ROTATE:
			EventBus.status_message.emit("Click any direction to turn facing (0 AP)")
		GameState.ActionMode.SKILL:
			EventBus.status_message.emit("%s: %s" % [selected_unit.skill_name, selected_unit.skill_desc])

func _on_stance_requested(new_stance: int) -> void:
	if GameState.is_busy or selected_unit == null or GameState.active_team != GameState.Team.ALLY:
		return
	if selected_unit.stance == new_stance or selected_unit.ap < 1:
		return
	selected_unit.spend_ap(1)
	selected_unit.set_stance(new_stance)
	_recompute_reachable()
	hud.update_unit_controls(selected_unit, active_mode, true)

func _on_overwatch_requested() -> void:
	if GameState.is_busy or selected_unit == null or GameState.active_team != GameState.Team.ALLY:
		return
	if selected_unit.activate_overwatch():
		_clear_previews()
		_refresh_visibility()
		_recompute_reachable()
		hud.update_unit_controls(selected_unit, active_mode, true)
		fx_layer.spawn_text(selected_unit.global_position, "OVERWATCH", Color(0.32, 0.90, 0.98))
		EventBus.status_message.emit("%s is on Overwatch" % selected_unit.unit_name)

func _on_swap_weapon_requested() -> void:
	if GameState.is_busy or selected_unit == null or GameState.active_team != GameState.Team.ALLY:
		return
	var new_w: WeaponData = selected_unit.swap_weapon()
	_clear_previews()
	active_mode = GameState.ActionMode.MOVE
	_recompute_reachable()
	hud.update_unit_controls(selected_unit, active_mode, true)
	fx_layer.spawn_text(selected_unit.global_position, new_w.display_name.to_upper(), Color(0.95, 0.85, 0.35))
	EventBus.status_message.emit("%s beralih ke %s" % [selected_unit.unit_name, new_w.display_name])

func _on_ground_clicked(world_pos: Vector3, collider: Object) -> void:
	if GameState.is_busy or GameState.active_team != GameState.Team.ALLY:
		return

	# Check if clicked directly on a Soldier3D collider
	var clicked_unit: Node = null
	if collider is Node:
		var p := (collider as Node).get_parent()
		if p != null and all_units.has(p):
			clicked_unit = p

	var cell := tactical_grid.world_to_cell(world_pos)
	if clicked_unit == null and tactical_grid.is_in_bounds(cell):
		clicked_unit = _get_unit_at(cell)

	if clicked_unit != null and clicked_unit.is_alive() and clicked_unit.team == GameState.Team.ALLY:
		if active_mode == GameState.ActionMode.SKILL and selected_unit != null and selected_unit.skill_target_type in ["ally", "ally_or_self"]:
			_preview_skill_on_unit(clicked_unit)
			return
		_select_unit(clicked_unit, false)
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

	if clicked_unit != null and clicked_unit.is_alive() and clicked_unit.team == GameState.Team.ENEMY:
		if active_mode == GameState.ActionMode.SKILL and selected_unit.skill_target_type == "enemy":
			_preview_skill_shot_at(clicked_unit)
			return
		if active_mode == GameState.ActionMode.MOVE:
			active_mode = GameState.ActionMode.SNAP_SHOT
			_recompute_reachable()
			hud.update_unit_controls(selected_unit, active_mode, true)
		_preview_shot_at(clicked_unit)
		return

	if not tactical_grid.is_in_bounds(cell):
		return

	match active_mode:
		GameState.ActionMode.MOVE:
			_handle_move_click(cell)
		GameState.ActionMode.FRAG_GRENADE, GameState.ActionMode.SMOKE_GRENADE:
			_preview_grenade_at(cell)
		GameState.ActionMode.SKILL:
			_handle_skill_cell_click(cell)

func _handle_move_click(cell: Vector2i) -> void:
	if not tactical_grid.reachable_cells.has(cell):
		_clear_previews()
		return
	if not pending_move_path.is_empty() and pending_move_path[-1] == cell:
		_on_confirm_action_requested()
		return
	var path := tactical_grid.get_path_cells(selected_unit.grid_cell, cell, _get_occupied(selected_unit))
	if path.is_empty():
		return
	pending_move_path = path
	pending_move_cost = tactical_grid.reachable_cells[cell]
	tactical_grid.preview_path = path
	tactical_grid.preview_goal = cell
	tactical_grid.rebuild_overlays(selected_unit.ap)
	var cov_txt := " | Trench Cover" if tactical_grid.trench_cells.has(cell) else (" | Near Cover" if _has_adj_cover(cell) else " | Open")
	hud.show_confirm("Move: %d AP%s" % [pending_move_cost, cov_txt], "MOVE")

func _has_adj_cover(c: Vector2i) -> bool:
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			if tactical_grid.solid_cells.has(c + Vector2i(dx, dz)):
				return true
	return false

func _preview_shot_at(target: Node) -> void:
	var w: WeaponData = selected_unit.weapon
	var ap_need := w.snap_ap
	var label := "Snap Shot"
	if active_mode == GameState.ActionMode.AIMED_SHOT:
		ap_need = w.aimed_ap
		label = "Aimed Shot"
	elif active_mode == GameState.ActionMode.SUPPRESS:
		ap_need = w.suppress_ap
		label = "Suppress"
	if selected_unit.ap < ap_need:
		EventBus.status_message.emit("Not enough AP (%d needed)" % ap_need)
		return
	var bd := tactical_grid.calculate_hit_breakdown(selected_unit, target, active_mode)
	if bd["hit_chance"] <= 0:
		EventBus.status_message.emit("No Line of Sight or out of range")
		_clear_previews()
		return
	pending_target_unit = target
	tactical_grid.aim_from = selected_unit.global_position
	tactical_grid.aim_to = target.global_position
	tactical_grid.show_aim = true
	tactical_grid.rebuild_overlays(selected_unit.ap)
	var cov_txt := "Flanked!" if bd["flanked"] else ("Full Cover" if bd["cover"] == GameState.CoverType.FULL else "Half Cover")
	hud.show_confirm("%s (%d AP) | Hit: %d%% | %s" % [label, ap_need, bd["hit_chance"], cov_txt], "FIRE")

func _preview_grenade_at(cell: Vector2i) -> void:
	if Vector2(selected_unit.grid_cell - cell).length() > 7.5:
		EventBus.status_message.emit("Target out of throw range (max 7 cells)")
		return
	var is_smoke := active_mode == GameState.ActionMode.SMOKE_GRENADE
	var ap_need := 3 if is_smoke else 4
	if selected_unit.ap < ap_need:
		EventBus.status_message.emit("Not enough AP (%d needed)" % ap_need)
		return
	pending_grenade_cell = cell
	tactical_grid.preview_aoe.clear()
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var c := cell + Vector2i(dx, dz)
			if tactical_grid.is_in_bounds(c) and Vector2(dx, dz).length() <= 1.5:
				tactical_grid.preview_aoe.append(c)
	tactical_grid.rebuild_overlays(selected_unit.ap)
	hud.show_confirm("%s (%d AP)" % ["Smoke Grenade" if is_smoke else "Frag Grenade", ap_need], "THROW")

func _preview_skill_on_unit(target: Node) -> void:
	if not selected_unit.can_use_skill():
		EventBus.status_message.emit("Skill belum siap / AP tidak cukup")
		return
	if selected_unit.skill_target_type == "ally" and target == selected_unit:
		EventBus.status_message.emit("Pilih rekan lain untuk %s" % selected_unit.skill_name)
		return
	var dist := Vector2(selected_unit.grid_cell - target.grid_cell).length()
	if dist > selected_unit.skill_range:
		EventBus.status_message.emit("Terlalu jauh (maks %.1f tile)" % selected_unit.skill_range)
		return
	pending_skill_unit = target
	tactical_grid.aim_from = selected_unit.global_position
	tactical_grid.aim_to = target.global_position
	tactical_grid.show_aim = true
	tactical_grid.rebuild_overlays(selected_unit.ap)
	hud.show_confirm("%s -> %s (%d AP)" % [selected_unit.skill_name, target.unit_name, selected_unit.skill_ap], "USE")

func _preview_skill_shot_at(target: Node) -> void:
	if not selected_unit.can_use_skill():
		EventBus.status_message.emit("Skill belum siap / AP tidak cukup")
		return
	var bd := tactical_grid.calculate_hit_breakdown(selected_unit, target, GameState.ActionMode.AIMED_SHOT)
	var hit_pct := int(bd["hit_chance"])
	if selected_unit.skill_id == "vital_shot":
		hit_pct = clampi(hit_pct + 15, 0, 98)
	if hit_pct <= 0:
		EventBus.status_message.emit("No Line of Sight or out of range")
		_clear_previews()
		return
	pending_target_unit = target
	pending_shot_is_skill = true
	tactical_grid.aim_from = selected_unit.global_position
	tactical_grid.aim_to = target.global_position
	tactical_grid.show_aim = true
	tactical_grid.rebuild_overlays(selected_unit.ap)
	hud.show_confirm("%s (%d AP) | Hit: %d%%" % [selected_unit.skill_name, selected_unit.skill_ap, hit_pct], "FIRE")

func _handle_skill_cell_click(cell: Vector2i) -> void:
	if not selected_unit.can_use_skill():
		EventBus.status_message.emit("Skill belum siap / AP tidak cukup")
		return
	if selected_unit.skill_id == "frag_barrage":
		if Vector2(selected_unit.grid_cell - cell).length() > selected_unit.skill_range:
			EventBus.status_message.emit("Di luar jangkauan lempar (%.1f tile)" % selected_unit.skill_range)
			return
		pending_skill_cell = cell
		tactical_grid.preview_aoe.clear()
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var c := cell + Vector2i(dx, dz)
				if tactical_grid.is_in_bounds(c) and Vector2(dx, dz).length() <= 1.5:
					tactical_grid.preview_aoe.append(c)
		tactical_grid.rebuild_overlays(selected_unit.ap)
		hud.show_confirm("%s (%d AP)" % [selected_unit.skill_name, selected_unit.skill_ap], "THROW")
	elif selected_unit.skill_id == "deploy_sandbag":
		var dist := Vector2(selected_unit.grid_cell - cell).length()
		if dist > selected_unit.skill_range or dist < 0.5:
			EventBus.status_message.emit("Pilih tile kosong tepat di sebelah unit")
			return
		if not tactical_grid.is_walkable(cell) or _get_unit_at(cell) != null:
			EventBus.status_message.emit("Tile harus kosong & dapat dilewati")
			return
		pending_skill_cell = cell
		tactical_grid.preview_aoe = [cell]
		tactical_grid.rebuild_overlays(selected_unit.ap)
		hud.show_confirm("Deploy Sandbag (%d AP)" % selected_unit.skill_ap, "BUILD")

func _on_confirm_action_requested() -> void:
	if GameState.is_busy or selected_unit == null:
		return
	if not pending_move_path.is_empty():
		var path_copy := pending_move_path.duplicate()
		_clear_previews()
		await _execute_move(selected_unit, path_copy)
	elif pending_skill_unit != null:
		var s_tgt := pending_skill_unit
		_clear_previews()
		await _execute_skill_on_unit(selected_unit, s_tgt)
	elif tactical_grid.is_in_bounds(pending_skill_cell):
		var sc := pending_skill_cell
		var sid: String = selected_unit.skill_id
		_clear_previews()
		if sid == "frag_barrage":
			selected_unit.consume_skill()
			await _execute_grenade(selected_unit, sc, false)
		elif sid == "deploy_sandbag":
			await _execute_deploy_sandbag(selected_unit, sc)
	elif pending_target_unit != null:
		var tgt := pending_target_unit
		var mode := active_mode
		var is_sk := pending_shot_is_skill
		_clear_previews()
		if is_sk:
			await _execute_skill_shot(selected_unit, tgt)
		else:
			await _execute_shot(selected_unit, tgt, mode)
	elif tactical_grid.is_in_bounds(pending_grenade_cell):
		var g_cell := pending_grenade_cell
		var is_smoke := active_mode == GameState.ActionMode.SMOKE_GRENADE
		_clear_previews()
		await _execute_grenade(selected_unit, g_cell, is_smoke)

	if selected_unit != null and selected_unit.is_alive():
		active_mode = GameState.ActionMode.MOVE
		_recompute_reachable()
		hud.update_unit_controls(selected_unit, active_mode, GameState.active_team == GameState.Team.ALLY)
	_check_outcome()

func _execute_skill_on_unit(caster: Node, target: Node) -> void:
	if not caster.can_use_skill():
		return
	GameState.is_busy = true
	caster.set_facing_toward(target.grid_cell)
	caster.spend_ap(caster.skill_ap)
	caster.consume_skill()
	if caster.skill_id == "medkit":
		var healed: int = target.apply_heal(45)
		fx_layer.spawn_text(target.global_position, "+%d HP" % maxi(1, healed), Color(0.35, 0.95, 0.48))
		EventBus.status_message.emit("%s merawat %s (+%d HP)" % [caster.unit_name, target.unit_name, healed])
	elif caster.skill_id == "rally":
		target.ap = mini(target.max_ap + 3, target.ap + 3)
		target.suppressed = false
		target._refresh_visuals()
		fx_layer.spawn_text(target.global_position, "RALLY +3 AP", Color(0.38, 0.88, 0.98))
		EventBus.status_message.emit("%s memberi Rally ke %s (+3 AP)" % [caster.unit_name, target.unit_name])
	hud.refresh_squad_bar(selected_unit)
	await get_tree().create_timer(0.25).timeout
	GameState.is_busy = false

func _execute_deploy_sandbag(caster: Node, cell: Vector2i) -> void:
	if not caster.can_use_skill():
		return
	GameState.is_busy = true
	caster.set_facing_toward(cell)
	caster.spend_ap(caster.skill_ap)
	caster.consume_skill()
	var wpos := tactical_grid.cell_to_world(cell)
	var bag := SCENE_SANDBAG.instantiate() as Node3D
	bag.name = "DynamicSandbag_%d_%d" % [cell.x, cell.y]
	get_parent().add_child(bag)
	bag.global_position = wpos
	var d: Vector2i = cell - caster.grid_cell
	bag.rotation.y = atan2(float(d.x), float(d.y))
	tactical_grid.register_dynamic_cover(cell, GameState.CoverType.HALF)
	fx_layer.spawn_text(wpos, "SANDBAG BUILT", Color(0.95, 0.82, 0.32))
	EventBus.status_message.emit("%s membangun karung pasir pelindung" % caster.unit_name)
	await get_tree().create_timer(0.25).timeout
	GameState.is_busy = false

func _execute_skill_shot(attacker: Node, target: Node) -> void:
	if not attacker.can_use_skill():
		return
	GameState.is_busy = true
	attacker.spend_ap(attacker.skill_ap)
	attacker.consume_skill()
	if attacker.skill_id == "double_tap":
		await _perform_shot(attacker, target, GameState.ActionMode.SNAP_SHOT)
		if target.is_alive():
			await _perform_shot(attacker, target, GameState.ActionMode.SNAP_SHOT)
	elif attacker.skill_id == "suppress_burst":
		await _perform_shot(attacker, target, GameState.ActionMode.SUPPRESS)
	else:
		# vital_shot: bonus accuracy & guaranteed suppression/crit pressure
		attacker.weapon.base_accuracy += 15
		attacker.weapon.crit_chance += 25
		await _perform_shot(attacker, target, GameState.ActionMode.AIMED_SHOT)
		attacker.weapon.base_accuracy -= 15
		attacker.weapon.crit_chance -= 25
	GameState.is_busy = false

func _on_cancel_action_requested() -> void:
	_clear_previews()

func _execute_move(unit: Node, path: Array[Vector2i]) -> void:
	GameState.is_busy = true
	hud.update_unit_controls(selected_unit, active_mode, GameState.active_team == GameState.Team.ALLY)
	unit.play_walk_anim()

	for step_c: Vector2i in path:
		if not unit.is_alive() or unit.ap < 1:
			break
		unit.set_facing_toward(step_c)
		unit.spend_ap(1)
		unit.grid_cell = step_c
		var target_w := tactical_grid.cell_to_world(step_c)
		var tw := create_tween()
		tw.tween_property(unit, "global_position", target_w, 0.24)
		await tw.finished
		_refresh_visibility()
		var interrupted := await _check_overwatch(unit)
		if interrupted and (not unit.is_alive() or unit.suppressed):
			if unit.suppressed and unit.is_alive():
				fx_layer.spawn_text(unit.global_position, "PINNED!", Color(0.98, 0.56, 0.20))
			break

	if unit.is_alive():
		unit.play_idle_anim()
	GameState.is_busy = false

func _check_overwatch(mover: Node) -> bool:
	var any := false
	for watcher in all_units:
		if not watcher.is_alive() or watcher.team == mover.team or watcher.overwatch_ap <= 0:
			continue
		var w: WeaponData = watcher.weapon
		if watcher.overwatch_ap < w.snap_ap:
			continue
		if not tactical_grid.is_in_vision_cone(watcher.grid_cell, watcher.facing, mover.grid_cell, watcher.get_effective_sight_range(), 0.22):
			continue
		any = true
		watcher.overwatch_ap = maxi(0, watcher.overwatch_ap - w.snap_ap)
		watcher.set_spotted_state(true)
		fx_layer.spawn_text(watcher.global_position, "OVERWATCH!", Color(0.32, 0.90, 0.98))
		EventBus.status_message.emit("%s fires Overwatch at %s!" % [watcher.unit_name, mover.unit_name])
		cam.focus_on(mover.global_position)
		await _perform_shot(watcher, mover, GameState.ActionMode.SNAP_SHOT)
		if not mover.is_alive():
			break
	return any

func _execute_shot(attacker: Node, target: Node, mode: int) -> void:
	var w: WeaponData = attacker.weapon
	var ap_need := w.aimed_ap if mode == GameState.ActionMode.AIMED_SHOT else (w.suppress_ap if mode == GameState.ActionMode.SUPPRESS else w.snap_ap)
	if attacker.ap < ap_need:
		return
	GameState.is_busy = true
	attacker.spend_ap(ap_need)
	await _perform_shot(attacker, target, mode)
	GameState.is_busy = false

func _perform_shot(attacker: Node, target: Node, mode: int) -> void:
	attacker.set_facing_toward(target.grid_cell)
	var bd := tactical_grid.calculate_hit_breakdown(attacker, target, mode)
	attacker.trigger_muzzle_flash(target.global_position)
	fx_layer.spawn_tracer(attacker.global_position, target.global_position)
	cam.add_shake(0.28 if mode == GameState.ActionMode.SUPPRESS else 0.14)
	await get_tree().create_timer(0.18).timeout

	var roll := randi_range(1, 100)
	var w: WeaponData = attacker.weapon
	if roll <= int(bd["hit_chance"]):
		var crit_th: int = bd["crit_chance"]
		var is_crit: bool = randi_range(1, 100) <= crit_th
		var dmg := w.base_damage + randi_range(-w.damage_variance, w.damage_variance)
		if mode == GameState.ActionMode.SUPPRESS:
			dmg = int(round(float(dmg) * 0.6))
		if is_crit:
			dmg = int(round(float(dmg) * 1.45))
		target.apply_damage(dmg, mode == GameState.ActionMode.SUPPRESS)
		fx_layer.spawn_text(target.global_position, "CRIT -%d" % dmg if is_crit else "-%d" % dmg, Color(1.0, 0.35, 0.28) if is_crit else Color(1.0, 0.85, 0.35))
		if mode == GameState.ActionMode.SUPPRESS and target.is_alive():
			fx_layer.spawn_text(target.global_position + Vector3(0, 0.45, 0), "SUPPRESSED", Color(0.98, 0.56, 0.18))
	else:
		fx_layer.spawn_text(target.global_position, "MISSED", Color(0.75, 0.78, 0.82))
	_refresh_visibility()
	await get_tree().create_timer(0.22).timeout

func _execute_grenade(thrower: Node, center_cell: Vector2i, is_smoke: bool) -> void:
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

	var wpos := tactical_grid.cell_to_world(center_cell)
	cam.focus_on(wpos)
	await get_tree().create_timer(0.22).timeout
	fx_layer.spawn_explosion(wpos, is_smoke)
	cam.add_shake(0.12 if is_smoke else 0.48)

	if is_smoke:
		tactical_grid.add_smoke(center_cell, 1, 2)
		fx_layer.spawn_text(wpos, "SMOKE DEPLOYED", Color(0.88, 0.90, 0.92))
	else:
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var c := center_cell + Vector2i(dx, dz)
				if not tactical_grid.is_in_bounds(c) or Vector2(dx, dz).length() > 1.55:
					continue
				var u := _get_unit_at(c)
				if u != null:
					var dmg := 48 if (dx == 0 and dz == 0) else 32
					u.apply_damage(dmg, true)
					fx_layer.spawn_text(u.global_position, "-%d BLAST" % dmg, Color(1.0, 0.45, 0.22))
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
	EventBus.status_message.emit("Enemy forces maneuvering...")
	hud.update_unit_controls(selected_unit, active_mode, false)
	_recompute_reachable()

	for e in enemies:
		if not e.is_alive():
			continue
		e.begin_turn()
		cam.focus_on(e.global_position)
		EventBus.status_message.emit("Enemy Turn: %s (%s)..." % [e.unit_name, e.role_name])
		var plan := TacticalAI3D.plan_unit_turn(e, tactical_grid, all_units)
		for step in plan:
			if not e.is_alive():
				break
			match step["type"]:
				"move":
					cam.focus_on(e.global_position)
					await _execute_move(e, step["path"])
				"shoot":
					var tgt: Node = step["target"]
					if tgt.is_alive():
						cam.focus_on(tgt.global_position)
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
					fx_layer.spawn_text(e.global_position, "OVERWATCH", Color(0.96, 0.42, 0.32))
			if _check_outcome():
				GameState.is_busy = false
				return
			await get_tree().create_timer(0.16).timeout

	tactical_grid.tick_smoke()
	GameState.current_turn += 1
	GameState.active_team = GameState.Team.ALLY
	GameState.is_busy = false
	for a in allies:
		if a.is_alive():
			a.begin_turn()
	_refresh_visibility()
	EventBus.turn_started.emit(GameState.Team.ALLY, GameState.current_turn)
	if _check_outcome():
		return
	if selected_unit == null or not selected_unit.is_alive():
		for a in allies:
			if a.is_alive():
				_select_unit(a, true)
				break
	else:
		_select_unit(selected_unit, true)
	EventBus.status_message.emit("Allied Turn %d" % GameState.current_turn)

func _check_outcome() -> bool:
	if _battle_finished:
		return true
	var a_alive := 0
	var zone_reached := false
	for a in allies:
		if a.is_alive():
			a_alive += 1
			if not tactical_grid.objective_zone_cells.is_empty() and tactical_grid.objective_zone_cells.has(a.grid_cell):
				zone_reached = true
	var e_alive := 0
	for e in enemies:
		if e.is_alive():
			e_alive += 1

	var turn_limit := int(active_mission.get("turn_limit", 0))
	if e_alive == 0 or zone_reached:
		_battle_finished = true
		CampaignManager.complete_active_mission(GameState.current_turn)
		EventBus.battle_ended.emit(true)
		return true
	if a_alive == 0 or (turn_limit > 0 and GameState.current_turn > turn_limit):
		_battle_finished = true
		EventBus.battle_ended.emit(false)
		return true
	return false

func _on_restart_requested() -> void:
	GameState.reset()
	get_tree().reload_current_scene()

func _on_next_mission_requested() -> void:
	GameState.reset()
	if CampaignManager.advance_to_next_mission():
		get_tree().change_scene_to_file("res://scenes/ui/SquadSelectScreen.tscn")
	else:
		get_tree().change_scene_to_file("res://scenes/ui/WelcomeScreen.tscn")

func _on_main_menu_requested() -> void:
	GameState.reset()
	get_tree().change_scene_to_file("res://scenes/ui/WelcomeScreen.tscn")
