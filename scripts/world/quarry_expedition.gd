extends Node3D
class_name QuarryExpedition

## 6-Zone Expanded Quest: "Contract: The Quarry Ridge-Stalker" (~216m)
##   - Zone 1 (Ambushed Supply Road, Z +10..-28, Y 0.0): Overturned carts, crates, lantern road ambush (6 foes)
##   - Zone 2 (Excavation Yards, Z -28..-68, Y +1.8): Quarry ramp, rail spur, Supply Cache #1, 2 waves w/ Bruiser (10 foes)
##   - Zone 3 (Broken Terraces Chasm, Z -68..-106, Y 1.8..4.6): Mossy islands, plank bridges, wall-bounce runes,
##            Elevated Bow +1 Chest, Arbalest & Hound overwatch (6 foes)
##   - Zone 4 (Auracite Mineworks, Z -106..-152, Y +4.2): Crystal clusters, occludable mine pillars, rails,
##            Mini-Boss Scavenger Captain Varkas & crew (8 foes)
##   - Zone 5 (Obsidian Descent & Rest Brazier, Z -152..-174, Y 4.2 -> -1.2): Two wide ramps + Field Rest Brazier
##   - Zone 6 (Sunken Obsidian Basin, Z -174..-206, Y -1.2): Circular crater, wall-bounce cliff terraces,
##            destructible cover pillars, 3-Phase Blight-Scaled Ridge-Stalker Boss + Extraction Beacon

signal objective_updated(text: String)
signal enemy_spawned(enemy: EnemyBase)
signal boss_spawned(boss: RidgeStalkerBoss)
signal chest_opened(msg: String)
signal extraction_requested

var player: ArtificerController = null
var _enemy_container: Node3D = null
var _active_enemies: Array[EnemyBase] = []
var _encounter_stage := 0  # 1=Zone1, 2=Zone2A, 3=Zone2B, 4=Zone3, 5=Zone4, 6=Boss, 7=Done
var _zone2_started := false
var _zone3_started := false
var _zone4_started := false
var _boss_started := false
var _boss_defeated := false

var _gate1: Node3D = null
var _gate2: Node3D = null
var _gate3: Node3D = null
var _gate4: Node3D = null
var _cover_blocks: Array[Node3D] = []
var _last_safe_pos := Vector3(0.0, 0.25, 5.0)

# Shared TerrainKit PBR materials
var _mat_slate: StandardMaterial3D
var _mat_cliff: StandardMaterial3D
var _mat_moss: StandardMaterial3D
var _mat_wood: StandardMaterial3D
var _mat_rune: StandardMaterial3D
var _mat_flagstone: StandardMaterial3D
var _mat_obsidian: StandardMaterial3D


class ChestInteractable extends Area3D:
	var on_open: Callable
	var prompt_label := "Open Supply Chest"
	var opened := false

	func _ready() -> void:
		collision_layer = 0
		collision_mask = 2
		monitoring = true
		body_entered.connect(func(b: Node3D) -> void:
			if not opened and b is ArtificerController:
				(b as ArtificerController).set_nearby_interactable(self, prompt_label)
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


class RestBrazierInteractable extends Area3D:
	var on_rest: Callable
	var used := false

	func _ready() -> void:
		collision_layer = 0
		collision_mask = 2
		monitoring = true
		body_entered.connect(func(b: Node3D) -> void:
			if not used and b is ArtificerController:
				(b as ArtificerController).set_nearby_interactable(self, "Rest at Field Brazier (Full Heal & Refill)")
		)
		body_exited.connect(func(b: Node3D) -> void:
			if b is ArtificerController:
				(b as ArtificerController).set_nearby_interactable(null, "")
		)

	func interact(p: ArtificerController) -> void:
		if used:
			return
		used = true
		p.set_nearby_interactable(null, "")
		if on_rest.is_valid():
			on_rest.call()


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

	_init_materials()
	_setup_lighting()
	_build_zone1_supply_road()
	_build_zone2_excavation_yards()
	_build_zone3_broken_terraces()
	_build_zone4_auracite_mineworks()
	_build_zone5_obsidian_descent()
	_build_zone6_boss_basin()

	_spawn_zone1_ambush()
	objective_updated.emit("Zone 1 — Supply Road: Clear the scavenger ambush (6 foes)")


func _init_materials() -> void:
	_mat_slate = TerrainKit.make_pbr_mat("slate_ground", 0.22, Color(0.95, 0.95, 0.96))
	_mat_cliff = TerrainKit.make_pbr_mat("cliff_rock", 0.16, Color(0.92, 0.88, 0.85))
	_mat_moss = TerrainKit.make_pbr_mat("moss_terrace", 0.24, Color(0.94, 0.98, 0.92))
	_mat_wood = TerrainKit.make_pbr_mat("timber_wood", 0.34, Color(0.95, 0.90, 0.85))
	_mat_rune = TerrainKit.make_pbr_mat("wallbounce_rune", 0.32, Color(0.92, 0.96, 1.0), 0.12, Color(0.24, 0.72, 0.95), 0.35)
	_mat_flagstone = TerrainKit.make_pbr_mat("flagstone", 0.24, Color(0.90, 0.90, 0.88))
	_mat_obsidian = TerrainKit.make_pbr_mat("basin_obsidian", 0.20, Color(0.95, 0.92, 0.98))


func _setup_lighting() -> void:
	var sky := Sky.new()
	var hdri_path := "res://assets/textures/hdri/quarry_sky.hdr"
	if ResourceLoader.exists(hdri_path):
		var pan := PanoramaSkyMaterial.new()
		pan.panorama = load(hdri_path)
		pan.energy_multiplier = 0.90
		sky.sky_material = pan
	else:
		var sky_mat := ProceduralSkyMaterial.new()
		sky_mat.sky_top_color = Color(0.14, 0.22, 0.38)
		sky_mat.sky_horizon_color = Color(0.42, 0.50, 0.62)
		sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.72
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.52

	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, 32.0, 0.0)
	sun.light_energy = 1.68
	sun.light_color = Color(0.96, 0.93, 0.88)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 88.0
	add_child(sun)


# ---------------------------------------------------------------------------
# Zone 1: Ambushed Supply Road (Z: +10 to -28, Y = 0.0)
# ---------------------------------------------------------------------------
func _build_zone1_supply_road() -> void:
	TerrainKit.add_block(self, Vector3(0.0, -1.0, -9.0), Vector3(22.0, 2.0, 38.0), _mat_slate)
	# Flanking quarry valley walls: tall cliffs on North/West; low parapet on camera-facing South/East
	TerrainKit.add_cliff_wall(self, Vector3(-13.0, 3.2, -9.0), Vector3(4.5, 8.5, 38.0), _mat_cliff, 0.0, 3)
	TerrainKit.add_block(self, Vector3(11.6, 0.45, -9.0), Vector3(1.6, 1.3, 38.0), _mat_cliff)
	TerrainKit.add_block(self, Vector3(0.0, 0.45, 10.6), Vector3(24.0, 1.3, 1.6), _mat_cliff)

	# Road props: overturned supply carts, crate stacks, warm guild lantern (#1)
	TerrainKit.add_supply_cart(self, Vector3(-5.2, 0.0, -3.5), 0.42, _mat_wood, _mat_slate)
	TerrainKit.add_supply_cart(self, Vector3(5.6, 0.0, -14.5), -0.55, _mat_wood, _mat_slate)
	TerrainKit.add_crate_pile(self, Vector3(6.8, 0.0, -1.5), _mat_wood, 0.3)
	TerrainKit.add_crate_pile(self, Vector3(-6.8, 0.0, -18.5), _mat_wood, -0.4)
	TerrainKit.add_lantern_post(self, Vector3(-7.6, 0.0, -7.0), _mat_wood, Color(1.0, 0.76, 0.35), true)
	TerrainKit.add_lantern_post(self, Vector3(7.6, 0.0, -21.0), _mat_wood, Color(1.0, 0.76, 0.35), false)
	TerrainKit.add_ruin_pillar(self, Vector3(-4.2, 0.0, -23.0), 3.1, _mat_flagstone, true, false)
	TerrainKit.add_boulder(self, Vector3(-9.5, 0.0, -2.0), 2.1, 0, 0.4)
	TerrainKit.add_boulder(self, Vector3(-9.6, 0.0, -14.0), 2.3, 1, -0.9)
	TerrainKit.add_rubble(self, Vector3(8.5, 0.0, -8.5), 0.7, false)

	TerrainKit.add_block(self, Vector3(-8.8, 1.5, -27.5), Vector3(6.2, 3.0, 1.4), _mat_cliff)
	TerrainKit.add_block(self, Vector3(8.8, 1.5, -27.5), Vector3(6.2, 3.0, 1.4), _mat_cliff, false, true)
	_gate1 = TerrainKit.add_energy_gate(self, Vector3(0.0, 0.0, -27.5), 11.5, Color(0.95, 0.60, 0.20), _mat_flagstone)


# ---------------------------------------------------------------------------
# Zone 2: Timber Excavation Yards (Z: -28 to -68, Y = +1.8)
# ---------------------------------------------------------------------------
func _build_zone2_excavation_yards() -> void:
	# Quarry slope ramp up from Y=0.0 to Y=1.8
	TerrainKit.add_ramp(self, Vector3(0.0, 0.0, -28.0), Vector3(0.0, 1.8, -36.0), 10.5, 1.2, _mat_slate, _mat_wood)

	# Main Excavation Yard floor
	TerrainKit.add_block(self, Vector3(0.0, 0.8, -52.0), Vector3(28.0, 2.0, 32.0), _mat_slate)
	# Split west cliff around Z=-53 so West Supply Alcove archway is open; low parapet on East
	TerrainKit.add_cliff_wall(self, Vector3(-16.2, 5.2, -41.0), Vector3(5.0, 9.5, 12.0), _mat_cliff, 0.0, 2)
	TerrainKit.add_cliff_wall(self, Vector3(-16.2, 5.2, -63.0), Vector3(5.0, 9.5, 12.0), _mat_cliff, 0.0, 2)
	TerrainKit.add_block(self, Vector3(14.6, 2.25, -52.0), Vector3(1.6, 1.3, 33.0), _mat_cliff)

	# Mine spur tracks & yard cover
	TerrainKit.add_mine_track(self, -37.0, -66.0, 0.0, 1.8, _mat_wood)
	TerrainKit.add_supply_cart(self, Vector3(0.2, 1.8, -50.0), 0.06, _mat_wood, _mat_slate)
	TerrainKit.add_crate_pile(self, Vector3(-7.4, 1.8, -44.0), _mat_wood, 0.6)
	TerrainKit.add_crate_pile(self, Vector3(7.6, 1.8, -58.0), _mat_wood, -0.5)
	TerrainKit.add_ruin_pillar(self, Vector3(5.8, 1.8, -45.5), 3.4, _mat_flagstone, true, false)
	TerrainKit.add_crystal_cluster(self, Vector3(-10.5, 1.8, -52.0), Color(0.26, 0.82, 1.0), 1.35, true)  # Light #2
	TerrainKit.add_boulder(self, Vector3(-12.2, 1.8, -40.5), 2.4, 1, 0.5)
	TerrainKit.add_boulder(self, Vector3(-12.0, 1.8, -62.5), 2.2, 0, -0.7)
	TerrainKit.add_rubble(self, Vector3(10.8, 1.8, -50.0), 1.1, true)

	# West Optional Supply Alcove (Supply Cache #1)
	TerrainKit.add_block(self, Vector3(-18.5, 0.8, -53.0), Vector3(9.5, 2.0, 9.5), _mat_moss)
	TerrainKit.add_cliff_wall(self, Vector3(-24.2, 4.8, -53.0), Vector3(3.2, 8.5, 12.0), _mat_cliff, 0.0, 2)
	_spawn_chest(Vector3(-19.2, 1.8, -53.0), "Open Supply Cache (+35 Coins & Frost-Tuned Lv.1)", func() -> void:
		GameState.coins += 35
		GameState.add_crystal("frost", 1, 1)
		chest_opened.emit("SUPPLY CACHE: +35 Gold Coins & Frost-Tuned Auracite (Lv.1)!")
	)

	TerrainKit.add_block(self, Vector3(-10.2, 3.3, -67.5), Vector3(8.8, 3.0, 1.4), _mat_cliff)
	TerrainKit.add_block(self, Vector3(10.2, 3.3, -67.5), Vector3(8.8, 3.0, 1.4), _mat_cliff, false, true)
	_gate2 = TerrainKit.add_energy_gate(self, Vector3(0.0, 1.8, -67.5), 11.5, Color(0.32, 0.82, 1.0), _mat_flagstone)


# ---------------------------------------------------------------------------
# Zone 3: Broken Terraces Chasm & High Ledge (Z: -68 to -106)
# ---------------------------------------------------------------------------
func _build_zone3_broken_terraces() -> void:
	# South Moss Terrace (Y = 1.8)
	TerrainKit.add_block(self, Vector3(0.0, 0.8, -72.0), Vector3(15.0, 2.0, 8.5), _mat_moss)

	# Stepping Island A over chasm (Y = 2.2) — clear chasm jump from Z=-76.25
	TerrainKit.add_block(self, Vector3(-0.5, 1.2, -81.2), Vector3(8.5, 2.0, 5.6), _mat_moss)
	TerrainKit.add_crate_pile(self, Vector3(-3.2, 2.2, -81.2), _mat_wood, 0.2)

	# Timber plank bridge from Stepping Island A to Stepping Island B (Y = 2.8)
	TerrainKit.add_ramp(self, Vector3(0.0, 2.2, -84.0), Vector3(0.0, 2.8, -87.4), 3.6, 0.45, _mat_wood)
	TerrainKit.add_block(self, Vector3(0.0, 1.8, -89.4), Vector3(10.0, 2.0, 5.2), _mat_moss)

	# Wall-Bounce Rune Monolith + Elevated East Auracite Ledge (Y = 4.6)
	TerrainKit.add_block(self, Vector3(5.8, 3.7, -84.0), Vector3(1.8, 4.6, 8.2), _mat_rune, true, true)
	TerrainKit.add_block(self, Vector3(10.8, 3.6, -88.0), Vector3(8.5, 2.0, 9.5), _mat_moss)
	TerrainKit.add_crystal_cluster(self, Vector3(13.2, 4.6, -86.0), Color(0.95, 0.80, 0.24), 1.05, false)

	_spawn_chest(Vector3(11.0, 4.6, -88.2), "Open Elevated Supply Chest (+1 Bow & Storm-Tuned Lv.1)", func() -> void:
		GameState.grant_spare_bow_plus1()
		GameState.add_crystal("storm", 1, 1)
		chest_opened.emit("TREASURE FOUND: Spare Bow +1 & Storm-Tuned Auracite (Lv.1)!")
	, true)

	# Ramp down from Elevated East Ledge onto North Terrace (Y = 3.4)
	TerrainKit.add_ramp(self, Vector3(9.0, 4.6, -92.5), Vector3(6.0, 3.4, -95.5), 4.2, 0.6, _mat_wood)
	# Central step up from Island B to North Terrace
	TerrainKit.add_ramp(self, Vector3(0.0, 2.8, -91.8), Vector3(0.0, 3.4, -94.6), 5.6, 0.6, _mat_wood)

	# North Terrace Arena (Y = 3.4, Z -94.5..-106)
	TerrainKit.add_block(self, Vector3(0.0, 2.4, -100.2), Vector3(24.0, 2.0, 12.0), _mat_moss)
	TerrainKit.add_ruin_pillar(self, Vector3(-6.2, 3.4, -99.5), 3.4, _mat_flagstone, true, true)
	TerrainKit.add_ruin_pillar(self, Vector3(6.2, 3.4, -99.5), 3.4, _mat_flagstone, true, false)

	TerrainKit.add_block(self, Vector3(-9.2, 4.9, -105.5), Vector3(6.8, 3.0, 1.4), _mat_cliff)
	TerrainKit.add_block(self, Vector3(9.2, 4.9, -105.5), Vector3(6.8, 3.0, 1.4), _mat_cliff, false, true)
	_gate3 = TerrainKit.add_energy_gate(self, Vector3(0.0, 3.4, -105.5), 11.5, Color(0.92, 0.78, 0.25), _mat_flagstone)


# ---------------------------------------------------------------------------
# Zone 4: Auracite Mineworks & Captain Varkas (Z: -106 to -152, Y = +4.2)
# ---------------------------------------------------------------------------
func _build_zone4_auracite_mineworks() -> void:
	TerrainKit.add_ramp(self, Vector3(0.0, 3.4, -106.0), Vector3(0.0, 4.2, -114.0), 10.5, 1.1, _mat_slate, _mat_wood)

	TerrainKit.add_block(self, Vector3(0.0, 3.2, -133.0), Vector3(30.0, 2.0, 38.0), _mat_slate)
	TerrainKit.add_cliff_wall(self, Vector3(-17.4, 7.6, -133.0), Vector3(5.2, 10.0, 38.0), _mat_cliff, 0.0, 3)
	TerrainKit.add_block(self, Vector3(15.6, 4.65, -133.0), Vector3(1.6, 1.3, 38.0), _mat_cliff)

	# Dual Mine Tracks, Carts, Occludable Mine Pillars, Twin Glowing Crystal Clusters (#3 & #4)
	TerrainKit.add_mine_track(self, -116.0, -149.0, -5.0, 4.2, _mat_wood)
	TerrainKit.add_mine_track(self, -116.0, -149.0, 5.0, 4.2, _mat_wood)
	TerrainKit.add_supply_cart(self, Vector3(-5.0, 4.2, -124.0), 0.12, _mat_wood, _mat_slate)
	TerrainKit.add_supply_cart(self, Vector3(5.0, 4.2, -139.0), -0.18, _mat_wood, _mat_slate)

	for px in [-8.5, 8.5]:
		for pz in [-124.0, -140.0]:
			TerrainKit.add_ruin_pillar(self, Vector3(px, 4.2, pz), 4.0, _mat_flagstone, true, false)

	TerrainKit.add_crystal_cluster(self, Vector3(-12.0, 4.2, -132.0), Color(0.95, 0.70, 0.20), 1.45, true)  # Light #3
	TerrainKit.add_crystal_cluster(self, Vector3(12.0, 4.2, -132.0), Color(0.28, 0.86, 0.96), 1.45, true)  # Light #4
	TerrainKit.add_boulder(self, Vector3(-13.4, 4.2, -121.0), 2.4, 0, 0.2)
	TerrainKit.add_boulder(self, Vector3(-13.2, 4.2, -143.5), 2.6, 1, -0.6)
	TerrainKit.add_rubble(self, Vector3(11.2, 4.2, -123.0), 0.5, true)

	TerrainKit.add_block(self, Vector3(-10.6, 5.7, -151.2), Vector3(9.6, 3.0, 1.4), _mat_cliff)
	TerrainKit.add_block(self, Vector3(10.6, 5.7, -151.2), Vector3(9.6, 3.0, 1.4), _mat_cliff, false, true)
	_gate4 = TerrainKit.add_energy_gate(self, Vector3(0.0, 4.2, -151.2), 11.5, Color(0.94, 0.30, 0.24), _mat_flagstone)


# ---------------------------------------------------------------------------
# Zone 5: Obsidian Descent & Field Rest Brazier (Z: -152 to -174, Y: 4.2 -> -1.2)
# ---------------------------------------------------------------------------
func _build_zone5_obsidian_descent() -> void:
	# First descent ramp Y 4.2 -> 1.5
	TerrainKit.add_ramp(self, Vector3(0.0, 4.2, -152.0), Vector3(0.0, 1.5, -160.5), 9.5, 1.1, _mat_flagstone, _mat_obsidian)
	# Overlook Landing (Y = 1.5)
	TerrainKit.add_block(self, Vector3(0.0, 0.5, -163.5), Vector3(14.0, 2.0, 6.5), _mat_flagstone)
	TerrainKit.add_ruin_pillar(self, Vector3(-5.2, 1.5, -163.5), 3.2, _mat_flagstone, true, true)
	TerrainKit.add_ruin_pillar(self, Vector3(5.2, 1.5, -163.5), 3.2, _mat_flagstone, true, false)

	# Glowing Field Rest Brazier (#5 Light)
	TerrainKit.add_brazier(self, Vector3(0.0, 1.5, -163.5), _mat_obsidian, Color(1.0, 0.62, 0.20), true)
	var rest := RestBrazierInteractable.new()
	rest.position = Vector3(0.0, 1.5, -163.5)
	var rcol := CollisionShape3D.new()
	var rsph := SphereShape3D.new()
	rsph.radius = 2.6
	rcol.shape = rsph
	rest.add_child(rcol)
	rest.on_rest = func() -> void:
		if player != null:
			player.hp = player.max_hp
			player.conduit_heat = 0.0
			player.overload_timer = 0.0
			player.stats_changed.emit()
		GameState.refill_quick_items()
		chest_opened.emit("FIELD BRAZIER: HP & Quick Items Restored Before the Sunken Basin!")
	add_child(rest)

	# Second descent ramp Y 1.5 -> -1.2 into Sunken Obsidian Basin
	TerrainKit.add_ramp(self, Vector3(0.0, 1.5, -166.5), Vector3(0.0, -1.2, -174.5), 9.5, 1.1, _mat_obsidian, _mat_flagstone)


# ---------------------------------------------------------------------------
# Zone 6: Sunken Obsidian Basin — Ridge-Stalker Boss Arena (Z: -174..-206, Y = -1.2)
# ---------------------------------------------------------------------------
func _build_zone6_boss_basin() -> void:
	# Circular-octagonal Obsidian Basin floor
	TerrainKit.add_block(self, Vector3(0.0, -2.2, -190.0), Vector3(36.0, 2.0, 32.0), _mat_obsidian)

	# Rim Quarry Cliffs framing north & west of the crater; low obsidian parapet on East
	TerrainKit.add_cliff_wall(self, Vector3(0.0, 3.2, -207.8), Vector3(38.0, 11.0, 5.0), _mat_cliff, 0.0, 3)
	TerrainKit.add_cliff_wall(self, Vector3(-19.5, 2.8, -190.0), Vector3(4.8, 10.0, 34.0), _mat_cliff, 0.0, 3)
	TerrainKit.add_block(self, Vector3(18.6, -0.75, -190.0), Vector3(1.6, 1.3, 33.0), _mat_obsidian)

	# Violet Blight Crystal Monolith behind Boss Spawn (Light #6) & Obsidian Rim Boulders
	TerrainKit.add_crystal_cluster(self, Vector3(0.0, -1.2, -203.2), Color(0.68, 0.24, 0.96), 1.85, true)
	TerrainKit.add_boulder(self, Vector3(-13.0, -1.2, -203.0), 2.8, 0, 0.4)
	TerrainKit.add_boulder(self, Vector3(13.0, -1.2, -203.0), 2.7, 1, -0.5)
	TerrainKit.add_rubble(self, Vector3(-12.5, -1.2, -180.5), 0.8, true)

	# 2 Wall-Bounceable Flanking Cliff Terraces for Boss Cliff Leap + player elevation dodge (Y = +1.4)
	for sx in [-1.0, 1.0]:
		var tx := float(sx) * 13.8
		TerrainKit.add_block(self, Vector3(tx, 0.1, -190.0), Vector3(5.6, 2.6, 11.5), _mat_rune, true, float(sx) > 0.0)

	# 2 Occludable South Ruin Pillars
	TerrainKit.add_ruin_pillar(self, Vector3(-9.5, -1.2, -178.5), 4.2, _mat_flagstone, true, false)
	TerrainKit.add_ruin_pillar(self, Vector3(9.5, -1.2, -178.5), 4.2, _mat_flagstone, true, false)

	# 4 Destructible Cover Blocks (Boss Phase 2 shatters!)
	var cover_pos: Array[Vector3] = [
		Vector3(-5.2, -0.35, -184.0),
		Vector3(5.2, -0.35, -184.0),
		Vector3(-5.2, -0.35, -195.5),
		Vector3(5.2, -0.35, -195.5),
	]
	for p in cover_pos:
		var blk := TerrainKit.add_block(self, p, Vector3(1.6, 1.7, 1.6), _mat_flagstone, false, true)
		_cover_blocks.append(blk)


# ---------------------------------------------------------------------------
# Encounters, Progression Gates & Fall Rescue
# ---------------------------------------------------------------------------
func _physics_process(_delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return

	var pz := player.global_position.z

	# Update safe respawn anchor while grounded on stable decks
	if player.is_on_floor() and player.global_position.y > -2.5:
		if pz > -26.0:
			_last_safe_pos = Vector3(0.0, 0.25, 4.0)
		elif pz > -66.0:
			_last_safe_pos = Vector3(0.0, 2.1, -39.0)
		elif pz > -104.0 and pz < -70.0 and player.global_position.y >= 1.6:
			_last_safe_pos = Vector3(0.0, 2.1, -72.0)
		elif pz > -150.0:
			_last_safe_pos = Vector3(0.0, 4.45, -118.0)
		elif pz > -172.0:
			_last_safe_pos = Vector3(0.0, 1.8, -163.5)

	# Fall rescue if tumbling into chasm void
	if player.global_position.y < -5.5:
		player.global_position = _last_safe_pos
		player.velocity = Vector3.ZERO
		player.take_damage(10.0, Vector3.ZERO)
		chest_opened.emit("Fell from cliff ledge! Returned to nearby footing.")

	# Zone proximity encounter triggers (deepest -Z first)
	if not _boss_started and pz < -173.5:
		start_boss_encounter()
	elif not _zone4_started and pz < -113.5:
		start_zone4_encounter()
	elif not _zone3_started and pz < -88.5:
		_start_zone3_encounter()
	elif not _zone2_started and pz < -34.5:
		_start_zone2_encounter()


func _spawn_foe(kind: QuarryFoe.FoeKind, pos: Vector3) -> void:
	var f := QuarryFoe.new()
	f.foe_kind = kind
	f.target_player = player
	f.position = pos
	f.died.connect(_on_encounter_foe_died)
	_enemy_container.add_child(f)
	_active_enemies.append(f)
	enemy_spawned.emit(f)


func _spawn_zone1_ambush() -> void:
	_encounter_stage = 1
	_active_enemies.clear()
	_spawn_foe(QuarryFoe.FoeKind.SCAVENGER, Vector3(-4.5, 0.0, -7.5))
	_spawn_foe(QuarryFoe.FoeKind.SCAVENGER, Vector3(4.5, 0.0, -8.5))
	_spawn_foe(QuarryFoe.FoeKind.QUARRY_HOUND, Vector3(-2.5, 0.0, -12.5))
	_spawn_foe(QuarryFoe.FoeKind.QUARRY_HOUND, Vector3(2.8, 0.0, -13.0))
	_spawn_foe(QuarryFoe.FoeKind.SCAVENGER, Vector3(0.0, 0.0, -18.0))
	_spawn_foe(QuarryFoe.FoeKind.CROSSBOWMAN, Vector3(4.8, 0.0, -21.0))


func _start_zone2_encounter() -> void:
	if _zone2_started:
		return
	_zone2_started = true
	_encounter_stage = 2
	_active_enemies.clear()
	_spawn_foe(QuarryFoe.FoeKind.SCAVENGER, Vector3(-5.0, 1.8, -44.0))
	_spawn_foe(QuarryFoe.FoeKind.SCAVENGER, Vector3(5.0, 1.8, -45.0))
	_spawn_foe(QuarryFoe.FoeKind.QUARRY_HOUND, Vector3(-8.5, 1.8, -50.0))
	_spawn_foe(QuarryFoe.FoeKind.QUARRY_HOUND, Vector3(8.5, 1.8, -51.0))
	_spawn_foe(QuarryFoe.FoeKind.CROSSBOWMAN, Vector3(0.0, 1.8, -57.5))
	objective_updated.emit("Zone 2 — Excavation Yards: Defeat Scavenger Raiders (Wave 1/2)")


func _spawn_zone2_wave_b() -> void:
	_encounter_stage = 3
	_active_enemies.clear()
	_spawn_foe(QuarryFoe.FoeKind.BRUISER, Vector3(0.0, 1.8, -58.0))
	_spawn_foe(QuarryFoe.FoeKind.SCAVENGER, Vector3(-6.2, 1.8, -55.0))
	_spawn_foe(QuarryFoe.FoeKind.SCAVENGER, Vector3(6.2, 1.8, -55.0))
	_spawn_foe(QuarryFoe.FoeKind.CROSSBOWMAN, Vector3(-4.5, 1.8, -62.0))
	_spawn_foe(QuarryFoe.FoeKind.CROSSBOWMAN, Vector3(4.5, 1.8, -62.0))
	objective_updated.emit("Zone 2 — Heavy Quarry Bruiser & Arbalests Incoming! (Wave 2/2)")


func _start_zone3_encounter() -> void:
	if _zone3_started:
		return
	_zone3_started = true
	_encounter_stage = 4
	_active_enemies.clear()
	_spawn_foe(QuarryFoe.FoeKind.QUARRY_HOUND, Vector3(-3.5, 3.4, -96.5))
	_spawn_foe(QuarryFoe.FoeKind.QUARRY_HOUND, Vector3(3.5, 3.4, -96.5))
	_spawn_foe(QuarryFoe.FoeKind.SCAVENGER, Vector3(-6.5, 3.4, -100.5))
	_spawn_foe(QuarryFoe.FoeKind.SCAVENGER, Vector3(6.5, 3.4, -100.5))
	_spawn_foe(QuarryFoe.FoeKind.CROSSBOWMAN, Vector3(-4.0, 3.4, -103.0))
	_spawn_foe(QuarryFoe.FoeKind.CROSSBOWMAN, Vector3(4.0, 3.4, -103.0))
	objective_updated.emit("Zone 3 — North Terrace: Break the Arbalest Overwatch (6 foes)")


func start_zone4_encounter() -> void:
	if _zone4_started:
		return
	_zone2_started = true
	_zone3_started = true
	_zone4_started = true
	_encounter_stage = 5
	_active_enemies.clear()
	_spawn_foe(QuarryFoe.FoeKind.CAPTAIN, Vector3(0.0, 4.2, -135.5))
	_spawn_foe(QuarryFoe.FoeKind.BRUISER, Vector3(-5.2, 4.2, -132.0))
	_spawn_foe(QuarryFoe.FoeKind.BRUISER, Vector3(5.2, 4.2, -132.0))
	_spawn_foe(QuarryFoe.FoeKind.QUARRY_HOUND, Vector3(-8.5, 4.2, -126.0))
	_spawn_foe(QuarryFoe.FoeKind.QUARRY_HOUND, Vector3(8.5, 4.2, -126.0))
	_spawn_foe(QuarryFoe.FoeKind.QUARRY_HOUND, Vector3(0.0, 4.2, -127.0))
	_spawn_foe(QuarryFoe.FoeKind.CROSSBOWMAN, Vector3(-6.8, 4.2, -143.0))
	_spawn_foe(QuarryFoe.FoeKind.CROSSBOWMAN, Vector3(6.8, 4.2, -143.0))
	chest_opened.emit("AMBUSH: SCAVENGER CAPTAIN VARKAS & MINE CREW!")
	objective_updated.emit("Zone 4 — Auracite Mineworks: Defeat Captain Varkas & His Crew")


func _on_encounter_foe_died(e: EnemyBase, pos: Vector3, c: int, s: int) -> void:
	_active_enemies.erase(e)
	GameState.coins += c
	GameState.auracite_shards += s
	_spawn_coin_burst(pos)

	if not _active_enemies.is_empty():
		return

	match _encounter_stage:
		1:
			_open_gate(_gate1)
			objective_updated.emit("Road Cleared! Ascend North Ramp to Zone 2: Excavation Yards")
		2:
			_spawn_zone2_wave_b()
		3:
			_open_gate(_gate2)
			objective_updated.emit("Excavation Yards Cleared! Cross Zone 3: Broken Terraces Chasm")
		4:
			_open_gate(_gate3)
			objective_updated.emit("Terraces Cleared! Ascend into Zone 4: Auracite Mineworks")
		5:
			_open_gate(_gate4)
			objective_updated.emit("Captain Varkas Defeated! Descend to Rest Brazier & Sunken Basin")


func _open_gate(gate: Node3D) -> void:
	if gate != null and is_instance_valid(gate) and gate.has_node("Barrier"):
		gate.get_node("Barrier").queue_free()


func start_boss_encounter() -> void:
	if _boss_started:
		return
	_zone2_started = true
	_zone3_started = true
	_zone4_started = true
	_boss_started = true
	_encounter_stage = 6

	var boss := RidgeStalkerBoss.new()
	var center := Vector3(0.0, -1.2, -190.0)
	var terraces: Array[Vector3] = [Vector3(-13.8, 1.4, -190.0), Vector3(13.8, 1.4, -190.0)]
	_enemy_container.add_child(boss)
	boss.setup_boss(Vector3(0.0, -1.2, -195.0), player, center, terraces)
	boss.cover_shatter_requested.connect(_shatter_cover_blocks)
	boss.died.connect(_on_boss_defeated)
	boss_spawned.emit(boss)
	objective_updated.emit("Zone 6 — Slay the Blight-Scaled Ridge-Stalker!")


func _shatter_cover_blocks() -> void:
	for blk in _cover_blocks:
		if is_instance_valid(blk):
			blk.queue_free()
	_cover_blocks.clear()


func _on_boss_defeated(_boss: EnemyBase, pos: Vector3, c: int, s: int) -> void:
	_boss_defeated = true
	_encounter_stage = 7
	GameState.coins += c
	GameState.auracite_shards += s
	_spawn_coin_burst(pos)
	objective_updated.emit("BOSS SLAIN — Approach the Auracite Extraction Beacon to Extract!")

	var beacon := ExtractionBeacon.new()
	beacon.position = Vector3(0.0, -1.2, -190.0)
	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 2.6
	col.shape = sph
	beacon.add_child(col)

	var col_mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.75
	cm.bottom_radius = 1.05
	cm.height = 4.5
	col_mi.mesh = cm
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.28, 0.92, 0.84, 0.65)
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.emission_enabled = true
	bmat.emission = Color(0.24, 0.96, 0.85)
	bmat.emission_energy_multiplier = 2.6
	col_mi.material_override = bmat
	col_mi.position = Vector3(0.0, 2.25, 0.0)
	beacon.add_child(col_mi)

	beacon.on_extract = func() -> void:
		extraction_requested.emit()
	add_child(beacon)


func _spawn_chest(pos: Vector3, prompt: String, callback: Callable, gold := false) -> void:
	var chest := ChestInteractable.new()
	chest.position = pos
	chest.prompt_label = prompt
	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 2.2
	col.shape = sph
	chest.add_child(col)

	var mod := TerrainKit.add_chest_model(chest, gold)
	if mod == null:
		var body := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.15, 0.78, 0.82)
		body.mesh = bm
		var cmat := StandardMaterial3D.new()
		cmat.albedo_color = Color(0.86, 0.66, 0.22)
		cmat.metallic = 0.55
		cmat.roughness = 0.35
		body.material_override = cmat
		body.position = Vector3(0.0, 0.39, 0.0)
		chest.add_child(body)

	chest.on_open = callback
	add_child(chest)


func _spawn_coin_burst(pos: Vector3) -> void:
	var orb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.25
	orb.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.84, 0.22)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.84, 0.22)
	mat.emission_energy_multiplier = 2.4
	orb.material_override = mat
	add_child(orb)
	orb.global_position = pos + Vector3(0.0, 0.6, 0.0)
	var tw := orb.create_tween()
	tw.tween_property(orb, "global_position:y", pos.y + 1.8, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(orb.queue_free)
