extends Control

var _chosen_ids: Array[String] = []
var _roster_buttons: Dictionary = {}
var _slot_buttons: Array[Button] = []
var _sec_buttons: Array[Button] = []
var _preview_primary_btn: Button
var _preview_secondary_btn: Button
var _preview_weapon_slot: int = 0
var _focused_id: String = "leader"

var _squad_count_label: Label
var _detail_name: Label
var _detail_stats: Label
var _detail_skill: Label
var _detail_passive: Label
var _deploy_btn: Button

var _preview_soldier: Node3D
var _turntable: Node3D
var _preview_cam: Camera3D

func _ready() -> void:
	_chosen_ids = CampaignManager.selected_squad_ids.duplicate()
	if _chosen_ids.is_empty():
		_chosen_ids = SoldierRoster.get_default_squad_ids()
	_focused_id = _chosen_ids[0]
	_build_ui()
	_refresh_all()

func _process(delta: float) -> void:
	if _turntable != null:
		_turntable.rotation.y += delta * 0.65

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.06, 0.08, 0.08)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	add_child(margin)

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 10)
	margin.add_child(root_vb)

	# Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	root_vb.add_child(header)

	var back_btn := _make_btn("< PILIH MISI", Color(0.16, 0.19, 0.20), Color(0.45, 0.52, 0.50))
	back_btn.custom_minimum_size = Vector2(140, 42)
	back_btn.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/ui/MissionSelectScreen.tscn"))
	header.add_child(back_btn)

	var m := MissionCatalog3D.get_mission(CampaignManager.active_mission_id)
	var title := Label.new()
	title.text = "PILIH TENTARA & SENJATA KEDUA — Misi %d: %s" % [int(m["id"]), m["title"]]
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 21)
	title.add_theme_color_override("font_color", Color(0.95, 0.88, 0.56))
	header.add_child(title)

	_squad_count_label = Label.new()
	_squad_count_label.add_theme_font_size_override("font_size", 16)
	_squad_count_label.add_theme_color_override("font_color", Color(0.55, 0.92, 0.62))
	header.add_child(_squad_count_label)

	# Main split: Roster Left | Selected Squad + 3D Preview & Loadout Right
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	root_vb.add_child(body)

	# Left Roster Grid
	var left_panel := PanelContainer.new()
	left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_panel.size_flags_stretch_ratio = 1.15
	left_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.09, 0.11, 0.11, 0.95), Color(0.32, 0.40, 0.36), 1))
	body.add_child(left_panel)

	var lvb := VBoxContainer.new()
	lvb.add_theme_constant_override("separation", 8)
	left_panel.add_child(lvb)

	var lhdr := Label.new()
	lhdr.text = "ROSTER SPESIALIS (Klik: Preview + Masuk/Keluar Skuad)"
	lhdr.add_theme_font_size_override("font_size", 13)
	lhdr.add_theme_color_override("font_color", Color(0.84, 0.78, 0.48))
	lvb.add_child(lhdr)

	var roster_grid := GridContainer.new()
	roster_grid.columns = 2
	roster_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	roster_grid.add_theme_constant_override("h_separation", 8)
	roster_grid.add_theme_constant_override("v_separation", 8)
	lvb.add_child(roster_grid)

	for spec: Dictionary in SoldierRoster.get_all_soldiers():
		var sid: String = str(spec["id"])
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(230, 82)
		btn.pressed.connect(_on_roster_clicked.bind(sid))
		roster_grid.add_child(btn)
		_roster_buttons[sid] = btn

	# Right Column: Selected 4 Slots + 3D Soldier Preview & Loadout + Deploy
	var right_vb := VBoxContainer.new()
	right_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vb.size_flags_stretch_ratio = 1.15
	right_vb.add_theme_constant_override("separation", 10)
	body.add_child(right_vb)

	# Selected Slots
	var squad_panel := PanelContainer.new()
	squad_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.09, 0.12, 0.11, 0.95), Color(0.45, 0.65, 0.48), 2))
	right_vb.add_child(squad_panel)

	var svb := VBoxContainer.new()
	svb.add_theme_constant_override("separation", 6)
	squad_panel.add_child(svb)

	var shdr := Label.new()
	shdr.text = "SKUAD TEMPUR TERPILIH (Maks 4 Tentara)"
	shdr.add_theme_font_size_override("font_size", 13)
	shdr.add_theme_color_override("font_color", Color(0.56, 0.92, 0.62))
	svb.add_child(shdr)

	var slots_grid := GridContainer.new()
	slots_grid.columns = 2
	slots_grid.add_theme_constant_override("h_separation", 8)
	slots_grid.add_theme_constant_override("v_separation", 6)
	svb.add_child(slots_grid)

	for i in range(CampaignManager.MAX_SQUAD_SIZE):
		var sb := Button.new()
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.custom_minimum_size = Vector2(180, 50)
		sb.pressed.connect(_on_slot_clicked.bind(i))
		slots_grid.add_child(sb)
		_slot_buttons.append(sb)

	# Soldier 3D Preview + Loadout & Secondary Weapon Card
	var det_panel := PanelContainer.new()
	det_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	det_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.10, 0.13, 0.14, 0.96), Color(0.84, 0.72, 0.34), 2))
	right_vb.add_child(det_panel)

	var det_hbox := HBoxContainer.new()
	det_hbox.add_theme_constant_override("separation", 12)
	det_panel.add_child(det_hbox)

	# 3D Character Turntable Preview
	var prev_box := PanelContainer.new()
	prev_box.custom_minimum_size = Vector2(215, 255)
	prev_box.add_theme_stylebox_override("panel", _panel_style(Color(0.05, 0.07, 0.08, 1.0), Color(0.38, 0.46, 0.42), 1))
	det_hbox.add_child(prev_box)

	var prev_wrap := Control.new()
	prev_wrap.set_anchors_preset(Control.PRESET_FULL_RECT)
	prev_box.add_child(prev_wrap)
	_build_soldier_3d_preview(prev_wrap)

	# Right details + secondary weapon selector
	var dvb := VBoxContainer.new()
	dvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dvb.add_theme_constant_override("separation", 6)
	det_hbox.add_child(dvb)

	_detail_name = Label.new()
	_detail_name.add_theme_font_size_override("font_size", 18)
	_detail_name.add_theme_color_override("font_color", Color(0.96, 0.95, 0.90))
	dvb.add_child(_detail_name)

	_detail_stats = Label.new()
	_detail_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_stats.add_theme_font_size_override("font_size", 12)
	_detail_stats.add_theme_color_override("font_color", Color(0.86, 0.80, 0.48))
	dvb.add_child(_detail_stats)

	var wtoggle_lbl := Label.new()
	wtoggle_lbl.text = "Preview Senjata di 3D:"
	wtoggle_lbl.add_theme_font_size_override("font_size", 12)
	wtoggle_lbl.add_theme_color_override("font_color", Color(0.75, 0.82, 0.78))
	dvb.add_child(wtoggle_lbl)

	var wtoggle_row := HBoxContainer.new()
	wtoggle_row.add_theme_constant_override("separation", 6)
	dvb.add_child(wtoggle_row)

	_preview_primary_btn = _make_btn("Utama", Color(0.16, 0.22, 0.22), Color(0.5, 0.6, 0.5))
	_preview_primary_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_primary_btn.custom_minimum_size = Vector2(0, 34)
	_preview_primary_btn.pressed.connect(func(): _set_preview_weapon_slot(0))
	wtoggle_row.add_child(_preview_primary_btn)

	_preview_secondary_btn = _make_btn("Kedua", Color(0.16, 0.22, 0.22), Color(0.5, 0.6, 0.5))
	_preview_secondary_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_secondary_btn.custom_minimum_size = Vector2(0, 34)
	_preview_secondary_btn.pressed.connect(func(): _set_preview_weapon_slot(1))
	wtoggle_row.add_child(_preview_secondary_btn)

	var sec_hdr := Label.new()
	sec_hdr.text = "Pilih Senjata Kedua (Bawaan Skuad):"
	sec_hdr.add_theme_font_size_override("font_size", 12)
	sec_hdr.add_theme_color_override("font_color", Color(0.95, 0.84, 0.42))
	dvb.add_child(sec_hdr)

	var sec_row := HBoxContainer.new()
	sec_row.add_theme_constant_override("separation", 6)
	dvb.add_child(sec_row)

	for i in range(2):
		var sb := _make_btn("Alt", Color(0.15, 0.18, 0.20), Color(0.42, 0.48, 0.45))
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.custom_minimum_size = Vector2(0, 38)
		sb.pressed.connect(_on_secondary_option_clicked.bind(i))
		sec_row.add_child(sb)
		_sec_buttons.append(sb)

	_detail_skill = Label.new()
	_detail_skill.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_skill.add_theme_font_size_override("font_size", 13)
	_detail_skill.add_theme_color_override("font_color", Color(0.45, 0.90, 0.96))
	dvb.add_child(_detail_skill)

	_detail_passive = Label.new()
	_detail_passive.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_passive.add_theme_font_size_override("font_size", 12)
	_detail_passive.add_theme_color_override("font_color", Color(0.76, 0.84, 0.78))
	dvb.add_child(_detail_passive)

	# Deploy Button
	_deploy_btn = _make_btn("TERJUN KE MEDAN TEMPUR ->", Color(0.20, 0.42, 0.24), Color(0.52, 0.94, 0.56))
	_deploy_btn.custom_minimum_size = Vector2(0, 52)
	_deploy_btn.pressed.connect(_on_deploy_pressed)
	right_vb.add_child(_deploy_btn)

func _build_soldier_3d_preview(host: Control) -> void:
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
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.08, 0.11, 0.12)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.75, 0.76)
	env.ambient_light_energy = 0.85
	we.environment = env
	wroot.add_child(we)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35.0, 35.0, 0.0)
	key.light_color = Color(1.0, 0.94, 0.84)
	key.light_energy = 1.65
	wroot.add_child(key)

	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20.0, -135.0, 0.0)
	fill.light_color = Color(0.60, 0.75, 0.92)
	fill.light_energy = 0.65
	wroot.add_child(fill)

	_turntable = Node3D.new()
	wroot.add_child(_turntable)

	# Ground pedestal disc (SurfaceTool smooth organic disc, no CylinderMesh)
	var disc := MeshInstance3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 28
	for i in range(segs):
		var a0 := float(i) / float(segs) * TAU
		var a1 := float(i + 1) / float(segs) * TAU
		for v in [Vector3.ZERO, Vector3(cos(a0) * 0.82, 0.0, sin(a0) * 0.82), Vector3(cos(a1) * 0.82, 0.0, sin(a1) * 0.82)]:
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	disc.mesh = st.commit()
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(0.22, 0.25, 0.20)
	dmat.roughness = 0.9
	disc.material_override = dmat
	_turntable.add_child(disc)

	_preview_soldier = (load("res://scenes/props/Soldier3D.tscn") as PackedScene).instantiate() as Node3D
	_turntable.add_child(_preview_soldier)

	_preview_cam = Camera3D.new()
	_preview_cam.fov = 34.0
	_preview_cam.position = Vector3(0.0, 1.42, 3.45)
	wroot.add_child(_preview_cam)
	_preview_cam.look_at(Vector3(0.0, 0.98, 0.0), Vector3.UP)

func _on_roster_clicked(sid: String) -> void:
	_focused_id = sid
	if _chosen_ids.has(sid):
		if _chosen_ids.size() > 1:
			_chosen_ids.erase(sid)
	else:
		if _chosen_ids.size() < CampaignManager.MAX_SQUAD_SIZE:
			_chosen_ids.append(sid)
	_refresh_all()

func _on_slot_clicked(slot_idx: int) -> void:
	if slot_idx < _chosen_ids.size():
		_focused_id = _chosen_ids[slot_idx]
		if _chosen_ids.size() > 1:
			_chosen_ids.remove_at(slot_idx)
		_refresh_all()

func _set_preview_weapon_slot(slot_idx: int) -> void:
	_preview_weapon_slot = slot_idx
	_refresh_detail_and_3d()

func _on_secondary_option_clicked(opt_idx: int) -> void:
	var det := SoldierRoster.get_soldier_by_id(_focused_id)
	var opts: Array = det.get("secondary_options", [])
	if opt_idx < opts.size():
		CampaignManager.set_secondary_for(_focused_id, str(opts[opt_idx]))
		_preview_weapon_slot = 1
		_refresh_all()

func _refresh_all() -> void:
	_squad_count_label.text = "Skuad: %d / %d" % [_chosen_ids.size(), CampaignManager.MAX_SQUAD_SIZE]
	_deploy_btn.disabled = _chosen_ids.is_empty()

	for spec: Dictionary in SoldierRoster.get_all_soldiers():
		var sid: String = str(spec["id"])
		var btn: Button = _roster_buttons[sid]
		var picked := _chosen_ids.has(sid)
		var w := WeaponData.create_weapon(str(spec["weapon"]))
		var sec_w := WeaponData.create_weapon(CampaignManager.get_secondary_for(sid))
		var state_tag := "[TERPILIH]" if picked else "[PILIH]"
		btn.text = "%s %s (%s)\n%s + %s\nHP %d AP %d | %s | %s" % [
			spec["tag"], spec["name"], spec["role"], w.display_name, sec_w.display_name,
			int(spec["hp"]), int(spec["ap"]), spec["skill_name"], state_tag
		]
		var bg := Color(0.14, 0.24, 0.17, 0.96) if picked else Color(0.12, 0.15, 0.16, 0.92)
		var border := Color(0.46, 0.90, 0.54) if picked else Color(0.36, 0.42, 0.40)
		if sid == _focused_id:
			border = Color(0.96, 0.84, 0.30)
		btn.add_theme_stylebox_override("normal", _panel_style(bg, border, 2))
		btn.add_theme_stylebox_override("hover", _panel_style(bg.lightened(0.10), Color(0.96, 0.84, 0.30), 2))

	for i in range(_slot_buttons.size()):
		var sb := _slot_buttons[i]
		if i < _chosen_ids.size():
			var sid := _chosen_ids[i]
			var sp := SoldierRoster.get_soldier_by_id(sid)
			var sec_w := WeaponData.create_weapon(CampaignManager.get_secondary_for(sid))
			sb.disabled = false
			sb.text = "%s %s\n%s | Alt: %s" % [sp["tag"], sp["name"], sp["skill_name"], sec_w.display_name]
			sb.add_theme_stylebox_override("normal", _panel_style(Color(0.15, 0.24, 0.18, 0.95), Color(0.48, 0.88, 0.54), 2))
		else:
			sb.disabled = true
			sb.text = "Slot %d (Kosong)" % (i + 1)
			sb.add_theme_stylebox_override("normal", _panel_style(Color(0.10, 0.11, 0.12, 0.70), Color(0.28, 0.30, 0.30), 1))

	_refresh_detail_and_3d()

func _refresh_detail_and_3d() -> void:
	var det := SoldierRoster.get_soldier_by_id(_focused_id)
	if det.is_empty():
		return
	var primary_id := str(det["weapon"])
	var sec_id := CampaignManager.get_secondary_for(_focused_id)
	var pw := WeaponData.create_weapon(primary_id)
	var sw := WeaponData.create_weapon(sec_id)
	var charges_txt := "%dx/Misi" % int(det["skill_charges"]) if int(det["skill_charges"]) > 0 else ("Cooldown %d Giliran" % int(det["skill_cooldown"]) if int(det["skill_cooldown"]) > 0 else "Siap Pakai")

	_detail_name.text = "[%s] %s — %s" % [det["tag"], det["name"], det["role"]]
	_detail_stats.text = "HP: %d | AP: %d | Sight: %d | Frag x%d | Smoke x%d" % [
		int(det["hp"]), int(det["ap"]), int(det["sight"]), int(det["frags"]), int(det["smokes"])
	]
	_preview_primary_btn.text = "Utama: %s" % pw.display_name
	_preview_secondary_btn.text = "Kedua: %s" % sw.display_name
	_preview_primary_btn.add_theme_stylebox_override("normal", _panel_style(
		Color(0.18, 0.28, 0.20), Color(0.96, 0.84, 0.30) if _preview_weapon_slot == 0 else Color(0.40, 0.48, 0.44), 2
	))
	_preview_secondary_btn.add_theme_stylebox_override("normal", _panel_style(
		Color(0.18, 0.28, 0.20), Color(0.96, 0.84, 0.30) if _preview_weapon_slot == 1 else Color(0.40, 0.48, 0.44), 2
	))

	var opts: Array = det.get("secondary_options", [])
	for i in range(_sec_buttons.size()):
		var sb := _sec_buttons[i]
		if i < opts.size():
			var oid := str(opts[i])
			var ow := WeaponData.create_weapon(oid)
			var active := (oid == sec_id)
			sb.visible = true
			sb.text = "%s (%d AP)" % [ow.display_name, ow.snap_ap]
			sb.add_theme_stylebox_override("normal", _panel_style(
				Color(0.20, 0.32, 0.22) if active else Color(0.14, 0.17, 0.18),
				Color(0.50, 0.92, 0.56) if active else Color(0.38, 0.44, 0.42), 2
			))
		else:
			sb.visible = false

	_detail_skill.text = "Skill: %s (%d AP, %s) — %s" % [det["skill_name"], int(det["skill_ap"]), charges_txt, det["skill_desc"]]
	_detail_passive.text = "Keunggulan: %s" % det["passive_desc"]

	if _preview_soldier != null:
		var shown_w := primary_id if _preview_weapon_slot == 0 else sec_id
		_preview_soldier.setup_tactical(
			GameState.Team.ALLY, str(det["name"]), str(det["role"]), str(det["tag"]),
			shown_w, int(det["hp"]), int(det["ap"]), int(det["sight"]), int(det["frags"]), Vector2i.ZERO, int(det["smokes"])
		)
		_preview_soldier.set_selected_state(true)
		if _preview_soldier.get("_status_label") != null:
			_preview_soldier._status_label.visible = false

func _on_deploy_pressed() -> void:
	CampaignManager.set_selected_squad(_chosen_ids)
	get_tree().change_scene_to_file("res://scenes/maps/WW2Battlefield3D.tscn")

func _make_btn(label: String, bg: Color, border: Color) -> Button:
	var b := Button.new()
	b.text = label
	b.add_theme_font_size_override("font_size", 14)
	b.add_theme_stylebox_override("normal", _panel_style(bg, border, 2))
	b.add_theme_stylebox_override("hover", _panel_style(bg.lightened(0.12), border.lightened(0.15), 2))
	return b

func _panel_style(bg: Color, border: Color, bw: int = 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(8)
	s.content_margin_left = 10
	s.content_margin_right = 10
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s
