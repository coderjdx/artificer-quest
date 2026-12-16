extends Resource
class_name CharacterKit

## Shared kit Resource base used by ArtificerController.
## Allows swapping ElunalaKit (she/her) with future KaelKit (he/him) cleanly
## once Kael Miju's 3D model is ready.

@export var character_id := "elunala"
@export var display_name := "Elunala Lumina"
@export var pronouns := "she/her"
@export var model_scene_path := "res://assets/models/spellblade_game.glb"
@export var primary_weapon_type := "bow"        # future: "longsword"
@export var offhand_weapon_type := "dagger"     # future: "grapple"
@export var has_double_jump := true
@export var max_wall_bounces := 2
@export var innate_parry := false               # Kael future hook
@export var move_speed := 6.6
@export var jump_velocity := 9.2
@export var double_jump_velocity := 8.5
@export var base_max_ether_cells := 4
