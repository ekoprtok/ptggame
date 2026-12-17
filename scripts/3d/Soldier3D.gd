extends Node3D

const ANIM_LIB: AnimationLibrary = preload("res://assets/models/characters/soldier_anim_lib.res")
const SCENE_BACKPACK: PackedScene = preload("res://scenes/props/MilitaryBackpack.tscn")
const SCENE_RIFLE: PackedScene = preload("res://scenes/props/WeaponRifle.tscn")
const SCENE_SMG: PackedScene = preload("res://scenes/props/WeaponSMG.tscn")
const SCENE_SNIPER: PackedScene = preload("res://scenes/props/WeaponSniper.tscn")
const SCENE_MG: PackedScene = preload("res://scenes/props/WeaponMG.tscn")
const SCENE_PISTOL: PackedScene = preload("res://scenes/props/WeaponPistol.tscn")
const SCENE_CARBINE: PackedScene = preload("res://scenes/props/WeaponCarbine.tscn")

@export_enum("Idle", "Walk") var initial_anim: String = "Idle"
@export var uniform_color: Color = Color(0.30, 0.36, 0.21)
@export var helmet_accent: Color = Color(0.24, 0.30, 0.17)
@export var webbing_color: Color = Color(0.34, 0.28, 0.19)
@export var boots_color: Color = Color(0.23, 0.15, 0.10)
@export var patrol_offset: Vector3 = Vector3.ZERO
@export var walk_speed: float = 3.2

# Tactical state
var team: int = GameState.Team.ALLY
var unit_name: String = "Soldier"
var role_name: String = "Rifleman"
var short_tag: String = "RFL"
var weapon_id: String = "rifle"
var weapon: WeaponData
var primary_weapon_id: String = "rifle"
var secondary_weapon_id: String = ""
var primary_weapon: WeaponData
var secondary_weapon: WeaponData
var active_weapon_slot: int = 0
var hp: int = 100
var max_hp: int = 100
var ap: int = 10
var max_ap: int = 10
var stance: int = GameState.Stance.STANDING
var grid_cell: Vector2i = Vector2i.ZERO
var facing: Vector2i = Vector2i(0, -1)
var sight_range: int = 12
var overwatch_ap: int = 0
var suppressed: bool = false
var frag_grenades: int = 1
var smoke_grenades: int = 0
var is_selected: bool = false
var is_spotted: bool = true

# Skill state
var soldier_id: String = ""
var skill_id: String = ""
var skill_name: String = ""
var skill_ap: int = 3
var skill_charges: int = -1
var skill_max_charges: int = -1
var skill_cooldown: int = 0
var skill_cooldown_left: int = 0
var skill_target_type: String = ""
var skill_range: float = 4.0
var skill_desc: String = ""

var _anim_player: AnimationPlayer
var _skeleton: Skeleton3D
var _ring_mesh: MeshInstance3D
var _status_label: Label3D
var _muzzle_light: OmniLight3D
var _weapon_mount: BoneAttachment3D
var _backpack_mount: BoneAttachment3D
var _flash_timer: float = 0.0

func _ready() -> void:
	_setup_character_rig()
	_apply_uniform_colors(self)
	_ensure_tactical_visuals()
	_play_stance_idle()

func _setup_character_rig() -> void:
	var char_root := get_node_or_null("CharacterModel")
	if char_root == null:
		char_root = self
	_skeleton = _find_skeleton(char_root)
	_anim_player = _find_anim_player(char_root)
	if _anim_player == null:
		_anim_player = AnimationPlayer.new()
		_anim_player.name = "SoldierAnimPlayer"
		char_root.add_child(_anim_player)
		_anim_player.root_node = NodePath("..")
	if not _anim_player.has_animation_library(""):
		_anim_player.add_animation_library("", ANIM_LIB)
	elif not _anim_player.has_animation("Idle"):
		_anim_player.remove_animation_library("")
		_anim_player.add_animation_library("", ANIM_LIB)

func setup_tactical(
	p_team: int, p_name: String, p_role: String, p_tag: String,
	p_weapon_id: String, p_hp: int, p_ap: int, p_sight: int, p_frags: int,
	cell: Vector2i, p_smokes: int = -1
) -> void:
	team = p_team
	unit_name = p_name
	role_name = p_role
	short_tag = p_tag
	weapon_id = p_weapon_id
	weapon = WeaponData.create_weapon(p_weapon_id)
	primary_weapon_id = p_weapon_id
	primary_weapon = weapon
	secondary_weapon_id = ""
	secondary_weapon = null
	active_weapon_slot = 0
	max_hp = p_hp
	hp = p_hp
	max_ap = p_ap
	ap = p_ap
	sight_range = p_sight
	frag_grenades = p_frags
	smoke_grenades = p_smokes if p_smokes >= 0 else (1 if p_tag in ["LDR", "SNP"] else 0)
	grid_cell = cell
	stance = GameState.Stance.STANDING
	overwatch_ap = 0
	suppressed = false

	if team == GameState.Team.ALLY:
		uniform_color = Color(0.31, 0.37, 0.21)
		helmet_accent = Color(0.24, 0.30, 0.16)
		webbing_color = Color(0.38, 0.32, 0.21)
		boots_color = Color(0.24, 0.16, 0.10)
	else:
		uniform_color = Color(0.31, 0.34, 0.32)
		helmet_accent = Color(0.18, 0.20, 0.21)
		webbing_color = Color(0.14, 0.15, 0.16)
		boots_color = Color(0.11, 0.12, 0.13)

	_apply_uniform_colors(self)
	_attach_equipment(p_weapon_id)
	_play_stance_idle()
	_refresh_visuals()

func _attach_equipment(p_weapon_id: String) -> void:
	if _skeleton == null:
		return

	if _weapon_mount == null:
		_weapon_mount = BoneAttachment3D.new()
		_weapon_mount.name = "WeaponMount"
		_weapon_mount.bone_name = "RightHand"
		_skeleton.add_child(_weapon_mount)
	for c in _weapon_mount.get_children():
		c.queue_free()

	var weapon_scene: PackedScene = SCENE_RIFLE
	var w_offset := Vector3(0.01, -0.02, 0.02)
	if p_weapon_id in ["smg", "mp40"]:
		weapon_scene = SCENE_SMG
		w_offset = Vector3(0.01, -0.01, 0.02)
	elif p_weapon_id in ["sniper"]:
		weapon_scene = SCENE_SNIPER
		w_offset = Vector3(0.01, -0.01, 0.02)
	elif p_weapon_id in ["mg", "mg42"]:
		weapon_scene = SCENE_MG
		w_offset = Vector3(0.01, -0.01, 0.02)
	elif p_weapon_id in ["pistol"]:
		weapon_scene = SCENE_PISTOL
		w_offset = Vector3(0.01, 0.0, 0.01)
	elif p_weapon_id in ["carbine", "shotgun"]:
		weapon_scene = SCENE_CARBINE
		w_offset = Vector3(0.01, -0.01, 0.02)

	var weapon_inst := weapon_scene.instantiate() as Node3D
	# Calibrated against RightHand pose in Idle so barrel (+X) points forward low-ready (+Z, slight +Y)
	# Idle RH basis: bx=(0.116, 0.692, 0.712), by=(-0.205, -0.685, 0.699), bz=(0.972, -0.227, 0.062)
	var rh_basis := Basis(
		Vector3(0.116362, 0.692293, 0.712173),
		Vector3(-0.204825, -0.684905, 0.699251),
		Vector3(0.971857, -0.227237, 0.062102)
	).orthonormalized()
	var target_wx := Vector3(0.10, 0.18, 0.98).normalized()
	var target_wy := Vector3(0.0, 1.0, 0.0)
	var target_wz := target_wx.cross(target_wy).normalized()
	target_wy = target_wz.cross(target_wx).normalized()
	var local_b := rh_basis.inverse() * Basis(target_wx, target_wy, target_wz)
	weapon_inst.transform = Transform3D(local_b.orthonormalized(), w_offset)
	_style_weapon_materials(weapon_inst, p_weapon_id)
	_weapon_mount.add_child(weapon_inst)

	if _backpack_mount == null:
		_backpack_mount = BoneAttachment3D.new()
		_backpack_mount.name = "BackpackMount"
		_backpack_mount.bone_name = "UpperChest" if _skeleton.find_bone("UpperChest") >= 0 else "Chest"
		_skeleton.add_child(_backpack_mount)
	for c in _backpack_mount.get_children():
		c.queue_free()

	var pack := SCENE_BACKPACK.instantiate() as Node3D
	pack.transform = Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.05, -0.22))
	_style_backpack_materials(pack)
	_backpack_mount.add_child(pack)

func _style_weapon_materials(n: Node, p_weapon_id: String) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh != null:
			var is_wood_stock := p_weapon_id in ["smg", "sniper", "rifle", "kar98"]
			for s in range(mi.mesh.get_surface_count()):
				var orig := mi.mesh.surface_get_material(s)
				var mname := orig.resource_name if orig != null else ""
				var mat := StandardMaterial3D.new()
				if "Wood" in mname or "Green_Sniper" in mname:
					mat.albedo_color = Color(0.42, 0.25, 0.14)
					mat.roughness = 0.74
				elif mname == "Main" or mname == "MainLight":
					mat.albedo_color = Color(0.38, 0.24, 0.14) if is_wood_stock else Color(0.24, 0.27, 0.29)
					mat.roughness = 0.70 if is_wood_stock else 0.48
					mat.metallic = 0.08 if is_wood_stock else 0.55
				elif mname == "White" or "LightMetal" in mname or "Silver" in mname:
					mat.albedo_color = Color(0.48, 0.51, 0.55)
					mat.metallic = 0.68
					mat.roughness = 0.36
				elif mname == "Grey" or mname == "Metal" or mname == "DarkMetal" or mname == "MainDark":
					mat.albedo_color = Color(0.26, 0.29, 0.32)
					mat.metallic = 0.62
					mat.roughness = 0.42
				else:
					mat.albedo_color = Color(0.15, 0.17, 0.19)
					mat.metallic = 0.45
					mat.roughness = 0.50
				mi.set_surface_override_material(s, mat)
	for c in n.get_children():
		_style_weapon_materials(c, p_weapon_id)

func _style_backpack_materials(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var orig := mi.mesh.surface_get_material(s)
				var mname := orig.resource_name if orig != null else ""
				var mat := StandardMaterial3D.new()
				mat.roughness = 0.88
				if mname == "Brown":
					mat.albedo_color = webbing_color
				elif mname == "Gold":
					mat.albedo_color = Color(0.55, 0.45, 0.22)
					mat.metallic = 0.45
					mat.roughness = 0.45
				else:
					mat.albedo_color = uniform_color.darkened(0.12)
				mi.set_surface_override_material(s, mat)
	for c in n.get_children():
		_style_backpack_materials(c)

func _ensure_tactical_visuals() -> void:
	if _ring_mesh == null:
		_ring_mesh = MeshInstance3D.new()
		_ring_mesh.name = "TeamRing"
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var segs := 28
		var r_in := 0.58
		var r_out := 0.72
		for i in range(segs):
			var a0 := float(i) / float(segs) * TAU
			var a1 := float(i + 1) / float(segs) * TAU
			var p0 := Vector3(cos(a0) * r_in, 0.06, sin(a0) * r_in)
			var p1 := Vector3(cos(a0) * r_out, 0.06, sin(a0) * r_out)
			var p2 := Vector3(cos(a1) * r_out, 0.06, sin(a1) * r_out)
			var p3 := Vector3(cos(a1) * r_in, 0.06, sin(a1) * r_in)
			for v in [p0, p1, p2, p0, p2, p3]:
				st.set_normal(Vector3.UP)
				st.add_vertex(v)
		_ring_mesh.mesh = st.commit()
		var rmat := StandardMaterial3D.new()
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.albedo_color = Color(0.95, 0.82, 0.30)
		_ring_mesh.material_override = rmat
		add_child(_ring_mesh)

	if _status_label == null:
		_status_label = Label3D.new()
		_status_label.position = Vector3(0.0, 2.70, 0.0)
		_status_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_status_label.font_size = 34
		_status_label.pixel_size = 0.010
		_status_label.outline_size = 6
		_status_label.outline_modulate = Color(0.05, 0.06, 0.06)
		add_child(_status_label)

	if _muzzle_light == null:
		_muzzle_light = OmniLight3D.new()
		_muzzle_light.position = Vector3(0.0, 1.38, 0.85)
		_muzzle_light.light_color = Color(1.0, 0.78, 0.35)
		_muzzle_light.light_energy = 0.0
		_muzzle_light.omni_range = 6.5
		add_child(_muzzle_light)

func _process(delta: float) -> void:
	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)
		if _muzzle_light != null:
			_muzzle_light.light_energy = (_flash_timer / 0.14) * 3.5

func is_alive() -> bool:
	return hp > 0

func get_effective_sight_range() -> int:
	return sight_range + (1 if stance == GameState.Stance.STANDING else 0)

func configure_secondary_weapon(p_sec_id: String) -> void:
	if p_sec_id.is_empty():
		return
	secondary_weapon_id = p_sec_id
	secondary_weapon = WeaponData.create_weapon(p_sec_id)

func swap_weapon() -> WeaponData:
	if secondary_weapon == null:
		return weapon
	active_weapon_slot = 1 - active_weapon_slot
	if active_weapon_slot == 1:
		weapon_id = secondary_weapon_id
		weapon = secondary_weapon
	else:
		weapon_id = primary_weapon_id
		weapon = primary_weapon
	_attach_equipment(weapon_id)
	_play_stance_idle()
	_refresh_visuals()
	return weapon

func get_inactive_weapon() -> WeaponData:
	if secondary_weapon == null:
		return null
	return secondary_weapon if active_weapon_slot == 0 else primary_weapon

func configure_skill(spec: Dictionary) -> void:
	soldier_id = str(spec.get("id", ""))
	skill_id = str(spec.get("skill_id", ""))
	skill_name = str(spec.get("skill_name", ""))
	skill_ap = int(spec.get("skill_ap", 3))
	skill_charges = int(spec.get("skill_charges", -1))
	skill_max_charges = skill_charges
	skill_cooldown = int(spec.get("skill_cooldown", 0))
	skill_cooldown_left = 0
	skill_target_type = str(spec.get("skill_target", ""))
	skill_range = float(spec.get("skill_range", 4.0))
	skill_desc = str(spec.get("skill_desc", ""))

func can_use_skill() -> bool:
	if skill_id.is_empty() or not is_alive() or ap < skill_ap:
		return false
	if skill_cooldown_left > 0:
		return false
	if skill_charges == 0:
		return false
	if skill_id == "frag_barrage" and frag_grenades <= 0:
		return false
	return true

func consume_skill() -> void:
	if skill_charges > 0:
		skill_charges = maxi(0, skill_charges - 1)
	if skill_cooldown > 0:
		skill_cooldown_left = skill_cooldown
	_refresh_visuals()

func apply_heal(amount: int) -> int:
	if not is_alive():
		return 0
	var old_hp := hp
	hp = mini(max_hp, hp + amount)
	suppressed = false
	_refresh_visuals()
	return hp - old_hp

func begin_turn() -> void:
	if not is_alive():
		return
	overwatch_ap = 0
	ap = max_ap
	if suppressed:
		ap = maxi(3, max_ap - 4)
		suppressed = false
	if skill_cooldown_left > 0:
		skill_cooldown_left -= 1
	_play_stance_idle()
	_refresh_visuals()

func spend_ap(amount: int) -> void:
	ap = maxi(0, ap - amount)
	_refresh_visuals()

func set_stance(new_stance: int) -> void:
	stance = new_stance
	_play_stance_idle()
	_refresh_visuals()

func set_facing_toward(target_cell: Vector2i) -> void:
	var d := target_cell - grid_cell
	if d != Vector2i.ZERO:
		facing = Vector2i(signi(d.x), signi(d.y))
		rotation.y = atan2(float(d.x), float(d.y))

func activate_overwatch() -> bool:
	if ap < 3:
		return false
	overwatch_ap = ap
	ap = 0
	_play_stance_idle()
	_refresh_visuals()
	return true

func apply_damage(amount: int, suppress_hit: bool = false) -> void:
	if not is_alive():
		return
	hp = maxi(0, hp - amount)
	if suppress_hit and is_alive():
		suppressed = true
	if hp <= 0:
		overwatch_ap = 0
		ap = 0
		_play_once("Death01", false)
		if _ring_mesh != null:
			_ring_mesh.visible = false
		if _status_label != null:
			_status_label.visible = false
	else:
		_play_once("Hit_Chest", true)
	_refresh_visuals()

func trigger_muzzle_flash(target_world: Vector3) -> void:
	var diff := target_world - global_position
	if Vector2(diff.x, diff.z).length() > 0.05:
		rotation.y = atan2(diff.x, diff.z)
	_flash_timer = 0.14
	if _muzzle_light != null:
		_muzzle_light.light_energy = 3.5
	_play_once("Pistol_Shoot", true)

func play_walk_anim() -> void:
	var anim := "Crouch_Fwd" if stance == GameState.Stance.CROUCHING else "Walk"
	_play_loop(anim)

func play_idle_anim() -> void:
	_play_stance_idle()

func _play_stance_idle() -> void:
	if not is_alive():
		return
	var anim := "Crouch_Idle" if stance == GameState.Stance.CROUCHING else "Idle"
	_play_loop(anim)

func _play_loop(anim_name: String) -> void:
	if _anim_player == null or not _anim_player.has_animation(anim_name):
		return
	var a := _anim_player.get_animation(anim_name)
	if a != null:
		a.loop_mode = Animation.LOOP_LINEAR
	if _anim_player.current_animation != anim_name:
		_anim_player.play(anim_name, 0.12)

func _play_once(anim_name: String, return_to_idle: bool) -> void:
	if _anim_player == null or not _anim_player.has_animation(anim_name):
		return
	var a := _anim_player.get_animation(anim_name)
	if a != null:
		a.loop_mode = Animation.LOOP_NONE
	_anim_player.play(anim_name, 0.08)
	if return_to_idle:
		await _anim_player.animation_finished
		if is_alive():
			_play_stance_idle()

func set_selected_state(selected: bool) -> void:
	is_selected = selected
	_refresh_visuals()

func set_spotted_state(spotted: bool) -> void:
	is_spotted = spotted
	visible = true
	_refresh_visuals()

func _refresh_visuals() -> void:
	if _ring_mesh != null and _ring_mesh.material_override is StandardMaterial3D:
		_ring_mesh.visible = is_alive()
		var mat := _ring_mesh.material_override as StandardMaterial3D
		if is_selected:
			mat.albedo_color = Color(0.98, 0.85, 0.25)
			_ring_mesh.scale = Vector3(1.18, 1.0, 1.18)
		elif team == GameState.Team.ALLY:
			mat.albedo_color = Color(0.28, 0.85, 0.95) if overwatch_ap > 0 else Color(0.32, 0.78, 0.42, 0.75)
			_ring_mesh.scale = Vector3.ONE
		else:
			mat.albedo_color = Color(0.96, 0.28, 0.24, 0.92) if is_spotted else Color(0.82, 0.34, 0.30, 0.45)
			_ring_mesh.scale = Vector3.ONE

	if _status_label != null:
		if not is_alive():
			_status_label.visible = false
		else:
			_status_label.visible = true
			var ow_tag := " [OW]" if overwatch_ap > 0 else (" [SUP]" if suppressed else "")
			_status_label.text = "%s%s\nHP %d" % [short_tag, ow_tag, hp]
			if team == GameState.Team.ALLY:
				_status_label.modulate = Color(0.75, 0.98, 0.75)
			else:
				_status_label.modulate = Color(1.0, 0.56, 0.52) if is_spotted else Color(0.85, 0.55, 0.55, 0.72)

func _find_anim_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n as AnimationPlayer
	for c in n.get_children():
		var res := _find_anim_player(c)
		if res != null:
			return res
	return null

func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n as Skeleton3D
	for c in n.get_children():
		var res := _find_skeleton(c)
		if res != null:
			return res
	return null

func _apply_uniform_colors(n: Node) -> void:
	if (_weapon_mount != null and (n == _weapon_mount or _weapon_mount.is_ancestor_of(n))) or (_backpack_mount != null and (n == _backpack_mount or _backpack_mount.is_ancestor_of(n))):
		return
	if n is MeshInstance3D and n != _ring_mesh:
		var mi := n as MeshInstance3D
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var orig := mi.mesh.surface_get_material(s)
				if orig is StandardMaterial3D and (orig as StandardMaterial3D).albedo_texture != null:
					var tmat := (orig as StandardMaterial3D).duplicate() as StandardMaterial3D
					tmat.roughness = 0.85
					if mi.name.begins_with("Helmet"):
						tmat.albedo_color = Color(0.76, 0.88, 0.56) if team == GameState.Team.ALLY else Color(0.54, 0.60, 0.64)
						tmat.metallic = 0.12
						tmat.roughness = 0.65
					elif mi.name.begins_with("Torso") or mi.name.begins_with("Legs"):
						tmat.albedo_color = Color(0.84, 0.94, 0.66) if team == GameState.Team.ALLY else Color(0.70, 0.76, 0.74)
					elif mi.name.begins_with("Boots"):
						tmat.albedo_color = Color(1.0, 0.94, 0.88) if team == GameState.Team.ALLY else Color(0.78, 0.80, 0.82)
					else:
						tmat.albedo_color = Color.WHITE
					mi.set_surface_override_material(s, tmat)
					continue

				var mname := orig.resource_name if orig != null else ""
				var mat := StandardMaterial3D.new()
				if mname == "Skin":
					mat.albedo_color = Color(0.82, 0.68, 0.54)
					mat.roughness = 0.85
				elif mname == "Visor":
					mat.albedo_color = Color(0.10, 0.12, 0.13)
					mat.roughness = 0.35
					mat.metallic = 0.25
				elif mname == "Swat_Black":
					mat.albedo_color = boots_color if mi.name == "Swat_Feet" else webbing_color
					mat.roughness = 0.82
				elif mname == "Swat":
					mat.albedo_color = helmet_accent if mi.name == "Swat_Head" else uniform_color
					mat.roughness = 0.68 if mi.name == "Swat_Head" else 0.88
					mat.metallic = 0.12 if mi.name == "Swat_Head" else 0.0
				else:
					mat.albedo_color = uniform_color if s == 0 else helmet_accent
					mat.roughness = 0.85
				mi.set_surface_override_material(s, mat)
	for c in n.get_children():
		_apply_uniform_colors(c)
