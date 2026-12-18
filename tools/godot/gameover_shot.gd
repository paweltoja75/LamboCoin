extends SceneTree
# Zrzut ekranu po wypadku: xvfb-run -a godot --rendering-driver opengl3 --resolution 720x1280 -s res://tools/godot/gameover_shot.gd -- /tmp/out

func _initialize():
	var out_dir = "/tmp/game_shots"
	var args = OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	var main = load("res://main.tscn").instantiate()
	main.save_path = "user://shots_gameover.cfg"
	root.add_child(main)
	await process_frame
	main._next_chase = 1e9
	main.lambo.landing_grace_left = 1.0e9
	for i in range(120):
		await process_frame
	main.score = 2480
	main.overtaken = 37
	main.near_misses = 6
	main.coins_collected = 41
	main.crash({"kind": "car", "node": null})
	for i in range(90):
		await process_frame
	root.get_texture().get_image().save_png(out_dir.path_join("gameover.png"))
	quit()
