extends Node3D

var _char_scn : PackedScene = preload("res://scenes/character.tscn")
var _deploy_pod_scn : PackedScene = preload("res://scenes/deploy_pod.tscn")
const UPGRADE_JSON_PATH: String = "res://doc/upgrades.json"

@onready var _nav_region : NavigationRegion3D = $NavRegion
@onready var _spawn_timer : Timer = $SpawnTimer
@onready var _main_ui : MainUI = $UI

var _chars : Array[Character] = []
var _team_active := {
	Character.Team.RED: 0,
	Character.Team.BLUE: 0,
}
var _team_pending := {
	Character.Team.RED: 0,
	Character.Team.BLUE: 0,
}
var _team_reserve := {
	Character.Team.RED: 100,
	Character.Team.BLUE: 100,
}
var _team_comp_by_id := {
	Character.Team.RED: {},
	Character.Team.BLUE: {},
}
var _team_total := {
	Character.Team.RED: 0,
	Character.Team.BLUE: 0,
}
var _blueprint_by_id: Dictionary = {}
var _blueprint_kd_by_id: Dictionary = {}
var _blueprint_kd_path: String = "res://doc/blueprint_kd.json"
var _match_ended: bool = false
var _final_credit_after_reward: int = 0
var _team_upgrade_effects := {
	Character.Team.RED: {},
	Character.Team.BLUE: {},
}
var _upgrade_effects_by_id: Dictionary = {}

func _ready() -> void:
	_load_upgrade_effects_from_json()
	_load_blueprints()
	_init_team_compositions()
	_load_blueprint_kd()

	for team in _team_reserve.keys():
		_main_ui.set_count(team, _team_reserve[team], _team_active[team])
		
	_spawn_timer.start()

func _physics_process(_delta: float) -> void:
	_update_red_team_visibility()

func spawn_char(post : Vector3, team : Character.Team):
	var list : Array = _chars.filter(func (c): return c != null and not c.visible)
	var new_char : Character = list[0] if list.size() > 0 else null
	
	if new_char == null:
		new_char = _char_scn.instantiate()
		
		new_char.connect('death', _on_char_death)
		get_tree().current_scene.add_child(new_char)
		_chars.append(new_char)
	else:
		new_char.visible = true
	
	post.y = 0
	new_char._target = null
	new_char.set_team(team)
	new_char.make_visual_materials_unique()
	var unit_id := _consume_next_unit_id(team)
	new_char.set_blueprint_id(unit_id)
	var blueprint := _get_blueprint_by_id(unit_id)
	if blueprint != null:
		new_char.apply_team_build(blueprint.stats)
	var team_upgrade_effects: Dictionary = (_team_upgrade_effects.get(team, {}) as Dictionary).duplicate(true)
	new_char.set_combat_upgrades(team_upgrade_effects)
	new_char.reset_stats()
	new_char.global_position = post
	
	return new_char

func wait(seconds : float = 1.0):
	return get_tree().create_timer(seconds).timeout

func spawn_chars():
	
	# max 10 chars (5 per team) at a time
	var teams = [Character.Team.RED, Character.Team.BLUE]
	var max_count_per_team = 5
	
	var existing_posts: Array = []  # store previous spawn points
	
	for team in teams:
		_team_active[team] = get_visible_team_count(team)
		var cur_active = _team_active[team] + _team_pending[team]
		
		# reach max per team or no more reserved to spawn with
		if cur_active >= max_count_per_team or _team_reserve[team] == 0:
			continue
			
		var available_slots = max_count_per_team - cur_active
		if available_slots <= 0:
			continue
		
		var spawn_count = min(randi_range(1, available_slots), _team_reserve[team])
		
		#var team_label = 'red' if team == Character.Team.RED else 'blue'
		#print(team_label + ' ' + str(max_count) + ' ' + str(cur_active))
				
		for i in range(spawn_count):
			# get random spawn point
			var rand_post = get_rand_post(existing_posts)
			var post = rand_post[0]
			
			# existing_posts = rand_post[1]
			
			var pod : DeployPod = _deploy_pod_scn.instantiate()
				
			pod.global_position = post + Vector3(0, 30, 0)
			pod.set_team(team)
			
			pod.set_spawn_callable(func():
				_team_pending[team] = max(_team_pending[team] - 1, 0)
				spawn_char(post, team)
				_team_active[team] = get_visible_team_count(team)
			)
			
			_team_pending[team] += 1
			_team_reserve[team] -= 1
			
			get_tree().current_scene.add_child(pod)
			await wait(.1)
		

	# restart timer
	_spawn_timer.wait_time = randf_range(1, 3)
	_spawn_timer.start()

func get_rand_post(existing_posts : Array) -> Array:
	var rid = _nav_region.get_navigation_map()
	var post: Vector3 = Vector3.ZERO
	var min_dist := 5.0
	var tries := 0
	
	while tries < 10:
		post = NavigationServer3D.map_get_random_point(rid, 1, false)
		
		var too_close := false
		
		for p in existing_posts:
			if p.distance_to(post) < min_dist:
				too_close = true
				break
		if not too_close:
			break
		tries += 1
	
	existing_posts.append(post)
	
	return [post, existing_posts]

func get_visible_team_count(team: Character.Team) -> int:
	var count := 0
	for c in _chars:
		if c != null and c.visible and c._team == team:
			count += 1
	return count

func _update_red_team_visibility() -> void:
	var blue_chars: Array[Character] = []
	var red_chars: Array[Character] = []

	for c in _chars:
		if c == null or not c.visible:
			continue
		if c._team == Character.Team.BLUE:
			blue_chars.append(c)
		elif c._team == Character.Team.RED:
			red_chars.append(c)

	for red_char in red_chars:
		var detected := false
		for blue_char in blue_chars:
			if blue_char.is_detecting(red_char):
				detected = true
				break

		if detected:
			red_char.set_detection_outline(true)
		else:
			red_char.set_detection_outline(false)

func _init_team_compositions() -> void:
	var blue_comp: Dictionary = {}
	var red_comp: Dictionary = {}
	var blue_owned_upgrades: Dictionary = {}
	var mode: String = "calculated"
	var setup := get_node_or_null("/root/MatchSetup")

	if setup != null and setup.has_method("has_data") and setup.has_data():
		blue_comp = setup.blue_composition_by_id.duplicate(true)
		red_comp = setup.red_composition_by_id.duplicate(true)
		if setup.get("blue_owned_upgrades") is Dictionary:
			blue_owned_upgrades = (setup.get("blue_owned_upgrades") as Dictionary).duplicate(true)
		mode = str(setup.enemy_mode)
		if setup.has_method("clear"):
			setup.clear()

	_blueprint_kd_path = _resolve_kd_path(mode)

	_team_comp_by_id[Character.Team.BLUE] = blue_comp
	_team_comp_by_id[Character.Team.RED] = red_comp
	_team_reserve[Character.Team.BLUE] = _get_comp_units(blue_comp)
	_team_reserve[Character.Team.RED] = _get_comp_units(red_comp)
	_team_total[Character.Team.BLUE] = _team_reserve[Character.Team.BLUE]
	_team_total[Character.Team.RED] = _team_reserve[Character.Team.RED]
	_team_upgrade_effects[Character.Team.BLUE] = _compose_upgrade_effects(blue_owned_upgrades)
	_team_upgrade_effects[Character.Team.RED] = {}

func _compose_upgrade_effects(owned_upgrades: Dictionary) -> Dictionary:
	var effects: Dictionary = {}
	
	for key_variant in owned_upgrades.keys():
		var upgrade_id: String = str(key_variant)
		
		if not bool(owned_upgrades.get(upgrade_id, false)):
			continue
			
		var effect_variant: Variant = _upgrade_effects_by_id.get(upgrade_id, null)
		
		if not (effect_variant is Dictionary):
			continue
			
		var effect_dict: Dictionary = effect_variant as Dictionary
		
		for effect_key_variant in effect_dict.keys():
			var effect_key: String = str(effect_key_variant)
			effects[effect_key] = effect_dict.get(effect_key)
			
	return effects

func _load_upgrade_effects_from_json() -> void:
	_upgrade_effects_by_id.clear()
	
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
			
		var entry: Dictionary = entry_variant as Dictionary
		var upgrade_id: String = str(entry.get("id", ""))
		
		if upgrade_id == "":
			continue
			
		var effects_variant: Variant = entry.get("effects", {})
		
		if not (effects_variant is Dictionary):
			continue
			
		_upgrade_effects_by_id[upgrade_id] = (effects_variant as Dictionary).duplicate(true)

func _resolve_kd_path(mode: String) -> String:
	if mode == "mirror":
		return "res://doc/blueprint_kd_mirror_test.json"
		
	return "res://doc/blueprint_kd.json"

func _get_comp_units(comp: Dictionary) -> int:
	var total := 0
	for key_variant in comp.keys():
		total += max(int(comp.get(str(key_variant), 0)), 0)
	return total

func _consume_next_unit_id(team: Character.Team) -> String:
	var comp: Dictionary = _team_comp_by_id[team]
	var total := _get_comp_units(comp)
	if total <= 0:
		return ""

	var pick := randi_range(1, total)
	var ids: Array[String] = []
	for key_variant in comp.keys():
		ids.append(str(key_variant))
	ids.sort()

	for unit_id in ids:
		var count := int(comp.get(unit_id, 0))
		if count <= 0:
			continue
		pick -= count
		if pick <= 0:
			comp[unit_id] = count - 1
			_team_comp_by_id[team] = comp
			return unit_id

	return ""

func _load_blueprints() -> void:
	_blueprint_by_id.clear()
	for blueprint_path in _get_blueprint_paths("res://resources/blueprints"):
		var blueprint: CharacterBlueprint = ResourceLoader.load(blueprint_path) as CharacterBlueprint
		if blueprint == null or blueprint.id == "":
			continue
		_blueprint_by_id[blueprint.id] = blueprint

func _load_blueprint_kd() -> void:
	_blueprint_kd_by_id.clear()

	if FileAccess.file_exists(_blueprint_kd_path):
		var file := FileAccess.open(_blueprint_kd_path, FileAccess.READ)
		if file != null:
			var parsed: Variant = JSON.parse_string(file.get_as_text())
			if parsed is Dictionary:
				_blueprint_kd_by_id = (parsed as Dictionary).duplicate(true)

	for key_variant in _blueprint_by_id.keys():
		_ensure_blueprint_kd_entry(str(key_variant))

	_save_blueprint_kd()

func _save_blueprint_kd() -> void:
	var file := FileAccess.open(_blueprint_kd_path, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(_blueprint_kd_by_id))

func reset_kd_stats() -> void:
	_blueprint_kd_by_id.clear()
	for key_variant in _blueprint_by_id.keys():
		_ensure_blueprint_kd_entry(str(key_variant))
	_save_blueprint_kd()

func _ensure_blueprint_kd_entry(blueprint_id: String) -> void:
	if blueprint_id == "":
		return
	var entry_variant: Variant = _blueprint_kd_by_id.get(blueprint_id)
	if entry_variant is Dictionary:
		var entry: Dictionary = entry_variant
		if not entry.has("kills"):
			entry["kills"] = 0
		if not entry.has("deaths"):
			entry["deaths"] = 0
		_blueprint_kd_by_id[blueprint_id] = entry
	else:
		_blueprint_kd_by_id[blueprint_id] = {"kills": 0, "deaths": 0}

func _record_kd(victim_blueprint_id: String, killer_blueprint_id: String) -> void:
	if victim_blueprint_id != "":
		_ensure_blueprint_kd_entry(victim_blueprint_id)
		var victim_entry: Dictionary = _blueprint_kd_by_id[victim_blueprint_id]
		victim_entry["deaths"] = int(victim_entry.get("deaths", 0)) + 1
		_blueprint_kd_by_id[victim_blueprint_id] = victim_entry

	if killer_blueprint_id != "":
		_ensure_blueprint_kd_entry(killer_blueprint_id)
		var killer_entry: Dictionary = _blueprint_kd_by_id[killer_blueprint_id]
		killer_entry["kills"] = int(killer_entry.get("kills", 0)) + 1
		_blueprint_kd_by_id[killer_blueprint_id] = killer_entry

	_save_blueprint_kd()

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

func _get_blueprint_by_id(unit_id: String) -> CharacterBlueprint:
	if unit_id == "":
		return null
	var blueprint_variant: Variant = _blueprint_by_id.get(unit_id)
	return blueprint_variant as CharacterBlueprint

func _on_char_death(chara : Character, killer_blueprint_id: String = ""):
	var team = chara._team
	_record_kd(chara._blueprint_id, killer_blueprint_id)
	# var store = _team_reserve[team]
	
	_team_active[team] = get_visible_team_count(team)
	
	#_team_reserve[team] = max(store - 1, 0)
	
	_main_ui.set_count(team, _team_reserve[team], _team_active[team])
	_check_match_end()
	
func _on_spawn_timer_timeout() -> void:
	if _match_ended:
		return
	await spawn_chars()
	
	# update UI
	for team in _team_reserve.keys():
		_main_ui.set_count(team, _team_reserve[team], _team_active[team])
	_check_match_end()

func _get_team_remaining(team: Character.Team) -> int:
	return int(_team_active.get(team, 0)) + int(_team_reserve.get(team, 0)) + int(_team_pending.get(team, 0))

func _check_match_end() -> void:
	if _match_ended:
		return

	var red_remaining: int = _get_team_remaining(Character.Team.RED)
	var blue_remaining: int = _get_team_remaining(Character.Team.BLUE)
	if red_remaining > 0 and blue_remaining > 0:
		return

	_match_ended = true
	_spawn_timer.stop()
	_store_surviving_blue_team()

	var player_team: int = Character.Team.BLUE
	var enemy_team: int = Character.Team.RED
	var player_won: bool = red_remaining <= 0 and blue_remaining > 0
	if player_won:
		_increment_round_counter()

	var guaranteed_income: int = 100
	var enemy_destroyed_count: int = maxi(int(_team_total.get(enemy_team, 0)) - _get_team_remaining(enemy_team), 0)
	var enemy_destroyed_income: int = enemy_destroyed_count * 10
	var friendly_survived_count: int = maxi(_get_team_remaining(player_team), 0)
	var friendly_survived_income: int = friendly_survived_count * 5
	var victory_bonus: int = 50 if player_won else 0
	var time_modifier: int = 0

	var total_reward: int = guaranteed_income \
		+ enemy_destroyed_income \
		+ friendly_survived_income \
		+ victory_bonus \
		+ time_modifier
	_apply_post_match_credit(total_reward)

	var lines: Array[String] = [
		"Post Match - " + ("Victory" if player_won else "Defeat"),
		"",
		"Guaranteed Income = %d" % guaranteed_income,
		"Enemy Destroyed (%d) = %d" % [enemy_destroyed_count, enemy_destroyed_income],
		"Friendly Survived (%d) = %d" % [friendly_survived_count, friendly_survived_income],
		"Victory Bonus = %d" % victory_bonus,
		"Time Modifier = %+d" % time_modifier,
		"",
		"Total Reward = %d" % total_reward,
	]
	_main_ui.open_post_match_panel(lines)

func _store_surviving_blue_team() -> void:
	var setup: Node = get_node_or_null("/root/MatchSetup")
	if setup == null:
		return
	if not setup.has_method("set_surviving_blue_composition"):
		return

	var survivors: Dictionary = _team_comp_by_id[Character.Team.BLUE].duplicate(true)

	for c in _chars:
		if c == null or not c.visible:
			continue
		if c._team != Character.Team.BLUE:
			continue
		if c._blueprint_id == "":
			continue
		survivors[c._blueprint_id] = int(survivors.get(c._blueprint_id, 0)) + 1

	setup.call("set_surviving_blue_composition", survivors)

func _increment_round_counter() -> void:
	var setup: Node = get_node_or_null("/root/MatchSetup")
	if setup == null:
		return
	if setup.has_method("increment_round"):
		setup.call("increment_round")

	var wallet: Node = get_node_or_null("/root/PlayerWallet")
	if wallet != null and wallet.has_method("increment_round"):
		wallet.call("increment_round")

func _apply_post_match_credit(total_reward: int) -> int:
	var wallet: Node = get_node_or_null("/root/PlayerWallet")
	if wallet != null and wallet.has_method("add_credit"):
		_final_credit_after_reward = int(wallet.call("add_credit", total_reward))
		return _final_credit_after_reward

	# Fallback if autoload is missing.
	_final_credit_after_reward = maxi(_final_credit_after_reward + total_reward, 0)
	return _final_credit_after_reward
