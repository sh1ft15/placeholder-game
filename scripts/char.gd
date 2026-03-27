extends CharacterBody3D
class_name Character

enum Team {
	RED,
	BLUE,
	NEUTRAL
}

signal death(chara, killer_blueprint_id)

@export var _bullet_scene : PackedScene = preload("res://scenes/bullet.tscn")
@export var _shoot_range : float = 6.5
@export var _detect_range : float = 8.0

@onready var _nav_agent = $NavAgent
@onready var _shoot_timer : Timer = $ShootTimer
@onready var _muzzle : Muzzle = $Muzzle
@onready var _hit_particle : CPUParticles3D = $HitBox/Particle
@onready var _hit_label : Label3D = $HitBox/Label

@onready var _body_mesh : MeshInstance3D = $Mesh
@onready var _armor_mesh : MeshInstance3D = $Mesh/Armor
@onready var _team_mesh : MeshInstance3D = $Mesh/Team

# blueprint markers, use to differentiate between blueprint classes
@onready var _bp_light_mesh : MeshInstance3D = $Mesh/Blueprint/Light
@onready var _bp_medium_mesh : MeshInstance3D = $Mesh/Blueprint/Medium
@onready var _bp_heavy_mesh : MeshInstance3D = $Mesh/Blueprint/Heavy

# blueprint marker outlines
@onready var _bp_light_outline : MeshInstance3D = $Mesh/Blueprint/Light/Outline
@onready var _bp_medium_outline : MeshInstance3D = $Mesh/Blueprint/Medium/Outline
@onready var _bp_heavy_outline : MeshInstance3D = $Mesh/Blueprint/Heavy/Outline

# outlines
@onready var _body_mesh_outline : MeshInstance3D = $Mesh/Outline
@onready var _armor_mesh_outline : MeshInstance3D = $Mesh/Armor/Outline
@onready var _team_mesh_outline : MeshInstance3D = $Mesh/Team/Outline
@onready var _health_bar_root: Node3D = $HealthBar
@onready var _health_bar_sprite: Sprite3D = $HealthBar/Sprite3D
@onready var _health_bar_viewport: SubViewport = $HealthBar/SubViewport
@onready var _health_bar_progress: ProgressBar = $HealthBar/SubViewport/Root/Row/Bars/HealthBar
@onready var _armor_bar_progress: ProgressBar = $HealthBar/SubViewport/Root/Row/Bars/ArmorBar
@onready var _ammo_label: Label = $HealthBar/SubViewport/Root/Row/AmmoLabel


var _team : Team
var _blueprint_id: String = ""
var _last_attacker_blueprint_id: String = ""
var _combat_upgrades: Dictionary = {}
var _target : Character = null
var _move_speed : float = 5
var _fire_rate : float = 1.0
var _aim_speed : float = 8.0
var _last_target_post : Vector3

# Wander destination and repick cooldown when no target is available.
var _wander_target : Vector3 = Vector3.ZERO
var _next_wander_time : float = 0.0

# Shooting cadence state.
var _can_shoot = true
var _shots_since_reload: int = 0
var _bullet_count: int = 12
var _base_shot_delay: float = 0.25
var _reload_time: float = 1.2

# Core health/armor state.
var _health = 10
var _armor = 10
var _max_health : int = 10
var _max_armor : int = 10

# Temporary control state.
var _is_knockback := false

# LOS grace keeps shooting stable when sight flickers for a few frames.
var _los_grace_left : float = 0.0
var _los_grace_time : float = 0.35

# Evasion on-hit state and tuning.
var _evasion_left : float = 0.0
var _evasion_from : Vector3 = Vector3.ZERO
var _evasion_time : float = 0.55
var _evasion_strength : float = 4.0
var _evasion_angle_deg : float = 90.0
var _evasion_chance : float = 0.5 # 0.4 - 0.7 should be safer
var _evasion_side : float = 1.0

# Brief post-shot rotation lock.
var _shoot_lock_left : float = 0.0
# Minimum facing alignment required for visual aim lock.
var _aim_lock_dot_threshold : float = 0.985

var _detected_outline_color: Color = Color(1.0, 0.2, 0.2, 1.0)
var _undetected_outline_color: Color = Color(0.45, 0.45, 0.45, 1.0)
var _outline_enabled := false

func _ready() -> void:
	_muzzle.parent = self
	if _health_bar_sprite != null and _health_bar_viewport != null:
		_health_bar_sprite.texture = _health_bar_viewport.get_texture()
	_update_health_bar()
	_update_blueprint_marker_visual()

func make_visual_materials_unique() -> void:
	_duplicate_mesh_materials(_body_mesh)
	_duplicate_mesh_materials(_armor_mesh)
	_duplicate_mesh_materials(_team_mesh)
	_duplicate_mesh_materials(_bp_light_mesh)
	_duplicate_mesh_materials(_bp_medium_mesh)
	_duplicate_mesh_materials(_bp_heavy_mesh)
	_duplicate_mesh_materials(_body_mesh_outline)
	_duplicate_mesh_materials(_armor_mesh_outline)
	_duplicate_mesh_materials(_team_mesh_outline)
	_duplicate_mesh_materials(_bp_light_outline)
	_duplicate_mesh_materials(_bp_medium_outline)
	_duplicate_mesh_materials(_bp_heavy_outline)

func _duplicate_mesh_materials(mesh_inst: MeshInstance3D) -> void:
	if mesh_inst == null or mesh_inst.mesh == null:
		return

	var surface_count: int = mesh_inst.mesh.get_surface_count()
	for i in range(surface_count):
		var active_mat: Material = mesh_inst.get_active_material(i)
		var source_mat: Material = active_mat if active_mat != null else mesh_inst.mesh.surface_get_material(i)
		if source_mat == null:
			continue
		mesh_inst.set_surface_override_material(i, source_mat.duplicate(true))
	
func _physics_process(delta: float) -> void:
	# timers
	_los_grace_left = max(_los_grace_left - delta, 0.0)
	_evasion_left = max(_evasion_left - delta, 0.0)
	_shoot_lock_left = max(_shoot_lock_left - delta, 0.0)

	if not visible:
		_nav_agent.target_position = global_position
		_nav_agent.set_velocity(Vector3.ZERO)
		return

	# target validity (handles queue_free too)
	if _target == null or not _target.visible:
		search_target()
		
		if _target == null:
			wander(delta)
			return

	# rotate
	var face_dir = global_position.direction_to(_target.global_position)
	
	if _shoot_lock_left <= 0.0:
		rotate_toward_direction(face_dir, delta)

	# decide action
	var target_pos = _target.global_position
	var dist = global_position.distance_to(target_pos)
	var should_move := false
	var clear_shot := dist <= _detect_range and has_clear_shot(_target)
	var can_fire := clear_shot and is_aim_locked_on_target(_target)
	
	if _is_knockback:
		should_move = true
	elif _evasion_left > 0.0:
		move_away_from(
			_evasion_from, 
			_evasion_strength, 
			_evasion_angle_deg * _evasion_side
		)
		should_move = true
			
	elif dist <= _detect_range:
		if clear_shot:
			_los_grace_left = _los_grace_time

		if dist < _shoot_range:
			move_away_from(target_pos, 4.0)
			should_move = true
		elif not clear_shot and _los_grace_left <= 0.0:
			follow_character(target_pos)
			should_move = true
	else:
		follow_character(target_pos)
		should_move = true

	if can_fire:
		shoot_normal_bullet(_target)
		
	# apply velocity only if moving
	if should_move :
		var next_pos: Vector3 = _nav_agent.get_next_path_position()
		var v: Vector3 = global_position.direction_to(next_pos) * _move_speed
		_nav_agent.set_velocity(v)
	else:
		_nav_agent.set_velocity(Vector3.ZERO)
		
func search_target():
	set_target(get_nearest_character())

func wander(delta: float) -> void:
	_next_wander_time -= delta

	var reached := global_position.distance_to(_wander_target) < 1.0
	if _wander_target == Vector3.ZERO or reached or _next_wander_time <= 0.0:
		var nav_map = _nav_agent.get_navigation_map()
		_wander_target = NavigationServer3D.map_get_random_point(nav_map, 1, true)
		_next_wander_time = randf_range(1.5, 3.5)
		_nav_agent.target_position = _wander_target

	var next_pos: Vector3 = _nav_agent.get_next_path_position()
	var dir := global_position.direction_to(next_pos)
	if dir.length() > 0.01:
		rotate_toward_direction(dir, delta)
		_nav_agent.set_velocity(dir * _move_speed)
	else:
		_nav_agent.set_velocity(Vector3.ZERO)
	
func set_target(target : Character):
	_target = target
	_muzzle.target = target
	if target == null:
		_shots_since_reload = 0
		_update_health_bar()
	if target != null:
		_wander_target = Vector3.ZERO
		_next_wander_time = 0.0

func apply_team_build(build: Dictionary) -> void:
	_detect_range = max(float(build.get("detect_range", _detect_range)), 0.0)
	_shoot_range = max(float(build.get("shoot_range", _shoot_range)), 0.0)
	_evasion_chance = clampf(float(build.get("evasion_chance", _evasion_chance)), 0.0, 1.0)
	_move_speed = max(float(build.get("move_speed", _move_speed)), 0.0)
	_fire_rate = max(float(build.get("fire_rate", _fire_rate)), 0.1)
	_aim_speed = max(float(build.get("aim_speed", _aim_speed)), 0.1)
	_bullet_count = max(int(build.get("bullet_count", _bullet_count)), 1)
	_reload_time = max(float(build.get("reload_time", _reload_time)), 0.1)
	_max_health = max(int(build.get("health", _max_health)), 1)
	_max_armor = max(int(build.get("armor", _max_armor)), 0)
	_update_health_bar()

func get_aim_speed() -> float:
	return _aim_speed

func reset_stats() -> void:
	_health = _max_health
	_last_attacker_blueprint_id = ""
	_shots_since_reload = 0
	reset_armor()
	_update_health_bar()

func set_blueprint_id(blueprint_id: String) -> void:
	_blueprint_id = blueprint_id
	_update_blueprint_marker_visual()

func set_combat_upgrades(upgrades: Dictionary) -> void:
	_combat_upgrades = upgrades.duplicate(true)

func set_team(team : Team):
	var mesh : MeshInstance3D = get_node("Mesh/Team")
	var mat : Material = mesh.get_active_material(0).duplicate(true)
	
	_team = team
	
	if team == Team.BLUE:
		mat.set("albedo_color", Color(0.0, 0.0, 1.0, 0.7))
	elif team == Team.RED:
		mat.set("albedo_color", Color(1.0, 0.0, 0.0, 0.7))
	else:
		mat.set("albedo_color", Color(1.0, 1.0, 1.0, 0.7))
	
	mesh.set_surface_override_material(0, mat)
	if team == Team.RED:
		set_detection_outline(false)
	elif team == Team.BLUE:
		_set_outline_color(Color(0.2, 0.45, 1.0, 1.0))
		_set_outline_visible(true)
	else:
		_set_outline_color(Color(1.0, 1.0, 1.0, 1.0))
		_set_outline_visible(true)

func is_detecting(target: Character) -> bool:
	if target == null or not visible or not target.visible:
		return false
	if _team == target._team:
		return false
	return global_position.distance_to(target.global_position) <= _detect_range

func set_detection_outline(enabled: bool) -> void:
	if _team != Team.RED:
		enabled = false
	_outline_enabled = enabled
	_set_outline_visible(_team == Team.RED)

	if _team == Team.RED:
		if _outline_enabled:
			_set_outline_color(_detected_outline_color)
		else:
			_set_outline_color(_undetected_outline_color)

func _set_outline_visible(visible: bool) -> void:
	for outline_mesh in _get_outline_meshes():
		if outline_mesh != null:
			outline_mesh.visible = visible

func _set_outline_color(color: Color) -> void:
	for outline_mesh in _get_outline_meshes():
		if outline_mesh == null or outline_mesh.mesh == null:
			continue
		var surface_count: int = outline_mesh.mesh.get_surface_count()
		for i in range(surface_count):
			var mat: BaseMaterial3D = outline_mesh.get_active_material(i) as BaseMaterial3D
			if mat == null:
				continue
			mat.albedo_color = color

func _get_outline_meshes() -> Array[MeshInstance3D]:
	return [
		_body_mesh_outline,
		_armor_mesh_outline,
		_team_mesh_outline,
		_bp_light_outline,
		_bp_medium_outline,
		_bp_heavy_outline,
	]

func _update_blueprint_marker_visual() -> void:
	var marker_class: String = _get_blueprint_marker_class(_blueprint_id)

	if _bp_light_mesh != null:
		_bp_light_mesh.visible = marker_class == "light"
	if _bp_medium_mesh != null:
		_bp_medium_mesh.visible = marker_class == "medium"
	if _bp_heavy_mesh != null:
		_bp_heavy_mesh.visible = marker_class == "heavy"

func _get_blueprint_marker_class(blueprint_id: String) -> String:
	var id := blueprint_id.strip_edges().to_lower()
	if id == "light" or id.begins_with("light_"):
		return "light"
	if id == "medium" or id.begins_with("medium_"):
		return "medium"
	if id == "heavy" or id.begins_with("heavy_"):
		return "heavy"
	return ""

func toggle_knockback(post):
	_is_knockback = true
	move_away_from(post, 8)
	
	if _armor > 0:
		update_armor(-1)
	else:
		update_health(-1)
		
	await get_tree().create_timer(1).timeout
	_is_knockback = false
	
func follow_character(target_post: Vector3):
	if _last_target_post == Vector3.ZERO or target_post.distance_to(_last_target_post) > 0.5:
		_nav_agent.target_position = target_post
		_last_target_post = target_post

func move_away_from(target_pos: Vector3, strength: float = 4.0, angle_deg: float = 0.0) -> void:
	var away_dir = global_position - target_pos
	
	away_dir.y = 0.0
	
	if away_dir.length() < 0.01:
		away_dir = -global_transform.basis.z
		
	away_dir = away_dir.normalized()
	
	if absf(angle_deg) > 0.01:
		away_dir = away_dir.rotated(Vector3.UP, deg_to_rad(angle_deg))

	var desired_pos = global_position + away_dir * strength

	# Snap to closest point on nav mesh
	var closest_point = NavigationServer3D.map_get_closest_point(
		_nav_agent.get_navigation_map(), 
		desired_pos
	)
	
	# Check if valid
	if closest_point == Vector3.ZERO:
		# fallback: just move in the raw direction
		closest_point = desired_pos

	_nav_agent.target_position = closest_point
		
func rotate_toward_direction(direction: Vector3, delta: float):
	if direction.length() < 0.01:
		return

	direction.y = 0
	
	var target_transform = global_transform.looking_at(global_position + direction, Vector3.UP)
	var turn_weight: float = clampf(delta * _aim_speed, 0.0, 1.0)
	global_transform = global_transform.interpolate_with(target_transform, turn_weight)

func shoot_normal_bullet(target: Node3D):
	if not _can_shoot or not target.visible:
		return

	var bullet : Bullet = _bullet_scene.instantiate()
	var dir = -_muzzle.global_transform.basis.z
	
	# rotate_muzzle_by_angle(_muzzle, 10.0)

	# Spawn at muzzle
	bullet.global_position = _muzzle.get_child(0).global_position

	dir = apply_random_spread(dir, 3)

	# USE MUZZLE FORWARD DIRECTION (includes X pitch)
	bullet.direction = dir
	bullet.shooter_blueprint_id = _blueprint_id
	bullet.shooter_team = int(_team)

	# ADD TO TREE AFTER direction is set
	get_parent().add_child(bullet)

	_can_shoot = false
	_shoot_lock_left = 0.2
	_shots_since_reload += 1

	if _shots_since_reload >= _bullet_count:
		_shots_since_reload = _bullet_count
		_shoot_timer.wait_time = _reload_time
	else:
		_shoot_timer.wait_time = _base_shot_delay / _fire_rate
		
	_shoot_timer.start()
	_update_health_bar()

func get_nearest_character() -> Character:
	var characters = get_tree().get_nodes_in_group("character")
	var nearest: Character = null
	var nearest_dist := _detect_range

	for c : Character in characters:
		if c == self or not c.visible or c._team == _team:
			continue

		var dist := global_position.distance_to(c.global_position)
		if dist > _detect_range:
			continue

		if dist < nearest_dist:
			nearest_dist = dist
			nearest = c
	
	return nearest

func rotate_muzzle_by_angle(muzzle: Node3D, angle_degrees: float):
	muzzle.rotation_degrees.x = angle_degrees

func apply_random_spread(dir: Vector3, spread_deg: float) -> Vector3:
	var yaw = deg_to_rad(randf_range(-spread_deg, spread_deg))
	var pitch = deg_to_rad(randf_range(-spread_deg, spread_deg))

	# rotate around Y (left/right)
	dir = dir.rotated(Vector3.UP, yaw)

	# rotate around local X (up/down)
	var right = dir.cross(Vector3.UP).normalized()
	
	dir = dir.rotated(right, pitch)

	return dir.normalized()

# Checks if a direct shot line from muzzle to target is unobstructed by bodies.
func has_clear_shot(target: Character) -> bool:
	if target == null or not target.visible:
		return false

	var from = _muzzle.get_child(0).global_position
	var to := target.global_position + Vector3(0, 1.0, 0)
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	query.exclude = [self]

	var result := get_world_3d().direct_space_state.intersect_ray(query)
	if result.is_empty():
		return false

	var hit = result.get("collider")
	if hit == null:
		return false

	# Handle child colliders and both area/body hits.
	return hit == target or hit.is_ancestor_of(target) or target.is_ancestor_of(hit)

func has_line_of_sight(target: Character) -> bool:
	return has_clear_shot(target)

func is_aim_locked_on_target(target: Character) -> bool:
	if target == null or not target.visible:
		return false
		
	if _shoot_lock_left > 0.0:
		return false

	var to_target := target.global_position - global_position
	
	to_target.y = 0.0
	
	if to_target.length() < 0.01:
		return true
		
	to_target = to_target.normalized()

	var forward := -global_transform.basis.z
	
	forward.y = 0.0
	
	if forward.length() < 0.01:
		return false
		
	forward = forward.normalized()

	return forward.dot(to_target) >= _aim_lock_dot_threshold

func react_to_hit(body: Node3D) -> void:
	if randf() > _evasion_chance:
		return

	# Avoid direction snapping every frame when multiple bullets land quickly.
	if _evasion_left > 0.15:
		return

	var from_pos := body.global_position
	if body is Bullet and body.direction.length() > 0.01:
		# Estimate shot origin from projectile travel direction.
		from_pos = global_position - body.direction.normalized() * 4.0

	_evasion_side = -1.0 if randf() < 0.5 else 1.0
	_evasion_from = from_pos
	_evasion_left = _evasion_time

func update_health(num : float, attacker_blueprint_id: String = ""):
	if attacker_blueprint_id != "":
		_last_attacker_blueprint_id = attacker_blueprint_id

	_health = max(_health + num, 0)
	_update_health_bar()
	
	toggle_hit_label(num)
	
	if _health <= 0:
		self.visible = false
		_muzzle.target = null
		global_position.y = -100 # go below
		emit_signal("death", self, _last_attacker_blueprint_id)

func _update_health_bar() -> void:
	if _health_bar_progress == null or _armor_bar_progress == null or _ammo_label == null or _health_bar_root == null:
		return

	var max_health_safe: int = maxi(_max_health, 1)
	var max_armor_safe: int = maxi(_max_armor, 1)
	var ammo_left: int = maxi(_bullet_count - _shots_since_reload, 0)
	
	_health_bar_root.visible = visible and _health > 0
	
	_health_bar_progress.max_value = float(max_health_safe)
	_health_bar_progress.value = float(_health)
	
	_armor_bar_progress.max_value = float(max_armor_safe)
	_armor_bar_progress.value = float(_armor)
	
	_ammo_label.text = str(ammo_left)
		
func reset_armor():
	_armor = _max_armor
	_armor_mesh.visible = _armor > 0
	_update_health_bar()
		
func update_armor(num : float):
	_armor = max(_armor + num, 0)
	
	if _armor <= 0:
		_armor_mesh.visible = false
	_update_health_bar()
	
func toggle_hit_label(num: float):
	_hit_label.text = str(roundi(num))
	_hit_label.position = Vector3(0,0,0)
	
	var t = create_tween()
	var post_y = _hit_label.position.y + 3.0
	
	# move upward
	t.tween_property(
		_hit_label, "position:y", post_y, 0.5
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	
	await t.finished
	
	_hit_label.text = ""

###### listeners

func _on_nav_agent_velocity_computed(safe_velocity: Vector3) -> void:
	velocity = safe_velocity
	velocity.y = 0
	move_and_slide()

func _on_shoot_timer_timeout() -> void:
	if _shots_since_reload >= _bullet_count:
		_shots_since_reload = 0
	_can_shoot = true
	_update_health_bar()

# for normal bullet hitting the player
func _on_hit_box_body_entered(body: Node3D) -> void:
	if _armor > 0: 
		return

	var attacker_blueprint_id := ""
	if body is Bullet:
		var bullet_body: Bullet = body as Bullet
		
		attacker_blueprint_id = bullet_body.shooter_blueprint_id
		
	react_to_hit(body)
	
	if body is Bullet:
		body.queue_free()
		
	update_health(-1, attacker_blueprint_id)
	_hit_particle.restart()

# for armor
func _on_armor_body_entered(body: Node3D) -> void:
	if _armor <= 0: 
		return

	#if body is Bullet:
		#var bullet_body: Bullet = body as Bullet
		#bullet_body.on_hit_character(self)

	react_to_hit(body)
	
	if body is Bullet:
		body.queue_free()
		
	update_armor(-1)
	_hit_particle.restart()
