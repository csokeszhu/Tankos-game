extends RefCounted
## Static tank and module catalog for the development tree described in
## docs/FEJLESZTESI_FA_TERV.md. Game exposes these tables and builds ready-to-use specs
## from a tank id plus the player's loadout.

const SLOT_LABELS := {"gun": "Löveg", "turret": "Torony", "engine": "Motor", "tracks": "Lánctalp"}
const BASE_LOADOUT := {"gun": "gun1", "turret": "turretA", "engine": "engineA", "tracks": "tracksA"}
const BASE_MODULES := ["gun1", "turretA", "engineA", "tracksA"]
const STARTER_TANKS := ["pz1", "t26", "tiger", "t34"]
const SPECIAL_TANKS := ["tiger", "t34"]
const TANK_TREE := {"de": ["pz1", "pz2", "pz3"], "su": ["t26", "bt5", "t28"]}

## Module research/premium rules (IDs match the values used in a loadout).
const MODULE_PREREQS := {
	"gun2": [],
	"engineB": [],
	"tracksB": [],
	"turretB": ["tracksB"],
	"gun3": ["turretB"],
}
const MODULE_COSTS := {
	1: {
		"gun2": {"xp": 900, "silver": 3000},
		"tracksB": {"xp": 700, "silver": 2000},
		"engineB": {"xp": 800, "silver": 2500},
		"turretB": {"xp": 1200, "silver": 4000},
		"gun3": {"xp": 1500, "silver": 6000},
	},
	2: {
		"gun2": {"xp": 1800, "silver": 8000},
		"tracksB": {"xp": 1400, "silver": 5000},
		"engineB": {"xp": 1600, "silver": 6500},
		"turretB": {"xp": 2200, "silver": 10000},
		"gun3": {"xp": 2800, "silver": 15000},
	},
	3: {
		"gun2": {"xp": 3000, "silver": 18000},
		"tracksB": {"xp": 2500, "silver": 12000},
		"engineB": {"xp": 2800, "silver": 15000},
		"turretB": {"xp": 3800, "silver": 24000},
		"gun3": {"xp": 4500, "silver": 35000},
	},
}

const TANK_BASE := {
	"tiger": {
		"id": "tiger", "name": "Tiger I", "nation": "Németország", "nation_id": "de",
		"tier": 0, "special": true, "role": "heavy", "role_label": "nehéz harckocsi",
		"model": "res://assets/tanks/tiger/tiger.glb", "data": "res://assets/tanks/tiger/tiger.json",
		"hp": 1500.0, "damage": 220.0, "pen": 165.0, "caliber": 88.0, "reload": 6.6,
		"shell_speed": 810.0, "aim_time": 2.3, "dispersion": 0.34,
		"fwd_speed": 40.0, "rev_speed": 12.0, "accel": 2.0,
		"hull_traverse": 26.0, "turret_traverse": 24.0, "elev_min": -8.0, "elev_max": 15.0,
		"view_range": 380.0, "recoil": 0.42, "moving_dispersion_mult": 1.0,
		"armor": {
			"hull": {"front": 100.0, "side": 80.0, "rear": 80.0, "roof": 25.0},
			"turret": {"front": 100.0, "side": 80.0, "rear": 80.0, "roof": 25.0},
			"mantlet": {"front": 120.0, "side": 100.0, "rear": 80.0, "roof": 100.0},
		},
		"engine_pitch": 0.85, "gun_sound": "shot_heavy",
		"desc": "Vastag, közel függőleges páncél, pontos 8,8 cm-es löveg. Lassú, de szemből nagyon nehéz átütni. Állj be szögben (\"sidescrape\"), és használd ki a páncélod.",
	},
	"t34": {
		"id": "t34", "name": "T-34-85", "nation": "Szovjetunió", "nation_id": "su",
		"tier": 0, "special": true, "role": "medium", "role_label": "közepes harckocsi",
		"model": "res://assets/tanks/t34/t34.glb", "data": "res://assets/tanks/t34/t34.json",
		"hp": 1200.0, "damage": 180.0, "pen": 145.0, "caliber": 85.0, "reload": 4.3,
		"shell_speed": 800.0, "aim_time": 2.3, "dispersion": 0.40,
		"fwd_speed": 54.0, "rev_speed": 16.0, "accel": 3.2,
		"hull_traverse": 42.0, "turret_traverse": 40.0, "elev_min": -5.0, "elev_max": 22.0,
		"view_range": 360.0, "recoil": 0.34, "moving_dispersion_mult": 1.0,
		"armor": {
			"hull": {"front": 45.0, "side": 45.0, "rear": 40.0, "roof": 20.0},
			"turret": {"front": 90.0, "side": 75.0, "rear": 52.0, "roof": 20.0},
			"mantlet": {"front": 90.0, "side": 75.0, "rear": 52.0, "roof": 90.0},
		},
		"engine_pitch": 1.0, "gun_sound": "shot_medium",
		"desc": "Gyors és fordulékony, döntött páncéllal. Kerüld a Tiger homlokát, oldalazz be, és lőj oldalba vagy hátba - a gyors újratöltés a fegyvered.",
	},
	"pz1": {
		"id": "pz1", "name": "Pz.Kpfw. I", "nation": "Németország", "nation_id": "de",
		"tier": 1, "special": false, "role": "scout", "role_label": "gyors felderítő",
		"model": "res://assets/tanks/pz1/pz1.glb", "data": "res://assets/tanks/pz1/pz1.json",
		"hp": 260.0, "damage": 30.0, "pen": 18.0, "caliber": 8.0, "reload": 1.1,
		"shell_speed": 800.0, "aim_time": 1.5, "dispersion": 0.50,
		"fwd_speed": 40.0, "rev_speed": 14.0, "accel": 2.6,
		"hull_traverse": 40.0, "turret_traverse": 44.0, "elev_min": -10.0, "elev_max": 20.0,
		"view_range": 270.0, "recoil": 0.03, "moving_dispersion_mult": 1.0,
		"armor": {
			"hull": {"front": 13.0, "side": 13.0, "rear": 13.0, "roof": 8.0},
			"turret": {"front": 13.0, "side": 13.0, "rear": 13.0, "roof": 8.0},
			"mantlet": {"front": 13.0, "side": 13.0, "rear": 13.0, "roof": 8.0},
		},
		"engine_pitch": 1.0, "gun_sound": "shot_medium",
		"desc": "Az 1934-es kiképző harckocsi két géppuskával. A Wehrmacht első sorozatgyártott tankja volt, Lengyelországban és Franciaországban harcolt.",
	},
	"pz2": {
		"id": "pz2", "name": "Pz.Kpfw. II", "nation": "Németország", "nation_id": "de",
		"tier": 2, "special": false, "role": "medium", "role_label": "könnyű harckocsi",
		"model": "res://assets/tanks/pz2/pz2.glb", "data": "res://assets/tanks/pz2/pz2.json",
		"hp": 420.0, "damage": 50.0, "pen": 30.0, "caliber": 20.0, "reload": 1.7,
		"shell_speed": 830.0, "aim_time": 1.7, "dispersion": 0.45,
		"fwd_speed": 40.0, "rev_speed": 15.0, "accel": 2.6,
		"hull_traverse": 38.0, "turret_traverse": 38.0, "elev_min": -9.0, "elev_max": 20.0,
		"view_range": 300.0, "recoil": 0.06, "moving_dispersion_mult": 1.0,
		"armor": {
			"hull": {"front": 30.0, "side": 15.0, "rear": 15.0, "roof": 10.0},
			"turret": {"front": 15.0, "side": 15.0, "rear": 15.0, "roof": 10.0},
			"mantlet": {"front": 15.0, "side": 15.0, "rear": 15.0, "roof": 10.0},
		},
		"research": {"xp": 4500, "silver": 45000, "from": "pz1"},
		"engine_pitch": 1.0, "gun_sound": "shot_medium",
		"desc": "Az 1936-os könnyű harckocsi 2 cm-es gépágyúval, az 1939–41-es hadjáratok gerince.",
	},
	"pz3": {
		"id": "pz3", "name": "Pz.Kpfw. III", "nation": "Németország", "nation_id": "de",
		"tier": 3, "special": false, "role": "medium", "role_label": "közepes harckocsi",
		"model": "res://assets/tanks/pz3/pz3.glb", "data": "res://assets/tanks/pz3/pz3.json",
		"hp": 660.0, "damage": 70.0, "pen": 58.0, "caliber": 37.0, "reload": 2.4,
		"shell_speed": 745.0, "aim_time": 1.9, "dispersion": 0.38,
		"fwd_speed": 40.0, "rev_speed": 13.0, "accel": 2.4,
		"hull_traverse": 36.0, "turret_traverse": 32.0, "elev_min": -10.0, "elev_max": 20.0,
		"view_range": 330.0, "recoil": 0.12, "moving_dispersion_mult": 1.0,
		"armor": {
			"hull": {"front": 30.0, "side": 30.0, "rear": 21.0, "roof": 16.0},
			"turret": {"front": 30.0, "side": 30.0, "rear": 30.0, "roof": 10.0},
			"mantlet": {"front": 30.0, "side": 30.0, "rear": 30.0, "roof": 10.0},
		},
		"research": {"xp": 9000, "silver": 160000, "from": "pz2"},
		"engine_pitch": 1.0, "gun_sound": "shot_medium",
		"desc": "A háromfős toronnyal és torziós rugózással a háború egyik legfontosabb német közepes harckocsija.",
	},
	"t26": {
		"id": "t26", "name": "T-26", "nation": "Szovjetunió", "nation_id": "su",
		"tier": 1, "special": false, "role": "medium", "role_label": "könnyű harckocsi",
		"model": "res://assets/tanks/t26/t26.glb", "data": "res://assets/tanks/t26/t26.json",
		"hp": 280.0, "damage": 45.0, "pen": 30.0, "caliber": 37.0, "reload": 2.0,
		"shell_speed": 820.0, "aim_time": 1.8, "dispersion": 0.44,
		"fwd_speed": 30.0, "rev_speed": 10.0, "accel": 2.0,
		"hull_traverse": 34.0, "turret_traverse": 32.0, "elev_min": -6.0, "elev_max": 22.0,
		"view_range": 280.0, "recoil": 0.10, "moving_dispersion_mult": 1.0,
		"armor": {
			"hull": {"front": 15.0, "side": 15.0, "rear": 15.0, "roof": 10.0},
			"turret": {"front": 15.0, "side": 15.0, "rear": 15.0, "roof": 10.0},
			"mantlet": {"front": 15.0, "side": 15.0, "rear": 15.0, "roof": 10.0},
		},
		"engine_pitch": 1.0, "gun_sound": "shot_medium",
		"desc": "A Vickers 6 tonnás licencváltozata, az 1930-as évek legnagyobb számban gyártott tankja. Harcolt Spanyolországban, Finnországban és 1941-ben.",
	},
	"bt5": {
		"id": "bt5", "name": "BT-5", "nation": "Szovjetunió", "nation_id": "su",
		"tier": 2, "special": false, "role": "scout", "role_label": "gyors felderítő",
		"model": "res://assets/tanks/bt5/bt5.glb", "data": "res://assets/tanks/bt5/bt5.json",
		"hp": 400.0, "damage": 60.0, "pen": 42.0, "caliber": 45.0, "reload": 2.5,
		"shell_speed": 760.0, "aim_time": 1.9, "dispersion": 0.42,
		"fwd_speed": 52.0, "rev_speed": 18.0, "accel": 3.4,
		"hull_traverse": 40.0, "turret_traverse": 36.0, "elev_min": -8.0, "elev_max": 25.0,
		"view_range": 290.0, "recoil": 0.14, "moving_dispersion_mult": 1.0,
		"armor": {
			"hull": {"front": 13.0, "side": 13.0, "rear": 10.0, "roof": 10.0},
			"turret": {"front": 13.0, "side": 13.0, "rear": 13.0, "roof": 10.0},
			"mantlet": {"front": 13.0, "side": 13.0, "rear": 13.0, "roof": 10.0},
		},
		"research": {"xp": 4500, "silver": 45000, "from": "t26"},
		"engine_pitch": 1.0, "gun_sound": "shot_medium",
		"desc": "A Christie-féle „gyorstank”: nagy futógörgők, nagyon gyors, vékony páncél. Hátul van a hajtókerék, elöl a vezetőkerék.",
	},
	"t28": {
		"id": "t28", "name": "T-28", "nation": "Szovjetunió", "nation_id": "su",
		"tier": 3, "special": false, "role": "medium", "role_label": "közepes harckocsi",
		"model": "res://assets/tanks/t28/t28.glb", "data": "res://assets/tanks/t28/t28.json",
		"hp": 700.0, "damage": 140.0, "pen": 40.0, "caliber": 76.0, "reload": 5.0,
		"shell_speed": 380.0, "aim_time": 2.4, "dispersion": 0.52,
		"fwd_speed": 40.0, "rev_speed": 12.0, "accel": 2.0,
		"hull_traverse": 28.0, "turret_traverse": 30.0, "elev_min": -6.0, "elev_max": 25.0,
		"view_range": 340.0, "recoil": 0.22, "moving_dispersion_mult": 1.0,
		"armor": {
			"hull": {"front": 30.0, "side": 20.0, "rear": 20.0, "roof": 10.0},
			"turret": {"front": 20.0, "side": 20.0, "rear": 20.0, "roof": 15.0},
			"mantlet": {"front": 20.0, "side": 20.0, "rear": 20.0, "roof": 15.0},
		},
		"research": {"xp": 9000, "silver": 160000, "from": "bt5"},
		"engine_pitch": 1.0, "gun_sound": "shot_heavy",
		"desc": "A háromtornyos közepes harckocsi: egy 76 mm-es főtorony és két géppuskás melléktorony. Hosszú, sok görgőjű, oldalszoknyás futóművel.",
	},
}

const MODULES := {
	"pz1": {
		"guns": {
			"gun1": {"name": "2× 7,92 mm MG 13", "damage": 30.0, "pen": 18.0, "caliber": 8.0, "reload": 1.1,
				"shell_speed": 800.0, "aim_time": 1.5, "dispersion": 0.50, "recoil": 0.03,
				"gun_sound": "shot_medium", "turrets": ["A", "B"]},
			"gun2": {"name": "2 cm KwK 30 L/55", "damage": 45.0, "pen": 28.0, "caliber": 20.0, "reload": 1.9,
				"shell_speed": 830.0, "aim_time": 1.7, "dispersion": 0.46, "recoil": 0.06,
				"gun_sound": "shot_medium", "turrets": ["A", "B"]},
			"gun3": {"name": "2 cm Breda 35", "damage": 50.0, "pen": 36.0, "caliber": 20.0, "reload": 2.1,
				"shell_speed": 840.0, "aim_time": 1.7, "dispersion": 0.44, "recoil": 0.06,
				"gun_sound": "shot_medium", "turrets": ["B"]},
		},
		"turrets": {
			"turretA": {"name": "Ausf. A", "hp": 260.0,
				"armor": {"front": 13.0, "side": 13.0, "rear": 13.0, "roof": 8.0},
				"turret_traverse": 44.0, "view_range": 270.0},
			"turretB": {"name": "Ausf. B (Breda)", "hp": 290.0,
				"armor": {"front": 13.0, "side": 13.0, "rear": 13.0, "roof": 8.0},
				"turret_traverse": 50.0, "view_range": 290.0},
		},
		"engines": {
			"engineA": {"name": "Krupp M 305", "fwd_speed": 40.0, "accel": 2.6, "engine_pitch": 1.0},
			"engineB": {"name": "Maybach NL 38 TR", "fwd_speed": 46.0, "accel": 3.2, "engine_pitch": 1.08},
		},
		"tracks": {
			"tracksA": {"name": "Ausf. A", "hull_traverse": 40.0, "moving_dispersion_mult": 1.0},
			"tracksB": {"name": "Ausf. B", "hull_traverse": 46.0, "moving_dispersion_mult": 0.9},
		},
	},
	"pz2": {
		"guns": {
			"gun1": {"name": "2 cm KwK 30 L/55", "damage": 50.0, "pen": 30.0, "caliber": 20.0, "reload": 1.7,
				"shell_speed": 830.0, "aim_time": 1.7, "dispersion": 0.45, "recoil": 0.06,
				"gun_sound": "shot_medium", "turrets": ["A", "B"]},
			"gun2": {"name": "2 cm KwK 38 L/55", "damage": 55.0, "pen": 40.0, "caliber": 20.0, "reload": 1.6,
				"shell_speed": 900.0, "aim_time": 1.6, "dispersion": 0.42, "recoil": 0.06,
				"gun_sound": "shot_medium", "turrets": ["A", "B"]},
			"gun3": {"name": "3,7 cm KwK 36 L/46,5", "damage": 70.0, "pen": 56.0, "caliber": 37.0, "reload": 2.6,
				"shell_speed": 745.0, "aim_time": 1.9, "dispersion": 0.40, "recoil": 0.12,
				"gun_sound": "shot_medium", "turrets": ["B"]},
		},
		"turrets": {
			"turretA": {"name": "Ausf. c", "hp": 420.0,
				"armor": {"front": 15.0, "side": 15.0, "rear": 15.0, "roof": 10.0},
				"turret_traverse": 38.0, "view_range": 300.0},
			"turretB": {"name": "Ausf. F", "hp": 460.0,
				"armor": {"front": 30.0, "side": 15.0, "rear": 15.0, "roof": 10.0},
				"turret_traverse": 42.0, "view_range": 320.0},
		},
		"engines": {
			"engineA": {"name": "Maybach HL 62 TR", "fwd_speed": 40.0, "accel": 2.6, "engine_pitch": 1.0},
			"engineB": {"name": "Maybach HL 66 P", "fwd_speed": 44.0, "accel": 3.0, "engine_pitch": 1.06},
		},
		"tracks": {
			"tracksA": {"name": "Ausf. c", "hull_traverse": 38.0, "moving_dispersion_mult": 1.0},
			"tracksB": {"name": "Ausf. F", "hull_traverse": 44.0, "moving_dispersion_mult": 1.0},
		},
	},
	"pz3": {
		"guns": {
			"gun1": {"name": "3,7 cm KwK 36 L/46,5", "damage": 70.0, "pen": 58.0, "caliber": 37.0, "reload": 2.4,
				"shell_speed": 745.0, "aim_time": 1.9, "dispersion": 0.38, "recoil": 0.12,
				"gun_sound": "shot_medium", "turrets": ["A", "B"]},
			"gun2": {"name": "5 cm KwK 38 L/42", "damage": 100.0, "pen": 70.0, "caliber": 50.0, "reload": 3.2,
				"shell_speed": 685.0, "aim_time": 2.0, "dispersion": 0.40, "recoil": 0.18,
				"gun_sound": "shot_medium", "turrets": ["A", "B"]},
			"gun3": {"name": "5 cm KwK 39 L/60", "damage": 100.0, "pen": 90.0, "caliber": 50.0, "reload": 3.4,
				"shell_speed": 835.0, "aim_time": 2.0, "dispersion": 0.36, "recoil": 0.20,
				"gun_sound": "shot_medium", "turrets": ["B"]},
		},
		"turrets": {
			"turretA": {"name": "Ausf. E", "hp": 660.0,
				"armor": {"front": 30.0, "side": 30.0, "rear": 30.0, "roof": 10.0},
				"turret_traverse": 32.0, "view_range": 330.0},
			"turretB": {"name": "Ausf. J", "hp": 720.0,
				"armor": {"front": 57.0, "side": 30.0, "rear": 30.0, "roof": 10.0},
				"turret_traverse": 36.0, "view_range": 350.0},
		},
		"engines": {
			"engineA": {"name": "Maybach HL 120 TR", "fwd_speed": 40.0, "accel": 2.4, "engine_pitch": 1.0},
			"engineB": {"name": "Maybach HL 120 TRM", "fwd_speed": 42.0, "accel": 2.9, "engine_pitch": 1.06},
		},
		"tracks": {
			"tracksA": {"name": "Ausf. E (38 cm)", "hull_traverse": 36.0, "moving_dispersion_mult": 1.0},
			"tracksB": {"name": "Ausf. J (40 cm)", "hull_traverse": 40.0, "moving_dispersion_mult": 0.9},
		},
	},
	"t26": {
		"guns": {
			"gun1": {"name": "37 mm B-3 (5K)", "damage": 45.0, "pen": 30.0, "caliber": 37.0, "reload": 2.0,
				"shell_speed": 820.0, "aim_time": 1.8, "dispersion": 0.44, "recoil": 0.10,
				"gun_sound": "shot_medium", "turrets": ["A", "B"]},
			"gun2": {"name": "45 mm 20K 1932", "damage": 55.0, "pen": 38.0, "caliber": 45.0, "reload": 2.6,
				"shell_speed": 760.0, "aim_time": 1.9, "dispersion": 0.43, "recoil": 0.14,
				"gun_sound": "shot_medium", "turrets": ["A", "B"]},
			"gun3": {"name": "45 mm 20K 1938", "damage": 55.0, "pen": 44.0, "caliber": 45.0, "reload": 2.4,
				"shell_speed": 760.0, "aim_time": 1.8, "dispersion": 0.40, "recoil": 0.14,
				"gun_sound": "shot_medium", "turrets": ["B"]},
		},
		"turrets": {
			"turretA": {"name": "1933 (hengeres)", "hp": 280.0,
				"armor": {"front": 15.0, "side": 15.0, "rear": 15.0, "roof": 10.0},
				"turret_traverse": 32.0, "view_range": 280.0},
			"turretB": {"name": "1937 (kúpos)", "hp": 310.0,
				"armor": {"front": 20.0, "side": 20.0, "rear": 15.0, "roof": 10.0},
				"turret_traverse": 36.0, "view_range": 300.0},
		},
		"engines": {
			"engineA": {"name": "GAZ T-26", "fwd_speed": 30.0, "accel": 2.0, "engine_pitch": 1.0},
			"engineB": {"name": "T-26 erősített", "fwd_speed": 33.0, "accel": 2.4, "engine_pitch": 1.06},
		},
		"tracks": {
			"tracksA": {"name": "1933", "hull_traverse": 34.0, "moving_dispersion_mult": 1.0},
			"tracksB": {"name": "1939-es megerősített", "hull_traverse": 38.0, "moving_dispersion_mult": 1.0},
		},
	},
	"bt5": {
		"guns": {
			"gun1": {"name": "45 mm 20K 1932", "damage": 60.0, "pen": 42.0, "caliber": 45.0, "reload": 2.5,
				"shell_speed": 760.0, "aim_time": 1.9, "dispersion": 0.42, "recoil": 0.14,
				"gun_sound": "shot_medium", "turrets": ["A", "B"]},
			"gun2": {"name": "45 mm 20K 1934", "damage": 60.0, "pen": 50.0, "caliber": 45.0, "reload": 2.3,
				"shell_speed": 760.0, "aim_time": 1.8, "dispersion": 0.40, "recoil": 0.14,
				"gun_sound": "shot_medium", "turrets": ["A", "B"]},
			"gun3": {"name": "76 mm KT-28", "damage": 140.0, "pen": 38.0, "caliber": 76.0, "reload": 5.5,
				"shell_speed": 380.0, "aim_time": 2.4, "dispersion": 0.55, "recoil": 0.22,
				"gun_sound": "shot_heavy", "turrets": ["B"]},
		},
		"turrets": {
			"turretA": {"name": "BT-5", "hp": 400.0,
				"armor": {"front": 13.0, "side": 13.0, "rear": 13.0, "roof": 10.0},
				"turret_traverse": 36.0, "view_range": 290.0},
			"turretB": {"name": "BT-5 erősített", "hp": 440.0,
				"armor": {"front": 20.0, "side": 15.0, "rear": 13.0, "roof": 10.0},
				"turret_traverse": 40.0, "view_range": 310.0},
		},
		"engines": {
			"engineA": {"name": "M-5", "fwd_speed": 52.0, "accel": 3.4, "engine_pitch": 1.0},
			"engineB": {"name": "M-17T", "fwd_speed": 58.0, "accel": 4.0, "engine_pitch": 1.08},
		},
		"tracks": {
			"tracksA": {"name": "BT-5", "hull_traverse": 40.0, "moving_dispersion_mult": 1.0},
			"tracksB": {"name": "BT-5 erősített", "hull_traverse": 46.0, "moving_dispersion_mult": 1.0},
		},
	},
	"t28": {
		"guns": {
			"gun1": {"name": "76 mm KT-28", "damage": 140.0, "pen": 40.0, "caliber": 76.0, "reload": 5.0,
				"shell_speed": 380.0, "aim_time": 2.4, "dispersion": 0.52, "recoil": 0.22,
				"gun_sound": "shot_heavy", "turrets": ["A", "B"]},
			"gun2": {"name": "76 mm L-10", "damage": 140.0, "pen": 68.0, "caliber": 76.0, "reload": 4.6,
				"shell_speed": 555.0, "aim_time": 2.2, "dispersion": 0.45, "recoil": 0.26,
				"gun_sound": "shot_heavy", "turrets": ["A", "B"]},
			"gun3": {"name": "57 mm ZiS-4", "damage": 95.0, "pen": 98.0, "caliber": 57.0, "reload": 3.0,
				"shell_speed": 990.0, "aim_time": 2.0, "dispersion": 0.34, "recoil": 0.18,
				"gun_sound": "shot_medium", "turrets": ["B"]},
		},
		"turrets": {
			"turretA": {"name": "1934 (elliptikus)", "hp": 700.0,
				"armor": {"front": 20.0, "side": 20.0, "rear": 20.0, "roof": 15.0},
				"turret_traverse": 30.0, "view_range": 340.0},
			"turretB": {"name": "1940 (kúpos)", "hp": 760.0,
				"armor": {"front": 50.0, "side": 20.0, "rear": 20.0, "roof": 15.0},
				"turret_traverse": 34.0, "view_range": 360.0},
		},
		"engines": {
			"engineA": {"name": "M-17L", "fwd_speed": 40.0, "accel": 2.0, "engine_pitch": 1.0},
			"engineB": {"name": "M-17T", "fwd_speed": 43.0, "accel": 2.4, "engine_pitch": 1.06},
		},
		"tracks": {
			"tracksA": {"name": "T-28", "hull_traverse": 28.0, "moving_dispersion_mult": 1.0},
			"tracksB": {"name": "T-28 erősített", "hull_traverse": 32.0, "moving_dispersion_mult": 1.0},
		},
	},
}
