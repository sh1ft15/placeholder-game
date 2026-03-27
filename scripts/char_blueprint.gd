extends Resource
class_name CharacterBlueprint

@export var id: String = ""
@export var name: String = ""
@export var spawn_cost: int = 0
@export var stats: Dictionary = {
	"detect_range": 8.0,
	"shoot_range": 6.5,
	"evasion_chance": 0.45,
	"move_speed": 5.0,
	"fire_rate": 1.0,
	"aim_speed": 8.0,
	"bullet_count": 12,
	"reload_time": 1.2,
	"health": 10,
	"armor": 10,
}
