extends Node

signal turn_started(team: int, turn_number: int)
signal unit_selected(unit: Node)
signal unit_ap_changed(unit: Node)
signal unit_hp_changed(unit: Node)
signal unit_died(unit: Node)
signal action_preview_updated(info: Dictionary)
signal status_message(text: String)
signal battle_ended(victory: bool)
signal overwatch_triggered(watcher: Node, target: Node)
