extends Node3D
class_name ArcBullet

@export var speed := 10.0
@export var arc_height := 8.0

var _start_pos: Vector3
var _end_pos: Vector3
var _travel_time := 1.0
var _elapsed := 0.0

# @onready var _area: Area3D = $HitBox

#func _ready():
	#_area.body_entered.connect(_on_body_entered)

func setup(start_pos: Vector3, end_pos: Vector3):
	_start_pos = start_pos
	_end_pos = end_pos
	
	var dist = start_pos.distance_to(end_pos)
	_travel_time = dist / speed
	
	global_position = start_pos

func _physics_process(delta):
	_elapsed += delta
	var t = _elapsed / _travel_time
	
	if t >= 1.0:
		queue_free()
		return
	
	var pos = _start_pos.lerp(_end_pos, t)
	pos.y += arc_height * sin(t * PI)
	global_position = pos
	
	# rotate to face movement direction
	var next_t = min(t + 0.01, 1.0)
	var next_pos = _start_pos.lerp(_end_pos, next_t)
	next_pos.y += arc_height * sin(next_t * PI)
	look_at(next_pos, Vector3.UP)

#func _on_body_entered(body: Node3D):
	#if body.is_in_group("character"):
		#body._health -= 1
	#queue_free()
