extends Node

const DEFAULT_SAVE_PATH := "user://campaign_save.json"
const MAX_MISSIONS := 8
const MAX_SQUAD_SIZE := 4

var save_path: String = DEFAULT_SAVE_PATH
var highest_unlocked_mission: int = 1
var active_mission_id: int = 1
var completed_missions: Array[int] = []
var mission_best_turns: Dictionary = {}
var selected_squad_ids: Array[String] = []
var selected_secondaries: Dictionary = {} # soldier_id -> weapon_id
var has_active_save: bool = false

func _ready() -> void:
	selected_squad_ids = SoldierRoster.get_default_squad_ids()
	_reset_default_secondaries()
	load_campaign()

func _reset_default_secondaries() -> void:
	selected_secondaries.clear()
	for sp: Dictionary in SoldierRoster.get_all_soldiers():
		var opts: Array = sp.get("secondary_options", ["pistol"])
		selected_secondaries[str(sp["id"])] = str(opts[0])

func get_secondary_for(soldier_id: String) -> String:
	var sp := SoldierRoster.get_soldier_by_id(soldier_id)
	var opts: Array = sp.get("secondary_options", ["pistol"])
	var chosen := str(selected_secondaries.get(soldier_id, ""))
	if not chosen.is_empty() and opts.has(chosen):
		return chosen
	return str(opts[0]) if not opts.is_empty() else "pistol"

func set_secondary_for(soldier_id: String, weapon_id: String) -> void:
	var sp := SoldierRoster.get_soldier_by_id(soldier_id)
	var opts: Array = sp.get("secondary_options", [])
	if opts.has(weapon_id):
		selected_secondaries[soldier_id] = weapon_id
		has_active_save = true
		save_campaign()

func has_saved_campaign() -> bool:
	return has_active_save or FileAccess.file_exists(save_path)

func start_new_campaign() -> void:
	highest_unlocked_mission = 1
	active_mission_id = 1
	completed_missions.clear()
	mission_best_turns.clear()
	selected_squad_ids = SoldierRoster.get_default_squad_ids()
	_reset_default_secondaries()
	has_active_save = true
	save_campaign()

func select_mission(mission_id: int) -> void:
	active_mission_id = clampi(mission_id, 1, highest_unlocked_mission)
	has_active_save = true
	save_campaign()

func set_selected_squad(ids: Array) -> void:
	var valid: Array[String] = []
	for raw_id in ids:
		var id := str(raw_id)
		if not SoldierRoster.get_soldier_by_id(id).is_empty() and not valid.has(id):
			valid.append(id)
		if valid.size() >= MAX_SQUAD_SIZE:
			break
	if valid.is_empty():
		valid = SoldierRoster.get_default_squad_ids()
	selected_squad_ids = valid
	has_active_save = true
	save_campaign()

func is_mission_unlocked(mission_id: int) -> bool:
	return mission_id >= 1 and mission_id <= highest_unlocked_mission

func is_mission_completed(mission_id: int) -> bool:
	return completed_missions.has(mission_id)

func complete_active_mission(turns_taken: int) -> int:
	if not completed_missions.has(active_mission_id):
		completed_missions.append(active_mission_id)
	var key := str(active_mission_id)
	if not mission_best_turns.has(key) or turns_taken < int(mission_best_turns[key]):
		mission_best_turns[key] = turns_taken
	if active_mission_id >= highest_unlocked_mission and highest_unlocked_mission < MAX_MISSIONS:
		highest_unlocked_mission = active_mission_id + 1
	has_active_save = true
	save_campaign()
	return active_mission_id + 1 if active_mission_id < MAX_MISSIONS else 0

func advance_to_next_mission() -> bool:
	if active_mission_id >= MAX_MISSIONS:
		return false
	active_mission_id += 1
	if active_mission_id > highest_unlocked_mission:
		highest_unlocked_mission = active_mission_id
	save_campaign()
	return true

func save_campaign() -> void:
	var data := {
		"version": 1,
		"highest_unlocked_mission": highest_unlocked_mission,
		"active_mission_id": active_mission_id,
		"completed_missions": completed_missions,
		"mission_best_turns": mission_best_turns,
		"selected_squad_ids": selected_squad_ids,
		"selected_secondaries": selected_secondaries,
	}
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data, "\t"))
		f.close()
		has_active_save = true

func load_campaign() -> bool:
	if not FileAccess.file_exists(save_path):
		has_active_save = false
		return false
	var f := FileAccess.open(save_path, FileAccess.READ)
	if f == null:
		has_active_save = false
		return false
	var txt := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(txt)
	if not (parsed is Dictionary):
		has_active_save = false
		return false
	var d: Dictionary = parsed
	highest_unlocked_mission = clampi(int(d.get("highest_unlocked_mission", 1)), 1, MAX_MISSIONS)
	active_mission_id = clampi(int(d.get("active_mission_id", highest_unlocked_mission)), 1, MAX_MISSIONS)
	completed_missions.clear()
	for v in d.get("completed_missions", []):
		completed_missions.append(int(v))
	mission_best_turns = d.get("mission_best_turns", {})
	var loaded_squad: Array[String] = []
	for sid in d.get("selected_squad_ids", []):
		var s := str(sid)
		if not SoldierRoster.get_soldier_by_id(s).is_empty() and not loaded_squad.has(s):
			loaded_squad.append(s)
	selected_squad_ids = loaded_squad if not loaded_squad.is_empty() else SoldierRoster.get_default_squad_ids()
	_reset_default_secondaries()
	var loaded_sec: Variant = d.get("selected_secondaries", {})
	if loaded_sec is Dictionary:
		for k in (loaded_sec as Dictionary).keys():
			var sid := str(k)
			var wid := str((loaded_sec as Dictionary)[k])
			var sp := SoldierRoster.get_soldier_by_id(sid)
			var opts: Array = sp.get("secondary_options", [])
			if opts.has(wid):
				selected_secondaries[sid] = wid
	has_active_save = true
	return true
