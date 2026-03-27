extends Control
const MissionGenerator = preload("res://scripts/mission_generator.gd")
const UPGRADE_JSON_PATH: String = "res://doc/upgrades.json"
const MAX_ROUND: int = 12

@onready var round_label_ui: Label = $CanvasLayer/Row/Column_1/Round
@onready var credit_label_ui: Label = $CanvasLayer/Row/Column_1/Credit

@onready var blueprint_list_ui: ItemList = $CanvasLayer/Row/Column_2/Blueprints/Row/List
@onready var upgrade_list_ui: ItemList = $CanvasLayer/Row/Column_2/Blueprints/Row/Upgrades
@onready var members_list_ui: ItemList = $CanvasLayer/Row/Column_2/Composition/Row/Members
@onready var summary_list_ui: ItemList = $CanvasLayer/Row/Column_2/Composition/Row/Summary

@onready var mission_list_ui: ItemList = $CanvasLayer/Row/Column_2/Mission/Row/List
@onready var mission_detail_ui: ItemList = $CanvasLayer/Row/Column_2/Mission/Row/Detail
@onready var start_button_ui : Button = $CanvasLayer/Row/Column_2/Mission/Row/Button
@onready var reset_run_confirm_ui: ConfirmationDialog = $CanvasLayer/ResetRunConfirm

var credit: int = 300

# Enemy strength uses (enemy_cost / enemy_strength_divisor) + enemy_units.
var enemy_strength_divisor: float = 12.0
var enemy_star_limit: int = 5
var enemy_composition_by_id: Dictionary = {}
var enemy_archetype: String = "Balanced"
var mission_options: Array[Dictionary] = []
var selected_mission_index: int = -1
var mission_variant_count: int = 6
var mission_credit_min: int = 100
var mission_credit_max: int = 1000
var max_player_units: int = 100
var max_enemy_units: int = 100
var min_spend_build_ratio: float = 0.35

# Enemy composition mode: "calculated" | "mirror" | "fixed"
# mirror and fixed for test purposes
var enemy_mode: String = "calculated"
var fixed_enemy_composition_by_id: Dictionary = {
	"light": 3,
	"medium": 4,
	"heavy": 3,
}

var blueprint_by_path: Dictionary = {}
var blueprint_label_by_path: Dictionary = {}
var blueprint_path_by_id: Dictionary = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

var composition_counts: Dictionary = {}
var composition_order: Array[String] = []
var owned_upgrades: Dictionary = {}
var upgrade_definitions: Array[Dictionary] = []

func _ready() -> void:
	_rng.randomize()

	var wallet: Node = get_node_or_null("/root/PlayerWallet")
	
	if wallet != null and wallet.has_method("get_credit"):
		credit = int(wallet.call("get_credit"))

	credit_label_ui.text = "Credit : %d" % credit
	_sync_round_from_wallet()
	_update_round_label()
	
	if not start_button_ui.pressed.is_connected(_on_button_pressed):
		start_button_ui.pressed.connect(_on_button_pressed)
	if not mission_list_ui.item_clicked.is_connected(_on_mission_list_item_clicked):
		mission_list_ui.item_clicked.connect(_on_mission_list_item_clicked)
	
	populate_blueprints()
	_load_upgrade_definitions_from_json()
	_load_owned_upgrades_from_wallet()
	populate_upgrade_shop()
	_load_pending_composition_from_wallet()
	_load_survivor_composition_from_setup()
	_build_mission_list()
	update_composition()
	update_composition_summary()
	update_match_info()

func populate_blueprints() -> void:
	blueprint_list_ui.clear()
	blueprint_by_path.clear()
	blueprint_label_by_path.clear()
	blueprint_path_by_id.clear()

	for blueprint_path in _get_blueprint_paths("res://resources/blueprints"):
		var blueprint: CharacterBlueprint = ResourceLoader.load(blueprint_path) as CharacterBlueprint
		
		if blueprint == null:
			continue

		var label: String = ""
		var propery_name_value: Variant = blueprint.get("propery_name")
		
		if propery_name_value != null:
			label = str(propery_name_value)
		
		if label == "":
			label = str(blueprint.get("name"))
		
		if label == "":
			label = str(blueprint.get("id"))
		
		if label == "":
			label = blueprint_path.get_file().get_basename()

		blueprint_by_path[blueprint_path] = blueprint
		blueprint_label_by_path[blueprint_path] = label
		
		if blueprint.id != "":
			blueprint_path_by_id[blueprint.id] = blueprint_path

		var list_label: String = "%s (%d credits)" % [label, blueprint.spawn_cost]
		
		blueprint_list_ui.add_item(list_label)
		blueprint_list_ui.set_item_metadata(blueprint_list_ui.item_count - 1, blueprint_path)

func populate_upgrade_shop() -> void:
	upgrade_list_ui.clear()
	for i in range(upgrade_definitions.size()):
		var upgrade: Dictionary = upgrade_definitions[i]
		var upgrade_id: String = str(upgrade.get("id", ""))
		var name: String = str(upgrade.get("name", "Upgrade"))
		var description: String = str(upgrade.get("description", ""))
		var cost: int = int(upgrade.get("cost", 0))
		var is_owned: bool = bool(owned_upgrades.get(upgrade_id, false))
		var row: String = "%s [OWNED]" % name if is_owned else "%s (%d credits)" % [name, cost]

		upgrade_list_ui.add_item(row, null, not is_owned)
		upgrade_list_ui.set_item_metadata(i, i)
		upgrade_list_ui.set_item_tooltip(i, description)
		if is_owned:
			upgrade_list_ui.set_item_custom_fg_color(i, Color(0.35, 0.95, 0.45, 1.0))

func _load_upgrade_definitions_from_json() -> void:
	upgrade_definitions.clear()
	if not FileAccess.file_exists(UPGRADE_JSON_PATH):
		return

	var file: FileAccess = FileAccess.open(UPGRADE_JSON_PATH, FileAccess.READ)
	if file == null:
		return

	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not (parsed is Dictionary):
		return

	var root: Dictionary = parsed as Dictionary
	var upgrades_variant: Variant = root.get("upgrades", [])
	if not (upgrades_variant is Array):
		return

	var upgrades_array: Array = upgrades_variant
	for entry_variant in upgrades_array:
		if not (entry_variant is Dictionary):
			continue
		var entry: Dictionary = (entry_variant as Dictionary).duplicate(true)
		upgrade_definitions.append(entry)

func _on_upgrade_item_clicked(index: int, _at_position: Vector2, _mouse_button_index: int) -> void:
	if _mouse_button_index != MOUSE_BUTTON_LEFT:
		return
	if index < 0 or index >= upgrade_definitions.size():
		return

	var upgrade: Dictionary = upgrade_definitions[index]
	var upgrade_id: String = str(upgrade.get("id", ""))
	var cost: int = int(upgrade.get("cost", 0))
	if upgrade_id == "":
		return
	if bool(owned_upgrades.get(upgrade_id, false)):
		return
	if cost > credit:
		return
	if not _spend_credit(cost):
		return

	owned_upgrades[upgrade_id] = true
	_persist_owned_upgrades()
	populate_upgrade_shop()

func _get_blueprint_paths(directory_path: String) -> Array[String]:
	var paths: Array[String] = []
	var directory: DirAccess = DirAccess.open(directory_path)
	
	if directory == null:
		return paths

	directory.list_dir_begin()
	
	while true:
		var entry: String = directory.get_next()
		
		if entry == "":
			break
		
		if entry.begins_with("."):
			continue

		var full_path: String = directory_path.path_join(entry)
		
		if directory.current_is_dir():
			paths.append_array(_get_blueprint_paths(full_path))
		elif entry.get_extension().to_lower() == "tres":
			paths.append(full_path)
	directory.list_dir_end()

	paths.sort()
	
	return paths

func update_composition() -> void:
	members_list_ui.clear()

	for blueprint_path in composition_order:
		var count: int = int(composition_counts.get(blueprint_path, 0))
		
		if count <= 0:
			continue

		var fallback_label: String = blueprint_path.get_file().get_basename()
		var label: String = str(blueprint_label_by_path.get(blueprint_path, fallback_label))
		var item_text: String = "%s x%d" % [label, count]
		
		members_list_ui.add_item(item_text)
		members_list_ui.set_item_metadata(members_list_ui.item_count - 1, blueprint_path)

	if members_list_ui.item_count == 0:
		members_list_ui.add_item("Select a blueprint", null, false)

func update_composition_summary() -> void:
	var total_units: int = 0
	
	for blueprint_path in composition_order:
		var count: int = int(composition_counts.get(blueprint_path, 0))
		
		if count <= 0:
			continue
		total_units += count

	summary_list_ui.clear()
	summary_list_ui.add_item("Total Units : %d" % total_units, null, false)
	summary_list_ui.add_item("Total Cost: %d credits" % _get_total_cost(), null, false)

func update_match_info() -> void:
	if mission_options.is_empty():
		_build_mission_list()
	_select_mission(selected_mission_index)

func _build_mission_list() -> void:
	mission_options.clear()
	mission_list_ui.clear()

	var round_value: int = _get_round_value()
	var max_budget: int = mission_credit_max
	var max_only: bool = round_value >= MAX_ROUND

	mission_options = MissionGenerator.generate_missions(
		_rng,
		_build_blueprint_map_by_id(),
		_get_player_units(),
		mission_variant_count,
		mission_credit_min,
		max_budget,
		max_enemy_units,
		max_only,
		round_value,
		MAX_ROUND
	)

	for i in range(mission_options.size()):
		var entry: Dictionary = mission_options[i]
		var comp: Dictionary = entry.get("composition", {})
		var score: int = _calc_enemy_strength_score(comp)
		var units: int = _get_comp_units(comp)
		var row: String = "%s (%s) - %s" % [str(entry.get("name", "Mission")), _strength_to_stars(score), _unit_size_wording(units)]
		mission_list_ui.add_item(row)
		mission_list_ui.set_item_metadata(i, i)

	if selected_mission_index < 0:
		selected_mission_index = 1
	if selected_mission_index >= mission_options.size():
		selected_mission_index = mission_options.size() - 1

func _on_mission_list_item_clicked(index: int, _at_position: Vector2, _mouse_button_index: int) -> void:
	if _mouse_button_index != MOUSE_BUTTON_LEFT:
		return
	_select_mission(index)

func _select_mission(index: int) -> void:
	if mission_options.is_empty():
		enemy_composition_by_id = {}
		enemy_archetype = "--"
		mission_detail_ui.clear()
		mission_detail_ui.add_item("Enemy Strength : --", null, false)
		mission_detail_ui.add_item("Enemy Archetype : --", null, false)
		mission_detail_ui.add_item("Enemy Units : 0", null, false)
		return

	var clamped_index: int = int(clamp(index, 0, mission_options.size() - 1))
	selected_mission_index = clamped_index
	mission_list_ui.select(clamped_index)

	var selected_entry: Dictionary = mission_options[clamped_index]
	enemy_archetype = str(selected_entry.get("archetype", "Balanced"))
	enemy_composition_by_id = (selected_entry.get("composition", {}) as Dictionary).duplicate(true)
	_clamp_comp_to_max_units(enemy_composition_by_id, max_enemy_units)

	var enemy_units: int = _get_comp_units(enemy_composition_by_id)
	var strength_score: int = _calc_enemy_strength_score(enemy_composition_by_id)

	mission_detail_ui.clear()
	mission_detail_ui.add_item("Enemy Strength : %s" % _strength_to_stars(strength_score), null, false)
	mission_detail_ui.add_item("Enemy Archetype : %s" % enemy_archetype, null, false)
	mission_detail_ui.add_item("Enemy Units : %d" % enemy_units, null, false)

func _build_blueprint_map_by_id() -> Dictionary:
	var map: Dictionary = {}
	for key_variant in blueprint_path_by_id.keys():
		var unit_id: String = str(key_variant)
		var blueprint: CharacterBlueprint = _get_blueprint_by_id(unit_id)
		if blueprint != null:
			map[unit_id] = blueprint
	return map

func _on_list_item_clicked(index: int, _at_position: Vector2, _mouse_button_index: int) -> void:
	if _mouse_button_index != MOUSE_BUTTON_LEFT:
		return
	if index < 0:
		return

	var path_variant: Variant = blueprint_list_ui.get_item_metadata(index)
	
	if path_variant == null:
		return

	var blueprint_path: String = str(path_variant)
	var blueprint: CharacterBlueprint = _get_blueprint(blueprint_path)
	
	if blueprint == null:
		return

	if blueprint.spawn_cost > credit:
		return
	if _get_player_units() >= max_player_units:
		return
	if not _spend_credit(blueprint.spawn_cost):
		return

	var current_count: int = int(composition_counts.get(blueprint_path, 0))
	
	if current_count <= 0:
		composition_order.append(blueprint_path)
	composition_counts[blueprint_path] = current_count + 1

	update_composition()
	update_composition_summary()
	update_match_info()
	_persist_pending_composition()

func _on_members_item_clicked(index: int, _at_position: Vector2, _mouse_button_index: int) -> void:
	if _mouse_button_index != MOUSE_BUTTON_LEFT:
		return
	if index < 0:
		return

	var path_variant: Variant = members_list_ui.get_item_metadata(index)
	
	if path_variant == null:
		return

	var blueprint_path: String = str(path_variant)
	var current_count: int = int(composition_counts.get(blueprint_path, 0))
	var blueprint: CharacterBlueprint = _get_blueprint(blueprint_path)
	if current_count <= 0:
		return
	if blueprint == null:
		return
	_refund_credit(blueprint.spawn_cost)

	if current_count == 1:
		composition_counts.erase(blueprint_path)
		composition_order.erase(blueprint_path)
	else:
		composition_counts[blueprint_path] = current_count - 1

	update_composition()
	update_composition_summary()
	update_match_info()
	_persist_pending_composition()

func _build_enemy_composition_from_player() -> Dictionary:
	var player_units: int = _get_player_units()
	var player_cost: int = _get_total_cost()
	var player_speed_avg: float = 0.0
	var player_armor_avg: float = 0.0
	var player_evasion_avg: float = 0.0

	if player_units > 0:
		for blueprint_path in composition_order:
			var count: int = int(composition_counts.get(blueprint_path, 0))
			
			if count <= 0:
				continue
				
			var blueprint: CharacterBlueprint = _get_blueprint(blueprint_path)
			
			if blueprint == null:
				continue
				
			player_speed_avg += float(blueprint.stats.get("move_speed", 0.0)) * float(count)
			player_armor_avg += float(blueprint.stats.get("armor", 0.0)) * float(count)
			player_evasion_avg += float(blueprint.stats.get("evasion_chance", 0.0)) * float(count)

		player_speed_avg /= float(player_units)
		player_armor_avg /= float(player_units)
		player_evasion_avg /= float(player_units)

	var base_preset: Dictionary = {}
	
	if player_armor_avg >= 12.0:
		enemy_archetype = "Aggressive"
		base_preset = {
			"light": 2,
			"medium": 3,
			"heavy": 5
		}
	elif player_speed_avg >= 6.2 or player_evasion_avg >= 0.62:
		enemy_archetype = "Containment"
		base_preset = {
			"light": 5,
			"medium": 4,
			"heavy": 1
		}
	else:
		enemy_archetype = "Balanced"
		base_preset = {
			"light": 3,
			"medium": 5,
			"heavy": 2
		}

	var target_units: int = int(clamp(player_units, 4, 10))
	
	if target_units <= 0:
		target_units = 6

	var target_budget: int = player_cost
	
	if target_budget < 60:
		target_budget = 60

	var result: Dictionary = _scale_comp_to_units(base_preset, target_units)
	
	_fit_comp_to_budget(result, target_budget, target_units + 2)
	
	return result

func _scale_comp_to_units(base_comp: Dictionary, target_units: int) -> Dictionary:
	var result: Dictionary = {}
	
	if target_units <= 0:
		return result

	var ids: Array[String] = []
	var weight_sum: float = 0.0
	
	for key_variant in base_comp.keys():
		var unit_id: String = str(key_variant)
		
		ids.append(unit_id)
		weight_sum += float(base_comp.get(unit_id, 0))
		result[unit_id] = 0
		
	ids.sort()
	
	if weight_sum <= 0.0:
		return result

	for _i in range(target_units):
		var selected_id: String = ""
		var selected_score: float = -1.0
		
		for unit_id in ids:
			var weight: float = float(base_comp.get(unit_id, 0))
			var current_count: int = int(result.get(unit_id, 0))
			var score: float = weight / float(current_count + 1)
			
			if score > selected_score:
				selected_score = score
				selected_id = unit_id
				
		if selected_id != "":
			result[selected_id] = int(result.get(selected_id, 0)) + 1

	return result

func _fit_comp_to_budget(comp: Dictionary, budget: int, max_units: int = 12, allowed_ids: Array[String] = []) -> void:
	var guard: int = 0
	
	while _get_comp_cost(comp) > budget and guard < 200:
		guard += 1
		
		var expensive_id: String = _find_most_expensive_unit_in_comp(comp)
		
		if expensive_id == "":
			return
		
		var count: int = int(comp.get(expensive_id, 0))
		
		if count <= 1:
			comp.erase(expensive_id)
		else:
			comp[expensive_id] = count - 1

	guard = 0
	
	while guard < 200:
		guard += 1
		
		if _get_comp_units(comp) >= max_units:
			return
		
		var cheapest_id: String = ""
		if allowed_ids.is_empty():
			cheapest_id = _find_cheapest_unit_id()
		else:
			cheapest_id = _find_cheapest_unit_id_from_ids(allowed_ids)
		
		if cheapest_id == "":
			return
		
		var cheapest_blueprint: CharacterBlueprint = _get_blueprint_by_id(cheapest_id)
		
		if cheapest_blueprint == null:
			return
		
		var next_cost: int = _get_comp_cost(comp) + cheapest_blueprint.spawn_cost
		
		if next_cost > budget:
			return
		
		comp[cheapest_id] = int(comp.get(cheapest_id, 0)) + 1

func _find_most_expensive_unit_in_comp(comp: Dictionary) -> String:
	var selected_id: String = ""
	var selected_cost: int = -1

	for key_variant in comp.keys():
		var unit_id: String = str(key_variant)
		var count: int = int(comp.get(unit_id, 0))
		
		if count <= 0:
			continue
		var blueprint: CharacterBlueprint = _get_blueprint_by_id(unit_id)
		
		if blueprint == null:
			continue
		
		if blueprint.spawn_cost > selected_cost:
			selected_cost = blueprint.spawn_cost
			selected_id = unit_id

	return selected_id

func _find_cheapest_unit_id() -> String:
	var selected_id: String = ""
	var selected_cost: int = 2147483647

	for key_variant in blueprint_path_by_id.keys():
		var unit_id: String = str(key_variant)
		var blueprint: CharacterBlueprint = _get_blueprint_by_id(unit_id)
		
		if blueprint == null:
			continue
			
		if blueprint.spawn_cost < selected_cost:
			selected_cost = blueprint.spawn_cost
			selected_id = unit_id

	return selected_id

func _find_cheapest_unit_id_from_ids(allowed_ids: Array[String]) -> String:
	var selected_id: String = ""
	var selected_cost: int = 2147483647

	for unit_id in allowed_ids:
		var blueprint: CharacterBlueprint = _get_blueprint_by_id(unit_id)
		if blueprint == null:
			continue
		if blueprint.spawn_cost < selected_cost:
			selected_cost = blueprint.spawn_cost
			selected_id = unit_id

	return selected_id

func _get_blueprint(blueprint_path: String) -> CharacterBlueprint:
	var cached_variant: Variant = blueprint_by_path.get(blueprint_path)
	
	if cached_variant != null:
		return cached_variant as CharacterBlueprint

	var loaded_blueprint: CharacterBlueprint = ResourceLoader.load(blueprint_path) as CharacterBlueprint
	
	if loaded_blueprint != null:
		blueprint_by_path[blueprint_path] = loaded_blueprint
		
	return loaded_blueprint

func _get_blueprint_by_id(unit_id: String) -> CharacterBlueprint:
	var path_variant: Variant = blueprint_path_by_id.get(unit_id)
	
	if path_variant == null:
		return null
		
	return _get_blueprint(str(path_variant))

func _get_total_cost() -> int:
	var total_cost: int = 0
	
	for blueprint_path in composition_order:
		var count: int = int(composition_counts.get(blueprint_path, 0))
		
		if count <= 0:
			continue
			
		var blueprint: CharacterBlueprint = _get_blueprint(blueprint_path)
		
		if blueprint != null:
			total_cost += blueprint.spawn_cost * count
			
	return total_cost

func _get_player_units() -> int:
	var total_units: int = 0
	
	for blueprint_path in composition_order:
		var count: int = int(composition_counts.get(blueprint_path, 0))
		
		if count > 0:
			total_units += count
			
	return total_units

func _build_player_composition_by_id() -> Dictionary:
	var result: Dictionary = {}
	
	for blueprint_path in composition_order:
		var count: int = int(composition_counts.get(blueprint_path, 0))
		
		if count <= 0:
			continue
			
		var blueprint: CharacterBlueprint = _get_blueprint(blueprint_path)
		
		if blueprint == null or blueprint.id == "":
			continue
			
		result[blueprint.id] = int(result.get(blueprint.id, 0)) + count
		
	return result

func _get_comp_units(comp: Dictionary) -> int:
	var total_units: int = 0
	
	for key_variant in comp.keys():
		var unit_id: String = str(key_variant)
		
		total_units += int(comp.get(unit_id, 0))
		
	return total_units

func _clamp_comp_to_max_units(comp: Dictionary, max_units: int) -> void:
	if max_units <= 0:
		return
	while _get_comp_units(comp) > max_units:
		var removed: bool = false
		for key_variant in comp.keys():
			var unit_id: String = str(key_variant)
			var count: int = int(comp.get(unit_id, 0))
			if count <= 0:
				continue
			if count == 1:
				comp.erase(unit_id)
			else:
				comp[unit_id] = count - 1
			removed = true
			break
		if not removed:
			return

func _get_comp_cost(comp: Dictionary) -> int:
	var total_cost: int = 0
	
	for key_variant in comp.keys():
		var unit_id: String = str(key_variant)
		var count: int = int(comp.get(unit_id, 0))
		
		if count <= 0:
			continue
			
		var blueprint: CharacterBlueprint = _get_blueprint_by_id(unit_id)
		
		if blueprint != null:
			total_cost += blueprint.spawn_cost * count
	return total_cost

func _calc_enemy_strength_score(comp: Dictionary) -> int:
	var enemy_units: int = _get_comp_units(comp)
	var enemy_cost: int = _get_comp_cost(comp)
	var cost_divisor: float = enemy_strength_divisor
	
	if cost_divisor <= 0.0:
		cost_divisor = 1.0
	
	return int(round((float(enemy_cost) / cost_divisor) + float(enemy_units)))

func _format_enemy_composition(comp: Dictionary) -> String:
	if comp.is_empty():
		return "--"

	var lines: Array[String] = []
	
	for key_variant in comp.keys():
		var unit_id: String = str(key_variant)
		var count: int = int(comp.get(unit_id, 0))
		
		if count <= 0:
			continue
			
		var blueprint: CharacterBlueprint = _get_blueprint_by_id(unit_id)
		var label: String = unit_id
		
		if blueprint != null:
			var path_variant: Variant = blueprint_path_by_id.get(unit_id)
			var path_str: String = str(path_variant)
			var fallback_label: String = unit_id
			
			label = str(blueprint_label_by_path.get(path_str, fallback_label))
			
		lines.append("%s x%d" % [label, count])

	lines.sort()
	
	return ", ".join(lines)

func _strength_to_stars(strength_score: int) -> String:
	var max_stars: int = int(clamp(enemy_star_limit, 1, 5))
	var stars: int = int(clamp(ceili(float(strength_score) / 10.0), 1, max_stars))
	
	return "%d/5" % stars

func _unit_size_wording(units: int) -> String:
	if units <= 0:
		return "No Deployment"
	if units <= 10:
		return "Patrol Team"
	if units <= 20:
		return "Small Squad"
	if units <= 35:
		return "Strike Squad"
	if units <= 50:
		return "Combat Platoon"
	if units <= 65:
		return "Heavy Platoon"
	if units <= 80:
		return "Assault Company"
	if units <= 95:
		return "Heavy Company"
	return "Full Battalion"

func _resolve_enemy_composition() -> Dictionary:
	match enemy_mode:
		"mirror":
			enemy_archetype = "Mirror"
			return _build_player_composition_by_id()
		"fixed":
			enemy_archetype = "Fixed"
			return fixed_enemy_composition_by_id.duplicate(true)
		_:
			return _build_enemy_composition_from_player()


func _on_button_pressed() -> void:
	if _get_player_units() <= 0:
		return

	var blue_composition_by_id: Dictionary = _build_player_composition_by_id()
	if selected_mission_index >= 0 and selected_mission_index < mission_options.size():
		var mission_entry: Dictionary = mission_options[selected_mission_index]
		enemy_archetype = str(mission_entry.get("archetype", "Balanced"))
		enemy_composition_by_id = (mission_entry.get("composition", {}) as Dictionary).duplicate(true)
		enemy_mode = "mission"
	else:
		enemy_composition_by_id = _resolve_enemy_composition()
	_clamp_comp_to_max_units(enemy_composition_by_id, max_enemy_units)
	
	var setup: Node = get_node_or_null("/root/MatchSetup")
	
	if setup != null and setup.has_method("set_compositions"):
		setup.set_compositions(
			blue_composition_by_id, 
			enemy_composition_by_id, 
			enemy_mode
		)
		if setup.has_method("set_blue_owned_upgrades"):
			setup.call("set_blue_owned_upgrades", owned_upgrades)
	
	get_tree().change_scene_to_file("res://scenes/main.tscn")

func _on_min_spend_build_pressed() -> void:
	_build_with_strategy(min_spend_build_ratio)

func _on_max_spend_build_pressed() -> void:
	_build_with_strategy(1.0)

func _on_clear_pressed() -> void:
	_refund_current_composition()
	composition_counts.clear()
	composition_order.clear()
	update_composition()
	update_composition_summary()
	update_match_info()
	_persist_pending_composition()

func _on_reset_run_pressed() -> void:
	if reset_run_confirm_ui != null:
		reset_run_confirm_ui.popup_centered()
		return

	_on_reset_run_confirmed()

func _on_reset_run_confirmed() -> void:
	var wallet: Node = get_node_or_null("/root/PlayerWallet")
	if wallet != null and wallet.has_method("reset"):
		wallet.call("reset")
	if wallet != null and wallet.has_method("get_credit"):
		credit = int(wallet.call("get_credit"))
	else:
		credit = 300

	var setup: Node = get_node_or_null("/root/MatchSetup")
	if setup != null and setup.has_method("reset_run"):
		setup.call("reset_run")

	composition_counts.clear()
	composition_order.clear()
	owned_upgrades.clear()
	selected_mission_index = -1
	enemy_composition_by_id.clear()
	enemy_archetype = "Balanced"

	credit_label_ui.text = "Credit : %d" % credit
	_sync_round_from_wallet()
	populate_upgrade_shop()
	_update_round_label()
	update_composition()
	update_composition_summary()
	_build_mission_list()
	update_match_info()
	_persist_pending_composition()

func _build_with_strategy(spend_ratio: float = 1.0) -> void:
	_refund_current_composition()
	composition_counts.clear()
	composition_order.clear()

	var affordable_entries: Array[Dictionary] = []

	for key_variant in blueprint_by_path.keys():
		var blueprint_path: String = str(key_variant)
		var blueprint: CharacterBlueprint = _get_blueprint(blueprint_path)
		
		if blueprint == null:
			continue

		var unit_cost: int = maxi(int(blueprint.spawn_cost), 0)
		
		if unit_cost <= 0 or unit_cost > credit:
			continue

		affordable_entries.append({
			"path": blueprint_path,
			"cost": unit_cost,
		})

	if affordable_entries.is_empty():
		update_composition()
		update_composition_summary()
		update_match_info()
		return

	var cheapest_cost: int = 2147483647
	
	for entry in affordable_entries:
		var entry_cost: int = int(entry.get("cost", 0))
		
		if entry_cost > 0 and entry_cost < cheapest_cost:
			cheapest_cost = entry_cost
			
	if cheapest_cost <= 0:
		update_composition()
		update_composition_summary()
		update_match_info()
		return

	var initial_credit: int = credit
	var limited_spend_mode: bool = spend_ratio < 0.999
	var target_spend: int = initial_credit
	if limited_spend_mode:
		target_spend = maxi(int(floor(float(initial_credit) * clamp(spend_ratio, 0.0, 1.0))), 0)
		if target_spend < cheapest_cost:
			target_spend = cheapest_cost
	var spent_total: int = 0

	# Spend credits by random affordable picks.
	while credit >= cheapest_cost:
		if _get_player_units() >= max_player_units:
			break
		var remaining_target_budget: int = target_spend - spent_total
		if limited_spend_mode and remaining_target_budget < cheapest_cost:
			break

		var random_candidates: Array[Dictionary] = []
		for entry in affordable_entries:
			var entry_cost: int = int(entry.get("cost", 0))
			if entry_cost <= 0 or entry_cost > credit:
				continue
			if limited_spend_mode and entry_cost > remaining_target_budget:
				continue
			random_candidates.append(entry)

		if random_candidates.is_empty():
			break

		var selected_entry: Dictionary = random_candidates[_rng.randi_range(0, random_candidates.size() - 1)]
		var selected_path: String = str(selected_entry.get("path", ""))
		var selected_cost: int = int(selected_entry.get("cost", 0))
		
		if selected_path == "" or selected_cost <= 0:
			break
		if not _spend_credit(selected_cost):
			break
		spent_total += selected_cost

		var current_count: int = int(composition_counts.get(selected_path, 0))
		
		if current_count <= 0:
			composition_order.append(selected_path)
			
		composition_counts[selected_path] = current_count + 1

	update_composition()
	update_composition_summary()
	update_match_info()
	_persist_pending_composition()

func _load_survivor_composition_from_setup() -> void:
	var setup: Node = get_node_or_null("/root/MatchSetup")
	if setup == null:
		return
	if not setup.has_method("consume_surviving_blue_composition"):
		return
	if not setup.has_method("has_surviving_blue_composition"):
		return
	if not bool(setup.call("has_surviving_blue_composition")):
		return

	var survivors_variant: Variant = setup.call("consume_surviving_blue_composition")
	if not (survivors_variant is Dictionary):
		return

	var survivors: Dictionary = survivors_variant

	composition_counts.clear()
	composition_order.clear()
	_apply_composition_by_id(survivors)
	_persist_pending_composition()

func _load_pending_composition_from_wallet() -> void:
	var wallet: Node = get_node_or_null("/root/PlayerWallet")
	if wallet == null:
		return
	if not wallet.has_method("get_pending_team_composition"):
		return

	var saved_variant: Variant = wallet.call("get_pending_team_composition")
	if not (saved_variant is Dictionary):
		return

	var saved_comp: Dictionary = saved_variant
	if saved_comp.is_empty():
		return

	composition_counts.clear()
	composition_order.clear()
	_apply_composition_by_id(saved_comp)

func _load_owned_upgrades_from_wallet() -> void:
	owned_upgrades.clear()

	var wallet: Node = get_node_or_null("/root/PlayerWallet")
	if wallet == null:
		return
	if not wallet.has_method("get_owned_upgrades"):
		return

	var saved_variant: Variant = wallet.call("get_owned_upgrades")
	if not (saved_variant is Dictionary):
		return

	owned_upgrades = (saved_variant as Dictionary).duplicate(true)

func _apply_composition_by_id(comp_by_id: Dictionary) -> void:
	var ids: Array[String] = []
	for key_variant in comp_by_id.keys():
		ids.append(str(key_variant))
	ids.sort()

	for unit_id in ids:
		var count: int = maxi(int(comp_by_id.get(unit_id, 0)), 0)
		if count <= 0:
			continue

		var blueprint: CharacterBlueprint = _get_blueprint_by_id(unit_id)
		if blueprint == null:
			continue

		var path_variant: Variant = blueprint_path_by_id.get(unit_id)
		if path_variant == null:
			continue
		var blueprint_path: String = str(path_variant)

		var remaining_slots: int = max_player_units - _get_player_units()
		if remaining_slots <= 0:
			break
		var accepted_count: int = mini(count, remaining_slots)
		if accepted_count <= 0:
			continue

		composition_order.append(blueprint_path)
		composition_counts[blueprint_path] = accepted_count

func _refund_current_composition() -> void:
	for blueprint_path in composition_order:
		var count: int = int(composition_counts.get(blueprint_path, 0))
		if count <= 0:
			continue
		var blueprint: CharacterBlueprint = _get_blueprint(blueprint_path)
		if blueprint == null:
			continue
		_refund_credit(blueprint.spawn_cost * count)

func _persist_pending_composition() -> void:
	var wallet: Node = get_node_or_null("/root/PlayerWallet")
	if wallet == null:
		return
	if not wallet.has_method("set_pending_team_composition"):
		return
	wallet.call("set_pending_team_composition", _build_player_composition_by_id())

func _persist_owned_upgrades() -> void:
	var wallet: Node = get_node_or_null("/root/PlayerWallet")
	if wallet == null:
		return
	if not wallet.has_method("set_owned_upgrades"):
		return
	wallet.call("set_owned_upgrades", owned_upgrades)

func _spend_credit(amount: int) -> bool:
	if amount <= 0:
		return true
	if amount > credit:
		return false

	var wallet: Node = get_node_or_null("/root/PlayerWallet")
	if wallet != null and wallet.has_method("add_credit"):
		credit = int(wallet.call("add_credit", -amount))
	else:
		credit = maxi(credit - amount, 0)

	credit_label_ui.text = "Credit : %d" % credit
	return true

func _refund_credit(amount: int) -> void:
	if amount <= 0:
		return

	var wallet: Node = get_node_or_null("/root/PlayerWallet")
	if wallet != null and wallet.has_method("add_credit"):
		credit = int(wallet.call("add_credit", amount))
	else:
		credit += amount

	credit_label_ui.text = "Credit : %d" % credit

func _update_round_label() -> void:
	var setup: Node = get_node_or_null("/root/MatchSetup")
	if setup == null:
		round_label_ui.text = "Round : 1"
		return

	var round_value: int = int(setup.get("round_count"))
	if round_value <= 0:
		round_value = 1
	round_label_ui.text = "Round : %d" % round_value

func _sync_round_from_wallet() -> void:
	var wallet: Node = get_node_or_null("/root/PlayerWallet")
	if wallet == null:
		return
	if not wallet.has_method("get_round_count"):
		return

	var setup: Node = get_node_or_null("/root/MatchSetup")
	if setup == null or not setup.has_method("set_round_count"):
		return

	var saved_round: int = int(wallet.call("get_round_count"))
	setup.call("set_round_count", saved_round)

func _get_round_value() -> int:
	var setup: Node = get_node_or_null("/root/MatchSetup")
	if setup == null:
		return 1
	return clampi(int(setup.get("round_count")), 1, MAX_ROUND)
