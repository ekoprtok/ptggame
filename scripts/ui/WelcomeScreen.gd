extends Control

var _resume_btn: Button
var _new_btn: Button
var _missions_btn: Button
var _status_label: Label
var _confirm_box: PanelContainer
var _diorama_cam: Camera3D
var _orbit_angle: float = 0.6

func _ready() -> void:
	_build_diorama_bg()
	_build_ui()
	_refresh_save_state()

func _process(delta: float) -> void:
	if _diorama_cam != null:
		_orbit_angle += delta * 0.14
		var r := 15.0
		_diorama_cam.position = Vector3(cos(_orbit_angle) * r, 9.5, sin(_orbit_angle) * r)
		_diorama_cam.look_at(Vector3(0.0, 1.0, 0.0), Vector3.UP)

func _build_diorama_bg() -> void:
	var svc := SubViewportContainer.new()
	svc.set_anchors_preset(Control.PRESET_FULL_RECT)
	svc.stretch = true
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(svc)

	var vp := SubViewport.new()
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = Viewport.MSAA_2X
	svc.add_child(vp)

	var world_root := Node3D.new()
	vp.add_child(world_root)

	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.14, 0.17, 0.18)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.66, 0.68)
	env.ambient_light_energy = 0.7
	env.fog_enabled = true
	env.fog_light_color = Color(0.45, 0.48, 0.48)
	env.fog_density = 0.012
	env_node.environment = env
	world_root.add_child(env_node)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-34.0, 38.0, 0.0)
	sun.light_color = Color(1.0, 0.88, 0.72)
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	world_root.add_child(sun)

	var terrain_mesh := MeshInstance3D.new()
	terrain_mesh.set_script(load("res://scripts/3d/WW2Terrain3D.gd"))
	world_root.add_child(terrain_mesh)

	var tank := (load("res://scenes/props/MilitaryTank.tscn") as PackedScene).instantiate() as Node3D
	tank.position = Vector3(1.5, 0.1, -1.0)
	tank.rotation_degrees.y = 32.0
	world_root.add_child(tank)

	var house := (load("res://scenes/props/RuinedHouse.tscn") as PackedScene).instantiate() as Node3D
	house.position = Vector3(-6.5, 0.1, -4.5)
	house.rotation_degrees.y = 18.0
	world_root.add_child(house)

	var sandbag := (load("res://scenes/props/SandbagWall.tscn") as PackedScene).instantiate() as Node3D
	sandbag.position = Vector3(-1.8, 0.1, 3.2)
	sandbag.rotation_degrees.y = -20.0
	world_root.add_child(sandbag)

	var s1 := (load("res://scenes/props/Soldier3D.tscn") as PackedScene).instantiate()
	s1.position = Vector3(-2.4, 0.15, 4.3)
	world_root.add_child(s1)
	s1.setup_tactical(GameState.Team.ALLY, "Sgt. Vance", "Leader", "LDR", "smg", 110, 12, 11, 1, Vector2i.ZERO)
	s1.rotation_degrees.y = 155.0
	if s1._status_label != null:
		s1._status_label.visible = false
	if s1._ring_mesh != null:
		s1._ring_mesh.visible = false

	var s2 := (load("res://scenes/props/Soldier3D.tscn") as PackedScene).instantiate()
	s2.position = Vector3(-0.4, 0.15, 4.6)
	world_root.add_child(s2)
	s2.setup_tactical(GameState.Team.ALLY, "Cpl. Hayes", "Sniper", "SNP", "sniper", 90, 10, 14, 0, Vector2i.ZERO)
	s2.rotation_degrees.y = 165.0
	if s2._status_label != null:
		s2._status_label.visible = false
	if s2._ring_mesh != null:
		s2._ring_mesh.visible = false

	_diorama_cam = Camera3D.new()
	_diorama_cam.fov = 38.0
	_diorama_cam.position = Vector3(12.0, 9.5, 10.0)
	world_root.add_child(_diorama_cam)
	_diorama_cam.look_at(Vector3(0.0, 1.0, 0.0), Vector3.UP)

	var scrim := ColorRect.new()
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(0.04, 0.06, 0.06, 0.58)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(scrim)

func _build_ui() -> void:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(540, 0)
	card.add_theme_stylebox_override("panel", _panel_style(Color(0.08, 0.11, 0.10, 0.92), Color(0.84, 0.72, 0.32), 2))
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	card.add_child(vb)

	var badge := Label.new()
	badge.text = "WW2 TACTICAL SQUAD COMMAND"
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.add_theme_font_size_override("font_size", 13)
	badge.add_theme_color_override("font_color", Color(0.86, 0.76, 0.38))
	vb.add_child(badge)

	var title := Label.new()
	title.text = "PATHWAY TO GLORY 3D"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color(0.96, 0.96, 0.92))
	vb.add_child(title)

	var sub := Label.new()
	sub.text = "Turn-Based Squad Tactics | 8-Mission Campaign"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 14)
	sub.add_theme_color_override("font_color", Color(0.72, 0.78, 0.74))
	vb.add_child(sub)

	_status_label = Label.new()
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.add_theme_font_size_override("font_size", 13)
	_status_label.add_theme_color_override("font_color", Color(0.54, 0.90, 0.58))
	vb.add_child(_status_label)

	var sep := HSeparator.new()
	vb.add_child(sep)

	_resume_btn = _make_button("RESUME GAME", Color(0.20, 0.38, 0.24), Color(0.48, 0.88, 0.52))
	_resume_btn.pressed.connect(_on_resume_pressed)
	vb.add_child(_resume_btn)

	_new_btn = _make_button("NEW GAME", Color(0.18, 0.24, 0.22), Color(0.84, 0.72, 0.32))
	_new_btn.pressed.connect(_on_new_pressed)
	vb.add_child(_new_btn)

	_missions_btn = _make_button("MISSION SELECT (8 MISI)", Color(0.15, 0.19, 0.20), Color(0.50, 0.58, 0.56))
	_missions_btn.pressed.connect(_on_missions_pressed)
	vb.add_child(_missions_btn)

	_confirm_box = PanelContainer.new()
	_confirm_box.visible = false
	_confirm_box.add_theme_stylebox_override("panel", _panel_style(Color(0.18, 0.12, 0.11, 0.96), Color(0.92, 0.44, 0.32), 2))
	vb.add_child(_confirm_box)

	var cvb := VBoxContainer.new()
	cvb.add_theme_constant_override("separation", 8)
	_confirm_box.add_child(cvb)

	var clbl := Label.new()
	clbl.text = "Mulai kampanye baru dari Misi 1? Progres lama akan direset."
	clbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	clbl.add_theme_font_size_override("font_size", 13)
	cvb.add_child(clbl)

	var chb := HBoxContainer.new()
	chb.alignment = BoxContainer.ALIGNMENT_CENTER
	chb.add_theme_constant_override("separation", 10)
	cvb.add_child(chb)

	var yes_b := _make_button("YA, MULAI BARU", Color(0.46, 0.18, 0.16), Color(0.94, 0.44, 0.36))
	yes_b.custom_minimum_size = Vector2(180, 40)
	yes_b.pressed.connect(_confirm_new_game)
	chb.add_child(yes_b)

	var no_b := _make_button("BATAL", Color(0.16, 0.20, 0.21), Color(0.55, 0.60, 0.58))
	no_b.custom_minimum_size = Vector2(120, 40)
	no_b.pressed.connect(func(): _confirm_box.visible = false)
	chb.add_child(no_b)

func _refresh_save_state() -> void:
	var has_save := CampaignManager.has_saved_campaign()
	_resume_btn.disabled = not has_save
	_missions_btn.disabled = not has_save
	if has_save:
		var m := MissionCatalog3D.get_mission(CampaignManager.active_mission_id)
		_resume_btn.text = "RESUME GAME (Misi %d: %s)" % [int(m["id"]), m["title"]]
		_status_label.text = "Save ditemukan | Selesai: %d / %d misi | Terbuka s/d Misi %d" % [
			CampaignManager.completed_missions.size(),
			CampaignManager.MAX_MISSIONS,
			CampaignManager.highest_unlocked_mission,
		]
	else:
		_resume_btn.text = "RESUME GAME (Belum Ada Save)"
		_status_label.text = "Belum ada progres tersimpan. Tekan NEW GAME untuk memulai Misi 1."

func _on_resume_pressed() -> void:
	if not CampaignManager.has_saved_campaign():
		return
	get_tree().change_scene_to_file("res://scenes/ui/SquadSelectScreen.tscn")

func _on_new_pressed() -> void:
	if CampaignManager.has_saved_campaign():
		_confirm_box.visible = true
	else:
		_confirm_new_game()

func _confirm_new_game() -> void:
	CampaignManager.start_new_campaign()
	get_tree().change_scene_to_file("res://scenes/ui/MissionSelectScreen.tscn")

func _on_missions_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/ui/MissionSelectScreen.tscn")

func _make_button(label: String, bg: Color, border: Color) -> Button:
	var b := Button.new()
	b.text = label
	b.custom_minimum_size = Vector2(0, 48)
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_stylebox_override("normal", _panel_style(bg, border, 2))
	b.add_theme_stylebox_override("hover", _panel_style(bg.lightened(0.12), border.lightened(0.15), 2))
	b.add_theme_stylebox_override("pressed", _panel_style(bg.darkened(0.15), border, 2))
	b.add_theme_stylebox_override("disabled", _panel_style(Color(0.10, 0.12, 0.12, 0.65), Color(0.28, 0.30, 0.30), 1))
	return b

func _panel_style(bg: Color, border: Color, bw: int = 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(8)
	s.content_margin_left = 18
	s.content_margin_right = 18
	s.content_margin_top = 14
	s.content_margin_bottom = 14
	return s
