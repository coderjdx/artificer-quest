class_name TerrainKit
extends RefCounted

## Reusable PBR triplanar material loader and quarry/hub environment prop builders.

static func make_pbr_mat(
	tex_name: String,
	uv_scale := 0.25,
	tint := Color.WHITE,
	metallic := 0.0,
	emission := Color.BLACK,
	emission_energy := 0.0
) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.metallic = metallic
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)

	var base := "res://assets/textures/terrain/%s" % tex_name
	var alb_path := base + "_albedo.png"
	var nrm_path := base + "_normal.png"
	var rgh_path := base + "_rough.png"

	if ResourceLoader.exists(alb_path):
		mat.albedo_texture = load(alb_path)
	if ResourceLoader.exists(nrm_path):
		mat.normal_enabled = true
		mat.normal_scale = 1.15
		mat.normal_texture = load(nrm_path)
	if ResourceLoader.exists(rgh_path):
		mat.roughness = 1.0
		mat.roughness_texture = load(rgh_path)
	else:
		mat.roughness = 0.85

	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy

	return mat


static func add_block(
	parent: Node3D,
	center: Vector3,
	size: Vector3,
	mat: Material,
	wall_bounce := false,
	occludable := false,
	rot_y := 0.0
) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 33 if wall_bounce else 1
	body.position = center
	body.rotation.y = rot_y
	if wall_bounce:
		body.add_to_group("wall_bounce")
	parent.add_child(body)

	var col := CollisionShape3D.new()
	var bsh := BoxShape3D.new()
	bsh.size = size
	col.shape = bsh
	body.add_child(col)

	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	if occludable:
		mi.add_to_group("occludable")
	body.add_child(mi)
	return body


static func add_ramp(
	parent: Node3D,
	start_pt: Vector3,
	end_pt: Vector3,
	width: float,
	thickness: float,
	mat: Material,
	curb_mat: Material = null
) -> StaticBody3D:
	var diff := end_pt - start_pt
	var horiz_len := maxf(Vector2(diff.x, diff.z).length(), 0.01)
	var slope_len := diff.length() + 0.35
	var yaw := atan2(-diff.x, -diff.z)
	var pitch := atan2(diff.y, horiz_len)

	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.position = (start_pt + end_pt) * 0.5 - Vector3(0.0, thickness * 0.5, 0.0)
	body.rotation = Vector3(pitch, yaw, 0.0)
	parent.add_child(body)

	var col := CollisionShape3D.new()
	var bsh := BoxShape3D.new()
	bsh.size = Vector3(width, thickness, slope_len)
	col.shape = bsh
	body.add_child(col)

	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(width, thickness, slope_len)
	mi.mesh = bm
	mi.material_override = mat
	body.add_child(mi)

	if curb_mat != null:
		for sx in [-1.0, 1.0]:
			var rail := MeshInstance3D.new()
			var rmesh := BoxMesh.new()
			rmesh.size = Vector3(0.24, 0.22, slope_len)
			rail.mesh = rmesh
			rail.material_override = curb_mat
			rail.position = Vector3(sx * (width * 0.5 - 0.14), thickness * 0.5 + 0.08, 0.0)
			body.add_child(rail)

	return body


static func add_cliff_wall(
	parent: Node3D,
	center: Vector3,
	size: Vector3,
	mat: Material,
	rot_y := 0.0,
	strata_steps := 2
) -> StaticBody3D:
	var body := add_block(parent, center, size, mat, false, false, rot_y)
	for i in strata_steps:
		var t := float(i + 1) / float(strata_steps + 1)
		var sub := MeshInstance3D.new()
		var sbox := BoxMesh.new()
		sbox.size = Vector3(size.x * (0.68 - 0.12 * i), size.y * 0.42, size.z * (0.42 + 0.1 * i))
		sub.mesh = sbox
		sub.material_override = mat
		var x_off := (-0.12 if (i % 2 == 0) else 0.14) * size.x
		sub.position = Vector3(x_off, -size.y * 0.18 + t * size.y * 0.35, size.z * 0.36)
		sub.rotation.y = (0.12 if (i % 2 == 0) else -0.10)
		body.add_child(sub)
	return body


static func add_crystal_cluster(
	parent: Node3D,
	pos: Vector3,
	color: Color,
	scale_f := 1.0,
	add_light := false
) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)

	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = color
	cmat.roughness = 0.22
	cmat.metallic = 0.15
	cmat.emission_enabled = true
	cmat.emission = color
	cmat.emission_energy_multiplier = 1.6

	var offsets: Array[Vector3] = [
		Vector3(0.0, 0.72, 0.0),
		Vector3(-0.32, 0.46, 0.20),
		Vector3(0.30, 0.52, -0.16),
		Vector3(0.12, 0.38, 0.34),
	]
	var tilts: Array[Vector3] = [
		Vector3(0.08, 0.2, -0.06),
		Vector3(0.30, 0.6, 0.26),
		Vector3(-0.24, -0.4, -0.28),
		Vector3(0.28, -0.9, 0.15),
	]
	var heights := [1.55, 1.05, 1.15, 0.85]
	var radii := [0.24, 0.17, 0.18, 0.14]

	for i in offsets.size():
		var shard := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.03 * scale_f
		cm.bottom_radius = radii[i] * scale_f
		cm.height = heights[i] * scale_f
		cm.radial_segments = 6
		shard.mesh = cm
		shard.material_override = cmat
		shard.position = offsets[i] * scale_f
		shard.rotation = tilts[i]
		root.add_child(shard)

	if add_light:
		var omni := OmniLight3D.new()
		omni.light_color = color
		omni.light_energy = 1.8
		omni.omni_range = 9.0 * scale_f
		omni.shadow_enabled = false
		omni.position = Vector3(0.0, 1.3 * scale_f, 0.0)
		root.add_child(omni)

	return root


static func add_supply_cart(
	parent: Node3D,
	pos: Vector3,
	rot_y: float,
	wood_mat: Material,
	stone_mat: Material
) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.position = pos
	body.rotation.y = rot_y
	parent.add_child(body)

	var col := CollisionShape3D.new()
	var bsh := BoxShape3D.new()
	bsh.size = Vector3(2.2, 1.25, 1.35)
	col.shape = bsh
	col.position = Vector3(0.0, 0.62, 0.0)
	body.add_child(col)

	var bed := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2.0, 0.24, 1.15)
	bed.mesh = bm
	bed.material_override = wood_mat
	bed.position = Vector3(0.0, 0.54, 0.0)
	body.add_child(bed)

	for sz in [-0.52, 0.52]:
		var wall := MeshInstance3D.new()
		var wm := BoxMesh.new()
		wm.size = Vector3(1.96, 0.42, 0.10)
		wall.mesh = wm
		wall.material_override = wood_mat
		wall.position = Vector3(0.0, 0.85, sz)
		body.add_child(wall)

	for sx in [-0.65, 0.65]:
		for sz in [-0.62, 0.62]:
			var wheel := MeshInstance3D.new()
			var wmesh := CylinderMesh.new()
			wmesh.top_radius = 0.34
			wmesh.bottom_radius = 0.34
			wmesh.height = 0.12
			wmesh.radial_segments = 12
			wheel.mesh = wmesh
			wheel.material_override = stone_mat
			wheel.rotation.x = PI * 0.5
			wheel.position = Vector3(sx, 0.34, sz)
			body.add_child(wheel)

	return body


static func add_crate_pile(parent: Node3D, pos: Vector3, wood_mat: Material, rot_y := 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.position = pos
	body.rotation.y = rot_y
	parent.add_child(body)

	var col := CollisionShape3D.new()
	var bsh := BoxShape3D.new()
	bsh.size = Vector3(1.55, 1.25, 1.45)
	col.shape = bsh
	col.position = Vector3(0.0, 0.62, 0.0)
	body.add_child(col)

	var crates := [
		[Vector3(-0.34, 0.42, -0.20), Vector3(0.84, 0.84, 0.84), 0.1],
		[Vector3(0.42, 0.36, 0.24), Vector3(0.72, 0.72, 0.72), -0.25],
		[Vector3(-0.18, 1.06, -0.10), Vector3(0.56, 0.52, 0.56), 0.35],
	]
	for c in crates:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = c[1]
		mi.mesh = bm
		mi.material_override = wood_mat
		mi.position = c[0]
		mi.rotation.y = c[2]
		body.add_child(mi)

	return body


static func add_lantern_post(
	parent: Node3D,
	pos: Vector3,
	wood_mat: Material,
	glow_color: Color,
	add_light := false
) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)

	var post := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.09
	pm.bottom_radius = 0.13
	pm.height = 2.7
	pm.radial_segments = 8
	post.mesh = pm
	post.material_override = wood_mat
	post.position = Vector3(0.0, 1.35, 0.0)
	root.add_child(post)

	var arm := MeshInstance3D.new()
	var am := BoxMesh.new()
	am.size = Vector3(0.75, 0.10, 0.10)
	arm.mesh = am
	arm.material_override = wood_mat
	arm.position = Vector3(0.32, 2.55, 0.0)
	root.add_child(arm)

	var lmat := StandardMaterial3D.new()
	lmat.albedo_color = glow_color
	lmat.emission_enabled = true
	lmat.emission = glow_color
	lmat.emission_energy_multiplier = 2.1

	var orb := MeshInstance3D.new()
	var om := BoxMesh.new()
	om.size = Vector3(0.24, 0.34, 0.24)
	orb.mesh = om
	orb.material_override = lmat
	orb.position = Vector3(0.62, 2.30, 0.0)
	root.add_child(orb)

	if add_light:
		var omni := OmniLight3D.new()
		omni.light_color = glow_color
		omni.light_energy = 1.65
		omni.omni_range = 8.5
		omni.shadow_enabled = false
		omni.position = Vector3(0.62, 2.25, 0.0)
		root.add_child(omni)

	return root


static func add_brazier(
	parent: Node3D,
	pos: Vector3,
	stone_mat: Material,
	flame_color: Color,
	add_light := false
) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)

	var base := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.42
	bm.bottom_radius = 0.62
	bm.height = 0.72
	bm.radial_segments = 10
	base.mesh = bm
	base.material_override = stone_mat
	base.position = Vector3(0.0, 0.36, 0.0)
	root.add_child(base)

	var bowl := MeshInstance3D.new()
	var bwm := CylinderMesh.new()
	bwm.top_radius = 0.68
	bwm.bottom_radius = 0.38
	bwm.height = 0.32
	bwm.radial_segments = 10
	bowl.mesh = bwm
	bowl.material_override = stone_mat
	bowl.position = Vector3(0.0, 0.84, 0.0)
	root.add_child(bowl)

	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = flame_color
	fmat.emission_enabled = true
	fmat.emission = flame_color
	fmat.emission_energy_multiplier = 2.4

	var flame := MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 0.36
	fm.height = 0.52
	flame.mesh = fm
	flame.material_override = fmat
	flame.position = Vector3(0.0, 1.04, 0.0)
	root.add_child(flame)

	if add_light:
		var omni := OmniLight3D.new()
		omni.light_color = flame_color
		omni.light_energy = 2.0
		omni.omni_range = 10.5
		omni.shadow_enabled = false
		omni.position = Vector3(0.0, 1.45, 0.0)
		root.add_child(omni)

	return root


static func add_ruin_pillar(
	parent: Node3D,
	pos: Vector3,
	height: float,
	stone_mat: Material,
	occludable := false,
	broken := false
) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.position = pos
	parent.add_child(body)

	var col := CollisionShape3D.new()
	var bsh := BoxShape3D.new()
	bsh.size = Vector3(1.5, height, 1.5)
	col.shape = bsh
	col.position = Vector3(0.0, height * 0.5, 0.0)
	body.add_child(col)

	var plinth := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(1.6, 0.42, 1.6)
	plinth.mesh = pm
	plinth.material_override = stone_mat
	plinth.position = Vector3(0.0, 0.21, 0.0)
	body.add_child(plinth)

	var shaft := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.56 if broken else 0.52
	sm.bottom_radius = 0.62
	sm.height = height - 0.5
	sm.radial_segments = 10
	shaft.mesh = sm
	shaft.material_override = stone_mat
	shaft.position = Vector3(0.0, 0.21 + (height - 0.5) * 0.5, 0.0)
	if occludable:
		shaft.add_to_group("occludable")
		plinth.add_to_group("occludable")
	body.add_child(shaft)

	if not broken:
		var cap := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(1.48, 0.36, 1.48)
		cap.mesh = cm
		cap.material_override = stone_mat
		cap.position = Vector3(0.0, height - 0.18, 0.0)
		if occludable:
			cap.add_to_group("occludable")
		body.add_child(cap)

	return body


static func add_mine_track(
	parent: Node3D,
	start_z: float,
	end_z: float,
	x_pos: float,
	y_pos: float,
	wood_mat: Material
) -> Node3D:
	var root := Node3D.new()
	root.position = Vector3(x_pos, y_pos, (start_z + end_z) * 0.5)
	parent.add_child(root)

	var length := absf(end_z - start_z)
	var rail_mat := StandardMaterial3D.new()
	rail_mat.albedo_color = Color(0.28, 0.30, 0.34)
	rail_mat.metallic = 0.65
	rail_mat.roughness = 0.42

	for sx in [-0.52, 0.52]:
		var rail := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(0.09, 0.08, length)
		rail.mesh = rm
		rail.material_override = rail_mat
		rail.position = Vector3(sx, 0.05, 0.0)
		root.add_child(rail)

	var tie_count := maxi(int(length / 1.1), 2)
	for i in tie_count:
		var z_off := -length * 0.5 + (float(i) + 0.5) * (length / float(tie_count))
		var tie := MeshInstance3D.new()
		var tm := BoxMesh.new()
		tm.size = Vector3(1.38, 0.05, 0.20)
		tie.mesh = tm
		tie.material_override = wood_mat
		tie.position = Vector3(0.0, 0.025, z_off)
		root.add_child(tie)

	return root


static func add_energy_gate(
	parent: Node3D,
	center: Vector3,
	width: float,
	gate_color: Color,
	pillar_mat: Material
) -> Node3D:
	var root := Node3D.new()
	root.position = center
	parent.add_child(root)

	for sx in [-1.0, 1.0]:
		add_ruin_pillar(root, Vector3(sx * (width * 0.5 + 0.5), 0.0, 0.0), 3.6, pillar_mat, false, false)

	var barrier := StaticBody3D.new()
	barrier.name = "Barrier"
	barrier.collision_layer = 1
	root.add_child(barrier)

	var col := CollisionShape3D.new()
	var bsh := BoxShape3D.new()
	bsh.size = Vector3(width, 3.2, 0.55)
	col.shape = bsh
	col.position = Vector3(0.0, 1.6, 0.0)
	barrier.add_child(col)

	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(gate_color.r, gate_color.g, gate_color.b, 0.38)
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.emission_enabled = true
	bmat.emission = gate_color
	bmat.emission_energy_multiplier = 1.9

	var veil := MeshInstance3D.new()
	var vm := BoxMesh.new()
	vm.size = Vector3(width, 2.9, 0.16)
	veil.mesh = vm
	veil.material_override = bmat
	veil.position = Vector3(0.0, 1.55, 0.0)
	barrier.add_child(veil)

	return root
