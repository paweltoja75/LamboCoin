extends SceneTree
# Zrzuty garażu: xvfb-run -a godot --rendering-driver opengl3 --resolution 720x1280 -s res://tools/godot/garage_shots.gd -- /tmp/out

func _initialize():
	var out_dir = "/tmp/garage_shots"
	var args = OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	var garage = load("res://garage.tscn").instantiate()
	garage.save_path = "user://shots_garage.cfg"
	root.add_child(garage)
	await process_frame
	garage.data["btc"] = 2600
	garage.refresh()
	for key in ["pchelka", "iskra_gti", "toro_verde", "molsheim_16"]:
		garage.browse_key = key
		garage.spawn_car()
		garage.refresh()
		for i in range(20):
			await process_frame
		root.get_texture().get_image().save_png(out_dir.path_join(key + ".png"))
		print("zrzut ", key)
	garage.show_daily({"btc": 350, "keys": 0, "streak": 4})
	for i in range(10):
		await process_frame
	root.get_texture().get_image().save_png(out_dir.path_join("daily.png"))
	quit()
