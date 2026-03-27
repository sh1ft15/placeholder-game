extends Node

const SAVE_PATH: String = "user://save_1.save"
const DEFAULT_CREDIT: int = 300
const MAX_ROUND: int = 12

var _credit: int = DEFAULT_CREDIT
var _round_count: int = 1
var _pending_team_composition: Dictionary = {}
var _owned_upgrades: Dictionary = {}

func _ready() -> void:
	_load()

func get_credit() -> int:
	return _credit

func get_round_count() -> int:
	return _round_count

func set_round_count(value: int) -> void:
	_round_count = clampi(value, 1, MAX_ROUND)
	_save()

func increment_round() -> int:
	_round_count = clampi(_round_count + 1, 1, MAX_ROUND)
	_save()
	return _round_count

func set_credit(value: int) -> void:
	_credit = maxi(value, 0)
	_save()

func add_credit(delta: int) -> int:
	_credit = maxi(_credit + delta, 0)
	_save()
	return _credit

func reset() -> void:
	_credit = DEFAULT_CREDIT
	_round_count = 1
	_pending_team_composition.clear()
	_owned_upgrades.clear()
	_save()

func get_pending_team_composition() -> Dictionary:
	return _pending_team_composition.duplicate(true)

func set_pending_team_composition(comp: Dictionary) -> void:
	_pending_team_composition = comp.duplicate(true)
	_save()

func clear_pending_team_composition() -> void:
	_pending_team_composition.clear()
	_save()

func get_owned_upgrades() -> Dictionary:
	return _owned_upgrades.duplicate(true)

func set_owned_upgrades(upgrades: Dictionary) -> void:
	_owned_upgrades = upgrades.duplicate(true)
	_save()

func _load() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		_credit = DEFAULT_CREDIT
		return

	var file: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		_credit = DEFAULT_CREDIT
		return

	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary:
		var data: Dictionary = parsed
		_credit = maxi(int(data.get("credit", DEFAULT_CREDIT)), 0)
		_round_count = clampi(int(data.get("round_count", 1)), 1, MAX_ROUND)
		var pending_variant: Variant = data.get("pending_team_composition", {})
		if pending_variant is Dictionary:
			_pending_team_composition = (pending_variant as Dictionary).duplicate(true)
		else:
			_pending_team_composition = {}
		var owned_variant: Variant = data.get("owned_upgrades", {})
		if owned_variant is Dictionary:
			_owned_upgrades = (owned_variant as Dictionary).duplicate(true)
		else:
			_owned_upgrades = {}
	else:
		_credit = DEFAULT_CREDIT
		_round_count = 1
		_pending_team_composition = {}
		_owned_upgrades = {}

func _save() -> void:
	var file: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		return

	var data: Dictionary = {
		"credit": _credit,
		"round_count": _round_count,
		"pending_team_composition": _pending_team_composition,
		"owned_upgrades": _owned_upgrades,
	}
	file.store_string(JSON.stringify(data))
