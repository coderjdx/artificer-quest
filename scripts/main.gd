extends Node3D

## Root router for Faelnor: Artificer Quest.
## Switches cleanly between Altrieds Hub and the 3-Zone Quarry Expedition,
## connects Multi-Touch + Gamepad + KB/M UI, and provides `--capture-screenshots`.

enum Mode { HUB, EXPEDITION }

var current_mode: Mode = Mode.HUB

var _world_container: Node3D
var _camera_rig: IsometricCamera
var _player: ArtificerController
var _proj_container: Node3D
var _hub_node: AltriedsHub
var _expedition_node: QuarryExpedition
var _combat_hud: CombatHUD
var _hub_ui: HubUI
var _sfx: SfxManager
var _paused := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

	_world_container = Node3D.new()
	_world_container.name = "World"
	_world_container.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_world_container)

	_proj_container = Node3D.new()
	_proj_container.name = "Projectiles"
	_world_container.add_child(_proj_container)

	_camera_rig = IsometricCamera.new()
	_camera_rig.name = "IsometricCamera"
	_world_container.add_child(_camera_rig)

	_player = ArtificerController.new()
	_player.name = "Elunala"
	_player.kit = ElunalaKit.create()
	_player.camera_rig = _camera_rig
	_player.projectile_container = _proj_container
	_world_container.add_child(_player)

	_camera_rig.target = _player

	_sfx = SfxManager.new()
	add_child(_sfx)

	_combat_hud = CombatHUD.new()
	add_child(_combat_hud)
	_combat_hud.set_camera(_camera_rig.camera)
	_combat_hud.touch_controls.player = _player

	_hub_ui = HubUI.new()
	add_child(_hub_ui)

	_connect_signals()
	_enter_hub()

	if "--capture-screenshots" in OS.get_cmdline_user_args():
		call_deferred("_run_screenshot_capture")


func _connect_signals() -> void:
	_player.stats_changed.connect(func() -> void: _combat_hud.update_player_stats(_player))
	_player.sfx_requested.connect(_sfx.play_sfx)
	_player.damage_dealt.connect(func(amt: float, elem: String, crit: bool, pos: Vector3) -> void:
		_combat_hud.spawn_damage_number(pos, amt, elem, crit)
	)
	_player.callout_requested.connect(func(txt: String, col: Color, pos: Vector3) -> void:
		_combat_hud.spawn_callout(pos, txt, col)
	)
	_player.interact_prompt_changed.connect(_combat_hud.touch_controls.set_interact_prompt)
	_player.died.connect(func() -> void:
		get_tree().paused = true
		_combat_hud.show_end_screen(false)
	)

	_hub_ui.closed.connect(func() -> void:
		_player.input_locked = false
		_player.refresh_from_game_state(false)
	)
	_hub_ui.deploy_requested.connect(_enter_expedition)
	_hub_ui.sfx_requested.connect(_sfx.play_sfx)

	_combat_hud.pause_toggled.connect(_toggle_pause)
	_combat_hud.quick_item_requested.connect(func(dir_key: String) -> void:
		_player.use_quick_item(dir_key)
	)
	_combat_hud.return_to_hub_requested.connect(func() -> void:
		_paused = false
		get_tree().paused = false
		_combat_hud.show_pause(false)
		_combat_hud.hide_end_screen()
		_enter_hub()
	)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and current_mode == Mode.EXPEDITION and not _hub_ui.visible:
		_toggle_pause()


func _toggle_pause() -> void:
	_paused = not _paused
	get_tree().paused = _paused
	_combat_hud.show_pause(_paused)


func _clear_zone_nodes() -> void:
	for c in _proj_container.get_children():
		c.queue_free()
	if is_instance_valid(_hub_node):
		_hub_node.queue_free()
		_hub_node = null
	if is_instance_valid(_expedition_node):
		_expedition_node.queue_free()
		_expedition_node = null
	for c in _world_container.get_children():
		if c != _proj_container and c != _camera_rig and c != _player:
			c.queue_free()


func _enter_hub() -> void:
	current_mode = Mode.HUB
	_clear_zone_nodes()
	_player.combat_enabled = false
	_player.touch_lock_on = false
	_player.locked_target = null
	_player.input_locked = false
	_player.global_position = Vector3(0.0, 0.2, 2.5)
	_player.velocity = Vector3.ZERO
	_player.refresh_from_game_state(true)
	_camera_rig.snap_to_target()

	_hub_node = AltriedsHub.new()
	_hub_node.station_activated.connect(_on_hub_station)
	_world_container.add_child(_hub_node)
	_hub_node.build_hub(_player)

	_combat_hud.set_hud_mode(false)
	_combat_hud.update_objective("Altrieds Hub (Year 0043 3A) — Visit Guild Board, Torin, Lira, or Deploy Gate")
	_combat_hud.show_banner("ALTRIEDS — MOUNT AURACITE TERRACE", 2.4)


func _on_hub_station(sid: String) -> void:
	if sid == "deploy":
		_enter_expedition()
		return
	_player.input_locked = true
	var tab_map := {"guild": 0, "smith": 2, "merchant": 3, "tavern": 4}
	_hub_ui.open_tab(tab_map.get(sid, 0))


func _enter_expedition() -> void:
	current_mode = Mode.EXPEDITION
	_clear_zone_nodes()
	_player.combat_enabled = true
	_player.touch_lock_on = false
	_player.locked_target = null
	_player.input_locked = false
	GameState.refill_quick_items()
	_player.global_position = Vector3(0.0, 0.2, 5.5)
	_player.velocity = Vector3.ZERO
	_player.refresh_from_game_state(true)
	_camera_rig.snap_to_target()

	_expedition_node = QuarryExpedition.new()
	_expedition_node.objective_updated.connect(_combat_hud.update_objective)
	_expedition_node.chest_opened.connect(func(msg: String) -> void:
		_sfx.play_sfx("ultimate")
		_combat_hud.show_banner(msg, 3.0)
	)
	_expedition_node.enemy_spawned.connect(func(e: EnemyBase) -> void:
		e.melee_danger_active.connect(_combat_hud.touch_controls.set_melee_danger)
		e.damaged.connect(func(amt: float, elem: String, crit: bool, pos: Vector3) -> void:
			_combat_hud.spawn_damage_number(pos, amt, elem, crit)
		)
		e.combo_triggered.connect(func(txt: String, col: Color, pos: Vector3) -> void:
			_combat_hud.spawn_callout(pos, txt, col)
		)
	)
	_expedition_node.boss_spawned.connect(func(boss: RidgeStalkerBoss) -> void:
		boss.melee_danger_active.connect(_combat_hud.touch_controls.set_melee_danger)
		boss.boss_stats_updated.connect(_combat_hud.update_boss)
		boss.phase_changed.connect(func(_ph: int, msg: String) -> void:
			_combat_hud.show_banner(msg, 3.2)
		)
		boss.shockwave_spawned.connect(func(_o: Vector3, _r: float) -> void:
			_camera_rig.add_trauma(0.45)
			_sfx.play_sfx("stone")
		)
		boss.damaged.connect(func(amt: float, elem: String, crit: bool, pos: Vector3) -> void:
			_combat_hud.spawn_damage_number(pos, amt, elem, crit)
		)
		boss.died.connect(func(_b: EnemyBase, _p: Vector3, _c: int, _s: int) -> void:
			_combat_hud.hide_boss()
			_combat_hud.show_banner("BLIGHT-SCALED RIDGE-STALKER DEFEATED!", 3.6)
		)
	)
	_expedition_node.extraction_requested.connect(func() -> void:
		GameState.boss_defeated = true
		get_tree().paused = true
		_combat_hud.show_end_screen(true)
	)
	_world_container.add_child(_expedition_node)
	_expedition_node.build_expedition(_player)

	_combat_hud.set_hud_mode(true)
	_combat_hud.show_banner("CONTRACT: THE QUARRY RIDGE-STALKER", 2.8)


# ---------------------------------------------------------------------------
# Automated Live GPU Verification Capture (--capture-screenshots)
# ---------------------------------------------------------------------------
func _run_screenshot_capture() -> void:
	var sdir := ProjectSettings.globalize_path("res://screenshots")
	DirAccess.make_dir_recursive_absolute(sdir)

	# 1. Altrieds Hub
	await get_tree().create_timer(0.65).timeout
	await get_tree().process_frame
	await get_tree().process_frame
	_save_shot(sdir + "/01_altrieds_hub.png")

	# 2. 10-Socket Auracite Rig UI
	_hub_ui.open_tab(1)
	await get_tree().create_timer(0.25).timeout
	await get_tree().process_frame
	await get_tree().process_frame
	_save_shot(sdir + "/02_auracite_rig_ui.png")
	_hub_ui.close_hub()

	# 3. Quarry Zone 1 Combat (Bow, Storm Arc, Touch + Controller HUD)
	_enter_expedition()
	_player.global_position = Vector3(0.0, 0.2, 0.5)
	_camera_rig.snap_to_target()
	await get_tree().create_timer(0.45).timeout
	_player.scripted_aim = Vector3(0.0, 0.0, -1.0)
	_player.fire_bow(true)
	await get_tree().create_timer(0.22).timeout
	_player.cast_glove_spell(1)  # Storm Arc
	await get_tree().create_timer(0.16).timeout
	await get_tree().process_frame
	await get_tree().process_frame
	_save_shot(sdir + "/03_quarry_zone1_combat.png")

	# Verify dedicated Dagger action, Hold-to-Lock-On, and D-Pad Quick Item
	var first_enemy: Node3D = null
	for child in _expedition_node.get_node("ExpeditionEnemies").get_children():
		if child is EnemyBase and (child as EnemyBase).hp > 0.0:
			first_enemy = child as Node3D
			break
	if first_enemy != null:
		_player.global_position = first_enemy.global_position + Vector3(0.0, 0.0, 2.2)
		_player.bow_cooldown = 0.0
		_player.dagger_cooldown = 0.0
		_player.touch_lock_on = true
		await get_tree().process_frame
		if _player.locked_target != null:
			print("LOCK_ON_OK")
		_player.touch_lock_on = false
		_player.trigger_dagger_action()
		if _player.dagger_cooldown > 0.0:
			_player.bow_cooldown = 0.0
			_player.trigger_dagger_action()
			if _player.bow_cooldown > 0.0:
				print("DAGGER_ACTION_OK")
	_player.hp = maxf(10.0, _player.hp - 40.0)
	if _player.use_quick_item("up"):
		print("QUICK_ITEM_OK")

	# Verify Keyboard I / O / P active skill bindings
	var has_i := false
	var has_o := false
	var has_p := false
	for ev in InputMap.action_get_events("spell_1"):
		if ev is InputEventKey and (ev as InputEventKey).keycode == KEY_I:
			has_i = true
	for ev in InputMap.action_get_events("spell_2"):
		if ev is InputEventKey and (ev as InputEventKey).keycode == KEY_O:
			has_o = true
	for ev in InputMap.action_get_events("spell_3"):
		if ev is InputEventKey and (ev as InputEventKey).keycode == KEY_P:
			has_p = true
	if has_i and has_o and has_p:
		print("IOP_KEYS_OK")

	# Verify Perfect Dodge (+1 Cell & 0 damage) and Perfect Counter (interrupt winding-up foe & halved cooldown)
	_player.ether_cells = 2.0
	_player.hp = 140.0
	_player._perfect_dodge_timer = 0.25
	_player.invuln_timer = 0.0
	_player.take_damage(24.0, Vector3.ZERO)
	if _player.hp == 140.0 and _player.ether_cells >= 2.9:
		print("PERFECT_DODGE_OK")

	var counter_target: EnemyBase = null
	for child in _expedition_node.get_node("ExpeditionEnemies").get_children():
		if child is EnemyBase and (child as EnemyBase).hp > 0.0:
			counter_target = child as EnemyBase
			break
	if counter_target != null:
		_player.global_position = counter_target.global_position + Vector3(0.0, 0.0, 2.2)
		counter_target.is_winding_up = true
		_player.dagger_cooldown = 0.0
		_player.trigger_dagger_defense()
		if not counter_target.is_winding_up and _player.dagger_cooldown <= 0.7:
			print("PERFECT_COUNTER_OK")

	# 11. Tactical Skills & Upgraded VFX Showcase (Stone Aegis, Verdure Sanctuary, Chain Lightning & Blaze Flare)
	_player.global_position = Vector3(0.0, 0.2, -10.5)
	_camera_rig.snap_to_target()
	_player.scripted_aim = Vector3(0.0, 0.0, -1.0)
	_player.ether_cells = 5.0
	_player.conduit_heat = 0.0
	_player.overload_timer = 0.0
	_player.spell_cooldowns = [0.0, 0.0, 0.0]
	var prev_g1: String = GameState.sockets["glove_1"]
	GameState.sockets["glove_1"] = "spell_stone_aegis"
	_player.cast_glove_spell(0)  # Stone Aegis Orbital Dome
	GameState.sockets["glove_1"] = prev_g1
	_player.ether_cells = 5.0
	_player.spell_cooldowns = [0.0, 0.0, 0.0]
	_player.cast_glove_spell(2)  # Verdure Mend Sanctuary Helix
	_player.ether_cells = 5.0
	_player.cast_glove_spell(1)  # Storm Arc 3D Chain Lightning
	await get_tree().create_timer(0.14).timeout
	await get_tree().process_frame
	await get_tree().process_frame
	_save_shot(sdir + "/11_tactical_skills_vfx.png")
	_player.shield_timer = 0.0
	_player._shield_charges = 0
	if _player._aegis_vfx != null and is_instance_valid(_player._aegis_vfx):
		_player._aegis_vfx.queue_free()
	_player._aegis_vfx = null
	_player._sanctuary_timer = 0.0

	# 4. Zone 3 Broken Terraces Chasm Traversal (Double Jump + Drop Shadow + Wall-Bounce Rune)
	_expedition_node._zone2_started = true
	_combat_hud.update_objective("Zone 3 — Broken Terraces: Cross the Chasm & Wall-Bounce Ledge")
	_player.scripted_aim = Vector3.ZERO
	_player.global_position = Vector3(0.0, 2.0, -75.2)
	_camera_rig.snap_to_target()
	_player.scripted_move = Vector3(0.0, 0.0, -1.0)
	_player.try_jump(Vector3(0.0, 0.0, -1.0))
	await get_tree().create_timer(0.26).timeout
	_player.try_jump(Vector3(0.0, 0.0, -1.0))
	await get_tree().create_timer(0.16).timeout
	await get_tree().process_frame
	await get_tree().process_frame
	_save_shot(sdir + "/04_zone2_traversal_doublejump.png")
	_player.scripted_move = Vector3.ZERO

	# 10. Zone 4 Auracite Mineworks & Captain Varkas Mini-Boss
	_player.global_position = Vector3(0.0, 4.4, -121.0)
	_camera_rig.snap_to_target()
	_expedition_node.start_zone4_encounter()
	await get_tree().create_timer(0.45).timeout
	_player.scripted_aim = Vector3(0.0, 0.0, -1.0)
	_player.fire_bow(true)
	await get_tree().create_timer(0.14).timeout
	await get_tree().process_frame
	await get_tree().process_frame
	_save_shot(sdir + "/10_zone4_mineworks_captain.png")

	# 5. Zone 6 Sunken Obsidian Basin Multi-Phase Boss Fight (Phase 2 Shockwave + Pillars)
	_player.global_position = Vector3(2.8, -0.9, -187.0)
	_camera_rig.snap_to_target()
	_expedition_node.start_boss_encounter()
	await get_tree().create_timer(0.20).timeout
	var boss: RidgeStalkerBoss = null
	for child in _expedition_node.get_node("ExpeditionEnemies").get_children():
		if child is RidgeStalkerBoss:
			boss = child as RidgeStalkerBoss
			break
	if boss != null:
		boss.take_damage(310.0, 40.0, Vector3.ZERO, "blaze", true)  # Trigger Phase 2!
		await get_tree().create_timer(0.52).timeout
		boss.global_position = Vector3(-1.2, -1.2, -189.5)
		boss.state = RidgeStalkerBoss.BossState.CHASE
		boss._emit_ground_shockwave(boss.global_position)
		_player.try_jump()
		await get_tree().create_timer(0.24).timeout
		await get_tree().process_frame
		await get_tree().process_frame
		_save_shot(sdir + "/05_boss_phase2_shockwave.png")

	# 6. Rank D Promotion + Risky Crystal Fusion Hub
	GameState.complete_quarry_contract()
	GameState.add_crystal("spell_ether_bolt", 2, 1)
	_enter_hub()
	await get_tree().create_timer(0.25).timeout
	_hub_ui.open_tab(2)
	await get_tree().create_timer(0.25).timeout
	await get_tree().process_frame
	await get_tree().process_frame
	_save_shot(sdir + "/06_rank_d_fusion_hub.png")
	_hub_ui.close_hub()

	# 7 & 8. Close-up Character Inspection: Archery Bow Draw & Dagger Slash
	_combat_hud.visible = false
	_player.combat_enabled = true
	_player.input_locked = false
	_player.global_position = Vector3(0.0, 0.2, 2.5)
	_player.velocity = Vector3.ZERO
	_player.scripted_aim = Vector3(0.38, 0.0, 0.92).normalized()
	_camera_rig.target = null
	_camera_rig.global_position = Vector3(1.85, 1.55, 5.15)
	_camera_rig.camera.look_at(_player.global_position + Vector3(0.22, 1.02, 0.28), Vector3.UP)

	_player.bow_cooldown = 9.0
	_player.touch_bow_charging = true
	await get_tree().create_timer(0.42).timeout
	await get_tree().process_frame
	await get_tree().process_frame
	_save_shot(sdir + "/07_elunala_closeup_bow.png")

	_player.touch_bow_charging = false
	_player.bow_cooldown = 0.0
	_player.dagger_cooldown = 0.0
	_player._perform_quick_dagger_slash()
	await get_tree().create_timer(0.14).timeout
	await get_tree().process_frame
	await get_tree().process_frame
	_save_shot(sdir + "/08_elunala_closeup_dagger.png")

	# 9. Close-up Athletic Running Gait Inspection (3/4 Side Profile to verify forward lean)
	_player.combat_enabled = false
	_player.scripted_aim = Vector3.ZERO
	_player.global_position = Vector3(-1.5, 0.05, 1.5)
	_player.velocity = Vector3.ZERO
	_player._dash_timer = 0.0
	_player._double_jump_flip_t = 0.0
	_player.scripted_move = Vector3(1.0, 0.0, 0.0)
	_player._combat_stance_timer = 0.0
	_player._dagger_anim_timer = 0.0
	_player._recoil_timer = 0.0
	await get_tree().create_timer(0.45).timeout
	_camera_rig.global_position = _player.global_position + Vector3(-1.15, 1.15, 2.55)
	_camera_rig.camera.look_at(_player.global_position + Vector3(0.0, 0.88, 0.0), Vector3.UP)
	await get_tree().process_frame
	await get_tree().process_frame
	_save_shot(sdir + "/09_elunala_closeup_run.png")
	_player.scripted_move = Vector3.ZERO

	print("ARTIFICER_SCREENSHOTS_OK")
	get_tree().quit()


func _save_shot(path: String) -> void:
	get_viewport().get_texture().get_image().save_png(path)
	print("Saved screenshot: ", path)
