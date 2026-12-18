extends Node3D
# Lambo Coin - widok zza auta (jak w Subway Surfers) na trzypasmowej autostradzie.
# Lambo stoi w miejscu (z = 0), a droga, auta i monety jadą w stronę kamery (+z).
# Dzień: gęsty ruch. Noc: mniej aut, ale szybkie i zmieniają pasy (z kierunkowskazem).

const Logic = preload("res://lane_logic.gd")
const Models = preload("res://models.gd")
const Progression = preload("res://progression.gd")
const CarModels = preload("res://car_models.gd")
const Towns = preload("res://towns.gd")
const BuildingModels = preload("res://building_models.gd")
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
const ROAD_FLOW = 2.2

const DAY_CAR_COLORS = [
	Color(0.8, 0.08, 0.1), Color(0.1, 0.3, 0.85), Color(0.95, 0.95, 0.97),
	Color(0.12, 0.12, 0.14), Color(0.6, 0.62, 0.66), Color(0.95, 0.65, 0.1), Color(0.1, 0.55, 0.6),
]
const NIGHT_CAR_COLORS = [Color(1.0, 0.1, 0.6), Color(0.2, 0.9, 1.0), Color(0.6, 0.2, 1.0), Color(1.0, 0.85, 0.1)]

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
var _works_rows_left = 0
var events_enabled = true # roboty/bramki/piesi losowo (testy wyłączają)
var _works_lane = 0
var _road_step = 0.0
var tolls_passed = 0
var distance_m = 0.0
var daily_route = false
var contract_done = {}
var daily_bonus = 0
var _rows_spawned = 0
var _sky_lane = 1
var _was_night = false
var _game_over_time = 0.0
var debris = [] # rozbite przez tarczę/nitro auta lecące w powietrze: {node, vel, spin}
# Żywy ruch: korek
var _jam_rows_left = 0
var _jam_lanes = []
# Pościg policji
var police: Dictionary = {} # obs radiowozu (pusty = brak radiowozu na drodze)
var chasing = false
var chase_time_left = 0.0
var escapes = 0
var _next_chase = Logic.POLICE_FIRST_CHASE
var speed_camera: Node3D
var _police_block_timer = 0.0
var caught_by_police = false
var siren: AudioStreamPlayer
var engine_sound: AudioStreamPlayer
var music: AudioStreamPlayer
var _gear_t = 0.0
var sfx = {} # nazwa -> AudioStreamPlayer
var asphalt_mat: ShaderMaterial
var grass_mat: ShaderMaterial
var _uv_road = 0.0
var _uv_grass = 0.0
var bend_mats = [] # materiały długich pasów drogi, wyginane w zakręcie
var curve = 0.0 # aktualne wygięcie drogi (x += curve * z^2)
var _bent = {} # węzeł -> przesunięcie w bok dodane do rysowania zakrętu
# Etap DRIFT: zakręty w lewo i w prawo
var drifting = false
var drift_points = 0.0
var drift_smoke = []
var _drift_dir = 0
const DRIFT_START = 16.0 # s od początku dnia w każdym cyklu
const DRIFT_LENGTH = 18.0
const DRIFT_CURVE = 0.0011
const DRIFT_PERIOD = 9.0 # s: pełny zakręt lewo + prawo
const DRIFT_POINTS_PER_S = 60.0
const DRIFT_BTC_PER_POINTS = 120.0 # co tyle punktów driftu +1 BTC
var headlight: SpotLight3D
var power_label: Label
const POLICE_COLOR = Color(0.85, 0.87, 0.9) # srebrno-biały radiowóz z niebieskim napisem
const COIN_ROW_CHANCE = 0.3 # monety są rzadsze - mają wagę
const BIG_COIN_CHANCE = 0.12 # złota sztabka = 5 BTC
const SHOULDER = 2.2 # pas awaryjny
# Etapy biegu: miasta i hiperprzestrzeń między nimi
var town_index = 0
var space_left = 0.0
var space_mix = 0.0 # 0 = zwykła droga, 1 = pełny kosmos (płynne przejście)
var _space_lane = 1
var _space_rows = 0
var stars: CPUParticles3D
var space_rails = []
var hill_mat: StandardMaterial3D
var clouds_mat: StandardMaterial3D
const SPACE_TIME = 12.0
# Uszkodzenia i klucze
var damage = 0
var keys_collected = 0
var mission_bonus = 0 # BTC za misje wykonane w tym przejeździe
var damage_smoke: CPUParticles3D
var _convoy_cooldown = 0
const SPACE_FLOW = 3.0

var env: Environment
var sky_mat: ProceduralSkyMaterial
var sun: DirectionalLight3D
var lamp_material: StandardMaterial3D
var car_light: OmniLight3D # w nocy oświetla Lambo jak latarnie

var score_label: Label
var speed_label: Label
var damage_label: Label
var pause_panel: Control
# Samouczek przy pierwszych przejazdach (dopóki rekord jest mały)
const TUTORIAL = [
	[1.0, "Przesuń palcem w bok = zmiana pasa"],
	[6.0, "Przesuń w górę = skok nad barierą"],
	[11.0, "Mijaj auta na styk = combo i BTC"],
	[16.0, "Zakręty! Im dłużej w drifcie, tym więcej punktów"],
	[30.0, "Zbieraj power-upy: tarcza, magnes, nitro, Tesla"],
]
var _tutorial_step = 0
var tutorial_on = false
var stats_label: Label
var flight_label: Label
var hint_label: Label
var phase_label: Label
var game_over_label: Label
var go_title: Label
var go_reason: Label
var go_score: Label
var go_record: Label
var go_btc: Label
var go_goal: Label
var go_goal_bar: ProgressBar
var go_tip: Label
# Podpowiedzi po wypadku (zależnie od powodu)
const CRASH_TIPS = {
	"car": ["Zmieniaj pas wcześniej, zanim auto będzie tuż przed Tobą.", "Ominięcie auta na styk daje combo i BTC.", "Tarcza z power-upu przyjmie jedno uderzenie."],
	"wear": ["Otarcia psują auto: 3 otarcia i koniec. Nie zjeżdżaj na pas obok auta.", "Nitro taranuje auta bez szkody."],
	"police": ["Policja hamuje przed Tobą: zjedź na wolny pas od razu.", "Wytrzymaj 22 s pościgu: +25 BTC i klucz."],
	"person": ["Pieszy idzie w poprzek: zjedź na pas, który już minął.", "Z nitro lub tarczą pieszy zdąży odskoczyć."],
}
var game_over_panel: Control
var coin_sound: AudioStreamPlayer


func _ready():
	rng.randomize()
	daily_route = Progression.daily_run
	Progression.daily_run = false
	if daily_route:
		# Trasa dnia: ten sam ciąg losowań (układ aut, zdarzeń) przez cały dzień
		rng.seed = Progression.daily_seed(Progression.today())
	save_data = Progression.load_save(save_path)
	Progression.apply_sound(save_data)
	Progression.apply_quality(save_data, get_viewport())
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
	# Poświata (glow): neony, światła aut i słońce lekko się rozmywają
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_strength = 1.0
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.2
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.06
	var low = save_data.get("quality", "high") == "low"
	if low:
		env.glow_enabled = false
	var world_env = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	sky_mat.sun_angle_max = 25.0
	sky_mat.sky_curve = 0.12
	sky_mat.sky_energy_multiplier = 1.1

	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -30, 0)
	# Cień tylko blisko kamery (auto gracza i najbliższy ruch) - tanio na telefonie
	sun.shadow_enabled = not low
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 32.0
	sun.shadow_blur = 1.5
	add_child(sun)

	coin_sound = AudioStreamPlayer.new()
	if ResourceLoader.exists("res://coin.wav"):
		coin_sound.stream = load("res://coin.wav")
	add_child(coin_sound)
	for n in ["crash", "screech", "powerup", "nitro", "shield"]:
		var player = AudioStreamPlayer.new()
		var path = "res://assets/sounds/%s.wav" % n
		if ResourceLoader.exists(path):
			player.stream = load(path)
		add_child(player)
		sfx[n] = player
	siren = looped_player("siren", -10.0)
	# Silnik: wysokość dźwięku rośnie z prędkością; muzyka w tle
	engine_sound = looped_player("engine", -9.0)
	music = looped_player("music", -13.0)
	if engine_sound.stream:
		engine_sound.play()
	if music.stream:
		music.play()

	# Chmury: płaskie, półprzezroczyste plamy szumu wysoko nad horyzontem
	var cloud_mat = StandardMaterial3D.new()
	cloud_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cloud_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cloud_mat.albedo_texture = cloud_texture()
	cloud_mat.albedo_color = Color(1, 1, 1, 0.55)
	cloud_mat.disable_fog = true
	clouds_mat = cloud_mat
	for i in range(5):
		var q = QuadMesh.new()
		q.size = Vector2(rng.randf_range(140, 220), rng.randf_range(35, 60))
		var c = Models.instance(q, cloud_mat, Vector3(-220 + i * 110 + rng.randf_range(-30, 30), rng.randf_range(70, 110), -300))
		add_child(c)
	# Odległe wzgórza na horyzoncie (za mgłą)
	hill_mat = StandardMaterial3D.new()
	hill_mat.albedo_color = Color(0.2, 0.3, 0.27)
	hill_mat.roughness = 1.0
	var hill_mesh = SphereMesh.new()
	hill_mesh.radial_segments = 16
	hill_mesh.rings = 8
	for i in range(9):
		var hill = Models.instance(hill_mesh, hill_mat, Vector3(-260 + i * 65 + rng.randf_range(-15, 15), -8, -330 - rng.randf_range(0, 60)))
		hill.scale = Vector3(rng.randf_range(50, 90), rng.randf_range(28, 55), 40)
		add_child(hill)


# Chmura: szum wygaszony do brzegów (miękka plama, bez widocznych krawędzi)
func cloud_texture() -> ImageTexture:
	var noise = FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = 0.04
	noise.fractal_octaves = 4
	var w = 128
	var h = 64
	var img = Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		for x in range(w):
			var dx = (x - w * 0.5) / (w * 0.5)
			var dy = (y - h * 0.55) / (h * 0.5)
			var fall = clampf(1.0 - (dx * dx + dy * dy * 1.6), 0.0, 1.0)
			var v = clampf((noise.get_noise_2d(x, y) * 0.5 + 0.5) * 1.6 * fall - 0.35, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, v))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func looped_player(name: String, volume_db: float) -> AudioStreamPlayer:
	var player = AudioStreamPlayer.new()
	var path = "res://assets/sounds/%s.wav" % name
	if ResourceLoader.exists(path):
		var st = load(path).duplicate() as AudioStreamWAV
		st.loop_mode = AudioStreamWAV.LOOP_FORWARD
		st.loop_begin = 0
		st.loop_end = st.data.size() / 2
		player.stream = st
	player.volume_db = volume_db
	add_child(player)
	return player


func play_sfx(name: String, volume_db: float = 0.0, pitch: float = 1.0):
	var player = sfx.get(name)
	if player and player.stream:
		player.volume_db = volume_db
		player.pitch_scale = pitch
		player.play()


# Bezszwowa tekstura szumu: asfalt, trawa
func noise_texture(freq: float, size: int = 256, dark: float = 0.0, light: float = 1.0) -> NoiseTexture2D:
	var noise = FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = freq
	noise.fractal_octaves = 4
	var tex = NoiseTexture2D.new()
	tex.width = size
	tex.height = size
	tex.seamless = true
	tex.noise = noise
	tex.generate_mipmaps = true
	var ramp = Gradient.new()
	ramp.set_color(0, Color(dark, dark, dark))
	ramp.set_color(1, Color(light, light, light))
	tex.color_ramp = ramp
	return tex


# Materiał wyginany w zakręt (patrz shaders/bend.gdshader)
func bend_material(color: Color, roughness: float = 0.8, metallic: float = 0.0, emission: float = 0.0, tex: Texture2D = null, uv_scale: Vector2 = Vector2.ONE, alpha: bool = false) -> ShaderMaterial:
	var mat = ShaderMaterial.new()
	mat.shader = load("res://shaders/bend_alpha.gdshader" if alpha else "res://shaders/bend.gdshader")
	mat.set_shader_parameter("albedo", color)
	mat.set_shader_parameter("roughness", roughness)
	mat.set_shader_parameter("metallic", metallic)
	mat.set_shader_parameter("emission_energy", emission)
	mat.set_shader_parameter("uv_scale", uv_scale)
	if tex:
		mat.set_shader_parameter("tex", tex)
	bend_mats.append(mat)
	return mat


# Powtarzalne drobiazgi (słupki, linie) złączone w jedną siatkę na całą długość drogi.
# parts: [[mesh, material, offset], ...]; kopie co `spacing` metrów od DESPAWN_Z do SPAWN_Z.
# Węzeł przesuwa się z drogą i cofa o `spacing`, więc wygląda jak nieskończony szereg.
func add_merged_row(parts: Array, spacing: float):
	var by_mat = {}
	var count = int(ceilf((DESPAWN_Z - SPAWN_Z) / spacing)) + 2
	for part in parts:
		var mat = part[1]
		if not by_mat.has(mat):
			var st = SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			by_mat[mat] = st
		for k in range(count):
			by_mat[mat].append_from(part[0], 0, Transform3D(Basis(), part[2] + Vector3(0, 0, -k * spacing)))
	var mesh = ArrayMesh.new()
	for mat in by_mat:
		mesh = by_mat[mat].commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	var mi = MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 40.0 # wygięcie w zakręcie dzieje się w shaderze
	mi.position.z = DESPAWN_Z
	add_child(mi)
	scenery.append({"node": mi, "spacing": spacing, "wrap": spacing})


# Długi pas (260 m) podzielony na odcinki, żeby dało się go wygiąć
func strip(size: Vector3) -> BoxMesh:
	var m = BoxMesh.new()
	m.size = size
	m.subdivide_depth = 64
	return m


# Miękki cień pod autem (okrągły gradient) - tańszy niż prawdziwe cienie
func blob_shadow_mesh() -> MeshInstance3D:
	var mi = MeshInstance3D.new()
	var plane = PlaneMesh.new()
	plane.size = Vector2(2.5, 5.0)
	mi.mesh = plane
	if not has_meta("blob_mat"):
		var g = Gradient.new()
		g.set_color(0, Color(0, 0, 0, 0.75))
		g.set_color(1, Color(0, 0, 0, 0))
		var tex = GradientTexture2D.new()
		tex.gradient = g
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(0.5, 0.0)
		var mat = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_texture = tex
		set_meta("blob_mat", mat)
	mi.material_override = get_meta("blob_mat")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position.y = 0.03
	return mi


func setup_road():
	var road_width = Logic.LANE_WIDTH * Logic.LANE_COUNT + 1.2
	var paved = road_width + SHOULDER * 2.0
	# Asfalt z teksturą (ziarno, łaty), przesuwaną razem z jazdą
	asphalt_mat = bend_material(Color(0.25, 0.26, 0.28), 0.88, 0.0, 0.0, noise_texture(0.35, 256, 0.75, 1.0), Vector2(paved / 5.0, 260.0 / 5.0))
	var road_plane = PlaneMesh.new()
	road_plane.size = Vector2(paved, 260)
	road_plane.subdivide_depth = 80
	road_plane.subdivide_width = 2
	add_child(Models.instance(road_plane, asphalt_mat, Vector3(0, 0, -110)))
	# Trawa za barierami
	grass_mat = bend_material(Color(0.32, 0.5, 0.25), 1.0, 0.0, 0.0, noise_texture(0.08, 256, 0.55, 1.0), Vector2(40.0 / 6.0, 260.0 / 6.0))
	var grass_plane = PlaneMesh.new()
	grass_plane.size = Vector2(40, 260)
	grass_plane.subdivide_depth = 64
	grass_plane.subdivide_width = 4
	var white = Models.material(Color(0.92, 0.92, 0.9), 0.0, 0.6, 0.3)
	var white_line = bend_material(Color(0.92, 0.92, 0.9), 0.6, 0.0, 0.3)
	# Ciemniejsze, wyjeżdżone koleiny na każdym pasie
	var rut = bend_material(Color(0.0, 0.0, 0.0, 0.08), 1.0, 0.0, 0.0, null, Vector2.ONE, true)
	var rut_mesh = strip(Vector3(0.45, 0.005, 260))
	for i in range(Logic.LANE_COUNT):
		for side in [-1, 1]:
			add_child(Models.instance(rut_mesh, rut, Vector3(Logic.lane_x(i) + side * 0.8, 0.006, -110)))
	var rail = bend_material(Color(0.72, 0.74, 0.78), 0.3, 0.85)
	for side in [-1, 1]:
		var edge = side * road_width * 0.5
		# Ciągła linia krawędziowa i pas awaryjny
		add_child(Models.instance(strip(Vector3(0.18, 0.02, 260)), white_line, Vector3(edge - side * 0.35, 0.012, -110)))
		add_child(Models.instance(grass_plane, grass_mat, Vector3(side * (paved * 0.5 + 20.0), -0.03, -110)))
		# Bariera energochłonna (stalowa taśma) na słupkach
		var rx = side * (paved * 0.5 + 0.25)
		add_child(Models.instance(strip(Vector3(0.08, 0.34, 260)), rail, Vector3(rx, 0.62, -110)))
		add_child(Models.instance(strip(Vector3(0.05, 0.08, 260)), rail, Vector3(rx + side * 0.03, 0.85, -110)))
	# Słupki barierki z odblaskami: jedna wspólna siatka na całą długość (2 wywołania rysowania zamiast ~170)
	var post_mat = bend_material(Color(0.45, 0.47, 0.5), 0.4, 0.7)
	var reflector = bend_material(Color(1.0, 0.6, 0.1), 0.4, 0.0, 1.5)
	var post_parts = []
	for side in [-1, 1]:
		var px = side * (paved * 0.5 + 0.38)
		post_parts.append([Models.box(Vector3(0.12, 0.8, 0.12)), post_mat, Vector3(px, 0.4, 0)])
		post_parts.append([Models.box(Vector3(0.04, 0.1, 0.08)), reflector, Vector3(px - side * 0.14, 0.62, 0)])
	add_merged_row(post_parts, 4.0)
	# Drzewa między autostradą a miastem
	var z0 = DESPAWN_Z
	while z0 > SPAWN_Z - 9.0:
		for side in [-1, 1]:
			var tree = make_tree(side, z0)
			add_child(tree)
			scenery.append({"node": tree, "spacing": 9.0, "kind": "tree", "town": town_index, "side": side})
		z0 -= 9.0

	# Neonowe szyny widoczne tylko w hiperprzestrzeni
	var neon = bend_material(Color(0.2, 0.9, 1.0), 0.3, 0.0, 4.0)
	for i in range(Logic.LANE_COUNT + 1):
		var x = Logic.lane_x(0) - Logic.LANE_WIDTH * 0.5 + i * Logic.LANE_WIDTH
		var r = Models.instance(strip(Vector3(0.12, 0.06, 260)), neon, Vector3(x, 0.04, -110))
		r.visible = false
		add_child(r)
		space_rails.append(r)
	# Gwiazdy lecące na kamerę
	stars = CPUParticles3D.new()
	stars.amount = 220
	stars.lifetime = 1.6
	stars.emitting = false
	stars.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	stars.emission_box_extents = Vector3(60, 30, 5)
	stars.position = Vector3(0, 18, -160)
	stars.direction = Vector3(0, 0, 1)
	stars.spread = 0.0
	stars.gravity = Vector3.ZERO
	stars.initial_velocity_min = 110.0
	stars.initial_velocity_max = 160.0
	var star_mesh = BoxMesh.new()
	star_mesh.size = Vector3(0.12, 0.12, 5.0)
	var star_mat = StandardMaterial3D.new()
	star_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	star_mat.albedo_color = Color(0.8, 0.9, 1.0)
	star_mesh.material = star_mat
	stars.mesh = star_mesh
	add_child(stars)


	# Przerywane linie między pasami: też jedna siatka
	var dash_parts = []
	for i in range(1, Logic.LANE_COUNT):
		var x = (Logic.lane_x(i - 1) + Logic.lane_x(i)) * 0.5
		dash_parts.append([Models.box(Vector3(0.16, 0.02, 3.0)), white_line, Vector3(x, 0.01, 0)])
	add_merged_row(dash_parts, DASH_SPACING)

	var z = DESPAWN_Z
	# Latarnie
	z = DESPAWN_Z
	while z > SPAWN_Z - LAMP_SPACING:
		for side in [-1, 1]:
			var lamp = Models.street_lamp(side)
			set_visibility_range(lamp, 110.0)
			lamp.position = Vector3(side * (road_width * 0.5 + SHOULDER + 0.9), 0, z)
			add_child(lamp)
			scenery.append({"node": lamp, "spacing": LAMP_SPACING, "kind": "deco"})
			lamp_material = lamp.get_node("Head").material_override
		z -= LAMP_SPACING


func town() -> Dictionary:
	return Towns.TOWNS[town_index]


# Drzewo w stylu miasta: iglaste/liściaste, palma, sakura, okrągłe
# Daleko za mgłą drobiazgi nie są rysowane (odległość od kamery).
func set_visibility_range(node: Node, dist: float):
	for c in node.find_children("*", "GeometryInstance3D", true, false):
		(c as GeometryInstance3D).visibility_range_end = dist


func make_tree(side: int, z: float) -> Node3D:
	var paved = Logic.LANE_WIDTH * Logic.LANE_COUNT + 1.2 + SHOULDER * 2.0
	var tree = Node3D.new()
	tree.position = Vector3(side * rng.randf_range(paved * 0.5 + 2.5, paved * 0.5 + 6.0), 0, z + rng.randf_range(-2, 2))
	var sc = rng.randf_range(0.8, 1.3)
	tree.scale = Vector3(sc, sc, sc)
	var kind = town()["trees"]
	if kind == "mixed":
		kind = "pine" if rng.randf() < 0.5 else "round"
	var trunk = Models.material(Color(0.3, 0.2, 12.0 / 100.0), 0.0, 0.9)
	match kind:
		"palm":
			tree.add_child(Models.instance(Models.cylinder(0.14, 5.0, 6), Models.material(Color(0.5, 0.38, 0.22), 0.0, 0.9), Vector3(0, 2.5, 0)))
			var leaf = Models.material(Color(0.2, 0.5, 0.15), 0.0, 0.8)
			for k in range(6):
				var frond = Models.instance(Models.box(Vector3(0.35, 0.06, 2.4)), leaf, Vector3(0, 5.0, 0))
				frond.rotation = Vector3(-0.5, k * TAU / 6.0, 0)
				frond.position += Vector3(sin(k * TAU / 6.0), -0.3, cos(k * TAU / 6.0)) * 0.9
				tree.add_child(frond)
		"pine":
			var crown = CylinderMesh.new()
			crown.top_radius = 0.0
			crown.bottom_radius = 1.4
			crown.height = 4.2
			crown.radial_segments = 8
			tree.add_child(Models.instance(Models.cylinder(0.16, 1.6, 6), trunk, Vector3(0, 0.8, 0)))
			tree.add_child(Models.instance(crown, Models.material(Color(0.14, 0.32, 0.14), 0.0, 0.9), Vector3(0, 3.4, 0)))
		_:
			var ball = SphereMesh.new()
			ball.radius = 1.6
			ball.height = 3.0
			ball.radial_segments = 8
			ball.rings = 4
			var c = Color(1.0, 0.65, 0.8) if kind == "sakura" else Color(0.24, 0.42, 0.16)
			tree.add_child(Models.instance(Models.cylinder(0.16, 1.6, 6), trunk, Vector3(0, 0.8, 0)))
			tree.add_child(Models.instance(ball, Models.material(c, 0.0, 0.9), Vector3(0, 2.9, 0)))
	set_visibility_range(tree, 120.0)
	return tree


# Najwyższy punkt wszystkich siatek węzła (w jego układzie, bez obrotu).
func mesh_top(node: Node3D) -> float:
	var top = 0.0
	for c in node.find_children("*", "MeshInstance3D", true, false):
		var mi = c as MeshInstance3D
		if mi.mesh:
			var t = mi.transform
			var p = mi.get_parent()
			while p != node and p is Node3D:
				t = (p as Node3D).transform * t
				p = p.get_parent()
			top = maxf(top, (t * mi.mesh.get_aabb()).end.y)
	return top if top > 0.0 else 20.0


var _sign_back: StandardMaterial3D

# Neon na dachu: ciemna tablica na dwóch słupkach + świecący napis, zwrócony w stronę drogi.
func roof_sign(text: String, neon: Color, top: float, yaw: float) -> Node3D:
	if _sign_back == null:
		_sign_back = StandardMaterial3D.new()
		_sign_back.albedo_color = Color(0.06, 0.06, 0.08)
		_sign_back.roughness = 0.6
	var root = Node3D.new()
	root.position.y = top
	root.rotation.y = yaw
	var w = text.length() * 1.25 + 2.0
	var back = MeshInstance3D.new()
	var box = BoxMesh.new()
	box.size = Vector3(w, 3.0, 0.3)
	back.mesh = box
	back.material_override = _sign_back
	back.position.y = 3.2
	back.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(back)
	for x in [-w * 0.35, w * 0.35]:
		var post = MeshInstance3D.new()
		var pm = BoxMesh.new()
		pm.size = Vector3(0.25, 1.8, 0.25)
		post.mesh = pm
		post.material_override = _sign_back
		post.position = Vector3(x, 0.9, 0)
		root.add_child(post)
	var board = Label3D.new()
	board.text = text
	board.pixel_size = 0.018
	board.font_size = 110
	board.outline_size = 0
	board.modulate = neon * 1.6
	board.position = Vector3(0, 3.2, 0.17)
	root.add_child(board)
	return root


func make_building(side: int, z: float) -> Node3D:
	var t = town()
	var signs = t["signs"]
	var text = signs[rng.randi_range(0, signs.size() - 1)] if rng.randf() < 0.3 else ""
	var neons = t["neons"]
	var neon = neons[rng.randi_range(0, neons.size() - 1)]
	var types = t["types"]
	var key = types[rng.randi_range(0, types.size() - 1)]
	var b: Node3D
	if BuildingModels.exists(key):
		# Budynek z Blendera (prawdziwe okna, gzymsy, balkony, dachy)
		b = BuildingModels.make(key, t["walls"][rng.randi_range(0, t["walls"].size() - 1)], neon)
		b.rotation.y = PI * 0.5 if rng.randf() < 0.5 else 0.0
		if text != "":
			b.add_child(roof_sign(text, neon, mesh_top(b) , -b.rotation.y - side * 0.4))
	else:
		b = Models.building(rng, t["walls"], neon, text, t["height"].x, t["height"].y)
	b.position = Vector3(side * rng.randf_range(17.0, 21.0), 0, z + rng.randf_range(-1.5, 1.5))
	return b


func setup_city():
	var z = DESPAWN_Z
	while z > SPAWN_Z - BUILDING_SPACING:
		for side in [-1, 1]:
			var b = make_building(side, z)
			add_child(b)
			scenery.append({"node": b, "spacing": BUILDING_SPACING, "kind": "building", "town": town_index, "side": side})
		z -= BUILDING_SPACING


func setup_lambo():
	lambo = Node3D.new()
	lambo.name = "Lambo"
	lambo.set_script(load("res://Lambo.gd"))
	# Węzeł nazywa się "Huracan" (tak oczekuje Lambo.gd), w środku model Toro Verde z Blendera
	var huracan = Node3D.new()
	huracan.name = "Huracan"
	var car_key = save_data["car"] if CarModels.exists(save_data["car"]) else CarModels.PLAYER_CAR
	if CarModels.exists(car_key):
		var model = CarModels.make(car_key, Progression.car_color(save_data))
		model.name = "Model"
		# Auto gracza rzuca prawdziwy cień
		for mi in model.find_children("*", "MeshInstance3D", true, false):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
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
	# Dym spod maski po otarciach
	damage_smoke = make_smoke(10, 1.1, 0.22)
	damage_smoke.position = Vector3(0, 0.9, -1.4)
	damage_smoke.direction = Vector3(0, 1, 0.8)
	damage_smoke.spread = 20.0
	damage_smoke.initial_velocity_min = 2.0
	damage_smoke.initial_velocity_max = 3.5
	lambo.add_child(damage_smoke)
	# Dym spod tylnych kół w drifcie
	for side in [-1, 1]:
		var smoke = make_smoke(22, 0.7, 0.2)
		smoke.position = Vector3(side * 0.8, 0.15, 1.4)
		smoke.direction = Vector3(side * 0.6, 0.4, 1)
		smoke.spread = 25.0
		smoke.initial_velocity_min = 3.0
		smoke.initial_velocity_max = 6.0
		lambo.add_child(smoke)
		drift_smoke.append(smoke)
	# Reflektory w nocy oświetlają drogę przed autem
	headlight = SpotLight3D.new()
	headlight.position = Vector3(0, 0.9, -2.0)
	headlight.rotation_degrees = Vector3(-6, 0, 0)
	headlight.spot_range = 45.0
	headlight.spot_angle = 28.0
	headlight.light_color = Color(1.0, 0.95, 0.85)
	lambo.add_child(headlight)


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


var _smoke_mat: StandardMaterial3D

func smoke_material() -> StandardMaterial3D:
	if _smoke_mat == null:
		var g = Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.55))
		var tex = GradientTexture2D.new()
		tex.gradient = g
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		tex.width = 64
		tex.height = 64
		_smoke_mat = StandardMaterial3D.new()
		_smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_smoke_mat.vertex_color_use_as_albedo = true
		_smoke_mat.albedo_texture = tex
		_smoke_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		_smoke_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _smoke_mat


func make_smoke(amount: int, lifetime: float, size: float) -> CPUParticles3D:
	var p = CPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.emitting = false
	p.local_coords = false
	p.gravity = Vector3(0, 0.5, 0)
	# Miękki obłok: płaski kwadrat zawsze zwrócony do kamery z rozmytym kółkiem
	var mesh = QuadMesh.new()
	mesh.size = Vector2.ONE * size * 3.0
	mesh.material = smoke_material()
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
	ui.process_mode = Node.PROCESS_MODE_ALWAYS # przyciski pauzy działają w czasie pauzy
	add_child(ui)
	# Kontener na cały ekran: etykiety trzymają się rogów na każdym telefonie
	var hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(hud)

	# Panel wyniku: ciemne tło pod liczbami, żeby były czytelne na jasnym niebie
	var score_panel = PanelContainer.new()
	score_panel.position = Vector2(18, 18)
	var sp = StyleBoxFlat.new()
	sp.bg_color = Color(0.02, 0.03, 0.05, 0.55)
	sp.set_corner_radius_all(18)
	sp.content_margin_left = 18
	sp.content_margin_right = 18
	sp.content_margin_top = 8
	sp.content_margin_bottom = 8
	score_panel.add_theme_stylebox_override("panel", sp)
	score_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(score_panel)
	var score_box = VBoxContainer.new()
	score_panel.add_child(score_box)
	score_label = make_label(40)
	score_label.text = "BTC SCORE: 0"
	score_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	score_box.add_child(score_label)
	stats_label = make_label(24)
	score_box.add_child(stats_label)
	# Prędkościomierz w prawym dolnym rogu
	speed_label = make_label(64)
	speed_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	speed_label.offset_left = -300
	speed_label.offset_top = -150
	speed_label.offset_right = -30
	speed_label.offset_bottom = -40
	speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	speed_label.add_theme_constant_override("outline_size", 12)
	hud.add_child(speed_label)
	# Stan auta (otarcia)
	damage_label = make_label(28)
	damage_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	damage_label.offset_left = 30
	damage_label.offset_top = -100
	damage_label.offset_bottom = -50
	damage_label.offset_right = 400
	hud.add_child(damage_label)
	# Pauza
	var pause_btn = make_button("II", Color(0.02, 0.03, 0.05, 0.55))
	pause_btn.name = "PauseButton"
	pause_btn.custom_minimum_size = Vector2(96, 96)
	pause_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	pause_btn.offset_left = -116
	pause_btn.offset_right = -20
	pause_btn.offset_top = 20
	pause_btn.offset_bottom = 116
	pause_btn.add_theme_font_size_override("font_size", 40)
	pause_btn.pressed.connect(toggle_pause)
	hud.add_child(pause_btn)
	update_stats()

	flight_label = make_label(36)
	flight_label.add_theme_color_override("font_color", Color(0.5, 0.95, 1.0))
	flight_label.position = Vector2(30, 150)
	flight_label.visible = false
	hud.add_child(flight_label)

	power_label = make_label(30)
	power_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	power_label.position = Vector2(30, 140)
	power_label.visible = false
	hud.add_child(power_label)

	phase_label = make_label(42)
	phase_label.add_theme_constant_override("outline_size", 14)
	phase_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	phase_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	phase_label.offset_top = 230
	phase_label.modulate.a = 0.0
	phase_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hud.add_child(phase_label)

	hint_label = make_label(30)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	hint_label.offset_top = 320
	hint_label.text = ""
	tutorial_on = save_data["best_score"] < 1500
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

	# Karta wyniku: tytuł, powód, duży wynik, statystyki, BTC, cel (następne auto), podpowiedź
	var card = PanelContainer.new()
	card.name = "GameOverCard"
	var cs = StyleBoxFlat.new()
	cs.bg_color = Color(0.06, 0.07, 0.1, 0.94)
	cs.set_corner_radius_all(28)
	cs.border_color = Color(0.9, 0.2, 0.2)
	cs.set_border_width_all(3)
	cs.content_margin_left = 28
	cs.content_margin_right = 28
	cs.content_margin_top = 22
	cs.content_margin_bottom = 22
	card.add_theme_stylebox_override("panel", cs)
	game_over_panel.add_child(card)
	var col = VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	card.add_child(col)
	go_title = make_label(70)
	go_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	go_title.add_theme_color_override("font_color", Color(1.0, 0.3, 0.25))
	col.add_child(go_title)
	go_reason = make_label(26)
	go_reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	go_reason.add_theme_color_override("font_color", Color(0.8, 0.8, 0.85))
	col.add_child(go_reason)
	go_score = make_label(80)
	go_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(go_score)
	go_record = make_label(28)
	go_record.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	go_record.add_theme_color_override("font_color", Color(1.0, 0.8, 0.2))
	col.add_child(go_record)
	game_over_label = make_label(24)
	game_over_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	game_over_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	game_over_label.custom_minimum_size.x = 540
	game_over_label.visible = false
	col.add_child(game_over_label)
	go_btc = make_label(42)
	go_btc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	go_btc.add_theme_color_override("font_color", Color(1.0, 0.78, 0.15))
	col.add_child(go_btc)
	go_goal = make_label(22)
	go_goal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(go_goal)
	go_goal_bar = ProgressBar.new()
	go_goal_bar.show_percentage = false
	go_goal_bar.custom_minimum_size = Vector2(0, 16)
	var bg = StyleBoxFlat.new()
	bg.bg_color = Color(0.18, 0.18, 0.24)
	bg.set_corner_radius_all(8)
	var fill = StyleBoxFlat.new()
	fill.bg_color = Color(0.3, 0.85, 0.3)
	fill.set_corner_radius_all(8)
	go_goal_bar.add_theme_stylebox_override("background", bg)
	go_goal_bar.add_theme_stylebox_override("fill", fill)
	col.add_child(go_goal_bar)
	go_tip = make_label(22)
	go_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	go_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	go_tip.add_theme_color_override("font_color", Color(0.55, 0.9, 1.0))
	col.add_child(go_tip)

	var again = make_button("JESZCZE RAZ", Color(0.1, 0.75, 0.25))
	again.name = "AgainButton"
	again.pressed.connect(restart)
	game_over_panel.add_child(again)
	var garage = make_button("GARAŻ", Color(0.95, 0.55, 0.05))
	garage.name = "GarageButton"
	garage.pressed.connect(go_to_garage)
	game_over_panel.add_child(garage)

	# Menu pauzy
	pause_panel = VBoxContainer.new()
	pause_panel.set_anchors_preset(Control.PRESET_CENTER)
	pause_panel.offset_left = -280
	pause_panel.offset_right = 280
	pause_panel.offset_top = -280
	pause_panel.offset_bottom = 280
	pause_panel.add_theme_constant_override("separation", 24)
	pause_panel.visible = false
	pause_panel.process_mode = Node.PROCESS_MODE_ALWAYS
	hud.add_child(pause_panel)
	var pl = make_label(56)
	pl.text = "PAUZA"
	pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_panel.add_child(pl)
	var resume = make_button("GRAJ DALEJ", Color(0.1, 0.75, 0.25))
	resume.pressed.connect(toggle_pause)
	pause_panel.add_child(resume)
	var quit_btn = make_button("GARAŻ", Color(0.95, 0.55, 0.05))
	quit_btn.pressed.connect(func():
		get_tree().paused = false
		go_to_garage())
	pause_panel.add_child(quit_btn)
	var snd = make_button("", Color(0.25, 0.27, 0.34))
	snd.name = "PauseSound"
	snd.text = "DŹWIĘK: " + ("WŁ" if save_data.get("sound", true) else "WYŁ")
	snd.pressed.connect(func():
		save_data["sound"] = not save_data.get("sound", true)
		Progression.apply_sound(save_data)
		Progression.write_save(save_data, save_path)
		snd.text = "DŹWIĘK: " + ("WŁ" if save_data["sound"] else "WYŁ"))
	pause_panel.add_child(snd)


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
	BuildingModels.set_night(d)
	car_light.light_energy = lerpf(0.0, 2.0, d)
	car_light.visible = d > 0.05
	headlight.light_energy = lerpf(0.0, 4.0, d)
	headlight.visible = d > 0.05
	var asphalt_color = Color(0.17, 0.175, 0.19).lerp(Color(0.2, 0.2, 0.24), d)
	if lamp_material:
		lamp_material.emission_energy_multiplier = lerpf(0.2, 5.0, d)
	# Kolory miasta: horyzont, trawa, wzgórza
	var t = town()
	sky_mat.sky_horizon_color = t["horizon"].lerp(Color(0.1, 0.06, 0.2), d).lerp(Color(1.0, 0.5, 0.25), dusk * 0.6)
	sky_mat.ground_horizon_color = sky_mat.sky_horizon_color
	var grass_color = t["ground"].lerp(t["ground"] * 0.4, d)
	hill_mat.albedo_color = t["hills"].lerp(Color(0.04, 0.04, 0.07), d)
	clouds_mat.albedo_color = Color(1, 1, 1, 0.55).lerp(Color(0.3, 0.3, 0.45, 0.25), d).lerp(Color(1, 1, 1, 0), space_mix)
	if space_mix > 0.0:
		# Kosmos: czarne niebo, ciemna droga, bez słońca
		var m = space_mix
		sky_mat.sky_top_color = sky_mat.sky_top_color.lerp(Color(0.0, 0.0, 0.02), m)
		sky_mat.sky_horizon_color = sky_mat.sky_horizon_color.lerp(Color(0.12, 0.02, 0.25), m)
		sky_mat.ground_horizon_color = sky_mat.sky_horizon_color
		sky_mat.ground_bottom_color = sky_mat.ground_bottom_color.lerp(Color(0, 0, 0.02), m)
		sun.light_energy = lerpf(sun.light_energy, 0.35, m)
		env.fog_light_color = env.fog_light_color.lerp(Color(0.05, 0.0, 0.12), m)
		asphalt_color = asphalt_color.lerp(Color(0.05, 0.05, 0.12), m)
		grass_color = grass_color.lerp(Color(0.0, 0.0, 0.03), m)
	asphalt_mat.set_shader_parameter("albedo", asphalt_color)
	# Odbicia w lakierze: niebo, jasny horyzont, ciemna droga
	CarModels.set_environment(sky_mat.sky_top_color.lerp(sky_mat.sky_horizon_color, 0.4) * lerpf(1.0, 0.6, d),
		sky_mat.sky_horizon_color.lerp(Color.WHITE, 0.5 * (1.0 - d)) * lerpf(1.0, 0.8, d), asphalt_color * 0.3)
	grass_mat.set_shader_parameter("albedo", grass_color)


func show_phase_message(text: String, color: Color):
	phase_label.text = text
	phase_label.add_theme_color_override("font_color", color)
	phase_label.modulate.a = 1.8 # >1: napis stoi ~2 s, potem znika


# ---------- Pętla gry ----------

func _physics_process(delta):
	# Logika gry liczy się na prostej drodze; zakręt dokładamy tylko do rysowania
	unbend_world()
	_tick(delta)
	bend_world()


func _tick(delta):
	if hint_label.modulate.a > 0.0:
		hint_label.modulate.a = maxf(0.0, hint_label.modulate.a - delta * 0.35)
	if phase_label.modulate.a > 0.0:
		phase_label.modulate.a = maxf(0.0, phase_label.modulate.a - delta * 0.3)

	if is_game_over:
		lambo.ground_speed = 0.0
		update_debris(delta)
		return

	time_alive += delta
	if tutorial_on and _tutorial_step < TUTORIAL.size() and time_alive >= TUTORIAL[_tutorial_step][0]:
		hint_label.text = TUTORIAL[_tutorial_step][1]
		hint_label.modulate.a = 1.6
		_tutorial_step += 1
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
	var flow = ROAD_FLOW
	update_stage(delta)
	if space_left > 0.0:
		flow = SPACE_FLOW
		step *= 1.0 + (SPACE_FLOW - ROAD_FLOW)
		camera.boost = 1.0
	elif lambo.nitro_left > 0.0:
		# Nitro: wszystko płynie szybciej, auta przed nami zbliżają się szybciej
		flow = Logic.NITRO_FLOW
		step *= 1.0 + (Logic.NITRO_FLOW - ROAD_FLOW)
		camera.boost = 1.0
	var road_step = step * flow
	_road_step = road_step
	if not is_game_over:
		distance_m += road_step
	lambo.ground_speed = game_speed * flow
	camera.speed_ratio = (game_speed - START_SPEED) / (MAX_SPEED - START_SPEED)
	effects.set_speed(1.0 if lambo.nitro_left > 0.0 or space_left > 0.0 else camera.speed_ratio)
	update_engine_sound(delta, flow)
	_uv_road = fmod(_uv_road - road_step / 5.0, 1.0)
	_uv_grass = fmod(_uv_grass - road_step / 6.0, 1.0)
	asphalt_mat.set_shader_parameter("uv_offset", Vector2(0, _uv_road))
	grass_mat.set_shader_parameter("uv_offset", Vector2(0, _uv_grass))
	update_drift(delta)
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
		if item.has("wrap"):
			if node.position.z > DESPAWN_Z:
				node.position.z -= item["wrap"]
			continue
		if node.position.z > DESPAWN_Z:
			# Zawijamy na koniec kolumny, zachowując równe odstępy
			var span = ceilf((DESPAWN_Z - SPAWN_Z) / item["spacing"] + 1.0) * item["spacing"]
			node.position.z -= span
			if item.has("town") and item["town"] != town_index:
				# Nowe miasto: budynki i drzewa podmieniają się daleko na horyzoncie
				var fresh = make_building(item["side"], node.position.z) if item["kind"] == "building" else make_tree(item["side"], node.position.z)
				fresh.visible = node.visible
				node.queue_free()
				add_child(fresh)
				item["node"] = fresh
				item["town"] = town_index

	update_traffic(delta, step)
	if is_game_over:
		return
	lambo.floor_height = floor_under_car()
	update_police(delta, step, road_step)
	if is_game_over:
		return
	update_debris(delta)

	for i in range(coins.size() - 1, -1, -1):
		var coin = coins[i]
		coin.position.z += step
		coin.rotation.y += 4.0 * delta
		if lambo.magnet_left > 0.0 and Logic.magnet_pulls(lambo.position, coin.position):
			# Magnes: moneta leci do auta
			coin.position = coin.position.move_toward(lambo.position + Vector3(0, 0.7, 0), 35.0 * delta)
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
			collect_powerup(p)
			powerups.remove_at(i)
		elif p.position.z > DESPAWN_Z:
			p.queue_free()
			powerups.remove_at(i)

	flight_label.visible = lambo.flight_time_left > 0.0
	if flight_label.visible:
		flight_label.text = "LATAJĄCA TESLA: %ds" % ceili(lambo.flight_time_left)
	var active = []
	if lambo.shield_left > 0.0:
		active.append("TARCZA %ds" % ceili(lambo.shield_left))
	if lambo.magnet_left > 0.0:
		active.append("MAGNES %ds" % ceili(lambo.magnet_left))
	if lambo.nitro_left > 0.0:
		active.append("NITRO %ds" % ceili(lambo.nitro_left))
	if chasing:
		active.append("POŚCIG %ds" % ceili(chase_time_left))
	if drifting:
		active.append("DRIFT %d" % roundi(drift_points))
	power_label.text = "   ".join(active)
	power_label.visible = not active.is_empty()

	_distance_since_row += step
	if _distance_since_row >= row_gap():
		_distance_since_row = 0.0
		spawn_row(SPAWN_Z)

	update_stats()


func update_traffic(delta: float, step: float):
	for i in range(obstacles.size() - 1, -1, -1):
		var obs = obstacles[i]
		var node = obs["node"]
		if obs["kind"] == "police":
			# Radiowóz ma własny ruch (update_police); tu tylko zderzenia
			if node.position.z < lambo.position.z + 2.0 and Logic.hits_obstacle(lambo.position, node.position, obs["size"]):
				if lambo.nitro_left > 0.0:
					smash(i, false)
					continue
				if lambo.is_invulnerable():
					continue
				if lambo.has_shield():
					smash(i, true)
					continue
				caught_by_police = true
				crash()
				return
			continue
		if obs.get("static", false):
			node.position.z += _road_step
		else:
			node.position.z += step * obs["mult"]
		if obs["kind"] == "person":
			update_person(obs, delta)
		if obs["kind"] == "toll_gate":
			# Otwarta bramka: przejazd przez nią = opłata zwrócona w BTC
			if not obs["passed"] and node.position.z > lambo.position.z:
				obs["passed"] = true
				if lambo.lane == obs["lane"] and lambo.is_on_ground():
					tolls_passed += 1
					coins_collected += Logic.TOLL_REWARD
					effects.popup(lambo.global_position + Vector3(0, 2.5, -2), "BRAMKA +%d BTC" % Logic.TOLL_REWARD, Color(0.4, 1.0, 0.5))
					play_sfx("powerup", -8.0)
			if node.position.z > DESPAWN_Z + 6.0:
				node.queue_free()
				obstacles.remove_at(i)
			continue
		if obs["kind"] in ["carrier", "truck"]:
			# Laweta / ciężarówka: można po niej jeździć, ale nie wjechać w jej tył czy bok
			if node.position.z - Logic.vehicle_length(obs["kind"]) * 0.5 > DESPAWN_Z:
				node.queue_free()
				obstacles.remove_at(i)
				continue
			if not obs["passed"] and node.position.z - Logic.vehicle_length(obs["kind"]) * 0.5 > lambo.position.z + Logic.LAMBO_SIZE.z * 0.5:
				obs["passed"] = true
				overtaken += 1
			if Logic.hits_vehicle(obs["kind"], lambo.position, node.position) and not lambo.is_invulnerable():
				if lambo.has_shield():
					lambo.use_shield()
					lambo.bounce_back()
					play_sfx("shield")
				elif Logic.is_side_swipe(lambo.is_changing_lane(), lambo.position, node.position):
					side_swipe(node.global_position)
					if is_game_over:
						return
				else:
					crash(obs)
					return
			continue
		if not obs.get("static", false):
			update_braking(obs, delta)
		if obs["hazard"]:
			var on = fmod(Time.get_ticks_msec() / 1000.0, 0.7) > 0.35
			for b in obs["blinkers"]:
				b.visible = on
		if not obs["wheels"].is_empty():
			# Auto jedzie do przodu: koła kręcą się z jego własną prędkością
			CarModels.roll_wheels(obs["wheels"], step * (ROAD_FLOW - obs["mult"]), 0.33)
		if obs["state"] != "" and not obs.get("static", false):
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
		elif Logic.hits_obstacle(lambo.position, node.position, obs["size"]):
			if obs["kind"] == "person":
				if obs["state"] == "dodge":
					continue
				if lambo.nitro_left > 0.0 or lambo.has_shield() or lambo.is_invulnerable():
					# Pieszy w ostatniej chwili odskakuje na pobocze
					obs["state"] = "dodge"
					if lambo.has_shield() and lambo.nitro_left <= 0.0 and not lambo.is_invulnerable():
						lambo.use_shield()
					continue
				crash(obs)
				return
			if lambo.nitro_left > 0.0:
				smash(i, false) # nitro taranuje
			elif lambo.is_invulnerable():
				pass
			elif lambo.has_shield():
				smash(i, true)
			elif obs["kind"] == "car" and Logic.is_side_swipe(lambo.is_changing_lane(), lambo.position, node.position):
				side_swipe(node.global_position)
				if is_game_over:
					return
			else:
				crash(obs)
				return


# ---------- Pościg policji ----------
# Fotoradar na poboczu -> błysk -> radiowóz wyprzedza gracza, ustawia się przed nim
# i co kilka sekund zajeżdża mu drogę i hamuje. Trzeba zmienić pas. Po 22 s ucieczka = BTC.

func update_police(delta: float, step: float, road_step: float):
	if speed_camera:
		speed_camera.position.z += road_step
		var flash = speed_camera.get_node("Flash") as OmniLight3D
		flash.light_energy = maxf(0.0, flash.light_energy - delta * 30.0)
		if not chasing and speed_camera.position.z > -6.0:
			flash.light_energy = 14.0
			start_chase()
		if speed_camera.position.z > DESPAWN_Z:
			speed_camera.queue_free()
			speed_camera = null
	elif not chasing and police.is_empty() and time_alive >= _next_chase and not lambo.is_flying() and space_left <= 0.0 and not drifting:
		spawn_speed_camera()

	if police.is_empty():
		return
	if chasing:
		chase_time_left -= delta
		if chase_time_left <= 0.0:
			end_chase(true)
	var node: Node3D = police["node"]
	var z = node.position.z
	# Koguty: na zmianę czerwony i niebieski
	var blue = fmod(Time.get_ticks_msec() / 1000.0, 0.3) > 0.15
	police["bar"][0].visible = blue
	police["bar"][1].visible = not blue
	police["light"].light_color = Color(0.2, 0.4, 1.0) if blue else Color(1.0, 0.15, 0.1)
	CarModels.roll_wheels(police["wheels"], road_step, 0.33)
	match police["pstate"]:
		"overtake":
			z -= Logic.POLICE_OVERTAKE_SPEED * delta
			if z <= Logic.POLICE_AHEAD_Z:
				police["pstate"] = "cruise"
				_police_block_timer = Logic.POLICE_BLOCK_EVERY
		"cruise":
			z = move_toward(z, Logic.POLICE_AHEAD_Z, 12.0 * delta)
			police_dodge_traffic(z)
			_police_block_timer -= delta
			if _police_block_timer <= 0.0 and not lambo.is_flying():
				_police_block_timer = Logic.POLICE_BLOCK_EVERY
				if police["lane"] == lambo.lane:
					start_police_brake()
				elif Logic.police_can_block(lambo.lane, z, police_snapshot()):
					police["lane"] = lambo.lane
					police["pstate"] = "block"
					play_sfx("screech", -6.0)
		"block":
			if node.position.x == Logic.lane_x(police["lane"]):
				start_police_brake()
		"brake":
			# Hamuje przed graczem, dopóki ten nie zjedzie z pasa (max 2.5 s)
			z += 10.0 * delta
			police["ptimer"] -= delta
			if police["lane"] != lambo.lane or police["ptimer"] <= 0.0 or lambo.is_flying():
				CarModels.set_brake(node, false)
				police["pstate"] = "recover"
		"recover":
			z = move_toward(z, Logic.POLICE_AHEAD_Z, 14.0 * delta)
			police_dodge_traffic(z)
			if z == Logic.POLICE_AHEAD_Z:
				police["pstate"] = "cruise"
		"leave":
			z -= 40.0 * delta
			if z < SPAWN_Z:
				obstacles.erase(police)
				node.queue_free()
				police = {}
				return
	node.position.z = z
	node.position.x = move_toward(node.position.x, Logic.lane_x(police["lane"]), 7.5 * delta)


func start_police_brake():
	police["pstate"] = "brake"
	police["ptimer"] = 2.5
	CarModels.set_brake(police["node"], true)


# Radiowóz nie przejeżdża przez auta: zjeżdża na wolny pas, gdy coś przed nim jedzie
func police_dodge_traffic(z: float):
	var lane = police["lane"]
	for o in obstacles:
		if o == police:
			continue
		var oz = o["node"].position.z
		if o["lane"] == lane and oz > z - game_speed * 1.3 and oz < z + 6.0:
			for d in [1, -1, 2, -2]:
				var t = lane + d
				if Logic.lane_change_is_safe(t, z, police_snapshot()) and not lane_busy_ahead(t, z):
					police["lane"] = t
					return
			return


func lane_busy_ahead(lane: int, z: float) -> bool:
	for o in obstacles:
		if o != police and o["lane"] == lane and o["node"].position.z > z - game_speed * 1.3 and o["node"].position.z < z + 6.0:
			return true
	return false


func police_snapshot() -> Array:
	var result = traffic_snapshot(police)
	# Gracz też "zajmuje" swój pas przy liczeniu wolnych przejazdów? Nie - liczymy tylko auta.
	return result


func spawn_speed_camera():
	speed_camera = Node3D.new()
	var paved = Logic.LANE_WIDTH * Logic.LANE_COUNT + 1.2 + SHOULDER * 2.0
	speed_camera.position = Vector3(paved * 0.5 + 0.9, 0, SPAWN_Z)
	var grey = Models.material(Color(0.55, 0.57, 0.6), 0.7, 0.35)
	speed_camera.add_child(Models.instance(Models.cylinder(0.1, 3.2, 8), grey, Vector3(0, 1.6, 0)))
	speed_camera.add_child(Models.instance(Models.box(Vector3(0.55, 0.7, 0.8)), Models.material(Color(0.85, 0.75, 0.1), 0.3, 0.5), Vector3(0, 3.4, 0)))
	speed_camera.add_child(Models.instance(Models.box(Vector3(0.4, 0.3, 0.05)), Models.material(Color(0.05, 0.05, 0.08), 0.2, 0.2, 0.3), Vector3(0, 3.45, 0.42)))
	var flash = OmniLight3D.new()
	flash.name = "Flash"
	flash.position = Vector3(-1.0, 3.4, 1.0)
	flash.omni_range = 14.0
	flash.light_energy = 0.0
	speed_camera.add_child(flash)
	add_child(speed_camera)


func start_chase():
	chasing = true
	chase_time_left = Logic.POLICE_CHASE_TIME
	show_phase_message("FOTORADAR! %d km/h\nPOLICJA RUSZA W POŚCIG!" % roundi(game_speed * 3.6 * ROAD_FLOW), Color(0.75, 0.9, 1.0))
	effects.vibrate(80)
	if siren.stream:
		siren.play()
	if police.is_empty():
		police = spawn_police_car()


func spawn_police_car() -> Dictionary:
	var lane = lambo.lane + (1 if lambo.lane < Logic.LANE_COUNT - 1 else -1)
	var obs = spawn_obstacle("car", lane, 16.0)
	var node: Node3D = obs["node"]
	CarModels.paint(node, POLICE_COLOR)
	obs["kind"] = "police"
	obs["mult"] = 0.0
	obs["passed"] = true
	obs["pstate"] = "overtake"
	obs["ptimer"] = 0.0
	# Belka z kogutami na dachu (w jednostkach modelu, który jest przeskalowany)
	var body = node.find_child("Body", true, false) as MeshInstance3D
	var top = body.get_aabb().end.y if body else 1.4
	var bar = []
	for side in [-1, 1]:
		var c = Color(0.15, 0.35, 1.0) if side < 0 else Color(1.0, 0.1, 0.08)
		var lamp = Models.instance(Models.box(Vector3(0.55, 0.2, 0.4)), Models.material(c, 0.0, 0.3, 8.0), Vector3(side * 0.32, top + 0.1, 0.1))
		node.add_child(lamp)
		bar.append(lamp)
	node.add_child(Models.instance(Models.box(Vector3(1.2, 0.08, 0.34)), Models.material(Color(0.1, 0.1, 0.12), 0.5, 0.4), Vector3(0, top + 0.0, 0.1)))
	var label = Label3D.new()
	label.text = "POLICJA"
	label.font_size = 64
	label.pixel_size = 0.006
	label.outline_size = 10
	label.modulate = Color(0.15, 0.3, 1.0)
	label.position = Vector3(0, top * 0.55, 2.3)
	label.rotation.y = 0.0
	node.add_child(label)
	var light = OmniLight3D.new()
	light.position = Vector3(0, top + 0.6, 0)
	light.omni_range = 12.0
	light.light_energy = 5.0
	node.add_child(light)
	obs["bar"] = bar
	obs["light"] = light
	return obs


func end_chase(escaped: bool):
	if not chasing:
		return
	chasing = false
	siren.stop()
	_next_chase = time_alive + Logic.POLICE_CHASE_EVERY
	if escaped:
		escapes += 1
		coins_collected += Logic.POLICE_ESCAPE_BTC
		keys_collected += 1
		add_score(500)
		show_phase_message("UCIECZKA! +%d BTC  +1 KLUCZ" % Logic.POLICE_ESCAPE_BTC, Color(0.4, 1.0, 0.5))
	if not police.is_empty() and obstacles.has(police):
		CarModels.set_brake(police["node"], false)
		police["pstate"] = "leave"
	else:
		police = {}


# Dzienne auto przed graczem czasem hamuje (światła STOP), a auta za nim też - fala hamowania
func update_braking(obs: Dictionary, delta: float):
	if obs["brake_t"] > 0.0:
		obs["brake_t"] -= delta
		if obs["brake_t"] <= 0.0:
			obs["mult"] = 1.0
			CarModels.set_brake(obs["node"], false)
		return
	if obs["brake_checked"] or obs["kind"] != "car" or obs["mult"] != 1.0 or obs["hazard"]:
		return
	var z = obs["node"].position.z
	if z < -100.0 or z > -55.0:
		return
	obs["brake_checked"] = true
	if rng.randf() >= Logic.BRAKE_CHANCE or Logic.is_night(time_alive):
		return
	start_braking(obs)


func start_braking(obs: Dictionary):
	var cars = []
	var refs = []
	for o in obstacles:
		if o["kind"] == "car" and o["mult"] == 1.0 and not o["hazard"]:
			cars.append({"lane": o["lane"], "z": o["node"].position.z})
			refs.append(o)
	for idx in Logic.braking_wave(cars, refs.find(obs)):
		var o = refs[idx]
		o["brake_t"] = Logic.BRAKE_TIME
		o["brake_checked"] = true
		o["mult"] = Logic.BRAKE_MULT
		CarModels.set_brake(o["node"], true)


# Najwyższa nawierzchnia pod autem: pokład lawety albo dach ciężarówki
func floor_under_car() -> float:
	var h = 0.0
	for o in obstacles:
		if o["kind"] in ["carrier", "truck"]:
			h = maxf(h, Logic.supports(o["kind"], lambo.position, o["node"].position))
	return h


# Otarcie bokiem: odbicie na poprzedni pas, iskry, dym z auta; po 3 otarciach wrak
func side_swipe(pos: Vector3):
	damage += 1
	lambo.bounce_back()
	lambo.landing_grace_left = 0.5
	effects.crash(pos, false)
	camera.shake(0.3)
	effects.vibrate(90)
	play_sfx("screech", -4.0, 1.1)
	play_sfx("crash", -14.0, 1.4)
	update_damage_look()
	if damage >= Logic.MAX_DAMAGE:
		crash()
	else:
		effects.popup(lambo.global_position + Vector3(0, 2.4, -2.5), "OTARCIE! %d/%d" % [damage, Logic.MAX_DAMAGE], Color(1.0, 0.5, 0.3))


# Im więcej uszkodzeń, tym gęstszy i ciemniejszy dym spod maski
func update_damage_look():
	damage_smoke.emitting = damage > 0
	damage_smoke.amount = 10 + damage * 14
	var ramp = Gradient.new()
	var c = Color(0.75, 0.75, 0.75, 0.7).lerp(Color(0.08, 0.08, 0.08, 0.85), clampf(damage / float(Logic.MAX_DAMAGE), 0.0, 1.0))
	ramp.set_color(0, c)
	ramp.set_color(1, Color(c.r, c.g, c.b, 0.0))
	damage_smoke.color_ramp = ramp


# Tarcza albo nitro: auto odbija się i leci w powietrze
func smash(index: int, by_shield: bool):
	var obs = obstacles[index]
	obstacles.remove_at(index)
	var node = obs["node"]
	var side = 1.0 if node.position.x >= lambo.position.x else -1.0
	debris.append({"node": node, "vel": Vector3(side * 9.0, 11.0, -6.0), "spin": Vector3(rng.randf_range(-6, 6), rng.randf_range(-4, 4), side * 5.0)})
	effects.crash(node.global_position, false)
	camera.shake(0.35)
	effects.vibrate(60)
	add_score(100)
	play_sfx("crash", -6.0, 1.2)
	if obs["kind"] == "police":
		end_chase(true)
		police = {}
	if by_shield:
		lambo.use_shield()
		play_sfx("shield")
		effects.popup(lambo.global_position + Vector3(0, 2.5, -2), "TARCZA!", Color(0.4, 0.8, 1.0))


func update_debris(delta: float):
	for i in range(debris.size() - 1, -1, -1):
		var d = debris[i]
		d["vel"].y -= 26.0 * delta
		d["node"].position += d["vel"] * delta
		d["node"].rotation += d["spin"] * delta
		if d["node"].position.y < -6.0:
			d["node"].queue_free()
			debris.remove_at(i)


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


func toggle_pause():
	if is_game_over:
		return
	var p = not get_tree().paused
	get_tree().paused = p
	pause_panel.visible = p
	game_over_panel.get_parent().get_node("Dim").visible = p


func _notification(what):
	# Wyjście z aplikacji na telefonie = pauza
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and not is_game_over and pause_panel and not get_tree().paused:
		toggle_pause()


func restart():
	Progression.daily_run = daily_route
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

	if space_left > 0.0:
		spawn_space_row(z)
		return
	var night = Logic.is_night(time_alive)
	if _jam_rows_left > 0 or (not night and _rows_spawned > 10 and not chasing and not drifting and rng.randf() < Logic.JAM_CHANCE):
		spawn_jam_row(z)
		return
	if events_enabled and not night and not chasing and not drifting and not is_drift_time() and _rows_spawned > 12:
		if _rows_spawned % Logic.TOLL_EVERY == 0:
			spawn_toll_row(z)
			return
		if _works_rows_left > 0 or rng.randf() < Logic.ROADWORKS_CHANCE:
			spawn_roadworks_row(z)
			return
	_convoy_cooldown -= 1
	if not drifting and not is_drift_time() and not chasing and _rows_spawned > 8 and _convoy_cooldown <= 0 and rng.randf() < Logic.CONVOY_CHANCE:
		spawn_convoy_row(z)
		return
	var blocked = Logic.pick_blocked_lanes(rng, 1 if drifting or is_drift_time() else Logic.max_blocked(game_speed, night))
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
	if events_enabled and not night and not drifting and blocked.size() == 1 and _rows_spawned > 6 and rng.randf() < Logic.PEDESTRIAN_CHANCE:
		spawn_pedestrian(z - 6.0)
	if can_spawn_powerup() and rng.randf() < Logic.POWERUP_CHANCE:
		spawn_powerup(free[rng.randi_range(0, free.size() - 1)], z + 8.0, Logic.pick_powerup(rng))
	elif rng.randf() < COIN_ROW_CHANCE:
		if not barrier_lanes.is_empty() and rng.randf() < 0.5:
			# Monety nad barierą - nagroda za skok
			var lane = barrier_lanes[rng.randi_range(0, barrier_lanes.size() - 1)]
			for i in range(3):
				spawn_coin(lane, z + (i - 1) * 2.5, 2.2)
		else:
			var lane = free[rng.randi_range(0, free.size() - 1)]
			var big = rng.randf() < BIG_COIN_CHANCE
			for i in range(3):
				# Rzadko: złota sztabka na końcu linii monet
				spawn_coin(lane, z + 4.0 + i * 3.0, 0.7, 5 if big and i == 0 else 1)


# Silnik: obroty rosną w każdym "biegu", przy zmianie biegu spadają (piłokształtnie),
# nitro i kosmos podbijają wysokość; w locie Teslą cicho (elektryk)
func update_engine_sound(delta: float, flow: float):
	if engine_sound == null or engine_sound.stream == null:
		return
	var ratio = clampf((game_speed - START_SPEED) / (MAX_SPEED - START_SPEED), 0.0, 1.0)
	var gear_pos = fmod(ratio * 4.0 + 0.3, 1.0) # 4 biegi na całą skalę prędkości
	var rpm = 0.75 + gear_pos * 0.45 + ratio * 0.35 + (flow - ROAD_FLOW) * 0.2
	engine_sound.pitch_scale = lerpf(engine_sound.pitch_scale, rpm, minf(1.0, 6.0 * delta))
	engine_sound.volume_db = lerpf(engine_sound.volume_db, -30.0 if lambo.is_flying() else -9.0, minf(1.0, 3.0 * delta))


# ---------- Zakręty i drift ----------

func bend_offset(z: float) -> float:
	return curve * z * z


func unbend_world():
	for node in _bent:
		if is_instance_valid(node):
			node.position.x -= _bent[node]
			if node.has_meta("bend_rot"):
				node.rotation.y = 0.0
	_bent.clear()


func bend_world():
	for m in bend_mats:
		m.set_shader_parameter("curve", curve)
	if curve == 0.0:
		return
	for item in scenery:
		if not item.has("wrap"):
			_bend_node(item["node"], true)
	for o in obstacles:
		_bend_node(o["node"], true)
	for c in coins:
		_bend_node(c, false)
	for p in powerups:
		_bend_node(p, false)
	if speed_camera:
		_bend_node(speed_camera, false)


func _bend_node(node: Node3D, turn: bool):
	var off = bend_offset(node.position.z)
	node.position.x += off
	_bent[node] = off
	if turn:
		# Auto i drzewa skręcają razem z drogą
		node.rotation.y = atan(2.0 * curve * node.position.z)
		node.set_meta("bend_rot", true)


func is_drift_time() -> bool:
	var t = fmod(time_alive, Logic.CYCLE_LENGTH)
	return t >= DRIFT_START and t < DRIFT_START + DRIFT_LENGTH and space_left <= 0.0


# Etap DRIFT: droga wije się w lewo i w prawo, auto jedzie bokiem, punkty za drift
func update_drift(delta: float):
	var active = is_drift_time()
	if active and not drifting:
		drifting = true
		drift_points = 0.0
		show_phase_message("ZAKRĘTY! DRIFT = PUNKTY", Color(1.0, 0.6, 0.2))
	var target = 0.0
	if drifting and active:
		var t = fmod(time_alive, Logic.CYCLE_LENGTH) - DRIFT_START
		# Płynne wejście i wyjście z zakrętów
		var envelope = clampf(t / 2.0, 0.0, 1.0) * clampf((DRIFT_LENGTH - t) / 2.0, 0.0, 1.0)
		target = DRIFT_CURVE * sin(TAU * t / DRIFT_PERIOD) * envelope
	curve = move_toward(curve, target, DRIFT_CURVE * delta * 1.5)
	var amount = absf(curve) / DRIFT_CURVE # 0..1: jak mocno w zakręcie
	lambo.drift_yaw = -signf(curve) * 0.32 * amount if lambo.is_on_ground() else 0.0
	camera.curve_roll = -curve / DRIFT_CURVE * 0.05
	var smoking = amount > 0.35 and lambo.is_on_ground()
	for p in drift_smoke:
		p.emitting = smoking
	if smoking:
		var mult = 1.0 + combo * 0.25
		drift_points += DRIFT_POINTS_PER_S * amount * mult * delta
		var dir = signi(int(signf(curve)))
		if dir != _drift_dir:
			_drift_dir = dir
			play_sfx("screech", -10.0, rng.randf_range(0.85, 1.0))
	if drifting and not active:
		drifting = false
		_drift_dir = 0
		var pts = roundi(drift_points)
		var btc = floori(drift_points / DRIFT_BTC_PER_POINTS)
		add_score(pts)
		coins_collected += btc
		show_phase_message("DRIFT: %d pkt  +%d BTC" % [pts, btc], Color(1.0, 0.75, 0.3))


# Hiperprzestrzeń: jeden wolny pas (z monetami), na dwóch pozostałych neonowe auta.
# Wolny pas co kilka rzędów przesuwa się o jeden.
func spawn_space_row(z: float):
	_space_rows += 1
	if _space_rows % 4 == 0:
		_space_lane = Logic.clamp_lane(_space_lane + (1 if rng.randf() < 0.5 else -1))
	for lane in range(Logic.LANE_COUNT):
		if lane != _space_lane:
			spawn_obstacle("car", lane, z, "sport")["mult"] = 1.0
	for i in range(3):
		spawn_coin(_space_lane, z + 3.0 + i * 3.0, 0.7)


# Etapy: co pełny cykl dzień/noc przelot przez kosmos do następnego miasta
func update_stage(delta: float):
	var idx = Towns.index_at(time_alive, Logic.CYCLE_LENGTH)
	if idx != town_index and space_left <= 0.0:
		start_space(idx)
	if space_left > 0.0:
		space_left -= delta
		if space_left <= 0.0:
			end_space()
	space_mix = move_toward(space_mix, 1.0 if space_left > 0.0 else 0.0, delta * 0.8)


func start_space(next_town: int):
	space_left = SPACE_TIME
	_space_lane = lambo.lane
	_space_rows = 0
	_jam_rows_left = 0
	_distance_since_row = -30.0
	if chasing:
		end_chase(true)
	town_index = next_town # nowe budynki pojawią się, gdy stare znikną za horyzontem
	show_phase_message("HIPERPRZESTRZEŃ!\nJedź wolnym pasem", Color(0.5, 0.9, 1.0))
	play_sfx("nitro", -2.0, 0.7)
	stars.emitting = true
	for r in space_rails:
		r.visible = true
	set_city_visible(false)


func end_space():
	space_left = 0.0
	stars.emitting = false
	for r in space_rails:
		r.visible = false
	set_city_visible(true)
	_distance_since_row = -30.0
	show_phase_message("WITAJ: %s" % town()["name"], Color(1.0, 0.9, 0.4))


func set_city_visible(on: bool):
	for item in scenery:
		if item.has("kind"):
			item["node"].visible = on


# Laweta z najazdem + ciężarówka przed nią: trasa po dachach z monetami i kluczem.
# Na drugim pasie jedno auto, trzeci pas wolny - można też ominąć dołem.
func spawn_convoy_row(z: float):
	_convoy_cooldown = 6
	var lane = rng.randi_range(0, Logic.LANE_COUNT - 1)
	var carrier_z = z - Logic.CARRIER_LENGTH * 0.5
	var truck_z = carrier_z - Logic.CARRIER_LENGTH * 0.5 - Logic.CONVOY_GAP - Logic.TRUCK_LENGTH * 0.5
	spawn_vehicle("carrier", lane, carrier_z)
	spawn_vehicle("truck", lane, truck_z)
	var deck_y = Logic.DECK_HEIGHT + 0.7
	for i in range(3):
		spawn_coin(lane, carrier_z - 1.0 - i * 2.5, deck_y)
	for i in range(3):
		spawn_coin(lane, truck_z + 3.5 - i * 2.5, deck_y, 5 if i == 2 else 1)
	if rng.randf() < 0.7:
		var key = spawn_coin(lane, truck_z - 4.5, deck_y)
		make_key_look(key)
	var others = []
	for l in range(Logic.LANE_COUNT):
		if l != lane:
			others.append(l)
	spawn_obstacle("car", others[rng.randi_range(0, 1)], z)
	show_phase_message("LAWETA! Wjedź na górę", Color(0.6, 1.0, 0.6))
	# Cały konwój jest dłuższy niż zwykły rząd
	_distance_since_row = -(Logic.CARRIER_LENGTH + Logic.CONVOY_GAP + Logic.TRUCK_LENGTH - 8.0)


# Klucz zamiast monety: złoty, większy, z kółkiem
func make_key_look(coin: Node3D):
	coin.set_meta("key", true)
	for c in coin.get_children():
		c.queue_free()
	var gold = Models.material(Color(0.4, 0.95, 1.0), 0.9, 0.2, 1.6)
	var ring = TorusMesh.new()
	ring.inner_radius = 0.22
	ring.outer_radius = 0.38
	var r = Models.instance(ring, gold, Vector3(0, 0.35, 0))
	r.rotation.x = PI / 2
	coin.add_child(r)
	coin.add_child(Models.instance(Models.box(Vector3(0.14, 0.75, 0.1)), gold, Vector3(0, -0.2, 0)))
	coin.add_child(Models.instance(Models.box(Vector3(0.28, 0.1, 0.1)), gold, Vector3(0.1, -0.45, 0)))
	coin.add_child(Models.instance(Models.box(Vector3(0.22, 0.1, 0.1)), gold, Vector3(0.08, -0.25, 0)))


func spawn_vehicle(kind: String, lane: int, z: float) -> Dictionary:
	var node = make_carrier() if kind == "carrier" else make_truck()
	node.position = Vector3(Logic.lane_x(lane), 0, z)
	add_child(node)
	var size = Vector3(Logic.TRUCK_WIDTH, Logic.DECK_HEIGHT, Logic.vehicle_length(kind))
	var obs = {"node": node, "size": size, "kind": kind, "passed": false, "lane": lane,
		"mult": 1.0, "state": "", "target": lane, "timer": 0.0, "blinkers": [], "wheels": [], "threat": false,
		"brake_t": 0.0, "brake_checked": true, "hazard": false}
	obstacles.append(obs)
	return obs


func _truck_wheels(node: Node3D, zs: Array):
	var tire = Models.material(Color(0.06, 0.06, 0.07), 0.0, 0.9)
	for wz in zs:
		for side in [-1, 1]:
			var w = Models.instance(Models.cylinder(0.5, 0.4, 14), tire, Vector3(side * 1.05, 0.5, wz))
			w.rotation.z = PI / 2
			node.add_child(w)


# Laweta: kabina z przodu, dolny pokład z dwoma autami, górny pokład i najazd z tyłu
func make_carrier() -> Node3D:
	if ResourceLoader.exists("res://assets/vehicles/carrier.glb"):
		var c = vehicle_model("carrier", [Color(0.85, 0.1, 0.1), Color(0.95, 0.95, 0.95), Color(0.1, 0.3, 0.8), Color(1.0, 0.6, 0.05)][rng.randi_range(0, 3)])
		for k in range(2):
			var key = CarModels.TRAFFIC_CARS[rng.randi_range(0, CarModels.TRAFFIC_CARS.size() - 1)]
			if CarModels.exists(key):
				var car = CarModels.make(key, DAY_CAR_COLORS[rng.randi_range(0, DAY_CAR_COLORS.size() - 1)], 3.6)
				CarModels.add_lod(car)
				car.position = Vector3(0, 0.88, -Logic.CARRIER_LENGTH * 0.5 + 4.6 + k * 4.0)
				c.add_child(car)
		return c
	var n = Node3D.new()
	var L = Logic.CARRIER_LENGTH
	var H = Logic.DECK_HEIGHT
	var metal = Models.material(Color(0.55, 0.57, 0.6), 0.8, 0.35)
	var dark = Models.material(Color(0.12, 0.12, 0.14), 0.4, 0.6)
	var stripe = Models.material(Color(1.0, 0.75, 0.1), 0.0, 0.5, 0.6)
	var cab_color = [Color(0.85, 0.1, 0.1), Color(0.95, 0.95, 0.95), Color(0.1, 0.3, 0.8), Color(1.0, 0.6, 0.05)][rng.randi_range(0, 3)]
	# Rama i dolny pokład
	n.add_child(Models.instance(Models.box(Vector3(2.2, 0.25, L - 3.0)), dark, Vector3(0, 0.75, 1.5)))
	# Górny pokład (po nim jeździ gracz)
	var deck_len = L - Logic.RAMP_LENGTH
	n.add_child(Models.instance(Models.box(Vector3(Logic.TRUCK_WIDTH, 0.12, deck_len)), metal, Vector3(0, H - 0.06, -L * 0.5 + deck_len * 0.5)))
	for side in [-1, 1]:
		n.add_child(Models.instance(Models.box(Vector3(0.08, 0.12, deck_len)), stripe, Vector3(side * Logic.TRUCK_WIDTH * 0.5, H - 0.02, -L * 0.5 + deck_len * 0.5)))
		for k in range(4):
			n.add_child(Models.instance(Models.box(Vector3(0.12, H - 0.85, 0.12)), metal, Vector3(side * 1.1, 0.85 + (H - 0.85) * 0.5, -L * 0.5 + 1.0 + k * (deck_len - 1.5) / 3.0)))
	# Najazd: pochylona płyta od ziemi do pokładu
	var ramp_len = sqrt(Logic.RAMP_LENGTH * Logic.RAMP_LENGTH + H * H)
	var ramp = Models.instance(Models.box(Vector3(Logic.TRUCK_WIDTH, 0.1, ramp_len)), metal, Vector3(0, H * 0.5, L * 0.5 - Logic.RAMP_LENGTH * 0.5))
	ramp.rotation.x = atan2(H, Logic.RAMP_LENGTH)
	n.add_child(ramp)
	for k in range(5):
		var rib = Models.instance(Models.box(Vector3(Logic.TRUCK_WIDTH, 0.05, 0.12)), stripe, Vector3(0, H * (k + 0.5) / 5.0 + 0.06, L * 0.5 - Logic.RAMP_LENGTH * (k + 0.5) / 5.0))
		n.add_child(rib)
	# Kabina z przodu, niższa niż pokład
	n.add_child(Models.instance(Models.box(Vector3(2.4, 1.7, 2.4)), Models.material(cab_color, 0.4, 0.35), Vector3(0, 1.15, -L * 0.5 + 1.2)))
	n.add_child(Models.instance(Models.box(Vector3(2.2, 0.6, 0.1)), Models.glass(), Vector3(0, 1.55, -L * 0.5 - 0.01)))
	# Dwa auta na dolnym pokładzie
	for k in range(2):
		var key = CarModels.TRAFFIC_CARS[rng.randi_range(0, CarModels.TRAFFIC_CARS.size() - 1)]
		if CarModels.exists(key):
			var car = CarModels.make(key, DAY_CAR_COLORS[rng.randi_range(0, DAY_CAR_COLORS.size() - 1)], 3.6)
			CarModels.add_lod(car)
			car.position = Vector3(0, 0.88, -L * 0.5 + 4.6 + k * 4.0)
			n.add_child(car)
	_truck_wheels(n, [-L * 0.5 + 1.2, 1.0, 2.2, L * 0.5 - 1.0])
	var blob = blob_shadow_mesh()
	blob.scale = Vector3(1.2, 1, L / 5.0)
	n.add_child(blob)
	return n


# Ciężarówka z płaskim dachem plandeki na wysokości pokładu lawety
# Ciężarówka/laweta z Blendera (assets/vehicles), kabina w losowym kolorze
func vehicle_model(key: String, body: Color) -> Node3D:
	var n: Node3D = load("res://assets/vehicles/%s.glb" % key).instantiate()
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for s in range(mi.mesh.get_surface_count()):
			var m = mi.mesh.surface_get_material(s)
			if m and m.resource_name == "Body":
				var pm = m.duplicate() as StandardMaterial3D
				pm.albedo_color = body
				mi.set_surface_override_material(s, pm)
	var blob = blob_shadow_mesh()
	blob.scale = Vector3(1.2, 1, Logic.vehicle_length(key) / 5.0)
	n.add_child(blob)
	return n


func make_truck() -> Node3D:
	if ResourceLoader.exists("res://assets/vehicles/truck.glb"):
		return vehicle_model("truck", [Color(0.9, 0.9, 0.92), Color(0.15, 0.45, 0.25), Color(0.75, 0.2, 0.15), Color(0.2, 0.35, 0.7)][rng.randi_range(0, 3)])
	var n = Node3D.new()
	var L = Logic.TRUCK_LENGTH
	var H = Logic.DECK_HEIGHT
	var box_color = [Color(0.9, 0.9, 0.92), Color(0.15, 0.45, 0.25), Color(0.75, 0.2, 0.15), Color(0.2, 0.35, 0.7)][rng.randi_range(0, 3)]
	var body = Models.material(box_color, 0.2, 0.5)
	var dark = Models.material(Color(0.12, 0.12, 0.14), 0.4, 0.6)
	n.add_child(Models.instance(Models.box(Vector3(Logic.TRUCK_WIDTH, H - 0.8, L - 2.6)), body, Vector3(0, 0.8 + (H - 0.8) * 0.5, 1.3)))
	n.add_child(Models.instance(Models.box(Vector3(Logic.TRUCK_WIDTH + 0.02, 0.06, L - 2.6)), Models.material(box_color.darkened(0.25), 0.2, 0.6), Vector3(0, H - 0.02, 1.3)))
	n.add_child(Models.instance(Models.box(Vector3(2.2, 0.3, L)), dark, Vector3(0, 0.65, 0)))
	# Kabina: dach równo z naczepą, żeby dało się zjechać przodem
	n.add_child(Models.instance(Models.box(Vector3(2.4, H - 0.6, 2.4)), Models.material(box_color.lerp(Color(0.2, 0.2, 0.22), 0.5), 0.4, 0.35), Vector3(0, 0.6 + (H - 0.6) * 0.5, -L * 0.5 + 1.2)))
	n.add_child(Models.instance(Models.box(Vector3(2.2, 0.6, 0.1)), Models.glass(), Vector3(0, H - 0.5, -L * 0.5 - 0.01)))
	# Tylne światła
	for side in [-1, 1]:
		n.add_child(Models.instance(Models.box(Vector3(0.3, 0.15, 0.05)), Models.material(Color(1, 0.1, 0.05), 0.0, 0.5, 2.0), Vector3(side * 0.95, 0.95, L * 0.5 + 0.02)))
	_truck_wheels(n, [-L * 0.5 + 1.2, L * 0.5 - 2.4, L * 0.5 - 1.2])
	var blob = blob_shadow_mesh()
	blob.scale = Vector3(1.2, 1, L / 5.0)
	n.add_child(blob)
	return n


# Korek: dwa pasy stoją w kolumnie aut z awaryjnymi i STOP, trzeci wolny (z monetami)
func spawn_jam_row(z: float):
	if _jam_rows_left == 0:
		_jam_rows_left = Logic.JAM_ROWS
		_jam_lanes = Logic.jam_lanes(rng)
		show_phase_message("KOREK! Jedź wolnym pasem", Color(1.0, 0.55, 0.2))
	_jam_rows_left -= 1
	for lane in _jam_lanes:
		for k in range(Logic.JAM_COLUMN):
			var obs = spawn_obstacle("car", lane, z - k * Logic.JAM_CAR_GAP)
			obs["hazard"] = true
			obs["brake_checked"] = true
			CarModels.set_brake(obs["node"], true)
	var free_lane = 3 - _jam_lanes[0] - _jam_lanes[1]
	for i in range(3):
		spawn_coin(free_lane, z - i * 4.0, 0.7)
	if _jam_rows_left == 0:
		# Ostatnia kolumna jest dłuższa niż zwykły rząd: dodatkowa przerwa
		_distance_since_row = -Logic.JAM_CAR_GAP * Logic.JAM_COLUMN


func can_spawn_powerup() -> bool:
	return _rows_spawned >= Logic.POWERUP_MIN_ROWS and powerups.is_empty() and not lambo.is_flying() and lambo.nitro_left <= 0.0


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
			CarModels.add_lod(node)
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
	if kind == "car":
		var blob = blob_shadow_mesh()
		blob.scale = Vector3.ONE / maxf(node.scale.x, 0.01)
		node.add_child(blob)
	add_child(node)
	var obs = {"node": node, "size": size, "kind": kind, "passed": false, "lane": lane,
		"mult": mult, "state": "", "target": lane, "timer": 0.0, "blinkers": blinkers, "wheels": wheels, "threat": false,
		"brake_t": 0.0, "brake_checked": false, "hazard": false}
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


# value: ile BTC daje (1 = moneta, 5 = złota sztabka)
func spawn_coin(lane: int, z: float, height: float, value: int = 1) -> Node3D:
	var coin = Node3D.new()
	coin.set_meta("value", value)
	if value > 1:
		coin.scale = Vector3.ONE * 1.45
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


# kind: "tesla" (lot), "shield", "magnet", "nitro"
func spawn_powerup(lane: int, z: float, kind: String = "tesla") -> Node3D:
	var p = Node3D.new()
	p.set_meta("kind", kind)
	p.position = Vector3(Logic.lane_x(lane), 1.0, z)
	var color = Color(0.2, 0.8, 1.0)
	match kind:
		"tesla":
			var icon = Models.tesla()
			icon.scale = Vector3.ONE * 0.45
			icon.position.y = -0.3
			p.add_child(icon)
		"shield":
			color = Color(0.3, 0.6, 1.0)
			var orb = SphereMesh.new()
			orb.radius = 0.55
			orb.height = 1.1
			p.add_child(Models.instance(orb, Models.material(color, 0.3, 0.2, 1.5)))
			p.add_child(Models.instance(Models.box(Vector3(0.5, 0.6, 0.12)), Models.material(Color(0.9, 0.95, 1.0), 0.8, 0.2, 0.6), Vector3(0, 0, 0.5)))
		"magnet":
			color = Color(1.0, 0.25, 0.2)
			var u = TorusMesh.new()
			u.inner_radius = 0.3
			u.outer_radius = 0.55
			var arc = Models.instance(u, Models.material(color, 0.6, 0.3, 1.2))
			arc.rotation.x = PI / 2
			p.add_child(arc)
			for side in [-1, 1]:
				p.add_child(Models.instance(Models.box(Vector3(0.25, 0.4, 0.25)), Models.material(Color(0.85, 0.85, 0.9), 0.9, 0.2, 0.4), Vector3(side * 0.42, -0.45, 0)))
		"nitro":
			color = Color(0.2, 1.0, 0.5)
			var bottle = Models.instance(Models.cylinder(0.28, 1.0, 14), Models.material(Color(0.1, 0.3, 0.9), 0.8, 0.25, 0.8))
			bottle.rotation.z = 0.35
			p.add_child(bottle)
			p.add_child(Models.instance(Models.cylinder(0.12, 0.25, 10), Models.material(Color(0.8, 0.8, 0.85), 0.9, 0.2), Vector3(-0.2, 0.6, 0)))
	# Świecąca aureola, żeby było widać z daleka
	var ring = MeshInstance3D.new()
	var torus = TorusMesh.new()
	torus.inner_radius = 0.9
	torus.outer_radius = 1.1
	ring.mesh = torus
	ring.material_override = Models.material(color, 0.0, 0.5, 2.5)
	ring.rotation.x = PI / 2
	p.add_child(ring)
	add_child(p)
	powerups.append(p)
	return p


func collect_powerup(p: Node3D):
	var kind = p.get_meta("kind", "tesla")
	var info = Logic.POWERUPS[kind]
	lambo.start_powerup(kind, info["duration"])
	show_phase_message(info["name"] + "!", Color(0.5, 0.95, 1.0))
	play_sfx("nitro" if kind == "nitro" else "powerup")
	effects.coin(p.global_position)
	p.queue_free()


# ---------- Zdarzenia ----------

func collect_coin(coin: Node3D):
	if coin.get_meta("key", false):
		keys_collected += 1
		effects.popup(coin.global_position + Vector3(0, 1.5, 0), "+1 KLUCZ", Color(0.6, 1.0, 1.0))
		play_sfx("powerup", -4.0, 1.3)
		coin.queue_free()
		return
	var value = coin.get_meta("value", 1)
	coins_collected += value
	add_score(COIN_VALUE * value)
	if value > 1:
		effects.popup(coin.global_position + Vector3(0, 1.5, 0), "+%d ₿" % value, Color(1.0, 0.85, 0.2))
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
	play_sfx("screech", -16.0, rng.randf_range(0.9, 1.15))


func crash(hit: Dictionary = {}):
	is_game_over = true
	# Wrak: zgnieciony przód, auto obrócone, czarny dym; uderzone auto odlatuje
	damage = Logic.MAX_DAMAGE
	update_damage_look()
	var model = lambo.get_node("Huracan")
	model.scale = Vector3(1.04, 0.94, 0.86)
	model.rotation.y = rng.randf_range(-0.5, 0.5)
	model.rotation.z = rng.randf_range(-0.08, 0.08)
	if not hit.is_empty() and hit["kind"] == "person":
		hit["state"] = "dodge"
	if not hit.is_empty() and hit["kind"] == "car" and obstacles.has(hit):
		obstacles.erase(hit)
		debris.append({"node": hit["node"], "vel": Vector3(rng.randf_range(-3, 3), 4.0, -9.0), "spin": Vector3(rng.randf_range(-2, 2), rng.randf_range(-3, 3), rng.randf_range(-2, 2))})
	_game_over_time = Time.get_ticks_msec() / 1000.0
	camera.shake(0.7)
	effects.crash(lambo.global_position)
	play_sfx("crash")
	siren.stop()
	engine_sound.stop()
	music.volume_db = -20.0
	lambo.controls_enabled = false
	var was_best = score > save_data["best_score"]
	btc_earned = Progression.finish_run(save_data, coins_collected, score, keys_collected)
	var done = Progression.complete_missions(save_data, {"overtake": overtaken, "coins": coins_collected, "near": near_misses,
		"escape": escapes, "score": score, "keys": keys_collected}, rng)
	contract_done = Progression.update_contract(save_data, {"distance": distance_m, "overtake": overtaken, "escape": escapes,
		"tolls": tolls_passed, "near": near_misses}, rng)
	if daily_route:
		daily_bonus = Progression.finish_daily_route(save_data, Progression.today(), score)
	var mission_text = ""
	if not contract_done.is_empty():
		mission_bonus += contract_done["reward"]
		mission_text += "\nKONTRAKT WYKONANY!  +%d BTC" % contract_done["reward"] + ("  +%d klucz" % contract_done["keys"] if contract_done["keys"] > 0 else "")
	if daily_route:
		mission_bonus += daily_bonus
		mission_text += "\nTRASA DNIA: rekord dnia %d%s" % [save_data["daily_best"], ("  +%d BTC" % daily_bonus) if daily_bonus > 0 else ""]
	for m in done:
		mission_bonus += m["reward"]
		mission_text += "\nMISJA: %s  +%d BTC" % [Progression.mission_text(m), m["reward"]]
	Progression.write_save(save_data, save_path)
	var kind = "police" if caught_by_police else ("wear" if hit.is_empty() else ("person" if hit["kind"] == "person" else "car"))
	var reason = {"police": "Złapany przez policję", "wear": "Auto rozbite od otarć", "car": "Wypadek na autostradzie",
		"person": "Pieszy na drodze! Trzeba było ominąć"}[kind]
	go_title.text = "BUSTED!" if kind == "police" else "REKT!"
	go_reason.text = reason
	go_score.text = str(score)
	go_record.text = "NOWY REKORD!" if was_best and score > 0 else "Rekord: %d" % save_data["best_score"]
	game_over_label.text = "Wyprzedzone: %d  •  Na styk: %d  •  Ucieczki: %d%s" % [overtaken, near_misses, escapes,
		("\n+%d klucz(e)  (razem %d)" % [keys_collected, save_data["keys"]] if keys_collected > 0 else "") + mission_text]
	go_btc.text = "+%d BTC   (₿ %d)" % [btc_earned + mission_bonus, save_data["btc"]]
	var goal = Progression.next_car_goal(save_data)
	go_goal_bar.visible = not goal.is_empty()
	if goal.is_empty():
		go_goal.text = "Masz wszystkie auta!"
	else:
		go_goal.text = ("Stać Cię na %s! Kup w garażu." % goal["name"]) if goal["missing"] == 0 else "Do auta %s brakuje ₿ %d" % [goal["name"], goal["missing"]]
		go_goal_bar.value = 100.0 * minf(1.0, float(save_data["btc"]) / maxf(1.0, goal["cost"]))
	var tips = CRASH_TIPS[kind]
	go_tip.text = "Wskazówka: " + tips[rng.randi() % tips.size()]
	game_over_label.visible = true
	game_over_panel.visible = true
	game_over_panel.get_parent().get_node("Dim").visible = true
	hint_label.visible = false
	phase_label.visible = false
	speed_label.visible = false


func update_stats():
	if stats_label:
		stats_label.text = "Wyprzedzone: %d   Combo x%d" % [overtaken, maxi(combo, 1)]
		speed_label.text = "%d km/h" % roundi(game_speed * 3.6 * ROAD_FLOW)
		damage_label.text = "AUTO  " + "■".repeat(Logic.MAX_DAMAGE - damage) + "□".repeat(damage) if damage > 0 else ""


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


# ---------- Zdarzenia na drodze ----------

# Roboty drogowe: jeden pas zamknięty pachołkami przez kilka rzędów; na początku znak.
func spawn_roadworks_row(z: float):
	if _works_rows_left == 0:
		_works_rows_left = Logic.ROADWORKS_ROWS
		_works_lane = rng.randi_range(0, Logic.LANE_COUNT - 1)
		show_phase_message("ROBOTY DROGOWE! Pas zamknięty", Color(1.0, 0.6, 0.1))
		var sign_obs = spawn_static("cone", _works_lane, z + 6.0, make_works_sign(), Vector3(1.6, 2.2, 0.4))
		sign_obs["hazard"] = false
	_works_rows_left -= 1
	var gap = row_gap() / Logic.CONES_PER_ROW
	for k in range(Logic.CONES_PER_ROW):
		spawn_static("cone", _works_lane, z - k * gap, make_cone(), Logic.CONE_SIZE)
	# Na jednym z pozostałych pasów czasem auto; zawsze zostaje wolny pas
	var others = [0, 1, 2]
	others.erase(_works_lane)
	if rng.randf() < 0.5:
		spawn_obstacle("car", others[rng.randi_range(0, 1)], z)
	else:
		var lane = others[rng.randi_range(0, 1)]
		for i in range(3):
			spawn_coin(lane, z + 4.0 + i * 3.0, 0.7)


# Bramki na autostradzie: przez otwartą (zielona) przejazd i zwrot BTC, zamknięte szlabany = wypadek.
func spawn_toll_row(z: float):
	var open = Logic.toll_open_lane(rng)
	show_phase_message("BRAMKI! Jedź na zielone", Color(0.4, 1.0, 0.5))
	var gantry = make_toll_gantry(open)
	var g = spawn_static("toll_gate", open, z, gantry, Vector3.ZERO)
	g["passed"] = false
	for lane in range(Logic.LANE_COUNT):
		if lane != open:
			spawn_static("barrier", lane, z + 0.1, make_toll_arm(), Logic.BARRIER_SIZE)
	_distance_since_row = -8.0


# Pieszy wchodzi z pobocza i przechodzi w poprzek wszystkich pasów.
func spawn_pedestrian(z: float):
	var side = -1 if rng.randf() < 0.5 else 1
	var start_x = side * (Logic.LANE_WIDTH * 1.5 + 1.5)
	var node = make_person()
	var obs = spawn_static("person", Logic.nearest_lane(start_x), z, node, Logic.PERSON_SIZE)
	node.position.x = start_x
	obs["dir"] = -side
	obs["state"] = "cross"
	obs["phase"] = 0.0


func update_person(obs: Dictionary, delta: float):
	var node = obs["node"]
	obs["phase"] += delta * 9.0
	var swing = sin(obs["phase"]) * 0.7
	for leg in obs.get("legs", []):
		leg.rotation.x = swing * leg.get_meta("dir")
	if obs["state"] == "dodge":
		# Odskok na najbliższe pobocze
		var target = signf(node.position.x if node.position.x != 0.0 else obs["dir"]) * (Logic.LANE_WIDTH * 1.5 + 2.5)
		node.position.x = move_toward(node.position.x, target, delta * 14.0)
		node.position.y = absf(sin(obs["phase"] * 0.5)) * 0.6
	else:
		node.position.x += obs["dir"] * Logic.PERSON_SPEED * delta
		if absf(node.position.x) > Logic.LANE_WIDTH * 1.5 + 2.0:
			obs["state"] = "dodge" # zszedł z drogi
	node.rotation.y = PI * 0.5 * obs["dir"]
	obs["lane"] = Logic.nearest_lane(node.position.x)


# Statyczny obiekt na drodze (stoi na asfalcie, przesuwa się z drogą).
func spawn_static(kind: String, lane: int, z: float, node: Node3D, size: Vector3) -> Dictionary:
	node.position = Vector3(Logic.lane_x(lane), 0, z)
	add_child(node)
	var obs = {"node": node, "size": size, "kind": kind, "passed": false, "lane": lane, "static": true,
		"mult": ROAD_FLOW, "state": "", "target": lane, "timer": 0.0, "blinkers": [], "wheels": [], "threat": false,
		"brake_t": 0.0, "brake_checked": true, "hazard": false}
	if kind == "person":
		obs["legs"] = node.get_meta("legs")
	obstacles.append(obs)
	return obs


func make_cone() -> Node3D:
	var n = Node3D.new()
	var orange = Models.material(Color(1.0, 0.42, 0.05), 0.0, 0.6, 0.4)
	var white = Models.material(Color(0.95, 0.95, 0.95), 0.0, 0.5, 0.6)
	var cone = CylinderMesh.new()
	cone.top_radius = 0.04
	cone.bottom_radius = 0.24
	cone.height = 0.75
	cone.radial_segments = 10
	n.add_child(Models.instance(cone, orange, Vector3(0, 0.42, 0)))
	n.add_child(Models.instance(Models.cylinder(0.17, 0.1, 10), white, Vector3(0, 0.5, 0)))
	n.add_child(Models.instance(Models.box(Vector3(0.55, 0.05, 0.55)), Models.material(Color(0.1, 0.1, 0.1), 0.0, 0.8), Vector3(0, 0.025, 0)))
	n.scale = Vector3.ONE * 1.3
	return n


func make_works_sign() -> Node3D:
	var n = Node3D.new()
	var yellow = Models.material(Color(1.0, 0.75, 0.05), 0.0, 0.5, 0.8)
	var dark = Models.material(Color(0.15, 0.15, 0.17), 0.5, 0.5)
	n.add_child(Models.instance(Models.box(Vector3(1.5, 1.1, 0.08)), yellow, Vector3(0, 1.5, 0)))
	for side in [-1, 1]:
		n.add_child(Models.instance(Models.box(Vector3(0.08, 1.0, 0.08)), dark, Vector3(side * 0.6, 0.5, 0)))
	var l = Label3D.new()
	n.scale = Vector3.ONE * 1.5
	l.text = "ROBOTY\n>>>"
	l.font_size = 64
	l.pixel_size = 0.008
	l.modulate = Color(0.05, 0.05, 0.05)
	l.outline_size = 0
	l.position = Vector3(0, 1.5, 0.05)
	n.add_child(l)
	# migające światło ostrzegawcze
	n.add_child(Models.instance(Models.box(Vector3(0.2, 0.2, 0.2)), Models.material(Color(1, 0.6, 0), 0.0, 0.5, 4.0), Vector3(0, 2.15, 0)))
	return n


# Brama z daszkiem nad całą drogą; nad otwartym pasem zielone światło, nad zamkniętymi czerwone.
func make_toll_gantry(open_lane: int) -> Node3D:
	var n = Node3D.new()
	var grey = Models.material(Color(0.75, 0.77, 0.8), 0.6, 0.4)
	var roof_w = Logic.LANE_WIDTH * Logic.LANE_COUNT + 2.0
	# węzeł stoi na środku otwartego pasa; daszek nad całą drogą
	var cx = -Logic.lane_x(open_lane)
	n.add_child(Models.instance(Models.box(Vector3(roof_w, 0.5, 3.0)), grey, Vector3(cx, 5.2, 0)))
	for i in [0, Logic.LANE_COUNT]:
		var x = cx + Logic.lane_x(0) - Logic.LANE_WIDTH * 0.5 + i * Logic.LANE_WIDTH + (-0.6 if i == 0 else 0.6)
		n.add_child(Models.instance(Models.box(Vector3(0.5, 5.0, 1.2)), grey, Vector3(x, 2.5, 0)))
	for lane in range(Logic.LANE_COUNT):
		var col = Color(0.1, 1.0, 0.3) if lane == open_lane else Color(1.0, 0.1, 0.1)
		n.add_child(Models.instance(Models.box(Vector3(0.7, 0.4, 0.1)), Models.material(col, 0.0, 0.5, 4.0),
			Vector3(cx + Logic.lane_x(lane), 4.7, 1.55)))
	var l = Label3D.new()
	l.text = "BRAMKI  ₿"
	l.font_size = 96
	l.pixel_size = 0.012
	l.modulate = Color(1.0, 0.85, 0.2)
	l.position = Vector3(cx, 5.2, 1.55)
	n.add_child(l)
	return n


# Szlaban zamkniętej bramki (biało-czerwony), można go przeskoczyć jak barierę.
func make_toll_arm() -> Node3D:
	var n = Node3D.new()
	var red = Models.material(Color(0.9, 0.1, 0.12), 0.0, 0.5, 0.6)
	var white = Models.material(Color(0.95, 0.95, 0.95), 0.0, 0.5, 0.3)
	for i in range(6):
		n.add_child(Models.instance(Models.box(Vector3(0.45, 0.14, 0.14)), red if i % 2 == 0 else white, Vector3(-1.2 + i * 0.45 + 0.1, 0.75, 0)))
	n.add_child(Models.instance(Models.box(Vector3(0.3, 0.9, 0.3)), Models.material(Color(0.2, 0.2, 0.22), 0.5, 0.5), Vector3(-1.35, 0.45, 0)))
	return n


# Pieszy w dresie: tułów, głowa, dwie nogi (machają w biegu).
func make_person() -> Node3D:
	var n = Node3D.new()
	var suits = [Color(0.9, 0.2, 0.5), Color(0.2, 0.5, 1.0), Color(1.0, 0.8, 0.1), Color(0.3, 0.85, 0.4)]
	var suit = Models.material(suits[rng.randi_range(0, suits.size() - 1)], 0.0, 0.7)
	var skin = Models.material(Color(0.95, 0.75, 0.6), 0.0, 0.8)
	var dark = Models.material(Color(0.15, 0.15, 0.2), 0.0, 0.8)
	var body = CapsuleMesh.new()
	body.radius = 0.22
	body.height = 0.8
	n.add_child(Models.instance(body, suit, Vector3(0, 1.25, 0)))
	var head = SphereMesh.new()
	head.radius = 0.15
	head.height = 0.3
	n.add_child(Models.instance(head, skin, Vector3(0, 1.78, 0)))
	var legs = []
	for side in [-1, 1]:
		var hip = Node3D.new()
		hip.position = Vector3(side * 0.1, 0.88, 0)
		hip.set_meta("dir", side)
		hip.add_child(Models.instance(Models.box(Vector3(0.13, 0.85, 0.15)), dark, Vector3(0, -0.42, 0)))
		n.add_child(hip)
		legs.append(hip)
	for side in [-1, 1]:
		n.add_child(Models.instance(Models.box(Vector3(0.1, 0.55, 0.1)), suit, Vector3(side * 0.28, 1.2, 0)))
	n.set_meta("legs", legs)
	return n
