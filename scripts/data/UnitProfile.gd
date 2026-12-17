class_name UnitProfile
extends RefCounted

var unit_name: String = "Soldier"
var role_name: String = "Rifleman"
var short_tag: String = "RFL"
var team: int = GameState.Team.ALLY
var max_hp: int = 100
var max_ap: int = 10
var sight_range: int = 10
var weapon: WeaponData
var frag_grenades: int = 1
var smoke_grenades: int = 0
var spawn_cell: Vector2i = Vector2i.ZERO
var initial_facing: Vector2i = Vector2i(1, 0)
