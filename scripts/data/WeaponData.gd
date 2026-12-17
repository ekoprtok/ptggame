class_name WeaponData
extends RefCounted

var id: String = "rifle"
var display_name: String = "M1 Garand"
var base_damage: int = 32
var damage_variance: int = 6
var optimal_range: int = 8
var max_range: int = 12
var base_accuracy: int = 75
var snap_ap: int = 3
var aimed_ap: int = 5
var suppress_ap: int = 5
var can_suppress: bool = false
var cover_damage: int = 12
var crit_chance: int = 15

static func create_weapon(weapon_id: String) -> WeaponData:
	var w := WeaponData.new()
	w.id = weapon_id
	match weapon_id:
		"smg":
			w.display_name = "Thompson SMG"
			w.base_damage = 26
			w.damage_variance = 5
			w.optimal_range = 5
			w.max_range = 8
			w.base_accuracy = 72
			w.snap_ap = 3
			w.aimed_ap = 4
			w.suppress_ap = 5
			w.can_suppress = true
			w.cover_damage = 10
			w.crit_chance = 18
		"rifle":
			w.display_name = "M1 Garand"
			w.base_damage = 34
			w.damage_variance = 6
			w.optimal_range = 8
			w.max_range = 12
			w.base_accuracy = 78
			w.snap_ap = 3
			w.aimed_ap = 5
			w.can_suppress = false
			w.cover_damage = 14
			w.crit_chance = 15
		"carbine":
			w.display_name = "M1 Carbine"
			w.base_damage = 29
			w.damage_variance = 5
			w.optimal_range = 7
			w.max_range = 11
			w.base_accuracy = 76
			w.snap_ap = 3
			w.aimed_ap = 4
			w.can_suppress = false
			w.cover_damage = 10
			w.crit_chance = 14
		"pistol":
			w.display_name = "Colt M1911"
			w.base_damage = 22
			w.damage_variance = 4
			w.optimal_range = 4
			w.max_range = 7
			w.base_accuracy = 80
			w.snap_ap = 2
			w.aimed_ap = 3
			w.can_suppress = false
			w.cover_damage = 6
			w.crit_chance = 16
		"shotgun":
			w.display_name = "M1897 Trench Gun"
			w.base_damage = 38
			w.damage_variance = 7
			w.optimal_range = 3
			w.max_range = 6
			w.base_accuracy = 78
			w.snap_ap = 3
			w.aimed_ap = 4
			w.can_suppress = false
			w.cover_damage = 18
			w.crit_chance = 20
		"sniper":
			w.display_name = "Springfield M1903"
			w.base_damage = 46
			w.damage_variance = 6
			w.optimal_range = 12
			w.max_range = 16
			w.base_accuracy = 85
			w.snap_ap = 4
			w.aimed_ap = 6
			w.can_suppress = false
			w.cover_damage = 12
			w.crit_chance = 30
		"mg":
			w.display_name = "BAR LMG"
			w.base_damage = 28
			w.damage_variance = 6
			w.optimal_range = 8
			w.max_range = 12
			w.base_accuracy = 68
			w.snap_ap = 4
			w.aimed_ap = 6
			w.suppress_ap = 5
			w.can_suppress = true
			w.cover_damage = 22
			w.crit_chance = 12
		"kar98":
			w.display_name = "Kar98k"
			w.base_damage = 30
			w.damage_variance = 6
			w.optimal_range = 8
			w.max_range = 11
			w.base_accuracy = 70
			w.snap_ap = 3
			w.aimed_ap = 5
			w.can_suppress = false
			w.cover_damage = 12
			w.crit_chance = 12
		"mp40":
			w.display_name = "MP40 SMG"
			w.base_damage = 24
			w.damage_variance = 5
			w.optimal_range = 5
			w.max_range = 8
			w.base_accuracy = 68
			w.snap_ap = 3
			w.aimed_ap = 4
			w.suppress_ap = 5
			w.can_suppress = true
			w.cover_damage = 10
			w.crit_chance = 14
		"mg42":
			w.display_name = "MG 34"
			w.base_damage = 28
			w.damage_variance = 5
			w.optimal_range = 8
			w.max_range = 11
			w.base_accuracy = 65
			w.snap_ap = 4
			w.aimed_ap = 6
			w.suppress_ap = 5
			w.can_suppress = true
			w.cover_damage = 20
			w.crit_chance = 10
	return w
