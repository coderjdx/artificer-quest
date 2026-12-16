class_name SkillVFX
extends RefCounted

## Procedural multi-mesh 3D VFX library for Hades-style tactical combat telegraphs,
## elemental skill spectacles, counter arcs, dash trails, and combo detonations.


static func _unshaded_mat(col: Color, alpha := 1.0, emit_e := 2.4) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col.r, col.g, col.b, alpha)
	if alpha < 0.99:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = emit_e
	return m


static func spawn_ground_telegraph(
	parent: Node3D,
	kind: String,
	pos: Vector3,
	dir: Vector3,
	size: Vector3,
	duration: float,
	col := Color(1.0, 0.20, 0.16, 0.52)
) -> Node3D:
	if parent == null:
		return null
	var root := Node3D.new()
	root.position = pos + Vector3(0.0, 0.08, 0.0)
	if dir.length_squared() > 0.01:
		var flat_d := Vector3(dir.x, 0.0, dir.z).normalized()
		if flat_d.length_squared() > 0.01:
			root.rotation.y = atan2(-flat_d.x, -flat_d.z)
	parent.add_child(root)

	var ring_mat := _unshaded_mat(Color(col.r, col.g, col.b), 0.90, 2.8)
	var fill_mat := _unshaded_mat(Color(col.r, col.g, col.b), 0.34, 1.8)

	match kind:
		"lane":
			var length := maxf(size.z, 2.0)
			var width := maxf(size.x, 1.0)
			var border := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(width, 0.04, length)
			border.mesh = bm
			border.material_override = _unshaded_mat(Color(col.r, col.g, col.b), 0.28, 1.6)
			border.position = Vector3(0.0, 0.0, -length * 0.5)
			root.add_child(border)

			var fill := MeshInstance3D.new()
			var fm := BoxMesh.new()
			fm.size = Vector3(width * 0.92, 0.06, length)
			fill.mesh = fm
			fill.material_override = fill_mat
			fill.position = Vector3(0.0, 0.01, -length * 0.5)
			fill.scale = Vector3(1.0, 1.0, 0.08)
			root.add_child(fill)

			var tw := root.create_tween()
			tw.tween_property(fill, "scale:z", 1.0, maxf(duration, 0.05)).set_trans(Tween.TRANS_SINE)

		"cone":
			# Multi-spoke wedge filling outward cleanly
			var reach := maxf(size.z, 2.2)
			var half_ang := deg_to_rad(clampf(size.x, 18.0, 68.0))
			for idx in 5:
				var f := (float(idx) / 4.0) * 2.0 - 1.0
				var spoke := MeshInstance3D.new()
				var sm := BoxMesh.new()
				sm.size = Vector3(0.52, 0.05, reach)
				spoke.mesh = sm
				spoke.material_override = fill_mat
				spoke.rotation.y = -f * half_ang
				spoke.position = Vector3(sin(f * half_ang) * reach * 0.5, 0.0, -cos(f * half_ang) * reach * 0.5)
				spoke.scale = Vector3(0.3, 1.0, 0.15)
				root.add_child(spoke)
				var tw := spoke.create_tween()
				tw.tween_property(spoke, "scale", Vector3.ONE, maxf(duration, 0.05))

		_:  # "circle"
			var radius := maxf(size.x, 1.2)
			var outer := MeshInstance3D.new()
			var om := TorusMesh.new()
			om.inner_radius = radius * 0.90
			om.outer_radius = radius
			outer.mesh = om
			outer.material_override = ring_mat
			outer.scale = Vector3(1.0, 0.25, 1.0)
			root.add_child(outer)

			var fill_disk := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = radius
			cm.bottom_radius = radius
			cm.height = 0.04
			cm.radial_segments = 24
			fill_disk.mesh = cm
			fill_disk.material_override = fill_mat
			fill_disk.scale = Vector3(0.12, 1.0, 0.12)
			root.add_child(fill_disk)

			var tw := root.create_tween()
			tw.tween_property(fill_disk, "scale", Vector3(1.0, 1.0, 1.0), maxf(duration, 0.05)).set_trans(Tween.TRANS_SINE)

	var life_tw := root.create_tween()
	life_tw.tween_interval(duration + 0.08)
	life_tw.tween_callback(root.queue_free)
	return root


static func spawn_lightning_chain(
	parent: Node3D,
	points: Array[Vector3],
	col := Color(0.32, 0.88, 1.0)
) -> void:
	if parent == null or points.size() < 2:
		return
	var root := Node3D.new()
	parent.add_child(root)

	var outer_mat := _unshaded_mat(col, 0.85, 3.6)
	var core_mat := _unshaded_mat(Color(0.92, 0.98, 1.0), 0.95, 4.5)

	for i in range(points.size() - 1):
		var a := points[i]
		var b := points[i + 1]
		var mid := (a + b) * 0.5 + Vector3(randf_range(-0.65, 0.65), randf_range(0.15, 0.55), randf_range(-0.65, 0.65))
		var seg_pairs := [[a, mid], [mid, b]]
		for sp in seg_pairs:
			var p0: Vector3 = sp[0]
			var p1: Vector3 = sp[1]
			var diff := p1 - p0
			var len_f := diff.length()
			if len_f < 0.05:
				continue
			var dir := diff / len_f

			for layer in 2:
				var rod := MeshInstance3D.new()
				var cm := CylinderMesh.new()
				var rad := 0.11 if layer == 0 else 0.045
				cm.top_radius = rad
				cm.bottom_radius = rad
				cm.height = len_f
				cm.radial_segments = 6
				rod.mesh = cm
				rod.material_override = outer_mat if layer == 0 else core_mat
				rod.position = (p0 + p1) * 0.5
				var up_vec := dir
				var ref := Vector3.UP if absf(up_vec.dot(Vector3.UP)) < 0.96 else Vector3.RIGHT
				var side := up_vec.cross(ref).normalized()
				var ortho := side.cross(up_vec).normalized()
				rod.transform.basis = Basis(side, up_vec, ortho)
				root.add_child(rod)

		# Spark impact node at destination target
		var spark := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.42
		sm.height = 0.84
		spark.mesh = sm
		spark.material_override = outer_mat
		spark.position = b
		root.add_child(spark)

	var tw := root.create_tween()
	tw.set_parallel(true)
	tw.tween_property(outer_mat, "albedo_color:a", 0.0, 0.36)
	tw.tween_property(core_mat, "albedo_color:a", 0.0, 0.28)
	tw.chain().tween_callback(root.queue_free)


static func spawn_blaze_cone(
	parent: Node3D,
	origin: Vector3,
	dir: Vector3,
	length := 6.6,
	half_angle_deg := 46.0
) -> void:
	if parent == null:
		return
	var root := Node3D.new()
	root.position = origin
	var flat := Vector3(dir.x, 0.0, dir.z).normalized()
	if flat.length_squared() > 0.01:
		root.rotation.y = atan2(-flat.x, -flat.z)
	parent.add_child(root)

	var flame_mat := _unshaded_mat(Color(1.0, 0.44, 0.12), 0.88, 3.8)
	var core_mat := _unshaded_mat(Color(1.0, 0.84, 0.24), 0.92, 4.4)
	var max_ang := deg_to_rad(half_angle_deg)

	# 10 staggered surging flame pillars across the forward cone
	for i in 10:
		var ring_t := 0.28 + 0.72 * (float(i % 4) / 3.0)
		var ang_f := (float(i) / 9.0) * 2.0 - 1.0
		var ang := ang_f * max_ang
		var dist := length * ring_t
		var pos := Vector3(sin(ang) * dist, 0.25, -cos(ang) * dist)

		var plume := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.06
		pm.bottom_radius = 0.42 + 0.24 * ring_t
		pm.height = 1.4 + 0.7 * ring_t
		pm.radial_segments = 7
		plume.mesh = pm
		plume.material_override = flame_mat if (i % 2 == 0) else core_mat
		plume.position = pos
		plume.scale = Vector3(0.4, 0.2, 0.4)
		root.add_child(plume)

		var tw := plume.create_tween()
		tw.tween_property(plume, "scale", Vector3(1.15, 1.25, 1.15), 0.18).set_trans(Tween.TRANS_BACK)
		tw.tween_property(plume, "scale", Vector3(0.2, 0.1, 0.2), 0.28)

	# Glowing crescent ground scorch wave
	var arc := MeshInstance3D.new()
	var am := TorusMesh.new()
	am.inner_radius = 0.65
	am.outer_radius = 1.05
	arc.mesh = am
	arc.material_override = flame_mat
	arc.position = Vector3(0.0, -0.55, -1.6)
	arc.scale = Vector3(1.0, 0.4, 1.0)
	root.add_child(arc)

	var rtw := root.create_tween()
	rtw.set_parallel(true)
	rtw.tween_property(arc, "scale", Vector3(4.8, 0.4, 4.8), 0.34)
	rtw.tween_property(flame_mat, "albedo_color:a", 0.0, 0.44)
	rtw.tween_property(core_mat, "albedo_color:a", 0.0, 0.40)
	rtw.chain().tween_callback(root.queue_free)


static func spawn_ether_muzzle(parent: Node3D, pos: Vector3, dir: Vector3) -> void:
	if parent == null:
		return
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.22
	tm.outer_radius = 0.34
	ring.mesh = tm
	var mat := _unshaded_mat(Color(0.44, 0.90, 1.0), 0.90, 3.6)
	ring.material_override = mat
	ring.position = pos
	ring.rotation.x = PI * 0.5
	if dir.length_squared() > 0.01:
		ring.rotation.y = atan2(-dir.x, -dir.z)
	parent.add_child(ring)

	var tw := ring.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3.ONE * 2.4, 0.22)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.22)
	tw.chain().tween_callback(ring.queue_free)


static func attach_aether_mark(enemy: Node3D, duration: float) -> void:
	if enemy == null or not is_instance_valid(enemy):
		return
	if enemy.has_node("AetherMarkVFX"):
		var old := enemy.get_node("AetherMarkVFX")
		old.queue_free()

	var root := Node3D.new()
	root.name = "AetherMarkVFX"
	root.position = Vector3(0.0, 2.15, 0.0)
	enemy.add_child(root)

	var mat := _unshaded_mat(Color(0.42, 0.94, 1.0), 0.92, 3.8)
	var diamond := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.28, 0.28, 0.28)
	diamond.mesh = bm
	diamond.material_override = mat
	diamond.rotation = Vector3(0.6, 0.4, 0.6)
	root.add_child(diamond)

	var halo := MeshInstance3D.new()
	var hm := TorusMesh.new()
	hm.inner_radius = 0.34
	hm.outer_radius = 0.42
	halo.mesh = hm
	halo.material_override = _unshaded_mat(Color(1.0, 0.84, 0.28), 0.85, 3.0)
	halo.scale = Vector3(1.0, 0.35, 1.0)
	root.add_child(halo)

	var tw := root.create_tween()
	tw.set_parallel(true)
	tw.tween_property(root, "rotation:y", TAU * 4.0, duration)
	tw.chain().tween_callback(root.queue_free)


static func spawn_stone_aegis_dome(target: Node3D, duration: float) -> Node3D:
	if target == null:
		return null
	if target.has_node("StoneAegisDome"):
		target.get_node("StoneAegisDome").queue_free()

	var root := Node3D.new()
	root.name = "StoneAegisDome"
	root.position = Vector3(0.0, 0.95, 0.0)
	target.add_child(root)

	var dome_mat := _unshaded_mat(Color(0.90, 0.72, 0.34), 0.24, 1.8)
	var dome := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.28
	sm.height = 2.15
	dome.mesh = sm
	dome.material_override = dome_mat
	root.add_child(dome)

	var plate_mat := _unshaded_mat(Color(0.94, 0.76, 0.32), 0.92, 2.8)
	for i in 6:
		var ang := TAU * float(i) / 6.0
		var plate := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.55, 0.82, 0.14)
		plate.mesh = pm
		plate.material_override = plate_mat
		plate.position = Vector3(cos(ang) * 1.32, 0.0, sin(ang) * 1.32)
		plate.rotation.y = -ang + PI * 0.5
		root.add_child(plate)

	var tw := root.create_tween()
	tw.tween_property(root, "rotation:y", TAU * 2.5, maxf(duration, 0.2))
	tw.tween_callback(func() -> void:
		if is_instance_valid(root):
			root.queue_free()
	)
	return root


static func spawn_verdure_sanctuary(
	parent: Node3D,
	center: Vector3,
	radius: float,
	duration: float
) -> void:
	if parent == null:
		return
	var root := Node3D.new()
	root.position = center + Vector3(0.0, 0.12, 0.0)
	parent.add_child(root)

	var ring_mat := _unshaded_mat(Color(0.40, 0.96, 0.58), 0.86, 3.2)
	var disk_mat := _unshaded_mat(Color(0.32, 0.88, 0.48), 0.24, 1.6)
	var gold_mat := _unshaded_mat(Color(0.95, 0.88, 0.38), 0.90, 3.0)

	var torus := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = radius * 0.90
	tm.outer_radius = radius
	torus.mesh = tm
	torus.material_override = ring_mat
	torus.scale = Vector3(1.0, 0.28, 1.0)
	root.add_child(torus)

	var inner := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = 0.04
	cm.radial_segments = 28
	inner.mesh = cm
	inner.material_override = disk_mat
	root.add_child(inner)

	# 8 ascending glowing sanctuary pillars/motes around perimeter
	for i in 8:
		var ang := TAU * float(i) / 8.0
		var mote := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.14, 0.85, 0.14)
		mote.mesh = bm
		mote.material_override = gold_mat if (i % 2 == 0) else ring_mat
		mote.position = Vector3(cos(ang) * radius * 0.82, 0.65, sin(ang) * radius * 0.82)
		root.add_child(mote)

	var rot_tw := root.create_tween()
	rot_tw.tween_property(root, "rotation:y", TAU * 1.4, duration)
	rot_tw.tween_property(ring_mat, "albedo_color:a", 0.0, 0.35)
	rot_tw.parallel().tween_property(disk_mat, "albedo_color:a", 0.0, 0.35)
	rot_tw.parallel().tween_property(gold_mat, "albedo_color:a", 0.0, 0.35)
	rot_tw.tween_callback(root.queue_free)


static func spawn_gale_dash_trail(
	parent: Node3D,
	start_pos: Vector3,
	dir: Vector3,
	dist := 3.6
) -> void:
	if parent == null:
		return
	var flat := Vector3(dir.x, 0.0, dir.z).normalized()
	if flat.length_squared() < 0.01:
		flat = Vector3.FORWARD

	var mat := _unshaded_mat(Color(0.52, 0.98, 0.82), 0.72, 2.8)
	for i in 3:
		var ghost := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.28 - 0.04 * float(i)
		cap.height = 1.45
		ghost.mesh = cap
		ghost.material_override = mat
		ghost.position = start_pos + flat * (dist * (float(i) / 3.0)) + Vector3(0.0, 0.85, 0.0)
		parent.add_child(ghost)
		var gtw := ghost.create_tween()
		gtw.tween_property(ghost, "scale", Vector3(0.4, 0.9, 0.4), 0.28)
		gtw.tween_callback(ghost.queue_free)

	var streak := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.75, 0.14, dist)
	streak.mesh = bm
	streak.material_override = mat
	streak.position = start_pos + flat * (dist * 0.5) + Vector3(0.0, 0.55, 0.0)
	streak.rotation.y = atan2(-flat.x, -flat.z)
	parent.add_child(streak)

	var tw := streak.create_tween()
	tw.set_parallel(true)
	tw.tween_property(streak, "scale:x", 0.15, 0.26)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.26)
	tw.chain().tween_callback(streak.queue_free)


static func spawn_stone_drop_impact(parent: Node3D, center: Vector3, radius := 4.6) -> void:
	if parent == null:
		return
	var root := Node3D.new()
	root.position = center
	parent.add_child(root)

	var shard_mat := _unshaded_mat(Color(0.92, 0.72, 0.32), 0.95, 2.6)
	for i in 8:
		var ang := TAU * float(i) / 8.0
		var spike := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.04
		cm.bottom_radius = 0.34
		cm.height = 1.55
		cm.radial_segments = 5
		spike.mesh = cm
		spike.material_override = shard_mat
		spike.position = Vector3(cos(ang) * radius * 0.65, 0.45, sin(ang) * radius * 0.65)
		spike.rotation = Vector3(sin(ang) * 0.45, ang, -cos(ang) * 0.45)
		root.add_child(spike)

	var tw := root.create_tween()
	tw.set_parallel(true)
	tw.tween_property(root, "scale", Vector3(1.18, 1.35, 1.18), 0.16)
	tw.chain().tween_property(shard_mat, "albedo_color:a", 0.0, 0.32)
	tw.chain().tween_callback(root.queue_free)


static func spawn_dagger_slash_arc(
	parent: Node3D,
	origin: Vector3,
	dir: Vector3,
	col: Color,
	is_counter := false
) -> void:
	if parent == null:
		return
	var root := Node3D.new()
	root.position = origin + Vector3(0.0, 1.0, 0.0)
	var flat := Vector3(dir.x, 0.0, dir.z).normalized()
	if flat.length_squared() > 0.01:
		root.rotation.y = atan2(-flat.x, -flat.z)
	parent.add_child(root)

	var mat := _unshaded_mat(Color(1.0, 0.86, 0.24) if is_counter else col, 0.94, 4.2 if is_counter else 3.2)
	var blade_arc := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.15 if is_counter else 0.85
	tm.outer_radius = 1.65 if is_counter else 1.22
	blade_arc.mesh = tm
	blade_arc.material_override = mat
	blade_arc.rotation = Vector3(0.18, 0.0, 0.28)
	blade_arc.scale = Vector3(1.0, 0.25, 1.0)
	root.add_child(blade_arc)

	if is_counter:
		spawn_combo_burst(parent, origin + Vector3(0.0, 1.1, 0.0), Color(1.0, 0.86, 0.24), 3.4)

	var tw := root.create_tween()
	tw.set_parallel(true)
	tw.tween_property(blade_arc, "scale", Vector3(2.2, 0.25, 2.2), 0.22)
	tw.tween_property(blade_arc, "rotation:y", 1.8, 0.22)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.24)
	tw.chain().tween_callback(root.queue_free)


static func spawn_ultimate_fx(
	parent: Node3D,
	origin: Vector3,
	dir: Vector3,
	col: Color
) -> void:
	if parent == null:
		return
	var root := Node3D.new()
	root.position = origin + Vector3(0.0, 0.15, 0.0)
	var flat := Vector3(dir.x, 0.0, dir.z).normalized()
	if flat.length_squared() > 0.01:
		root.rotation.y = atan2(-flat.x, -flat.z)
	parent.add_child(root)

	var ring_mat := _unshaded_mat(col, 0.92, 4.0)
	var beam_mat := _unshaded_mat(Color(1.0, 0.95, 0.80), 0.72, 4.4)

	var glyph := MeshInstance3D.new()
	var gm := TorusMesh.new()
	gm.inner_radius = 2.0
	gm.outer_radius = 2.45
	glyph.mesh = gm
	glyph.material_override = ring_mat
	glyph.scale = Vector3(0.4, 0.35, 0.4)
	root.add_child(glyph)

	var pillar := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 1.65
	pm.bottom_radius = 1.15
	pm.height = 9.0
	pm.radial_segments = 16
	pillar.mesh = pm
	pillar.material_override = beam_mat
	pillar.position = Vector3(0.0, 4.5, 0.0)
	root.add_child(pillar)

	var tw := root.create_tween()
	tw.set_parallel(true)
	tw.tween_property(glyph, "scale", Vector3(3.0, 0.35, 3.0), 0.45)
	tw.tween_property(pillar, "scale", Vector3(0.15, 1.3, 0.15), 0.45)
	tw.tween_property(ring_mat, "albedo_color:a", 0.0, 0.48)
	tw.tween_property(beam_mat, "albedo_color:a", 0.0, 0.42)
	tw.chain().tween_callback(root.queue_free)


static func spawn_combo_burst(
	parent: Node3D,
	pos: Vector3,
	col: Color,
	radius := 2.4
) -> void:
	if parent == null:
		return
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)

	var mat := _unshaded_mat(col, 0.90, 4.2)
	var core := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius * 0.32
	sm.height = radius * 0.64
	core.mesh = sm
	core.material_override = mat
	root.add_child(core)

	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = radius * 0.45
	tm.outer_radius = radius * 0.62
	ring.mesh = tm
	ring.material_override = mat
	ring.scale = Vector3(0.4, 0.3, 0.4)
	root.add_child(ring)

	var tw := root.create_tween()
	tw.set_parallel(true)
	tw.tween_property(core, "scale", Vector3.ONE * 1.9, 0.26)
	tw.tween_property(ring, "scale", Vector3(1.8, 0.3, 1.8), 0.28)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.28)
	tw.chain().tween_callback(root.queue_free)
