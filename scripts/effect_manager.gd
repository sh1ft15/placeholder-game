extends Node

var armor_particle_scn := preload("res://scenes/armor_particle.tscn")
var armor_particles := []

func spawn_armor_particle(post : Vector3):
	var particles : Array = armor_particles.filter(
		func (a : Particle): return a.visible == false
	)
	var particle : Particle
	
	if particles.size() > 0:
		particle = particles[0]
		particle.visible = true
	else:
		particle = armor_particle_scn.instantiate()
	
	particle.global_position = post
	get_tree().current_scene.append(particle)
	particle.restart()
