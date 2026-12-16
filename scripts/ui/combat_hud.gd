extends CanvasLayer
class_name CombatHUD

## Landscape HUD for Elunala Lumina:
##   - Top-Left: HP Bar, Segmented Ether Cells (3-5), Conduit Heat Gauge
##     (with 80-99% Overcharge zone & 100% Thermal Overload alert)
##   - Top-Center: Objective Banner & Input Mode + Touch Toggle
##   - Top-Right: Coin, Shards & Guild Rank Badge
##   - Bottom-Center: Boss HP + Posture Gauge + Phase Indicator
##   - Pause, Victory, & Defeat overlays (Gamepad focus-navigable)

signal pause_toggled
signal return_to_hub_requested
signal retry_expedition_requested
signal quick_item_requested(dir_key: String)

var touch_controls: TouchControls = null

var _root: Control
var _dmg_layer: Control
var _hud_group: Control

var _hp_bar: ProgressBar
var _hp_lbl: Label
var _cell_boxes: Array[ColorRect] = []
var _heat_bar: ProgressBar
var _heat_lbl: Label
var _ult_lbl: Label
var _obj_lbl: Label
var _wealth_lbl: Label
var _mode_btn: Button

var _boss_panel: PanelContainer
var _boss_name_lbl: Label
var _boss_hp_bar: ProgressBar
var _boss_posture_bar: ProgressBar
var _boss_state_lbl: Label

var _banner_lbl: Label
var _banner_timer := 0.0

var _pause_panel: Control
var _end_panel: Control
var _end_title: Label
var _end_desc: Label
var _items_panel: PanelContainer
var _item_btns: Dictionary = {}

var _cam_ref: Camera3D = null
var _active_dmg: Array[Dictionary] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()


func set_camera(cam: Camera3D) -> void:
	_cam_ref = cam


func set_hud_mode(in_expedition: bool) -> void:
	_hp_bar.get_parent().get_parent().visible = in_expedition
	if _items_panel != null:
		_items_panel.visible = in_expedition
	if not in_expedition:
		_boss_panel.visible = false
	touch_controls.refresh_skill_labels()


func show_banner(text: String, duration: float = 2.8) -> void:
	_banner_lbl.text = text
	_banner_lbl.visible = true
	_banner_timer = duration


func update_objective(text: String) -> void:
	_obj_lbl.text = text


func update_player_stats(p: ArtificerController) -> void:
	if p == null:
		return
	_hp_bar.max_value = p.max_hp
	_hp_bar.value = p.hp
	_hp_lbl.text = "ELUNALA HP  %d / %d" % [int(ceil(p.hp)), int(round(p.max_hp))]

	for i in _cell_boxes.size():
		var box := _cell_boxes[i]
		box.visible = (i < p.max_ether_cells)
		if p.ether_cells >= float(i + 1):
			box.color = Color(0.32, 0.86, 1.0)
		elif p.ether_cells > float(i):
			box.color = Color(0.22, 0.48, 0.65)
		else:
			box.color = Color(0.14, 0.16, 0.22)

	_heat_bar.value = p.conduit_heat
	var fill_sb := _heat_bar.get_theme_stylebox("fill") as StyleBoxFlat
	if p.overload_timer > 0.0:
		_heat_lbl.text = "THERMAL OVERLOAD (%.1fs) — LEFT GLOVE LOCKED" % p.overload_timer
		_heat_lbl.add_theme_color_override("font_color", Color(1.0, 0.36, 0.30))
		if fill_sb: fill_sb.bg_color = Color(1.0, 0.22, 0.18)
	elif p.is_overcharged():
		_heat_lbl.text = "CONDUIT HEAT  %d%%  [OVERCHARGE 80–99%%!]" % int(round(p.conduit_heat))
		_heat_lbl.add_theme_color_override("font_color", Color(1.0, 0.82, 0.26))
		if fill_sb: fill_sb.bg_color = Color(1.0, 0.66, 0.14)
	else:
		_heat_lbl.text = "CONDUIT HEAT  %d%%" % int(round(p.conduit_heat))
		_heat_lbl.add_theme_color_override("font_color", Color(0.86, 0.88, 0.92))
		if fill_sb: fill_sb.bg_color = Color(0.95, 0.48, 0.18)

	var ult := AuraciteDB.get_ultimate_info(GameState.sockets["bow_element"], GameState.sockets["bow_attack"])
	_ult_lbl.text = "ULTIMATE (%s): %d%%" % [ult["name"], int(round(p.ultimate_charge))]
	_wealth_lbl.text = "%s  |  %d Coin  |  %d Shards" % [GameState.get_rank_label(), GameState.coins, GameState.auracite_shards]
	_refresh_quick_items_bar()
	touch_controls.refresh_skill_labels()


func _refresh_quick_items_bar() -> void:
	var glyphs := {"up": "D-UP/5", "right": "D-RT/8", "down": "D-DN/6"}
	for k in ["up", "right", "down"]:
		if not _item_btns.has(k):
			continue
		var item: Dictionary = GameState.quick_items.get(k, {})
		var cnt: int = int(item.get("count", 0))
		var b: Button = _item_btns[k]
		b.text = "[%s]\n%s x%d" % [glyphs[k], item.get("short", ""), cnt]
		b.disabled = (cnt <= 0)


func update_boss(hp: float, max_hp: float, posture: float, max_posture: float, phase: int, plating: bool, staggered: bool) -> void:
	_boss_panel.visible = (hp > 0.0)
	_boss_hp_bar.max_value = max_hp
	_boss_hp_bar.value = hp
	_boss_posture_bar.max_value = max_posture
	_boss_posture_bar.value = posture
	var status := "STAGGERED (1.5x DMG!)" if staggered else ("ETHER PLATING" if plating else "AGGRESSIVE")
	_boss_name_lbl.text = "BLIGHT-SCALED RIDGE-STALKER  ·  PHASE %d" % phase
	_boss_state_lbl.text = "Posture  %d / %d   |   %s" % [int(round(posture)), int(round(max_posture)), status]


func hide_boss() -> void:
	_boss_panel.visible = false


func spawn_damage_number(world_pos: Vector3, amount: float, elem: String, is_crit: bool) -> void:
	if _cam_ref == null:
		return
	var lbl := Label.new()
	lbl.text = ("%d!" % int(round(amount))) if is_crit else str(int(round(amount)))
	var col := Color(0.98, 0.96, 0.92)
	match elem:
		"blaze": col = Color(1.0, 0.52, 0.18)
		"storm": col = Color(0.42, 0.88, 1.0)
		"frost": col = Color(0.76, 0.96, 1.0)
		"stone": col = Color(0.95, 0.78, 0.34)
	lbl.add_theme_font_size_override("font_size", 24 if is_crit else 18)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", Color(0.06, 0.06, 0.08))
	lbl.add_theme_constant_override("outline_size", 4)
	_dmg_layer.add_child(lbl)
	lbl.reset_size()
	_active_dmg.append({"lbl": lbl, "pos": world_pos + Vector3(randf_range(-0.3, 0.3), 0.1, randf_range(-0.3, 0.3)), "age": 0.0})


func spawn_callout(world_pos: Vector3, text: String, col: Color) -> void:
	if _cam_ref == null:
		return
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 22)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.08))
	lbl.add_theme_constant_override("outline_size", 5)
	_dmg_layer.add_child(lbl)
	lbl.reset_size()
	_active_dmg.append({"lbl": lbl, "pos": world_pos, "age": 0.0, "life": 1.05})


func show_pause(on: bool) -> void:
	_pause_panel.visible = on
	if on:
		var btn := _pause_panel.find_child("ResumeBtn", true, false) as Button
		if btn: btn.grab_focus()


func show_end_screen(victory: bool) -> void:
	_end_panel.visible = true
	_end_title.text = "CONTRACT COMPLETE" if victory else "EXPEDITION FAILED"
	_end_title.add_theme_color_override("font_color", Color(0.98, 0.82, 0.34) if victory else Color(0.98, 0.36, 0.34))
	_end_desc.text = "Returned to Altrieds' Adventurers' Guild with loot and refined Auracite." if victory else "Elunala withdrew to Altrieds to recover and refine her Auracite."
	var btn := _end_panel.find_child("ReturnBtn", true, false) as Button
	if btn: btn.grab_focus()


func hide_end_screen() -> void:
	_end_panel.visible = false


func _process(delta: float) -> void:
	if _banner_timer > 0.0:
		_banner_timer -= delta
		if _banner_timer <= 0.0:
			_banner_lbl.visible = false

	var i := _active_dmg.size() - 1
	while i >= 0:
		var item: Dictionary = _active_dmg[i]
		var lbl: Label = item["lbl"]
		item["age"] += delta
		var life: float = float(item.get("life", 0.65))
		var t: float = item["age"] / life
		if t >= 1.0 or not is_instance_valid(lbl):
			if is_instance_valid(lbl): lbl.queue_free()
			_active_dmg.remove_at(i)
		else:
			var wpos: Vector3 = item["pos"] + Vector3(0.0, t * 1.15, 0.0)
			if _cam_ref != null and not _cam_ref.is_position_behind(wpos):
				lbl.position = _cam_ref.unproject_position(wpos) - lbl.size * 0.5
				lbl.modulate.a = 1.0 - maxf(0.0, (t - 0.55) / 0.45)
			else:
				lbl.visible = false
		i -= 1


func _panel_style(bg: Color, border: Color, bw: int = 2, r: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(r)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb


func _bar_style(col: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(5)
	return sb


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	_dmg_layer = Control.new()
	_dmg_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dmg_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_dmg_layer)

	touch_controls = TouchControls.new()
	touch_controls.input_mode_changed.connect(func(m: String) -> void:
		_mode_btn.text = "%s  [TOUCH %s]" % [m, "ON" if touch_controls.touch_visible else "OFF"]
	)
	_root.add_child(touch_controls)

	_hud_group = Control.new()
	_hud_group.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_hud_group)

	# --- Top-Left Combat Resource Card ---
	var res_panel := PanelContainer.new()
	res_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	res_panel.offset_left = 16
	res_panel.offset_top = 14
	res_panel.offset_right = 356
	res_panel.offset_bottom = 142
	res_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.08, 0.10, 0.14, 0.86), Color(0.84, 0.66, 0.30)))
	_hud_group.add_child(res_panel)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 5)
	res_panel.add_child(rv)

	_hp_lbl = Label.new()
	_hp_lbl.add_theme_font_size_override("font_size", 14)
	rv.add_child(_hp_lbl)

	_hp_bar = ProgressBar.new()
	_hp_bar.custom_minimum_size = Vector2(300, 14)
	_hp_bar.show_percentage = false
	_hp_bar.add_theme_stylebox_override("background", _bar_style(Color(0.18, 0.08, 0.10)))
	_hp_bar.add_theme_stylebox_override("fill", _bar_style(Color(0.86, 0.24, 0.26)))
	rv.add_child(_hp_bar)

	# Segmented Ether Cells (up to 5)
	var cells_row := HBoxContainer.new()
	cells_row.add_theme_constant_override("separation", 6)
	rv.add_child(cells_row)
	var clbl := Label.new()
	clbl.text = "ETHER CELLS"
	clbl.add_theme_font_size_override("font_size", 12)
	clbl.add_theme_color_override("font_color", Color(0.45, 0.88, 1.0))
	cells_row.add_child(clbl)
	for i in 5:
		var box := ColorRect.new()
		box.custom_minimum_size = Vector2(36, 12)
		box.color = Color(0.32, 0.86, 1.0)
		cells_row.add_child(box)
		_cell_boxes.append(box)

	_heat_lbl = Label.new()
	_heat_lbl.add_theme_font_size_override("font_size", 12)
	rv.add_child(_heat_lbl)

	_heat_bar = ProgressBar.new()
	_heat_bar.max_value = 100.0
	_heat_bar.custom_minimum_size = Vector2(300, 11)
	_heat_bar.show_percentage = false
	_heat_bar.add_theme_stylebox_override("background", _bar_style(Color(0.15, 0.12, 0.10)))
	_heat_bar.add_theme_stylebox_override("fill", _bar_style(Color(0.95, 0.48, 0.18)))
	rv.add_child(_heat_bar)

	_ult_lbl = Label.new()
	_ult_lbl.add_theme_font_size_override("font_size", 12)
	_ult_lbl.add_theme_color_override("font_color", Color(0.98, 0.82, 0.34))
	rv.add_child(_ult_lbl)

	# --- Top-Center Objective Banner ---
	var obj_panel := PanelContainer.new()
	obj_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	obj_panel.offset_left = -260
	obj_panel.offset_right = 260
	obj_panel.offset_top = 14
	obj_panel.offset_bottom = 66
	obj_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.08, 0.10, 0.14, 0.84), Color(0.84, 0.66, 0.30), 2, 8))
	_hud_group.add_child(obj_panel)

	_obj_lbl = Label.new()
	_obj_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_obj_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_obj_lbl.add_theme_font_size_override("font_size", 13)
	_obj_lbl.add_theme_color_override("font_color", Color(0.96, 0.94, 0.88))
	obj_panel.add_child(_obj_lbl)

	# --- Top-Right Wealth, Rank & Touch/Controller Toggle ---
	var tr_panel := PanelContainer.new()
	tr_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tr_panel.offset_left = -320
	tr_panel.offset_right = -16
	tr_panel.offset_top = 14
	tr_panel.offset_bottom = 92
	tr_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.08, 0.10, 0.14, 0.84), Color(0.84, 0.66, 0.30), 2, 8))
	_hud_group.add_child(tr_panel)

	var trv := VBoxContainer.new()
	trv.add_theme_constant_override("separation", 4)
	tr_panel.add_child(trv)
	_wealth_lbl = Label.new()
	_wealth_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_wealth_lbl.add_theme_font_size_override("font_size", 13)
	_wealth_lbl.add_theme_color_override("font_color", Color(0.98, 0.82, 0.36))
	trv.add_child(_wealth_lbl)

	_mode_btn = Button.new()
	_mode_btn.text = "TOUCH / PAD  [TOUCH ON]"
	_mode_btn.add_theme_font_size_override("font_size", 11)
	_mode_btn.pressed.connect(func() -> void:
		touch_controls.touch_visible = not touch_controls.touch_visible
		touch_controls.queue_redraw()
		_mode_btn.text = "%s  [TOUCH %s]" % [touch_controls.input_mode, "ON" if touch_controls.touch_visible else "OFF"]
	)
	trv.add_child(_mode_btn)

	# --- Boss HP + Posture Bar ---
	_boss_panel = PanelContainer.new()
	_boss_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_boss_panel.offset_left = -260
	_boss_panel.offset_right = 260
	_boss_panel.offset_top = 66
	_boss_panel.offset_bottom = 142
	_boss_panel.visible = false
	_boss_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.12, 0.06, 0.12, 0.90), Color(0.78, 0.28, 0.92), 2, 10))
	_hud_group.add_child(_boss_panel)

	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 4)
	_boss_panel.add_child(bv)
	_boss_name_lbl = Label.new()
	_boss_name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_name_lbl.add_theme_font_size_override("font_size", 14)
	_boss_name_lbl.add_theme_color_override("font_color", Color(0.94, 0.72, 1.0))
	bv.add_child(_boss_name_lbl)

	_boss_hp_bar = ProgressBar.new()
	_boss_hp_bar.custom_minimum_size = Vector2(460, 14)
	_boss_hp_bar.show_percentage = false
	_boss_hp_bar.add_theme_stylebox_override("background", _bar_style(Color(0.16, 0.08, 0.14)))
	_boss_hp_bar.add_theme_stylebox_override("fill", _bar_style(Color(0.84, 0.20, 0.56)))
	bv.add_child(_boss_hp_bar)

	_boss_posture_bar = ProgressBar.new()
	_boss_posture_bar.custom_minimum_size = Vector2(460, 8)
	_boss_posture_bar.show_percentage = false
	_boss_posture_bar.add_theme_stylebox_override("background", _bar_style(Color(0.14, 0.12, 0.08)))
	_boss_posture_bar.add_theme_stylebox_override("fill", _bar_style(Color(0.96, 0.76, 0.24)))
	bv.add_child(_boss_posture_bar)

	_boss_state_lbl = Label.new()
	_boss_state_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_state_lbl.add_theme_font_size_override("font_size", 11)
	bv.add_child(_boss_state_lbl)

	# --- Bottom-Left-Center D-Pad Quick Items Bar ---
	_items_panel = PanelContainer.new()
	_items_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_items_panel.offset_left = 240
	_items_panel.offset_top = -64
	_items_panel.offset_right = 560
	_items_panel.offset_bottom = -14
	_items_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.08, 0.10, 0.14, 0.86), Color(0.84, 0.66, 0.30), 2, 8))
	_hud_group.add_child(_items_panel)

	var qbox := HBoxContainer.new()
	qbox.add_theme_constant_override("separation", 6)
	_items_panel.add_child(qbox)
	for k in ["up", "right", "down"]:
		var qb := Button.new()
		qb.custom_minimum_size = Vector2(96, 38)
		qb.focus_mode = Control.FOCUS_NONE
		qb.add_theme_font_size_override("font_size", 10)
		var dir_k: String = k
		qb.pressed.connect(func() -> void: quick_item_requested.emit(dir_k))
		qbox.add_child(qb)
		_item_btns[k] = qb

	# --- Floating Announcement Banner ---
	_banner_lbl = Label.new()
	_banner_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner_lbl.offset_left = -360
	_banner_lbl.offset_right = 360
	_banner_lbl.offset_top = 154
	_banner_lbl.offset_bottom = 194
	_banner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_lbl.visible = false
	_banner_lbl.add_theme_font_size_override("font_size", 22)
	_banner_lbl.add_theme_color_override("font_color", Color(1.0, 0.84, 0.34))
	_banner_lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.08))
	_banner_lbl.add_theme_constant_override("outline_size", 5)
	_hud_group.add_child(_banner_lbl)

	# --- Pause Modal ---
	_pause_panel = _make_modal(Color(0.03, 0.04, 0.06, 0.68))
	var pbox := PanelContainer.new()
	pbox.custom_minimum_size = Vector2(360, 210)
	pbox.add_theme_stylebox_override("panel", _panel_style(Color(0.08, 0.10, 0.14, 0.96), Color(0.84, 0.66, 0.30)))
	_pause_panel.get_child(0).add_child(pbox)
	var pv := VBoxContainer.new()
	pv.alignment = BoxContainer.ALIGNMENT_CENTER
	pv.add_theme_constant_override("separation", 12)
	pbox.add_child(pv)
	var pl := Label.new()
	pl.text = "PAUSED"
	pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pl.add_theme_font_size_override("font_size", 26)
	pv.add_child(pl)
	var rbtn := Button.new()
	rbtn.name = "ResumeBtn"
	rbtn.text = "Resume"
	rbtn.pressed.connect(func() -> void: pause_toggled.emit())
	pv.add_child(rbtn)
	var hbtn := Button.new()
	hbtn.text = "Return to Altrieds"
	hbtn.pressed.connect(func() -> void: return_to_hub_requested.emit())
	pv.add_child(hbtn)

	# --- Victory / Defeat Modal ---
	_end_panel = _make_modal(Color(0.04, 0.03, 0.06, 0.72))
	var ebox := PanelContainer.new()
	ebox.custom_minimum_size = Vector2(520, 220)
	ebox.add_theme_stylebox_override("panel", _panel_style(Color(0.09, 0.10, 0.14, 0.96), Color(0.88, 0.70, 0.32)))
	_end_panel.get_child(0).add_child(ebox)
	var ev := VBoxContainer.new()
	ev.alignment = BoxContainer.ALIGNMENT_CENTER
	ev.add_theme_constant_override("separation", 14)
	ebox.add_child(ev)
	_end_title = Label.new()
	_end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_title.add_theme_font_size_override("font_size", 30)
	ev.add_child(_end_title)
	_end_desc = Label.new()
	_end_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ev.add_child(_end_desc)
	var ret_btn := Button.new()
	ret_btn.name = "ReturnBtn"
	ret_btn.text = "Return to Altrieds' Adventurers' Guild"
	ret_btn.pressed.connect(func() -> void: return_to_hub_requested.emit())
	ev.add_child(ret_btn)


func _make_modal(bg_col: Color) -> ColorRect:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = bg_col
	bg.visible = false
	_root.add_child(bg)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_child(cc)
	return bg
