extends Node3D

@export var move_speed := 12.0
@export var mouse_sensitivity := 0.002

var _fixed_y := 0.0

func _ready():
	_fixed_y = global_position.y

func _process(delta):
	var input := Vector3.ZERO

	if Input.is_action_pressed("move_forward"):
		input.z -= 1
	if Input.is_action_pressed("move_backward"):
		input.z += 1
	if Input.is_action_pressed("move_left"):
		input.x -= 1
	if Input.is_action_pressed("move_right"):
		input.x += 1

	if input != Vector3.ZERO:
		input = input.normalized()

	# camera-relative movement
	var move_dir = global_transform.basis * input
	move_dir.y = 0
	move_dir = move_dir.normalized()

	global_position += move_dir * move_speed * delta
	global_position.y = _fixed_y
