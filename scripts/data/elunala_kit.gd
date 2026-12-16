extends Node
class_name ElunalaKit

## Factory returning the canon Elunala Lumina CharacterKit resource.

static func create() -> CharacterKit:
	var kit := CharacterKit.new()
	kit.character_id = "elunala"
	kit.display_name = "Elunala Lumina"
	kit.pronouns = "she/her"
	kit.model_scene_path = "res://assets/models/spellblade_game.glb"
	kit.primary_weapon_type = "bow"
	kit.offhand_weapon_type = "dagger"
	kit.has_double_jump = true
	kit.max_wall_bounces = 2
	kit.innate_parry = false
	kit.move_speed = 6.8
	kit.jump_velocity = 9.4
	kit.double_jump_velocity = 8.6
	kit.base_max_ether_cells = 4
	return kit
