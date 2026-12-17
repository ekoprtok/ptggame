class_name IsoWorldRenderer
extends Node2D

var grid: GridManager
var reachable_cells: Dictionary = {} # Vector2i -> int
var preview_path: Array[Vector2i] = []
var preview_goal: Vector2i = Vector2i(-1, -1)
var preview_aoe_cells: Array[Vector2i] = []
var selected_unit: Soldier = null
var hovered_enemy: Soldier = null
var all_units: Array = []

var _cover_layer: Node2D
var _cover_nodes: Dictionary = {} # Vector2i -> CoverProp

var _tex_grass: Array[Texture2D] = []
var _tex_road: Array[Texture2D] = []
var _tex_dirt: Array[Texture2D] = []
var _tex_water: Array[Texture2D] = []
var _tex_crater: Texture2D
var _tex_bridge: Texture2D
var _prop_textures: Dictionary = {}
var _anim_time: float = 0.0

class CoverProp extends Node2D:
	var tile: GridManager.TileInfo
	var visible_to_player: bool = true
	var tex: Texture2D
	var _fire_light: PointLight2D = null
	var _smoke_puffs: Array[Dictionary] = []
	var _t: float = 0.0

	func setup_prop(p_tile: GridManager.TileInfo, p_tex: Texture2D) -> void:
		tile = p_tile
		tex = p_tex
		if tile.cover_kind == "wreck":
			_fire_light = _make_light(Color(1.0, 0.56, 0.18), 1.6, 3.6, Vector2(6, -32))
			add_child(_fire_light)
		elif tile.cover_kind == "bunker":
			_fire_light = _make_light(Color(1.0, 0.72, 0.34), 0.75, 2.2, Vector2(-14, -18))
			add_child(_fire_light)
		queue_redraw()

	func _make_light(col: Color, energy_val: float, scale_val: float, pos: Vector2) -> PointLight2D:
		var l := PointLight2D.new()
		l.color = col
		l.energy = energy_val
		l.texture_scale = scale_val
		l.position = pos
		var grad := Gradient.new()
		grad.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
		var gtex := GradientTexture2D.new()
		gtex.gradient = grad
		gtex.fill = GradientTexture2D.FILL_RADIAL
		gtex.fill_from = Vector2(0.5, 0.5)
		gtex.fill_to = Vector2(0.5, 0.0)
		gtex.width = 128
		gtex.height = 128
		l.texture = gtex
		return l

	func _process(delta: float) -> void:
		if tile == null:
			return
		if tile.cover_kind == "wreck":
			_t += delta
			if _fire_light != null:
				_fire_light.energy = (1.45 + sin(_t * 11.0) * 0.25 + cos(_t * 17.0) * 0.15) if visible_to_player else 0.4
			if randf() < delta * 6.0 and _smoke_puffs.size() < 8:
				_smoke_puffs.append({ "pos": Vector2(randf_range(0, 12), -34.0), "age": 0.0, "life": randf_range(1.1, 1.7), "vx": randf_range(-8.0, 8.0) })
			for i in range(_smoke_puffs.size() - 1, -1, -1):
				var p: Dictionary = _smoke_puffs[i]
				p["age"] += delta
				p["pos"] += Vector2(p["vx"], -26.0) * delta
				if p["age"] >= p["life"]:
					_smoke_puffs.remove_at(i)
			queue_redraw()

	func _draw() -> void:
		if tile == null or tile.cover_type == GameState.CoverType.NONE:
			return
		var mod_c := Color.WHITE if visible_to_player else Color(0.45, 0.48, 0.54, 1.0)
		var dmg_ratio := 1.0 - (float(tile.cover_hp) / float(maxi(1, tile.cover_max_hp)))
		if dmg_ratio > 0.45:
			mod_c = mod_c.lerp(Color(0.75, 0.58, 0.52), 0.35)

		if tex != null:
			var y_off := -100.0 if tile.cover_kind == "tree" else -92.0
			draw_texture_rect(tex, Rect2(-64.0, y_off, 128.0, 128.0), false, mod_c)

		# Animated fire & smoke on wrecked tank
		if tile.cover_kind == "wreck" and visible_to_player:
			var flicker := 1.0 + sin(_t * 14.0) * 0.22
			for p: Dictionary in _smoke_puffs:
				var alpha := (1.0 - float(p["age"]) / float(p["life"])) * 0.48
				var r := lerpf(5.0, 16.0, float(p["age"]) / float(p["life"]))
				draw_circle(p["pos"], r, Color(0.16, 0.16, 0.17, alpha))
			draw_circle(Vector2(6, -34), 8.0 * flicker, Color(1.0, 0.42, 0.10, 0.85))
			draw_circle(Vector2(6, -36), 4.5 * flicker, Color(1.0, 0.84, 0.32, 0.95))

		# Subtle cover damage bar if hit
		if dmg_ratio > 0.01 and visible_to_player:
			var bw := 30.0
			var hp_ratio := 1.0 - dmg_ratio
			draw_rect(Rect2(-bw * 0.5, 6.0, bw, 3.5), Color(0.08, 0.08, 0.09, 0.8), true)
			draw_rect(Rect2(-bw * 0.5, 6.0, bw * hp_ratio, 3.5), Color(0.92, 0.72, 0.28), true)

func _ready() -> void:
	_load_textures()

func _load_textures() -> void:
	_tex_grass = [
		load("res://assets/sprites/tile_grass_0.png"),
		load("res://assets/sprites/tile_grass_1.png"),
		load("res://assets/sprites/tile_grass_2.png")
	]
	_tex_road = [
		load("res://assets/sprites/tile_road_0.png"),
		load("res://assets/sprites/tile_road_1.png")
	]
	_tex_dirt = [
		load("res://assets/sprites/tile_dirt_0.png"),
		load("res://assets/sprites/tile_dirt_1.png")
	]
	_tex_water = [
		load("res://assets/sprites/tile_water_0.png"),
		load("res://assets/sprites/tile_water_1.png")
	]
	_tex_crater = load("res://assets/sprites/tile_crater.png")
	_tex_bridge = load("res://assets/sprites/tile_bridge.png")
	_prop_textures = {
		"wall": load("res://assets/sprites/prop_wall.png"),
		"bunker": load("res://assets/sprites/prop_bunker.png"),
		"wreck": load("res://assets/sprites/prop_wreck.png"),
		"sandbag": load("res://assets/sprites/prop_sandbag.png"),
		"hedgehog": load("res://assets/sprites/prop_hedgehog.png"),
		"crate": load("res://assets/sprites/prop_crate.png"),
		"tree": load("res://assets/sprites/prop_tree.png")
	}

func _process(delta: float) -> void:
	_anim_time += delta
	if grid != null and int((_anim_time - delta) * 2.0) != int(_anim_time * 2.0):
		queue_redraw()

func setup(g: GridManager, units_ref: Array, cover_parent: Node2D) -> void:
	if _tex_grass.is_empty():
		_load_textures()
	grid = g
	all_units = units_ref
	_cover_layer = cover_parent
	rebuild_covers()
	queue_redraw()

func rebuild_covers() -> void:
	for k in _cover_nodes.keys():
		var node: Node = _cover_nodes[k]
		if is_instance_valid(node):
			node.queue_free()
	_cover_nodes.clear()

	if grid == null or _cover_layer == null:
		return
	for c: Vector2i in grid.tiles.keys():
		var t: GridManager.TileInfo = grid.tiles[c]
		if t.cover_type != GameState.CoverType.NONE:
			var prop := CoverProp.new()
			prop.position = IsoGrid.grid_to_world(c)
			prop.z_index = int(prop.position.y)
			_cover_layer.add_child(prop)
			prop.setup_prop(t, _prop_textures.get(t.cover_kind, _prop_textures.get("sandbag")))
			_cover_nodes[c] = prop

func refresh() -> void:
	for c: Vector2i in _cover_nodes.keys():
		var prop: CoverProp = _cover_nodes[c]
		var t := grid.get_tile(c)
		if t == null or t.cover_type == GameState.CoverType.NONE:
			prop.queue_free()
			_cover_nodes.erase(c)
		else:
			prop.visible_to_player = grid.explored_cells.has(c)
			prop.queue_redraw()
	queue_redraw()

func _pick_tile_texture(t: GridManager.TileInfo, c: Vector2i) -> Texture2D:
	var h := absi(c.x * 73856093 ^ c.y * 19349663)
	match t.terrain:
		GameState.TileType.ROAD:
			if c.y == 14 or c.y == 15:
				return _tex_bridge
			return _tex_road[h % _tex_road.size()]
		GameState.TileType.DIRT:
			return _tex_dirt[0 if (h % 5) != 0 else 1]
		GameState.TileType.ROUGH:
			return _tex_crater
		GameState.TileType.WATER:
			var frame := (int(_anim_time * 1.4) + (c.x + c.y)) % _tex_water.size()
			return _tex_water[frame]
		_:
			return _tex_grass[h % _tex_grass.size()]

func _draw() -> void:
	if grid == null:
		return

	# Draw textured isometric tiles back-to-front
	for s in range(grid.width + grid.height - 1):
		for x in range(grid.width):
			var y := s - x
			if y < 0 or y >= grid.height:
				continue
			var c := Vector2i(x, y)
			var t: GridManager.TileInfo = grid.tiles[c]
			var center := IsoGrid.grid_to_world(c)
			var tex := _pick_tile_texture(t, c)

			var is_vis := grid.visible_cells.has(c)
			var is_exp := grid.explored_cells.has(c)
			var tint := Color.WHITE
			if not is_exp:
				tint = Color(0.32, 0.35, 0.40, 1.0)
			elif not is_vis:
				tint = Color(0.64, 0.68, 0.74, 1.0)

			if tex != null:
				# Slight 1px overlap eliminates subpixel gaps between adjacent tiles
				draw_texture_rect(tex, Rect2(center - Vector2(64.5, 32.5), Vector2(129.0, 65.0)), false, tint)
			else:
				draw_colored_polygon(IsoGrid.tile_diamond(center, 1.0), Color(0.24, 0.34, 0.22) * tint)

			# Scorch marks from explosions / destroyed cover
			if t.scorch_intensity > 0.01 and is_exp:
				_draw_ellipse(center, 28.0, 14.0, Color(0.08, 0.07, 0.06, 0.50 * t.scorch_intensity))

			# Reachable tile tactical highlight
			if reachable_cells.has(c):
				var ap_cost: int = reachable_cells[c]
				var can_still_shoot := ap_cost <= (selected_unit.ap - 3 if selected_unit != null else 5)
				var fill_c := Color(0.24, 0.76, 0.96, 0.20) if can_still_shoot else Color(0.96, 0.76, 0.26, 0.18)
				var edge_c := Color(0.36, 0.86, 1.0, 0.52) if can_still_shoot else Color(0.98, 0.80, 0.30, 0.48)
				var rpoly := IsoGrid.tile_diamond(center, 0.88)
				draw_colored_polygon(rpoly, fill_c)
				draw_polyline(rpoly + PackedVector2Array([rpoly[0]]), edge_c, 1.4, true)

			# Smoke cloud overlay
			if t.smoke_turns > 0 and is_exp:
				_draw_ellipse(center + Vector2(0, -10), 54.0, 30.0, Color(0.82, 0.85, 0.88, 0.52))
				_draw_ellipse(center + Vector2(-12, -16), 36.0, 20.0, Color(0.92, 0.94, 0.96, 0.38))

	# Overwatch cones
	for u: Soldier in all_units:
		if not u.is_alive() or u.overwatch_ap <= 0:
			continue
		if u.profile.team == GameState.Team.ENEMY and not u.is_spotted:
			continue
		var cone_col := Color(0.25, 0.88, 0.96, 0.15) if u.profile.team == GameState.Team.ALLY else Color(0.96, 0.32, 0.26, 0.15)
		_draw_vision_cone_overlay(u, cone_col)

	# Grenade / Smoke AoE preview
	for ac: Vector2i in preview_aoe_cells:
		var ac_center := IsoGrid.grid_to_world(ac)
		var aoe_poly := IsoGrid.tile_diamond(ac_center, 0.92)
		draw_colored_polygon(aoe_poly, Color(0.96, 0.38, 0.20, 0.34))
		draw_polyline(aoe_poly + PackedVector2Array([aoe_poly[0]]), Color(1.0, 0.58, 0.24, 0.9), 2.0, true)

	# Movement path preview
	if not preview_path.is_empty() and selected_unit != null:
		var pts := PackedVector2Array([IsoGrid.grid_to_world(selected_unit.grid_cell)])
		for pc: Vector2i in preview_path:
			pts.append(IsoGrid.grid_to_world(pc))
		draw_polyline(pts, Color(0.98, 0.86, 0.30, 0.95), 4.0, true)
		if grid.is_in_bounds(preview_goal):
			var g_center := IsoGrid.grid_to_world(preview_goal)
			var g_poly := IsoGrid.tile_diamond(g_center, 0.85)
			draw_colored_polygon(g_poly, Color(0.35, 0.95, 0.52, 0.30))
			draw_polyline(g_poly + PackedVector2Array([g_poly[0]]), Color(0.45, 1.0, 0.60, 0.95), 2.5, true)
			_draw_cover_shields_at(preview_goal)

	# Aiming line preview
	if selected_unit != null and hovered_enemy != null and hovered_enemy.is_alive():
		var p_start := IsoGrid.grid_to_world(selected_unit.grid_cell) + Vector2(0, -18)
		var p_end := IsoGrid.grid_to_world(hovered_enemy.grid_cell) + Vector2(0, -18)
		draw_line(p_start, p_end, Color(0.96, 0.28, 0.24, 0.85), 2.6, true)
		draw_circle(p_end, 16.0, Color(0.96, 0.28, 0.24, 0.28))
		draw_arc(p_end, 16.0, 0, TAU, 24, Color(0.98, 0.42, 0.32, 0.95), 2.2)

func _draw_cover_shields_at(cell: Vector2i) -> void:
	var adj := grid.get_adjacent_cover_cells(cell)
	var base_pos := IsoGrid.grid_to_world(cell)
	for cov_c: Vector2i in adj:
		var cov_pos := IsoGrid.grid_to_world(cov_c)
		var shield_pos := base_pos.lerp(cov_pos, 0.42) + Vector2(0, -10)
		var t := grid.get_tile(cov_c)
		var scol := Color(0.28, 0.85, 0.98, 0.95) if t.cover_type == GameState.CoverType.FULL else Color(0.98, 0.80, 0.28, 0.95)
		draw_circle(shield_pos, 7.0, Color(0.08, 0.10, 0.12, 0.85))
		draw_circle(shield_pos, 5.0, scol)

func _draw_vision_cone_overlay(u: Soldier, col: Color) -> void:
	var r: int = mini(u.get_effective_sight_range(), 7)
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var c := u.grid_cell + Vector2i(dx, dy)
			if not grid.is_in_bounds(c):
				continue
			if grid.is_in_vision_cone(u.grid_cell, u.facing, c, r, 0.28):
				draw_colored_polygon(IsoGrid.tile_diamond(IsoGrid.grid_to_world(c), 0.94), col)

func _draw_ellipse(center: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(18):
		var a := float(i) / 18.0 * TAU
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, col)
