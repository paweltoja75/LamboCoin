extends Node3D
# Lambo Coin - widok zza auta (jak w Subway Surfers) na trzypasmowej autostradzie.
# Lambo stoi w miejscu (z = 0), a droga, auta i monety jadą w stronę kamery (+z).
# Dzień: gęsty ruch. Noc: mniej aut, ale szybkie i zmieniają pasy (z kierunkowskazem).

const Logic = preload("res://lane_logic.gd")
const Models = preload("res://models.gd")
const Progression = preload("res://progression.gd")
const CarModels = preload("res://car_models.gd")
const GARAGE_SCENE = "res://garage.tscn"

const SPAWN_Z = -150.0
const DESPAWN_Z = 14.0
const START_SPEED = 24.0 # m/s
const MAX_SPEED = 60.0
const ACCELERATION = 0.5 # m/s na sekundę
const BARRIER_CHANCE = 0.2
const COIN_VALUE = 10
const DASH_SPACING = 8.0
const BUILDING_SPACING = 12.0
const LAMP_SPACING = 24.0
const NIGHT_CAR_LATERAL_SPEED = 7.0
# Droga i otoczenie przesuwają się szybciej niż ruch uliczny: gracz jedzie
# ROAD_FLOW razy szybciej, niż zbliżają się auta, czyli auta jadą do przodu
# (wolniej od Lambo), a nie stoją na jezdni. Zbliżanie aut = game_speed.
const ROAD_FLOW = 1.6

const DAY_CAR_COLORS = [
	Color(0.8, 0.08, 0.1), Color(0.1, 0.3, 0.85), Color(0.95, 0.95, 0.97),
	Color(0.12, 0.12, 0.14), Color(0.6, 0.62, 0.66), Color(0.95, 0.65, 0.1), Color(0.1, 0.55, 0.6),
]
const NIGHT_CAR_COLORS = [Color(1.0, 0.1, 0.6), Color(0.2, 0.9, 1.0), Color(0.6, 0.2, 1.0), Color(1.0, 0.85, 0.1)]
const BUILDING_WALLS = [Color(0.55, 0.6, 0.68), Color(0.35, 0.4, 0.5), Color(0.62, 0.55, 0.48), Color(0.25, 0.28, 0.34), Color(0.45, 0.5, 0.55)]
const NEONS = [Color(1.0, 0.1, 0.6), Color(0.1, 0.9, 1.0), Color(1.0, 0.8, 0.0), Color(0.5, 1.0, 0.2), Color(0.6, 0.3, 1.0)]
const BILLBOARDS = ["₿ HODL", "LAMBO SOON", "TO THE MOON", "WAGMI", "BUY THE DIP"]

var score = 0
var coins_collected = 0
var overtaken = 0
var game_speed = START_SPEED
var time_alive = 0.0
var is_game_over = false
var rng = RandomNumberGenerator.new()
var save_path = Progression.SAVE_PATH
var save_data: Dictionary
var btc_earned = 0

var lambo: Node3D
var camera: Camera3D
var effects: Node3D
var near_misses = 0
var combo = 0
var _combo_timer = 0.0
var _distance_acc = 0.0
const NEAR_MISS_POINTS = 25
const COMBO_WINDOW = 3.0 # s na kolejne wyprzedzenie na styk
var obstacles = [] # [{node, size, kind, passed, lane, mult, state, target, timer, blinkers}]
var coins = [] # [Node3D]
var powerups = [] # [Node3D] - latające Tesle do zebrania
var scenery = [] # paski na jezdni, latarnie i budynki, zawijane w pętli
var _distance_since_row = 0.0
var _rows_spawned = 0
var _sky_lane = 1
var _was_night = false
var _game_over_time = 0.0

var env: Environment
var sky_mat: ProceduralSkyMaterial
var sun: DirectionalLight3D
var lamp_material: StandardMaterial3D
var car_light: OmniLight3D # w nocy oświetla Lambo jak latarnie

var score_label: Label
var stats_label: Label
var flight_label: Label
var hint_label: Label
var phase_label: Label
var game_over_label: Label
var game_over_panel: Control
var coin_sound: AudioStreamPlayer


func _ready():
	rng.randomize()
	save_data = Progression.load_save(save_path)
	setup_environment()
	setup_road()
	setup_city()
	setup_lambo()
	setup_camera()
	effects = Node3D.new()
	effects.set_script(load("res://effects.gd"))
	effects.camera = camera
	add_child(effects)
	setup_ui()
	apply_daylight(0.0)


# ---------- Budowanie sceny ----------

func setup_environment():
	sky_mat = ProceduralSkyMaterial.new()
	var sky = Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_32 # tanio na telefonie

	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_density = 0.006
	env.fog_sky_affect = 0.3
	var world_env = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -30, 0)
	sun.shadow_enabled = false # cienie są drogie na telefonie
	add_child(sun)

	coin_sound = AudioStreamPlayer.new()
	if ResourceLoader.exists("res://coin.wav"):
		coin_sound.stream = load("res://coin.wav")
	add_child(coin_sound)


func setup_road():
	var road_width = Logic.LANE_WIDTH * Logic.LANE_COUNT + 1.2
	var asphalt = Models.material(Color(0.16, 0.17, 0.19), 0.0, 0.85)
	add_child(Models.instance(Models.box(Vector3(road_width, 0.1, 260)), asphalt, Vector3(0, -0.05, -110)))
	var white = Models.material(Color(0.92, 0.92, 0.9), 0.0, 0.6, 0.3)
	var curb = Models.material(Color(0.55, 0.55, 0.58), 0.0, 0.8)
	var sidewalk = Models.material(Color(0.4, 0.4, 0.43), 0.0, 0.9)
	var ground = Models.material(Color(0.18, 0.22, 0.2), 0.0, 1.0)
	for side in [-1, 1]:
		var edge = side * road_width * 0.5
		add_child(Models.instance(Models.box(Vector3(0.15, 0.02, 260)), white, Vector3(edge - side * 0.35, 0.01, -110)))
		add_child(Models.instance(Models.box(Vector3(0.3, 0.25, 260)), curb, Vector3(edge + side * 0.15, 0.1, -110)))
		add_child(Models.instance(Models.box(Vector3(4.0, 0.2, 260)), sidewalk, Vector3(edge + side * 2.3, 0.05, -110)))
		add_child(Models.instance(Models.box(Vector3(40, 0.1, 260)), ground, Vector3(edge + side * 24, -0.02, -110)))

	# Przerywane linie między pasami
	var dash_mesh = Models.box(Vector3(0.16, 0.02, 3.0))
	var z = DESPAWN_Z
	while z > SPAWN_Z - DASH_SPACING:
		for i in range(1, Logic.LANE_COUNT):
			var x = (Logic.lane_x(i - 1) + Logic.lane_x(i)) * 0.5
			var dash = Models.instance(dash_mesh, white, Vector3(x, 0.01, z))
			add_child(dash)
			scenery.append({"node": dash, "spacing": DASH_SPACING})
		z -= DASH_SPACING

	# Latarnie
	z = DESPAWN_Z
	while z > SPAWN_Z - LAMP_SPACING:
		for side in [-1, 1]:
			var lamp = Models.street_lamp(side)
			lamp.position = Vector3(side * (road_width * 0.5 + 1.0), 0, z)
			add_child(lamp)
			scenery.append({"node": lamp, "spacing": LAMP_SPACING})
			lamp_material = lamp.get_node("Head").material_override
		z -= LAMP_SPACING


func setup_city():
	var z = DESPAWN_Z
	while z > SPAWN_Z - BUILDING_SPACING:
		for side in [-1, 1]:
			var text = BILLBOARDS[rng.randi_range(0, BILLBOARDS.size() - 1)] if rng.randf() < 0.3 else ""
			var b = Models.building(rng, BUILDING_WALLS, NEONS[rng.randi_range(0, NEONS.size() - 1)], text)
			b.position = Vector3(side * rng.randf_range(14.0, 18.0), 0, z + rng.randf_range(-1.5, 1.5))
			add_child(b)
			scenery.append({"node": b, "spacing": BUILDING_SPACING})
		z -= BUILDING_SPACING


func setup_lambo():
	lambo = Node3D.new()
	lambo.name = "Lambo"
	lambo.set_script(load("res://Lambo.gd"))
	# Węzeł nazywa się "Huracan" (tak oczekuje Lambo.gd), w środku model Toro Verde z Blendera
	var huracan = Node3D.new()
	huracan.name = "Huracan"
	if CarModels.exists(CarModels.PLAYER_CAR):
		var model = CarModels.make(CarModels.PLAYER_CAR, Progression.car_color(save_data))
		model.name = "Model"
		huracan.add_child(model)
	else:
		huracan.add_child(Models.huracan(Progression.car_color(save_data)))
	# Zielone podświetlenie podwozia
	huracan.add_child(Models.instance(Models.box(Vector3(1.6, 0.02, 3.6)), Models.material(Color(0.2, 1.0, 0.3), 0.0, 0.5, 2.0), Vector3(0, 0.05, 0)))
	lambo.add_child(huracan)
	var tesla = Models.tesla()
	add_tesla_smoke(tesla)
	tesla.visible = false
	lambo.add_child(tesla)
	add_child(lambo)
	lambo.lane_speed_mult = Progression.lane_speed_multiplier(save_data)
	lambo.flight_duration = Progression.flight_duration(save_data, Logic.FLIGHT_DURATION)
	car_light = OmniLight3D.new()
	car_light.position = Vector3(0, 3.5, 2.5)
	car_light.omni_range = 9.0
	car_light.light_color = Color(1.0, 0.9, 0.75)
	lambo.add_child(car_light)


# Biały dym spod czterech kół (w dół) i "hiperdopalacz" z tyłu
func add_tesla_smoke(tesla: Node3D):
	for z in [-1.3, 1.3]:
		for side in [-1, 1]:
			var p = make_smoke(26, 0.6, 0.22)
			p.position = Vector3(side * 0.92, 0.05, z)
			p.direction = Vector3(0, -1, 0.5)
			p.spread = 18.0
			p.initial_velocity_min = 4.0
			p.initial_velocity_max = 6.0
			tesla.add_child(p)
	var boost = make_smoke(70, 0.5, 0.26)
	boost.position = Vector3(0, 0.55, 2.1)
	boost.direction = Vector3(0, 0, 1)
	boost.spread = 7.0
	boost.initial_velocity_min = 16.0
	boost.initial_velocity_max = 22.0
	boost.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	boost.emission_box_extents = Vector3(0.6, 0.15, 0.05)
	tesla.add_child(boost)


func make_smoke(amount: int, lifetime: float, size: float) -> CPUParticles3D:
	var p = CPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.emitting = false
	p.local_coords = false
	p.gravity = Vector3(0, 0.5, 0)
	var mesh = SphereMesh.new()
	mesh.radius = size
	mesh.height = size * 2.0
	mesh.radial_segments = 8
	mesh.rings = 4
	var mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mesh.material = mat
	p.mesh = mesh
	var ramp = Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0.85))
	ramp.set_color(1, Color(0.85, 0.95, 1.0, 0.0))
	p.color_ramp = ramp
	var curve = Curve.new()
	curve.add_point(Vector2(0, 0.5))
	curve.add_point(Vector2(1, 1.0))
	p.scale_amount_curve = curve
	p.scale_amount_min = 1.0
	p.scale_amount_max = 1.3
	return p


func setup_camera():
	camera = Camera3D.new()
	camera.set_script(load("res://chase_camera.gd"))
	camera.target = lambo
	add_child(camera)


func setup_ui():
	var ui = CanvasLayer.new()
	add_child(ui)
	# Kontener na cały ekran: etykiety trzymają się rogów na każdym telefonie
	var hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(hud)

	score_label = make_label(44)
	score_label.text = "BTC SCORE: 0"
	score_label.position = Vector2(30, 20)
	hud.add_child(score_label)

	stats_label = make_label(28)
	stats_label.position = Vector2(30, 76)
	hud.add_child(stats_label)
	update_stats()

	flight_label = make_label(36)
	flight_label.add_theme_color_override("font_color", Color(0.5, 0.95, 1.0))
	flight_label.position = Vector2(30, 118)
	flight_label.visible = false
	hud.add_child(flight_label)

	phase_label = make_label(40)
	phase_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	phase_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	phase_label.offset_top = 200
	phase_label.modulate.a = 0.0
	phase_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hud.add_child(phase_label)

	hint_label = make_label(30)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	hint_label.offset_top = 260
	hint_label.text = "Przesuń w bok = zmiana pasa\nW górę = skok\nZbierz niebieską Teslę, by latać!"
	hud.add_child(hint_label)

	# Ekran po wypadku: przyciemnienie, wynik + przyciski
	var dim = ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.visible = false
	hud.add_child(dim)
	game_over_panel = VBoxContainer.new()
	game_over_panel.set_anchors_preset(Control.PRESET_CENTER)
	game_over_panel.offset_left = -300
	game_over_panel.offset_right = 300
	game_over_panel.offset_top = -330
	game_over_panel.offset_bottom = 330
	game_over_panel.add_theme_constant_override("separation", 24)
	game_over_panel.visible = false
	hud.add_child(game_over_panel)

	game_over_label = make_label(42)
	game_over_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	game_over_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	game_over_label.custom_minimum_size.x = 600
	game_over_label.visible = false
	game_over_panel.add_child(game_over_label)

	var again = make_button("JESZCZE RAZ", Color(0.1, 0.75, 0.25))
	again.name = "AgainButton"
	again.pressed.connect(restart)
	game_over_panel.add_child(again)
	var garage = make_button("GARAŻ", Color(0.95, 0.55, 0.05))
	garage.name = "GarageButton"
	garage.pressed.connect(go_to_garage)
	game_over_panel.add_child(garage)


# ---------- Dzień / noc ----------

func apply_daylight(d: float):
	var dusk = 1.0 - absf(d * 2.0 - 1.0) # 1 w połowie zmierzchu
	sky_mat.sky_top_color = Color(0.22, 0.48, 0.9).lerp(Color(0.01, 0.01, 0.06), d)
	sky_mat.sky_horizon_color = Color(0.72, 0.84, 0.96).lerp(Color(0.1, 0.06, 0.2), d).lerp(Color(1.0, 0.5, 0.25), dusk * 0.6)
	sky_mat.ground_horizon_color = sky_mat.sky_horizon_color
	sky_mat.ground_bottom_color = Color(0.2, 0.22, 0.25).lerp(Color(0.02, 0.02, 0.04), d)
	sun.light_color = Color(1.0, 0.97, 0.9).lerp(Color(0.5, 0.6, 1.0), d).lerp(Color(1.0, 0.6, 0.35), dusk * 0.5)
	sun.light_energy = lerpf(1.25, 0.25, d)
	env.ambient_light_color = Color(0.7, 0.75, 0.85).lerp(Color(0.25, 0.25, 0.45), d)
	env.ambient_light_energy = lerpf(0.6, 0.55, d)
	env.fog_density = lerpf(0.0035, 0.007, d)
	env.fog_light_color = Color(0.75, 0.82, 0.92).lerp(Color(0.08, 0.05, 0.16), d)
	for mat in Models.facade_materials():
		mat.emission_energy_multiplier = lerpf(0.1, 1.6, d)
	car_light.light_energy = lerpf(0.0, 2.0, d)
	car_light.visible = d > 0.05
	if lamp_material:
		lamp_material.emission_energy_multiplier = lerpf(0.2, 5.0, d)


func show_phase_message(text: String, color: Color):
	phase_label.text = text
	phase_label.add_theme_color_override("font_color", color)
	phase_label.modulate.a = 1.0


# ---------- Pętla gry ----------

func _physics_process(delta):
	if hint_label.modulate.a > 0.0:
		hint_label.modulate.a = maxf(0.0, hint_label.modulate.a - delta * 0.2)
	if phase_label.modulate.a > 0.0:
		phase_label.modulate.a = maxf(0.0, phase_label.modulate.a - delta * 0.3)

	if is_game_over:
		lambo.ground_speed = 0.0
		return

	time_alive += delta
	apply_daylight(Logic.darkness(time_alive))
	var night = Logic.is_night(time_alive)
	if night != _was_night:
		_was_night = night
		if night:
			# Pusta przerwa, żeby szybkie nocne auta nie dogoniły dziennego ruchu
			_distance_since_row = -Logic.NIGHT_SAFE_GAP
			show_phase_message("NOC: szybkie auta zmieniają pasy!", Color(1.0, 0.4, 0.8))
		else:
			show_phase_message("DZIEŃ: duży ruch", Color(1.0, 0.9, 0.4))

	game_speed = minf(MAX_SPEED, game_speed + ACCELERATION * delta)
	var step = game_speed * delta
	var road_step = step * ROAD_FLOW
	lambo.ground_speed = game_speed * ROAD_FLOW
	camera.speed_ratio = (game_speed - START_SPEED) / (MAX_SPEED - START_SPEED)
	effects.set_speed(camera.speed_ratio)
	# Punkty za dystans: 1 pkt co 10 m
	_distance_acc += road_step
	if _distance_acc >= 10.0:
		var pts = floori(_distance_acc / 10.0)
		_distance_acc -= pts * 10.0
		add_score(pts)
	if _combo_timer > 0.0:
		_combo_timer -= delta
		if _combo_timer <= 0.0:
			combo = 0

	for item in scenery:
		var node = item["node"]
		node.position.z += road_step
		if node.position.z > DESPAWN_Z:
			# Zawijamy na koniec kolumny, zachowując równe odstępy
			var span = ceilf((DESPAWN_Z - SPAWN_Z) / item["spacing"] + 1.0) * item["spacing"]
			node.position.z -= span

	update_traffic(delta, step)
	if is_game_over:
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


func update_traffic(delta: float, step: float):
	for i in range(obstacles.size() - 1, -1, -1):
		var obs = obstacles[i]
		var node = obs["node"]
		node.position.z += step * obs["mult"]
		if not obs["wheels"].is_empty():
			# Auto jedzie do przodu: koła kręcą się z jego własną prędkością
			CarModels.roll_wheels(obs["wheels"], step * (ROAD_FLOW - obs["mult"]), 0.33)
		if obs["state"] != "":
			update_lane_change(obs, delta)
		# Auto na pasie gracza tuż przed nim = zagrożenie; jeśli gracz je ominie, to "na styk"
		if not obs["passed"] and obs["lane"] == lambo.lane and node.position.z > -28.0 and not lambo.is_flying():
			obs["threat"] = true
		if not obs["passed"] and node.position.z - obs["size"].z * 0.5 > lambo.position.z + Logic.LAMBO_SIZE.z * 0.5:
			obs["passed"] = true
			if obs["kind"] == "car":
				overtaken += 1
				if obs["threat"] and absi(obs["lane"] - lambo.lane) == 1 and lambo.is_on_ground():
					near_miss(node.global_position)
		if node.position.z > DESPAWN_Z:
			node.queue_free()
			obstacles.remove_at(i)
		elif not lambo.is_invulnerable() and Logic.hits_obstacle(lambo.position, node.position, obs["size"]):
			crash()
			return


# Nocne auta: kierunkowskaz, a potem zjazd na sąsiedni pas (tylko gdy bezpiecznie)
func update_lane_change(obs: Dictionary, delta: float):
	var node = obs["node"]
	var z = node.position.z
	match obs["state"]:
		"idle":
			if z > -120.0 and z < -60.0:
				var dir = -1 if rng.randf() < 0.5 else 1
				if obs["lane"] + dir < 0 or obs["lane"] + dir >= Logic.LANE_COUNT:
					dir = -dir
				var target = obs["lane"] + dir
				if Logic.lane_change_is_safe(target, z, traffic_snapshot(obs)):
					obs["target"] = target
					obs["timer"] = Logic.BLINK_TIME
					obs["state"] = "blinking"
			elif z >= -60.0:
				obs["state"] = "" # za blisko, już nie zmieni pasa
		"blinking":
			obs["timer"] -= delta
			var side = 0 if obs["target"] < obs["lane"] else 1
			obs["blinkers"][side].visible = fmod(obs["timer"], 0.3) > 0.15
			if obs["timer"] <= 0.0:
				if z < -25.0 and Logic.lane_change_is_safe(obs["target"], z, traffic_snapshot(obs)):
					obs["lane"] = obs["target"]
					obs["state"] = "moving"
				else:
					obs["blinkers"][side].visible = false
					obs["target"] = obs["lane"]
					obs["state"] = ""
		"moving":
			var tx = Logic.lane_x(obs["lane"])
			obs["blinkers"][0 if tx < node.position.x else 1].visible = fmod(Time.get_ticks_msec() / 1000.0, 0.3) > 0.15
			node.position.x = move_toward(node.position.x, tx, NIGHT_CAR_LATERAL_SPEED * delta)
			if node.position.x == tx:
				for b in obs["blinkers"]:
					b.visible = false
				obs["state"] = ""


# Gdzie są pozostałe przeszkody (z pasem docelowym aut, które właśnie skręcają)
func traffic_snapshot(except: Dictionary) -> Array:
	var result = []
	for o in obstacles:
		if o == except:
			continue
		result.append({"lane": o["lane"], "z": o["node"].position.z})
		if o["target"] != o["lane"]:
			result.append({"lane": o["target"], "z": o["node"].position.z})
		# Auto w trakcie zjazdu zajmuje jeszcze stary pas
		var on_lane = roundi(o["node"].position.x / Logic.LANE_WIDTH) + 1
		if on_lane != o["lane"]:
			result.append({"lane": on_lane, "z": o["node"].position.z})
	return result


func row_gap() -> float:
	return Logic.row_gap(game_speed, Logic.is_night(time_alive))


func _unhandled_input(event):
	# Klawiatura: Enter = jeszcze raz (na telefonie są przyciski)
	if is_game_over and Time.get_ticks_msec() / 1000.0 - _game_over_time > 0.7 and event.is_action_pressed("ui_accept"):
		restart()


func restart():
	get_tree().reload_current_scene()


func go_to_garage():
	get_tree().change_scene_to_file(GARAGE_SCENE)


# ---------- Spawnowanie ----------

func spawn_row(z: float):
	_rows_spawned += 1
	if lambo.flight_time_left > 0.0:
		spawn_sky_coins(z)
	if not Logic.ground_rows_allowed(lambo.flight_time_left, game_speed, absf(SPAWN_Z)):
		return

	var night = Logic.is_night(time_alive)
	var blocked = Logic.pick_blocked_lanes(rng, Logic.max_blocked(game_speed, night))
	var barrier_lanes = []
	for lane in blocked:
		if night:
			var obs = spawn_obstacle("car", lane, z, "sport")
			if rng.randf() < Logic.NIGHT_LANE_CHANGE_CHANCE:
				obs["state"] = "idle"
		elif rng.randf() < BARRIER_CHANCE:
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


# kind: "car" albo "barrier". model: "sedan"/"suv"/"van"/"sport" (puste = losowy dzienny)
func spawn_obstacle(kind: String, lane: int, z: float, model: String = "") -> Dictionary:
	var node: Node3D
	var size: Vector3
	var mult = 1.0
	var blinkers = []
	var wheels = []
	if kind == "car":
		size = Logic.CAR_SIZE
		var night_car = model == "sport"
		var colors = NIGHT_CAR_COLORS if night_car else DAY_CAR_COLORS
		var color = colors[rng.randi_range(0, colors.size() - 1)]
		var pool = CarModels.NIGHT_CARS if night_car else CarModels.TRAFFIC_CARS
		var key = pool[rng.randi_range(0, pool.size() - 1)]
		if CarModels.exists(key):
			node = CarModels.make(key, color, size.z)
			blinkers = CarModels.blinkers(node)
			wheels = CarModels.wheels(node)
		else:
			if model == "":
				var r = rng.randf()
				model = "sedan" if r < 0.45 else ("suv" if r < 0.75 else "van")
			node = Models.traffic_car(model, color)
			if night_car:
				blinkers = [Models.blinker(node, -1), Models.blinker(node, 1)]
		if night_car:
			mult = Logic.NIGHT_SPEED_MULT
	else:
		size = Logic.BARRIER_SIZE
		node = make_barrier()
	node.position = Vector3(Logic.lane_x(lane), 0, z)
	add_child(node)
	var obs = {"node": node, "size": size, "kind": kind, "passed": false, "lane": lane,
		"mult": mult, "state": "", "target": lane, "timer": 0.0, "blinkers": blinkers, "wheels": wheels, "threat": false}
	obstacles.append(obs)
	return obs


# Bariera drogowa w biało-czerwone pasy ("czerwona świeca")
func make_barrier() -> Node3D:
	var node = Node3D.new()
	var s = Logic.BARRIER_SIZE
	var red = Models.material(Color(0.9, 0.1, 0.12), 0.0, 0.5, 0.6)
	var white = Models.material(Color(0.95, 0.95, 0.95), 0.0, 0.5, 0.3)
	var stripe_w = s.x / 5.0
	for i in range(5):
		var mat = red if i % 2 == 0 else white
		node.add_child(Models.instance(Models.box(Vector3(stripe_w, 0.35, s.z * 0.5)), mat, Vector3(-s.x * 0.5 + stripe_w * (i + 0.5), s.y - 0.2, 0)))
	var leg = Models.material(Color(0.2, 0.2, 0.22), 0.6, 0.4)
	for side in [-1, 1]:
		node.add_child(Models.instance(Models.box(Vector3(0.12, s.y, 0.5)), leg, Vector3(side * (s.x * 0.5 - 0.2), s.y * 0.5, 0)))
	node.add_child(Models.instance(Models.box(Vector3(0.2, 0.2, 0.2)), Models.material(Color(1, 0.6, 0), 0.0, 0.5, 4.0), Vector3(0, s.y + 0.1, 0)))
	return node


func spawn_coin(lane: int, z: float, height: float) -> Node3D:
	var coin = Node3D.new()
	var disc = Models.instance(Models.cylinder(Logic.COIN_RADIUS, 0.14, 20), Models.material(Color(1.0, 0.78, 0.1), 0.9, 0.25, 0.8))
	disc.rotation.x = PI / 2 # moneta stoi pionowo, front do kamery
	coin.add_child(disc)
	var mark = Models.instance(Models.cylinder(Logic.COIN_RADIUS * 0.6, 0.16, 20), Models.material(Color(1.0, 0.6, 0.0), 0.9, 0.3, 1.2))
	mark.rotation.x = PI / 2
	coin.add_child(mark)
	coin.position = Vector3(Logic.lane_x(lane), height, z)
	add_child(coin)
	coins.append(coin)
	return coin


func spawn_powerup(lane: int, z: float) -> Node3D:
	var p = Node3D.new()
	p.position = Vector3(Logic.lane_x(lane), 1.0, z)
	var icon = Models.tesla()
	icon.scale = Vector3.ONE * 0.45
	icon.position.y = -0.3
	p.add_child(icon)
	# Świecąca aureola, żeby było widać z daleka
	var ring = MeshInstance3D.new()
	var torus = TorusMesh.new()
	torus.inner_radius = 0.9
	torus.outer_radius = 1.1
	ring.mesh = torus
	ring.material_override = Models.material(Color(0.2, 0.8, 1.0), 0.0, 0.5, 2.5)
	ring.rotation.x = PI / 2
	p.add_child(ring)
	add_child(p)
	powerups.append(p)
	return p


# ---------- Zdarzenia ----------

func collect_coin(coin: Node3D):
	coins_collected += 1
	add_score(COIN_VALUE)
	effects.coin(coin.global_position)
	if coin_sound.stream:
		# Seria monet: dźwięk lekko rośnie
		coin_sound.pitch_scale = minf(1.6, coin_sound.pitch_scale + 0.04) if coin_sound.playing else 1.0
		coin_sound.play()
	coin.queue_free()


func add_score(points: int):
	score += points
	if score_label:
		score_label.text = "BTC SCORE: " + str(score)


# Wyprzedzenie na styk: punkty rosną z combo, +1 BTC, kopniak kamery
func near_miss(pos: Vector3):
	near_misses += 1
	combo = combo + 1 if _combo_timer > 0.0 else 1
	_combo_timer = COMBO_WINDOW
	coins_collected += 1
	add_score(NEAR_MISS_POINTS * combo)
	camera.boost = 1.0
	camera.shake(0.12)
	effects.near_miss(pos, combo)


func crash():
	is_game_over = true
	_game_over_time = Time.get_ticks_msec() / 1000.0
	camera.shake(0.7)
	effects.crash(lambo.global_position)
	lambo.controls_enabled = false
	var was_best = score > save_data["best_score"]
	btc_earned = Progression.finish_run(save_data, coins_collected, score)
	Progression.write_save(save_data, save_path)
	game_over_label.text = "REKT!\nWypadek na autostradzie!\n\nWynik: %d%s\nWyprzedzone auta: %d  (na styk: %d)\n+%d BTC  (razem ₿ %d)" % [
		score, "  NOWY REKORD!" if was_best and score > 0 else "", overtaken, near_misses, btc_earned, save_data["btc"]]
	game_over_label.visible = true
	game_over_panel.visible = true
	game_over_panel.get_parent().get_node("Dim").visible = true
	hint_label.visible = false
	phase_label.visible = false


func update_stats():
	if stats_label:
		stats_label.text = "Wyprzedzone: %d    %d km/h" % [overtaken, roundi(game_speed * 3.6 * 2.0)]


# ---------- Pomocnicze ----------

func make_label(font_size: int) -> Label:
	var label = Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 8)
	return label


func make_button(text: String, color: Color) -> Button:
	var b = Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 110)
	b.add_theme_font_size_override("font_size", 44)
	for state in ["normal", "hover", "pressed", "focus"]:
		var st = StyleBoxFlat.new()
		st.bg_color = color.darkened(0.25) if state == "pressed" else color
		st.set_corner_radius_all(22)
		b.add_theme_stylebox_override(state, st)
	return b
