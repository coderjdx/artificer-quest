extends Node3D
class_name DropShadow

## High-contrast ground-projected circular drop shadow via downward raycast.
## Ensures crisp airborne depth perception during Double Jump and Wall Bounce.

@export var base_radius := 0.56
@export var max_cast_dist := 24.0

var _disc: MeshInstance3D = null
var _mat: StandardMaterial3D = null


func _ready() -> void:
	_disc = MeshInstance3D.new()
	_disc.name = "ShadowDisc"
	var cyl := CylinderMesh.new()
	cyl.top_radius = base_radius
	cyl.bottom_radius = base_radius
	cyl.height = 0.02
	cyl.radial_segments = 24
	_disc.mesh = cyl
	_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.albedo_color = Color(0.02, 0.02, 0.04, 0.72)
	_mat.no_depth_test = false
	_disc.material_override = _mat
	add_child(_disc)


func _process(_delta: float) -> void:
	var p := get_parent() as Node3D
	if p == null or _disc == null:
		return
	var space := get_world_3d().direct_space_state
	if space == null:
		return

	var origin := p.global_position + Vector3(0.0, 0.5, 0.0)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + Vector3.DOWN * max_cast_dist, 1)
	query.collide_with_areas = false
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		_disc.visible = false
		return

	_disc.visible = true
	var hit_pos: Vector3 = hit["position"]
	_disc.global_position = Vector3(p.global_position.x, hit_pos.y + 0.035, p.global_position.z)

	var air_h := maxf(0.0, p.global_position.y - hit_pos.y)
	var scale_f := clampf(1.0 - air_h * 0.045, 0.52, 1.05)
	_disc.scale = Vector3(scale_f, 1.0, scale_f)
	_mat.albedo_color.a = clampf(0.74 - air_h * 0.035, 0.38, 0.76)
