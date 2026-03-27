extends Node3D
class_name Muzzle

@onready var line_2d : Line2D = $"../CanvasLayer/Line2D"
@onready var line_3d : MeshInstance3D = $Line

var target : Character = null
var parent : Character = null
var camera : Camera3D = null


func _process(delta: float) -> void:
	draw_ray_3d()

func draw_ray_3d():
	if not target or not parent.has_line_of_sight(target) or not parent.is_aim_locked_on_target(target):
		line_3d.visible = false
		return
		
	line_3d.visible = true
	
	var distance := self.global_position.distance_to(
		target.global_position
	)

	#line_3d.scale = Vector3(.1, distance * 0.5, .1)
	#line_3d.position = Vector3(0, distance * 0.5, 0)
	
	line_3d.scale = Vector3(.1, distance * 0.5,  .1)
	line_3d.position = Vector3(0, 0, -distance * 0.5)	
	

# deprecated
#func draw_ray_2d():
	#if not camera or not target or not parent.has_line_of_sight(target):
		#line_2d.points = []
		#return
#
	## Convert 3D world positions to 2D screen positions
	#var start_pos := camera.unproject_position(parent._muzzle.global_transform.origin)   # optional: use camera position
	#var end_pos := camera.unproject_position(target._muzzle.global_transform.origin)
#
	## Update Line2D points
	#line_2d.points = [start_pos, end_pos]
