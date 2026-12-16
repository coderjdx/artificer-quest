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
signal died

const GRAVITY := 24.5
const MELEE_RANGE := 3.6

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

# Unified External Input State (populated by TouchControls + Gamepad + KB/M)
var touch_move_vec := Vector2.ZERO
var touch_aim_vec := Vector2.ZERO
var touch_aim_active := false
var touch_ui_capturing_mouse := false
var scripted_move := Vector3.ZERO
var scripted_aim := Vector3.ZERO
var _attack_held_prev := false
var _attack_consumed_by_dagger := false

# Rig & Animation
var _model_pivot: Node3D = null
var _skeleton: Skeleton3D = null
var _rest_rot: Dictionary = {}
var _global_rest_basis: Dictionary = {}
var _aim_dir := Vector3(0.0, 0.0, -1.0)
var _run_cycle := 0.0
var _idle_time := 0.0
var _recoil_timer := 0.0
var _dagger_anim_timer := 0.0
var _nearby_interactable: Node3D = null
var _dagger_mesh: Node3D = null


func _ready() -> void:
	if kit == null:
		kit = ElunalaKit.create()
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

	var ps := load(kit.model_scene_path) as PackedScene
	var inst := ps.instantiate()
	inst.name = "ElunalaModel"
	inst.rotation.y = PI  # Face -Z forward
	_model_pivot.add_child(inst)

	var ap := _find_ap(inst)
	if ap:
		ap.stop()

	_skeleton = _find_skel(inst)
	if _skeleton:
		var tracked := [
			"Hips", "Spine", "Spine1", "Spine2", "Neck", "Head",
			"Shoulder.L", "UpperArm.L", "LowerArm.L", "Hand.L",
			"Shoulder.R", "UpperArm.R", "LowerArm.R", "Hand.R",
			"UpperLeg.L", "LowerLeg.L", "UpperLeg.R", "LowerLeg.R",
			"Hair_Back_C_01", "Hair_Back_L_01", "Hair_Back_R_01",
			"Hair_Back_C_02", "Hair_Back_L_02", "Hair_Back_R_02",
			"Skirt_Front_01", "Skirt_Back_01", "Skirt_L_01", "Skirt_R_01",
		]
		for bname in tracked:
			var idx := _skeleton.find_bone(bname)
			if idx >= 0:
				_rest_rot[bname] = Quaternion(_skeleton.get_bone_rest(idx).basis)
				_global_rest_basis[bname] = _skeleton.get_bone_global_rest(idx).basis

	# Visible off-hand dagger preview during defensive counterplay
	var dps := load("res://assets/models/spellblade_dagger.glb") as PackedScene
	if dps:
		_dagger_mesh = dps.instantiate()
		_dagger_mesh.scale = Vector3.ONE * 1.4
		_dagger_mesh.position = Vector3(0.35, 1.05, -0.45)
		_dagger_mesh.rotation = Vector3(PI * 0.5, 0.0, -0.35)
		_dagger_mesh.visible = false
		_model_pivot.add_child(_dagger_mesh)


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
	stats_changed.emit()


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

	# 2. Horizontal velocity & dash / stone drop
	var spd := kit.move_speed * (1.22 if speed_boost_timer > 0.0 else 1.0)
	if _dash_timer > 0.0:
		_dash_timer -= delta
		velocity.x = _dash_vel.x
		velocity.z = _dash_vel.z
		velocity.y = 0.0
	else:
		velocity.x = move_world.x * spd
		velocity.z = move_world.z * spd

	# 3. Gravity, Jump, Double Jump & Wall Bounce
	if is_on_floor():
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

	if Input.is_action_just_pressed("jump"):
		try_jump(move_world)

	move_and_slide()

	# 4. Aiming (Touch aim drag > Gamepad Right Stick > Mouse click > Nearest foe > Move dir)
	var pad_aim := Vector2(
		Input.get_axis("aim_left", "aim_right"),
		Input.get_axis("aim_up", "aim_down")
	)
	if scripted_aim.length_squared() > 0.01:
		_aim_dir = Vector3(scripted_aim.x, 0.0, scripted_aim.z).normalized()
	elif touch_aim_active and touch_aim_vec.length() > 0.12:
		_aim_dir = (iso_right * touch_aim_vec.x - iso_fwd * touch_aim_vec.y).normalized()
	elif pad_aim.length() > 0.24:
		_aim_dir = (iso_right * pad_aim.x - iso_fwd * pad_aim.y).normalized()
	elif combat_enabled and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and camera_rig != null:
		var mpos := camera_rig.get_ground_mouse_pos(global_position.y + 0.9)
		var d := Vector3(mpos.x - global_position.x, 0.0, mpos.z - global_position.z)
		if d.length_squared() > 0.05:
			_aim_dir = d.normalized()
	elif combat_enabled:
		var nearest := _find_nearest_enemy(16.0)
		if nearest != null:
			var d := nearest.global_position - global_position
			d.y = 0.0
			if d.length_squared() > 0.04:
				_aim_dir = d.normalized()
		elif move_world.length_squared() > 0.04:
			_aim_dir = move_world.normalized()
	elif move_world.length_squared() > 0.04:
		_aim_dir = move_world.normalized()

	var desired_yaw := atan2(-_aim_dir.x, -_aim_dir.z)
	_model_pivot.rotation.y = lerp_angle(_model_pivot.rotation.y, desired_yaw, minf(1.0, delta * 15.0))

	# 5. Combat Actions (Keyboard / Gamepad / Mouse)
	if combat_enabled:
		var attack_held := Input.is_action_pressed("bow_fire") or (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not touch_ui_capturing_mouse)
		var attack_just_pressed := attack_held and not _attack_held_prev
		_attack_held_prev = attack_held

		if attack_just_pressed and has_enemy_in_melee_range():
			trigger_melee_dagger_attack()
			_attack_consumed_by_dagger = true
			is_charging_bow = false
			charge_hold_time = 0.0
		elif attack_held:
			if not _attack_consumed_by_dagger:
				if not is_charging_bow:
					is_charging_bow = true
					charge_hold_time = 0.0
				charge_hold_time += delta
				if bow_cooldown <= 0.0 and charge_hold_time >= 0.48:
					fire_bow(true)
		else:
			_attack_consumed_by_dagger = false
			if is_charging_bow:
				var full_draw := charge_hold_time >= 0.36
				is_charging_bow = false
				charge_hold_time = 0.0
				if bow_cooldown <= 0.0:
					fire_bow(full_draw)

		if Input.is_action_just_pressed("boot_skill"):
			trigger_boot_skill()
		if Input.is_action_just_pressed("spell_1"):
			cast_glove_spell(0)
		if Input.is_action_just_pressed("spell_2"):
			cast_glove_spell(1)
		if Input.is_action_just_pressed("spell_3"):
			cast_glove_spell(2)
		if Input.is_action_just_pressed("ultimate"):
			trigger_weapon_ultimate()

	# 6. Interact (Hub NPCs / Treasure Chest / Extraction Beacon)
	if Input.is_action_just_pressed("interact") and _nearby_interactable != null:
		if _nearby_interactable.has_method("interact"):
			_nearby_interactable.interact(self)

	_animate_rig(move_world.length(), not is_on_floor(), delta)


func _tick_timers_and_resources(delta: float) -> void:
	if bow_cooldown > 0.0: bow_cooldown = maxf(0.0, bow_cooldown - delta)
	if dagger_cooldown > 0.0: dagger_cooldown = maxf(0.0, dagger_cooldown - delta)
	if boot_cooldown > 0.0: boot_cooldown = maxf(0.0, boot_cooldown - delta)
	if shield_timer > 0.0: shield_timer = maxf(0.0, shield_timer - delta)
	if invuln_timer > 0.0: invuln_timer = maxf(0.0, invuln_timer - delta)
	if speed_boost_timer > 0.0: speed_boost_timer = maxf(0.0, speed_boost_timer - delta)
	if _recoil_timer > 0.0: _recoil_timer = maxf(0.0, _recoil_timer - delta)
	if _dagger_anim_timer > 0.0:
		_dagger_anim_timer -= delta
		if _dagger_anim_timer <= 0.0 and _dagger_mesh:
			_dagger_mesh.visible = false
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
	_recoil_timer = 0.20
	sfx_requested.emit("bow")

	var elem_cid: String = GameState.sockets["bow_element"]
	var atk_cid: String = GameState.sockets["bow_attack"]
	var elem: String = AuraciteDB.get_crystal(elem_cid).get("element", "blaze")
	var pat: String = AuraciteDB.get_crystal(atk_cid).get("pattern", "crescent")

	var dmg := GameState.get_bow_attack() * (1.42 if full_draw else 1.0)
	var posture := GameState.get_bow_stagger() * (1.35 if full_draw else 1.0)
	if is_overcharged():
		var oc_mult := 1.45 if GameState.has_passive("pas_overcharge_cap") else 1.22
		dmg *= oc_mult
	dmg *= GameState.get_crystal_power_mult(atk_cid)

	var spawn_pos := global_position + Vector3(0.0, 1.08, 0.0) + _aim_dir * 0.65
	var count := 3 if pat == "crescent" else 1
	var spread := deg_to_rad(14.0)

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
			"pierce": 4 if pat == "piercer" else 1,
			"is_aoe": (pat == "crater"),
			"aoe_radius": 2.9,
			"is_crit": full_draw or is_overcharged(),
			"is_bow": true,
			"scale": 1.25 if full_draw else 1.0,
		})
		p.enemy_hit.connect(_on_projectile_hit_enemy)
		projectile_fired.emit(p)


func _on_projectile_hit_enemy(_enemy: Node3D, amt: float, _pos_dmg: float, elem: String, crit: bool, hit_pos: Vector3, is_bow: bool) -> void:
	damage_dealt.emit(amt, elem, crit, hit_pos)
	sfx_requested.emit("hit")
	if is_bow:
		var gain := 0.55 if crit else 0.35
		if _wall_bounce_air_bonus and not is_on_floor():
			gain += 0.45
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


## Unified contextual melee entrypoint called when Attack is pressed near an enemy.
func trigger_melee_dagger_attack() -> bool:
	if not combat_enabled:
		return false
	var melee_target := find_melee_enemy()
	if melee_target == null:
		return false
	var to_target := melee_target.global_position - global_position
	to_target.y = 0.0
	if to_target.length_squared() > 0.01:
		_aim_dir = to_target.normalized()
	if dagger_cooldown <= 0.0:
		trigger_dagger_defense()
	elif bow_cooldown <= 0.0:
		_perform_quick_dagger_slash()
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
	_dagger_anim_timer = 0.26
	if _dagger_mesh:
		_dagger_mesh.visible = true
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
	if _dagger_mesh:
		_dagger_mesh.visible = true

	var siphon_bonus := 0.5 if GameState.has_passive("pas_kinetic_siphon") else 0.0

	match dag_cid:
		"dag_gale_vault":
			# Melee slash + backflip away from aim direction while firing a 3-arrow spread
			_deal_dagger_aoe(GameState.get_dagger_attack() * 0.9, 18.0, 6.0, "kinetic", false)
			_dash_vel = Vector3(-_aim_dir.x * 10.5, 0.0, -_aim_dir.z * 10.5)
			_dash_timer = 0.24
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
			_spawn_ring_vfx(Color(0.38, 0.86, 1.0), 3.4)
			if _deal_dagger_aoe(GameState.get_dagger_attack() * 1.4, 34.0, 8.0, "storm", true):
				ether_cells = minf(float(max_ether_cells), ether_cells + 1.0 + siphon_bonus)
				ultimate_charge = minf(100.0, ultimate_charge + 12.0)

		"dag_stone_ward":
			# Melee slash + kinetic shield absorbing next hit & converting into Conduit Heat
			_deal_dagger_aoe(GameState.get_dagger_attack() * 0.9, 18.0, 5.5, "kinetic", false)
			shield_timer = 1.6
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
		invuln_timer = maxf(invuln_timer, 0.34)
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
	for e in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(e):
			continue
		var enemy := e as Node3D
		var diff := enemy.global_position - global_position
		diff.y = 0.0
		if diff.length() <= 4.6 and enemy.has_method("take_damage"):
			enemy.take_damage(32.0, 42.0, diff.normalized() * 8.5, "stone", false)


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
			if projectile_container != null:
				var p := ElementalProjectile.new()
				projectile_container.add_child(p)
				p.setup({"pos": global_position + Vector3(0, 1.1, 0) + _aim_dir * 0.6, "dir": _aim_dir, "damage": 42.0 * power_mult, "posture": 16.0, "element": "storm", "speed": 30.0, "is_bow": false, "scale": 1.25})
				p.enemy_hit.connect(_on_projectile_hit_enemy)

		"spell_storm_arc":
			sfx_requested.emit("storm")
			var hits := 0
			for e in get_tree().get_nodes_in_group("enemies"):
				if hits >= 4:
					break
				if not is_instance_valid(e):
					continue
				var enemy := e as Node3D
				if enemy.global_position.distance_to(global_position) <= 10.5 and enemy.has_method("take_damage"):
					enemy.take_damage(48.0 * power_mult, 20.0, Vector3.ZERO, "storm", true)
					damage_dealt.emit(48.0 * power_mult, "storm", true, enemy.global_position + Vector3(0, 1.2, 0))
					hits += 1
			_spawn_ring_vfx(Color(0.32, 0.84, 1.0), 6.2)

		"spell_blaze_flare":
			sfx_requested.emit("blaze")
			_spawn_ring_vfx(Color(1.0, 0.42, 0.12), 4.8)
			for e in get_tree().get_nodes_in_group("enemies"):
				if not is_instance_valid(e):
					continue
				var enemy := e as Node3D
				var diff := enemy.global_position - global_position
				diff.y = 0.0
				if diff.length() <= 5.4 and diff.normalized().dot(_aim_dir) > 0.15 and enemy.has_method("take_damage"):
					enemy.take_damage(64.0 * power_mult, 26.0, diff.normalized() * 6.5, "blaze", true)
					damage_dealt.emit(64.0 * power_mult, "blaze", true, enemy.global_position + Vector3(0, 1.2, 0))

		"spell_stone_aegis":
			sfx_requested.emit("stone")
			shield_timer = 2.6
			_spawn_ring_vfx(Color(0.88, 0.68, 0.34), 3.4)
			for e in get_tree().get_nodes_in_group("enemies"):
				if not is_instance_valid(e):
					continue
				var enemy := e as Node3D
				var diff := enemy.global_position - global_position
				diff.y = 0.0
				if diff.length() <= 3.8 and enemy.has_method("take_damage"):
					enemy.take_damage(26.0 * power_mult, 36.0, diff.normalized() * 9.0, "stone", false)

		"spell_verdure_mend":
			sfx_requested.emit("heal")
			hp = minf(max_hp, hp + 36.0 * power_mult)
			_spawn_ring_vfx(Color(0.45, 0.94, 0.56), 2.8)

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
	sfx_requested.emit("ultimate")
	if camera_rig != null:
		camera_rig.add_trauma(0.55)

	var ult := AuraciteDB.get_ultimate_info(GameState.sockets["bow_element"], GameState.sockets["bow_attack"])
	var elem: String = ult["element"]
	var pat: String = ult["pattern"]
	var col: Color = ult["color"]
	var base_dmg := GameState.get_bow_attack() * 3.2

	_spawn_ring_vfx(col, 7.2)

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
	if not combat_enabled or invuln_timer > 0.0 or hp <= 0.0:
		return
	if shield_timer > 0.0:
		shield_timer = 0.0
		conduit_heat = minf(98.0, conduit_heat + 22.0)
		sfx_requested.emit("parry")
		_spawn_ring_vfx(Color(0.88, 0.70, 0.34), 2.4)
		stats_changed.emit()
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
		var d_sq := global_position.distance_squared_to((e as Node3D).global_position)
		if d_sq < best_sq:
			best_sq = d_sq
			best = e as Node3D
	return best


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


func _pose_bone(bname: String, axis_angle_pairs: Array) -> void:
	if _skeleton == null or not _rest_rot.has(bname):
		return
	var idx := _skeleton.find_bone(bname)
	if idx < 0:
		return
	var q: Quaternion = _rest_rot[bname]
	var g_basis: Basis = _global_rest_basis[bname]
	for pair in axis_angle_pairs:
		var local_ax := (g_basis.inverse() * (pair[0] as Vector3)).normalized()
		q = q * Quaternion(local_ax, float(pair[1]))
	_skeleton.set_bone_pose_rotation(idx, q)


func _animate_rig(move_mag: float, airborne: bool, delta: float) -> void:
	if _skeleton == null:
		return
	var is_moving := move_mag > 0.08 and not airborne
	if is_moving:
		_run_cycle += delta * 11.5
	elif not airborne:
		_run_cycle = 0.0

	var stride := sin(_run_cycle) if is_moving else 0.0
	var breathe := sin(_idle_time * 2.5)
	var recoil := clampf(_recoil_timer / 0.20, 0.0, 1.0)
	var dag_pose := clampf(_dagger_anim_timer / 0.36, 0.0, 1.0)

	var hips_idx := _skeleton.find_bone("Hips")
	if hips_idx >= 0:
		var rest_pos := _skeleton.get_bone_rest(hips_idx).origin
		var bob := (absf(stride) * 0.045 if is_moving else breathe * 0.006)
		_skeleton.set_bone_pose_position(hips_idx, rest_pos + Vector3(0.0, bob, 0.0))

	var lean := (0.14 if is_moving else 0.02) - recoil * 0.12
	_pose_bone("Spine1", [[Vector3.LEFT, lean * 0.5]])
	_pose_bone("Spine2", [[Vector3.LEFT, lean * 0.5 + breathe * 0.02], [Vector3.UP, recoil * 0.16]])
	_pose_bone("Head", [[Vector3.LEFT, -lean * 0.45 + breathe * 0.02]])

	if airborne:
		_pose_bone("UpperLeg.L", [[Vector3.LEFT, 0.48]])
		_pose_bone("LowerLeg.L", [[Vector3.RIGHT, 0.65]])
		_pose_bone("UpperLeg.R", [[Vector3.LEFT, -0.20]])
		_pose_bone("LowerLeg.R", [[Vector3.RIGHT, 0.38]])
	elif is_moving:
		_pose_bone("UpperLeg.L", [[Vector3.LEFT, stride * 0.55]])
		_pose_bone("UpperLeg.R", [[Vector3.LEFT, -stride * 0.55]])
		_pose_bone("LowerLeg.L", [[Vector3.RIGHT, maxf(0.0, -stride) * 0.72 + 0.10]])
		_pose_bone("LowerLeg.R", [[Vector3.RIGHT, maxf(0.0, stride) * 0.72 + 0.10]])
	else:
		_pose_bone("UpperLeg.L", [[Vector3.LEFT, 0.03]])
		_pose_bone("UpperLeg.R", [[Vector3.LEFT, -0.02]])
		_pose_bone("LowerLeg.L", [[Vector3.RIGHT, 0.04]])
		_pose_bone("LowerLeg.R", [[Vector3.RIGHT, 0.04]])

	var arm_l_lift := 0.38 + recoil * 0.14 + (0.25 if airborne else 0.0)
	_pose_bone("UpperArm.L", [[Vector3.BACK, arm_l_lift], [Vector3.UP, -0.45]])
	_pose_bone("LowerArm.L", [[Vector3.UP, -0.22], [Vector3.BACK, 0.16]])

	var arm_r_lift := -0.18 - recoil * 0.22 - dag_pose * 0.45
	var arm_r_swing := (stride * 0.35 if is_moving else 0.0) - recoil * 0.45 + dag_pose * 0.65
	_pose_bone("UpperArm.R", [[Vector3.BACK, arm_r_lift], [Vector3.UP, arm_r_swing]])
	_pose_bone("LowerArm.R", [[Vector3.UP, 0.42 + recoil * 0.35]])

	var hair_lift := 0.32 if (is_moving or airborne) else (0.04 + breathe * 0.03)
	for tag in ["C", "L", "R"]:
		_pose_bone("Hair_Back_%s_01" % tag, [[Vector3.RIGHT, hair_lift]])
		_pose_bone("Hair_Back_%s_02" % tag, [[Vector3.RIGHT, hair_lift * 0.65]])

	var skirt_f := 0.26 if (is_moving or airborne) else 0.02
	_pose_bone("Skirt_Front_01", [[Vector3.LEFT, skirt_f]])
	_pose_bone("Skirt_Back_01", [[Vector3.RIGHT, skirt_f * 0.85]])
	_pose_bone("Skirt_L_01", [[Vector3.BACK, skirt_f * 0.45]])
	_pose_bone("Skirt_R_01", [[Vector3.FORWARD, skirt_f * 0.45]])
