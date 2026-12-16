extends CanvasLayer
class_name HubUI

## Altrieds Hub Modals (Touch & Gamepad LB/RB navigable):
##   Tab 0: Altrieds' Adventurers' Guild Board (Contract & Rank E->D Turn-In)
##   Tab 1: Elunala's 10-Socket Auracite Rig (w/ live Element x Attack Ultimate preview)
##   Tab 2: Smith Torin (+Reinforcement & Rank D Risky Crystal Fusion)
##   Tab 3: Merchant Lira (Buy Crystals & Sell Spare Gear / Crystals)
##   Tab 4: Tavern Bram (Rank D Dice/Wager Mini-Game)

signal closed
signal deploy_requested
signal sfx_requested(sfx_name: String)

var _backdrop: ColorRect
var _tab_buttons: Array[Button] = []
var _current_tab := 0
var _header_lbl: Label
var _status_lbl: Label
var _content_box: VBoxContainer
var _selected_slot_key := "bow_element"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	visible = false


func open_tab(tab_idx: int) -> void:
	visible = true
	_current_tab = clampi(tab_idx, 0, 4)
	_status_lbl.text = ""
	_rebuild_tab()
	_focus_first_control()


func close_hub() -> void:
	visible = false
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("pause") or (event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == JOY_BUTTON_A and event.pressed):
		close_hub()
		get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and event.pressed:
		var jb := event as InputEventJoypadButton
		if jb.button_index == JOY_BUTTON_B:
			var foc := get_viewport().gui_get_focus_owner()
			if foc is BaseButton:
				(foc as BaseButton).pressed.emit()
				get_viewport().set_input_as_handled()
		elif jb.button_index == JOY_BUTTON_LEFT_SHOULDER:
			open_tab((_current_tab + 4) % 5)
			get_viewport().set_input_as_handled()
		elif jb.button_index == JOY_BUTTON_RIGHT_SHOULDER:
			open_tab((_current_tab + 1) % 5)
			get_viewport().set_input_as_handled()


func _focus_first_control() -> void:
	await get_tree().process_frame
	if not _tab_buttons.is_empty():
		_tab_buttons[_current_tab].grab_focus()


func _panel_style(bg: Color, border: Color, bw: int = 2, r: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(r)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	return sb


func _build_ui() -> void:
	_backdrop = ColorRect.new()
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.03, 0.04, 0.07, 0.72)
	add_child(_backdrop)

	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.add_child(cc)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(980, 580)
	panel.add_theme_stylebox_override("panel", _panel_style(Color(0.08, 0.10, 0.14, 0.96), Color(0.86, 0.68, 0.32), 3, 14))
	cc.add_child(panel)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 10)
	panel.add_child(root_v)

	# Header Row
	var hdr_row := HBoxContainer.new()
	root_v.add_child(hdr_row)
	_header_lbl = Label.new()
	_header_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_lbl.add_theme_font_size_override("font_size", 20)
	_header_lbl.add_theme_color_override("font_color", Color(0.98, 0.82, 0.36))
	hdr_row.add_child(_header_lbl)

	var close_btn := Button.new()
	close_btn.text = "Close [ESC / B]"
	close_btn.pressed.connect(close_hub)
	hdr_row.add_child(close_btn)

	# Tab Strip (LB / RB navigable)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	root_v.add_child(tabs)
	var tab_names := ["1. Guild Board", "2. 10-Socket Rig", "3. Smith & Fusion", "4. Merchant Lira", "5. Tavern Dice"]
	for i in tab_names.size():
		var tb := Button.new()
		tb.text = tab_names[i]
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var idx := i
		tb.pressed.connect(func() -> void:
			sfx_requested.emit("ui")
			open_tab(idx)
		)
		tabs.add_child(tb)
		_tab_buttons.append(tb)

	# Scrollable Content Body
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_v.add_child(scroll)

	_content_box = VBoxContainer.new()
	_content_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_box.add_theme_constant_override("separation", 10)
	scroll.add_child(_content_box)

	_status_lbl = Label.new()
	_status_lbl.add_theme_font_size_override("font_size", 14)
	_status_lbl.add_theme_color_override("font_color", Color(0.55, 0.94, 0.72))
	root_v.add_child(_status_lbl)


func _rebuild_tab() -> void:
	_header_lbl.text = "ALTRIEDS — %s   |   %d Coin   |   %d Shards   |   [LB/RB: Switch Tab]" % [
		GameState.get_rank_label(), GameState.coins, GameState.auracite_shards
	]
	for c in _content_box.get_children():
		c.queue_free()

	for i in _tab_buttons.size():
		_tab_buttons[i].disabled = (i == _current_tab)

	match _current_tab:
		0: _build_guild_tab()
		1: _build_rig_tab()
		2: _build_smith_fusion_tab()
		3: _build_merchant_tab()
		4: _build_tavern_tab()


func _add_note(text: String, col: Color = Color(0.92, 0.92, 0.94), size: int = 14) -> void:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	_content_box.add_child(l)


func _build_guild_tab() -> void:
	_add_note("ALTRIEDS' ADVENTURERS' GUILD — YEAR 0043 OF THE THIRD AGE (3A)", Color(0.98, 0.82, 0.36), 17)
	_add_note("Contract: The Quarry Ridge-Stalker\nBriefing: Reports of a territorial, ether-mutated predator disrupting supply carts near a stone quarry outside Altrieds' outer foothills. Clear the approach, traverse the collapsed terraces, and eliminate the beast.")

	if GameState.boss_defeated and not GameState.contract_completed:
		var turn_btn := Button.new()
		turn_btn.text = "Turn In Contract — Claim 220 Coin, 8 Shards & Rank D Promotion!"
		turn_btn.pressed.connect(func() -> void:
			GameState.complete_quarry_contract()
			sfx_requested.emit("ultimate")
			_status_lbl.text = "Promoted to Guild Rank D! Smith +4 cap, Crystal Fusion & Tavern Dice unlocked!"
			_rebuild_tab()
		)
		_content_box.add_child(turn_btn)
	else:
		var dep_btn := Button.new()
		dep_btn.text = "Accept & Deploy to Quarry Expedition (3 Zones + Multi-Phase Boss)"
		dep_btn.pressed.connect(func() -> void:
			GameState.contract_accepted = true
			close_hub()
			deploy_requested.emit()
		)
		_content_box.add_child(dep_btn)

	_add_note("\nGuild Service Gates:\n• Rank E (Current Starting Tier): Basic vendor, +2 Smith cap, Entry Contracts.\n• Rank D (Defeat Quarry Ridge-Stalker): Unlocks Risky Crystal Fusion, +4 Smith cap, mid-tier crystals, and Bram's Tavern Dice.", Color(0.80, 0.84, 0.90), 13)


func _build_rig_tab() -> void:
	var ult := AuraciteDB.get_ultimate_info(GameState.sockets["bow_element"], GameState.sockets["bow_attack"])
	_add_note("Elunala Lumina — 10-Socket Auracite Rig   |   Active Weapon Ultimate: %s (%s)" % [ult["name"], ult["desc"]], Color(1.0, 0.82, 0.34), 15)

	var hsplit := HBoxContainer.new()
	hsplit.add_theme_constant_override("separation", 18)
	_content_box.add_child(hsplit)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 5)
	hsplit.add_child(left)

	for sdef in AuraciteDB.SLOT_DEFINITIONS:
		var sk: String = sdef["key"]
		var cid: String = GameState.sockets.get(sk, "")
		var cname: String = AuraciteDB.get_crystal(cid).get("name", "Empty")
		var tier_tag := " [Tier II]" if GameState.get_crystal_tier(cid) >= 2 else ""
		var b := Button.new()
		b.text = "%s:  %s%s" % [sdef["label"], cname, tier_tag]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.disabled = (sk == _selected_slot_key)
		b.pressed.connect(func() -> void:
			_selected_slot_key = sk
			sfx_requested.emit("ui")
			_rebuild_tab()
		)
		left.add_child(b)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 6)
	hsplit.add_child(right)

	var sel_cat := -1
	for sdef in AuraciteDB.SLOT_DEFINITIONS:
		if sdef["key"] == _selected_slot_key:
			sel_cat = sdef["cat"]
	var rl := Label.new()
	rl.text = "Available Crystals for Slot:"
	rl.add_theme_color_override("font_color", Color(0.45, 0.88, 1.0))
	right.add_child(rl)

	for c in AuraciteDB.get_crystals_for_category(sel_cat):
		var cid: String = c["id"]
		if not GameState.crystal_inventory.has(cid):
			continue
		var tier := GameState.get_crystal_tier(cid)
		var b := Button.new()
		b.text = "Equip %s (x%d%s)\n%s" % [c["name"], GameState.crystal_inventory[cid]["count"], (" · Tier II" if tier >= 2 else ""), c["desc"]]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.pressed.connect(func() -> void:
			GameState.equip_crystal(_selected_slot_key, cid)
			sfx_requested.emit("spell")
			_status_lbl.text = "Socketed %s." % c["name"]
			_rebuild_tab()
		)
		right.add_child(b)


func _build_smith_fusion_tab() -> void:
	_add_note("Smith Torin (he/him) — Reinforcement Cap: +%d (%s)" % [GameState.get_smith_cap(), GameState.get_rank_label()], Color(0.98, 0.80, 0.36), 16)
	for slot_key in ["bow", "dagger", "armor", "boots"]:
		var g: Dictionary = GameState.gear[slot_key]
		var cost := GameState.get_upgrade_cost(slot_key)
		var b := Button.new()
		b.text = "Reinforce %s (+%d -> +%d)   |   Cost: %d Coin, %d Shards" % [g["name"], g["level"], g["level"] + 1, cost["coins"], cost["shards"]]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(func() -> void:
			var res := GameState.upgrade_gear(slot_key)
			sfx_requested.emit("parry" if res["ok"] else "hurt")
			_status_lbl.text = res["msg"]
			_rebuild_tab()
		)
		_content_box.add_child(b)

	_add_note("\nRisky Crystal Fusion Workshop (Unlocked at Guild Rank D):", Color(1.0, 0.56, 0.22), 16)
	if GameState.guild_rank != GameState.GuildRank.D:
		_add_note("Locked until you defeat the Blight-Scaled Ridge-Stalker and claim Rank D at the Guild Board.", Color(0.75, 0.78, 0.84))
		return

	_add_note("Feed 2 copies (65% success, 80 Coin) or 3 copies (85% success, 110 Coin) to forge a Tier II Crystal. WARNING: Failure shatters ALL input crystals!", Color(0.92, 0.86, 0.78), 13)
	var found_dup := false
	for cid in GameState.crystal_inventory.keys():
		var entry: Dictionary = GameState.crystal_inventory[cid]
		if entry["count"] >= 2 and entry["tier"] < 2:
			found_dup = true
			var cname: String = AuraciteDB.get_crystal(cid).get("name", cid)
			var row := HBoxContainer.new()
			_content_box.add_child(row)
			var b2 := Button.new()
			b2.text = "Fuse 2x %s (65%% | 80 Coin)" % cname
			b2.pressed.connect(func() -> void:
				var r := GameState.attempt_crystal_fusion(cid, 2)
				sfx_requested.emit("ultimate" if r["ok"] else "overload")
				_status_lbl.text = r["msg"]
				_rebuild_tab()
			)
			row.add_child(b2)
			if entry["count"] >= 3:
				var b3 := Button.new()
				b3.text = "Fuse 3x %s (85%% | 110 Coin)" % cname
				b3.pressed.connect(func() -> void:
					var r := GameState.attempt_crystal_fusion(cid, 3)
					sfx_requested.emit("ultimate" if r["ok"] else "overload")
					_status_lbl.text = r["msg"]
					_rebuild_tab()
				)
				row.add_child(b3)
	if not found_dup:
		_add_note("Buy duplicate crystals from Merchant Lira to attempt Crystal Fusion.", Color(0.76, 0.80, 0.86), 13)


func _build_merchant_tab() -> void:
	_add_note("Merchant Lira (she/her) — Auracite Crystals & Salvage", Color(0.42, 0.88, 1.0), 16)
	var stock := ["elem_blaze", "elem_storm", "elem_frost", "elem_stone", "atk_crescent", "atk_piercer", "atk_crater", "dag_storm_riposte", "dag_stone_ward", "spell_ether_bolt", "spell_storm_arc", "spell_blaze_flare", "spell_stone_aegis", "spell_verdure_mend", "boot_stone_drop", "pas_gale_weave"]
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	_content_box.add_child(grid)

	for cid in stock:
		var c := AuraciteDB.get_crystal(cid)
		var b := Button.new()
		b.text = "Buy %s (%d Coin)" % [c["name"], c["price"]]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void:
			var r := GameState.buy_crystal(cid)
			sfx_requested.emit("ui" if r["ok"] else "hurt")
			_status_lbl.text = r["msg"]
			_rebuild_tab()
		)
		grid.add_child(b)

	if not GameState.spare_gear.is_empty():
		_add_note("\nSell Unneeded Gear:", Color(0.95, 0.80, 0.36), 14)
		for idx in GameState.spare_gear.size():
			var item: Dictionary = GameState.spare_gear[idx]
			var sb := Button.new()
			sb.text = "Sell %s (+%d Coin)" % [item["name"], item["value"]]
			var sidx := idx
			sb.pressed.connect(func() -> void:
				var r := GameState.sell_spare_gear(sidx)
				sfx_requested.emit("ui")
				_status_lbl.text = r["msg"]
				_rebuild_tab()
			)
			_content_box.add_child(sb)

	_add_note("\nSell Spare Crystals:", Color(0.95, 0.80, 0.36), 14)
	for cid in GameState.crystal_inventory.keys():
		var cnt: int = GameState.crystal_inventory[cid]["count"]
		if cnt > 1 or not (cid in GameState.sockets.values()):
			var cname: String = AuraciteDB.get_crystal(cid).get("name", cid)
			var b := Button.new()
			b.text = "Sell 1x %s (Owned: %d)" % [cname, cnt]
			b.pressed.connect(func() -> void:
				var r := GameState.sell_crystal(cid)
				sfx_requested.emit("ui" if r["ok"] else "hurt")
				_status_lbl.text = r["msg"]
				_rebuild_tab()
			)
			_content_box.add_child(b)


func _build_tavern_tab() -> void:
	_add_note("Tavern Dice Table — Bram (he/him)", Color(0.55, 0.94, 0.62), 16)
	if GameState.guild_rank != GameState.GuildRank.D:
		_add_note("Unlocked upon reaching Guild Rank D after clearing the Quarry Ridge-Stalker contract.", Color(0.78, 0.82, 0.88))
		return
	_add_note("Roll 2d6 against Bram. Higher sum wins double your wager!")
	for bet in [25, 60, 120]:
		var b := Button.new()
		b.text = "Wager %d Coin" % bet
		b.pressed.connect(func() -> void:
			var r := GameState.play_tavern_wager(bet)
			sfx_requested.emit("ultimate" if r["ok"] else "hurt")
			_status_lbl.text = r["msg"]
			_rebuild_tab()
		)
		_content_box.add_child(b)
