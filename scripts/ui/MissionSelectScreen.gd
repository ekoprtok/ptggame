extends Control

var _mission_buttons: Dictionary = {}
var _detail_title: Label
var _detail_meta: Label
var _detail_enemies: Label
var _detail_briefing: Label
var _deploy_btn: Button
var _selected_id: int = 1

var _preview_cam: Camera3D
var _preview_sun: DirectionalLight3D
var _preview_env: Environment
var _preview_terrain: WW2Terrain3D
var _markers_root: Node3D
var _orbit: float = 0.78

func _ready() -> void:
	_selected_id = clampi(CampaignManager.active_mission_id, 1, CampaignManager.highest_unlocked_mission)
	_build_ui()
	_refresh_cards()
	_select_mission(_selected_id)

func _process(delta: float) -> void:
	if _preview_cam != null:
		_orbit += delta * 0.16
		var r := 38.0
		_preview_cam.position = Vector3(cos(_orbit) * r, 29.0, sin(_orbit) * r)
		_preview_cam.look_at(Vector3(0.0, 0.5, 0.0), Vector3.UP)

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.06, 0.08, 0.08)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	add_child(margin)

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 12)
	margin.add_child(root_vb)

	# Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	root_vb.add_child(header)

	var back_btn := _make_btn("< MAIN MENU", Color(0.16, 0.19, 0.20), Color(0.45, 0.52, 0.50))
	back_btn.custom_minimum_size = Vector2(140, 42)
	back_btn.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/ui/WelcomeScreen.tscn"))
	header.add_child(back_btn)

	var title := Label.new()
	title.text = "PILIH MISI KAMPANYE (8 OPERASI)"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.95, 0.88, 0.56))
	header.add_child(title)

	var prog := Label.new()
	prog.text = "Progres: %d / %d Selesai" % [CampaignManager.completed_missions.size(), CampaignManager.MAX_MISSIONS]
	prog.add_theme_font_size_override("font_size", 15)
	prog.add_theme_color_override("font_color", Color(0.55, 0.90, 0.60))
	header.add_child(prog)

	# Split body: 8-mission grid left | 3D Preview + Briefing right
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 16)
	root_vb.add_child(split)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.size_flags_stretch_ratio = 1.25
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	split.add_child(grid)

	for m: Dictionary in MissionCatalog3D.get_all_missions():
		var mid: int = int(m["id"])
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(220, 100)
		btn.clip_text = false
		btn.pressed.connect(_select_mission.bind(mid))
		grid.add_child(btn)
		_mission_buttons[mid] = btn

	# Right Column: 3D Tactical Preview + Briefing
	var right_vb := VBoxContainer.new()
	right_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_vb.size_flags_stretch_ratio = 1.0
	right_vb.add_theme_constant_override("separation", 12)
	split.add_child(right_vb)

	var preview_frame := PanelContainer.new()
	preview_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_frame.size_flags_stretch_ratio = 1.2
	preview_frame.add_theme_stylebox_override("panel", _panel_style(Color(0.05, 0.07, 0.07, 0.98), Color(0.55, 0.65, 0.48), 2))
	right_vb.add_child(preview_frame)

	var preview_wrap := Control.new()
	preview_wrap.set_anchors_preset(Control.PRESET_FULL_RECT)
	preview_frame.add_child(preview_wrap)

	_build_3d_preview(preview_wrap)

	var leg_lbl := Label.new()
	leg_lbl.text = "PREVIEW SEKTOR 3D   [Biru: Sekutu]   [Merah: Musuh]   [Emas: Zona Ekstraksi]"
	leg_lbl.position = Vector2(8, 6)
	leg_lbl.add_theme_font_size_override("font_size", 11)
	leg_lbl.add_theme_color_override("font_color", Color(0.92, 0.92, 0.86, 0.90))
	preview_wrap.add_child(leg_lbl)

	# Briefing Card
	var detail_panel := PanelContainer.new()
	detail_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.09, 0.12, 0.11, 0.96), Color(0.82, 0.72, 0.34), 2))
	right_vb.add_child(detail_panel)

	var dvb := VBoxContainer.new()
	dvb.add_theme_constant_override("separation", 6)
	detail_panel.add_child(dvb)

	_detail_title = Label.new()
	_detail_title.add_theme_font_size_override("font_size", 19)
	_detail_title.add_theme_color_override("font_color", Color(0.96, 0.95, 0.90))
	dvb.add_child(_detail_title)

	_detail_meta = Label.new()
	_detail_meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_meta.add_theme_font_size_override("font_size", 13)
	_detail_meta.add_theme_color_override("font_color", Color(0.86, 0.76, 0.42))
	dvb.add_child(_detail_meta)

	_detail_enemies = Label.new()
	_detail_enemies.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_enemies.add_theme_font_size_override("font_size", 12)
	_detail_enemies.add_theme_color_override("font_color", Color(0.96, 0.56, 0.52))
	dvb.add_child(_detail_enemies)

	_detail_briefing = Label.new()
	_detail_briefing.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_briefing.add_theme_font_size_override("font_size", 13)
	_detail_briefing.add_theme_color_override("font_color", Color(0.78, 0.84, 0.80))
	dvb.add_child(_detail_briefing)

	_deploy_btn = _make_btn("PILIH TENTARA ->", Color(0.22, 0.42, 0.25), Color(0.50, 0.92, 0.56))
	_deploy_btn.custom_minimum_size = Vector2(0, 50)
	_deploy_btn.pressed.connect(_on_proceed_to_squad)
	dvb.add_child(_deploy_btn)

func _build_3d_preview(host: Control) -> void:
	var svc := SubViewportContainer.new()
	svc.set_anchors_preset(Control.PRESET_FULL_RECT)
	svc.stretch = true
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(svc)

	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = Viewport.MSAA_2X
	svc.add_child(vp)

	var wroot := Node3D.new()
	vp.add_child(wroot)

	var we := WorldEnvironment.new()
	_preview_env = Environment.new()
	_preview_env.background_mode = Environment.BG_COLOR
	_preview_env.background_color = Color(0.18, 0.21, 0.23)
	_preview_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_preview_env.ambient_light_color = Color(0.68, 0.72, 0.74)
	_preview_env.ambient_light_energy = 0.65
	_preview_env.fog_enabled = true
	_preview_env.fog_light_color = Color(0.54, 0.58, 0.60)
	_preview_env.fog_density = 0.003
	we.environment = _preview_env
	wroot.add_child(we)

	_preview_sun = DirectionalLight3D.new()
	_preview_sun.rotation_degrees = Vector3(-34.0, 42.0, 0.0)
	_preview_sun.light_energy = 1.65
	_preview_sun.shadow_enabled = true
	wroot.add_child(_preview_sun)

	_preview_terrain = WW2Terrain3D.new()
	wroot.add_child(_preview_terrain)

	# Key landmarks so map preview matches the real battlefield
	var landmarks := [
		["res://scenes/props/RuinedHouse.tscn", Vector3(-6.0, 0.0, -4.0), 15.0],
		["res://scenes/props/RuinedHouse.tscn", Vector3(5.0, 0.0, -7.0), -30.0],
		["res://scenes/props/RuinedHouse.tscn", Vector3(6.5, 0.0, 5.5), 110.0],
		["res://scenes/props/MilitaryTank.tscn", Vector3(1.5, 0.0, -0.5), 35.0],
		["res://scenes/props/MilitaryTank.tscn", Vector3(14.0, 0.0, 4.0), -145.0],
		["res://scenes/props/PineTree1.tscn", Vector3(-18.0, 0.0, -14.0), 20.0],
		["res://scenes/props/PineTree2.tscn", Vector3(18.0, 0.0, -15.0), 75.0],
		["res://scenes/props/PineTree1.tscn", Vector3(-16.0, 0.0, 16.0), 40.0],
	]
	for lm: Array in landmarks:
		var inst := (load(str(lm[0])) as PackedScene).instantiate() as Node3D
		var pos: Vector3 = lm[1]
		pos.y = _preview_terrain.sample_height(pos.x, pos.z)
		inst.position = pos
		inst.rotation_degrees.y = float(lm[2])
		wroot.add_child(inst)

	_markers_root = Node3D.new()
	wroot.add_child(_markers_root)

	_preview_cam = Camera3D.new()
	_preview_cam.fov = 38.0
	_preview_cam.position = Vector3(26.0, 29.0, 26.0)
	wroot.add_child(_preview_cam)
	_preview_cam.look_at(Vector3.ZERO, Vector3.UP)

func _update_3d_preview(m: Dictionary) -> void:
	if _preview_sun != null:
		_preview_sun.rotation_degrees.x = float(m.get("sun_pitch", -34.0))
		_preview_sun.light_color = m.get("sun_color", Color.WHITE)
	if _preview_env != null:
		_preview_env.fog_density = float(m.get("fog_density", 0.003))
		_preview_env.ambient_light_energy = float(m.get("ambient_energy", 0.65))

	if _markers_root == null or _preview_terrain == null:
		return
	for c in _markers_root.get_children():
		c.queue_free()

	for ac: Vector2i in m.get("ally_spawns", []):
		_spawn_marker(ac, Color(0.24, 0.84, 0.98), 0.95)
	for em: Dictionary in m.get("enemies", []):
		_spawn_marker(em.get("cell", Vector2i.ZERO), Color(0.96, 0.28, 0.24), 0.95)
	if m.get("objective_type", "eliminate") == "reach_zone":
		_spawn_marker(m.get("objective_cell", Vector2i.ZERO), Color(0.98, 0.82, 0.24), 2.1)

func _spawn_marker(cell: Vector2i, col: Color, radius: float) -> void:
	var wx := TacticalGrid3D.ORIGIN_XZ + (float(cell.x) + 0.5) * TacticalGrid3D.CELL_SIZE
	var wz := TacticalGrid3D.ORIGIN_XZ + (float(cell.y) + 0.5) * TacticalGrid3D.CELL_SIZE
	var wy := _preview_terrain.sample_height(wx, wz) + 0.14

	var mi := MeshInstance3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 18
	for i in range(segs):
		var a0 := float(i) / float(segs) * TAU
		var a1 := float(i + 1) / float(segs) * TAU
		var p0 := Vector3.ZERO
		var p1 := Vector3(cos(a0) * radius, 0.0, sin(a0) * radius)
		var p2 := Vector3(cos(a1) * radius, 0.0, sin(a1) * radius)
		for v in [p0, p1, p2]:
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	mi.material_override = mat
	mi.position = Vector3(wx, wy, wz)
	_markers_root.add_child(mi)

func _refresh_cards() -> void:
	for m: Dictionary in MissionCatalog3D.get_all_missions():
		var mid: int = int(m["id"])
		var btn: Button = _mission_buttons[mid]
		var unlocked := CampaignManager.is_mission_unlocked(mid)
		var completed := CampaignManager.is_mission_completed(mid)
		btn.disabled = not unlocked

		var status_txt := "TERKUNCI"
		var border := Color(0.25, 0.28, 0.28)
		var bg := Color(0.10, 0.11, 0.12, 0.75)
		if completed:
			var best := int(CampaignManager.mission_best_turns.get(str(mid), 0))
			status_txt = "SELESAI (%d Giliran)" % best if best > 0 else "SELESAI"
			border = Color(0.38, 0.78, 0.46)
			bg = Color(0.11, 0.20, 0.14, 0.95)
		elif unlocked:
			status_txt = "SIAP DILUNCURKAN"
			border = Color(0.62, 0.68, 0.52)
			bg = Color(0.13, 0.17, 0.15, 0.95)

		if mid == _selected_id and unlocked:
			border = Color(0.96, 0.84, 0.30)

		btn.text = "%s | MISI %d — %s\nMusuh: %d | %s\n[%s]" % [
			m["code"], mid, m["title"], (m["enemies"] as Array).size(), m["weather_name"], status_txt
		]
		btn.add_theme_stylebox_override("normal", _panel_style(bg, border, 2))
		btn.add_theme_stylebox_override("hover", _panel_style(bg.lightened(0.08), Color(0.96, 0.84, 0.30), 2))
		btn.add_theme_stylebox_override("disabled", _panel_style(Color(0.09, 0.10, 0.10, 0.65), Color(0.24, 0.26, 0.26), 1))

func _select_mission(mid: int) -> void:
	if not CampaignManager.is_mission_unlocked(mid):
		return
	_selected_id = mid
	_refresh_cards()
	var m := MissionCatalog3D.get_mission(mid)
	_update_3d_preview(m)
	var obj_txt := "Rebut Zona Ekstraksi / Eliminasi Musuh" if m["objective_type"] == "reach_zone" else "Eliminasi Seluruh Pasukan Axis"
	if int(m["turn_limit"]) > 0:
		obj_txt += " (Batas %d Giliran)" % int(m["turn_limit"])
	_detail_title.text = "Misi %d — %s (%s)" % [mid, m["title"], m["subtitle"]]
	_detail_meta.text = "Cuaca: %s  |  Objektif: %s" % [m["weather_name"], obj_txt]

	var counts := {}
	for em: Dictionary in m["enemies"]:
		var r := str(em["role"])
		counts[r] = int(counts.get(r, 0)) + 1
	var parts: Array[String] = []
	for k: String in counts.keys():
		parts.append("%dx %s" % [int(counts[k]), k])
	_detail_enemies.text = "Pasukan Musuh (%d): %s" % [(m["enemies"] as Array).size(), ", ".join(parts)]
	_detail_briefing.text = m["briefing"]

func _on_proceed_to_squad() -> void:
	CampaignManager.select_mission(_selected_id)
	get_tree().change_scene_to_file("res://scenes/ui/SquadSelectScreen.tscn")

func _make_btn(label: String, bg: Color, border: Color) -> Button:
	var b := Button.new()
	b.text = label
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_stylebox_override("normal", _panel_style(bg, border, 2))
	b.add_theme_stylebox_override("hover", _panel_style(bg.lightened(0.12), border.lightened(0.15), 2))
	return b

func _panel_style(bg: Color, border: Color, bw: int = 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(8)
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	return s
