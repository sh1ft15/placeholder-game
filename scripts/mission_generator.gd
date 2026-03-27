extends RefCounted
class_name MissionGenerator

static func generate_missions(
	rng: RandomNumberGenerator,
	blueprint_by_id: Dictionary,
	player_units: int,
	variant_count: int,
	mission_credit_min: int,
	mission_credit_max: int,
	enemy_max_units: int = 100,
	max_only: bool = false,
	round_value: int = 1,
	round_cap: int = 12
) -> Array[Dictionary]:
	var missions: Array[Dictionary] = []
	var min_budget: int = mini(mission_credit_min, mission_credit_max)
	var max_budget: int = maxi(mission_credit_min, mission_credit_max)
	var clamped_round: int = maxi(round_value, 1)
	var steps: int = maxi(round_cap - 1, 1)
	var t: float = float(clamped_round - 1) / float(steps)
	min_budget = int(round(lerp(float(min_budget), float(max_budget), clampf(t, 0.0, 1.0))))
	min_budget = int(clamp(min_budget, mission_credit_min, mission_credit_max))
	var total_variants: int = maxi(variant_count, 3)
	var unit_cap: int = mini(maxi(enemy_max_units, 1), 100)

	if max_only:
		for i in range(total_variants):
			var elite_budget: int = max_budget
			var comp: Dictionary = _build_enemy_composition_for_mission(
				"elite",
				elite_budget,
				player_units,
				blueprint_by_id,
				mini(14, unit_cap)
			)
			missions.append({
				"name": "Elite %d" % (i + 1),
				"archetype": "Elite",
				"budget": elite_budget,
				"composition": comp
			})
		return missions
	var easy_min: int = int(clamp(100, min_budget, max_budget))
	var easy_max: int = int(clamp(200, min_budget, max_budget))
	if easy_max < easy_min:
		easy_max = easy_min

	var guaranteed_easy_budget: int = rng.randi_range(easy_min, easy_max)
	var guaranteed_easy_comp: Dictionary = _build_enemy_composition_for_mission(
		"easy",
		guaranteed_easy_budget,
		player_units,
		blueprint_by_id,
		mini(15, unit_cap)
	)
	missions.append({
		"name": "Easy 1",
		"archetype": "Cautious",
		"budget": guaranteed_easy_budget,
		"composition": guaranteed_easy_comp
	})

	for i in range(maxi(total_variants - 1, 0)):
		var tier_data: Dictionary = _roll_mission_tier_data(rng)
		var tier_name: String = str(tier_data.get("name", "Standard"))
		var tier_key: String = str(tier_data.get("tier", "normal"))
		var archetype: String = str(tier_data.get("archetype", "Balanced"))
		var budget_scale_min: float = float(tier_data.get("budget_scale_min", 1.0))
		var budget_scale_max: float = float(tier_data.get("budget_scale_max", 1.0))
		var tier_budget_min_raw: int = int(tier_data.get("budget_min", min_budget))
		var tier_budget_max_raw: int = int(tier_data.get("budget_max", max_budget))
		var tier_budget_min: int = int(clamp(tier_budget_min_raw, min_budget, max_budget))
		var tier_budget_max: int = int(clamp(tier_budget_max_raw, min_budget, max_budget))
		if tier_budget_max < tier_budget_min:
			tier_budget_max = tier_budget_min
		var tier_max_units: int = int(tier_data.get("max_units", 0))
		var raw_budget: int = rng.randi_range(min_budget, max_budget)
		var scaled_budget: int = int(round(float(raw_budget) * rng.randf_range(budget_scale_min, budget_scale_max)))
		var budget: int = int(clamp(scaled_budget, tier_budget_min, tier_budget_max))
		var comp: Dictionary = _build_enemy_composition_for_mission(
			tier_key,
			budget,
			player_units,
			blueprint_by_id,
			mini(tier_max_units, unit_cap)
		)

		missions.append({
			"name": "%s %d" % [tier_name, i + 2],
			"archetype": archetype,
			"budget": budget,
			"composition": comp
		})

	return missions

static func _build_enemy_composition_for_mission(
	mission_tier: String,
	budget: int,
	player_units: int,
	blueprint_by_id: Dictionary,
	max_units_cap: int = 0
) -> Dictionary:
	var base_preset: Dictionary = {}
	var unit_offset: int = 0

	match mission_tier:
		"easy":
			base_preset = {
				"light": 7,
				"medium": 2,
				"heavy": 1
			}
			unit_offset = -2
		"swarm":
			base_preset = {
				"light": 8,
				"medium": 2,
				"heavy": 1
			}
			unit_offset = 2
		"fortress":
			base_preset = {
				"light": 1,
				"medium": 3,
				"heavy": 6
			}
			unit_offset = -1
		"elite":
			base_preset = {
				"light": 1,
				"medium": 4,
				"heavy": 5
			}
			unit_offset = 1
		"hard":
			base_preset = {
				"light": 2,
				"medium": 5,
				"heavy": 4
			}
			unit_offset = 2
		_:
			base_preset = {
				"light": 3,
				"medium": 5,
				"heavy": 2
			}
			unit_offset = 0

	var filtered_preset: Dictionary = _filter_comp_to_available_ids(base_preset, blueprint_by_id)
	if filtered_preset.is_empty():
		return {}

	var base_units: int = player_units
	if base_units <= 0:
		base_units = 6
	var target_units: int = maxi(base_units + unit_offset, 3)
	var max_units: int = maxi(target_units + 2, 4)
	var cheapest_cost_in_preset: int = _get_cheapest_cost_from_ids(_dict_keys_as_strings(filtered_preset), blueprint_by_id)
	if cheapest_cost_in_preset > 0:
		var budget_units_cap: int = maxi(int(floor(float(budget) / float(cheapest_cost_in_preset))), 1)
		max_units = maxi(max_units, budget_units_cap)
	if max_units_cap > 0:
		max_units = mini(max_units, max_units_cap)

	var result: Dictionary = _scale_comp_to_units(filtered_preset, target_units)
	_fit_comp_to_budget(result, budget, max_units, _dict_keys_as_strings(filtered_preset), blueprint_by_id)
	return result

static func _roll_mission_tier_data(rng: RandomNumberGenerator) -> Dictionary:
	var roll: int = rng.randi_range(1, 100)
	if roll <= 20:
		return {
			"name": "Easy",
			"tier": "easy",
			"archetype": "Cautious",
			"budget_scale_min": 0.85,
			"budget_scale_max": 0.95,
			"budget_min": 100,
			"budget_max": 220,
			"max_units": 15
		}
	if roll <= 45:
		return {
			"name": "Standard",
			"tier": "normal",
			"archetype": "Balanced",
			"budget_scale_min": 0.95,
			"budget_scale_max": 1.05,
			"budget_min": 180,
			"budget_max": 520,
			"max_units": 14
		}
	if roll <= 62:
		return {
			"name": "Aggressive",
			"tier": "hard",
			"archetype": "Aggressive",
			"budget_scale_min": 1.05,
			"budget_scale_max": 1.20,
			"budget_min": 300,
			"budget_max": 850,
			"max_units": 18
		}
	if roll <= 76:
		return {
			"name": "Swarm",
			"tier": "swarm",
			"archetype": "Swarm",
			"budget_scale_min": 0.90,
			"budget_scale_max": 1.10,
			"budget_min": 250,
			"budget_max": 800,
			"max_units": 24
		}
	if roll <= 90:
		return {
			"name": "Fortress",
			"tier": "fortress",
			"archetype": "Defensive",
			"budget_scale_min": 1.00,
			"budget_scale_max": 1.20,
			"budget_min": 280,
			"budget_max": 820,
			"max_units": 12
		}
	return {
		"name": "Elite",
		"tier": "elite",
		"archetype": "Elite",
		"budget_scale_min": 1.10,
		"budget_scale_max": 1.30,
		"budget_min": 350,
		"budget_max": 1000,
		"max_units": 14
	}

static func _scale_comp_to_units(base_comp: Dictionary, target_units: int) -> Dictionary:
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

static func _fit_comp_to_budget(
	comp: Dictionary,
	budget: int,
	max_units: int,
	allowed_ids: Array[String],
	blueprint_by_id: Dictionary
) -> void:
	var guard: int = 0
	while _get_comp_cost(comp, blueprint_by_id) > budget and guard < 200:
		guard += 1
		var expensive_id: String = _find_most_expensive_unit_in_comp(comp, blueprint_by_id)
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

		var cheapest_id: String = _find_cheapest_unit_id_from_ids(allowed_ids, blueprint_by_id)
		if cheapest_id == "":
			return
		var cheapest_blueprint: CharacterBlueprint = blueprint_by_id.get(cheapest_id) as CharacterBlueprint
		if cheapest_blueprint == null:
			return
		var next_cost: int = _get_comp_cost(comp, blueprint_by_id) + cheapest_blueprint.spawn_cost
		if next_cost > budget:
			return
		comp[cheapest_id] = int(comp.get(cheapest_id, 0)) + 1

static func _find_most_expensive_unit_in_comp(comp: Dictionary, blueprint_by_id: Dictionary) -> String:
	var selected_id: String = ""
	var selected_cost: int = -1
	for key_variant in comp.keys():
		var unit_id: String = str(key_variant)
		var count: int = int(comp.get(unit_id, 0))
		if count <= 0:
			continue
		var blueprint: CharacterBlueprint = blueprint_by_id.get(unit_id) as CharacterBlueprint
		if blueprint == null:
			continue
		if blueprint.spawn_cost > selected_cost:
			selected_cost = blueprint.spawn_cost
			selected_id = unit_id
	return selected_id

static func _find_cheapest_unit_id_from_ids(allowed_ids: Array[String], blueprint_by_id: Dictionary) -> String:
	var selected_id: String = ""
	var selected_cost: int = 2147483647
	for unit_id in allowed_ids:
		var blueprint: CharacterBlueprint = blueprint_by_id.get(unit_id) as CharacterBlueprint
		if blueprint == null:
			continue
		if blueprint.spawn_cost < selected_cost:
			selected_cost = blueprint.spawn_cost
			selected_id = unit_id
	return selected_id

static func _filter_comp_to_available_ids(comp: Dictionary, blueprint_by_id: Dictionary) -> Dictionary:
	var filtered: Dictionary = {}
	for key_variant in comp.keys():
		var unit_id: String = str(key_variant)
		var blueprint: CharacterBlueprint = blueprint_by_id.get(unit_id) as CharacterBlueprint
		if blueprint == null:
			continue
		filtered[unit_id] = int(comp.get(unit_id, 0))
	return filtered

static func _get_comp_units(comp: Dictionary) -> int:
	var total_units: int = 0
	for key_variant in comp.keys():
		var unit_id: String = str(key_variant)
		total_units += int(comp.get(unit_id, 0))
	return total_units

static func _get_comp_cost(comp: Dictionary, blueprint_by_id: Dictionary) -> int:
	var total_cost: int = 0
	for key_variant in comp.keys():
		var unit_id: String = str(key_variant)
		var count: int = int(comp.get(unit_id, 0))
		if count <= 0:
			continue
		var blueprint: CharacterBlueprint = blueprint_by_id.get(unit_id) as CharacterBlueprint
		if blueprint != null:
			total_cost += blueprint.spawn_cost * count
	return total_cost

static func _dict_keys_as_strings(comp: Dictionary) -> Array[String]:
	var ids: Array[String] = []
	for key_variant in comp.keys():
		ids.append(str(key_variant))
	return ids

static func _get_cheapest_cost_from_ids(allowed_ids: Array[String], blueprint_by_id: Dictionary) -> int:
	var cheapest_cost: int = 2147483647
	for unit_id in allowed_ids:
		var blueprint: CharacterBlueprint = blueprint_by_id.get(unit_id) as CharacterBlueprint
		if blueprint == null:
			continue
		if blueprint.spawn_cost < cheapest_cost:
			cheapest_cost = blueprint.spawn_cost
	if cheapest_cost == 2147483647:
		return 0
	return cheapest_cost
