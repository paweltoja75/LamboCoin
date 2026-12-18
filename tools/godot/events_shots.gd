extends SceneTree
const Logic = preload("res://lane_logic.gd")
# Zrzuty zdarzeń na drodze (roboty, bramki, pieszy):
#   xvfb-run -a godot --rendering-driver opengl3 --resolution 720x1280 -s res://tools/godot/events_shots.gd -- /tmp/out

func _initialize():
	var out_dir = "/tmp/game_shots"
	var args = OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	var main = load("res://main.tscn").instantiate()
	main.save_path = "user://shots_events.cfg"
	root.add_child(main)
	await process_frame
	main.lambo.landing_grace_left = 1.0e9
	main._next_chase = 1e9
	await _frames(120)
	main.time_alive = 5.0
	main.lambo.shield_left = 0.0
	_clear(main)
	main._works_rows_left = 0
	main._works_lane = 0
	main.spawn_roadworks_row(-25.0)
	main.spawn_roadworks_row(-60.0)
	await _frames(2)
	_shot(main, out_dir, "roadworks")
	_clear(main)
	main.spawn_toll_row(-30.0)
	await _frames(2)
	_shot(main, out_dir, "toll")
	_clear(main)
	var p = main.spawn_static("person", 1, -14.0, main.Props.make_person(main.rng), Logic.PERSON_SIZE)
	p["dir"] = 1
	p["state"] = "cross"
	p["phase"] = 0.0
	p["node"].position.x = -3.0
	await _frames(2)
	_shot(main, out_dir, "pedestrian")
	quit()


func _clear(main):
	for o in main.obstacles:
		o["node"].queue_free()
	main.obstacles.clear()
	main._distance_since_row = -1e9


func _frames(n: int):
	for i in range(n):
		await process_frame


func _shot(main, dir: String, name: String):
	root.get_texture().get_image().save_png(dir.path_join(name + ".png"))
	print("zrzut ", name)
