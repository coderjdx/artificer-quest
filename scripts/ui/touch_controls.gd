extends Control
class_name TouchControls

## Landscape Android Multi-Touch Overlay + Adaptive Controller/Keyboard Glyphs.
## Supports independent multi-finger touch (Left Floating Virtual Joystick +
## Right Thumb Arc) AND desktop mouse testing, plus live Joypad/KB glyph switching.

signal input_mode_changed(mode_name: String)

var player: ArtificerController = null
var touch_visible := true
var input_mode := "TOUCH / PAD"  # Updates dynamically on Touch, Gamepad, or Keyboard

# Floating Virtual Joystick state (Left Thumb)
var _joy_finger := -1
var _joy_default_center := Vector2(142, 560)
var _joy_center := Vector2(142, 560)
var _joy_knob := Vector2.ZERO
var _joy_radius := 68.0

# Bow Aim-Drag / Charge button state (Right Thumb)
var _bow_finger := -1
var _bow_origin := Vector2.ZERO
var _bow_hold_time := 0.0

# Action buttons geometry (recomputed on viewport resize)
var _btn_rects: Dictionary = {}  # id -> {"center": Vector2, "radius": float, "title": String, "sub": String, "col": Color, "active": bool, "highlight": bool, "visible": bool}
var _btn_fingers: Dictionary = {}  # finger_idx -> btn_id
var _danger_pulse := 0.0
var _melee_danger := false
var _interact_available := false
var _interact_label := ""


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS
	_init_buttons()
	_layout_buttons()
	resized.connect(_layout_buttons)


func _init_buttons() -> void:
	var defs := [
		["bow", "BOW", "DRAG / HOLD", Color(0.95, 0.76, 0.28), 52.0],
		["jump", "JUMP", "2x / WALL", Color(0.55, 0.92, 0.72), 38.0],
		["dagger", "DAGGER", "DEFENSE", Color(0.38, 0.86, 1.0), 38.0],
		["boots", "BOOTS", "TRAVERSE", Color(0.86, 0.70, 0.36), 36.0],
		["spell_1", "SKILL 1", "1 CELL", Color(0.45, 0.84, 1.0), 34.0],
		["spell_2", "SKILL 2", "2 CELL", Color(0.32, 0.78, 1.0), 34.0],
		["spell_3", "SKILL 3", "2 CELL", Color(0.48, 0.92, 0.58), 34.0],
		["ultimate", "ULTIMATE", "RESONANCE", Color(1.0, 0.56, 0.16), 42.0],
		["lock", "LOCK ON", "TARGET", Color(1.0, 0.78, 0.26), 32.0],
		["interact", "INTERACT", "USE", Color(0.98, 0.84, 0.34), 40.0],
	]
	for d in defs:
		_btn_rects[d[0]] = {
			"center": Vector2.ZERO,
			"radius": d[4],
			"title": d[1],
			"sub": d[2],
			"col": d[3],
			"active": false,
			"highlight": false,
			"visible": (d[0] != "interact"),
		}


func _layout_buttons() -> void:
	var sz := get_viewport_rect().size
	if sz.x < 100.0:
		sz = Vector2(1280, 720)
	_joy_default_center = Vector2(138.0, sz.y - 148.0)
	if _joy_finger == -1:
		_joy_center = _joy_default_center

	# Left-Hand ZL Lock-On above Move Stick
	_btn_rects["lock"]["center"] = Vector2(88.0, sz.y - 266.0)

	# Right Thumb Arc around bottom-right corner
	var bow_c := Vector2(sz.x - 128.0, sz.y - 128.0)
	_btn_rects["bow"]["center"] = bow_c
	_btn_rects["jump"]["center"] = bow_c + Vector2(-124.0, 14.0)
	_btn_rects["dagger"]["center"] = bow_c + Vector2(-112.0, -88.0)
	_btn_rects["boots"]["center"] = bow_c + Vector2(-12.0, -124.0)
	_btn_rects["spell_1"]["center"] = bow_c + Vector2(-226.0, -20.0)
	_btn_rects["spell_2"]["center"] = bow_c + Vector2(-198.0, -118.0)
	_btn_rects["spell_3"]["center"] = bow_c + Vector2(-122.0, -190.0)
	# Center-Top of Arc: Weapon Ultimate
	_btn_rects["ultimate"]["center"] = bow_c + Vector2(-14.0, -222.0)
	# Context Interact sits cleanly above center
	_btn_rects["interact"]["center"] = Vector2(sz.x * 0.5, sz.y - 140.0)
	queue_redraw()


func set_melee_danger(on: bool) -> void:
	_melee_danger = on
	_btn_rects["dagger"]["highlight"] = on
	_apply_mode_glyphs()
	queue_redraw()


func set_interact_prompt(prompt: String, available: bool) -> void:
	_interact_available = available
	_interact_label = prompt
	_btn_rects["interact"]["visible"] = available
	queue_redraw()


func refresh_skill_labels() -> void:
	if player == null:
		return
	var combat := player.combat_enabled
	for k in ["bow", "dagger", "boots", "spell_1", "spell_2", "spell_3", "ultimate", "lock"]:
		_btn_rects[k]["visible"] = combat

	var ult := AuraciteDB.get_ultimate_info(GameState.sockets["bow_element"], GameState.sockets["bow_attack"])
	_btn_rects["ultimate"]["title"] = String(ult["name"]).to_upper().substr(0, 14)
	_btn_rects["ultimate"]["col"] = ult["color"]
	_btn_rects["ultimate"]["highlight"] = (player.ultimate_charge >= 100.0)
	_btn_rects["lock"]["highlight"] = (player.locked_target != null)

	var pad_tags: Array[String] = ["[R] ", "[L] ", "[ZR] "]
	var kb_tags: Array[String] = ["[I] ", "[O] ", "[P] "]
	for i in 3:
		var cid: String = GameState.sockets.get("glove_%d" % (i + 1), "")
		var info := AuraciteDB.get_crystal(cid)
		var btn_id := "spell_%d" % (i + 1)
		_btn_rects[btn_id]["title"] = String(info.get("name", "SPELL")).split(" ")[0].to_upper()
		var prefix: String = kb_tags[i] if input_mode == "KEYBOARD" else (pad_tags[i] if input_mode == "GAMEPAD" else "")
		if player.overload_timer > 0.0:
			_btn_rects[btn_id]["sub"] = prefix + "OVERLOAD"
		elif player.spell_cooldowns[i] > 0.0:
			_btn_rects[btn_id]["sub"] = prefix + ("%.1fs" % player.spell_cooldowns[i])
		else:
			_btn_rects[btn_id]["sub"] = prefix + ("%dC" % int(info.get("cells", 1)))
		_btn_rects[btn_id]["col"] = info.get("color", Color(0.4, 0.85, 1.0))

	_apply_mode_glyphs()
	queue_redraw()


func _apply_mode_glyphs() -> void:
	var locked := (player != null and player.locked_target != null)
	if input_mode == "GAMEPAD":
		_btn_rects["bow"]["sub"] = "[Y]"
		_btn_rects["dagger"]["sub"] = "COUNTER [X]" if _melee_danger else "[X]"
		_btn_rects["jump"]["sub"] = "[B]"
		_btn_rects["boots"]["sub"] = "[A]"
		_btn_rects["interact"]["sub"] = "[A]"
		_btn_rects["lock"]["sub"] = "LOCKED [ZL]" if locked else "[ZL]"
		_btn_rects["ultimate"]["sub"] = "READY [R+L]" if (player and player.ultimate_charge >= 100.0) else "%d%% [R+L]" % (int(player.ultimate_charge) if player else 0)
	elif input_mode == "KEYBOARD":
		_btn_rects["bow"]["sub"] = "[J]"
		_btn_rects["dagger"]["sub"] = "COUNTER [K]" if _melee_danger else "[K]"
		_btn_rects["jump"]["sub"] = "[SPACE]"
		_btn_rects["boots"]["sub"] = "[SHIFT / L]"
		_btn_rects["interact"]["sub"] = "[F]"
		_btn_rects["lock"]["sub"] = "LOCKED [TAB]" if locked else "[TAB / U]"
		_btn_rects["ultimate"]["sub"] = "READY [R]" if (player and player.ultimate_charge >= 100.0) else "%d%% [R]" % (int(player.ultimate_charge) if player else 0)
	else:
		_btn_rects["bow"]["sub"] = "DRAG / HOLD"
		_btn_rects["dagger"]["sub"] = "COUNTER!" if _melee_danger else "DEFENSE"
		_btn_rects["jump"]["sub"] = "2x / WALL"
		_btn_rects["boots"]["sub"] = "TRAVERSE"
		_btn_rects["interact"]["sub"] = "TAP"
		_btn_rects["lock"]["sub"] = "LOCKED" if locked else "TAP LOCK"
		_btn_rects["ultimate"]["sub"] = "READY!" if (player and player.ultimate_charge >= 100.0) else "%d%%" % (int(player.ultimate_charge) if player else 0)

	var pad_tags: Array[String] = ["[R] ", "[L] ", "[ZR] "]
	var kb_tags: Array[String] = ["[I] ", "[O] ", "[P] "]
	for i in 3:
		var btn_id := "spell_%d" % (i + 1)
		var cid: String = GameState.sockets.get("glove_%d" % (i + 1), "")
		var info := AuraciteDB.get_crystal(cid)
		var prefix: String = kb_tags[i] if input_mode == "KEYBOARD" else (pad_tags[i] if input_mode == "GAMEPAD" else "")
		if player != null and player.overload_timer > 0.0:
			_btn_rects[btn_id]["sub"] = prefix + "OVERLOAD"
		elif player != null and player.spell_cooldowns[i] > 0.0:
			_btn_rects[btn_id]["sub"] = prefix + ("%.1fs" % player.spell_cooldowns[i])
		else:
			_btn_rects[btn_id]["sub"] = prefix + ("%dC" % int(info.get("cells", 1)))


func _set_mode(m: String) -> void:
	if input_mode != m:
		input_mode = m
		_apply_mode_glyphs()
		input_mode_changed.emit(m)
		queue_redraw()


func _process(delta: float) -> void:
	if player != null:
		var locked_now := (player.locked_target != null)
		if bool(_btn_rects["lock"]["highlight"]) != locked_now:
			_btn_rects["lock"]["highlight"] = locked_now
			_apply_mode_glyphs()
			queue_redraw()
	if _melee_danger or (player != null and (player.ultimate_charge >= 100.0 or player.locked_target != null)):
		_danger_pulse += delta * 7.5
		queue_redraw()
	if _bow_finger != -1 and player != null:
		_bow_hold_time = player.charge_hold_time if player.is_charging_bow else (_bow_hold_time + delta)
		queue_redraw()


func _input(event: InputEvent) -> void:
	# Detect active input device automatically
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.25):
		_set_mode("GAMEPAD")
	elif event is InputEventScreenTouch or event is InputEventScreenDrag:
		_set_mode("TOUCH")
	elif event is InputEventKey:
		_set_mode("KEYBOARD")

	if not touch_visible or player == null or player.input_locked:
		return

	if event is InputEventScreenTouch:
		var ev := event as InputEventScreenTouch
		if ev.pressed:
			_handle_pointer_down(ev.index, ev.position)
		else:
			_handle_pointer_up(ev.index)
	elif event is InputEventScreenDrag:
		var evd := event as InputEventScreenDrag
		_handle_pointer_drag(evd.index, evd.position)


func _hit_test_any_button(pos: Vector2) -> String:
	for id in _btn_rects.keys():
		var b: Dictionary = _btn_rects[id]
		if not b["visible"]:
			continue
		if pos.distance_to(b["center"]) <= float(b["radius"]) * 1.15:
			return id
	return ""


func _handle_pointer_down(idx: int, pos: Vector2) -> void:
	var hit_btn := _hit_test_any_button(pos)
	if hit_btn != "":
		_btn_fingers[idx] = hit_btn
		_btn_rects[hit_btn]["active"] = true
		if hit_btn == "bow":
			_bow_finger = idx
			_bow_origin = _btn_rects["bow"]["center"]
			_bow_hold_time = 0.0
			player.touch_aim_active = true
			player.touch_bow_charging = true
		else:
			_trigger_button_action(hit_btn)
		queue_redraw()
		return

	# Left half of screen -> Floating Virtual Joystick
	var sz := get_viewport_rect().size
	if pos.x < sz.x * 0.45 and _joy_finger == -1:
		_joy_finger = idx
		_joy_center = pos
		_joy_knob = Vector2.ZERO
		player.touch_move_vec = Vector2.ZERO
		queue_redraw()


func _handle_pointer_drag(idx: int, pos: Vector2) -> void:
	if idx == _joy_finger:
		var delta := pos - _joy_center
		if delta.length() > _joy_radius:
			delta = delta.normalized() * _joy_radius
		_joy_knob = delta
		# Y up on screen = -Y input axis (move_up)
		player.touch_move_vec = Vector2(delta.x / _joy_radius, delta.y / _joy_radius)
		queue_redraw()
	elif idx == _bow_finger:
		var delta := pos - _bow_origin
		if delta.length() > 14.0:
			player.touch_aim_vec = delta.normalized()
			player.touch_aim_active = true
		queue_redraw()


func _handle_pointer_up(idx: int) -> void:
	if idx == _joy_finger:
		_joy_finger = -1
		_joy_center = _joy_default_center
		_joy_knob = Vector2.ZERO
		player.touch_move_vec = Vector2.ZERO
		queue_redraw()
	elif idx == _bow_finger:
		_bow_finger = -1
		_btn_rects["bow"]["active"] = false
		_btn_fingers.erase(idx)
		_bow_hold_time = 0.0
		player.touch_bow_charging = false
		player.touch_aim_active = false
		queue_redraw()
	elif _btn_fingers.has(idx):
		var bid: String = _btn_fingers[idx]
		_btn_rects[bid]["active"] = false
		_btn_fingers.erase(idx)
		queue_redraw()


func _trigger_button_action(bid: String) -> void:
	if player == null:
		return
	match bid:
		"jump":
			player.try_jump()
		"dagger":
			player.trigger_dagger_action()
		"boots":
			player.trigger_boot_skill()
		"spell_1":
			player.cast_glove_spell(0)
		"spell_2":
			player.cast_glove_spell(1)
		"spell_3":
			player.cast_glove_spell(2)
		"ultimate":
			player.trigger_weapon_ultimate()
		"lock":
			player.touch_lock_on = not player.touch_lock_on
			_apply_mode_glyphs()
		"interact":
			if player._nearby_interactable != null and player._nearby_interactable.has_method("interact"):
				player._nearby_interactable.interact(player)


func _draw() -> void:
	if not touch_visible:
		return
	var font := ThemeDB.fallback_font

	# 1. Left-Thumb Virtual Joystick
	var j_alpha := 0.55 if _joy_finger != -1 else 0.28
	draw_circle(_joy_center, _joy_radius, Color(0.08, 0.10, 0.15, j_alpha))
	draw_arc(_joy_center, _joy_radius, 0.0, TAU, 36, Color(0.86, 0.70, 0.34, 0.65), 2.5)
	draw_circle(_joy_center + _joy_knob, 26.0, Color(0.95, 0.78, 0.36, 0.80 if _joy_finger != -1 else 0.45))
	draw_string(font, _joy_center + Vector2(-60, _joy_radius + 18), "MOVE STICK", HORIZONTAL_ALIGNMENT_CENTER, 120, 11, Color(0.86, 0.88, 0.92, 0.75))

	# 2. Right-Thumb Arc Buttons & Interact
	for id in _btn_rects.keys():
		var b: Dictionary = _btn_rects[id]
		if not b["visible"]:
			continue
		var c: Vector2 = b["center"]
		var r: float = b["radius"]
		var col: Color = b["col"]
		var fill_a := 0.52 if b["active"] else 0.28
		if b["highlight"]:
			fill_a += 0.18 * (0.5 + 0.5 * sin(_danger_pulse))

		draw_circle(c, r, Color(0.07, 0.09, 0.13, 0.74))
		draw_circle(c, r - 3.0, Color(col.r, col.g, col.b, fill_a))
		draw_arc(c, r, 0.0, TAU, 32, col if not b["highlight"] else Color(1.0, 0.94, 0.56), 3.0 if b["highlight"] else 2.0)

		if id == "bow" and _bow_finger != -1 and _bow_hold_time > 0.05:
			var pct := clampf(_bow_hold_time / 0.48, 0.0, 1.0)
			draw_arc(c, r + 6.0, -PI * 0.5, -PI * 0.5 + pct * TAU, 32, Color(1.0, 0.86, 0.32), 4.0)

		var t_str: String = b["title"]
		var s_str: String = b["sub"]
		if id == "interact" and _interact_label != "":
			t_str = _interact_label.substr(0, 22)
		draw_string(font, c + Vector2(-r, -2), t_str, HORIZONTAL_ALIGNMENT_CENTER, int(r * 2.0), 11 if id == "ultimate" else 13, Color(0.98, 0.97, 0.94))
		draw_string(font, c + Vector2(-r, 14), s_str, HORIZONTAL_ALIGNMENT_CENTER, int(r * 2.0), 10, Color(col.r, col.g, col.b, 0.95))
