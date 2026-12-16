extends Node
## Entry point: hands over to the Game autoload, which switches between garage, lobby and battle.


func _ready() -> void:
	Game.main = self
	if Net.hub_mode:
		# always-on server: profiles + room list; every room runs in its own process (hub.gd)
		var hub := RoomHub.new()
		hub.name = "Hub"
		add_child(hub)
		var e := hub.start()
		if e != "":
			printerr("KÖZPONT HIBA: ", e)
			get_tree().quit(1)
		return
	if Net.dedicated:
		var err := Net.host("Szerver")
		if err != "":
			printerr("SZERVER HIBA: ", err)
			get_tree().quit(1)
			return
		Net.set_setting("team_size", Game.team_size)
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--difficulty="):
				Net.set_setting("difficulty", clampi(int(a.substr(13)), 0, 2))
		print("SZERVER fut: ", Net.local_url, ("  szoba: " + Net.room_name) if Net.room_id != "" else "")
		Game.goto_lobby()
	elif Game.auto_host > 0:
		Net.host("Host")
		Net.set_setting("team_size", Game.team_size)
		Game.goto_lobby()
	elif Game.auto_join != "":
		Game.goto_garage()
		await get_tree().create_timer(4.0).timeout
		Net.join(Game.auto_join, "Kliens%d" % (randi() % 100))
	elif Game.auto_battle:
		Game.goto_battle()
	elif await _probe_hub():
		# the page comes from the always-on server: server profile (login), rooms menu
		if await Api.resume():
			Game.goto_garage()
		else:
			Game.goto_profile()
	else:
		Game.goto_garage()


func _probe_hub() -> bool:
	var ok: bool = await Api.probe()
	print("Központ: ", "igen" if ok else "nem", " (", Api.base_url, ")")
	return ok
