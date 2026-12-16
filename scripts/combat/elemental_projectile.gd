extends Area3D
class_name ElementalProjectile

## Handles Elunala's elemental Bow attacks (Crescent / Piercer / Crater),
## Left Glove active spells (Ether Bolt), and Element x Attack Weapon Ultimates.

signal enemy_hit(enemy: Node3D, damage: float, posture_dmg: float, element: String, is_crit: bool, hit_pos: Vector3, is_bow: bool)

var direction := Vector3.FORWARD
var speed := 25.0
var damage := 28.0
var posture_damage := 14.0
var element := "blaze"
var pierce_left := 1
var is_aoe := false
var aoe_radius := 2.6
var is_crit := false
var is_bow_shot := true
var apply_mark := false
var lifetime := 1.75
var scale_mult := 1.0

var _hit_ids: Dictionary = {}
var _exploded := false


func _ready() -> void:
	collision_layer = 8   # Projectiles
	collision_mask = 5    # World (1) + Enemies (4)
	monitoring = true
	monitorable = false

	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.36 * scale_mult
	col.shape = sph
	add_child(col)

	_build_visual()
	body_entered.connect(_on_body_entered)


func setup(opts: Dictionary) -> void:
	global_position = opts.get("pos", Vector3.ZERO)
	var d: Vector3 = opts.get("dir", Vector3.FORWARD)
	direction = Vector3(d.x, d.y * 0.25, d.z).normalized()
	if direction.length_squared() < 0.001:
		direction = Vector3.FORWARD
	damage = float(opts.get("damage", 28.0))
	posture_damage = float(opts.get("posture", 14.0))
	element = String(opts.get("element", "blaze"))
	speed = float(opts.get("speed", 25.0))
	pierce_left = int(opts.get("pierce", 1))
	is_aoe = bool(opts.get("is_aoe", false))
	aoe_radius = float(opts.get("aoe_radius", 2.6))
	is_crit = bool(opts.get("is_crit", false))
	is_bow_shot = bool(opts.get("is_bow", true))
	apply_mark = bool(opts.get("apply_mark", false))
	scale_mult = float(opts.get("scale", 1.0))
	lifetime = float(opts.get("lifetime", 1.7))
	look_at(global_position + direction, Vector3.UP)


func _physics_process(delta: float) -> void:
	global_position += direction * speed * delta
	lifetime -= delta
	if lifetime <= 0.0:
		if is_aoe and not _exploded:
			_detonate_aoe()
		queue_free()


func _element_color() -> Color:
	match element:
		"blaze": return Color(1.0, 0.44, 0.12)
		"storm": return Color(0.32, 0.84, 1.0)
		"frost": return Color(0.72, 0.94, 1.0)
		"stone": return Color(0.90, 0.70, 0.32)
		_:       return Color(0.55, 0.85, 1.0)


func _build_visual() -> void:
	var col := _element_color()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 3.6 if scale_mult >= 1.5 else 3.2

	var mesh_i := MeshInstance3D.new()
	if is_bow_shot:
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.032 * scale_mult
		cyl.bottom_radius = 0.025 * scale_mult
		cyl.height = 1.05 * scale_mult
		cyl.radial_segments = 6
		mesh_i.mesh = cyl
		mesh_i.rotation.x = PI * 0.5

		var head := MeshInstance3D.new()
		var hm := CylinderMesh.new()
		hm.top_radius = 0.0
		hm.bottom_radius = 0.085 * scale_mult
		hm.height = 0.24 * scale_mult
		hm.radial_segments = 4
		head.mesh = hm
		head.rotation.x = -PI * 0.5
		head.position = Vector3(0.0, 0.0, -0.58 * scale_mult)
		head.material_override = mat
		add_child(head)

		if is_crit:
			var ring := MeshInstance3D.new()
			var rm := TorusMesh.new()
			rm.inner_radius = 0.14 * scale_mult
			rm.outer_radius = 0.20 * scale_mult
			ring.mesh = rm
			ring.rotation.x = PI * 0.5
			ring.material_override = mat
			add_child(ring)
	else:
		var prism := BoxMesh.new()
		prism.size = Vector3(0.28 * scale_mult, 0.28 * scale_mult, 0.55 * scale_mult)
		mesh_i.mesh = prism
		mesh_i.rotation.z = PI * 0.25

		var halo := MeshInstance3D.new()
		var hm2 := TorusMesh.new()
		hm2.inner_radius = 0.22 * scale_mult
		hm2.outer_radius = 0.30 * scale_mult
		halo.mesh = hm2
		halo.rotation.x = PI * 0.5
		halo.material_override = mat
		add_child(halo)
	mesh_i.material_override = mat
	add_child(mesh_i)

	var wake := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.11 * scale_mult, 0.11 * scale_mult, 1.15 * scale_mult)
	wake.mesh = box
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(col.r, col.g, col.b, 0.58)
	wmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wmat.emission_enabled = true
	wmat.emission = col
	wmat.emission_energy_multiplier = 2.6
	wake.material_override = wmat
	wake.position = Vector3(0.0, 0.0, 0.55 * scale_mult)
	add_child(wake)


func _on_body_entered(body: Node3D) -> void:
	if body == null or not is_instance_valid(body):
		return
	if not body.has_method("take_damage"):
		# Hit terrain / wall / pillar
		if is_aoe and not _exploded:
			_detonate_aoe()
		else:
			_spawn_impact_burst(global_position, 0.7)
		queue_free()
		return

	if is_aoe:
		if not _exploded:
			_detonate_aoe()
		queue_free()
		return

	var eid := body.get_instance_id()
	if _hit_ids.has(eid):
		return
	_hit_ids[eid] = true

	body.take_damage(damage, posture_damage, direction * 4.5, element, is_crit)
	if apply_mark and body.has_method("apply_aether_mark"):
		body.apply_aether_mark(5.5)
	enemy_hit.emit(body, damage, posture_damage, element, is_crit, global_position, is_bow_shot)
	_spawn_impact_burst(global_position, 1.0)

	pierce_left -= 1
	if pierce_left <= 0:
		queue_free()


func _detonate_aoe() -> void:
	_exploded = true
	_spawn_impact_burst(global_position, aoe_radius * 0.95)
	for e in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(e):
			continue
		var enemy := e as Node3D
		var diff := enemy.global_position - global_position
		diff.y = 0.0
		if diff.length() <= aoe_radius:
			var push := (diff.normalized() if diff.length() > 0.05 else direction) * 7.5
			if enemy.has_method("take_damage"):
				enemy.take_damage(damage, posture_damage, push, element, is_crit)
				enemy_hit.emit(enemy, damage, posture_damage, element, is_crit, enemy.global_position + Vector3(0, 1, 0), is_bow_shot)


func _spawn_impact_burst(pos: Vector3, radius_scale: float) -> void:
	var parent := get_parent()
	if parent == null:
		return
	var col := _element_color()
	var sph_m := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.35 * radius_scale
	sph.height = 0.70 * radius_scale
	sph_m.mesh = sph
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(col.r, col.g, col.b, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 3.5
	sph_m.material_override = mat
	parent.add_child(sph_m)
	sph_m.global_position = pos

	var tw := sph_m.create_tween()
	tw.set_parallel(true)
	tw.tween_property(sph_m, "scale", Vector3.ONE * 2.2, 0.20)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.20)
	tw.chain().tween_callback(sph_m.queue_free)
