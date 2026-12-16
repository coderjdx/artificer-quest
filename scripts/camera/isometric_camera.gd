extends Node3D
class_name IsometricCamera

## Fixed-angle narrow-FOV isometric follow camera with dynamic wall/pillar
## occlusion alpha-fading, trauma screen shake, and cursor ground raycast.

@export var follow_speed := 8.5
@export var iso_offset := Vector3(11.4, 11.8, 11.4)
@export var look_offset := Vector3(0.0, 1.05, 0.0)

var target: Node3D = null
var camera: Camera3D = null
var _shake_trauma := 0.0
var _rng := RandomNumberGenerator.new()
var _faded_meshes: Dictionary = {}  # instance_id -> {"mesh": MeshInstance3D, "alpha": float}


func _ready() -> void:
	_rng.randomize()
	camera = Camera3D.new()
	camera.name = "Camera3D"
	camera.fov = 28.0
	camera.near = 0.2
	camera.far = 140.0
	camera.current = true
	add_child(camera)
	global_position = iso_offset
	camera.look_at(look_offset, Vector3.UP)


func add_trauma(amount: float) -> void:
	_shake_trauma = minf(1.0, _shake_trauma + amount)


func snap_to_target() -> void:
	if target == null:
		return
	global_position = target.global_position + iso_offset
	camera.look_at(target.global_position + look_offset, Vector3.UP)


func _process(delta: float) -> void:
	if target != null and is_instance_valid(target):
		var desired := target.global_position + iso_offset
		global_position = global_position.lerp(desired, 1.0 - exp(-follow_speed * delta))
		camera.look_at(target.global_position + look_offset, Vector3.UP)
		_update_occlusion_fading(delta)

	if _shake_trauma > 0.0:
		_shake_trauma = maxf(0.0, _shake_trauma - delta * 2.5)
		var mag := _shake_trauma * _shake_trauma * 0.30
		camera.h_offset = _rng.randf_range(-mag, mag)
		camera.v_offset = _rng.randf_range(-mag, mag)
	else:
		camera.h_offset = 0.0
		camera.v_offset = 0.0


func _update_occlusion_fading(delta: float) -> void:
	if camera == null or target == null:
		return
	var cam_pos := camera.global_position
	var tgt_pos := target.global_position + Vector3(0.0, 1.0, 0.0)
	var cam_to_tgt := tgt_pos - cam_pos
	var seg_len := cam_to_tgt.length()
	if seg_len < 0.5:
		return
	var seg_dir := cam_to_tgt / seg_len

	var currently_occluding: Dictionary = {}
	for node in get_tree().get_nodes_in_group("occludable"):
		if not (node is MeshInstance3D):
			continue
		var mi := node as MeshInstance3D
		if not is_instance_valid(mi) or not mi.visible:
			continue
		var world_aabb := mi.global_transform * mi.get_aabb()
		var center := world_aabb.get_center()
		var to_center := center - cam_pos
		var proj := to_center.dot(seg_dir)
		if proj > 1.0 and proj < seg_len - 0.35:
			var perp := (center - (cam_pos + seg_dir * proj)).length()
			var r_approx := maxf(1.0, world_aabb.size.length() * 0.42)
			if perp <= r_approx:
				currently_occluding[mi.get_instance_id()] = mi
				if not _faded_meshes.has(mi.get_instance_id()):
					_faded_meshes[mi.get_instance_id()] = {"mesh": mi, "alpha": 1.0}

	var keys := _faded_meshes.keys()
	for k in keys:
		var entry: Dictionary = _faded_meshes[k]
		var mi: MeshInstance3D = entry["mesh"]
		if not is_instance_valid(mi):
			_faded_meshes.erase(k)
			continue
		var target_alpha := 0.28 if currently_occluding.has(k) else 1.0
		var alpha: float = lerpf(entry["alpha"], target_alpha, minf(1.0, delta * 11.0))
		entry["alpha"] = alpha
		_apply_mesh_alpha(mi, alpha)
		if not currently_occluding.has(k) and alpha > 0.98:
			_apply_mesh_alpha(mi, 1.0)
			_faded_meshes.erase(k)


func _apply_mesh_alpha(mi: MeshInstance3D, alpha: float) -> void:
	var mat := mi.material_override as StandardMaterial3D
	if mat == null:
		return
	if alpha >= 0.99:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		mat.albedo_color.a = 1.0
	else:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color.a = alpha


func get_ground_mouse_pos(plane_y: float = 0.9) -> Vector3:
	if camera == null:
		return Vector3.ZERO
	var vp := get_viewport()
	if vp == null:
		return Vector3.ZERO
	var mpos := vp.get_mouse_position()
	var origin := camera.project_ray_origin(mpos)
	var dir := camera.project_ray_normal(mpos)
	var ground_plane := Plane(Vector3.UP, plane_y)
	var hit = ground_plane.intersects_ray(origin, dir)
	return hit if hit != null else Vector3.ZERO
