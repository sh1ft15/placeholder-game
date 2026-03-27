extends CanvasLayer
class_name MainUI

@onready var _labels : Dictionary[Character.Team, Label]= {
	Character.Team.RED : $Margin/Row/Col_2/Value,
	Character.Team.BLUE : $Margin/Row/Col_1/Value,
}
@onready var _post_match_panel : Panel = $Margin/Panel
@onready var _post_match_list : ItemList = $Margin/Panel/Row/List

func _ready() -> void:
	_post_match_panel.visible = false

func set_count(team : Character.Team, reserve : int, active : int):
	_labels[team].text = str(active) + ' / ' + str(reserve)

func open_post_match_panel(lines: Array[String]) -> void:
	_post_match_list.clear()
	
	for line in lines:
		_post_match_list.add_item(line, null, false)
	_post_match_panel.visible = true

# return to menu scene on post match panel
func _on_button_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/menu.tscn")
