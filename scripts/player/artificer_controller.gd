extends CharacterBody3D
class_name ArtificerController

## Shared Artificer player controller parameterized by CharacterKit (ElunalaKit now,
## KaelKit later). Supports simultaneous Multi-Touch, Gamepad/Controller, and
## Keyboard/Mouse inputs, Double Jump, 2x Wall Bounce, Drop Shadow, Ether Cells,
## Conduit Heat (80-99% Overcharge, 100% 3.0s Thermal Overload), and 10-Socket skills.

signal stats_changed
signal projectile_fired(proj: ElementalProjectile)
signal sfx_requested(sfx_name: String)
signal damage_dealt(amount: float, element: String, is_crit: bool, pos: Vector3)
signal interact_prompt_changed(prompt_text: String, available: bool)
signal callout_requested(text: String, col: Color, world_pos: Vector3)
signal died

const GRAVITY := 24.5
const MELEE_RANGE := 3.6
const CHORD_WINDOW := 0.065

var kit: CharacterKit = null
var camera_rig: IsometricCamera = null
var projectile_container: Node3D = null
var combat_enabled := true
var input_locked := false

# Live Combat Resources
var hp := 160.0
var max_hp := 160.0
var ether_cells := 4.0
var max_ether_cells := 4
var conduit_heat := 0.0       # 0..100
var overload_timer := 0.0     # > 0 => Left Glove locked out for 3.0s (or shorter w/ Thermal Regulator)
var ultimate_charge := 0.0    # 0..100

# Cooldowns & States
var bow_cooldown := 0.0
var dagger_cooldown := 0.0
var boot_cooldown := 0.0
var spell_cooldowns := [0.0, 0.0, 0.0]
var shield_timer := 0.0
var invuln_timer := 0.0
var speed_boost_timer := 0.0
var charge_hold_time := 0.0
var is_charging_bow := false

# Traversal state
var _jumps_left := 2
var _wall_bounces_left := 2
var _wall_bounce_air_bonus := false
var _dash_vel := Vector3.ZERO
var _dash_timer := 0.0
var _stone_dropping := false
var _perfect_dodge_timer := 0.0
var _dash_strike_timer := 0.0
var _shield_charges := 0
var _aegis_vfx: Node3D = null
var _sanctuary_timer := 0.0
var _sanctuary_center := Vector3.ZERO
var _sanctuary_radius := 4.6

# Unified External Input State (populated by TouchControls + Gamepad + KB/M)
var touch_move_vec := Vector2.ZERO
var touch_aim_vec := Vector2.ZERO
var touch_aim_active := false
var touch_bow_charging := false
var touch_lock_on := false
var scripted_move := Vector3.ZERO
var scripted_aim := Vector3.ZERO
var locked_target: Node3D = null
var _lock_reticle: MeshInstance3D = null
var _chord_pending_slot := -1
var _chord_timer := 0.0
var _chord_ult_consumed := false

# Rig & Animation
var _model_pivot: Node3D = null
var _flip_pivot: Node3D = null
var _skeleton: Skeleton3D = null
var _rest_rot: Dictionary = {}
var _global_rest_basis: Dictionary = {}
var _global_rest_pos: Dictionary = {}
var _bone_pose_cur: Dictionary = {}
var _hips_offset_cur := Vector3.ZERO
var _rest_ua_dir_L := Vector3.DOWN
var _rest_la_dir_L := Vector3.DOWN
var _rest_hand_dir_L := Vector3.DOWN
var _rest_ua_dir_R := Vector3.DOWN
var _rest_la_dir_R := Vector3.DOWN
var _rest_hand_dir_R := Vector3.DOWN
var _rest_ul_dir_L := Vector3.DOWN
var _rest_ll_dir_L := Vector3.DOWN
var _rest_ul_dir_R := Vector3.DOWN
var _rest_ll_dir_R := Vector3.DOWN

var _aim_dir := Vector3(0.0, 0.0, -1.0)
var _run_cycle := 0.0
var _idle_time := 0.0
var _recoil_timer := 0.0
var _dagger_anim_timer := 0.0
var _spell_anim_timer := 0.0
var _combat_stance_timer := 0.0
var _land_timer := 0.0
var _was_on_floor := true
var _double_jump_flip_t := 0.0
var _nearby_interactable: Node3D = null

var _bow_mount: Node3D = null
var _dagger_mesh: Node3D = null
var _hip_dagger_node: Node3D = null
var _nocked_arrow_node: Node3D = null
var _drawn_string_mesh: MeshInstance3D = null
var _drawn_string_im: ImmediateMesh = null
var _static_string_mesh: MeshInstance3D = null
var _static_string_surf := -1
var _static_string_mat: Material = null
var _hidden_string_mat: StandardMaterial3D = null
var _auracite_gem_mat: StandardMaterial3D = null


func _ready() -> void:
	if kit == null:
		kit = ElunalaKit.create()
	add_to_group("player")
	collision_layer = 2   # Player
	collision_mask = 33   # World (1) + WallBounce (32)
	_setup_collider()
	_load_character_model()
	var ds := DropShadow.new()
	ds.name = "DropShadow"
	ds.base_radius = 0.56
	add_child(ds)
	refresh_from_game_state(true)


func _setup_collider() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.40
	cap.height = 1.66
	col.shape = cap
	col.position = Vector3(0.0, 0.84, 0.0)
	add_child(col)


func _load_character_model() -> void:
	_model_pivot = Node3D.new()
	_model_pivot.name = "ModelPivot"
	add_child(_model_pivot)

	_flip_pivot = Node3D.new()
	_flip_pivot.name = "FlipPivot"
	_flip_pivot.position = Vector3(0.0, 0.85, 0.0)
	_model_pivot.add_child(_flip_pivot)

	var ps := load(kit.model_scene_path) as PackedScene
	var inst := ps.instantiate()
	inst.name = "ElunalaModel"
	inst.position = Vector3(0.0, -0.85, 0.0)
	inst.rotation.y = PI  # Face -Z forward
	_flip_pivot.add_child(inst)

	var ap := _find_ap(inst)
	if ap:
		ap.stop()

	_enhance_elunala_materials(inst)
	_skeleton = _find_skel(inst)
	if _skeleton:
		var tracked := [
			"Hips", "Spine", "Spine1", "Spine2", "Neck", "Head",
			"Shoulder.L", "UpperArm.L", "LowerArm.L", "Hand.L",
			"Shoulder.R", "UpperArm.R", "LowerArm.R", "Hand.R",
			"Thumb_01.L", "Thumb_02.L", "Index_01.L", "Index_02.L",
			"Middle_01.L", "Middle_02.L", "Ring_01.L", "Ring_02.L", "Pinky_01.L", "Pinky_02.L",
			"Thumb_01.R", "Thumb_02.R", "Index_01.R", "Index_02.R",
			"Middle_01.R", "Middle_02.R", "Ring_01.R", "Ring_02.R", "Pinky_01.R", "Pinky_02.R",
			"UpperLeg.L", "LowerLeg.L", "Foot.L", "Toe.L",
			"UpperLeg.R", "LowerLeg.R", "Foot.R", "Toe.R",
			"Hair_Braid_L_01", "Hair_Braid_L_02", "Hair_Braid_R_01", "Hair_Braid_R_02",
			"Hair_Back_C_01", "Hair_Back_C_02", "Hair_Back_C_03",
			"Hair_Back_L_01", "Hair_Back_L_02", "Hair_Back_L_03",
			"Hair_Back_R_01", "Hair_Back_R_02", "Hair_Back_R_03",
			"Skirt_Front_01", "Skirt_Front_02", "Skirt_Back_01", "Skirt_Back_02",
			"Skirt_L_01", "Skirt_L_02", "Skirt_R_01", "Skirt_R_02",
			"Socket_Bow_Hand_L", "Socket_Weapon_Hand_R",
		]
		for bname in tracked:
			var idx := _skeleton.find_bone(bname)
			if idx >= 0:
				var q_rest := Quaternion(_skeleton.get_bone_rest(idx).basis)
				_rest_rot[bname] = q_rest
				_bone_pose_cur[bname] = q_rest
				var grest := _skeleton.get_bone_global_rest(idx)
				_global_rest_basis[bname] = grest.basis
				_global_rest_pos[bname] = grest.origin

		_rest_ua_dir_L = _dir_between("UpperArm.L", "LowerArm.L")
		_rest_la_dir_L = _dir_between("LowerArm.L", "Hand.L")
		_rest_hand_dir_L = _dir_between("Hand.L", "Socket_Bow_Hand_L")
		_rest_ua_dir_R = _dir_between("UpperArm.R", "LowerArm.R")
		_rest_la_dir_R = _dir_between("LowerArm.R", "Hand.R")
		_rest_hand_dir_R = _dir_between("Hand.R", "Socket_Weapon_Hand_R")
		_rest_ul_dir_L = _dir_between("UpperLeg.L", "LowerLeg.L")
		_rest_ll_dir_L = _dir_between("LowerLeg.L", "Foot.L")
		_rest_ul_dir_R = _dir_between("UpperLeg.R", "LowerLeg.R")
		_rest_ll_dir_R = _dir_between("LowerLeg.R", "Foot.R")

		_setup_hand_weapons(inst)


func _dir_between(a_name: String, b_name: String) -> Vector3:
	if not _global_rest_pos.has(a_name) or not _global_rest_pos.has(b_name):
		return Vector3.DOWN
	var d: Vector3 = (_global_rest_pos[b_name] as Vector3) - (_global_rest_pos[a_name] as Vector3)
	return d.normalized() if d.length_squared() > 1e-6 else Vector3.DOWN


func _find_node_named(n: Node, target_name: String) -> Node3D:
	if n is Node3D and n.name == target_name:
		return n as Node3D
	for c in n.get_children():
		var r := _find_node_named(c, target_name)
		if r != null:
			return r
	return null


func _setup_hand_weapons(inst: Node) -> void:
	# Hide any static A-pose bow if present; track hip dagger visibility
	var legacy_bow := _find_node_named(inst, "Spellblade_Bow")
	if legacy_bow != null:
		legacy_bow.visible = false
	_hip_dagger_node = _find_node_named(inst, "Spellblade_Dagger")

	# 1. Mount Ornate Recurve Bow cleanly inside Left Hand palm (Socket_Bow_Hand_L)
	if _skeleton.find_bone("Socket_Bow_Hand_L") >= 0:
		var bow_attach := BoneAttachment3D.new()
		bow_attach.name = "BowHandAttachment"
		bow_attach.bone_name = "Socket_Bow_Hand_L"
		_skeleton.add_child(bow_attach)

		_bow_mount = Node3D.new()
		_bow_mount.name = "BowMount"
		var sock_l_basis: Basis = _global_rest_basis["Socket_Bow_Hand_L"]
		var desired_bow_basis := _make_frame(_rest_hand_dir_L, Vector3(0.0, 0.0, 1.0))
		_bow_mount.transform.basis = sock_l_basis.inverse() * desired_bow_basis
		# Offset slightly along Bow +Z so the grip centers inside curled fingers
		_bow_mount.position = _bow_mount.transform.basis * Vector3(0.0, 0.0, 0.014)
		bow_attach.add_child(_bow_mount)

		var bps := load("res://assets/models/spellblade_bow.glb") as PackedScene
		if bps != null:
			var b_inst := bps.instantiate()
			_bow_mount.add_child(b_inst)
			_enhance_elunala_materials(b_inst)
			_locate_static_bowstring(b_inst)

		_auracite_gem_mat = StandardMaterial3D.new()
		_auracite_gem_mat.albedo_color = Color(1.0, 0.44, 0.14)
		_auracite_gem_mat.emission_enabled = true
		_auracite_gem_mat.emission = Color(1.0, 0.44, 0.14)
		_auracite_gem_mat.emission_energy_multiplier = 3.2
		var gem_mi := MeshInstance3D.new()
		var gm := BoxMesh.new()
		gm.size = Vector3(0.028, 0.046, 0.028)
		gem_mi.mesh = gm
		gem_mi.material_override = _auracite_gem_mat
		gem_mi.position = Vector3(0.0, 0.028, 0.042)
		gem_mi.rotation = Vector3(0.25, 0.78, 0.0)
		_bow_mount.add_child(gem_mi)

		_create_draw_arrow_vfx(_bow_mount)

	# 2. Mount Off-Hand Dagger cleanly inside Right Hand palm (Socket_Weapon_Hand_R)
	if _skeleton.find_bone("Socket_Weapon_Hand_R") >= 0:
		var dag_attach := BoneAttachment3D.new()
		dag_attach.name = "DaggerHandAttachment"
		dag_attach.bone_name = "Socket_Weapon_Hand_R"
		_skeleton.add_child(dag_attach)

		_dagger_mesh = Node3D.new()
		_dagger_mesh.name = "DaggerMount"
		_dagger_mesh.visible = false
		var sock_r_basis: Basis = _global_rest_basis["Socket_Weapon_Hand_R"]
		var blade_fwd := (Vector3(0.0, 0.0, 1.0) * 0.85 + _rest_hand_dir_R * 0.52).normalized()
		var desired_dag_basis := _make_frame_yz(-blade_fwd, Vector3(-1.0, 0.25, 0.0))
		_dagger_mesh.transform.basis = sock_r_basis.inverse() * desired_dag_basis
		dag_attach.add_child(_dagger_mesh)

		var dps := load("res://assets/models/spellblade_dagger.glb") as PackedScene
		if dps != null:
			var d_inst := dps.instantiate()
			d_inst.position = Vector3(0.0, -0.052, 0.0)
			d_inst.scale = Vector3.ONE * 1.15
			_dagger_mesh.add_child(d_inst)
			_enhance_elunala_materials(d_inst)


func _locate_static_bowstring(n: Node) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var mi := n as MeshInstance3D
		for si in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(si)
			var is_string_mat := (mat != null and "bowstring" in mat.resource_name.to_lower())
			var mdt := MeshDataTool.new()
			var is_string_geom := false
			if mi.mesh is ArrayMesh and mdt.create_from_surface(mi.mesh as ArrayMesh, si) == OK and mdt.get_vertex_count() > 0:
				var max_z := -99.0
				for vi in mdt.get_vertex_count():
					max_z = maxf(max_z, mdt.get_vertex(vi).z)
				if max_z < -0.14:
					is_string_geom = true
			if is_string_mat or is_string_geom:
				_static_string_mesh = mi
				_static_string_surf = si
				_static_string_mat = mat
				return
	for c in n.get_children():
		_locate_static_bowstring(c)


func _create_draw_arrow_vfx(bow_mount: Node3D) -> void:
	_nocked_arrow_node = Node3D.new()
	_nocked_arrow_node.name = "NockedArrow"
	_nocked_arrow_node.visible = false
	bow_mount.add_child(_nocked_arrow_node)

	var shaft := MeshInstance3D.new()
	var scyl := CylinderMesh.new()
	scyl.top_radius = 0.0032
	scyl.bottom_radius = 0.0032
	scyl.height = 0.68
	shaft.mesh = scyl
	shaft.rotation.x = PI * 0.5
	shaft.position = Vector3(0.0, 0.0, 0.34)
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.45, 0.26, 0.14)
	smat.roughness = 0.45
	shaft.material_override = smat
	_nocked_arrow_node.add_child(shaft)

	var tip := MeshInstance3D.new()
	var tcone := CylinderMesh.new()
	tcone.top_radius = 0.0
	tcone.bottom_radius = 0.012
	tcone.height = 0.065
	tip.mesh = tcone
	tip.rotation.x = PI * 0.5
	tip.position = Vector3(0.0, 0.0, 0.70)
	var tmat := StandardMaterial3D.new()
	tmat.albedo_color = Color(1.0, 0.65, 0.22)
	tmat.emission_enabled = true
	tmat.emission = Color(1.0, 0.52, 0.14)
	tmat.emission_energy_multiplier = 2.6
	tip.material_override = tmat
	_nocked_arrow_node.add_child(tip)

	_drawn_string_im = ImmediateMesh.new()
	_drawn_string_mesh = MeshInstance3D.new()
	_drawn_string_mesh.mesh = _drawn_string_im
	_drawn_string_mesh.visible = false
	var st_mat := StandardMaterial3D.new()
	st_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	st_mat.albedo_color = Color(1.0, 0.88, 0.56)
	_drawn_string_mesh.material_override = st_mat
	bow_mount.add_child(_drawn_string_mesh)

	_hidden_string_mat = StandardMaterial3D.new()
	_hidden_string_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hidden_string_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hidden_string_mat.albedo_color = Color(0.0, 0.0, 0.0, 0.0)


func _find_skel(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var r := _find_skel(c)
		if r:
			return r
	return null


func _find_ap(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var r := _find_ap(c)
		if r:
			return r
	return null


func refresh_from_game_state(full_heal: bool = false) -> void:
	max_hp = GameState.get_max_hp()
	if full_heal:
		hp = max_hp
		ether_cells = float(kit.base_max_ether_cells)
		conduit_heat = 0.0
		overload_timer = 0.0
		ultimate_charge = 0.0
	else:
		hp = minf(hp, max_hp)
	max_ether_cells = kit.base_max_ether_cells + (1 if GameState.has_passive("pas_kinetic_siphon") else 0)
	ether_cells = minf(ether_cells, float(max_ether_cells))
	if _auracite_gem_mat != null:
		var elem_col: Color = AuraciteDB.get_crystal(GameState.sockets.get("bow_element", "elem_blaze")).get("color", Color(1.0, 0.44, 0.14))
		_auracite_gem_mat.albedo_color = elem_col
		_auracite_gem_mat.emission = elem_col
	stats_changed.emit()


func _enhance_elunala_materials(root: Node) -> void:
	var l_nrm: Texture2D = load("res://assets/textures/character/leather_normal.jpg") if ResourceLoader.exists("res://assets/textures/character/leather_normal.jpg") else null
	var l_rgh: Texture2D = load("res://assets/textures/character/leather_rough.jpg") if ResourceLoader.exists("res://assets/textures/character/leather_rough.jpg") else null
	var f_nrm: Texture2D = load("res://assets/textures/character/fabric_normal.jpg") if ResourceLoader.exists("res://assets/textures/character/fabric_normal.jpg") else null
	_apply_pbr_detail_walk(root, l_nrm, l_rgh, f_nrm)


func _apply_pbr_detail_walk(n: Node, l_nrm: Texture2D, l_rgh: Texture2D, f_nrm: Texture2D) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var mi := n as MeshInstance3D
		var node_tag := mi.name.to_lower()
		for si in mi.mesh.get_surface_count():
			var base_mat := mi.get_active_material(si)
			if not (base_mat is StandardMaterial3D):
				continue
			var mname := base_mat.resource_name.to_lower() + " " + node_tag
			if "bowstring" in mname:
				continue
			var sm := (base_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			if "gold" in mname or "ornate" in mname or "circlet" in mname:
				sm.metallic = 0.86
				sm.roughness = 0.24
				sm.clearcoat_enabled = true
				sm.clearcoat = 0.45
			elif "steel" in mname or "blade" in mname:
				sm.metallic = 0.92
				sm.roughness = 0.20
			elif "leather" in mname or "strap" in mname or "belt" in mname or "quiver" in mname or "glove" in mname:
				if l_nrm != null and sm.normal_texture == null:
					sm.normal_enabled = true
					sm.normal_scale = 0.80
					sm.normal_texture = l_nrm
					sm.uv1_scale = Vector3(2.4, 2.4, 2.4)
				if l_rgh != null and sm.roughness_texture == null:
					sm.roughness = 0.90
					sm.roughness_texture = l_rgh
			elif "ivory" in mname or "cloth" in mname or "skirt" in mname or "coat" in mname or "armor" in mname:
				if f_nrm != null and sm.normal_texture == null:
					sm.normal_enabled = true
					sm.normal_scale = 0.42
					sm.normal_texture = f_nrm
					sm.uv1_scale = Vector3(3.8, 3.8, 3.8)
				sm.rim_enabled = true
				sm.rim = 0.26
				sm.rim_tint = 0.60
			elif "hair" in mname or "skin" in mname or "face" in mname:
				sm.rim_enabled = true
				sm.rim = 0.22
				sm.rim_tint = 0.68
			mi.set_surface_override_material(si, sm)
	for c in n.get_children():
		_apply_pbr_detail_walk(c, l_nrm, l_rgh, f_nrm)


func set_nearby_interactable(node: Node3D, prompt: String) -> void:
	_nearby_interactable = node
	interact_prompt_changed.emit(prompt, node != null)


func is_overcharged() -> bool:
	return overload_timer <= 0.0 and conduit_heat >= 80.0 and conduit_heat < 100.0


func _physics_process(delta: float) -> void:
	_idle_time += delta
	if input_locked:
		velocity = Vector3.ZERO
		_animate_rig(0.0, false, delta)
		return

	_tick_timers_and_resources(delta)

	# 1. Unified Movement Vector (Keyboard + Gamepad Left Stick + Touch Virtual Joystick)
	var kb_move := Vector2(
		Input.get_axis("move_left", "move_right"),
		Input.get_axis("move_up", "move_down")
	)
	var raw_move := touch_move_vec if touch_move_vec.length() > 0.08 else kb_move
	if raw_move.length() > 1.0:
		raw_move = raw_move.normalized()

	var iso_fwd := Vector3(-1.0, 0.0, -1.0).normalized()
	var iso_right := Vector3(1.0, 0.0, -1.0).normalized()
	var move_world := iso_right * raw_move.x - iso_fwd * raw_move.y
	if scripted_move.length_squared() > 0.01:
		move_world = scripted_move

	# 2. Horizontal velocity & dash / stone drop (ground bow charge commits speed!)
	var spd := kit.move_speed * (1.22 if speed_boost_timer > 0.0 else 1.0)
	if is_charging_bow and is_on_floor():
		spd *= 0.55
	if _dash_timer > 0.0:
		_dash_timer -= delta
		velocity.x = _dash_vel.x
		velocity.z = _dash_vel.z
		velocity.y = 0.0
	else:
		velocity.x = move_world.x * spd
		velocity.z = move_world.z * spd

	# 3. Gravity, Jump, Double Jump & Wall Bounce
	var on_floor_now := is_on_floor()
	if on_floor_now:
		if not _was_on_floor:
			_land_timer = 0.22
			_double_jump_flip_t = 0.0
		if _stone_dropping:
			_stone_dropping = false
			_detonate_stone_drop()
		_jumps_left = 2 if kit.has_double_jump else 1
		_wall_bounces_left = kit.max_wall_bounces
		_wall_bounce_air_bonus = false
		if velocity.y < 0.0:
			velocity.y = 0.0
	else:
		velocity.y -= GRAVITY * delta
		if _stone_dropping:
			velocity.y = minf(velocity.y, -24.0)
	_was_on_floor = on_floor_now

	if Input.is_action_just_pressed("jump"):
		try_jump(move_world)

	move_and_slide()

	# 4. Aiming (Scripted > Lock-On > Touch aim drag > Gamepad Right Stick > Character Facing)
	var lock_held := combat_enabled and (Input.is_action_pressed("lock_on") or touch_lock_on)
	if lock_held:
		var target_invalid := (locked_target == null or not is_instance_valid(locked_target) or (locked_target is EnemyBase and (locked_target as EnemyBase).hp <= 0.0) or global_position.distance_to(locked_target.global_position) > 22.0)
		if target_invalid:
			locked_target = _find_nearest_enemy(18.0)
	else:
		locked_target = null
	_update_lock_reticle(delta)

	var pad_aim := Vector2(
		Input.get_axis("aim_left", "aim_right"),
		Input.get_axis("aim_up", "aim_down")
	)
	if scripted_aim.length_squared() > 0.01:
		_aim_dir = Vector3(scripted_aim.x, 0.0, scripted_aim.z).normalized()
	elif locked_target != null:
		var to_lock := locked_target.global_position - global_position
		to_lock.y = 0.0
		if to_lock.length_squared() > 0.01:
			_aim_dir = to_lock.normalized()
	elif touch_aim_active and touch_aim_vec.length() > 0.12:
		_aim_dir = (iso_right * touch_aim_vec.x - iso_fwd * touch_aim_vec.y).normalized()
	elif pad_aim.length() > 0.24:
		_aim_dir = (iso_right * pad_aim.x - iso_fwd * pad_aim.y).normalized()
	elif move_world.length_squared() > 0.04:
		_aim_dir = move_world.normalized()

	var desired_yaw := atan2(-_aim_dir.x, -_aim_dir.z)
	_model_pivot.rotation.y = lerp_angle(_model_pivot.rotation.y, desired_yaw, minf(1.0, delta * 15.0))

	# 5. Interact First (Priority A over Boots when standing inside a prompt)
	var interacted_now := false
	if Input.is_action_just_pressed("interact") and _nearby_interactable != null:
		if _nearby_interactable.has_method("interact"):
			_nearby_interactable.interact(self)
			interacted_now = true

	# 6. Combat Actions (Nintendo Switch / 1:1 Keyboard / Touch)
	if combat_enabled:
		var bow_held := Input.is_action_pressed("bow_fire") or touch_bow_charging
		var draw_full_thresh := 0.20 if _dash_strike_timer > 0.0 else 0.34
		var draw_auto_thresh := 0.34 if _dash_strike_timer > 0.0 else 0.48
		if bow_held:
			if not is_charging_bow:
				is_charging_bow = true
				charge_hold_time = 0.0
			charge_hold_time += delta
			if bow_cooldown <= 0.0 and charge_hold_time >= draw_auto_thresh:
				fire_bow(true)
				charge_hold_time = 0.0
		elif is_charging_bow:
			var full_draw := charge_hold_time >= draw_full_thresh
			is_charging_bow = false
			charge_hold_time = 0.0
			if bow_cooldown <= 0.0:
				fire_bow(full_draw)

		if Input.is_action_just_pressed("dagger_defense"):
			trigger_dagger_action()
		if not interacted_now and Input.is_action_just_pressed("boot_skill"):
			trigger_boot_skill()

		# R + L Ultimate Chord Buffer (instant 0ms spells when Ultimate < 100%, 65ms chord window at 100%)
		if not Input.is_action_pressed("spell_1") and not Input.is_action_pressed("spell_2"):
			_chord_ult_consumed = false
		if _chord_pending_slot != -1:
			_chord_timer -= delta
			var other_act := "spell_2" if _chord_pending_slot == 0 else "spell_1"
			if Input.is_action_pressed(other_act):
				_chord_pending_slot = -1
				_chord_timer = 0.0
				_chord_ult_consumed = true
				trigger_weapon_ultimate()
			elif _chord_timer <= 0.0:
				var pending_slot := _chord_pending_slot
				_chord_pending_slot = -1
				cast_glove_spell(pending_slot)
		else:
			var s1_just := Input.is_action_just_pressed("spell_1")
			var s2_just := Input.is_action_just_pressed("spell_2")
			if ultimate_charge >= 100.0:
				if (s1_just and Input.is_action_pressed("spell_2")) or (s2_just and Input.is_action_pressed("spell_1")):
					_chord_ult_consumed = true
					trigger_weapon_ultimate()
				elif s1_just and not _chord_ult_consumed:
					_chord_pending_slot = 0
					_chord_timer = CHORD_WINDOW
				elif s2_just and not _chord_ult_consumed:
					_chord_pending_slot = 1
					_chord_timer = CHORD_WINDOW
			else:
				if s1_just:
					cast_glove_spell(0)
				if s2_just:
					cast_glove_spell(1)

		if Input.is_action_just_pressed("spell_3"):
			cast_glove_spell(2)
		if Input.is_action_just_pressed("ultimate"):
			trigger_weapon_ultimate()

		for kv in [["item_up", "up"], ["item_right", "right"], ["item_down", "down"], ["item_left", "left"]]:
			if Input.is_action_just_pressed(kv[0]):
				use_quick_item(kv[1])

	_animate_rig(move_world.length(), not is_on_floor(), delta)


func _tick_timers_and_resources(delta: float) -> void:
	if bow_cooldown > 0.0: bow_cooldown = maxf(0.0, bow_cooldown - delta)
	if dagger_cooldown > 0.0: dagger_cooldown = maxf(0.0, dagger_cooldown - delta)
	if boot_cooldown > 0.0: boot_cooldown = maxf(0.0, boot_cooldown - delta)
	if shield_timer > 0.0:
		shield_timer = maxf(0.0, shield_timer - delta)
		if shield_timer <= 0.0:
			_shield_charges = 0
			if _aegis_vfx != null and is_instance_valid(_aegis_vfx):
				_aegis_vfx.queue_free()
			_aegis_vfx = null
	if invuln_timer > 0.0: invuln_timer = maxf(0.0, invuln_timer - delta)
	if _perfect_dodge_timer > 0.0: _perfect_dodge_timer = maxf(0.0, _perfect_dodge_timer - delta)
	if _dash_strike_timer > 0.0: _dash_strike_timer = maxf(0.0, _dash_strike_timer - delta)
	if speed_boost_timer > 0.0: speed_boost_timer = maxf(0.0, speed_boost_timer - delta)
	if _sanctuary_timer > 0.0:
		_sanctuary_timer = maxf(0.0, _sanctuary_timer - delta)
		var player_d := Vector2(global_position.x - _sanctuary_center.x, global_position.z - _sanctuary_center.z).length()
		if player_d <= _sanctuary_radius and hp < max_hp:
			hp = minf(max_hp, hp + 5.0 * delta)
		for e in get_tree().get_nodes_in_group("enemies"):
			if is_instance_valid(e) and e is EnemyBase:
				var eb := e as EnemyBase
				var ed := Vector2(eb.global_position.x - _sanctuary_center.x, eb.global_position.z - _sanctuary_center.z).length()
				if ed <= _sanctuary_radius:
					eb.apply_slow_field(0.45)
	if _recoil_timer > 0.0: _recoil_timer = maxf(0.0, _recoil_timer - delta)
	if _spell_anim_timer > 0.0: _spell_anim_timer = maxf(0.0, _spell_anim_timer - delta)
	if _combat_stance_timer > 0.0: _combat_stance_timer = maxf(0.0, _combat_stance_timer - delta)
	if _land_timer > 0.0: _land_timer = maxf(0.0, _land_timer - delta)
	if _double_jump_flip_t > 0.0 and _double_jump_flip_t < 1.0:
		_double_jump_flip_t = minf(1.0, _double_jump_flip_t + delta / 0.42)
	if _dagger_anim_timer > 0.0:
		_dagger_anim_timer = maxf(0.0, _dagger_anim_timer - delta)
	var dagger_drawn := _dagger_anim_timer > 0.0
	if _dagger_mesh:
		_dagger_mesh.visible = dagger_drawn
	if _hip_dagger_node:
		_hip_dagger_node.visible = not dagger_drawn
	for i in 3:
		if spell_cooldowns[i] > 0.0:
			spell_cooldowns[i] = maxf(0.0, spell_cooldowns[i] - delta)

	# Out-of-combat / slow passive Ether Cell trickle
	var cell_regen := 0.28 if combat_enabled else 0.90
	ether_cells = minf(float(max_ether_cells), ether_cells + cell_regen * delta)

	# Conduit Heat venting & Thermal Overload lockout
	var cool_mult := 1.40 if GameState.has_passive("pas_thermal_reg") else 1.0
	if overload_timer > 0.0:
		overload_timer = maxf(0.0, overload_timer - delta)
		conduit_heat = lerpf(conduit_heat, 0.0, minf(1.0, delta * 1.4))
		if overload_timer <= 0.0:
			conduit_heat = 0.0
	else:
		conduit_heat = maxf(0.0, conduit_heat - 11.5 * cool_mult * delta)

	stats_changed.emit()


func try_jump(move_dir_override: Vector3 = Vector3.ZERO) -> void:
	if input_locked:
		return
	var mv := move_dir_override
	if mv.length_squared() < 0.01:
		mv = Vector3(velocity.x, 0.0, velocity.z)
		if mv.length_squared() > 0.04:
			mv = mv.normalized()
		else:
			mv = _aim_dir

	# 1. Wall Bounce check if airborne adjacent to a vertical wall face
	if not is_on_floor() and _wall_bounces_left > 0:
		var wall_normal := _detect_adjacent_wall()
		if wall_normal.length_squared() > 0.1:
			_wall_bounces_left -= 1
			_wall_bounce_air_bonus = true
			var kick_dir := (wall_normal * 0.72 + mv * 0.55).normalized()
			_dash_vel = Vector3(kick_dir.x * 9.8, 0.0, kick_dir.z * 9.8)
			_dash_timer = 0.18
			velocity.y = kit.double_jump_velocity * 1.06
			if GameState.has_passive("pas_gale_weave"):
				speed_boost_timer = 2.5
			sfx_requested.emit("wall_bounce")
			stats_changed.emit()
			return

	# 2. Ground Jump or Mid-Air Double Jump
	if is_on_floor():
		velocity.y = kit.jump_velocity
		_jumps_left = (1 if kit.has_double_jump else 0)
		sfx_requested.emit("jump")
	elif _jumps_left > 0:
		_jumps_left -= 1
		velocity.y = kit.double_jump_velocity
		_double_jump_flip_t = 0.001
		sfx_requested.emit("double_jump")


func _detect_adjacent_wall() -> Vector3:
	if is_on_wall():
		var wn := get_wall_normal()
		if absf(wn.y) < 0.45:
			return Vector3(wn.x, 0.0, wn.z).normalized()
	var space := get_world_3d().direct_space_state
	if space == null:
		return Vector3.ZERO
	var origin := global_position + Vector3(0.0, 0.9, 0.0)
	for ang in [0.0, PI * 0.5, PI, PI * 1.5, PI * 0.25, PI * 0.75, PI * 1.25, PI * 1.75]:
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * 1.05, 33)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			var n: Vector3 = hit["normal"]
			if absf(n.y) < 0.45:
				return Vector3(n.x, 0.0, n.z).normalized()
	return Vector3.ZERO


func fire_bow(full_draw: bool = false) -> void:
	if not combat_enabled or projectile_container == null or bow_cooldown > 0.0:
		return
	bow_cooldown = 0.42 if full_draw else 0.28
	_recoil_timer = 0.24
	_combat_stance_timer = 0.90
	sfx_requested.emit("bow")

	var elem_cid: String = GameState.sockets["bow_element"]
	var atk_cid: String = GameState.sockets["bow_attack"]
	var elem: String = AuraciteDB.get_crystal(elem_cid).get("element", "blaze")
	var pat: String = AuraciteDB.get_crystal(atk_cid).get("pattern", "crescent")

	var dmg := GameState.get_bow_attack() * (1.55 if full_draw else 0.78)
	var posture := GameState.get_bow_stagger() * (1.45 if full_draw else 0.85)
	if is_overcharged():
		var oc_mult := 1.45 if GameState.has_passive("pas_overcharge_cap") else 1.22
		dmg *= oc_mult
	var is_dash_strike := _dash_strike_timer > 0.0
	if is_dash_strike:
		dmg *= 1.30
		_dash_strike_timer = 0.0
		callout_requested.emit("DASH-STRIKE!", Color(0.55, 0.96, 0.80), global_position + Vector3(0.0, 1.9, 0.0))
	if not is_on_floor():
		dmg *= (1.40 if _wall_bounce_air_bonus else 1.20)
	dmg *= GameState.get_crystal_power_mult(atk_cid)

	var spawn_pos := global_position + Vector3(0.0, 1.08, 0.0) + _aim_dir * 0.65
	var count := 3 if pat == "crescent" else 1
	var spread := deg_to_rad(14.0)
	var pierce_cnt := (4 if pat == "piercer" else 1) + (1 if full_draw else 0)

	for i in count:
		var ang := (float(i) - float(count - 1) * 0.5) * spread
		var dir := _aim_dir.rotated(Vector3.UP, ang)
		var p := ElementalProjectile.new()
		projectile_container.add_child(p)
		p.setup({
			"pos": spawn_pos,
			"dir": dir,
			"damage": dmg * (0.72 if pat == "crescent" else 1.0),
			"posture": posture,
			"element": elem,
			"speed": 36.0 if pat == "piercer" else 24.0,
			"pierce": pierce_cnt,
			"is_aoe": (pat == "crater"),
			"aoe_radius": 2.9,
			"is_crit": full_draw or is_overcharged() or is_dash_strike,
			"is_bow": true,
			"scale": 1.30 if (full_draw or is_dash_strike) else 1.0,
		})
		p.enemy_hit.connect(_on_projectile_hit_enemy)
		projectile_fired.emit(p)


func _on_projectile_hit_enemy(enemy: Node3D, amt: float, _pos_dmg: float, elem: String, crit: bool, hit_pos: Vector3, is_bow: bool) -> void:
	damage_dealt.emit(amt, elem, crit, hit_pos)
	sfx_requested.emit("hit")
	if enemy != null and is_instance_valid(enemy) and enemy.has_method("is_attacker_behind") and enemy.is_attacker_behind(global_position):
		var flank_bonus := amt * 0.25
		enemy.take_damage(flank_bonus, 8.0, Vector3.ZERO, elem, true)
		callout_requested.emit("FLANK CRIT!", Color(1.0, 0.85, 0.30), hit_pos + Vector3(0.0, 0.45, 0.0))
	if is_bow:
		var gain := 0.55 if crit else 0.35
		if _wall_bounce_air_bonus and not is_on_floor():
			gain += 0.50
			_wall_bounce_air_bonus = false
		ether_cells = minf(float(max_ether_cells), ether_cells + gain)

		var ult_gain := 7.5
		if is_overcharged():
			ult_gain *= (1.9 if GameState.has_passive("pas_overcharge_cap") else 1.5)
		ultimate_charge = minf(100.0, ultimate_charge + ult_gain)
		stats_changed.emit()


## Returns the nearest living enemy within horizontal MELEE_RANGE (and vertical overlap).
func find_melee_enemy() -> Node3D:
	var best: Node3D = null
	var best_sq := MELEE_RANGE * MELEE_RANGE
	for e in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(e):
			continue
		var enemy := e as Node3D
		if enemy is EnemyBase and (enemy as EnemyBase).hp <= 0.0:
			continue
		if absf(enemy.global_position.y - global_position.y) > 2.4:
			continue
		var diff := enemy.global_position - global_position
		diff.y = 0.0
		var d_sq := diff.length_squared()
		if d_sq <= best_sq:
			best_sq = d_sq
			best = enemy
	return best


## Returns true if any living enemy is currently within dagger melee range.
func has_enemy_in_melee_range() -> bool:
	return find_melee_enemy() != null


## Dedicated Dagger button entrypoint (executes socketed Dagger Defense or quick slash if on cooldown).
func trigger_dagger_action() -> void:
	if not combat_enabled:
		return
	if dagger_cooldown <= 0.0:
		trigger_dagger_defense()
	elif bow_cooldown <= 0.0:
		_perform_quick_dagger_slash()


## Uses a D-Pad Quick Item slot ("up", "right", "down", "left") and applies its effect.
func use_quick_item(dir_key: String) -> bool:
	if not combat_enabled:
		return false
	var effect := GameState.consume_quick_item(dir_key)
	if effect == "":
		return false
	match effect:
		"heal":
			hp = minf(max_hp, hp + 55.0)
			sfx_requested.emit("heal")
			_spawn_ring_vfx(Color(0.45, 0.94, 0.56), 2.8)
		"cells":
			ether_cells = minf(float(max_ether_cells), ether_cells + 2.0)
			sfx_requested.emit("spell")
			_spawn_ring_vfx(Color(0.36, 0.86, 1.0), 2.6)
		"cool":
			conduit_heat = maxf(0.0, conduit_heat - 55.0)
			overload_timer = 0.0
			sfx_requested.emit("parry")
			_spawn_ring_vfx(Color(0.72, 0.92, 1.0), 2.8)
	stats_changed.emit()
	return true


func _deal_dagger_aoe(dmg: float, posture: float, impulse_speed: float, elem: String, crit: bool) -> bool:
	var hit_any := false
	for e in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(e):
			continue
		var enemy := e as Node3D
		if enemy is EnemyBase and (enemy as EnemyBase).hp <= 0.0:
			continue
		if absf(enemy.global_position.y - global_position.y) > 2.4:
			continue
		var diff := enemy.global_position - global_position
		diff.y = 0.0
		if diff.length() <= MELEE_RANGE and enemy.has_method("take_damage"):
			hit_any = true
			var push_dir := diff.normalized() if diff.length_squared() > 0.001 else _aim_dir
			enemy.take_damage(dmg, posture, push_dir * impulse_speed, elem, crit)
	return hit_any


func _perform_quick_dagger_slash() -> void:
	bow_cooldown = 0.30
	_dagger_anim_timer = 0.28
	_combat_stance_timer = 0.90
	if _dagger_mesh:
		_dagger_mesh.visible = true
	if _hip_dagger_node:
		_hip_dagger_node.visible = false
	sfx_requested.emit("parry")
	_spawn_ring_vfx(Color(0.38, 0.86, 1.0), 2.4)
	if _deal_dagger_aoe(GameState.get_dagger_attack(), 14.0, 4.5, "kinetic", false):
		ether_cells = minf(float(max_ether_cells), ether_cells + 0.35)
		ultimate_charge = minf(100.0, ultimate_charge + 6.0)
	stats_changed.emit()


func trigger_dagger_defense() -> void:
	if not combat_enabled or dagger_cooldown > 0.0:
		return
	var dag_cid: String = GameState.sockets["dagger_defense"]
	dagger_cooldown = 1.4
	_dagger_anim_timer = 0.36
	_combat_stance_timer = 0.90
	if _dagger_mesh:
		_dagger_mesh.visible = true
	if _hip_dagger_node:
		_hip_dagger_node.visible = false

	var siphon_bonus := 0.5 if GameState.has_passive("pas_kinetic_siphon") else 0.0

	# Check Perfect Counter against nearby winding-up enemies!
	var countered := false
	for e in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(e) and e is EnemyBase:
			var eb := e as EnemyBase
			if eb.hp > 0.0 and eb.is_winding_up and eb.global_position.distance_to(global_position) <= 4.4:
				countered = true
				eb.interrupt_attack(60.0)
				eb.take_damage(GameState.get_dagger_attack() * 1.85, 25.0, (eb.global_position - global_position).normalized() * 8.0, "storm", true)
	if countered:
		dagger_cooldown = 0.65
		invuln_timer = maxf(invuln_timer, 0.42)
		ether_cells = minf(float(max_ether_cells), ether_cells + 1.5 + siphon_bonus)
		ultimate_charge = minf(100.0, ultimate_charge + 18.0)
		sfx_requested.emit("parry")
		SkillVFX.spawn_dagger_slash_arc(get_parent(), global_position, _aim_dir, Color(1.0, 0.86, 0.24), true)
		callout_requested.emit("PERFECT COUNTER!", Color(1.0, 0.84, 0.24), global_position + Vector3(0.0, 2.0, 0.0))
		stats_changed.emit()
		return

	match dag_cid:
		"dag_gale_vault":
			# Melee slash + backflip away from aim direction while firing a 3-arrow spread
			_deal_dagger_aoe(GameState.get_dagger_attack() * 0.9, 18.0, 6.0, "kinetic", false)
			SkillVFX.spawn_dagger_slash_arc(get_parent(), global_position, _aim_dir, Color(0.55, 0.96, 0.78), false)
			SkillVFX.spawn_gale_dash_trail(get_parent(), global_position, -_aim_dir, 2.8)
			_dash_vel = Vector3(-_aim_dir.x * 10.5, 0.0, -_aim_dir.z * 10.5)
			_dash_timer = 0.24
			_perfect_dodge_timer = maxf(_perfect_dodge_timer, 0.28)
			_dash_strike_timer = maxf(_dash_strike_timer, 0.85)
			velocity.y = 5.4
			invuln_timer = maxf(invuln_timer, 0.35)
			sfx_requested.emit("double_jump")
			if projectile_container != null:
				var elem: String = AuraciteDB.get_crystal(GameState.sockets["bow_element"]).get("element", "blaze")
				for i in 3:
					var dir := _aim_dir.rotated(Vector3.UP, (float(i) - 1.0) * 0.22)
					var p := ElementalProjectile.new()
					projectile_container.add_child(p)
					p.setup({"pos": global_position + Vector3(0, 1.1, 0), "dir": dir, "damage": GameState.get_bow_attack() * 0.7, "posture": 10.0, "element": elem, "speed": 24.0, "is_bow": true})
					p.enemy_hit.connect(_on_projectile_hit_enemy)
			ether_cells = minf(float(max_ether_cells), ether_cells + 0.5 + siphon_bonus)

		"dag_storm_riposte":
			# Melee parry shockwave that staggers close attackers & refunds +1 Ether Cell
			invuln_timer = maxf(invuln_timer, 0.38)
			sfx_requested.emit("parry")
			SkillVFX.spawn_dagger_slash_arc(get_parent(), global_position, _aim_dir, Color(0.38, 0.86, 1.0), false)
			_spawn_ring_vfx(Color(0.38, 0.86, 1.0), 3.4)
			if _deal_dagger_aoe(GameState.get_dagger_attack() * 1.4, 34.0, 8.0, "storm", true):
				ether_cells = minf(float(max_ether_cells), ether_cells + 1.0 + siphon_bonus)
				ultimate_charge = minf(100.0, ultimate_charge + 12.0)

		"dag_stone_ward":
			# Melee slash + kinetic shield absorbing next hit & converting into Conduit Heat
			_deal_dagger_aoe(GameState.get_dagger_attack() * 0.9, 18.0, 5.5, "kinetic", false)
			SkillVFX.spawn_dagger_slash_arc(get_parent(), global_position, _aim_dir, Color(0.90, 0.72, 0.34), false)
			shield_timer = 2.0
			_shield_charges = maxi(_shield_charges, 1)
			_aegis_vfx = SkillVFX.spawn_stone_aegis_dome(self, 2.0)
			invuln_timer = maxf(invuln_timer, 0.25)
			sfx_requested.emit("stone")
			ether_cells = minf(float(max_ether_cells), ether_cells + siphon_bonus)

	stats_changed.emit()


func trigger_boot_skill() -> void:
	if not combat_enabled or boot_cooldown > 0.0 or ether_cells < 1.0:
		return
	var boot_cid: String = GameState.sockets["boots"]
	ether_cells -= 1.0
	boot_cooldown = 1.8 if boot_cid == "boot_gale_step" else 2.2
	if GameState.has_passive("pas_gale_weave"):
		speed_boost_timer = 2.5

	if boot_cid == "boot_gale_step":
		var dash_dir := _aim_dir
		var raw_move := touch_move_vec if touch_move_vec.length() > 0.1 else Vector2(Input.get_axis("move_left", "move_right"), Input.get_axis("move_up", "move_down"))
		if raw_move.length() > 0.15:
			var iso_fwd := Vector3(-1.0, 0.0, -1.0).normalized()
			var iso_right := Vector3(1.0, 0.0, -1.0).normalized()
			dash_dir = (iso_right * raw_move.x - iso_fwd * raw_move.y).normalized()
		_dash_vel = dash_dir * 16.5
		_dash_timer = 0.22
		_perfect_dodge_timer = 0.30
		_dash_strike_timer = 0.85
		invuln_timer = maxf(invuln_timer, 0.34)
		SkillVFX.spawn_gale_dash_trail(get_parent(), global_position, dash_dir, 3.6)
		sfx_requested.emit("dash")
	else:
		# Stone-Drop Greaves: fast mid-air slam or immediate ground stomp
		if not is_on_floor():
			_stone_dropping = true
			velocity.y = -26.0
		else:
			_detonate_stone_drop()
	stats_changed.emit()


func _detonate_stone_drop() -> void:
	sfx_requested.emit("stone")
	if camera_rig != null:
		camera_rig.add_trauma(0.35)
	_spawn_ring_vfx(Color(0.90, 0.68, 0.30), 4.6)
	SkillVFX.spawn_stone_drop_impact(get_parent(), global_position, 4.6)
	for e in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(e):
			continue
		var enemy := e as Node3D
		var diff := enemy.global_position - global_position
		diff.y = 0.0
		if diff.length() <= 4.6 and enemy.has_method("take_damage"):
			if enemy is EnemyBase and (enemy as EnemyBase).is_winding_up:
				(enemy as EnemyBase).interrupt_attack(48.0)
			enemy.take_damage(34.0, 46.0, diff.normalized() * 8.5, "stone", false)


func cast_glove_spell(slot_idx: int) -> void:
	if not combat_enabled or overload_timer > 0.0:
		return
	if slot_idx < 0 or slot_idx >= 3 or spell_cooldowns[slot_idx] > 0.0:
		return
	var slot_key := "glove_%d" % (slot_idx + 1)
	var cid: String = GameState.sockets.get(slot_key, "")
	if cid == "":
		return
	var info := AuraciteDB.get_crystal(cid)
	var cost: float = float(info.get("cells", 1))
	if ether_cells < cost:
		return

	ether_cells -= cost
	spell_cooldowns[slot_idx] = float(info.get("cd", 2.0))
	_spell_anim_timer = 0.40
	_combat_stance_timer = 2.6
	var heat_gain: float = float(info.get("heat", 18.0)) * GameState.get_crystal_heat_mult(cid)
	var power_mult := GameState.get_crystal_power_mult(cid)
	conduit_heat = minf(100.0, conduit_heat + heat_gain)
	ultimate_charge = minf(100.0, ultimate_charge + cost * 11.0)

	if conduit_heat >= 100.0:
		overload_timer = 1.8 if GameState.has_passive("pas_thermal_reg") else 3.0
		sfx_requested.emit("overload")

	match cid:
		"spell_ether_bolt":
			sfx_requested.emit("spell")
			var hand_pos := global_position + Vector3(0.0, 1.12, 0.0) + _aim_dir * 0.65
			SkillVFX.spawn_ether_muzzle(get_parent(), hand_pos, _aim_dir)
			if projectile_container != null:
				var p := ElementalProjectile.new()
				projectile_container.add_child(p)
				p.setup({
					"pos": hand_pos, "dir": _aim_dir, "damage": 46.0 * power_mult,
					"posture": 18.0, "element": "storm", "speed": 32.0,
					"pierce": 2, "is_bow": false, "apply_mark": true, "scale": 1.35,
				})
				p.enemy_hit.connect(_on_projectile_hit_enemy)

		"spell_storm_arc":
			sfx_requested.emit("storm")
			var candidates: Array[EnemyBase] = []
			for e in get_tree().get_nodes_in_group("enemies"):
				if is_instance_valid(e) and e is EnemyBase:
					var eb := e as EnemyBase
					if eb.hp > 0.0 and eb.global_position.distance_to(global_position) <= 11.5:
						candidates.append(eb)
			candidates.sort_custom(func(a: EnemyBase, b: EnemyBase) -> bool:
				return a.global_position.distance_squared_to(global_position) < b.global_position.distance_squared_to(global_position)
			)
			var chain_pts: Array[Vector3] = [global_position + Vector3(0.0, 1.12, 0.0) + _aim_dir * 0.5]
			var max_hits := mini(5, candidates.size())
			for i in max_hits:
				var eb := candidates[i]
				chain_pts.append(eb.global_position + Vector3(0.0, 1.05, 0.0))
				eb.take_damage(52.0 * power_mult, 24.0, Vector3.ZERO, "storm", true)
				damage_dealt.emit(52.0 * power_mult, "storm", true, eb.global_position + Vector3(0.0, 1.2, 0.0))
			if chain_pts.size() < 2:
				chain_pts.append(global_position + Vector3(0.0, 1.0, 0.0) + _aim_dir * 7.5)
			SkillVFX.spawn_lightning_chain(get_parent(), chain_pts, Color(0.32, 0.88, 1.0))
			_spawn_ring_vfx(Color(0.32, 0.84, 1.0), 6.2)

		"spell_blaze_flare":
			sfx_requested.emit("blaze")
			SkillVFX.spawn_blaze_cone(get_parent(), global_position + Vector3(0.0, 0.9, 0.0), _aim_dir, 6.6, 48.0)
			for e in get_tree().get_nodes_in_group("enemies"):
				if not is_instance_valid(e):
					continue
				var enemy := e as Node3D
				var diff := enemy.global_position - global_position
				diff.y = 0.0
				if diff.length() <= 6.6 and (diff.length() < 1.0 or diff.normalized().dot(_aim_dir) > 0.12) and enemy.has_method("take_damage"):
					enemy.take_damage(68.0 * power_mult, 28.0, diff.normalized() * 7.0, "blaze", true)
					damage_dealt.emit(68.0 * power_mult, "blaze", true, enemy.global_position + Vector3(0.0, 1.2, 0.0))

		"spell_stone_aegis":
			sfx_requested.emit("stone")
			shield_timer = 3.6
			_shield_charges = 2
			_aegis_vfx = SkillVFX.spawn_stone_aegis_dome(self, 3.6)
			SkillVFX.spawn_stone_drop_impact(get_parent(), global_position, 3.8)
			for e in get_tree().get_nodes_in_group("enemies"):
				if not is_instance_valid(e):
					continue
				var enemy := e as Node3D
				var diff := enemy.global_position - global_position
				diff.y = 0.0
				if diff.length() <= 4.0 and enemy.has_method("take_damage"):
					if enemy is EnemyBase and (enemy as EnemyBase).is_winding_up:
						(enemy as EnemyBase).interrupt_attack(35.0)
					enemy.take_damage(28.0 * power_mult, 40.0, diff.normalized() * 9.0, "stone", false)

		"spell_verdure_mend":
			sfx_requested.emit("heal")
			hp = minf(max_hp, hp + 40.0 * power_mult)
			conduit_heat = maxf(0.0, conduit_heat - 28.0)
			_sanctuary_timer = 4.5
			_sanctuary_center = global_position
			SkillVFX.spawn_verdure_sanctuary(get_parent(), _sanctuary_center, _sanctuary_radius, 4.5)

	stats_changed.emit()


func trigger_weapon_ultimate() -> void:
	if not combat_enabled or ultimate_charge < 100.0 or projectile_container == null:
		return
	ultimate_charge = 0.0
	# Immediately vents Conduit Heat back to 0% and clears Overload!
	conduit_heat = 0.0
	overload_timer = 0.0
	invuln_timer = maxf(invuln_timer, 0.85)
	_recoil_timer = 0.35
	_spell_anim_timer = 0.55
	_combat_stance_timer = 3.0
	sfx_requested.emit("ultimate")
	if camera_rig != null:
		camera_rig.add_trauma(0.55)

	var ult := AuraciteDB.get_ultimate_info(GameState.sockets["bow_element"], GameState.sockets["bow_attack"])
	var elem: String = ult["element"]
	var pat: String = ult["pattern"]
	var col: Color = ult["color"]
	var base_dmg := GameState.get_bow_attack() * 3.2

	_spawn_ring_vfx(col, 7.2)
	SkillVFX.spawn_ultimate_fx(get_parent(), global_position, _aim_dir, col)

	if pat == "crescent":
		for i in 7:
			var ang := (float(i) - 3.0) * 0.16
			var p := ElementalProjectile.new()
			projectile_container.add_child(p)
			p.setup({"pos": global_position + Vector3(0, 1.15, 0), "dir": _aim_dir.rotated(Vector3.UP, ang), "damage": base_dmg * 0.72, "posture": 30.0, "element": elem, "speed": 28.0, "pierce": 3, "is_crit": true, "scale": 1.65})
			p.enemy_hit.connect(_on_projectile_hit_enemy)
	elif pat == "piercer":
		var p := ElementalProjectile.new()
		projectile_container.add_child(p)
		p.setup({"pos": global_position + Vector3(0, 1.15, 0), "dir": _aim_dir, "damage": base_dmg * 1.45, "posture": 65.0, "element": elem, "speed": 42.0, "pierce": 12, "is_crit": true, "scale": 2.3})
		p.enemy_hit.connect(_on_projectile_hit_enemy)
	else:
		# Crater sky-volley AoE
		for i in 5:
			var ang := (float(i) - 2.0) * 0.24
			var p := ElementalProjectile.new()
			projectile_container.add_child(p)
			p.setup({"pos": global_position + Vector3(0, 1.25, 0), "dir": _aim_dir.rotated(Vector3.UP, ang), "damage": base_dmg * 0.85, "posture": 42.0, "element": elem, "speed": 22.0, "is_aoe": true, "aoe_radius": 4.2, "is_crit": true, "scale": 1.75})
			p.enemy_hit.connect(_on_projectile_hit_enemy)

	stats_changed.emit()


func take_damage(amount: float, impulse: Vector3 = Vector3.ZERO) -> void:
	if not combat_enabled or hp <= 0.0:
		return
	if _perfect_dodge_timer > 0.0:
		_perfect_dodge_timer = 0.0
		_dash_strike_timer = maxf(_dash_strike_timer, 1.6)
		invuln_timer = maxf(invuln_timer, 0.35)
		ether_cells = minf(float(max_ether_cells), ether_cells + 1.0)
		ultimate_charge = minf(100.0, ultimate_charge + 10.0)
		sfx_requested.emit("parry")
		SkillVFX.spawn_combo_burst(get_parent(), global_position + Vector3(0.0, 1.0, 0.0), Color(0.45, 0.98, 0.82), 2.8)
		callout_requested.emit("PERFECT DODGE! +1 CELL", Color(0.45, 0.98, 0.82), global_position + Vector3(0.0, 1.9, 0.0))
		stats_changed.emit()
		return
	if _shield_charges > 0 and shield_timer > 0.0:
		_shield_charges -= 1
		if _shield_charges <= 0:
			shield_timer = 0.0
			if _aegis_vfx != null and is_instance_valid(_aegis_vfx):
				_aegis_vfx.queue_free()
			_aegis_vfx = null
		conduit_heat = minf(98.0, conduit_heat + 18.0)
		ether_cells = minf(float(max_ether_cells), ether_cells + 1.0)
		invuln_timer = maxf(invuln_timer, 0.30)
		sfx_requested.emit("parry")
		SkillVFX.spawn_combo_burst(get_parent(), global_position + Vector3(0.0, 1.0, 0.0), Color(0.92, 0.74, 0.34), 2.5)
		callout_requested.emit("AEGIS BLOCK! +1 CELL", Color(0.95, 0.78, 0.32), global_position + Vector3(0.0, 1.85, 0.0))
		stats_changed.emit()
		return
	if invuln_timer > 0.0:
		return

	var mitigated := maxf(2.0, amount - GameState.get_defense() * 0.45)
	hp = maxf(0.0, hp - mitigated)
	invuln_timer = 0.55
	sfx_requested.emit("hurt")
	if camera_rig != null:
		camera_rig.add_trauma(0.32)
	velocity += Vector3(impulse.x, 0.0, impulse.z) * 0.35
	stats_changed.emit()
	if hp <= 0.0:
		combat_enabled = false
		died.emit()


func _find_nearest_enemy(max_r: float) -> Node3D:
	var best: Node3D = null
	var best_sq := max_r * max_r
	for e in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(e):
			continue
		var enemy := e as Node3D
		if enemy is EnemyBase and (enemy as EnemyBase).hp <= 0.0:
			continue
		var d_sq := global_position.distance_squared_to(enemy.global_position)
		if d_sq < best_sq:
			best_sq = d_sq
			best = enemy
	return best


func _update_lock_reticle(delta: float) -> void:
	if locked_target == null or not is_instance_valid(locked_target):
		if _lock_reticle != null:
			_lock_reticle.visible = false
		return
	if _lock_reticle == null:
		var parent := get_parent()
		if parent == null:
			return
		_lock_reticle = MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.65
		torus.outer_radius = 0.85
		_lock_reticle.mesh = torus
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0, 0.78, 0.22)
		_lock_reticle.material_override = mat
		parent.add_child(_lock_reticle)
	_lock_reticle.visible = true
	_lock_reticle.global_position = locked_target.global_position + Vector3(0.0, 0.18, 0.0)
	_lock_reticle.rotation.y += delta * 2.8
	var s := 1.0 + 0.10 * sin(_idle_time * 7.5)
	_lock_reticle.scale = Vector3(s, 0.6, s)


func _spawn_ring_vfx(col: Color, max_scale: float) -> void:
	var parent := get_parent()
	if parent == null:
		return
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.72
	torus.outer_radius = 1.0
	ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(col.r, col.g, col.b, 0.90)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 3.6
	ring.material_override = mat
	parent.add_child(ring)
	ring.global_position = global_position + Vector3(0.0, 0.35, 0.0)
	ring.scale = Vector3(0.4, 0.6, 0.4)
	var tw := ring.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(max_scale, 0.75, max_scale), 0.30)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.30)
	tw.chain().tween_callback(ring.queue_free)


func _make_frame(fwd_z: Vector3, up_y: Vector3) -> Basis:
	var z := fwd_z.normalized()
	var y_proj := up_y - z * up_y.dot(z)
	if y_proj.length_squared() < 1e-4:
		var alt := Vector3.UP if absf(z.y) < 0.9 else Vector3.RIGHT
		y_proj = alt - z * alt.dot(z)
	var y := y_proj.normalized()
	var x := y.cross(z).normalized()
	return Basis(x, y, z)


func _make_frame_yz(up_y: Vector3, fwd_z: Vector3) -> Basis:
	var y := up_y.normalized()
	var z_proj := fwd_z - y * fwd_z.dot(y)
	if z_proj.length_squared() < 1e-4:
		var alt := Vector3.BACK if absf(y.z) < 0.9 else Vector3.RIGHT
		z_proj = alt - y * alt.dot(y)
	var z := z_proj.normalized()
	var x := y.cross(z).normalized()
	return Basis(x, y, z)


func _world_delta_to_pose(bname: String, delta_skel: Quaternion) -> Quaternion:
	var g_basis: Basis = _global_rest_basis[bname]
	var local_b := g_basis.inverse() * Basis(delta_skel) * g_basis
	return (_rest_rot[bname] as Quaternion) * local_b.get_rotation_quaternion()


func _slerp_bone_world(bname: String, delta_skel: Quaternion, blend: float) -> void:
	if _skeleton == null or not _rest_rot.has(bname):
		return
	var idx := _skeleton.find_bone(bname)
	if idx < 0:
		return
	var target_q := _world_delta_to_pose(bname, delta_skel)
	var cur_q: Quaternion = _bone_pose_cur.get(bname, _rest_rot[bname])
	var next_q := cur_q.slerp(target_q, blend)
	_bone_pose_cur[bname] = next_q
	_skeleton.set_bone_pose_rotation(idx, next_q)


func _skel_axis_rot(axis: Vector3, angle: float) -> Quaternion:
	if absf(angle) < 1e-5:
		return Quaternion.IDENTITY
	return Quaternion(axis.normalized(), angle)


func _curl_hand_fingers(side: String, main_curl: float, thumb_curl: float, blend: float) -> void:
	var s := -1.0 if side == "L" else 1.0
	for fname in ["Index", "Middle", "Ring", "Pinky"]:
		var extra := 0.08 if fname == "Pinky" else (0.04 if fname == "Ring" else 0.0)
		_slerp_bone_world("%s_01.%s" % [fname, side], _skel_axis_rot(Vector3.BACK, s * (main_curl + extra)), blend)
		_slerp_bone_world("%s_02.%s" % [fname, side], _skel_axis_rot(Vector3.BACK, s * (main_curl * 1.15 + extra)), blend)
	_slerp_bone_world("Thumb_01.%s" % side, _skel_axis_rot(Vector3.RIGHT, thumb_curl) * _skel_axis_rot(Vector3.BACK, s * thumb_curl * 0.45), blend)
	_slerp_bone_world("Thumb_02.%s" % side, _skel_axis_rot(Vector3.RIGHT, thumb_curl * 1.1), blend)


func _solve_arm_world(
	side: String,
	parent_world_delta: Quaternion,
	ua_dir_world: Vector3,
	la_dir_world: Vector3,
	hand_dir_world: Vector3,
	thumb_up_world: Vector3,
	blend: float
) -> void:
	var rest_ua := _rest_ua_dir_L if side == "L" else _rest_ua_dir_R
	var rest_la := _rest_la_dir_L if side == "L" else _rest_la_dir_R
	var rest_ha := _rest_hand_dir_L if side == "L" else _rest_hand_dir_R

	var ua_world := Quaternion(rest_ua, ua_dir_world.normalized())
	var la_world := Quaternion(rest_la, la_dir_world.normalized())
	var ha_rest_frame := _make_frame(rest_ha, Vector3(0.0, 0.0, 1.0))
	var ha_goal_frame := _make_frame(hand_dir_world.normalized(), thumb_up_world.normalized())
	var ha_world := (ha_goal_frame * ha_rest_frame.inverse()).get_rotation_quaternion()

	var ua_rel := parent_world_delta.inverse() * ua_world
	var la_rel := ua_world.inverse() * la_world
	var ha_rel := la_world.inverse() * ha_world

	_slerp_bone_world("UpperArm." + side, ua_rel, blend)
	_slerp_bone_world("LowerArm." + side, la_rel, blend)
	_slerp_bone_world("Hand." + side, ha_rel, blend)


func _solve_leg_world(
	side: String,
	hips_delta: Quaternion,
	ul_dir_world: Vector3,
	ll_dir_world: Vector3,
	foot_pitch: float,
	blend: float
) -> void:
	var rest_ul := _rest_ul_dir_L if side == "L" else _rest_ul_dir_R
	var rest_ll := _rest_ll_dir_L if side == "L" else _rest_ll_dir_R
	var ul_world := Quaternion(rest_ul, ul_dir_world.normalized())
	var ll_world := Quaternion(rest_ll, ll_dir_world.normalized())
	_slerp_bone_world("UpperLeg." + side, hips_delta.inverse() * ul_world, blend)
	_slerp_bone_world("LowerLeg." + side, ul_world.inverse() * ll_world, blend)
	_slerp_bone_world("Foot." + side, _skel_axis_rot(Vector3.LEFT, foot_pitch), blend)


func _update_draw_arrow_vfx(draw_t: float) -> void:
	if _nocked_arrow_node == null or _drawn_string_mesh == null or _drawn_string_im == null:
		return
	var show := draw_t > 0.04 and _dagger_anim_timer <= 0.0 and _spell_anim_timer <= 0.0
	_nocked_arrow_node.visible = show
	_drawn_string_mesh.visible = show
	if _static_string_mesh != null and _static_string_surf >= 0:
		_static_string_mesh.set_surface_override_material(_static_string_surf, _hidden_string_mat if show else _static_string_mat)
	if not show:
		return
	var pull_z := lerpf(-0.173, -0.45, draw_t)
	_nocked_arrow_node.position = Vector3(0.0, 0.0, pull_z)
	_drawn_string_im.clear_surfaces()
	_drawn_string_im.surface_begin(Mesh.PRIMITIVE_LINES)
	for off_x in [-0.0012, 0.0, 0.0012]:
		_drawn_string_im.surface_add_vertex(Vector3(off_x, 0.566, -0.173))
		_drawn_string_im.surface_add_vertex(Vector3(off_x, 0.0, pull_z))
		_drawn_string_im.surface_add_vertex(Vector3(off_x, 0.0, pull_z))
		_drawn_string_im.surface_add_vertex(Vector3(off_x, -0.566, -0.173))
	_drawn_string_im.surface_end()


func _compute_run_leg_dirs(phase: float, side_x: float) -> Dictionary:
	var thigh_pitch := sin(phase) * 0.86 + 0.10
	var ph_kick := maxf(0.0, cos(phase - 0.55))
	var ph_load := maxf(0.0, cos(phase + 1.15))
	var knee_bend := 0.16 + 1.24 * pow(ph_kick, 1.4) + 0.34 * ph_load
	var shin_pitch := thigh_pitch - knee_bend
	var ul := Vector3(side_x, -cos(thigh_pitch), sin(thigh_pitch)).normalized()
	var ll := Vector3(side_x * 0.45, -cos(shin_pitch), sin(shin_pitch)).normalized()
	var foot := sin(phase) * 0.28 - maxf(0.0, -sin(phase)) * 0.35
	return {"ul": ul, "ll": ll, "foot": foot}


func _animate_rig(move_mag: float, airborne: bool, delta: float) -> void:
	if _skeleton == null:
		return
	var d := clampf(delta, 0.001, 0.05)
	var blend_body := 1.0 - exp(-18.0 * d)
	var blend_fast := 1.0 - exp(-28.0 * d)
	var blend_sec := 1.0 - exp(-12.0 * d)

	var is_moving := move_mag > 0.08 and not airborne
	if is_moving:
		_run_cycle += d * 12.2
	elif not airborne:
		_run_cycle = 0.0

	var stride := sin(_run_cycle) if is_moving else 0.0
	var stride2 := cos(_run_cycle * 2.0) if is_moving else 0.0
	var breathe := sin(_idle_time * 2.3)
	var recoil := clampf(_recoil_timer / 0.24, 0.0, 1.0)
	var dag_t := 1.0 - clampf(_dagger_anim_timer / 0.36, 0.0, 1.0)
	var dag_active := _dagger_anim_timer > 0.0
	var spell_t := clampf(_spell_anim_timer / 0.40, 0.0, 1.0)
	var spell_active := _spell_anim_timer > 0.0
	var land_t := sin((_land_timer / 0.22) * PI) if _land_timer > 0.0 else 0.0
	var draw_t := clampf(charge_hold_time / 0.42, 0.0, 1.0) if (is_charging_bow and not dag_active) else 0.0
	var flipping := airborne and _double_jump_flip_t > 0.0 and _double_jump_flip_t < 1.0
	var combat_ready := combat_enabled and not flipping and (is_charging_bow or _recoil_timer > 0.0 or (_combat_stance_timer > 0.0 and not is_moving))

	# Whole-body front somersault around center of mass on Double Jump
	if _flip_pivot != null:
		if flipping:
			var eased := 1.0 - pow(1.0 - _double_jump_flip_t, 2.0)
			_flip_pivot.rotation.x = -eased * TAU
		else:
			_flip_pivot.rotation.x = lerp_angle(_flip_pivot.rotation.x, 0.0, blend_fast)

	# 1. Root Hips translation (flight/contact run bounce + stance drop + landing squash)
	var hips_idx := _skeleton.find_bone("Hips")
	if hips_idx >= 0:
		var rest_pos := _skeleton.get_bone_rest(hips_idx).origin
		var target_off := Vector3.ZERO
		if flipping:
			target_off = Vector3(0.0, 0.02, 0.0)
		elif airborne:
			target_off = Vector3(0.0, 0.04, 0.0)
		elif is_moving:
			target_off = Vector3(stride * 0.022, -0.055 + absf(cos(_run_cycle)) * 0.085, 0.0)
		else:
			var stance_drop := -0.032 if combat_ready else 0.0
			target_off = Vector3(0.012 if not combat_ready else 0.0, stance_drop + breathe * 0.006 - land_t * 0.06, 0.0)
		_hips_offset_cur = _hips_offset_cur.lerp(target_off, blend_body)
		_skeleton.set_bone_pose_position(hips_idx, rest_pos + _hips_offset_cur)

	# 2. Spine, Hip Yaw/Roll, Torso Counter-Twist & Head Stabilization
	var hip_yaw := 0.0
	var hip_roll := 0.0
	var spine_yaw := 0.0
	var spine_pitch := 0.03 + breathe * 0.015
	var spine_roll := 0.0
	if flipping:
		spine_pitch = 0.48
	elif dag_active:
		var slash_arc := lerpf(-0.55, 0.72, smoothstep(0.18, 0.68, dag_t))
		hip_yaw = slash_arc * 0.25
		spine_yaw = slash_arc * 0.75
		spine_pitch = 0.20 * sin(dag_t * PI)
	elif combat_ready:
		hip_yaw = -0.18
		spine_yaw = -0.44
		spine_pitch = 0.07 - recoil * 0.14
	elif is_moving:
		hip_yaw = stride * 0.22
		hip_roll = -stride * 0.08
		spine_yaw = -stride * 0.34
		spine_pitch = 0.24 + 0.04 * stride2
	else:
		hip_roll = 0.035
		spine_roll = -0.035

	spine_pitch += land_t * 0.18
	var hips_q := _skel_axis_rot(Vector3.UP, hip_yaw) * _skel_axis_rot(Vector3.BACK, hip_roll)
	_slerp_bone_world("Hips", hips_q, blend_body)

	var spine1_q := _skel_axis_rot(Vector3.UP, spine_yaw * 0.45) * _skel_axis_rot(Vector3.RIGHT, spine_pitch * 0.45)
	var spine2_q := _skel_axis_rot(Vector3.UP, spine_yaw * 0.55) * _skel_axis_rot(Vector3.RIGHT, spine_pitch * 0.45) * _skel_axis_rot(Vector3.BACK, spine_roll)
	_slerp_bone_world("Spine", _skel_axis_rot(Vector3.RIGHT, spine_pitch * 0.20), blend_body)
	_slerp_bone_world("Spine1", spine1_q, blend_body)
	_slerp_bone_world("Spine2", spine2_q, blend_body)
	var chest_world_delta := hips_q * spine1_q * spine2_q

	var net_chest_yaw := hip_yaw + spine_yaw
	var head_yaw := -net_chest_yaw * (0.90 if combat_ready else 0.75)
	var head_pitch := -spine_pitch * 0.72 if is_moving else (0.02 + breathe * 0.015)
	_slerp_bone_world("Neck", _skel_axis_rot(Vector3.UP, head_yaw * 0.4), blend_body)
	_slerp_bone_world("Head", _skel_axis_rot(Vector3.UP, head_yaw * 0.6) * _skel_axis_rot(Vector3.RIGHT, head_pitch), blend_body)

	# 3. Legs (Idle contrapposto, Combat stance, Fluid Run cycle, Tuck Somersault)
	if flipping:
		_solve_leg_world("L", hips_q, Vector3(0.08, -0.32, 0.94), Vector3(0.06, -0.78, -0.62), 0.50, blend_fast)
		_solve_leg_world("R", hips_q, Vector3(-0.08, -0.32, 0.94), Vector3(-0.06, -0.78, -0.62), 0.50, blend_fast)
	elif airborne:
		_solve_leg_world("L", hips_q, Vector3(0.06, -0.78, 0.62), Vector3(0.04, -0.92, -0.38), 0.35, blend_fast)
		_solve_leg_world("R", hips_q, Vector3(-0.06, -0.94, -0.32), Vector3(-0.04, -0.82, -0.57), 0.42, blend_fast)
	elif is_moving:
		var leg_l := _compute_run_leg_dirs(_run_cycle, 0.05)
		var leg_r := _compute_run_leg_dirs(_run_cycle + PI, -0.05)
		_solve_leg_world("L", hips_q, leg_l["ul"], leg_l["ll"], leg_l["foot"], blend_fast)
		_solve_leg_world("R", hips_q, leg_r["ul"], leg_r["ll"], leg_r["foot"], blend_fast)
	elif combat_ready:
		_solve_leg_world("L", hips_q, Vector3(0.14, -0.92, 0.36), Vector3(0.10, -0.96, 0.14), -0.08, blend_body)
		_solve_leg_world("R", hips_q, Vector3(-0.16, -0.91, -0.38), Vector3(-0.12, -0.95, -0.26), 0.10, blend_body)
	else:
		var bend := land_t * 0.30
		_solve_leg_world("L", hips_q, Vector3(0.05, -0.99, 0.08 + bend), Vector3(0.04, -0.99, -0.06 - bend), 0.02, blend_body)
		_solve_leg_world("R", hips_q, Vector3(-0.06, -0.99, -0.06 + bend), Vector3(-0.05, -0.99, -0.10 - bend), 0.02, blend_body)

	# 4. Left Bow Arm + Hand
	var sh_l_q := _skel_axis_rot(Vector3.BACK, 0.14 if (combat_ready or spell_active) else (0.04 + stride * 0.06 if is_moving else 0.02))
	var sh_r_q := _skel_axis_rot(Vector3.BACK, -0.16 if (dag_active or draw_t > 0.05) else (-0.04 + stride * 0.06 if is_moving else -0.02))
	_slerp_bone_world("Shoulder.L", sh_l_q, blend_body)
	_slerp_bone_world("Shoulder.R", sh_r_q, blend_body)

	var arm_blend := blend_fast if (flipping or dag_active or spell_active or is_charging_bow or recoil > 0.01) else blend_body
	if flipping:
		_solve_arm_world("L", chest_world_delta * sh_l_q, Vector3(0.24, -0.58, 0.78), Vector3(0.08, 0.10, 0.99), Vector3(0.0, 0.25, 0.97), Vector3(0.0, 0.85, 0.52), blend_fast)
		_curl_hand_fingers("L", 0.98, 0.58, blend_fast)
	elif spell_active:
		var pulse := sin(spell_t * PI)
		var l_ua := Vector3(0.18, 0.22 * pulse, 0.96).normalized()
		var l_la := Vector3(-0.05, 0.28 * pulse, 0.96).normalized()
		var l_ha := Vector3(-0.05, 0.32 * pulse, 0.94).normalized()
		_solve_arm_world("L", chest_world_delta * sh_l_q, l_ua, l_la, l_ha, Vector3(-0.65, 0.72, 0.24), blend_fast)
		_curl_hand_fingers("L", 0.35, 0.25, blend_fast)
	elif dag_active:
		_solve_arm_world("L", chest_world_delta * sh_l_q, Vector3(0.55, -0.35, 0.75), Vector3(0.32, 0.05, 0.94), Vector3(0.28, 0.12, 0.95), Vector3(0.0, 1.0, 0.0), blend_fast)
		_curl_hand_fingers("L", 0.95, 0.55, blend_fast)
	elif combat_ready:
		var lift_recoil := recoil * 0.14
		var l_ua := Vector3(0.08, 0.06 + lift_recoil, 0.99).normalized()
		var l_la := Vector3(-0.06, 0.05 + lift_recoil, 0.995).normalized()
		var l_ha := Vector3(-0.02, 0.04 + lift_recoil, 1.0).normalized()
		_solve_arm_world("L", chest_world_delta * sh_l_q, l_ua, l_la, l_ha, Vector3(0.0, 1.0, 0.0), arm_blend)
		_curl_hand_fingers("L", 0.98, 0.58, arm_blend)
	elif is_moving:
		var swing_l := -stride
		var l_ua := Vector3(0.20, -0.82 + 0.14 * swing_l, 0.16 + 0.44 * swing_l).normalized()
		var l_la := Vector3(0.06, -0.45 + 0.30 * maxf(0.0, swing_l), 0.85).normalized()
		var l_ha := Vector3(0.04, -0.38 + 0.28 * maxf(0.0, swing_l), 0.90).normalized()
		_solve_arm_world("L", chest_world_delta * sh_l_q, l_ua, l_la, l_ha, Vector3(0.0, 0.72, 0.68), blend_fast)
		_curl_hand_fingers("L", 0.95, 0.55, blend_body)
	else:
		_solve_arm_world("L", chest_world_delta * sh_l_q, Vector3(0.20, -0.97, 0.12 + breathe * 0.02), Vector3(0.10, -0.92, 0.38), Vector3(0.05, -0.86, 0.50), Vector3(0.0, 0.62, 0.78), blend_body)
		_curl_hand_fingers("L", 0.95, 0.55, blend_body)

	# 5. Right Draw / Dagger / Run Swing Arm
	if flipping:
		_solve_arm_world("R", chest_world_delta * sh_r_q, Vector3(-0.24, -0.58, 0.78), Vector3(-0.08, 0.12, 0.99), Vector3(-0.04, 0.25, 0.97), Vector3(0.0, 0.85, 0.52), blend_fast)
		_curl_hand_fingers("R", 0.75, 0.45, blend_fast)
	elif dag_active:
		var sw := smoothstep(0.15, 0.65, dag_t)
		var r_ua := Vector3(-0.78, 0.16, 0.12).lerp(Vector3(0.28, -0.08, 0.95), sw).normalized()
		var r_la := Vector3(-0.22, 0.18, 0.88).lerp(Vector3(0.68, 0.10, 0.72), sw).normalized()
		var r_ha := Vector3(0.0, 0.14, 0.99).lerp(Vector3(0.62, 0.12, 0.77), sw).normalized()
		_solve_arm_world("R", chest_world_delta * sh_r_q, r_ua, r_la, r_ha, Vector3(0.35, 0.88, 0.22), blend_fast)
		_curl_hand_fingers("R", 1.10, 0.65, blend_fast)
	elif combat_ready:
		var pull := maxf(draw_t, 0.22 if _recoil_timer <= 0.0 else 0.0)
		var rec_kick := recoil * 0.35
		var r_ua := Vector3(-0.56, -0.45, 0.68).lerp(Vector3(-0.92, 0.14 + rec_kick * 0.2, -0.32 - rec_kick * 0.4), pull).normalized()
		var r_la := Vector3(0.32, 0.18, 0.93).lerp(Vector3(0.84, 0.04 + rec_kick * 0.15, 0.54), pull).normalized()
		var r_ha := Vector3(0.10, 0.08, 0.99).lerp(Vector3(0.45, 0.04, 0.89), pull).normalized()
		_solve_arm_world("R", chest_world_delta * sh_r_q, r_ua, r_la, r_ha, Vector3(0.0, 1.0, 0.0), arm_blend)
		_curl_hand_fingers("R", 0.78 if pull > 0.1 else 0.42, 0.45, arm_blend)
	elif is_moving:
		var swing_r := stride
		var r_ua := Vector3(-0.18, -0.82 + 0.18 * swing_r, 0.08 + 0.62 * swing_r).normalized()
		var r_la := Vector3(0.08, -0.35 + 0.45 * maxf(0.0, swing_r) - 0.15 * maxf(0.0, -swing_r), 0.88 + 0.10 * swing_r).normalized()
		var r_ha := r_la
		_solve_arm_world("R", chest_world_delta * sh_r_q, r_ua, r_la, r_ha, Vector3(0.0, 0.75, 0.66), blend_fast)
		_curl_hand_fingers("R", 0.52, 0.32, blend_body)
	else:
		_solve_arm_world("R", chest_world_delta * sh_r_q, Vector3(-0.19, -0.97, 0.08 - breathe * 0.02), Vector3(-0.12, -0.94, 0.32), Vector3(-0.10, -0.92, 0.38), Vector3(0.0, 0.4, 0.9), blend_body)
		_curl_hand_fingers("R", 0.32, 0.20, blend_body)

	# 6. Dynamic Drawn String & Nocked Auracite Arrow
	_update_draw_arrow_vfx(draw_t)

	# 7. Layered Secondary Motion: Back Hair & Twin Braids + Split Skirt
	var fall_lift := clampf(-velocity.y * 0.04, -0.10, 0.48) if airborne else 0.0
	var hair_lift := (0.38 + 0.12 * stride2 if is_moving else 0.04 + breathe * 0.025) + fall_lift + recoil * 0.12
	for tag in ["C", "L", "R"]:
		var sway := sin(_run_cycle * 0.5 + (0.4 if tag == "L" else (-0.4 if tag == "R" else 0.0))) * (0.12 if is_moving else 0.015)
		_slerp_bone_world("Hair_Back_%s_01" % tag, _skel_axis_rot(Vector3.RIGHT, hair_lift) * _skel_axis_rot(Vector3.BACK, sway), blend_sec)
		_slerp_bone_world("Hair_Back_%s_02" % tag, _skel_axis_rot(Vector3.RIGHT, hair_lift * 0.68), blend_sec)
		_slerp_bone_world("Hair_Back_%s_03" % tag, _skel_axis_rot(Vector3.RIGHT, hair_lift * 0.48), blend_sec)

	for side in ["L", "R"]:
		var b_sway := (0.18 + stride * 0.12) if is_moving else (0.02 + breathe * 0.015)
		_slerp_bone_world("Hair_Braid_%s_01" % side, _skel_axis_rot(Vector3.RIGHT, b_sway), blend_sec)
		_slerp_bone_world("Hair_Braid_%s_02" % side, _skel_axis_rot(Vector3.RIGHT, b_sway * 0.65), blend_sec)

	var skirt_f := (0.34 + maxf(0.0, stride) * 0.24 if is_moving else (0.04 if not combat_ready else 0.14)) + (0.28 if airborne else 0.0)
	_slerp_bone_world("Skirt_Front_01", _skel_axis_rot(Vector3.LEFT, skirt_f), blend_sec)
	_slerp_bone_world("Skirt_Front_02", _skel_axis_rot(Vector3.LEFT, skirt_f * 0.45), blend_sec)
	_slerp_bone_world("Skirt_Back_01", _skel_axis_rot(Vector3.RIGHT, skirt_f * 0.90), blend_sec)
	_slerp_bone_world("Skirt_Back_02", _skel_axis_rot(Vector3.RIGHT, skirt_f * 0.40), blend_sec)
	_slerp_bone_world("Skirt_L_01", _skel_axis_rot(Vector3.BACK, skirt_f * 0.55), blend_sec)
	_slerp_bone_world("Skirt_R_01", _skel_axis_rot(Vector3.FORWARD, skirt_f * 0.55), blend_sec)
