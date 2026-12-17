extends SceneTree
# Zrzuty modeli aut w silniku gry (renderer GL Compatibility, jak na telefonie):
#   xvfb-run -a godot --rendering-driver opengl3 -s res://tools/godot/car_showroom_shots.gd -- /tmp/out
# Zapisuje <out>/<auto>.png dla każdego pliku z res://assets/cars/.

func _initialize():
	var out_dir = "/tmp/car_shots"
	var args = OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	root.size = Vector2i(960, 540)

	var env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky = Sky.new()
	var sky_mat = ProceduralSkyMaterial.new()
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we = WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 30, 0)
	sun.shadow_enabled = true
	root.add_child(sun)
	var ground = MeshInstance3D.new()
	var plane = PlaneMesh.new()
	plane.size = Vector2(40, 40)
	ground.mesh = plane
	var gm = StandardMaterial3D.new()
	gm.albedo_color = Color(0.12, 0.12, 0.13)
	ground.material_override = gm
	root.add_child(ground)
	var cam = Camera3D.new()
	cam.fov = 40
	root.add_child(cam)
	cam.look_at_from_position(Vector3(4.4, 1.7, -5.0), Vector3(0, 0.5, -0.3))

	var dir = DirAccess.open("res://assets/cars")
	for f in dir.get_files():
		if not f.ends_with(".glb"):
			continue
		var car = load("res://assets/cars/" + f).instantiate()
		root.add_child(car)
		for i in range(3):
			await process_frame
		var img = root.get_texture().get_image()
		img.save_png(out_dir.path_join(f.get_basename() + ".png"))
		print("zapisano ", f)
		car.queue_free()
		await process_frame
	quit()
