extends Node
## Round-trip of settings.cfg including mouse, audio, volume, battle settings and both reticles.
## Run with:  godot --headless --path tank_game res://tests/test_settings.tscn -- --no-profile


func _ready() -> void:
	Game.settings_path = ProjectSettings.globalize_path("res://tests/settings_test_runner.cfg")
	if FileAccess.file_exists(Game.settings_path):
		DirAccess.remove_absolute(Game.settings_path)
	Game.player_name = "Teszt Játékos"
	Game.selected_tank = "t26"
	Game.quality = 2
	Game.mouse_sensitivity = 1.37
	Game.sniper_sensitivity = 0.77
	Game.master_volume = 0.8
	Game.sfx_volume = 0.6
	Game.engine_volume = 0.45
	Game.team_size = 5
	Game.difficulty = 2
	Game.crosshair_normal = Crosshair.defaults(false)
	Game.crosshair_normal["shape"] = "chevron"
	Game.crosshair_normal["color"] = Color(0.2, 0.4, 0.6, 1.0)
	Game.crosshair_normal["pen_color"] = false
	Game.crosshair_normal["size"] = 150.0
	Game.crosshair_normal["thickness"] = 3.0
	Game.crosshair_normal["opacity"] = 55.0
	Game.crosshair_normal["center_dot"] = false
	Game.crosshair_normal["center_size"] = 5.0
	Game.crosshair_normal["dispersion"] = "dashed"
	Game.crosshair_normal["dispersion_color_mode"] = "custom"
	Game.crosshair_normal["dispersion_color"] = Color(1.0, 0.2, 0.3, 1.0)
	Game.crosshair_normal["reload_arc"] = false
	Game.crosshair_normal["reload_pos"] = "below"
	Game.crosshair_normal["distance"] = true
	Game.crosshair_sniper = Crosshair.defaults(true)
	Game.crosshair_sniper["shape"] = "dot"
	Game.crosshair_sniper["size"] = 80.0
	Game.crosshair_sniper["distance"] = false
	Game.save_settings()
	assert(FileAccess.file_exists(Game.settings_path), "settings.cfg was not written")

	# Wipe in-memory state, then reload.
	Game.player_name = ""
	Game.selected_tank = "tiger"
	Game.quality = 0
	Game.mouse_sensitivity = 0.1
	Game.sniper_sensitivity = 0.1
	Game.master_volume = 0.0
	Game.sfx_volume = 0.0
	Game.engine_volume = 0.0
	Game.team_size = 3
	Game.difficulty = 0
	Game.crosshair_normal = {}
	Game.crosshair_sniper = {}
	Game.load_settings()
	assert(Game.player_name == "Teszt Játékos")
	assert(Game.selected_tank == "t26")
	assert(Game.quality == 2)
	assert(absf(Game.mouse_sensitivity - 1.37) < 0.001)
	assert(absf(Game.sniper_sensitivity - 0.77) < 0.001)
	assert(absf(Game.master_volume - 0.8) < 0.001)
	assert(absf(Game.sfx_volume - 0.6) < 0.001)
	assert(absf(Game.engine_volume - 0.45) < 0.001)
	assert(Game.team_size == 5 and Game.difficulty == 2)
	var n: Dictionary = Game.crosshair_normal
	assert(n["shape"] == "chevron" and n["color"] == Color(0.2, 0.4, 0.6, 1.0))
	assert(n["pen_color"] == false and n["size"] == 150.0 and n["thickness"] == 3.0)
	assert(n["opacity"] == 55.0 and n["center_dot"] == false and n["center_size"] == 5.0)
	assert(n["dispersion"] == "dashed" and n["dispersion_color_mode"] == "custom")
	assert(n["dispersion_color"] == Color(1.0, 0.2, 0.3, 1.0))
	assert(n["reload_arc"] == false and n["reload_pos"] == "below" and n["distance"] == true)
	var s: Dictionary = Game.crosshair_sniper
	assert(s["shape"] == "dot" and s["size"] == 80.0 and s["distance"] == false)
	DirAccess.remove_absolute(Game.settings_path)
	print("SETTINGS_TEST ok")
	get_tree().quit()
