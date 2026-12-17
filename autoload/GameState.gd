extends Node

enum Team { ALLY, ENEMY }
enum Stance { STANDING, CROUCHING, PRONE }
enum TileType { GRASS, ROAD, DIRT, ROUGH, WATER }
enum CoverType { NONE, HALF, FULL }
enum ActionMode { NONE, MOVE, SNAP_SHOT, AIMED_SHOT, SUPPRESS, FRAG_GRENADE, SMOKE_GRENADE, ROTATE, SKILL }

var current_turn: int = 1
var active_team: int = Team.ALLY
var is_busy: bool = false

func reset() -> void:
	current_turn = 1
	active_team = Team.ALLY
	is_busy = false
