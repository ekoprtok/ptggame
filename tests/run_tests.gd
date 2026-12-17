extends SceneTree

var failures: int = 0

func _check(cond: bool, msg: String) -> void:
	if not cond:
		failures += 1
		push_error("FAIL: " + msg)
	else:
		print("PASS: " + msg)

func _init() -> void:
	print("=== RUNNING PATHWAY TO GLORY 2D TESTS ===")

	# 1. IsoGrid round-trip
	for cell in [Vector2i(0, 0), Vector2i(5, 3), Vector2i(12, 9), Vector2i(17, 15)]:
		var w := IsoGrid.grid_to_world(cell)
		var back := IsoGrid.world_to_grid(w)
		_check(back == cell, "IsoGrid round-trip for %s -> %s" % [str(cell), str(back)])

	# 2. GridManager pathfinding & rough terrain cost
	var grid := GridManager.new()
	grid.initialize(10, 10)
	grid.set_cover(Vector2i(3, 2), GameState.CoverType.FULL, "wall")
	grid.set_terrain(Vector2i(2, 2), GameState.TileType.ROUGH)
	var path := grid.get_path_cells(Vector2i(1, 2), Vector2i(5, 2), {})
	_check(not path.is_empty(), "Path found around wall")
	_check(not path.has(Vector2i(3, 2)), "Path avoids full cover wall")

	# 3. Line of Sight blocked by wall & smoke
	_check(not grid.has_line_of_sight(Vector2i(1, 2), Vector2i(5, 2)), "LoS blocked by full cover wall")
	_check(grid.has_line_of_sight(Vector2i(1, 4), Vector2i(5, 4)), "LoS clear on open ground")
	grid.add_smoke(Vector2i(3, 4), 1, 2)
	_check(not grid.has_line_of_sight(Vector2i(1, 4), Vector2i(5, 4)), "LoS blocked by smoke cloud")

	# 4. Directional cover & flanking (on clear row y=7)
	grid.set_cover(Vector2i(6, 7), GameState.CoverType.HALF, "sandbag")
	var cov_front := grid.get_cover_against(Vector2i(5, 7), Vector2i(9, 7))
	var cov_flank := grid.get_cover_against(Vector2i(5, 7), Vector2i(2, 7))
	_check(cov_front == GameState.CoverType.HALF, "Sandbag gives half cover from front")
	_check(cov_flank == GameState.CoverType.NONE, "Flanking behind sandbag gives zero cover")

	# 5. Combat math & destructible cover
	var rifle := WeaponData.create_weapon("rifle")
	var bd_covered := CombatResolver.calculate_hit_breakdown(grid, Vector2i(9, 7), GameState.Stance.STANDING, false, rifle, Vector2i(5, 7), GameState.Stance.CROUCHING, GameState.ActionMode.AIMED_SHOT)
	var bd_flanked := CombatResolver.calculate_hit_breakdown(grid, Vector2i(2, 7), GameState.Stance.STANDING, false, rifle, Vector2i(5, 7), GameState.Stance.STANDING, GameState.ActionMode.AIMED_SHOT)
	_check(bd_flanked["hit_chance"] > bd_covered["hit_chance"], "Flanked shot has higher hit chance (%d > %d)" % [bd_flanked["hit_chance"], bd_covered["hit_chance"]])

	var destroyed := grid.damage_cover(Vector2i(6, 7), 50)
	_check(destroyed, "Sandbag destroyed when HP drops to 0")
	_check(grid.get_tile(Vector2i(6, 7)).cover_type == GameState.CoverType.NONE, "Destroyed cover converts tile to open rough terrain")

	# 6. Mission builder WWII CSV arena check
	var mission_grid := GridManager.new()
	var mission := MissionBuilder.build_skirmish_mission(mission_grid)
	_check(mission_grid.width == 22 and mission_grid.height == 18, "WW2 arena dimensions are 22x18")
	_check(mission["allies"].size() == 4, "Mission spawns 4 allied soldiers")
	_check(mission["enemies"].size() == 6, "Mission spawns 6 enemy soldiers")
	_check(not mission_grid.get_tile(Vector2i(0, 14)).is_walkable(), "Canal water tile is impassable")
	_check(mission_grid.get_tile(Vector2i(12, 10)).cover_kind == "wreck", "Wrecked vehicle placed at crossroads")
	_check(mission_grid.get_tile(Vector2i(16, 1)).cover_hp == 140, "Concrete bunker has 140 HP")
	_check(mission_grid.get_tile(Vector2i(0, 0)).cover_kind == "tree", "Normandy oak trees placed around perimeter")

	# 7. Check all sprite textures load
	for tex_name in ["tile_grass_0.png", "tile_road_0.png", "tile_bridge.png", "tile_dirt_0.png", "tile_crater.png", "tile_water_0.png", "prop_wall.png", "prop_bunker.png", "prop_wreck.png", "prop_sandbag.png", "prop_hedgehog.png", "prop_crate.png", "prop_tree.png"]:
		var tex: Resource = load("res://assets/sprites/" + tex_name)
		_check(tex != null, "Sprite loaded: " + tex_name)

	# 8. Campaign 8 Missions, Soldier Roster & Save/Resume tests
	var missions := MissionCatalog3D.get_all_missions()
	_check(missions.size() == 8, "MissionCatalog3D has exactly 8 missions")
	for idx in range(8):
		var m: Dictionary = missions[idx]
		_check(int(m["id"]) == idx + 1, "Mission id sequential: %d" % (idx + 1))
		_check((m["ally_spawns"] as Array).size() == 4, "Mission %d has 4 ally spawn points" % (idx + 1))
		_check((m["enemies"] as Array).size() >= 4, "Mission %d has >= 4 enemies" % (idx + 1))

	var roster := SoldierRoster.get_all_soldiers()
	_check(roster.size() >= 7, "SoldierRoster provides >= 7 specialists (%d)" % roster.size())
	var medic_spec := SoldierRoster.get_soldier_by_id("medic")
	_check(not medic_spec.is_empty() and str(medic_spec["skill_id"]) == "medkit", "Medic has medkit skill")
	var sniper_spec := SoldierRoster.get_soldier_by_id("sniper")
	_check(not sniper_spec.is_empty() and str(sniper_spec["skill_id"]) == "vital_shot", "Scout Sniper has vital_shot skill")
	var carbine := WeaponData.create_weapon("carbine")
	_check(carbine.display_name == "M1 Carbine", "M1 Carbine weapon profile created")
	_check(WeaponData.create_weapon("pistol").display_name == "Colt M1911", "Colt M1911 secondary weapon created")
	_check(WeaponData.create_weapon("shotgun").display_name == "M1897 Trench Gun", "M1897 Trench Gun secondary weapon created")

	var cm_script := load("res://autoload/CampaignManager.gd") as Script
	var cm: Node = cm_script.new()
	cm.save_path = "user://test_campaign_save.json"
	if FileAccess.file_exists(cm.save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(cm.save_path))
	_check(not cm.has_saved_campaign(), "CampaignManager detects no save initially")
	cm.start_new_campaign()
	_check(cm.has_saved_campaign(), "New campaign writes save file")
	_check(cm.highest_unlocked_mission == 1, "Mission 1 unlocked at start")
	_check(not cm.is_mission_unlocked(2), "Mission 2 locked initially")
	cm.set_selected_squad(["leader", "sniper", "medic", "engineer"])
	cm.set_secondary_for("sniper", "smg")
	var next_id: int = cm.complete_active_mission(5)
	_check(next_id == 2 and cm.is_mission_unlocked(2), "Completing Mission 1 unlocks Mission 2")
	var cm2: Node = cm_script.new()
	cm2.save_path = "user://test_campaign_save.json"
	_check(cm2.load_campaign(), "Resume loads saved campaign JSON")
	_check(cm2.highest_unlocked_mission == 2, "Loaded save preserves unlocked Mission 2")
	_check(cm2.selected_squad_ids == ["leader", "sniper", "medic", "engineer"], "Loaded save preserves drafted squad")
	_check(cm2.get_secondary_for("sniper") == "smg", "Loaded save preserves chosen secondary weapon")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(cm.save_path))
	cm.free()
	cm2.free()

	if failures > 0:
		print("=== TESTS FAILED: %d ===" % failures)
		quit(1)
	else:
		print("=== ALL TESTS PASSED ===")
		quit(0)
