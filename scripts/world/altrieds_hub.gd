extends Node3D
class_name AltriedsHub

## Sunlit Altrieds concrete mountain-terrace ring hub (Year 0043 3A) under
## Faelnor's huge silver-gray moon, featuring walkable NPC/Board stations.

signal station_activated(station_id: String)

var player: ArtificerController = null


class HubStation extends Area3D:
	var station_id := ""
	var prompt_label := ""
	var callback: Callable

	func _ready() -> void:
		collision_layer = 0
		collision_mask = 2  # Player
		monitoring = true
		body_entered.connect(_on_enter)
		body_exited.connect(_on_exit)

	func _on_enter(body: Node3D) -> void:
		if body is ArtificerController:
			(body as ArtificerController).set_nearby_interactable(self, prompt_label)

	func _on_exit(body: Node3D) -> void:
		if body is ArtificerController:
			(body as ArtificerController).set_nearby_interactable(null, "")

	func interact(_player: ArtificerController) -> void:
		if callback.is_valid():
			callback.call(station_id)


func build_hub(player_ref: ArtificerController) -> void:
	player = player_ref
	_setup_sky_and_moon()
	_build_terrace_platform()
	_build_stations()


func _setup_sky_and_moon() -> void:
	var sky := Sky.new()
	var hdri_path := "res://assets/textures/hdri/altrieds_sky.hdr"
	if ResourceLoader.exists(hdri_path):
		var pan := PanoramaSkyMaterial.new()
		pan.panorama = load(hdri_path)
		pan.energy_multiplier = 0.95
		sky.sky_material = pan
	else:
		var sky_mat := ProceduralSkyMaterial.new()
		sky_mat.sky_top_color = Color(0.20, 0.35, 0.58)
		sky_mat.sky_horizon_color = Color(0.58, 0.70, 0.84)
		sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.50
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_hdr_threshold = 1.35
	env.glow_intensity = 0.38

	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.94, 0.85)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-46.0, 32.0, 0.0)
	add_child(sun)

	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.68, 0.82, 1.0)
	rim.light_energy = 0.35
	rim.shadow_enabled = false
	rim.rotation_degrees = Vector3(-32.0, -142.0, 0.0)
	add_child(rim)

	# Faelnor's huge silver-gray moon (~5x Earth's moon) visible in upper sky
	var moon := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 7.5
	sph.height = 15.0
	moon.mesh = sph
	var mmat := StandardMaterial3D.new()
	mmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mmat.albedo_color = Color(0.84, 0.86, 0.90)
	moon.material_override = mmat
	moon.position = Vector3(-38.0, 28.0, -48.0)
	moon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(moon)


func _build_terrace_platform() -> void:
	var concrete_mat := TerrainKit.make_pbr_mat("flagstone", 0.24, Color(0.95, 0.94, 0.90))
	var border_mat := TerrainKit.make_pbr_mat("slate_ground", 0.22, Color(0.86, 0.88, 0.92))
	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.58, 0.46, 0.24)
	trim_mat.metallic = 0.30
	trim_mat.roughness = 0.68

	var mountain_mat := TerrainKit.make_pbr_mat("cliff_rock", 0.18, Color(0.92, 0.88, 0.86))
	var wood_mat := TerrainKit.make_pbr_mat("timber_wood", 0.35, Color(0.95, 0.90, 0.84))

	# Main flagstone terrace platform
	var body := StaticBody3D.new()
	body.collision_layer = 1
	add_child(body)

	var col := CollisionShape3D.new()
	var cyl_sh := CylinderShape3D.new()
	cyl_sh.radius = 15.5
	cyl_sh.height = 2.0
	col.shape = cyl_sh
	col.position = Vector3(0.0, -1.0, 0.0)
	body.add_child(col)

	var floor_mi := MeshInstance3D.new()
	var fmesh := CylinderMesh.new()
	fmesh.top_radius = 15.5
	fmesh.bottom_radius = 14.5
	fmesh.height = 1.6
	fmesh.radial_segments = 48
	floor_mi.mesh = fmesh
	floor_mi.material_override = concrete_mat
	floor_mi.position = Vector3(0.0, -0.8, 0.0)
	body.add_child(floor_mi)

	# Outer stone coping ring
	var ring_mi := MeshInstance3D.new()
	var rmesh := CylinderMesh.new()
	rmesh.top_radius = 15.85
	rmesh.bottom_radius = 15.65
	rmesh.height = 0.24
	rmesh.radial_segments = 48
	ring_mi.mesh = rmesh
	ring_mi.material_override = border_mat
	ring_mi.position = Vector3(0.0, -0.06, 0.0)
	body.add_child(ring_mi)

	# Central golden auracite workshop inlay
	var inlay := MeshInstance3D.new()
	var imesh := CylinderMesh.new()
	imesh.top_radius = 3.6
	imesh.bottom_radius = 3.6
	imesh.height = 0.04
	inlay.mesh = imesh
	inlay.material_override = trim_mat
	inlay.position = Vector3(0.0, 0.01, 0.0)
	body.add_child(inlay)

	# Stratified mountain cliffs & scanned Poly Haven boulders rising along north edge
	TerrainKit.add_cliff_wall(self, Vector3(0.0, 5.5, -18.5), Vector3(32.0, 12.0, 7.0), mountain_mat, 0.0, 3)
	TerrainKit.add_cliff_wall(self, Vector3(-13.5, 4.2, -13.0), Vector3(11.0, 9.0, 6.0), mountain_mat, 0.45, 2)
	TerrainKit.add_cliff_wall(self, Vector3(13.5, 4.2, -13.0), Vector3(11.0, 9.0, 6.0), mountain_mat, -0.45, 2)
	TerrainKit.add_boulder(self, Vector3(-9.5, 0.0, -12.6), 2.1, 0, 0.6)
	TerrainKit.add_boulder(self, Vector3(9.5, 0.0, -12.6), 2.3, 1, -0.8)
	TerrainKit.add_boulder(self, Vector3(-5.2, 0.0, -14.2), 1.8, 1, 1.2)
	TerrainKit.add_boulder(self, Vector3(5.2, 0.0, -14.2), 1.9, 0, -1.1)

	# Warm guildhouse lantern posts framing northern edge
	TerrainKit.add_lantern_post(self, Vector3(-3.8, 0.0, -11.4), wood_mat, Color(1.0, 0.78, 0.36), true)
	TerrainKit.add_lantern_post(self, Vector3(3.8, 0.0, -11.4), wood_mat, Color(1.0, 0.78, 0.36), true)

	# Boundary walls around platform rim (some occludable front pillars)
	for i in 16:
		var ang := TAU * float(i) / 16.0
		var p := Vector3(cos(ang) * 14.8, 0.0, sin(ang) * 14.8)
		var post_h := 2.7 if (i % 2 == 0) else 1.2
		TerrainKit.add_ruin_pillar(self, p, post_h, border_mat, p.z > 4.0 or p.x > 4.0, (i % 2 != 0))

		var wcol := CollisionShape3D.new()
		var wb := BoxShape3D.new()
		wb.size = Vector3(1.4, 3.0, 5.8)
		wcol.shape = wb
		wcol.position = Vector3(cos(ang) * 15.6, 1.5, sin(ang) * 15.6)
		wcol.rotation.y = -ang
		body.add_child(wcol)


func _build_stations() -> void:
	_add_station("guild", "Guild Board · Contract", Vector3(0.0, 0.0, -8.5), Color(0.95, 0.76, 0.28), "GUILD BOARD\nContract & Rank")
	_add_station("smith", "Smith Torin · Rig & Fusion", Vector3(-7.2, 0.0, -2.5), Color(1.0, 0.48, 0.16), "SMITH TORIN\n10-Socket Rig & Upgrade")
	_add_station("merchant", "Merchant Lira · Gear & Crystals", Vector3(7.2, 0.0, -2.5), Color(0.32, 0.84, 1.0), "MERCHANT LIRA\nBuy & Sell")
	_add_station("tavern", "Tavern Bram · Dice Wager", Vector3(6.8, 0.0, 6.2), Color(0.55, 0.92, 0.56), "BRAM'S DICE\nRank D Tavern Wager")
	_add_station("deploy", "Expedition Gate · Deploy to Quarry", Vector3(-6.8, 0.0, 6.2), Color(0.98, 0.82, 0.36), "EXPEDITION GATE\nDeploy to Quarry")


func _add_station(sid: String, prompt: String, pos: Vector3, accent: Color, caption: String) -> void:
	var st := HubStation.new()
	st.station_id = sid
	st.prompt_label = "Interact: " + prompt
	st.position = pos
	st.callback = func(id: String) -> void: station_activated.emit(id)
	add_child(st)

	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 2.4
	col.shape = sph
	col.position = Vector3(0.0, 1.0, 0.0)
	st.add_child(col)

	# KayKit station diorama set + NPCs facing hub center
	var to_center := Vector3(-pos.x, 0.0, -pos.z)
	var yaw := atan2(to_center.x, to_center.z) if to_center.length_squared() > 0.01 else 0.0
	TerrainKit.add_hub_station_set(st, sid, Vector3.ZERO, yaw)

	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = accent
	gmat.emission_enabled = true
	gmat.emission = accent
	gmat.emission_energy_multiplier = 2.0
	var beacon_ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.15
	tm.outer_radius = 1.32
	beacon_ring.mesh = tm
	beacon_ring.material_override = gmat
	beacon_ring.position = Vector3(0.0, 0.06, 0.0)
	beacon_ring.scale = Vector3(1.0, 0.25, 1.0)
	st.add_child(beacon_ring)

	var lbl := Label3D.new()
	lbl.text = caption
	lbl.position = Vector3(0.0, 2.55, 0.0)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 36
	lbl.modulate = accent
	lbl.outline_size = 8
	st.add_child(lbl)
