extends Node
## Entry point: hands over to the Game autoload, which switches between garage, lobby and battle.


func _ready() -> void:
	Game.main = self
	if Net.dedicated:
		var err := Net.host("Szerver")
		if err != "":
			printerr("SZERVER HIBA: ", err)
			get_tree().quit(1)
			return
		Net.set_setting("team_size", Game.team_size)
		print("SZERVER fut: ", Net.local_url, "  admin: ", Net.local_url, "?admin=", Net.admin_token)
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
	else:
		Game.goto_garage()