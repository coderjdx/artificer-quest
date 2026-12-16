class_name QuarryFoe
extends EnemyBase

## Quarry expedition foes:
## - SCAVENGER: agile foothill bandit with hand-axe
## - QUARRY_HOUND: fast four-legged beast
## - CROSSBOWMAN: ranged foothill arbalest firing dodgeable bolts
## - BRUISER: heavy armored maul-bearer with slam lunge
## - CAPTAIN: Mini-Boss Scavenger Captain Varkas (crimson cloak + twin axes + whirlwind cleave)

enum FoeKind { SCAVENGER, QUARRY_HOUND, CROSSBOWMAN, BRUISER, CAPTAIN }

@export var foe_kind := FoeKind.SCAVENGER

var _attack_cd := 0.8
var _windup := 0.0
var _attack_phase := 0
var _bolt_aim_dir := Vector3.FORWARD
var _aim_line: MeshInstance3D = null


class EnemyBolt extends Area3D:
	var velocity := Vector3.ZERO
	var damage := 14.0
	var life := 2.4

	func _init(start_pos: Vector3, vel: Vector3, dmg: float) -> void:
		position = start_pos
		velocity = vel
		damage = dmg
		collision_layer = 8
		collision_mask = 3  # World static (1) + Player (2)

		var col := CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 0.20
		col.shape = sph
		add_child(col)

		var mi := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 0.03
		bm.bottom_radius = 0.05
		bm.height = 0.72
		bm.radial_segments = 6
		mi.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(1.0, 0.34, 0.22)
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.28, 0.16)
		mat.emission_energy_multiplier = 2.6
		mi.material_override = mat
		mi.rotation.x = PI * 0.5
		add_child(mi)

		var dir := vel.normalized()
		if dir.length() > 0.1:
			rotation.y = atan2(-dir.x, -dir.z)

		body_entered.connect(_on_body_entered)

	func _physics_process(delta: float) -> void:
		global_position += velocity * delta
		life -= delta
		if life <= 0.0:
			queue_free()

	func _on_body_entered(body: Node) -> void:
		if body.is_in_group("player") and body.has_method("take_damage"):
			var push := velocity.normalized() * 5.0
			push.y = 0.0
			body.take_damage(damage, push)
			queue_free()
		elif body is StaticBody3D:
			queue_free()


func _ready() -> void:
	match foe_kind:
		FoeKind.SCAVENGER:
			display_name = "Quarry Scavenger"
			max_hp = 72.0
			max_posture = 50.0
			move_speed = 4.3
			contact_damage = 12.0
			coin_drop = 9
			hp_bar_height = 2.25
		FoeKind.QUARRY_HOUND:
			display_name = "Quarry Hound"
			max_hp = 54.0
			max_posture = 38.0
			move_speed = 6.9
			contact_damage = 10.0
			coin_drop = 7
			hp_bar_height = 1.55
		FoeKind.CROSSBOWMAN:
			display_name = "Quarry Arbalest"
			max_hp = 64.0
			max_posture = 42.0
			move_speed = 3.4
			contact_damage = 14.0
			coin_drop = 11
			hp_bar_height = 2.25
		FoeKind.BRUISER:
			display_name = "Quarry Bruiser"
			max_hp = 158.0
			max_posture = 96.0
			move_speed = 3.05
			contact_damage = 20.0
			coin_drop = 18
			shard_drop = 1
			hp_bar_height = 2.7
		FoeKind.CAPTAIN:
			display_name = "Captain Varkas"
			max_hp = 365.0
			max_posture = 145.0
			move_speed = 4.2
			contact_damage = 24.0
			coin_drop = 65
			shard_drop = 4
			hp_bar_height = 3.0

	hp = max_hp
	super._ready()
	_build_collider_and_visuals()


func _build_collider_and_visuals() -> void:
	_visual_root = Node3D.new()
	add_child(_visual_root)

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	match foe_kind:
		FoeKind.QUARRY_HOUND:
			cap.radius = 0.42
			cap.height = 1.15
			col.position = Vector3(0.0, 0.58, 0.0)
			if has_node("DropShadow"):
				get_node("DropShadow").base_radius = 0.56
		FoeKind.BRUISER:
			cap.radius = 0.55
			cap.height = 2.05
			col.position = Vector3(0.0, 1.02, 0.0)
			if has_node("DropShadow"):
				get_node("DropShadow").base_radius = 0.84
		FoeKind.CAPTAIN:
			cap.radius = 0.60
			cap.height = 2.25
			col.position = Vector3(0.0, 1.12, 0.0)
			if has_node("DropShadow"):
				get_node("DropShadow").base_radius = 0.92
		_:
			cap.radius = 0.38
			cap.height = 1.72
			col.position = Vector3(0.0, 0.86, 0.0)
	col.shape = cap
	add_child(col)

	match foe_kind:
		FoeKind.QUARRY_HOUND:
			_build_hound_visual()
		FoeKind.CROSSBOWMAN:
			_build_crossbowman_visual()
		FoeKind.BRUISER:
			_build_bruiser_visual()
		FoeKind.CAPTAIN:
			_build_captain_visual()
		_:
			_build_scavenger_visual()


func _make_mat(col: Color, rough := 0.72, metal := 0.0, emit := Color.BLACK, emit_e := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = rough
	mat.metallic = metal
	if emit_e > 0.0:
		mat.emission_enabled = true
		mat.emission = emit
		mat.emission_energy_multiplier = emit_e
	return mat


func _add_part(mesh: Mesh, pos: Vector3, mat: StandardMaterial3D, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	_register_mesh(mi, mat)
	return mi


func _build_scavenger_visual() -> void:
	var body_mat := _make_mat(Color(0.36, 0.25, 0.20), 0.76)
	var steel_mat := _make_mat(Color(0.45, 0.48, 0.52), 0.45, 0.45)

	var torso := BoxMesh.new()
	torso.size = Vector3(0.58, 0.74, 0.36)
	_add_part(torso, Vector3(0.0, 0.96, 0.0), body_mat)

	var head := SphereMesh.new()
	head.radius = 0.21
	_add_part(head, Vector3(0.0, 1.50, 0.0), body_mat)

	var axe := BoxMesh.new()
	axe.size = Vector3(0.14, 0.48, 0.28)
	_add_part(axe, Vector3(0.40, 0.96, -0.22), steel_mat)


func _build_hound_visual() -> void:
	var fur_mat := _make_mat(Color(0.24, 0.20, 0.19), 0.86)
	var eye_mat := _make_mat(Color(1.0, 0.52, 0.14), 0.3, 0.0, Color(1.0, 0.52, 0.14), 2.0)

	var torso := BoxMesh.new()
	torso.size = Vector3(0.46, 0.42, 1.04)
	_add_part(torso, Vector3(0.0, 0.54, 0.0), fur_mat)

	var head := BoxMesh.new()
	head.size = Vector3(0.34, 0.30, 0.42)
	_add_part(head, Vector3(0.0, 0.70, -0.58), fur_mat)

	var ridge := BoxMesh.new()
	ridge.size = Vector3(0.10, 0.16, 0.74)
	_add_part(ridge, Vector3(0.0, 0.80, 0.05), fur_mat)

	for sx in [-0.10, 0.10]:
		var eye := SphereMesh.new()
		eye.radius = 0.045
		_add_part(eye, Vector3(sx, 0.74, -0.78), eye_mat)

	for lx in [-0.18, 0.18]:
		for lz in [-0.36, 0.36]:
			var leg := BoxMesh.new()
			leg.size = Vector3(0.12, 0.42, 0.12)
			_add_part(leg, Vector3(lx, 0.21, lz), fur_mat)


func _build_crossbowman_visual() -> void:
	var coat_mat := _make_mat(Color(0.20, 0.30, 0.24), 0.78)
	var wood_mat := _make_mat(Color(0.40, 0.26, 0.15), 0.72)
	var helm_mat := _make_mat(Color(0.36, 0.39, 0.44), 0.48, 0.4)

	var torso := BoxMesh.new()
	torso.size = Vector3(0.56, 0.78, 0.36)
	_add_part(torso, Vector3(0.0, 0.96, 0.0), coat_mat)

	var helm := CylinderMesh.new()
	helm.top_radius = 0.18
	helm.bottom_radius = 0.28
	helm.height = 0.26
	_add_part(helm, Vector3(0.0, 1.52, 0.0), helm_mat)

	# Repeating crossbow held forward
	var stock := BoxMesh.new()
	stock.size = Vector3(0.14, 0.12, 0.76)
	_add_part(stock, Vector3(0.22, 1.06, -0.44), wood_mat)

	var prod := BoxMesh.new()
	prod.size = Vector3(0.68, 0.08, 0.10)
	_add_part(prod, Vector3(0.22, 1.06, -0.74), helm_mat)

	# Aim sight line (visible only during shot telegraph)
	var line := MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(0.06, 0.04, 12.0)
	line.mesh = lm
	line.position = Vector3(0.0, 0.95, -6.4)
	line.material_override = _make_mat(Color(1.0, 0.22, 0.16, 0.55), 0.3, 0.0, Color(1.0, 0.18, 0.12), 2.5)
	line.visible = false
	_visual_root.add_child(line)
	_aim_line = line


func _build_bruiser_visual() -> void:
	var armor_mat := _make_mat(Color(0.30, 0.32, 0.36), 0.55, 0.48)
	var leather_mat := _make_mat(Color(0.32, 0.21, 0.15), 0.80)
	var eye_mat := _make_mat(Color(1.0, 0.35, 0.15), 0.3, 0.0, Color(1.0, 0.35, 0.15), 2.2)

	var torso := BoxMesh.new()
	torso.size = Vector3(0.96, 1.02, 0.62)
	_add_part(torso, Vector3(0.0, 1.12, 0.0), leather_mat)

	for sx in [-0.54, 0.54]:
		var pauldron := BoxMesh.new()
		pauldron.size = Vector3(0.34, 0.36, 0.46)
		_add_part(pauldron, Vector3(sx, 1.50, 0.0), armor_mat)

	var helm := BoxMesh.new()
	helm.size = Vector3(0.42, 0.44, 0.42)
	_add_part(helm, Vector3(0.0, 1.84, 0.0), armor_mat)

	var visor := BoxMesh.new()
	visor.size = Vector3(0.30, 0.08, 0.06)
	_add_part(visor, Vector3(0.0, 1.84, -0.22), eye_mat)

	# Heavy two-handed quarry sledge maul
	var haft := CylinderMesh.new()
	haft.top_radius = 0.05
	haft.bottom_radius = 0.05
	haft.height = 1.45
	_add_part(haft, Vector3(0.58, 1.05, -0.35), leather_mat, Vector3(0.45, 0.0, 0.0))

	var maul := BoxMesh.new()
	maul.size = Vector3(0.42, 0.36, 0.62)
	_add_part(maul, Vector3(0.58, 1.62, -0.62), armor_mat, Vector3(0.45, 0.0, 0.0))


func _build_captain_visual() -> void:
	var brass_mat := _make_mat(Color(0.66, 0.50, 0.24), 0.38, 0.65)
	var cape_mat := _make_mat(Color(0.62, 0.14, 0.16), 0.72)
	var steel_mat := _make_mat(Color(0.58, 0.62, 0.68), 0.34, 0.7)
	var glow_mat := _make_mat(Color(1.0, 0.32, 0.20), 0.3, 0.0, Color(1.0, 0.28, 0.14), 2.8)

	var torso := BoxMesh.new()
	torso.size = Vector3(0.92, 1.06, 0.56)
	_add_part(torso, Vector3(0.0, 1.18, 0.0), brass_mat)

	var cape := BoxMesh.new()
	cape.size = Vector3(0.96, 1.25, 0.10)
	_add_part(cape, Vector3(0.0, 1.02, 0.34), cape_mat, Vector3(-0.14, 0.0, 0.0))

	var helm := BoxMesh.new()
	helm.size = Vector3(0.44, 0.46, 0.44)
	_add_part(helm, Vector3(0.0, 1.94, 0.0), brass_mat)

	var crest := BoxMesh.new()
	crest.size = Vector3(0.12, 0.32, 0.48)
	_add_part(crest, Vector3(0.0, 2.24, 0.06), cape_mat)

	var visor := BoxMesh.new()
	visor.size = Vector3(0.32, 0.09, 0.06)
	_add_part(visor, Vector3(0.0, 1.94, -0.23), glow_mat)

	# Twin runed cleavers
	for sx in [-0.62, 0.62]:
		var blade := BoxMesh.new()
		blade.size = Vector3(0.16, 0.92, 0.34)
		_add_part(blade, Vector3(sx, 1.14, -0.34), steel_mat, Vector3(0.35, 0.0, 0.0))


func _tick_ai(delta: float) -> void:
	if target_player == null or not is_instance_valid(target_player):
		return

	if not is_on_floor():
		velocity.y -= 24.0 * delta
	else:
		velocity.y = 0.0

	var to_p := target_player.global_position - global_position
	var flat := Vector3(to_p.x, 0.0, to_p.z)
	var dist := flat.length()
	var dir := flat.normalized() if dist > 0.01 else Vector3.FORWARD

	rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), minf(1.0, delta * 9.0))
	_attack_cd = maxf(0.0, _attack_cd - delta)

	match foe_kind:
		FoeKind.CROSSBOWMAN:
			_tick_crossbowman(delta, dist, dir)
		FoeKind.CAPTAIN:
			_tick_captain(delta, dist, dir)
		_:
			_tick_melee_foe(delta, dist, dir)

	velocity.x += _knockback.x
	velocity.z += _knockback.z
	_knockback = _knockback.move_toward(Vector3.ZERO, 18.0 * delta)
	move_and_slide()


func _tick_melee_foe(delta: float, dist: float, dir: Vector3) -> void:
	var strike_range := 2.35 if foe_kind == FoeKind.BRUISER else 1.85
	var windup_dur := 0.72 if foe_kind == FoeKind.BRUISER else 0.52
	var lunge_spd := 7.2 if foe_kind == FoeKind.BRUISER else 6.0

	if _windup > 0.0:
		_windup -= delta
		velocity.x = 0.0
		velocity.z = 0.0
		if _windup <= 0.0:
			_set_melee_danger(false)
			if dist < strike_range + 0.85 and absf(target_player.global_position.y - global_position.y) < 1.35:
				target_player.take_damage(contact_damage, dir * lunge_spd)
			_attack_cd = 1.65 if foe_kind == FoeKind.BRUISER else 1.35
		return

	if dist > strike_range:
		velocity.x = dir.x * move_speed
		velocity.z = dir.z * move_speed
	else:
		velocity.x = 0.0
		velocity.z = 0.0
		if _attack_cd <= 0.0:
			_windup = windup_dur
			_set_melee_danger(true)


func _tick_crossbowman(delta: float, dist: float, dir: Vector3) -> void:
	if _windup > 0.0:
		_windup -= delta
		velocity.x = 0.0
		velocity.z = 0.0
		if _aim_line != null:
			_aim_line.visible = true
		if _windup <= 0.0:
			if _aim_line != null:
				_aim_line.visible = false
			_set_melee_danger(false)
			_fire_crossbow_bolt(_bolt_aim_dir)
			_attack_cd = 2.05
		return

	if dist < 5.5:
		# Kite back slowly when player presses in
		velocity.x = -dir.x * (move_speed * 0.78)
		velocity.z = -dir.z * (move_speed * 0.78)
	elif dist > 13.5:
		velocity.x = dir.x * move_speed
		velocity.z = dir.z * move_speed
	else:
		velocity.x = 0.0
		velocity.z = 0.0
		if _attack_cd <= 0.0:
			_windup = 0.65
			_bolt_aim_dir = dir
			_set_melee_danger(true)


func _fire_crossbow_bolt(dir: Vector3) -> void:
	var parent := get_parent()
	if parent == null:
		return
	var spawn_pos := global_position + Vector3(0.0, 1.05, 0.0) + dir * 0.85
	var bolt := EnemyBolt.new(spawn_pos, dir * 16.5, contact_damage)
	parent.add_child(bolt)


func _tick_captain(delta: float, dist: float, dir: Vector3) -> void:
	if _windup > 0.0:
		_windup -= delta
		if _attack_phase == 1:
			# Charging cleave lunge
			velocity.x = _bolt_aim_dir.x * 10.5
			velocity.z = _bolt_aim_dir.z * 10.5
			if _windup <= 0.0:
				_set_melee_danger(false)
				if dist < 3.2 and absf(target_player.global_position.y - global_position.y) < 1.5:
					target_player.take_damage(contact_damage * 1.15, dir * 8.5)
				_attack_phase = 0
				_attack_cd = 1.4
		else:
			velocity.x = 0.0
			velocity.z = 0.0
			if _windup <= 0.0:
				# Execute spinning twin-axe cleave or transition into dash cleave
				if dist < 3.3 and absf(target_player.global_position.y - global_position.y) < 1.5:
					target_player.take_damage(contact_damage, dir * 7.5)
				_set_melee_danger(false)
				_attack_cd = 1.25
		return

	if dist > 2.6:
		velocity.x = dir.x * move_speed
		velocity.z = dir.z * move_speed
		if dist < 7.5 and _attack_cd <= 0.0:
			# Gap-closer cleave dash
			_attack_phase = 1
			_bolt_aim_dir = dir
			_windup = 0.55
			_set_melee_danger(true)
	else:
		velocity.x = 0.0
		velocity.z = 0.0
		if _attack_cd <= 0.0:
			_attack_phase = 0
			_windup = 0.60
			_set_melee_danger(true)
