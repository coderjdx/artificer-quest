extends EnemyBase
class_name QuarryFoe

## Zone 1 ordinary encounters (respecting Faelnor lore: ordinary bandits &
## foothill wildlife rather than flooding the world with monsters).

enum FoeKind { SCAVENGER, QUARRY_HOUND }

var kind: FoeKind = FoeKind.SCAVENGER
var _windup := 0.0
var _attack_cd := 0.0
var _anim_t := 0.0


func setup_foe(foe_kind: FoeKind, pos: Vector3, player_ref: Node3D) -> void:
	kind = foe_kind
	target_player = player_ref
	global_position = pos

	if kind == FoeKind.SCAVENGER:
		display_name = "Foothill Scavenger"
		max_hp = 68.0
		max_posture = 42.0
		move_speed = 3.4
		contact_damage = 14.0
		coin_drop = 22
		shard_drop = 1
	else:
		display_name = "Quarry Hound"
		max_hp = 50.0
		max_posture = 32.0
		move_speed = 4.7
		contact_damage = 11.0
		coin_drop = 16
		shard_drop = 0

	hp = max_hp
	_build_collider()
	_build_visual()


func _build_collider() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 1.5 if kind == FoeKind.SCAVENGER else 0.9
	col.shape = cap
	col.position = Vector3(0.0, cap.height * 0.5, 0.0)
	add_child(col)


func _build_visual() -> void:
	_visual_root = Node3D.new()
	add_child(_visual_root)

	if kind == FoeKind.SCAVENGER:
		var cloth := StandardMaterial3D.new()
		cloth.albedo_color = Color(0.32, 0.25, 0.20)
		var hood := StandardMaterial3D.new()
		hood.albedo_color = Color(0.45, 0.16, 0.14)
		var metal := StandardMaterial3D.new()
		metal.albedo_color = Color(0.68, 0.72, 0.76)
		metal.metallic = 0.8

		var body := MeshInstance3D.new()
		var cm := CapsuleMesh.new()
		cm.radius = 0.28
		cm.height = 1.0
		body.mesh = cm
		body.position = Vector3(0.0, 0.75, 0.0)
		_register_mesh(body, cloth)

		var head := MeshInstance3D.new()
		var hm := SphereMesh.new()
		hm.radius = 0.21
		hm.height = 0.42
		head.mesh = hm
		head.position = Vector3(0.0, 1.42, 0.0)
		_register_mesh(head, hood)

		var blade := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.08, 0.12, 0.75)
		blade.mesh = bm
		blade.position = Vector3(0.34, 0.92, -0.35)
		_register_mesh(blade, metal)
	else:
		var fur := StandardMaterial3D.new()
		fur.albedo_color = Color(0.28, 0.23, 0.21)
		var eye := StandardMaterial3D.new()
		eye.albedo_color = Color(1.0, 0.65, 0.16)
		eye.emission_enabled = true
		eye.emission = Color(1.0, 0.55, 0.10)
		eye.emission_energy_multiplier = 2.5

		var body := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.42, 0.42, 0.92)
		body.mesh = bm
		body.position = Vector3(0.0, 0.46, 0.0)
		_register_mesh(body, fur)

		var head := MeshInstance3D.new()
		var hm := BoxMesh.new()
		hm.size = Vector3(0.30, 0.28, 0.34)
		head.mesh = hm
		head.position = Vector3(0.0, 0.64, -0.52)
		_register_mesh(head, fur)

		for sx in [-0.09, 0.09]:
			var em := MeshInstance3D.new()
			var es := SphereMesh.new()
			es.radius = 0.045
			es.height = 0.09
			em.mesh = es
			em.position = Vector3(sx, 0.68, -0.68)
			_register_mesh(em, eye)


func _tick_ai(delta: float) -> void:
	_anim_t += delta * 7.5
	if _attack_cd > 0.0:
		_attack_cd -= delta

	if target_player == null or not is_instance_valid(target_player):
		return

	var to_p := target_player.global_position - global_position
	to_p.y = 0.0
	var dist := to_p.length()
	var dir := (to_p / dist) if dist > 0.05 else Vector3.FORWARD

	if dist > 0.1:
		rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), minf(1.0, delta * 10.0))

	if dist <= 1.85 and _attack_cd <= 0.0:
		_windup += delta
		_set_melee_danger(true)
		velocity = _knockback
		if _windup >= 0.48:
			_windup = 0.0
			_attack_cd = 1.25
			_set_melee_danger(false)
			if dist <= 2.15 and absf(target_player.global_position.y - global_position.y) < 1.3:
				target_player.take_damage(contact_damage, dir * 5.0)
	else:
		_windup = 0.0
		_set_melee_danger(false)
		var spd := move_speed * get_speed_mult()
		velocity = dir * spd + _knockback

	if not is_on_floor():
		velocity.y -= 20.0 * delta
	_knockback = _knockback.move_toward(Vector3.ZERO, 18.0 * delta)
	move_and_slide()

	if _visual_root:
		_visual_root.position.y = absf(sin(_anim_t)) * 0.08 if velocity.length() > 0.5 else 0.0
