extends Node
## Server profile store (always-on server) regression test: accounts, passwords, sessions, game actions and
## persistence. Uses a temporary data folder inside the project, removed at the end.
## Run with:  godot --headless --path tank_game res://tests/test_server_profile.tscn -- --no-profile


func _ready() -> void:
	var dir := ProjectSettings.globalize_path("res://tests/_server_profile_test_data")
	_wipe(dir)
	var store := ProfileStore.new()
	assert(store.open(dir) == "")
	var local_before: Dictionary = Game.profile.duplicate(true)

	# accounts
	var acc_name := "Vad" + char(0xE1) + "sz 1"
	var r := store.register(acc_name, "titok1")
	assert(r.ok, "register should succeed: %s" % str(r))
	var id := str(r.id)
	var token := str(r.token)
	assert(store.session_account(token) == id)
	assert(not store.register(acc_name.to_upper(), "masik1").ok, "names are unique, case-insensitive")
	assert(not store.register("ab", "titok1").ok, "too short name")
	assert(not store.register("[BOT] Wolf", "titok1").ok, "bot-like names are refused")
	assert(not store.register("Valaki", "123").ok, "too short password")
	assert(not store.login(acc_name, "rossz").ok, "wrong password")
	var r2 := store.login(acc_name.to_lower(), "titok1")
	assert(r2.ok and str(r2.id) == id, "login is case-insensitive on the name")
	var stored: Dictionary = store.accounts[id]
	assert(not str(stored).contains("titok1"), "the password itself is never stored")
	print("SERVER_PROFILE_TEST accounts ok")

	# a fresh account gets the normal starting profile
	var p := store.profile_of(id)
	assert(int(p.silver) == 20000)
	assert(bool(p.tanks.pz1.owned) and bool(p.tanks.t26.owned) and not bool(p.tanks.pz2.owned))

	# game actions run with the shared Game rules
	var a := store.action(id, "battle_reward", ["pz1", {"damage": 1000.0, "assisted": 200.0, "blocked": 100.0,
		"kills": 2, "shots": 4, "capture_defense": 0, "hp": 200.0, "max_hp": 260.0}, "win"])
	assert(a.ok and int(a.reward.tank_xp) == 1155, "reward: %s" % str(a))
	assert(not store.action(id, "battle_reward", ["pz1", {"damage": 1000.0}, "win"]).ok, "rewards are rate limited")
	assert(store.action(id, "research_module", ["pz1", "tracksB"]).ok)
	assert(not store.action(id, "research_module", ["pz1", "gun3"]).ok, "prerequisites still apply")
	assert(store.action(id, "buy_module", ["pz1", "tracksB"]).ok)
	assert(store.action(id, "set_loadout_slot", ["pz1", "tracks", "tracksB"]).ok)
	assert(not store.action(id, "hack", []).ok)
	var huge := store.action(id, "battle_reward", ["pz1", {"damage": 1e9, "kills": 99}, "win"])
	assert(not huge.ok, "still rate limited")
	assert(Game.profile == local_before, "the store must not leak an account profile into the local one")
	print("SERVER_PROFILE_TEST actions ok")

	# everything survives a restart of the server
	var again := ProfileStore.new()
	assert(again.open(dir) == "")
	assert(again.session_account(token) == id, "sessions persist")
	var p2 := again.profile_of(id)
	assert(p2.tanks.pz1.loadout.tracks == "tracksB")
	assert(int(p2.tanks.pz1.xp) == 1155 - 700, "tank XP after the tracks research: %s" % str(p2.tanks.pz1.xp))
	assert(again.login(acc_name, "titok1").ok)
	again.logout(token)
	assert(again.session_account(token) == "")
	print("SERVER_PROFILE_TEST persistence ok")
	_wipe(dir)
	print("SERVER_PROFILE_TEST ok")
	get_tree().quit()


func _wipe(dir: String) -> void:
	for sub in ["profiles", ""]:
		var path := dir.path_join(sub)
		var d := DirAccess.open(path)
		if d:
			for f in d.get_files():
				DirAccess.remove_absolute(path.path_join(f))
	DirAccess.remove_absolute(dir.path_join("profiles"))
	DirAccess.remove_absolute(dir)
