extends RigidBody3D
class_name Bullet

@export var speed := 32.0

var direction := Vector3.ZERO
var shooter_blueprint_id: String = ""
var shooter_team: int = -1

@onready var visual := $Visual

func _ready() -> void:
	sleeping = false
	can_sleep = false

	# Set initial velocity along muzzle direction.
	linear_velocity = direction.normalized() * speed

	# Rotate body initially along direction.
	look_at(global_position + direction, Vector3.UP)

func _physics_process(_delta: float) -> void:
	# Rotate the visual to follow current velocity (like an arrow).
	var v: Vector3 = linear_velocity
	if v.length() > 0.1:
		visual.look_at(global_position + v, Vector3.UP)

func _on_timer_timeout() -> void:
	queue_free()
