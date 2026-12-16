extends Node

## Autoload singleton managing Elunala Lumina's gear, +upgrade levels, 10-socket
## Auracite crystal rig, Altrieds' Adventurers' Guild Rank (E -> D), Merchant
## buy/sell economy, Rank D Risky Crystal Fusion, and Tavern Dice Wagers.

signal state_changed

enum GuildRank { E, D }

var guild_rank: GuildRank = GuildRank.E
var coins := 240
var auracite_shards := 6
var boss_defeated := false
var contract_accepted := false
var contract_completed := false

# Equipment pieces with base stats & +level (+0, +1, +2...)
var gear := {
	"bow":    {"name": "Altrieds Artificer Bow",  "level": 0, "base_atk": 24, "base_stagger": 16},
	"dagger": {"name": "Off-Hand Steel Dagger",   "level": 0, "base_atk": 18, "base_stagger": 22},
	"armor":  {"name": "Ivory Auracite Coat",     "level": 0, "base_hp": 140, "base_def": 6},
	"boots":  {"name": "Reinforced Greaves",      "level": 0, "base_hp": 20,  "base_def": 4},
}

# Spare gear in inventory for selling/salvaging
var spare_gear: Array[Dictionary] = [
	{"id": "spare_bow_0", "slot": "bow", "name": "Weathered Quarry Bow", "level": 0, "value": 45},
]

# 10-Socket Rig (keys match AuraciteDB.SLOT_DEFINITIONS)
var sockets := {
	"bow_element": "elem_blaze",
	"bow_attack": "atk_crescent",
	"dagger_defense": "dag_gale_vault",
	"glove_1": "spell_ether_bolt",
	"glove_2": "spell_storm_arc",
	"glove_3": "spell_verdure_mend",
	"boots": "boot_gale_step",
	"armor_1": "pas_thermal_reg",
	"armor_2": "pas_overcharge_cap",
	"armor_3": "pas_kinetic_siphon",
}

# Owned crystal stacks: {crystal_id: {"count": int, "tier": int (1=Standard, 2=Refined)}}
var crystal_inventory := {
	"elem_blaze": {"count": 1, "tier": 1},
	"elem_frost": {"count": 1, "tier": 1},
	"atk_crescent": {"count": 1, "tier": 1},
	"atk_piercer": {"count": 1, "tier": 1},
	"dag_gale_vault": {"count": 1, "tier": 1},
	"dag_storm_riposte": {"count": 1, "tier": 1},
	"spell_ether_bolt": {"count": 2, "tier": 1},
	"spell_storm_arc": {"count": 1, "tier": 1},
	"spell_blaze_flare": {"count": 1, "tier": 1},
	"spell_verdure_mend": {"count": 1, "tier": 1},
	"boot_gale_step": {"count": 1, "tier": 1},
	"boot_stone_drop": {"count": 1, "tier": 1},
	"pas_thermal_reg": {"count": 1, "tier": 1},
	"pas_overcharge_cap": {"count": 1, "tier": 1},
	"pas_kinetic_siphon": {"count": 1, "tier": 1},
}

# D-Pad Quick Items Pouch (Nintendo Switch D-Pad / Keyboard 5-8 / HUD tap)
var quick_items := {
	"up":    {"name": "Auracite Tonic", "short": "TONIC", "count": 3, "max": 3, "effect": "heal"},
	"right": {"name": "Ether Phial",    "short": "PHIAL", "count": 2, "max": 2, "effect": "cells"},
	"down":  {"name": "Coolant Flask",  "short": "COOL",  "count": 2, "max": 2, "effect": "cool"},
	"left":  {"name": "Empty",          "short": "---",   "count": 0, "max": 0, "effect": ""},
}


func get_rank_label() -> String:
	return "Rank D" if guild_rank == GuildRank.D else "Rank E"


func get_smith_cap() -> int:
	return 4 if guild_rank == GuildRank.D else 2


func get_max_hp() -> float:
	var a_lvl: int = gear["armor"]["level"]
	var b_lvl: int = gear["boots"]["level"]
	return float(gear["armor"]["base_hp"] + a_lvl * 22 + gear["boots"]["base_hp"] + b_lvl * 10)


func get_defense() -> float:
	return float(gear["armor"]["base_def"] + gear["armor"]["level"] * 3 + gear["boots"]["base_def"] + gear["boots"]["level"] * 2)


func get_bow_attack() -> float:
	return float(gear["bow"]["base_atk"] + gear["bow"]["level"] * 6)


func get_bow_stagger() -> float:
	return float(gear["bow"]["base_stagger"] + gear["bow"]["level"] * 3)


func get_dagger_attack() -> float:
	return float(gear["dagger"]["base_atk"] + gear["dagger"]["level"] * 5)


func get_crystal_tier(cid: String) -> int:
	if crystal_inventory.has(cid):
		return int(crystal_inventory[cid]["tier"])
	return 1


func get_crystal_power_mult(cid: String) -> float:
	return 1.28 if get_crystal_tier(cid) >= 2 else 1.0


func get_crystal_heat_mult(cid: String) -> float:
	return 0.80 if get_crystal_tier(cid) >= 2 else 1.0


func has_passive(cid: String) -> bool:
	return sockets["armor_1"] == cid or sockets["armor_2"] == cid or sockets["armor_3"] == cid


func add_crystal(cid: String, amount: int = 1, tier: int = 1) -> void:
	if not AuraciteDB.CRYSTALS.has(cid):
		return
	if crystal_inventory.has(cid):
		crystal_inventory[cid]["count"] += amount
		crystal_inventory[cid]["tier"] = maxi(crystal_inventory[cid]["tier"], tier)
	else:
		crystal_inventory[cid] = {"count": amount, "tier": tier}
	state_changed.emit()


func grant_spare_bow_plus1() -> void:
	# Grants +1 Bow reward from Zone 2 elevated terrace chest
	if gear["bow"]["level"] < 1:
		gear["bow"]["level"] = 1
	else:
		spare_gear.append({"id": "chest_bow_%d" % Time.get_ticks_msec(), "slot": "bow", "name": "Quarry Terrace Bow +1", "level": 1, "value": 85})
	state_changed.emit()


func equip_crystal(slot_key: String, cid: String) -> bool:
	if not sockets.has(slot_key) or not crystal_inventory.has(cid):
		return false
	if crystal_inventory[cid]["count"] <= 0:
		return false
	sockets[slot_key] = cid
	state_changed.emit()
	return true


func get_upgrade_cost(slot_key: String) -> Dictionary:
	var lvl: int = gear[slot_key]["level"]
	return {"coins": 65 + lvl * 55, "shards": 2 + lvl * 2}


func upgrade_gear(slot_key: String) -> Dictionary:
	if not gear.has(slot_key):
		return {"ok": false, "msg": "Unknown gear slot."}
	var lvl: int = gear[slot_key]["level"]
	var cap := get_smith_cap()
	if lvl >= cap:
		return {"ok": false, "msg": "Reached %s smith cap (+%d). Complete Guild contracts to raise cap!" % [get_rank_label(), cap]}
	var cost := get_upgrade_cost(slot_key)
	if coins < cost["coins"] or auracite_shards < cost["shards"]:
		return {"ok": false, "msg": "Need %d Coin and %d Auracite Shards." % [cost["coins"], cost["shards"]]}
	coins -= cost["coins"]
	auracite_shards -= cost["shards"]
	gear[slot_key]["level"] = lvl + 1
	state_changed.emit()
	return {"ok": true, "msg": "%s reinforced to +%d!" % [gear[slot_key]["name"], lvl + 1]}


func buy_crystal(cid: String) -> Dictionary:
	var c := AuraciteDB.get_crystal(cid)
	if c.is_empty():
		return {"ok": false, "msg": "Crystal not stocked."}
	var price: int = c["price"]
	if coins < price:
		return {"ok": false, "msg": "Insufficient coin (%d required)." % price}
	coins -= price
	add_crystal(cid, 1, 1)
	return {"ok": true, "msg": "Purchased %s." % c["name"]}


func sell_crystal(cid: String) -> Dictionary:
	if not crystal_inventory.has(cid) or crystal_inventory[cid]["count"] <= 0:
		return {"ok": false, "msg": "None owned."}
	# Prevent selling the last copy if currently socketed
	var is_socketed := cid in sockets.values()
	if is_socketed and crystal_inventory[cid]["count"] <= 1:
		return {"ok": false, "msg": "Unsocket before selling your only copy."}
	var c := AuraciteDB.get_crystal(cid)
	var refund := int(round(float(c.get("price", 60)) * 0.55)) * get_crystal_tier(cid)
	crystal_inventory[cid]["count"] -= 1
	if crystal_inventory[cid]["count"] <= 0:
		crystal_inventory.erase(cid)
	coins += refund
	state_changed.emit()
	return {"ok": true, "msg": "Sold %s for +%d Coin." % [c.get("name", cid), refund]}


func sell_spare_gear(idx: int) -> Dictionary:
	if idx < 0 or idx >= spare_gear.size():
		return {"ok": false, "msg": "Invalid item."}
	var item: Dictionary = spare_gear[idx]
	var val: int = item["value"]
	spare_gear.remove_at(idx)
	coins += val
	state_changed.emit()
	return {"ok": true, "msg": "Sold %s for +%d Coin." % [item["name"], val]}


func attempt_crystal_fusion(cid: String, feed_count: int) -> Dictionary:
	if guild_rank != GuildRank.D:
		return {"ok": false, "msg": "Requires Guild Rank D (defeat the Quarry Ridge-Stalker)."}
	if not crystal_inventory.has(cid) or crystal_inventory[cid]["count"] < feed_count:
		return {"ok": false, "msg": "Need %d copies of this crystal to fuse." % feed_count}
	if crystal_inventory[cid]["tier"] >= 2:
		return {"ok": false, "msg": "Already Refined Tier II."}

	var fee := 80 if feed_count == 2 else 110
	if coins < fee:
		return {"ok": false, "msg": "Fusion fee requires %d Coin." % fee}

	var odds := 0.65 if feed_count == 2 else 0.85
	coins -= fee
	var c := AuraciteDB.get_crystal(cid)
	if randf() <= odds:
		crystal_inventory[cid]["count"] -= (feed_count - 1)
		crystal_inventory[cid]["tier"] = 2
		state_changed.emit()
		return {"ok": true, "msg": "FUSION SUCCESS! %s stabilized as Refined Tier II (+28%% potency, -20%% Heat)." % c["name"]}
	else:
		# Explicit risk: destabilization destroys ALL input crystals
		crystal_inventory[cid]["count"] -= feed_count
		if crystal_inventory[cid]["count"] <= 0:
			crystal_inventory.erase(cid)
			for sk in sockets.keys():
				if sockets[sk] == cid:
					sockets[sk] = ""
		state_changed.emit()
		return {"ok": false, "msg": "RESONANCE DESTABILIZED! All %d input %s crystals shattered." % [feed_count, c["name"]]}


func play_tavern_wager(bet: int) -> Dictionary:
	if guild_rank != GuildRank.D:
		return {"ok": false, "msg": "Tavern Dice tables open at Guild Rank D."}
	if coins < bet:
		return {"ok": false, "msg": "Need %d Coin to wager." % bet}
	coins -= bet
	var elunala_roll := randi_range(1, 6) + randi_range(1, 6)
	var house_roll := randi_range(1, 6) + randi_range(1, 6)
	if elunala_roll > house_roll:
		var prize := bet * 2
		coins += prize
		state_changed.emit()
		return {"ok": true, "msg": "Rolled %d vs Bram's %d — Won %d Coin!" % [elunala_roll, house_roll, prize]}
	elif elunala_roll == house_roll:
		coins += bet
		state_changed.emit()
		return {"ok": true, "msg": "Rolled %d vs Bram's %d — Push! Wager returned." % [elunala_roll, house_roll]}
	else:
		state_changed.emit()
		return {"ok": false, "msg": "Rolled %d vs Bram's %d — Lost %d Coin." % [elunala_roll, house_roll, bet]}


func complete_quarry_contract() -> bool:
	boss_defeated = true
	coins += 220
	auracite_shards += 8
	var promoted := false
	if guild_rank == GuildRank.E:
		guild_rank = GuildRank.D
		promoted = true
	contract_completed = true
	state_changed.emit()
	return promoted


func refill_quick_items() -> void:
	for k in quick_items.keys():
		quick_items[k]["count"] = quick_items[k]["max"]
	state_changed.emit()


func consume_quick_item(dir_key: String) -> String:
	if not quick_items.has(dir_key):
		return ""
	var item: Dictionary = quick_items[dir_key]
	if int(item["count"]) <= 0 or String(item["effect"]) == "":
		return ""
	item["count"] = int(item["count"]) - 1
	state_changed.emit()
	return String(item["effect"])
