extends Node
class_name AuraciteDB

## Authoritative registry of all prototype Auracite crystals across Elunala's
## 10-socket rig, plus dynamic Element x Attack Weapon Ultimate definitions.

enum SlotCategory {
	BOW_ELEMENT,
	BOW_ATTACK,
	DAGGER_DEFENSE,
	GLOVE_SPELL,
	BOOTS_TRAVERSAL,
	ARMOR_PASSIVE,
}

const SLOT_DEFINITIONS := [
	{"key": "bow_element", "label": "Bow · Element", "cat": SlotCategory.BOW_ELEMENT},
	{"key": "bow_attack", "label": "Bow · Attack Pattern", "cat": SlotCategory.BOW_ATTACK},
	{"key": "dagger_defense", "label": "Dagger · Defense", "cat": SlotCategory.DAGGER_DEFENSE},
	{"key": "glove_1", "label": "Left Glove · Skill 1", "cat": SlotCategory.GLOVE_SPELL},
	{"key": "glove_2", "label": "Left Glove · Skill 2", "cat": SlotCategory.GLOVE_SPELL},
	{"key": "glove_3", "label": "Left Glove · Skill 3", "cat": SlotCategory.GLOVE_SPELL},
	{"key": "boots", "label": "Boots · Traversal", "cat": SlotCategory.BOOTS_TRAVERSAL},
	{"key": "armor_1", "label": "Armor · Passive 1", "cat": SlotCategory.ARMOR_PASSIVE},
	{"key": "armor_2", "label": "Armor · Passive 2", "cat": SlotCategory.ARMOR_PASSIVE},
	{"key": "armor_3", "label": "Armor · Passive 3", "cat": SlotCategory.ARMOR_PASSIVE},
]

const CRYSTALS := {
	# --- Bow Elements (4) ---
	"elem_blaze": {
		"id": "elem_blaze", "name": "Blaze-Tuned Auracite", "cat": SlotCategory.BOW_ELEMENT,
		"element": "blaze", "color": Color(1.0, 0.42, 0.12), "price": 75,
		"desc": "Infuses arrows with Blaze ether, applying Scorch burn over time."
	},
	"elem_storm": {
		"id": "elem_storm", "name": "Storm-Tuned Auracite", "cat": SlotCategory.BOW_ELEMENT,
		"element": "storm", "color": Color(0.32, 0.82, 1.0), "price": 110,
		"desc": "Infuses arrows with Storm ether, arcing Shock lightning between foes."
	},
	"elem_frost": {
		"id": "elem_frost", "name": "Frost-Tuned Auracite", "cat": SlotCategory.BOW_ELEMENT,
		"element": "frost", "color": Color(0.68, 0.92, 1.0), "price": 85,
		"desc": "Infuses arrows with Frost ether, chilling and slowing targets."
	},
	"elem_stone": {
		"id": "elem_stone", "name": "Stone-Tuned Auracite", "cat": SlotCategory.BOW_ELEMENT,
		"element": "stone", "color": Color(0.84, 0.66, 0.34), "price": 85,
		"desc": "Infuses arrows with Stone ether, dealing heavy Posture stagger impact."
	},

	# --- Bow Attack Patterns (3) ---
	"atk_crescent": {
		"id": "atk_crescent", "name": "Crescent Cut Crystal", "cat": SlotCategory.BOW_ATTACK,
		"pattern": "crescent", "color": Color(0.95, 0.80, 0.38), "price": 75,
		"desc": "Fires a 3-arrow horizontal fan volley ideal for crowd sweeping."
	},
	"atk_piercer": {
		"id": "atk_piercer", "name": "Piercer Cut Crystal", "cat": SlotCategory.BOW_ATTACK,
		"pattern": "piercer", "color": Color(0.75, 0.94, 1.0), "price": 100,
		"desc": "Fires a hyper-velocity piercing rail bolt through lined-up foes."
	},
	"atk_crater": {
		"id": "atk_crater", "name": "Crater Cut Crystal", "cat": SlotCategory.BOW_ATTACK,
		"pattern": "crater", "color": Color(1.0, 0.56, 0.22), "price": 120,
		"desc": "Fires a high-impact explosive AoE arrow that blasts enemy Posture."
	},

	# --- Dagger Off-Hand Defenses (3) ---
	"dag_gale_vault": {
		"id": "dag_gale_vault", "name": "Gale-Vault Crystal", "cat": SlotCategory.DAGGER_DEFENSE,
		"color": Color(0.55, 0.95, 0.72), "price": 75,
		"desc": "Backflips swiftly out of melee range while firing a 3-arrow spread."
	},
	"dag_storm_riposte": {
		"id": "dag_storm_riposte", "name": "Storm-Riposte Crystal", "cat": SlotCategory.DAGGER_DEFENSE,
		"color": Color(0.36, 0.84, 1.0), "price": 110,
		"desc": "Tight melee parry that shocks and staggers attackers and refunds +1 Ether Cell."
	},
	"dag_stone_ward": {
		"id": "dag_stone_ward", "name": "Stone-Ward Crystal", "cat": SlotCategory.DAGGER_DEFENSE,
		"color": Color(0.86, 0.68, 0.36), "price": 95,
		"desc": "Projects a brief directional kinetic barrier absorbing 1 hit into Conduit Heat."
	},

	# --- Left Glove Active Spells (5) ---
	"spell_ether_bolt": {
		"id": "spell_ether_bolt", "name": "Ether Bolt", "cat": SlotCategory.GLOVE_SPELL,
		"cells": 1, "heat": 14.0, "cd": 1.0, "color": Color(0.52, 0.86, 1.0), "price": 60,
		"desc": "1 Cell · Pierces 2 foes & applies Aether Mark (+30% dmg; Crits/Storm/Blaze detonate)."
	},
	"spell_storm_arc": {
		"id": "spell_storm_arc", "name": "Storm Arc", "cat": SlotCategory.GLOVE_SPELL,
		"cells": 2, "heat": 26.0, "cd": 2.4, "color": Color(0.30, 0.82, 1.0), "price": 95,
		"desc": "2 Cells · Chains 3D lightning across 5 foes & detonates Scorch into Overload."
	},
	"spell_blaze_flare": {
		"id": "spell_blaze_flare", "name": "Blaze Flare", "cat": SlotCategory.GLOVE_SPELL,
		"cells": 2, "heat": 38.0, "cd": 2.8, "color": Color(1.0, 0.44, 0.12), "price": 95,
		"desc": "2 Cells · 6.6m scorching flame cone; triggers Thermal Shatter on Chilled foes."
	},
	"spell_stone_aegis": {
		"id": "spell_stone_aegis", "name": "Stone Aegis", "cat": SlotCategory.GLOVE_SPELL,
		"cells": 2, "heat": 16.0, "cd": 4.0, "color": Color(0.86, 0.68, 0.36), "price": 95,
		"desc": "2 Cells · 2-hit orbital rune dome blocking attacks (+1 Cell each) & interrupts foes."
	},
	"spell_verdure_mend": {
		"id": "spell_verdure_mend", "name": "Verdure Mend", "cat": SlotCategory.GLOVE_SPELL,
		"cells": 2, "heat": 14.0, "cd": 6.0, "color": Color(0.45, 0.92, 0.56), "price": 100,
		"desc": "2 Cells · Restores 40 HP, vents -28% Heat & creates a healing/slowing Sanctuary."
	},

	# --- Boots Traversal Skills (2) ---
	"boot_gale_step": {
		"id": "boot_gale_step", "name": "Gale-Step Greaves", "cat": SlotCategory.BOOTS_TRAVERSAL,
		"cells": 1, "cd": 1.8, "color": Color(0.55, 0.96, 0.78), "price": 80,
		"desc": "1 Cell: Horizontal air/ground dash with brief invulnerability frames."
	},
	"boot_stone_drop": {
		"id": "boot_stone_drop", "name": "Stone-Drop Greaves", "cat": SlotCategory.BOOTS_TRAVERSAL,
		"cells": 1, "cd": 2.2, "color": Color(0.88, 0.68, 0.34), "price": 95,
		"desc": "1 Cell: Fast mid-air slam creating a radial Posture stagger wave on landing."
	},

	# --- Armor Passives (4) ---
	"pas_thermal_reg": {
		"id": "pas_thermal_reg", "name": "Thermal Regulator", "cat": SlotCategory.ARMOR_PASSIVE,
		"color": Color(0.62, 0.88, 1.0), "price": 80,
		"desc": "+40% faster Conduit Heat cooling & 1.2s shorter Overload lockout."
	},
	"pas_overcharge_cap": {
		"id": "pas_overcharge_cap", "name": "Overcharge Capacitor", "cat": SlotCategory.ARMOR_PASSIVE,
		"color": Color(1.0, 0.68, 0.16), "price": 115,
		"desc": "+25% Weapon damage & 1.8x Ultimate charge in the 80%–99% Heat window."
	},
	"pas_kinetic_siphon": {
		"id": "pas_kinetic_siphon", "name": "Kinetic Siphon", "cat": SlotCategory.ARMOR_PASSIVE,
		"color": Color(0.40, 0.86, 1.0), "price": 90,
		"desc": "Grants bonus Ether Cell energy on Dagger maneuvers & Wall Bounces."
	},
	"pas_gale_weave": {
		"id": "pas_gale_weave", "name": "Gale-Weave Lining", "cat": SlotCategory.ARMOR_PASSIVE,
		"color": Color(0.55, 0.96, 0.78), "price": 90,
		"desc": "Grants +22% move speed for 2.5s after Boot skills or Wall Bounces."
	},
}

const ULTIMATE_MATRIX := {
	"blaze|crescent": {"name": "Phoenix Fan", "desc": "Wide airborne Blaze-arrow spread that scorches the battlefield."},
	"storm|crescent": {"name": "Static Scatter", "desc": "Wide Storm-arrow volley chaining lightning across the basin."},
	"frost|crescent": {"name": "Frostbite Fan", "desc": "Wide Frost-arrow spread chilling and shattering enemy lines."},
	"stone|crescent": {"name": "Quake Fan", "desc": "Heavy Stone-arrow spread breaking Posture across frontal foes."},
	"blaze|piercer":  {"name": "Solar Lance", "desc": "Hyper-velocity Blaze piercing beam vaporizing all in a line."},
	"storm|piercer":  {"name": "Railgun Arc", "desc": "Hyper-velocity Storm rail beam with instant shock detonation."},
	"frost|piercer":  {"name": "Absolute Zero Shot", "desc": "Hyper-velocity Frost lance piercing and deep-freezing targets."},
	"stone|piercer":  {"name": "Titan Spear", "desc": "Hyper-velocity Stone lance delivering massive Posture break."},
	"blaze|crater":   {"name": "Ember Hail", "desc": "Targeted Blaze sky-volley carpeting the zone in explosions."},
	"storm|crater":   {"name": "Stormcloud Barrage", "desc": "Targeted Storm sky-volley raining arcing thunder strikes."},
	"frost|crater":   {"name": "Blizzard Hail", "desc": "Targeted Frost sky-volley freezing an entire radius."},
	"stone|crater":   {"name": "Meteor Shatter", "desc": "Targeted Stone sky-volley crushing enemy carapace & Posture."},
}


static func get_crystal(cid: String) -> Dictionary:
	return CRYSTALS.get(cid, {})


static func get_crystals_for_category(cat: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for cid in CRYSTALS.keys():
		var c: Dictionary = CRYSTALS[cid]
		if c["cat"] == cat:
			out.append(c)
	return out


static func get_ultimate_info(elem_cid: String, atk_cid: String) -> Dictionary:
	var ec := get_crystal(elem_cid)
	var ac := get_crystal(atk_cid)
	var elem: String = ec.get("element", "blaze")
	var pat: String = ac.get("pattern", "crescent")
	var key := "%s|%s" % [elem, pat]
	var base: Dictionary = ULTIMATE_MATRIX.get(key, {"name": "Arcane Convergence", "desc": "Unleashes combined Bow Auracite resonance."})
	return {
		"name": base["name"],
		"desc": base["desc"],
		"element": elem,
		"pattern": pat,
		"color": ec.get("color", Color(1.0, 0.72, 0.22)),
	}
