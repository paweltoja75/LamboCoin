extends SceneTree
const Logic = preload("res://lane_logic.gd")
# Zrzuty z gry (pion, jak na telefonie):
#   xvfb-run -a godot --rendering-driver opengl3 --resolution 720x1280 -s res://tools/godot/game_shots.gd -- /tmp/out
# day.png po kilku sekundach jazdy, jump.png w skoku, night.png w nocy, flying.png w locie Teslą.

func _initialize():
	var out_dir = "/tmp/game_shots"
	var args = OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	var main = load("res://main.tscn").instantiate()
	main.save_path = "user://shots_save.cfg"
	root.add_child(main)
	await process_frame
	main.lambo.landing_grace_left = 1.0e9 # zrzuty: bez wypadków
	main._next_chase = 1e9
	main.lambo.change_lane(-1)
	await _frames(330)
	_shot(out_dir, "day")
	main.time_alive = main.DRIFT_START + 0.3
	await _frames(100)
	_shot(out_dir, "drift_1")
	await _frames(270)
	_shot(out_dir, "drift_2")
	main.time_alive = 5.0
	main.spawn_convoy_row(-60.0)
	main.lambo.lane = main.obstacles[-3]["lane"]
	await _frames(70)
	_shot(out_dir, "convoy")
	await _frames(40)
	_shot(out_dir, "convoy_top")
	main.start_chase()
	await _frames(200)
	_shot(out_dir, "police")
	main.end_chase(true)
	main.lambo.start_powerup("shield", 8.0)
	main._jam_rows_left = 0
	main.spawn_jam_row(-60.0)
	await _frames(40)
	_shot(out_dir, "shield_jam")
	main.lambo.shield_left = 0.0
	main.lambo.start_powerup("nitro", 3.0)
	await _frames(60)
	_shot(out_dir, "nitro")
	main.lambo.jump()
	await _frames(14)
	_shot(out_dir, "jump")
	main.lambo.change_lane(1)
	await _frames(4)
	_shot(out_dir, "lane_change")
	main.time_alive = 51.5 # zmierzch, potem noc
	await _frames(420)
	_shot(out_dir, "night")
	main.lambo.start_flying(6.0)
	await _frames(120)
	_shot(out_dir, "flying")
	await _frames(400)
	main.lambo.landing_grace_left = 1.0e9 # lądowanie Tesli skraca nietykalność
	# Etapy: hiperprzestrzeń i kolejne miasta
	for n in range(1, 4):
		main.time_alive = Logic.CYCLE_LENGTH * n + 0.5
		await _frames(150)
		if n == 1:
			_shot(out_dir, "space")
		main.space_left = 0.01
		await _frames(420)
		_shot(out_dir, "town_%d" % n)
	quit()


func _frames(n: int):
	for i in range(n):
		await physics_frame
	await process_frame


func _shot(dir: String, name: String):
	root.get_texture().get_image().save_png(dir.path_join(name + ".png"))
	print("zrzut ", name)
