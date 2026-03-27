extends Node

const MAX_ROUND: int = 12

var blue_composition_by_id: Dictionary = {}
var red_composition_by_id: Dictionary = {}
var blue_owned_upgrades: Dictionary = {}
var enemy_mode: String = "calculated"
var surviving_blue_composition_by_id: Dictionary = {}
var has_surviving_blue_snapshot: bool = false
var round_count: int = 1

func set_compositions(blue_comp: Dictionary, red_comp: Dictionary, mode: String = "calculated") -> void:
	blue_composition_by_id = blue_comp.duplicate(true)
	red_composition_by_id = red_comp.duplicate(true)
	enemy_mode = mode

func clear() -> void:
	blue_composition_by_id.clear()
	red_composition_by_id.clear()
	blue_owned_upgrades.clear()
	enemy_mode = "calculated"

func has_data() -> bool:
	return not blue_composition_by_id.is_empty() or not red_composition_by_id.is_empty() or not blue_owned_upgrades.is_empty()

func set_blue_owned_upgrades(upgrades: Dictionary) -> void:
	blue_owned_upgrades = upgrades.duplicate(true)

func set_surviving_blue_composition(comp: Dictionary) -> void:
	surviving_blue_composition_by_id = comp.duplicate(true)
	has_surviving_blue_snapshot = true

func consume_surviving_blue_composition() -> Dictionary:
	var out: Dictionary = surviving_blue_composition_by_id.duplicate(true)
	surviving_blue_composition_by_id.clear()
	has_surviving_blue_snapshot = false
	return out

func has_surviving_blue_composition() -> bool:
	return has_surviving_blue_snapshot

func increment_round() -> int:
	round_count = clampi(round_count + 1, 1, MAX_ROUND)
	return round_count

func set_round_count(value: int) -> void:
	round_count = clampi(value, 1, MAX_ROUND)

func reset_run() -> void:
	clear()
	surviving_blue_composition_by_id.clear()
	has_surviving_blue_snapshot = false
	round_count = 1
