extends CharacterBody3D
class_name EnemyBase

## Shared enemy base with HP, Posture Gauge (staggers 4.0s at 1.5x damage),
## elemental status effects (Scorch / Chill / Shock), high-contrast DropShadow,
## and melee danger telegraphing for Elunala's Dagger Defense button.

signal died(enemy: EnemyBase, pos: Vector3, coin_drop: int, shard_drop: int)
signal damaged(amount: float, element: String, is_crit: bool, pos: Vector3)
signal melee_danger_active(active: bool)
signal combo_triggered(label: String, col: Color, pos: Vector3)

var display_name := "Foe"
var max_hp := 60.0
var hp := 60.0
var max_posture := 50.0
var posture := 0.0
var stagger_timer := 0.0
var move_speed := 3.6
var contact_damage := 12.0
var coin_drop := 18
var shard_drop := 0
var knockback_resist := 0.1
var damage_reduction := 0.0  # e.g. Ether-Clad Plating in Boss Phase 2
var hp_bar_height := 2.25
var show_mini_hp_bar := true

var target_player: Node3D = null
var _knockback := Vector3.ZERO
var _hit_flash_timer := 0.0
var _scorch_timer := 0.0
var _chill_timer := 0.0
var _visual_root: Node3D = null
var _meshes: Array[MeshInstance3D] = []
var _base_mats: Array[Material] = []
var _flash_mat: StandardMaterial3D = null
var _telegraph_ring: MeshInstance3D = null
var _danger_signaled := false
var _hp_bar_root: Node3D = null
var _hp_bar_fill: MeshInstance3D = null
var mark_timer := 0.0
var slow_field_timer := 0.0
var is_winding_up := false
var _active_telegraph: Node3D = null


func _ready() -> void:
	collision_layer = 4  # Enemies
	collision_mask = 1   # World
	add_to_group("enemies")

	_flash_mat = StandardMaterial3D.new()
	_flash_mat.albedo_color = Color(1.0, 0.94, 0.86)
	_flash_mat.emission_enabled = true
	_flash_mat.emission = Color(1.0, 0.45, 0.22)
	_flash_mat.emission_energy_multiplier = 2.8

	var ds := DropShadow.new()
	ds.name = "DropShadow"
	ds.base_radius = 0.65
	add_child(ds)

	if show_mini_hp_bar:
		_build_mini_hp_bar()


func _register_mesh(mi: MeshInstance3D, mat: Material) -> void:
	mi.material_override = mat
	_visual_root.add_child(mi)
	_meshes.append(mi)
	_base_mats.append(mat)


func _set_melee_danger(on: bool) -> void:
	if _danger_signaled == on:
		return
	_danger_signaled = on
	melee_danger_active.emit(on)


func _physics_process(delta: float) -> void:
	if hp <= 0.0:
		return

	if _hp_bar_root != null and _hp_bar_root.visible:
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			_hp_bar_root.global_basis = cam.global_basis

	if _hit_flash_timer > 0.0:
		_hit_flash_timer -= delta
		if _hit_flash_timer <= 0.0:
			for i in _meshes.size():
				if is_instance_valid(_meshes[i]):
					_meshes[i].material_override = _base_mats[i]

	if _scorch_timer > 0.0:
		_scorch_timer -= delta
		hp -= 6.5 * delta
		_update_mini_hp_bar()
		if hp <= 0.0:
			_die()
			return

	if _chill_timer > 0.0:
		_chill_timer -= delta
	if mark_timer > 0.0:
		mark_timer = maxf(0.0, mark_timer - delta)
	if slow_field_timer > 0.0:
		slow_field_timer = maxf(0.0, slow_field_timer - delta)

	if stagger_timer > 0.0:
		stagger_timer -= delta
		velocity = _knockback
		_knockback = _knockback.move_toward(Vector3.ZERO, 20.0 * delta)
		move_and_slide()
		return

	# Slowly recover posture if not staggered
	posture = maxf(0.0, posture - 4.0 * delta)
	_tick_ai(delta)


func _tick_ai(_delta: float) -> void:
	pass


func get_speed_mult() -> float:
	var mult := 1.0
	if _chill_timer > 0.0:
		mult *= 0.65
	if slow_field_timer > 0.0:
		mult *= 0.62
	return mult


func apply_aether_mark(dur := 5.5) -> void:
	mark_timer = maxf(mark_timer, dur)
	SkillVFX.attach_aether_mark(self, dur)


func apply_slow_field(dur := 0.45) -> void:
	slow_field_timer = maxf(slow_field_timer, dur)


func interrupt_attack(stagger_bonus := 55.0) -> void:
	is_winding_up = false
	_set_melee_danger(false)
	if _active_telegraph != null and is_instance_valid(_active_telegraph):
		_active_telegraph.queue_free()
	_active_telegraph = null
	posture += stagger_bonus
	if posture >= max_posture:
		posture = 0.0
		stagger_timer = 4.0
	_on_interrupted()


func _on_interrupted() -> void:
	pass


func is_attacker_behind(attacker_pos: Vector3) -> bool:
	var to_attacker := attacker_pos - global_position
	to_attacker.y = 0.0
	if to_attacker.length_squared() < 0.01:
		return false
	var fwd := -global_transform.basis.z
	fwd.y = 0.0
	return fwd.normalized().dot(to_attacker.normalized()) < -0.25


func take_damage(amount: float, posture_amt: float, impulse: Vector3, element: String = "blaze", is_crit: bool = false) -> void:
	if hp <= 0.0:
		return

	var dmg_mult := 1.0 - damage_reduction
	if stagger_timer > 0.0:
		dmg_mult = 1.5  # Staggered enemies take 1.5x damage and ignore plating!

	var bonus_dmg := 0.0
	var hit_pos := global_position + Vector3(0.0, 1.35, 0.0)

	# Aether Mark amplification & Detonation
	if mark_timer > 0.0:
		dmg_mult *= 1.30
		if is_crit or element == "storm" or element == "blaze":
			mark_timer = 0.0
			if has_node("AetherMarkVFX"):
				get_node("AetherMarkVFX").queue_free()
			bonus_dmg += 28.0
			posture_amt += 22.0
			SkillVFX.spawn_combo_burst(get_parent(), hit_pos, Color(0.45, 0.94, 1.0), 2.6)
			combo_triggered.emit("AETHER DETONATE!", Color(0.45, 0.94, 1.0), hit_pos + Vector3(0.0, 0.65, 0.0))

	# Elemental Combos (Overload & Thermal Shatter)
	if element == "storm" and _scorch_timer > 0.0:
		_scorch_timer = 0.0
		dmg_mult *= 1.35
		posture_amt += 20.0
		SkillVFX.spawn_combo_burst(get_parent(), hit_pos, Color(0.38, 0.86, 1.0), 2.5)
		combo_triggered.emit("OVERLOAD!", Color(0.42, 0.90, 1.0), hit_pos + Vector3(0.0, 0.45, 0.0))
	elif (element == "blaze" and _chill_timer > 0.0) or (element == "frost" and _scorch_timer > 0.0):
		_chill_timer = 0.0
		_scorch_timer = 0.0
		dmg_mult *= 1.40
		posture_amt += 20.0
		SkillVFX.spawn_combo_burst(get_parent(), hit_pos, Color(1.0, 0.62, 0.22), 2.6)
		combo_triggered.emit("THERMAL SHATTER!", Color(1.0, 0.68, 0.24), hit_pos + Vector3(0.0, 0.45, 0.0))

	# Elemental reactions
	match element:
		"blaze":
			_scorch_timer = 3.0
		"frost":
			_chill_timer = 3.2
		"stone":
			posture_amt *= 1.45
		"storm":
			if damage_reduction > 0.0:
				posture_amt *= 1.35

	var final_dmg := amount * dmg_mult + bonus_dmg
	hp -= final_dmg
	_knockback += Vector3(impulse.x, 0.0, impulse.z) * (1.0 - knockback_resist)

	if stagger_timer <= 0.0:
		posture += posture_amt
		if posture >= max_posture:
			posture = 0.0
			stagger_timer = 4.0  # 4.0s Posture Break!
			interrupt_attack(0.0)

	_hit_flash_timer = 0.11
	for mi in _meshes:
		if is_instance_valid(mi):
			mi.material_override = _flash_mat

	_update_mini_hp_bar()
	damaged.emit(final_dmg, element, is_crit or stagger_timer > 0.0, global_position + Vector3(0.0, 1.35, 0.0))

	if hp <= 0.0:
		_die()


func _die() -> void:
	is_winding_up = false
	_set_melee_danger(false)
	if _active_telegraph != null and is_instance_valid(_active_telegraph):
		_active_telegraph.queue_free()
	_active_telegraph = null
	died.emit(self, global_position, coin_drop, shard_drop)
	queue_free()


func _build_mini_hp_bar() -> void:
	_hp_bar_root = Node3D.new()
	_hp_bar_root.position = Vector3(0.0, hp_bar_height, 0.0)
	_hp_bar_root.visible = false
	add_child(_hp_bar_root)

	var bg := MeshInstance3D.new()
	var bgm := QuadMesh.new()
	bgm.size = Vector2(1.16, 0.15)
	bg.mesh = bgm
	var bg_mat := StandardMaterial3D.new()
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bg_mat.no_depth_test = true
	bg_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bg_mat.albedo_color = Color(0.08, 0.07, 0.10, 0.86)
	bg_mat.render_priority = 1
	bg.material_override = bg_mat
	_hp_bar_root.add_child(bg)

	_hp_bar_fill = MeshInstance3D.new()
	var fm := QuadMesh.new()
	fm.size = Vector2(1.08, 0.09)
	_hp_bar_fill.mesh = fm
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.no_depth_test = true
	fmat.albedo_color = Color(0.92, 0.24, 0.22)
	fmat.render_priority = 2
	_hp_bar_fill.material_override = fmat
	_hp_bar_fill.position = Vector3(0.0, 0.0, 0.005)
	_hp_bar_root.add_child(_hp_bar_fill)


func _update_mini_hp_bar() -> void:
	if not show_mini_hp_bar or _hp_bar_root == null or _hp_bar_fill == null:
		return
	_hp_bar_root.position.y = hp_bar_height
	if hp <= 0.0 or hp >= max_hp - 0.5:
		_hp_bar_root.visible = false
		return
	_hp_bar_root.visible = true
	var ratio := clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
	_hp_bar_fill.scale.x = ratio
	_hp_bar_fill.position.x = -0.54 * (1.0 - ratio)
