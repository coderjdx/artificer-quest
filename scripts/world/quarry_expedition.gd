extends Node3D
class_name QuarryExpedition

## 3-Zone Quest: "Contract: The Quarry Ridge-Stalker"
##   - Zone 1 (Quarry Approach): Supply carts, 2 waves of Scavengers & Quarry Hounds
##   - Zone 2 (Broken Terraces): Collapsed bridge gap requiring Double Jump + Wall Bounce
##     + optional elevated Treasure Chest (+1 Bow & Storm-Tuned Auracite)
##   - Zone 3 (Sunken Quarry Basin): Circular stone boss arena with 2 occludable
##     wall-bounceable pillars, destructible cover blocks, & Blight-Scaled Ridge-Stalker

signal objective_updated(text: String)
signal enemy_spawned(enemy: EnemyBase)
signal boss_spawned(boss: RidgeStalkerBoss)
signal chest_opened(msg: String)
signal extraction_requested

var player: ArtificerController = null
var _enemy_container: Node3D = null
var _zone1_wave := 1
var _zone1_cleared := false
var _boss_started := false
var _boss_defeated := false
var _bridge_gate: StaticBody3D = null
var _cover_blocks: Array[Node3D] = []
var _chest_opened := false


class ChestInteractable extends Area3D:
	var on_open: Callable
	var opened := false

	func _ready() -> void:
		collision_layer = 0
		collision_mask = 2
		monitoring = true
		body_entered.connect(func(b: Node3D) -> void:
			if not opened and b is ArtificerController:
				(b as ArtificerController).set_nearby_interactable(self, "Open Elevated Supply Chest (+1 Bow & Storm-Tuned)")
		)
		body_exited.connect(func(b: Node3D) -> void:
			if b is ArtificerController:
				(b as ArtificerController).set_nearby_interactable(null, "")
		)

	func interact(p: ArtificerController) -> void:
		if opened:
			return
		opened = true
		p.set_nearby_interactable(null, "")
		if on_open.is_valid():
			on_open.call()


class ExtractionBeacon extends Area3D:
	var on_extract: Callable

	func _ready() -> void:
		collision_layer = 0
		collision_mask = 2
		monitoring = true
		body_entered.connect(func(b: Node3D) -> void:
			if b is ArtificerController:
				(b as ArtificerController).set_nearby_interactable(self, "Extract to Altrieds' Adventurers' Guild")
		)
		body_exited.connect(func(b: Node3D) -> void:
			if b is ArtificerController:
				(b as ArtificerController).set_nearby_interactable(null, "")
		)

	func interact(_p: ArtificerController) -> void:
		if on_extract.is_valid():
			on_extract.call()


func build_expedition(player_ref: ArtificerController) -> void:
	player = player_ref
	_enemy_container = Node3D.new()
	_enemy_container.name = "ExpeditionEnemies"
	add_child(_enemy_container)

	_setup_lighting()
	_build_zone1_approach()
	_build_zone2_terraces()
	_build_zone3_boss_basin()
	_spawn_zone1_wave(1)
	objective_updated.emit("Zone 1 — Quarry Approach: Clear hostile scavengers (Wave 1/2)")


func _setup_lighting() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.16, 0.26, 0.44)
	sky_mat.sky_horizon_color = Color(0.46, 0.55, 0.68)
	sky_mat.ground_bottom_color = Color(0.20, 0.18, 0.16)
	sky_mat.ground_horizon_color = Color(0.36, 0.34, 0.31)
	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.38
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_hdr_threshold = 1.35
	env.glow_intensity = 0.35
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.92, 0.82)
	sun.light_energy = 1.20
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 75.0
	sun.rotation_degrees = Vector3(-50.0, 35.0, 0.0)
	add_child(sun)

	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.64, 0.78, 0.98)
	rim.light_energy = 0.35
	rim.shadow_enabled = false
	rim.rotation_degrees = Vector3(-34.0, -140.0, 0.0)
	add_child(rim)


func _add_solid_block(parent: Node3D, pos: Vector3, sz: Vector3, col: Color, occludable: bool = false, wall_bounce: bool = false) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.position = pos
	sb.collision_layer = 1 | (32 if wall_bounce else 0)
	parent.add_child(sb)

	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = sz
	cs.shape = b
	sb.add_child(cs)

	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.86
	mi.material_override = mat
	if occludable:
		mi.add_to_group("occludable")
	sb.add_child(mi)
	return sb


func _build_zone1_approach() -> void:
	var stone := Color(0.26, 0.25, 0.24)
	var rock := Color(0.32, 0.28, 0.25)
	var wood := Color(0.42, 0.26, 0.14)

	# Quarry approach floor (Z = +10 .. -13)
	_add_solid_block(self, Vector3(0.0, -0.5, -1.5), Vector3(18.0, 1.0, 23.0), stone)
	# Side quarry walls (front-right/right occludable)
	_add_solid_block(self, Vector3(-9.5, 2.2, -1.5), Vector3(1.6, 4.4, 23.0), rock)
	_add_solid_block(self, Vector3(9.5, 2.2, -1.5), Vector3(1.6, 4.4, 23.0), rock, true)
	_add_solid_block(self, Vector3(0.0, 2.2, 10.6), Vector3(19.0, 4.4, 1.5), rock, true)

	# Disrupted supply carts from Guild briefing
	_add_solid_block(self, Vector3(-4.2, 0.65, -2.5), Vector3(2.2, 1.3, 1.5), wood)
	_add_solid_block(self, Vector3(4.5, 0.65, -6.5), Vector3(1.8, 1.2, 2.4), wood)

	# Energy gate blocking bridge until Zone 1 waves cleared
	_bridge_gate = _add_solid_block(self, Vector3(0.0, 1.8, -12.8), Vector3(16.0, 3.6, 0.6), Color(0.95, 0.45, 0.14))


func _build_zone2_terraces() -> void:
	var stone := Color(0.28, 0.27, 0.26)
	var bounce_col := Color(0.42, 0.48, 0.56)

	# Entry ledge (Z = -13 .. -19) + deep quarry floor beneath chasm so DropShadow stays crisp
	_add_solid_block(self, Vector3(0.0, -0.5, -16.0), Vector3(16.0, 1.0, 6.0), stone)
	_add_solid_block(self, Vector3(0.0, -4.5, -21.8), Vector3(18.0, 1.0, 7.6), Color(0.16, 0.15, 0.16))
	# Gap from Z = -19 to Z = -24.2 (collapsed bridge requiring Double Jump + Wall Bounce!)
	# Tall vertical Wall-Bounce wall flanking left & right of collapsed bridge
	_add_solid_block(self, Vector3(-4.2, 2.4, -21.8), Vector3(1.4, 5.8, 7.6), bounce_col, false, true)
	_add_solid_block(self, Vector3(4.4, 2.4, -21.8), Vector3(1.4, 5.8, 7.6), bounce_col, true, true)

	# Elevated Upper Terrace (Z = -24.2 .. -36, Y = +1.4 higher!)
	_add_solid_block(self, Vector3(0.0, 0.2, -30.0), Vector3(16.0, 2.4, 12.0), stone)

	# Optional Side Elevated Treasure Ledge reachable by Double Jump + Wall Bounce
	_add_solid_block(self, Vector3(10.8, 1.1, -27.5), Vector3(5.6, 4.2, 6.4), Color(0.36, 0.34, 0.30), true, true)
	var chest := ChestInteractable.new()
	chest.position = Vector3(10.8, 3.2, -27.5)
	chest.on_open = func() -> void:
		if _chest_opened:
			return
		_chest_opened = true
		GameState.grant_spare_bow_plus1()
		GameState.add_crystal("elem_storm", 1, 1)
		chest_opened.emit("Found Quarry Bow +1 & Storm-Tuned Auracite!")
	add_child(chest)

	var ccol := CollisionShape3D.new()
	var cs := SphereShape3D.new()
	cs.radius = 2.0
	ccol.shape = cs
	chest.add_child(ccol)

	var cmesh := MeshInstance3D.new()
	var cb := BoxMesh.new()
	cb.size = Vector3(1.1, 0.8, 0.8)
	cmesh.mesh = cb
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = Color(0.95, 0.76, 0.24)
	cmat.metallic = 0.75
	cmat.emission_enabled = true
	cmat.emission = Color(0.95, 0.68, 0.16)
	cmat.emission_energy_multiplier = 1.4
	cmesh.material_override = cmat
	cmesh.position = Vector3(0.0, 0.4, 0.0)
	chest.add_child(cmesh)


func _build_zone3_boss_basin() -> void:
	var stone := Color(0.22, 0.22, 0.25)
	var pillar_col := Color(0.36, 0.38, 0.42)

	# Ramp/drop down from Z=-36 into Sunken Quarry Basin (Z = -37 .. -66)
	_add_solid_block(self, Vector3(0.0, -0.5, -51.5), Vector3(30.0, 1.0, 30.0), stone)

	# Perimeter basin cliff walls (front-right occludable)
	_add_solid_block(self, Vector3(-15.5, 2.8, -51.5), Vector3(2.0, 6.0, 31.0), Color(0.26, 0.24, 0.24))
	_add_solid_block(self, Vector3(15.5, 2.8, -51.5), Vector3(2.0, 6.0, 31.0), Color(0.26, 0.24, 0.24), true)
	_add_solid_block(self, Vector3(0.0, 2.8, -67.0), Vector3(32.0, 6.0, 2.0), Color(0.26, 0.24, 0.24))

	# Two climbable/wall-bounceable occludable ruin pillars in basin
	_add_solid_block(self, Vector3(-7.0, 2.6, -50.0), Vector3(2.2, 5.2, 2.2), pillar_col, true, true)
	_add_solid_block(self, Vector3(7.0, 2.6, -50.0), Vector3(2.2, 5.2, 2.2), pillar_col, true, true)

	# Low destructible stone cover blocks (shattered in Boss Phase 2!)
	for p in [Vector3(-4.2, 0.7, -45.5), Vector3(4.2, 0.7, -45.5), Vector3(-4.2, 0.7, -56.5), Vector3(4.2, 0.7, -56.5)]:
		var blk := _add_solid_block(self, p, Vector3(1.8, 1.4, 1.4), Color(0.38, 0.35, 0.30), true, false)
		_cover_blocks.append(blk)

	# Trigger area at Zone 3 entrance (Z = -38.5)
	var trig := Area3D.new()
	trig.position = Vector3(0.0, 1.0, -40.0)
	trig.collision_layer = 0
	trig.collision_mask = 2
	var tc := CollisionShape3D.new()
	var tb := BoxShape3D.new()
	tb.size = Vector3(22.0, 4.0, 4.0)
	tc.shape = tb
	trig.add_child(tc)
	trig.body_entered.connect(func(b: Node3D) -> void:
		if not _boss_started and b is ArtificerController:
			start_boss_encounter()
	)
	add_child(trig)


func _spawn_zone1_wave(wave_num: int) -> void:
	_zone1_wave = wave_num
	var spawns := [
		[QuarryFoe.FoeKind.SCAVENGER, Vector3(-3.5, 0.1, -4.5)],
		[QuarryFoe.FoeKind.QUARRY_HOUND, Vector3(3.2, 0.1, -5.5)],
		[QuarryFoe.FoeKind.SCAVENGER, Vector3(0.5, 0.1, -8.5)],
	] if wave_num == 1 else [
		[QuarryFoe.FoeKind.SCAVENGER, Vector3(-4.5, 0.1, -7.5)],
		[QuarryFoe.FoeKind.SCAVENGER, Vector3(4.2, 0.1, -8.5)],
		[QuarryFoe.FoeKind.QUARRY_HOUND, Vector3(-1.5, 0.1, -10.5)],
		[QuarryFoe.FoeKind.QUARRY_HOUND, Vector3(2.0, 0.1, -10.5)],
	]

	for sp in spawns:
		var foe := QuarryFoe.new()
		_enemy_container.add_child(foe)
		foe.setup_foe(sp[0], sp[1], player)
		foe.died.connect(_on_zone1_foe_died)
		enemy_spawned.emit(foe)


func _on_zone1_foe_died(_e: EnemyBase, _pos: Vector3, c: int, s: int) -> void:
	GameState.coins += c
	GameState.auracite_shards += s
	await get_tree().process_frame
	if _enemy_container.get_child_count() == 0 and not _zone1_cleared:
		if _zone1_wave == 1:
			objective_updated.emit("Zone 1 — Clear Wave 2/2!")
			_spawn_zone1_wave(2)
		else:
			_zone1_cleared = true
			if is_instance_valid(_bridge_gate):
				_bridge_gate.queue_free()
			objective_updated.emit("Zone 2 — Cross Broken Terraces (Double Jump + Wall Bounce) to the Sunken Quarry Basin")


func start_boss_encounter() -> void:
	if _boss_started:
		return
	_boss_started = true
	objective_updated.emit("Zone 3 — Defeat the Blight-Scaled Ridge-Stalker!")

	var boss := RidgeStalkerBoss.new()
	_enemy_container.add_child(boss)
	var terraces: Array[Vector3] = [Vector3(-7.0, 5.4, -50.0), Vector3(7.0, 5.4, -50.0)]
	boss.setup_boss(Vector3(0.0, 0.1, -56.5), player, Vector3(0.0, 0.0, -52.0), terraces)
	boss.cover_shatter_requested.connect(_shatter_cover_blocks)
	boss.died.connect(_on_boss_defeated)
	boss_spawned.emit(boss)


func _shatter_cover_blocks() -> void:
	for blk in _cover_blocks:
		if is_instance_valid(blk):
			blk.queue_free()
	_cover_blocks.clear()


func _on_boss_defeated(_b: EnemyBase, _pos: Vector3, c: int, s: int) -> void:
	_boss_defeated = true
	GameState.coins += c
	GameState.auracite_shards += s
	objective_updated.emit("Ridge-Stalker Slain! Step into the Golden Extraction Beacon to return to Altrieds.")

	var beacon := ExtractionBeacon.new()
	beacon.position = Vector3(0.0, 0.0, -52.0)
	beacon.on_extract = func() -> void: extraction_requested.emit()
	add_child(beacon)

	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 2.6
	col.shape = sph
	beacon.add_child(col)

	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.1
	cyl.bottom_radius = 1.4
	cyl.height = 8.0
	beam.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.82, 0.28, 0.52)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.72, 0.22)
	mat.emission_energy_multiplier = 3.2
	beam.material_override = mat
	beam.position = Vector3(0.0, 4.0, 0.0)
	beacon.add_child(beam)
