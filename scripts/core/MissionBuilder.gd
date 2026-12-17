class_name MissionBuilder
extends RefCounted

const DEFAULT_MAP_PATH := "res://data/maps/ww2_arena.txt"

static func build_skirmish_mission(grid: GridManager, map_path: String = DEFAULT_MAP_PATH) -> Dictionary:
	var rows := _read_csv_rows(map_path)
	if rows.is_empty():
		push_warning("Map CSV not found or empty: %s. Falling back to built-in 18x16." % map_path)
		grid.initialize(18, 16)
		return { "allies": _create_ally_profiles({}), "enemies": _create_enemy_profiles({}) }

	var h: int = rows.size()
	var w: int = 0
	for r in rows:
		w = maxi(w, r.size())
	grid.initialize(w, h)

	var ally_spawns: Dictionary = {}
	var enemy_spawns: Dictionary = {}

	for y in range(h):
		var row: Array = rows[y]
		for x in range(row.size()):
			var token: String = str(row[x]).strip_edges()
			var cell := Vector2i(x, y)
			match token:
				"=":
					grid.set_terrain(cell, GameState.TileType.ROAD)
				"D":
					grid.set_terrain(cell, GameState.TileType.DIRT)
				"~":
					grid.set_terrain(cell, GameState.TileType.ROUGH)
				"W":
					grid.set_terrain(cell, GameState.TileType.WATER)
				"#":
					grid.set_terrain(cell, GameState.TileType.DIRT)
					grid.set_cover(cell, GameState.CoverType.FULL, "wall")
				"B":
					grid.set_terrain(cell, GameState.TileType.DIRT)
					grid.set_cover(cell, GameState.CoverType.FULL, "bunker")
				"X":
					grid.set_terrain(cell, GameState.TileType.ROAD)
					grid.set_cover(cell, GameState.CoverType.FULL, "wreck")
				"S":
					grid.set_terrain(cell, GameState.TileType.DIRT)
					grid.set_cover(cell, GameState.CoverType.HALF, "sandbag")
				"H":
					grid.set_terrain(cell, GameState.TileType.DIRT)
					grid.set_cover(cell, GameState.CoverType.HALF, "hedgehog")
				"C":
					grid.set_terrain(cell, GameState.TileType.DIRT)
					grid.set_cover(cell, GameState.CoverType.HALF, "crate")
				"T":
					grid.set_terrain(cell, GameState.TileType.GRASS)
					grid.set_cover(cell, GameState.CoverType.FULL, "tree")
				_:
					if token.begins_with("A"):
						ally_spawns[token] = cell
					elif token.begins_with("E"):
						enemy_spawns[token] = cell

	return {
		"allies": _create_ally_profiles(ally_spawns),
		"enemies": _create_enemy_profiles(enemy_spawns)
	}

static func _read_csv_rows(path: String) -> Array:
	var out: Array = []
	if not FileAccess.file_exists(path):
		return out
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return out
	while not f.eof_reached():
		var line := f.get_line().strip_edges()
		if line.is_empty() or line.begins_with(";"):
			continue
		var parts := line.split(",")
		var row: Array = []
		for p in parts:
			row.append(p.strip_edges())
		out.append(row)
	return out

static func _create_ally_profiles(spawns: Dictionary) -> Array[UnitProfile]:
	var allies: Array[UnitProfile] = []

	var p1 := UnitProfile.new()
	p1.unit_name = "Sgt. Vance"
	p1.role_name = "Squad Leader"
	p1.short_tag = "LDR"
	p1.team = GameState.Team.ALLY
	p1.max_hp = 110
	p1.max_ap = 12
	p1.sight_range = 10
	p1.weapon = WeaponData.create_weapon("smg")
	p1.frag_grenades = 1
	p1.smoke_grenades = 1
	p1.spawn_cell = spawns.get("A1", Vector2i(1, 7))
	p1.initial_facing = Vector2i(1, 0)
	allies.append(p1)

	var p2 := UnitProfile.new()
	p2.unit_name = "Pvt. Miller"
	p2.role_name = "Rifleman"
	p2.short_tag = "RFL"
	p2.team = GameState.Team.ALLY
	p2.max_hp = 100
	p2.max_ap = 10
	p2.sight_range = 10
	p2.weapon = WeaponData.create_weapon("rifle")
	p2.frag_grenades = 2
	p2.smoke_grenades = 0
	p2.spawn_cell = spawns.get("A2", Vector2i(2, 9))
	p2.initial_facing = Vector2i(1, 0)
	allies.append(p2)

	var p3 := UnitProfile.new()
	p3.unit_name = "Cpl. Hayes"
	p3.role_name = "Scout Sniper"
	p3.short_tag = "SNP"
	p3.team = GameState.Team.ALLY
	p3.max_hp = 90
	p3.max_ap = 10
	p3.sight_range = 13
	p3.weapon = WeaponData.create_weapon("sniper")
	p3.frag_grenades = 0
	p3.smoke_grenades = 1
	p3.spawn_cell = spawns.get("A3", Vector2i(1, 11))
	p3.initial_facing = Vector2i(1, 0)
	allies.append(p3)

	var p4 := UnitProfile.new()
	p4.unit_name = "Pvt. Kowalski"
	p4.role_name = "Heavy Gunner"
	p4.short_tag = "HVY"
	p4.team = GameState.Team.ALLY
	p4.max_hp = 115
	p4.max_ap = 10
	p4.sight_range = 9
	p4.weapon = WeaponData.create_weapon("mg")
	p4.frag_grenades = 1
	p4.smoke_grenades = 0
	p4.spawn_cell = spawns.get("A4", Vector2i(2, 13))
	p4.initial_facing = Vector2i(1, 0)
	allies.append(p4)

	return allies

static func _create_enemy_profiles(spawns: Dictionary) -> Array[UnitProfile]:
	var enemies: Array[UnitProfile] = []

	var specs := [
		["E1", "Soldat Braun", "Rifleman", "INF", 85, 10, 9, "kar98", 1, Vector2i(12, 7)],
		["E2", "Gefr. Weber", "Assault", "SMG", 90, 10, 9, "mp40", 1, Vector2i(18, 10)],
		["E3", "Oberschutze Klein", "MG Gunner", "MG", 100, 9, 10, "mg42", 0, Vector2i(19, 5)],
		["E4", "Schutze Becker", "Bridge Guard", "INF", 85, 10, 9, "kar98", 1, Vector2i(18, 16)],
		["E5", "Feldwebel Richter", "Officer", "OFC", 105, 11, 10, "mp40", 1, Vector2i(20, 11)],
		["E6", "Jager Vogel", "Ruins Sniper", "SNP", 80, 10, 12, "kar98", 0, Vector2i(16, 2)]
	]

	for sp in specs:
		var key: String = sp[0]
		if not spawns.is_empty() and not spawns.has(key):
			continue
		var e := UnitProfile.new()
		e.unit_name = sp[1]
		e.role_name = sp[2]
		e.short_tag = sp[3]
		e.team = GameState.Team.ENEMY
		e.max_hp = sp[4]
		e.max_ap = sp[5]
		e.sight_range = sp[6]
		e.weapon = WeaponData.create_weapon(sp[7])
		e.frag_grenades = sp[8]
		e.spawn_cell = spawns.get(key, sp[9])
		e.initial_facing = Vector2i(-1, 0)
		enemies.append(e)

	return enemies
