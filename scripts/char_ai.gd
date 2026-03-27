extends Node
class_name CharacterAI

var _char : Character

func get_character():
	var charas = get_tree().get_nodes_in_group("character")
	
	charas = charas.filter(func (c): return c.visible and not get_parent())
	
	if charas.size() > 0:
		return charas[randi_range(0, charas.size() - 1)]
	
	return null
