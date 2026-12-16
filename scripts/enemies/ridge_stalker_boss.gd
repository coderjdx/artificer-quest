extends EnemyBase
class_name RidgeStalkerBoss

## Multi-Phase Boss: Blight-Scaled Ridge-Stalker
##   - Has HP Bar + Posture Gauge (4.0s Stagger at 1.5x damage)
##   - Phase 1 (100%-65%): Claw Swipe/Bite, 1.0s-telegraphed Linear Charge, Tail Sweep
##   - Phase 2 (65%-30%): Shatters cover blocks, activates Ether-Clad Plating (0.40 reduction),
##     Cliff Leap onto terrace ledge & Tremor Slam emitting expanding Ground Shockwave
##   - Phase 3 (30%-0%): Bright glowing ether veins, +20% speed, chains Charge -> Tail Sweep,
##     and spawns telegraphed Unstable Ether Floor Rings.

signal boss_stats_updated(hp: float, max_hp: float, posture: float, max_posture: float, phase: int, plating: bool, staggered: bool)
signal phase_changed(new_phase: int, banner_msg: String)
signal shockwave_spawned(origin: Vector3, radius: float)
signal cover_shatter_requested

enum BossState { CHASE, CLAW_WINDUP, CHARGE_TELEGRAPH, CHARGING, TAIL_SWEEP, CLIFF_LEAP, TREMOR_SLAM, FLOOR_RINGS }

var phase := 1
var state: BossState = BossState.CHASE
var _state_timer := 0.0
var _action_cd := 1.4
var _charge_dir := Vector3.FORWARD
var _vein_mat: StandardMaterial3D = null
var _arena_center := Vector3.ZERO
var _terrace_points: Array[Vector3] = []
var _anim_t := 0.0


func setup_boss(pos: Vector3, player_ref: Node3D, center: Vector3, terraces: Array[Vector3]) -> void:
	show_mini_hp_bar = false
	if _hp_bar_root != null:
		_hp_bar_root.visible = false
	display_name = "Blight-Scaled Ridge-Stalker"
	target_player = player_ref
	_arena_center = center
	_terrace_points = terraces
	global_position = pos

	max_hp = 720.0
	hp = max_hp
	max_posture = 135.0
	posture = 0.0
	move_speed = 4.3
	contact_damage = 22.0
	coin_drop = 150
	shard_drop = 6
	knockback_resist = 0.78

	_build_collider()
	_build_visual()
	if has_node("DropShadow"):
		(get_node("DropShadow") as DropShadow).base_radius = 1.45


func _build_collider() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 1.05
	cap.height = 2.4
	col.shape = cap
	col.position = Vector3(0.0, 1.2, 0.0)
	add_child(col)


func _walk_boss_meshes(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		_meshes.append(mi)
		_base_mats.append(mi.material_override)
		if "blightvein" in mi.name.to_lower() and mi.mesh != null and mi.mesh.get_surface_count() > 0:
			var m := mi.get_active_material(0)
			if m is StandardMaterial3D:
				_vein_mat = (m as StandardMaterial3D).duplicate() as StandardMaterial3D
				mi.set_surface_override_material(0, _vein_mat)
	for c in n.get_children():
		_walk_boss_meshes(c)


func _build_visual() -> void:
	_visual_root = Node3D.new()
	add_child(_visual_root)

	_vein_mat = StandardMaterial3D.new()
	_vein_mat.albedo_color = Color(0.68, 0.22, 0.92)
	_vein_mat.emission_enabled = true
	_vein_mat.emission = Color(0.62, 0.18, 0.95)
	_vein_mat.emission_energy_multiplier = 2.0

	var boss_glb := "res://assets/models/enemies/ridge_stalker_boss.glb"
	if ResourceLoader.exists(boss_glb):
		var ps := load(boss_glb) as PackedScene
		if ps != null:
			var inst := ps.instantiate() as Node3D
			if inst != null:
				inst.scale = Vector3.ONE * 1.15
				_visual_root.add_child(inst)
				_walk_boss_meshes(inst)
				return

	var scale_mat := StandardMaterial3D.new()
	scale_mat.albedo_color = Color(0.16, 0.14, 0.19)
	scale_mat.roughness = 0.55

	var horn_mat := StandardMaterial3D.new()
	horn_mat.albedo_color = Color(0.28, 0.25, 0.22)
	horn_mat.roughness = 0.45

	# Predatory armored torso
	var torso := MeshInstance3D.new()
	var tb := BoxMesh.new()
	tb.size = Vector3(1.45, 1.05, 2.25)
	torso.mesh = tb
	torso.position = Vector3(0.0, 1.15, 0.0)
	_register_mesh(torso, scale_mat)

	# Glowing ether-cracked dorsal spine ridge
	var ridge := MeshInstance3D.new()
	var rb := BoxMesh.new()
	rb.size = Vector3(0.45, 0.28, 2.05)
	ridge.mesh = rb
	ridge.position = Vector3(0.0, 1.72, 0.1)
	_register_mesh(ridge, _vein_mat)

	# Jagged armored head & glowing eyes
	var head := MeshInstance3D.new()
	var hb := BoxMesh.new()
	hb.size = Vector3(0.95, 0.72, 1.05)
	head.mesh = hb
	head.position = Vector3(0.0, 1.48, -1.35)
	_register_mesh(head, scale_mat)

	for sx in [-1.0, 1.0]:
		var horn := MeshInstance3D.new()
		var hm := CylinderMesh.new()
		hm.top_radius = 0.02
		hm.bottom_radius = 0.14
		hm.height = 0.75
		horn.mesh = hm
		horn.position = Vector3(0.38 * sx, 1.92, -1.25)
		horn.rotation = Vector3(-0.5, 0.0, -0.35 * sx)
		_register_mesh(horn, horn_mat)

		var eye := MeshInstance3D.new()
		var em := SphereMesh.new()
		em.radius = 0.10
		em.height = 0.18
		eye.mesh = em
		eye.position = Vector3(0.28 * sx, 1.56, -1.86)
		_register_mesh(eye, _vein_mat)

		# Heavy clawed forelimbs
		var leg_f := MeshInstance3D.new()
		var lfm := BoxMesh.new()
		lfm.size = Vector3(0.36, 1.05, 0.40)
		leg_f.mesh = lfm
		leg_f.position = Vector3(0.76 * sx, 0.52, -0.72)
		_register_mesh(leg_f, scale_mat)

		var leg_b := MeshInstance3D.new()
		leg_b.mesh = lfm
		leg_b.position = Vector3(0.76 * sx, 0.52, 0.76)
		_register_mesh(leg_b, scale_mat)

	# Heavy sweeping tail
	var tail := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(0.36, 0.34, 1.65)
	tail.mesh = tm
	tail.position = Vector3(0.0, 1.05, 1.85)
	tail.rotation.x = -0.18
	_register_mesh(tail, scale_mat)


func take_damage(amount: float, posture_amt: float, impulse: Vector3, element: String = "blaze", is_crit: bool = false) -> void:
	super.take_damage(amount, posture_amt, impulse, element, is_crit)
	_check_phase_transitions()
	boss_stats_updated.emit(hp, max_hp, posture, max_posture, phase, damage_reduction > 0.0, stagger_timer > 0.0)


func _check_phase_transitions() -> void:
	var ratio := hp / maxf(1.0, max_hp)
	if phase == 1 and ratio <= 0.65:
		phase = 2
		damage_reduction = 0.42  # Ether-Clad Plating
		phase_changed.emit(2, "PHASE 2 — CARAPACE SURGE! Shatters cover & leaps to high ground!")
		cover_shatter_requested.emit()
		_start_cliff_leap()
	elif phase == 2 and ratio <= 0.30:
		phase = 3
		damage_reduction = 0.20
		move_speed = 5.2  # +20% frenzy speed
		_vein_mat.emission_energy_multiplier = 4.2
		phase_changed.emit(3, "PHASE 3 — UNSTABLE ETHER FRENZY!")
		state = BossState.FLOOR_RINGS
		_state_timer = 1.0


func _tick_ai(delta: float) -> void:
	_anim_t += delta * 6.5
	boss_stats_updated.emit(hp, max_hp, posture, max_posture, phase, damage_reduction > 0.0, stagger_timer > 0.0)

	if target_player == null or not is_instance_valid(target_player):
		return

	var to_p := target_player.global_position - global_position
	var flat_to_p := Vector3(to_p.x, 0.0, to_p.z)
	var dist := flat_to_p.length()
	var dir := (flat_to_p / dist) if dist > 0.05 else Vector3.FORWARD
	var spd_mult := (1.20 if phase == 3 else 1.0) * get_speed_mult()

	match state:
		BossState.CHASE:
			_set_melee_danger(false)
			_action_cd -= delta * (1.20 if phase == 3 else 1.0)
			if dist > 0.1:
				rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), minf(1.0, delta * 7.5))
			velocity = dir * (move_speed * spd_mult) + _knockback
			if not is_on_floor():
				velocity.y -= 24.0 * delta

			if _action_cd <= 0.0:
				var forward := -transform.basis.z
				if dist < 3.4 and forward.dot(dir) < -0.25:
					state = BossState.TAIL_SWEEP
					_state_timer = 0.65
					_set_melee_danger(true)
				elif dist < 3.5:
					state = BossState.CLAW_WINDUP
					_state_timer = 0.55
					_set_melee_danger(true)
				elif phase >= 2 and randf() < 0.35:
					_start_cliff_leap()
				else:
					state = BossState.CHARGE_TELEGRAPH
					_state_timer = 1.0  # 1.0s telegraph pawing ground
					_charge_dir = dir
					_spawn_floor_telegraph(global_position + _charge_dir * 4.5, Vector3(2.0, 0.05, 9.0), Color(1.0, 0.42, 0.14, 0.55), 1.0)

		BossState.CLAW_WINDUP:
			velocity = Vector3.ZERO
			_state_timer -= delta
			if _state_timer <= 0.0:
				_set_melee_danger(false)
				if dist <= 3.7 and absf(target_player.global_position.y - global_position.y) < 1.5:
					target_player.take_damage(contact_damage, dir * 8.0)
				state = BossState.CHASE
				_action_cd = 1.15

		BossState.CHARGE_TELEGRAPH:
			velocity = Vector3.ZERO
			rotation.y = lerp_angle(rotation.y, atan2(-_charge_dir.x, -_charge_dir.z), minf(1.0, delta * 12.0))
			_state_timer -= delta
			if _state_timer <= 0.0:
				state = BossState.CHARGING
				_state_timer = 0.72
				_set_melee_danger(true)

		BossState.CHARGING:
			velocity = _charge_dir * (16.5 * spd_mult)
			_state_timer -= delta
			if dist <= 2.3 and absf(target_player.global_position.y - global_position.y) < 1.4:
				target_player.take_damage(contact_damage * 1.25, _charge_dir * 10.0)
			if _state_timer <= 0.0:
				_set_melee_danger(false)
				if phase == 3:
					# Phase 3 chains Charge -> Tail Sweep!
					state = BossState.TAIL_SWEEP
					_state_timer = 0.55
					_set_melee_danger(true)
				else:
					state = BossState.CHASE
					_action_cd = 1.35

		BossState.TAIL_SWEEP:
			velocity = Vector3.ZERO
			rotation.y += delta * 10.5
			_state_timer -= delta
			if _state_timer <= 0.0:
				_set_melee_danger(false)
				if dist <= 3.9 and absf(target_player.global_position.y - global_position.y) < 1.4:
					target_player.take_damage(contact_damage, dir * 9.5)
				state = BossState.CHASE
				_action_cd = 1.25

		BossState.CLIFF_LEAP:
			_state_timer -= delta
			if _state_timer <= 0.0:
				state = BossState.TREMOR_SLAM
				_state_timer = 0.75
				velocity = Vector3(0.0, 11.0, 0.0)

		BossState.TREMOR_SLAM:
			_state_timer -= delta
			var jump_dir := Vector3(_arena_center.x - global_position.x, 0.0, _arena_center.z - global_position.z)
			velocity.x = jump_dir.x * 1.35
			velocity.z = jump_dir.z * 1.35
			velocity.y -= 26.0 * delta
			if is_on_floor() and _state_timer <= 0.35:
				_emit_ground_shockwave(global_position)
				state = BossState.FLOOR_RINGS if phase == 3 else BossState.CHASE
				_action_cd = 1.6

		BossState.FLOOR_RINGS:
			velocity = Vector3.ZERO
			_state_timer -= delta
			if _state_timer <= 0.0:
				_spawn_unstable_ether_rings()
				state = BossState.CHASE
				_action_cd = 1.5

	_knockback = _knockback.move_toward(Vector3.ZERO, 16.0 * delta)
	move_and_slide()


func _start_cliff_leap() -> void:
	state = BossState.CLIFF_LEAP
	_state_timer = 0.65
	_set_melee_danger(false)
	if not _terrace_points.is_empty():
		var tp: Vector3 = _terrace_points[randi() % _terrace_points.size()]
		var tw := create_tween()
		tw.tween_property(self, "global_position", tp, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _emit_ground_shockwave(origin: Vector3) -> void:
	shockwave_spawned.emit(origin, 13.5)
	var parent := get_parent()
	if parent == null:
		return

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.85
	torus.outer_radius = 1.05
	ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.75, 0.24, 0.96, 0.92)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(0.72, 0.22, 0.98)
	mat.emission_energy_multiplier = 3.6
	ring.material_override = mat
	parent.add_child(ring)
	ring.global_position = Vector3(origin.x, origin.y + 0.22, origin.z)
	ring.scale = Vector3(1.0, 0.6, 1.0)

	# Expanding wave damage check over 0.8s (avoidable via Double Jump / Wall Bounce / Gale-Step)
	var tw := ring.create_tween()
	tw.tween_method(func(r: float) -> void:
		ring.scale = Vector3(r, 0.65, r)
		if target_player != null and is_instance_valid(target_player):
			var d := Vector2(target_player.global_position.x - origin.x, target_player.global_position.z - origin.z).length()
			if absf(d - r) < 0.95 and target_player.global_position.y < origin.y + 1.05:
				target_player.take_damage(26.0, Vector3(0.0, 0.0, 0.0))
	, 1.2, 14.0, 0.85)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.18)
	tw.chain().tween_callback(ring.queue_free)


func _spawn_unstable_ether_rings() -> void:
	var parent := get_parent()
	if parent == null or target_player == null:
		return
	for i in 3:
		var pos := target_player.global_position + Vector3(randf_range(-3.0, 3.0), 0.08, randf_range(-3.0, 3.0))
		_spawn_floor_telegraph(pos, Vector3(3.4, 0.06, 3.4), Color(0.78, 0.20, 0.98, 0.62), 0.95, true)


func _spawn_floor_telegraph(pos: Vector3, sz: Vector3, col: Color, dur: float, detonate: bool = false) -> void:
	var parent := get_parent()
	if parent == null:
		return
	var mi := MeshInstance3D.new()
	var bm: Mesh
	if detonate:
		var cm := CylinderMesh.new()
		cm.top_radius = sz.x * 0.5
		cm.bottom_radius = sz.x * 0.5
		cm.height = sz.y
		bm = cm
	else:
		var bx := BoxMesh.new()
		bx.size = sz
		bm = bx
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 2.4
	mi.material_override = mat
	parent.add_child(mi)
	mi.global_position = Vector3(pos.x, _arena_center.y + 0.08, pos.z)
	if not detonate:
		mi.rotation.y = atan2(-_charge_dir.x, -_charge_dir.z)

	var tw := mi.create_tween()
	tw.tween_interval(dur)
	tw.tween_callback(func() -> void:
		if detonate and target_player != null and is_instance_valid(target_player):
			var d := Vector2(target_player.global_position.x - pos.x, target_player.global_position.z - pos.z).length()
			if d <= sz.x * 0.55 and target_player.global_position.y < _arena_center.y + 1.2:
				target_player.take_damage(24.0, Vector3.ZERO)
		mi.queue_free()
	)
