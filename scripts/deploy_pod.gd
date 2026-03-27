extends Node3D
class_name DeployPod

@export var fall_speed := 70.0
@export var ground_y := 0.0
@export var spawn_delay := 1.0

@onready var _particle : CPUParticles3D = $Particle
@onready var _area : Area3D = $Area

var _landed := false
var _on_spawn : Callable
var _char_team : Character.Team

func set_spawn_callable(callable: Callable):
	_on_spawn = callable

func set_team(team : Character.Team):
	var mesh : MeshInstance3D = get_node("Mesh/Team")
	var mat : Material = mesh.get_active_material(0).duplicate(true)
	
	_char_team = team
	
	if team == Character.Team.BLUE:
		mat.set("albedo_color", Color.BLUE)
	elif team == Character.Team.RED:
		mat.set("albedo_color", Color.RED)
	else:
		mat.set("albedo_color", Color.WHITE)
	
	mesh.set_surface_override_material(0, mat)

func _physics_process(delta):
	if _landed:
		return
	
	global_position.y -= fall_speed * delta
	
	if global_position.y <= ground_y:
		land()

func land():
	_landed = true
	global_position.y = ground_y
	
	_particle.restart()
	
	push_away_nearby_chars()
	
	await get_tree().create_timer(spawn_delay).timeout
	
	if _on_spawn.is_valid():
		_on_spawn.call()
	
	queue_free()
	
func push_away_nearby_chars():
	if not _area:
		return
	
	var bodies = _area.get_overlapping_bodies()
	
	for body in bodies:
		if body.is_in_group("character") and body.visible:
			if body is Character:
				body.toggle_knockback(global_position)
