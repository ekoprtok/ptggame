class_name TacticalHUD
extends CanvasLayer

signal squad_unit_clicked(unit: Node)
signal mode_requested(mode: int)
signal stance_requested(stance: int)
signal overwatch_requested()
signal swap_weapon_requested()
signal confirm_action_requested()
signal cancel_action_requested()
signal end_turn_requested()
signal restart_requested()
signal next_mission_requested()
signal main_menu_requested()

var _safe_root: MarginContainer
var _turn_label: Label
var _status_label: Label
var _squad_box: HBoxContainer
var _squad_buttons: Dictionary = {} # Soldier -> Button

var _unit_info_label: Label
var _stance_buttons: Dictionary = {}
var _mode_buttons: Dictionary = {}
var _overwatch_btn: Button
var _swap_weapon_btn: Button
var _end_turn_btn: Button

var _confirm_panel: PanelContainer
var _confirm_label: Label
var _confirm_btn: Button

var _end_modal: PanelContainer
var _end_title: Label
var _end_desc: Label
var _next_mission_btn: Button

func _ready() -> void:
	_build_ui()
	_apply_safe_area()
	EventBus.turn_started.connect(_on_turn_started)
	EventBus.status_message.connect(_on_status_message)
	EventBus.battle_ended.connect(_on_battle_ended)

func _apply_safe_area() -> void:
	var safe := DisplayServer.get_display_safe_area()
	var win_size := DisplayServer.window_get_size()
	if win_size.x <= 0 or win_size.y <= 0:
		return
	var left_pad := maxi(12, safe.position.x)
	var top_pad := maxi(10, safe.position.y)
	var right_pad := maxi(12, win_size.x - safe.end.x)
	var bottom_pad := maxi(10, win_size.y - safe.end.y)
	_safe_root.add_theme_constant_override("margin_left", left_pad)
	_safe_root.add_theme_constant_override("margin_top", top_pad)
	_safe_root.add_theme_constant_override("margin_right", right_pad)
	_safe_root.add_theme_constant_override("margin_bottom", bottom_pad)

func _make_panel_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb

func _make_btn(text: String, min_size: Vector2 = Vector2(78, 46), bg: Color = Color(0.16, 0.20, 0.22, 0.92)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override("font_size", 14)
	b.add_theme_stylebox_override("normal", _make_panel_style(bg, Color(0.42, 0.48, 0.45, 0.85)))
	b.add_theme_stylebox_override("hover", _make_panel_style(bg.lightened(0.12), Color(0.85, 0.78, 0.45)))
	b.add_theme_stylebox_override("pressed", _make_panel_style(bg.darkened(0.15), Color(0.95, 0.82, 0.32)))
	b.add_theme_stylebox_override("disabled", _make_panel_style(Color(0.10, 0.12, 0.13, 0.65), Color(0.25, 0.28, 0.28, 0.5)))
	return b

func _build_ui() -> void:
	_safe_root = MarginContainer.new()
	_safe_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_safe_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_safe_root)

	var main_vbox := VBoxContainer.new()
	main_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	main_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_safe_root.add_child(main_vbox)

	# TOP BAR
	var top_hbox := HBoxContainer.new()
	top_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_hbox.add_theme_constant_override("separation", 10)
	main_vbox.add_child(top_hbox)

	var turn_panel := PanelContainer.new()
	turn_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.09, 0.12, 0.11, 0.90), Color(0.55, 0.60, 0.42)))
	top_hbox.add_child(turn_panel)

	_turn_label = Label.new()
	_turn_label.text = "TURN 1 | ALLIED"
	_turn_label.add_theme_font_size_override("font_size", 15)
	_turn_label.add_theme_color_override("font_color", Color(0.94, 0.86, 0.50))
	turn_panel.add_child(_turn_label)

	_squad_box = HBoxContainer.new()
	_squad_box.add_theme_constant_override("separation", 6)
	_squad_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hbox.add_child(_squad_box)

	var reset_btn := _make_btn("RESET", Vector2(76, 46), Color(0.24, 0.16, 0.16, 0.90))
	reset_btn.pressed.connect(func(): restart_requested.emit())
	top_hbox.add_child(reset_btn)

	var menu_btn := _make_btn("MENU", Vector2(72, 46), Color(0.16, 0.18, 0.22, 0.90))
	menu_btn.pressed.connect(func(): main_menu_requested.emit())
	top_hbox.add_child(menu_btn)

	_end_turn_btn = _make_btn("END TURN", Vector2(110, 46), Color(0.22, 0.34, 0.20, 0.95))
	_end_turn_btn.pressed.connect(func(): end_turn_requested.emit())
	top_hbox.add_child(_end_turn_btn)

	# STATUS BANNER
	var status_wrap := CenterContainer.new()
	status_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_vbox.add_child(status_wrap)

	_status_label = Label.new()
	_status_label.text = "Tap a soldier or tile to plan your move"
	_status_label.add_theme_font_size_override("font_size", 14)
	_status_label.add_theme_color_override("font_color", Color(0.92, 0.95, 0.90))
	status_wrap.add_child(_status_label)

	# SPACER
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_vbox.add_child(spacer)

	# CONFIRM ACTION PANEL (above bottom bar)
	var confirm_wrap := CenterContainer.new()
	confirm_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_vbox.add_child(confirm_wrap)

	_confirm_panel = PanelContainer.new()
	_confirm_panel.visible = false
	_confirm_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.08, 0.11, 0.12, 0.95), Color(0.92, 0.78, 0.32)))
	confirm_wrap.add_child(_confirm_panel)

	var confirm_hbox := HBoxContainer.new()
	confirm_hbox.add_theme_constant_override("separation", 12)
	_confirm_panel.add_child(confirm_hbox)

	_confirm_label = Label.new()
	_confirm_label.add_theme_font_size_override("font_size", 15)
	_confirm_label.add_theme_color_override("font_color", Color.WHITE)
	confirm_hbox.add_child(_confirm_label)

	_confirm_btn = _make_btn("CONFIRM", Vector2(106, 46), Color(0.18, 0.48, 0.24, 0.96))
	_confirm_btn.pressed.connect(func(): confirm_action_requested.emit())
	confirm_hbox.add_child(_confirm_btn)

	var cancel_btn := _make_btn("CANCEL", Vector2(88, 46), Color(0.42, 0.18, 0.18, 0.94))
	cancel_btn.pressed.connect(func(): cancel_action_requested.emit())
	confirm_hbox.add_child(cancel_btn)

	# BOTTOM BAR
	var bottom_panel := PanelContainer.new()
	bottom_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.08, 0.10, 0.11, 0.92), Color(0.36, 0.42, 0.38)))
	main_vbox.add_child(bottom_panel)

	var bottom_hbox := HBoxContainer.new()
	bottom_hbox.add_theme_constant_override("separation", 12)
	bottom_panel.add_child(bottom_hbox)

	_unit_info_label = Label.new()
	_unit_info_label.custom_minimum_size = Vector2(215, 0)
	_unit_info_label.text = "No Soldier Selected"
	_unit_info_label.add_theme_font_size_override("font_size", 13)
	_unit_info_label.add_theme_color_override("font_color", Color(0.90, 0.94, 0.88))
	bottom_hbox.add_child(_unit_info_label)

	# Stance column
	var stance_box := HBoxContainer.new()
	stance_box.add_theme_constant_override("separation", 4)
	bottom_hbox.add_child(stance_box)

	var stances := [
		[GameState.Stance.STANDING, "Stand"],
		[GameState.Stance.CROUCHING, "Crouch"],
		[GameState.Stance.PRONE, "Prone"]
	]
	for s_info in stances:
		var s_id: int = s_info[0]
		var btn := _make_btn(s_info[1], Vector2(68, 46), Color(0.15, 0.18, 0.20, 0.92))
		btn.pressed.connect(func(): stance_requested.emit(s_id))
		stance_box.add_child(btn)
		_stance_buttons[s_id] = btn

	# Action buttons scroll/hbox
	var act_scroll := ScrollContainer.new()
	act_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	act_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	act_scroll.custom_minimum_size = Vector2(0, 50)
	bottom_hbox.add_child(act_scroll)

	var act_box := HBoxContainer.new()
	act_box.add_theme_constant_override("separation", 6)
	act_scroll.add_child(act_box)

	var modes := [
		[GameState.ActionMode.MOVE, "Move"],
		[GameState.ActionMode.SNAP_SHOT, "Snap"],
		[GameState.ActionMode.AIMED_SHOT, "Aim"],
		[GameState.ActionMode.SUPPRESS, "Suppress"],
		[GameState.ActionMode.SKILL, "Skill"],
		[GameState.ActionMode.FRAG_GRENADE, "Frag"],
		[GameState.ActionMode.SMOKE_GRENADE, "Smoke"],
		[GameState.ActionMode.ROTATE, "Face"]
	]
	for m_info in modes:
		var m_id: int = m_info[0]
		var btn := _make_btn(m_info[1], Vector2(82, 46))
		btn.pressed.connect(func(): mode_requested.emit(m_id))
		act_box.add_child(btn)
		_mode_buttons[m_id] = btn

	_overwatch_btn = _make_btn("Overwatch", Vector2(96, 46), Color(0.14, 0.28, 0.34, 0.94))
	_overwatch_btn.pressed.connect(func(): overwatch_requested.emit())
	act_box.add_child(_overwatch_btn)

	_swap_weapon_btn = _make_btn("Swap", Vector2(138, 46), Color(0.24, 0.22, 0.14, 0.94))
	_swap_weapon_btn.visible = false
	_swap_weapon_btn.pressed.connect(func(): swap_weapon_requested.emit())
	act_box.add_child(_swap_weapon_btn)

	# END BATTLE MODAL
	_end_modal = PanelContainer.new()
	_end_modal.visible = false
	_end_modal.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_end_modal.custom_minimum_size = Vector2(360, 190)
	_end_modal.add_theme_stylebox_override("panel", _make_panel_style(Color(0.08, 0.10, 0.11, 0.97), Color(0.95, 0.80, 0.32)))
	add_child(_end_modal)

	var end_v := VBoxContainer.new()
	end_v.alignment = BoxContainer.ALIGNMENT_CENTER
	end_v.add_theme_constant_override("separation", 12)
	_end_modal.add_child(end_v)

	_end_title = Label.new()
	_end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_title.add_theme_font_size_override("font_size", 24)
	end_v.add_child(_end_title)

	_end_desc = Label.new()
	_end_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_desc.add_theme_font_size_override("font_size", 15)
	end_v.add_child(_end_desc)

	var end_btns := HBoxContainer.new()
	end_btns.alignment = BoxContainer.ALIGNMENT_CENTER
	end_btns.add_theme_constant_override("separation", 10)
	end_v.add_child(end_btns)

	_next_mission_btn = _make_btn("NEXT MISSION", Vector2(160, 48), Color(0.22, 0.48, 0.26, 0.98))
	_next_mission_btn.visible = false
	_next_mission_btn.pressed.connect(func(): next_mission_requested.emit())
	end_btns.add_child(_next_mission_btn)

	var play_again := _make_btn("PLAY AGAIN", Vector2(130, 48), Color(0.20, 0.32, 0.24, 0.96))
	play_again.pressed.connect(func(): restart_requested.emit())
	end_btns.add_child(play_again)

	var end_menu := _make_btn("MAIN MENU", Vector2(120, 48), Color(0.18, 0.20, 0.24, 0.96))
	end_menu.pressed.connect(func(): main_menu_requested.emit())
	end_btns.add_child(end_menu)

func _u_tag(u: Node) -> String:
	return u.profile.short_tag if u.get("profile") != null else str(u.get("short_tag"))

func _u_name(u: Node) -> String:
	return u.profile.unit_name if u.get("profile") != null else str(u.get("unit_name"))

func _u_role(u: Node) -> String:
	return u.profile.role_name if u.get("profile") != null else str(u.get("role_name"))

func _u_weapon(u: Node) -> WeaponData:
	return u.profile.weapon if u.get("profile") != null else u.get("weapon")

func rebuild_squad_bar(allies: Array) -> void:
	for child in _squad_box.get_children():
		child.queue_free()
	_squad_buttons.clear()

	for u in allies:
		var btn := _make_btn("", Vector2(128, 46), Color(0.14, 0.19, 0.15, 0.92))
		btn.pressed.connect(func(): squad_unit_clicked.emit(u))
		_squad_box.add_child(btn)
		_squad_buttons[u] = btn
	refresh_squad_bar(null)

func refresh_squad_bar(selected: Node) -> void:
	for u: Node in _squad_buttons.keys():
		var btn: Button = _squad_buttons[u]
		if not u.is_alive():
			btn.text = "%s\nKIA" % _u_tag(u)
			btn.disabled = true
			continue
		btn.disabled = false
		var badge := " [OW]" if u.overwatch_ap > 0 else (" [SUP]" if u.suppressed else "")
		btn.text = "%s%s\nHP:%d AP:%d" % [_u_tag(u), badge, u.hp, u.ap]
		var border := Color(0.98, 0.84, 0.32) if u == selected else Color(0.40, 0.50, 0.40)
		var bg := Color(0.20, 0.28, 0.20, 0.95) if u == selected else Color(0.13, 0.17, 0.14, 0.90)
		btn.add_theme_stylebox_override("normal", _make_panel_style(bg, border))

func update_unit_controls(unit: Node, active_mode: int, is_player_turn: bool) -> void:
	_end_turn_btn.disabled = not is_player_turn or GameState.is_busy
	refresh_squad_bar(unit)

	if unit == null or not unit.is_alive():
		_unit_info_label.text = "Select an Allied Soldier"
		for btn: Button in _stance_buttons.values():
			btn.disabled = true
		for btn: Button in _mode_buttons.values():
			btn.disabled = true
		_overwatch_btn.disabled = true
		_swap_weapon_btn.disabled = true
		return

	var w: WeaponData = _u_weapon(unit)
	var stance_name := "Standing" if unit.stance == GameState.Stance.STANDING else ("Crouched" if unit.stance == GameState.Stance.CROUCHING else "Prone")
	_unit_info_label.text = "%s (%s)\n%s | HP %d/%d | AP %d/%d\nStance: %s" % [
		_u_name(unit),
		_u_role(unit),
		w.display_name,
		unit.hp, unit.max_hp,
		unit.ap, unit.max_ap,
		stance_name
	]

	var can_act := is_player_turn and not GameState.is_busy
	for s_id: int in _stance_buttons.keys():
		var btn: Button = _stance_buttons[s_id]
		if unit.get("profile") == null and s_id == GameState.Stance.PRONE:
			btn.visible = false
		else:
			btn.visible = true
		btn.disabled = not can_act or (unit.stance != s_id and unit.ap < 1)
		var border := Color(0.95, 0.82, 0.32) if unit.stance == s_id else Color(0.42, 0.48, 0.45)
		btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.15, 0.18, 0.20, 0.92), border))

	_mode_buttons[GameState.ActionMode.MOVE].disabled = not can_act or unit.ap < 1
	_mode_buttons[GameState.ActionMode.SNAP_SHOT].disabled = not can_act or unit.ap < w.snap_ap
	_mode_buttons[GameState.ActionMode.SNAP_SHOT].text = "Snap (%d)" % w.snap_ap
	_mode_buttons[GameState.ActionMode.AIMED_SHOT].disabled = not can_act or unit.ap < w.aimed_ap
	_mode_buttons[GameState.ActionMode.AIMED_SHOT].text = "Aim (%d)" % w.aimed_ap
	_mode_buttons[GameState.ActionMode.SUPPRESS].visible = w.can_suppress
	_mode_buttons[GameState.ActionMode.SUPPRESS].disabled = not can_act or not w.can_suppress or unit.ap < w.suppress_ap
	_mode_buttons[GameState.ActionMode.SUPPRESS].text = "Supp (%d)" % w.suppress_ap

	var skill_btn: Button = _mode_buttons[GameState.ActionMode.SKILL]
	var sid_val: Variant = unit.get("skill_id")
	var has_skill := sid_val != null and str(sid_val) != ""
	skill_btn.visible = has_skill
	if has_skill:
		var sname := str(unit.get("skill_name"))
		var sap := int(unit.get("skill_ap"))
		var scharges := int(unit.get("skill_charges"))
		var scd := int(unit.get("skill_cooldown_left"))
		if scd > 0:
			skill_btn.text = "%s (CD %d)" % [sname, scd]
			skill_btn.disabled = true
		elif scharges > 0:
			skill_btn.text = "%s x%d (%d)" % [sname, scharges, sap]
			skill_btn.disabled = not can_act or not unit.can_use_skill()
		elif scharges == 0:
			skill_btn.text = "%s x0" % sname
			skill_btn.disabled = true
		else:
			skill_btn.text = "%s (%d)" % [sname, sap]
			skill_btn.disabled = not can_act or not unit.can_use_skill()
		skill_btn.custom_minimum_size.x = 122
	_mode_buttons[GameState.ActionMode.FRAG_GRENADE].disabled = not can_act or unit.frag_grenades <= 0 or unit.ap < 4
	_mode_buttons[GameState.ActionMode.FRAG_GRENADE].text = "Frag x%d" % unit.frag_grenades
	_mode_buttons[GameState.ActionMode.SMOKE_GRENADE].disabled = not can_act or unit.smoke_grenades <= 0 or unit.ap < 3
	_mode_buttons[GameState.ActionMode.SMOKE_GRENADE].text = "Smoke x%d" % unit.smoke_grenades
	_mode_buttons[GameState.ActionMode.ROTATE].disabled = not can_act

	for m_id: int in _mode_buttons.keys():
		var btn: Button = _mode_buttons[m_id]
		var border := Color(0.98, 0.84, 0.32) if active_mode == m_id else Color(0.42, 0.48, 0.45)
		btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.16, 0.20, 0.22, 0.92), border))

	_overwatch_btn.disabled = not can_act or unit.ap < 3
	_overwatch_btn.text = "Overwatch (%d)" % maxi(3, unit.ap)

	var has_alt := unit.has_method("get_inactive_weapon") and unit.get_inactive_weapon() != null
	_swap_weapon_btn.visible = has_alt
	if has_alt:
		var alt_w: WeaponData = unit.get_inactive_weapon()
		_swap_weapon_btn.text = "Swap: %s" % alt_w.display_name
		_swap_weapon_btn.disabled = not can_act

func show_confirm(text: String, btn_label: String = "CONFIRM") -> void:
	_confirm_label.text = text
	_confirm_btn.text = btn_label
	_confirm_panel.visible = true

func hide_confirm() -> void:
	_confirm_panel.visible = false

func _on_turn_started(team: int, turn_number: int) -> void:
	if team == GameState.Team.ALLY:
		_turn_label.text = "TURN %d | ALLIED" % turn_number
		_turn_label.add_theme_color_override("font_color", Color(0.94, 0.86, 0.50))
	else:
		_turn_label.text = "TURN %d | ENEMY" % turn_number
		_turn_label.add_theme_color_override("font_color", Color(0.96, 0.42, 0.38))

func _on_status_message(text: String) -> void:
	_status_label.text = text

func _on_battle_ended(victory: bool) -> void:
	_end_modal.visible = true
	if victory:
		var mid := CampaignManager.active_mission_id
		var has_next := mid < CampaignManager.MAX_MISSIONS
		_next_mission_btn.visible = has_next
		if has_next:
			_end_title.text = "MISI %d BERHASIL" % mid
			_end_desc.text = "Sektor diamankan dalam %d giliran! Lanjut ke Misi %d?" % [GameState.current_turn, mid + 1]
		else:
			_end_title.text = "KAMPANYE TAMAT!"
			_end_desc.text = "Seluruh 8 misi diselesaikan dalam %d giliran pada misi terakhir!" % GameState.current_turn
		_end_title.add_theme_color_override("font_color", Color(0.42, 0.92, 0.50))
	else:
		_next_mission_btn.visible = false
		_end_title.text = "SQUAD WIPED OUT"
		_end_title.add_theme_color_override("font_color", Color(0.95, 0.34, 0.30))
		_end_desc.text = "All allied soldiers were lost."
