extends Node3D
# Lambo Coin - widok zza auta (jak w Subway Surfers) na trzypasmowej autostradzie.
# Lambo stoi w miejscu (z = 0), a droga, auta i monety jadą w stronę kamery (+z).

const Logic = preload("res://lane_logic.gd")

const SPAWN_Z = -150.0
const DESPAWN_Z = 14.0
const START_SPEED = 24.0 # m/s
const MAX_SPEED = 60.0
const ACCELERATION = 0.5 # m/s na sekundę
const BARRIER_CHANCE = 0.25
const COIN_VALUE = 10
const DASH_SPACING = 8.0
const BUILDING_SPACING = 14.0

const CAR_COLORS = [
	Color(0.85, 0.1, 0.15), Color(0.15, 0.35, 0.9), Color(0.95, 0.6, 0.1),
	Color(0.85, 0.85, 0.9), Color(0.55, 0.2, 0.75), Color(0.1, 0.7, 0.75),
]

var score = 0
var coins_collected = 0
var overtaken = 0
var game_speed = START_SPEED
var is_game_over = false
var rng = RandomNumberGenerator.new()

var lambo: Node3D
var camera: Camera3D
var obstacles = [] # [{node, size, kind, passed}]
var coins = [] # [Node3D]
var powerups = [] # [Node3D] - latające Tesle do zebrania
var _rows_spawned = 0
var _sky_lane = 1
var _camera_lift = 0.0
var scenery = [] # paski na jezdni i budynki, zawijane w pętli
var _distance_since_row = 0.0
var _game_over_time = 0.0
var _shake = 0.0

var score_label: Label
var stats_label: Label
var flight_label: Label
var hint_label: Label
var game_over_label: Label
var coin_sound: AudioStreamPlayer


func _ready():
	rng.randomize()
	setup_environment()
	setup_road()
	setup_lambo()
	setup_camera()
	setup_ui()


# ---------- Budowanie sceny ----------

func setup_environment():
	var env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.05, 0.12)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.45, 0.6)
	env.ambient_light_energy = 0.7
	env.fog_enabled = true
	env.fog_light_color = Color(0.08, 0.06, 0.18)
	env.fog_density = 0.012
	var world_env = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -25, 0)
	sun.light_energy = 0.9
	add_child(sun)

	coin_sound = AudioStreamPlayer.new()
	if ResourceLoader.exists("res://coin.wav"):
		coin_sound.stream = load("res://coin.wav")
	add_child(coin_sound)


func setup_road():
	var road_width = Logic.LANE_WIDTH * Logic.LANE_COUNT + 1.0
	add_child(make_box(Vector3(road_width, 0.1, 260), Color(0.14, 0.15, 0.19), Vector3(0, -0.05, -110)))
	# Pobocza: neonowe krawędzie
	for side in [-1, 1]:
		add_child(make_box(Vector3(0.25, 0.15, 260), Color(1.0, 0.8, 0.0), Vector3(side * road_width * 0.5, 0.0, -110), true))
		add_child(make_box(Vector3(30, 0.05, 260), Color(0.04, 0.05, 0.08), Vector3(side * (road_width * 0.5 + 15), -0.1, -110)))

	# Przerywane linie między pasami
	var z = DESPAWN_Z
	while z > SPAWN_Z - DASH_SPACING:
		for i in range(1, Logic.LANE_COUNT):
			var x = (Logic.lane_x(i - 1) + Logic.lane_x(i)) * 0.5
			var dash = make_box(Vector3(0.18, 0.02, 3.0), Color(0.9, 0.9, 0.95), Vector3(x, 0.01, z))
			add_child(dash)
			scenery.append({"node": dash, "spacing": DASH_SPACING})
		z -= DASH_SPACING

	# Kryptomiasto: neonowe budynki po bokach
	z = DESPAWN_Z
	while z > SPAWN_Z - BUILDING_SPACING:
		for side in [-1, 1]:
			var h = rng.randf_range(6, 22)
			var hue = rng.randf()
			var b = Node3D.new()
			b.position = Vector3(side * rng.randf_range(11, 16), 0, z)
			b.add_child(make_box(Vector3(5, h, 6), Color(0.09, 0.09, 0.14), Vector3(0, h * 0.5, 0)))
			b.add_child(make_box(Vector3(5.1, 0.3, 6.1), Color.from_hsv(hue, 0.8, 1.0), Vector3(0, h, 0), true))
			add_child(b)
			scenery.append({"node": b, "spacing": BUILDING_SPACING})
		z -= BUILDING_SPACING


func setup_lambo():
	lambo = Node3D.new()
	lambo.name = "Lambo"
	lambo.set_script(load("res://Lambo.gd"))
	lambo.add_child(make_huracan())
	var tesla = make_tesla()
	tesla.visible = false
	lambo.add_child(tesla)
	add_child(lambo)


# Zielone Lamborghini Huracan
func make_huracan() -> Node3D:
	var car = Node3D.new()
	car.name = "Huracan"
	var green = Color(0.1, 0.85, 0.25)
	var s = Logic.LAMBO_SIZE
	car.add_child(make_box(Vector3(s.x, 0.45, s.z), green, Vector3(0, 0.38, 0)))
	car.add_child(make_box(Vector3(s.x * 0.7, 0.4, s.z * 0.45), Color(0.05, 0.3, 0.12), Vector3(0, 0.78, 0.15)))
	car.add_child(make_box(Vector3(s.x, 0.08, 0.35), green, Vector3(0, 0.95, s.z * 0.5 - 0.2))) # spoiler
	for side in [-1, 1]:
		car.add_child(make_box(Vector3(0.45, 0.14, 0.08), Color(1, 0.1, 0.1), Vector3(side * 0.6, 0.45, s.z * 0.5 + 0.01), true))
	add_wheels(car, s)
	return car


# Latająca Tesla: biała, ze skrzydełkami i niebieskimi dyszami
func make_tesla() -> Node3D:
	var car = Node3D.new()
	car.name = "Tesla"
	var s = Logic.LAMBO_SIZE
	var white = Color(0.92, 0.93, 0.96)
	car.add_child(make_box(Vector3(s.x, 0.5, s.z), white, Vector3(0, 0.4, 0)))
	car.add_child(make_box(Vector3(s.x * 0.75, 0.45, s.z * 0.55), Color(0.05, 0.05, 0.08), Vector3(0, 0.85, 0.05)))
	car.add_child(make_box(Vector3(s.x * 0.1, 0.06, s.z), Color(0.9, 0.1, 0.15), Vector3(0, 1.08, 0.05), true))
	for side in [-1, 1]:
		car.add_child(make_box(Vector3(1.1, 0.08, 1.2), white, Vector3(side * (s.x * 0.5 + 0.5), 0.5, 0.4))) # skrzydła
		car.add_child(make_box(Vector3(0.5, 0.2, 0.5), Color(0.2, 0.8, 1.0), Vector3(side * 0.55, 0.1, s.z * 0.5 - 0.3), true)) # dysze
		car.add_child(make_box(Vector3(0.5, 0.12, 0.08), Color(1, 0.1, 0.1), Vector3(side * 0.55, 0.5, s.z * 0.5 + 0.01), true))
	return car


func setup_camera():
	camera = Camera3D.new()
	camera.fov = 65
	camera.far = 400
	add_child(camera)
	camera.look_at_from_position(Vector3(0, 3.8, 7.5), Vector3(0, 0.8, -10))


func setup_ui():
	var ui = CanvasLayer.new()
	add_child(ui)

	score_label = make_label(40, Vector2(30, 20))
	score_label.text = "BTC SCORE: 0"
	ui.add_child(score_label)

	stats_label = make_label(26, Vector2(30, 72))
	ui.add_child(stats_label)
	update_stats()

	flight_label = make_label(34, Vector2(0, 20))
	flight_label.size = Vector2(1250, 50)
	flight_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	flight_label.add_theme_color_override("font_color", Color(0.4, 0.9, 1.0))
	flight_label.visible = false
	ui.add_child(flight_label)

	hint_label = make_label(28, Vector2(0, 140))
	hint_label.size = Vector2(1280, 60)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.text = "Przesuń w bok = zmiana pasa, w górę = skok. Zbierz niebieską Teslę, by latać!"
	ui.add_child(hint_label)

	game_over_label = make_label(40, Vector2(0, 250))
	game_over_label.size = Vector2(1280, 200)
	game_over_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	game_over_label.visible = false
	ui.add_child(game_over_label)


# ---------- Pętla gry ----------

func _physics_process(delta):
	if hint_label.visible and hint_label.modulate.a > 0.0:
		hint_label.modulate.a = maxf(0.0, hint_label.modulate.a - delta * 0.2)

	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta)
		camera.h_offset = rng.randf_range(-1, 1) * _shake * 0.6
		camera.v_offset = rng.randf_range(-1, 1) * _shake * 0.6

	# Kamera unosi się razem z latającą Teslą (ale nie przy zwykłych skokach)
	var lift_target = lambo.position.y if lambo.is_flying() else 0.0
	_camera_lift = lerpf(_camera_lift, lift_target, minf(1.0, 4.0 * delta))
	camera.look_at_from_position(Vector3(0, 3.8 + _camera_lift, 7.5), Vector3(0, 0.8 + _camera_lift * 0.9, -10))

	if is_game_over:
		return

	game_speed = minf(MAX_SPEED, game_speed + ACCELERATION * delta)
	var step = game_speed * delta

	for item in scenery:
		var node = item["node"]
		node.position.z += step
		if node.position.z > DESPAWN_Z:
			# Zawijamy na koniec kolumny, zachowując równe odstępy
			var span = ceilf((DESPAWN_Z - SPAWN_Z) / item["spacing"] + 1.0) * item["spacing"]
			node.position.z -= span

	for i in range(obstacles.size() - 1, -1, -1):
		var obs = obstacles[i]
		var node = obs["node"]
		node.position.z += step
		if not obs["passed"] and node.position.z - obs["size"].z * 0.5 > lambo.position.z + Logic.LAMBO_SIZE.z * 0.5:
			obs["passed"] = true
			if obs["kind"] == "car":
				overtaken += 1
				update_stats()
		if node.position.z > DESPAWN_Z:
			node.queue_free()
			obstacles.remove_at(i)
		elif not lambo.is_invulnerable() and Logic.hits_obstacle(lambo.position, node.position, obs["size"]):
			crash()
			return

	for i in range(coins.size() - 1, -1, -1):
		var coin = coins[i]
		coin.position.z += step
		coin.rotation.y += 4.0 * delta
		if Logic.hits_coin(lambo.position, coin.position):
			collect_coin(coin)
			coins.remove_at(i)
		elif coin.position.z > DESPAWN_Z:
			coin.queue_free()
			coins.remove_at(i)

	for i in range(powerups.size() - 1, -1, -1):
		var p = powerups[i]
		p.position.z += step
		p.rotation.y += 2.5 * delta
		if Logic.hits_coin(lambo.position, p.position):
			p.queue_free()
			powerups.remove_at(i)
			lambo.start_flying()
		elif p.position.z > DESPAWN_Z:
			p.queue_free()
			powerups.remove_at(i)

	flight_label.visible = lambo.flight_time_left > 0.0
	if flight_label.visible:
		flight_label.text = "LATAJĄCA TESLA: %ds" % ceili(lambo.flight_time_left)

	_distance_since_row += step
	if _distance_since_row >= row_gap():
		_distance_since_row = 0.0
		spawn_row(SPAWN_Z)

	update_stats()


func row_gap() -> float:
	# Im szybciej, tym większe odstępy, żeby był czas na reakcję
	return 22.0 + game_speed * 0.25


func _unhandled_input(event):
	if not is_game_over:
		return
	if Time.get_ticks_msec() / 1000.0 - _game_over_time < 0.7:
		return # chwila przerwy, żeby nie zrestartować przypadkiem
	var restart = event.is_action_pressed("ui_accept") \
		or (event is InputEventScreenTouch and event.pressed) \
		or (event is InputEventMouseButton and event.pressed)
	if restart:
		get_tree().reload_current_scene()


# ---------- Spawnowanie ----------

func spawn_row(z: float):
	_rows_spawned += 1
	if lambo.flight_time_left > 0.0:
		spawn_sky_coins(z)
	if not Logic.ground_rows_allowed(lambo.flight_time_left, game_speed, absf(SPAWN_Z)):
		return

	var blocked = Logic.pick_blocked_lanes(rng, Logic.max_blocked_for_speed(game_speed))
	var barrier_lanes = []
	for lane in blocked:
		if rng.randf() < BARRIER_CHANCE:
			spawn_obstacle("barrier", lane, z)
			barrier_lanes.append(lane)
		else:
			spawn_obstacle("car", lane, z)

	var free = Logic.free_lanes(blocked)
	if can_spawn_powerup() and rng.randf() < Logic.POWERUP_CHANCE:
		spawn_powerup(free[rng.randi_range(0, free.size() - 1)], z + 8.0)
	elif rng.randf() < 0.7:
		if not barrier_lanes.is_empty() and rng.randf() < 0.5:
			# Monety nad barierą - nagroda za skok
			var lane = barrier_lanes[rng.randi_range(0, barrier_lanes.size() - 1)]
			for i in range(3):
				spawn_coin(lane, z + (i - 1) * 2.5, 2.2)
		else:
			var lane = free[rng.randi_range(0, free.size() - 1)]
			for i in range(4):
				spawn_coin(lane, z + 4.0 + i * 3.0, 0.7)


func can_spawn_powerup() -> bool:
	return _rows_spawned >= Logic.POWERUP_MIN_ROWS and powerups.is_empty() and not lambo.is_flying()


# Podczas lotu: wężyk monet na wysokości Tesli - lewo, prawo, środek
func spawn_sky_coins(z: float):
	if lambo.flight_time_left < absf(SPAWN_Z) / game_speed:
		return # i tak by nie zdążyła ich zebrać przed lądowaniem
	var count = 6
	var spacing = row_gap() / count
	for i in range(count):
		if i % 3 == 0:
			_sky_lane = Logic.next_sky_lane(rng, _sky_lane)
		spawn_coin(_sky_lane, z + i * spacing, Logic.FLY_HEIGHT + 0.5)


func spawn_powerup(lane: int, z: float) -> Node3D:
	var p = Node3D.new()
	p.position = Vector3(Logic.lane_x(lane), 1.0, z)
	var icon = make_tesla()
	icon.visible = true
	icon.scale = Vector3.ONE * 0.45
	icon.position.y = -0.2
	p.add_child(icon)
	# Świecąca aureola, żeby było widać z daleka
	var ring = MeshInstance3D.new()
	var torus = TorusMesh.new()
	torus.inner_radius = 0.9
	torus.outer_radius = 1.1
	ring.mesh = torus
	ring.material_override = make_material(Color(0.2, 0.8, 1.0), true)
	ring.rotation.x = PI / 2
	p.add_child(ring)
	add_child(p)
	powerups.append(p)
	return p


func spawn_obstacle(kind: String, lane: int, z: float) -> Node3D:
	var node = Node3D.new()
	node.position = Vector3(Logic.lane_x(lane), 0, z)
	var size: Vector3
	if kind == "car":
		size = Logic.CAR_SIZE
		var color = CAR_COLORS[rng.randi_range(0, CAR_COLORS.size() - 1)]
		node.add_child(make_box(Vector3(size.x, size.y * 0.5, size.z), color, Vector3(0, size.y * 0.3, 0)))
		node.add_child(make_box(Vector3(size.x * 0.85, size.y * 0.4, size.z * 0.5), color.darkened(0.4), Vector3(0, size.y * 0.75, 0.2)))
		for side in [-1, 1]:
			node.add_child(make_box(Vector3(0.4, 0.15, 0.08), Color(1, 0.15, 0.1), Vector3(side * 0.7, size.y * 0.4, size.z * 0.5 + 0.01), true))
		add_wheels(node, size)
	else:
		size = Logic.BARRIER_SIZE
		node.add_child(make_box(size, Color(0.95, 0.15, 0.2), Vector3(0, size.y * 0.5, 0), true))
	add_child(node)
	obstacles.append({"node": node, "size": size, "kind": kind, "passed": false})
	return node


func spawn_coin(lane: int, z: float, height: float) -> Node3D:
	var coin = MeshInstance3D.new()
	var mesh = CylinderMesh.new()
	mesh.top_radius = Logic.COIN_RADIUS
	mesh.bottom_radius = Logic.COIN_RADIUS
	mesh.height = 0.15
	coin.mesh = mesh
	coin.material_override = make_material(Color(1.0, 0.8, 0.0), true)
	coin.position = Vector3(Logic.lane_x(lane), height, z)
	coin.rotation.x = PI / 2 # moneta stoi pionowo, front do kamery
	coin.rotation_order = EULER_ORDER_YXZ
	add_child(coin)
	coins.append(coin)
	return coin


# ---------- Zdarzenia ----------

func collect_coin(coin: Node3D):
	coins_collected += 1
	score += COIN_VALUE
	score_label.text = "BTC SCORE: " + str(score)
	if coin_sound.stream:
		coin_sound.play()
	coin.queue_free()


func crash():
	is_game_over = true
	_game_over_time = Time.get_ticks_msec() / 1000.0
	_shake = 0.5
	lambo.controls_enabled = false
	game_over_label.text = "REKT! Wypadek na autostradzie!\nWynik: %d   Wyprzedzone auta: %d\nKliknij / Dotknij, aby zagrać ponownie" % [score, overtaken]
	game_over_label.visible = true


func update_stats():
	if stats_label:
		stats_label.text = "Wyprzedzone: %d    %d km/h" % [overtaken, roundi(game_speed * 3.6 * 2.0)]


# ---------- Pomocnicze ----------

func make_material(color: Color, emissive: bool = false) -> StandardMaterial3D:
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	if emissive:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 1.5
	return mat


func make_box(size: Vector3, color: Color, pos: Vector3, emissive: bool = false) -> MeshInstance3D:
	var mi = MeshInstance3D.new()
	var mesh = BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = make_material(color, emissive)
	mi.position = pos
	return mi


func add_wheels(parent: Node3D, body_size: Vector3):
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			var wheel = MeshInstance3D.new()
			var mesh = CylinderMesh.new()
			mesh.top_radius = 0.32
			mesh.bottom_radius = 0.32
			mesh.height = 0.3
			wheel.mesh = mesh
			wheel.material_override = make_material(Color(0.05, 0.05, 0.05))
			wheel.rotation.z = PI / 2
			wheel.position = Vector3(sx * body_size.x * 0.5, 0.32, sz * body_size.z * 0.32)
			parent.add_child(wheel)


func make_label(font_size: int, pos: Vector2) -> Label:
	var label = Label.new()
	label.position = pos
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	return label
