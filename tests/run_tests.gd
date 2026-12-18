extends SceneTree
# Testy uruchamiane w trybie headless:
#   godot --headless --import
#   godot --headless -s res://tests/run_tests.gd
# Kod wyjścia 0 = wszystko przeszło.

const Logic = preload("res://lane_logic.gd")
const Towns = preload("res://towns.gd")
const Progression = preload("res://progression.gd")
const TEST_SAVE = "user://test_save.cfg"

var failures = 0
var passed = 0


func check(condition: bool, name: String):
	if condition:
		passed += 1
	else:
		failures += 1
		push_error("FAIL: " + name)
		print("FAIL: ", name)


func _initialize():
	test_lanes()
	test_blocked_lanes_always_leave_a_free_lane()
	test_obstacle_collisions()
	test_coin_collisions()
	test_swipes()
	test_flight_logic()
	test_day_night_logic()
	test_progression()
	test_car_models()
	await test_garage_scene()
	await test_game_scene()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	print("%d passed, %d failed" % [passed, failures])
	quit(1 if failures > 0 else 0)


func test_lanes():
	check(Logic.lane_x(1) == 0.0, "środkowy pas jest na x=0")
	check(Logic.lane_x(0) < 0.0 and Logic.lane_x(2) > 0.0, "lewy pas po lewej, prawy po prawej")
	check(Logic.clamp_lane(-1) == 0 and Logic.clamp_lane(3) == 2, "nie da się zjechać z drogi")


func test_blocked_lanes_always_leave_a_free_lane():
	var rng = RandomNumberGenerator.new()
	rng.seed = 1234
	var saw_two = false
	for i in range(2000):
		var blocked = Logic.pick_blocked_lanes(rng, 2)
		if blocked.size() < 1 or blocked.size() > 2:
			check(false, "rząd ma 1-2 auta, było %d" % blocked.size())
			return
		if Logic.free_lanes(blocked).is_empty():
			check(false, "zawsze jest wolny pas")
			return
		saw_two = saw_two or blocked.size() == 2
	check(true, "2000 rzędów zawsze z wolnym pasem")
	check(saw_two, "zdarzają się rzędy z dwoma autami")
	for i in range(200):
		if Logic.pick_blocked_lanes(rng, 1).size() != 1:
			check(false, "na początku tylko jedno auto w rzędzie")
			return
	check(Logic.pick_blocked_lanes(rng, 5).size() <= 2, "max_blocked jest ograniczane do 2")
	check(Logic.max_blocked_for_speed(24.0) == 1 and Logic.max_blocked_for_speed(45.0) == 2, "trudność rośnie z prędkością")


func test_obstacle_collisions():
	var lambo = Vector3.ZERO
	check(Logic.hits_obstacle(lambo, Vector3(0, 0, -2), Logic.CAR_SIZE), "auto na tym samym pasie = wypadek")
	check(not Logic.hits_obstacle(lambo, Vector3(Logic.lane_x(2), 0, 0), Logic.CAR_SIZE), "auto na sąsiednim pasie jest bezpieczne")
	check(not Logic.hits_obstacle(lambo, Vector3(0, 0, -20), Logic.CAR_SIZE), "auto daleko z przodu jeszcze nie uderza")
	check(Logic.hits_obstacle(Vector3(0, 1.0, 0), Vector3(0, 0, 0), Logic.CAR_SIZE), "auta nie da się przeskoczyć niskim skokiem")
	check(Logic.hits_obstacle(lambo, Vector3(0, 0, 0), Logic.BARRIER_SIZE), "bariera na ziemi = wypadek")
	check(not Logic.hits_obstacle(Vector3(0, 1.0, 0), Vector3(0, 0, 0), Logic.BARRIER_SIZE), "barierę da się przeskoczyć")
	# Skok musi być na tyle długi, żeby przelecieć nad barierą przy max prędkości
	var Lambo = load("res://Lambo.gd")
	var g = Lambo.GRAVITY
	var v = Lambo.JUMP_VELOCITY
	var h = Logic.BARRIER_SIZE.y
	var disc = v * v - 2.0 * g * h
	check(disc > 0.0, "skok jest wyższy niż bariera")
	var air_time_above = 2.0 * sqrt(disc) / g
	var needed = Logic.LAMBO_SIZE.z + Logic.BARRIER_SIZE.z
	check(air_time_above * 24.0 > needed, "przy starcie jest czas, by przeskoczyć barierę")


func test_coin_collisions():
	check(Logic.hits_coin(Vector3.ZERO, Vector3(0, 0.7, 0)), "moneta na ziemi zbierana na tym samym pasie")
	check(not Logic.hits_coin(Vector3.ZERO, Vector3(Logic.lane_x(0), 0.7, 0)), "moneta z innego pasa nie jest zbierana")
	check(not Logic.hits_coin(Vector3.ZERO, Vector3(0, 2.2, 0)), "wysoka moneta wymaga skoku")
	check(Logic.hits_coin(Vector3(0, 1.5, 0), Vector3(0, 2.2, 0)), "wysoką monetę zbiera się w skoku")


func test_swipes():
	check(Logic.swipe_direction(Vector2(200, 10)) == "right", "przesunięcie w prawo")
	check(Logic.swipe_direction(Vector2(-200, 30)) == "left", "przesunięcie w lewo")
	check(Logic.swipe_direction(Vector2(10, -150)) == "up", "przesunięcie w górę")
	check(Logic.swipe_direction(Vector2(10, 150)) == "down", "przesunięcie w dół")
	check(Logic.swipe_direction(Vector2(5, 5)) == "", "krótkie stuknięcie to nie gest")


func test_flight_logic():
	check(Logic.ground_rows_allowed(0.0, 30.0, 150.0), "bez lotu ruch jest generowany")
	check(Logic.ground_rows_allowed(15.0, 30.0, 150.0), "na początku lotu ruch dalej jedzie pod spodem")
	check(not Logic.ground_rows_allowed(5.0, 30.0, 150.0), "przed lądowaniem ulica jest czyszczona")
	var rng = RandomNumberGenerator.new()
	rng.seed = 7
	var lane = 1
	var seen = {}
	for i in range(300):
		var next = Logic.next_sky_lane(rng, lane)
		if absi(next - lane) > 1 or next < 0 or next > 2:
			check(false, "monety w powietrzu przesuwają się max o jeden pas")
			return
		lane = next
		seen[lane] = true
	check(seen.size() == 3, "monety w powietrzu odwiedzają lewy, środkowy i prawy pas")
	check(Logic.FLY_HEIGHT > Logic.CAR_SIZE.y + 1.0, "Tesla leci nad autami")


func test_day_night_logic():
	check(Logic.darkness(0.0) == 0.0 and Logic.darkness(Logic.DAY_LENGTH - 1.0) == 0.0, "gra zaczyna się w dzień")
	var mid_night = Logic.DAY_LENGTH + Logic.DUSK_LENGTH + Logic.NIGHT_LENGTH * 0.5
	check(Logic.darkness(mid_night) == 1.0 and Logic.is_night(mid_night), "potem przychodzi noc")
	var dusk = Logic.darkness(Logic.DAY_LENGTH + Logic.DUSK_LENGTH * 0.5)
	check(dusk > 0.0 and dusk < 1.0, "zmierzch jest płynny")
	check(Logic.darkness(Logic.CYCLE_LENGTH + 1.0) == 0.0, "po nocy wraca dzień")
	check(Logic.row_gap(30.0, false) < Logic.row_gap(30.0, true), "w dzień ruch jest gęstszy niż w nocy")
	check(Logic.max_blocked(50.0, false) == 2 and Logic.max_blocked(50.0, true) == 1, "w nocy mniej aut naraz")
	check(Logic.NIGHT_SPEED_MULT < 1.0, "nocne auta jadą szybciej (zbliżają się wolniej niż dzienne)")
	# Zmiana pasa nocnego auta
	check(Logic.lane_change_is_safe(1, -80.0, []), "pusty pas: można zjechać")
	check(not Logic.lane_change_is_safe(3, -80.0, []), "nie można zjechać poza drogę")
	check(not Logic.lane_change_is_safe(1, -80.0, [{"lane": 1, "z": -75.0}]), "nie wjeżdża w inne auto")
	check(not Logic.lane_change_is_safe(1, -80.0, [{"lane": 2, "z": -82.0}, {"lane": 0, "z": -78.0}]), "nigdy nie zamyka wszystkich trzech pasów")
	check(Logic.lane_change_is_safe(1, -80.0, [{"lane": 1, "z": -120.0}]), "auto daleko nie przeszkadza")


func test_night_traffic(main):
	# Nocne auto miga i zjeżdża na wolny pas; nie zamyka wszystkich pasów
	main.time_alive = Logic.DAY_LENGTH + Logic.DUSK_LENGTH + 5.0
	main._was_night = true # bez automatycznej przerwy w ruchu podczas testu
	var obs = main.spawn_obstacle("car", 0, -110.0, "sport")
	obs["state"] = "idle"
	check(obs["mult"] < 1.0, "nocne auto jest szybsze od dziennego ruchu")
	var saw_blink = false
	for i in range(90):
		await physics_frame
		saw_blink = saw_blink or obs["blinkers"][1].visible
	check(saw_blink, "przed zmianą pasa miga kierunkowskaz")
	check(obs["lane"] == 1 and is_equal_approx(obs["node"].position.x, Logic.lane_x(1)), "nocne auto zjeżdża na sąsiedni pas")
	obs["node"].queue_free()
	main.obstacles.erase(obs)

	var a = main.spawn_obstacle("car", 1, -100.0, "sport")
	var b = main.spawn_obstacle("car", 2, -100.0, "sport")
	a["state"] = "idle"
	for i in range(90):
		await physics_frame
	check(a["lane"] != 2, "auto nie wjeżdża na zajęty pas")
	var lanes = {a["lane"]: true, b["lane"]: true}
	check(lanes.size() == 2, "dalej jest wolny pas")
	for o in [a, b]:
		o["node"].queue_free()
		main.obstacles.erase(o)
	main.time_alive = 0.0
	main._was_night = false


func test_instant_swipe(lambo):
	# Pas zmienia się już w trakcie przesuwania palca, bez puszczania
	var start_lane = lambo.lane
	var press = InputEventScreenTouch.new()
	press.pressed = true
	press.position = Vector2(640, 400)
	lambo._unhandled_input(press)
	var drag = InputEventScreenDrag.new()
	drag.position = Vector2(560, 405)
	lambo._unhandled_input(drag)
	check(lambo.lane == start_lane - 1, "swipe w lewo zmienia pas od razu")
	drag.position = Vector2(400, 410)
	lambo._unhandled_input(drag)
	check(lambo.lane == start_lane - 1, "jeden swipe = jeden pas")
	var release = InputEventScreenTouch.new()
	release.pressed = false
	release.position = Vector2(400, 410)
	lambo._unhandled_input(release)
	check(lambo.lane == start_lane - 1, "puszczenie palca nie zmienia pasa drugi raz")
	lambo.change_lane(start_lane - lambo.lane)


# Kamera: przeszkody 20-150 m przed autem są widoczne nad dachem auta gracza
# i poniżej napisów HUD, na każdym pasie, z autem na każdym pasie,
# na telefonie 9:16 i na wysokim telefonie 9:20.
func test_obstacles_visible(main):
	var all_ok = true
	var old_size = root.size
	for screen in [Vector2i(720, 1280), Vector2i(720, 1600)]:
		root.size = screen
		await process_frame
		for player_lane in range(3):
			var ok = await obstacles_visible_from_lane(main, player_lane, Vector2(screen))
			all_ok = all_ok and ok
	root.size = old_size
	check(all_ok, "przeszkody 20-150 m przed autem są widoczne nad autem i pod HUD-em na każdym pasie")
	main.lambo.change_lane(1 - main.lambo.lane)
	for i in range(30):
		await physics_frame


func obstacles_visible_from_lane(main, player_lane: int, size: Vector2) -> bool:
	var lambo = main.lambo
	var cam: Camera3D = main.camera
	var hud_bottom = 160.0 # wynik i statystyki zajmują górne ~150 px
	lambo.change_lane(player_lane - lambo.lane)
	for i in range(30):
		await physics_frame
	cam.snap()
	# Najwyższy punkt auta gracza na ekranie (dach i spojler)
	var car_top = size.y
	for x in [-0.9, 0.0, 0.9]:
		for z in [-2.2, 0.0, 2.3]:
			var p = cam.unproject_position(lambo.global_position + Vector3(x, 1.25, z))
			car_top = minf(car_top, p.y)
	var ok = true
	for lane in range(3):
		for d in [20.0, 40.0, 80.0, 150.0]:
			var base = Vector3(Logic.lane_x(lane), 0.0, -d)
			var bottom = cam.unproject_position(base)
			var top = cam.unproject_position(base + Vector3(0, Logic.CAR_SIZE.y, 0))
			var visible = bottom.x > 0 and bottom.x < size.x and not cam.is_position_behind(base) \
				and bottom.y < car_top and top.y > hud_bottom
			if not visible:
				ok = false
				print("niewidoczne (%dx%d): gracz na pasie %d, przeszkoda pas %d, %d m (dół %.0f, dach auta %.0f, góra %.0f)" % [size.x, size.y, player_lane, lane, d, bottom.y, car_top, top.y])
	return ok


func test_flying_tesla(main):
	var lambo = main.lambo
	var huracan = lambo.get_node("Huracan")
	var tesla = lambo.get_node("Tesla")
	check(huracan.visible and not tesla.visible, "na starcie jest zielony Huracan")

	main.spawn_powerup(lambo.lane, -4.0)
	for i in range(20):
		await physics_frame
	check(lambo.is_flying() and main.powerups.is_empty(), "zebranie power-upu zamienia Lambo w latającą Teslę")
	check(tesla.visible and not huracan.visible, "widać Teslę zamiast Huracana")
	check(lambo.flight_time_left > 19.0, "lot trwa ok. 20 sekund")
	lambo.jump()
	check(lambo.vertical_velocity == 0.0, "w locie nie ma skakania")
	for i in range(80):
		await physics_frame
	check(is_equal_approx(lambo.position.y, Logic.FLY_HEIGHT), "Tesla wznosi się na wysokość lotu")
	check(main.flight_label.visible, "widać licznik czasu lotu")

	# Auto pod spodem nie przeszkadza
	main.spawn_obstacle("car", lambo.lane, -6.0)
	for i in range(30):
		await physics_frame
	check(not main.is_game_over, "latająca Tesla przelatuje nad autami")

	# Monety w powietrzu da się zbierać
	var before = main.coins_collected
	main.spawn_coin(lambo.lane, -3.0, Logic.FLY_HEIGHT + 0.5)
	for i in range(20):
		await physics_frame
	check(main.coins_collected == before + 1, "w locie zbiera się monety w powietrzu")

	# Skracamy lot i czekamy na lądowanie
	lambo.flight_time_left = 0.2
	var landed = [false]
	lambo.flight_ended.connect(func(): landed[0] = true)
	for i in range(120):
		await physics_frame
	check(landed[0] and lambo.position.y == 0.0, "po locie Tesla spada na ulicę")
	check(huracan.visible and not tesla.visible, "i zamienia się z powrotem w zielonego Huracana")
	check(not lambo.is_flying() and lambo.is_on_ground(), "po wylądowaniu znowu jedzie po ziemi")
	for i in range(70):
		await physics_frame
	check(not lambo.is_invulnerable(), "nietykalność po lądowaniu mija")


func test_progression():
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	var data = Progression.load_save(TEST_SAVE)
	check(data["btc"] == 0 and data["color"] == "green", "nowa gra: 0 BTC i zielony Huracan")
	check(not Progression.buy_upgrade(data, "engine"), "bez BTC nie da się kupić ulepszenia")
	check(not Progression.choose_color(data, "orange"), "bez BTC nie da się kupić lakieru")
	check(Progression.finish_run(data, 40, 400) == 40 and data["btc"] == 40, "monety z przejazdu trafiają do portfela")
	check(data["best_score"] == 400, "rekord się zapisuje")
	Progression.finish_run(data, 0, 100)
	check(data["best_score"] == 400, "słabszy wynik nie nadpisuje rekordu")
	data["btc"] = 1000
	check(Progression.buy_upgrade(data, "engine") and data["levels"]["engine"] == 1 and data["btc"] == 940, "zakup silnika pobiera BTC i podnosi poziom")
	check(Progression.coin_multiplier(data) == 1.25, "silnik daje więcej BTC z monety")
	check(Progression.finish_run(data, 40, 0) == 50, "z lepszym silnikiem przejazd daje więcej BTC")
	check(Progression.choose_color(data, "orange") and data["color"] == "orange" and data["btc"] == 840, "kupno lakieru")
	var btc = data["btc"]
	check(Progression.choose_color(data, "green") and Progression.choose_color(data, "orange") and data["btc"] == btc, "kupiony lakier wybiera się za darmo")
	data["btc"] = 100000
	for i in range(10):
		Progression.buy_upgrade(data, "turbo")
	check(data["levels"]["turbo"] == Progression.MAX_LEVEL and Progression.upgrade_cost(data, "turbo") == -1, "ulepszenia mają max 5 poziomów")
	check(Progression.flight_duration(data, 20.0) == 35.0, "turbo wydłuża lot Tesli")
	Progression.buy_upgrade(data, "gearbox")
	check(Progression.lane_speed_multiplier(data) > 1.0, "skrzynia przyspiesza zmianę pasa")
	# Auta: start tanim hatchbackiem, supersamochody kosztują dużo i dają więcej BTC
	check(Progression.new_save()["car"] == Progression.START_CAR, "nowa gra zaczyna się tanim autem")
	var prev_cost = -1
	var prev_mult = 0.0
	var ladder_ok = true
	for key in Progression.CAR_ORDER:
		var info = Progression.CARS[key]
		ladder_ok = ladder_ok and info["cost"] > prev_cost and info["mult"] > prev_mult - 0.001 and ResourceLoader.exists("res://assets/cars/%s.glb" % key)
		prev_cost = info["cost"]
		prev_mult = info["mult"]
	check(ladder_ok and Progression.CAR_ORDER.size() == 12, "12 aut: każde droższe od poprzedniego, z modelem 3D")
	var cars = Progression.new_save()
	cars["btc"] = 600
	check(not Progression.choose_car(cars, "toro_verde"), "na Toro Verde trzeba uzbierać")
	check(Progression.choose_car(cars, "iskra_gti") and cars["btc"] == 100 and cars["car"] == "iskra_gti", "kupno auta pobiera BTC i od razu je wybiera")
	check(is_equal_approx(Progression.coin_multiplier(cars), 1.1), "lepsze auto daje większy mnożnik BTC")
	check(Progression.choose_car(cars, "pchelka") and cars["btc"] == 100, "kupione auto wybiera się za darmo")
	check(Progression.write_save(data, TEST_SAVE) == OK, "zapis na dysk")
	var loaded = Progression.load_save(TEST_SAVE)
	check(loaded["btc"] == data["btc"] and loaded["color"] == "orange" and loaded["levels"]["turbo"] == 5 and loaded["owned_colors"].has("orange") and loaded["car"] == data["car"], "po ponownym uruchomieniu wszystko jest zapamiętane")
	# Stary zapis bez aut: gracz zachowuje zielone Lambo
	var old = ConfigFile.new()
	old.set_value("wallet", "btc", 77)
	old.save(TEST_SAVE)
	var migrated = Progression.load_save(TEST_SAVE)
	check(migrated["btc"] == 77 and migrated["car"] == Progression.LEGACY_CAR and migrated["owned_cars"].has(Progression.START_CAR), "stary zapis: zostaje Toro Verde i BTC")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))


func test_car_models():
	# Modele z tools/blender/build_cars.py: każdy ma węzły z szablonu, które gra wykorzystuje
	var dir = DirAccess.open("res://assets/cars")
	var count = 0
	for f in dir.get_files():
		if not f.ends_with(".glb"):
			continue
		count += 1
		var car = load("res://assets/cars/" + f).instantiate()
		var ok = true
		for n in ["Body", "HeadLights", "BrakeLights", "Blinker_L", "Blinker_R", "Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR"]:
			if car.find_child(n, true, false) == null:
				ok = false
				print("brak węzła ", n, " w ", f)
		var body = car.find_child("Body", true, false) as MeshInstance3D
		ok = ok and body != null and body.mesh.surface_get_material(0).resource_name == "Paint"
		# Koło obraca się wokół własnej osi: środek węzła koła jest na wysokości promienia
		var wheel = car.find_child("Wheel_FL", true, false) as Node3D
		ok = ok and wheel != null and wheel.position.y > 0.25 and wheel.position.y < 0.4
		check(ok, "model %s ma lakier, światła, kierunkowskazy i 4 koła" % f)
		car.free()
	check(count >= 12, "w garażu jest 12 modeli aut (jest %d)" % count)


func test_garage_scene():
	check(ProjectSettings.get_setting("application/run/main_scene") == "res://garage.tscn", "gra startuje w garażu")
	check(ProjectSettings.get_setting("display/window/handheld/orientation") == 1, "gra jest w pionie")
	var data = Progression.new_save()
	data["btc"] = 300
	Progression.write_save(data, TEST_SAVE)
	var garage = load("res://garage.tscn").instantiate()
	garage.save_path = TEST_SAVE
	root.add_child(garage)
	await process_frame
	check(garage.btc_label.text.contains("300"), "garaż pokazuje portfel BTC")
	check(garage.find_child("DriveButton", true, false) != null and garage.find_child("TuningButton", true, false) != null, "w garażu są przyciski JEDŹ i TUNING")
	garage.toggle_sound()
	check(AudioServer.is_bus_mute(0) and garage.sound_btn.text.contains("WYŁ"), "przełącznik dźwięku wycisza grę")
	garage.toggle_sound()
	check(not AudioServer.is_bus_mute(0), "dźwięk wraca")
	garage.toggle_quality()
	check(garage.get_viewport().scaling_3d_scale < 1.0 and garage.quality_btn.text.contains("NISKA"), "niska grafika zmniejsza rozdzielczość 3D")
	garage.toggle_quality()
	garage.open_shop()
	await process_frame
	check(garage.shop.visible and garage.find_child("Buy_engine", true, false) != null, "sklep z tuningiem się otwiera")
	check(garage.buy_upgrade("engine") and garage.data["btc"] == 240, "kupno w sklepie")
	check(garage.buy_color("yellow") and garage.car != null, "nowy lakier od razu na aucie")
	check(Progression.load_save(TEST_SAVE)["color"] == "yellow", "zakupy w garażu są zapisane")
	garage.close_shop()
	check(garage.menu.visible and not garage.shop.visible, "powrót ze sklepu")
	check(garage.find_child("NextCar", true, false) != null and garage.find_child("PrevCar", true, false) != null, "w garażu są strzałki wyboru auta")
	garage.browse(1)
	check(garage.browse_key == "iskra_gti" and garage.car_name_label.text.contains("Iskra") and garage.drive_button.text.contains("500"), "strzałka pokazuje następne auto z ceną")
	check(not garage.drive_or_buy() and garage.data["car"] == Progression.START_CAR, "bez BTC nie da się kupić auta")
	var md = Progression.new_save()
	var mr = RandomNumberGenerator.new()
	Progression.ensure_missions(md, mr)
	check(md["missions"].size() == 3, "zawsze 3 misje")
	var first = md["missions"][0]
	var before_btc = md["btc"]
	var done = Progression.complete_missions(md, {first["key"]: first["goal"]}, mr)
	check(done.size() >= 1 and md["btc"] >= before_btc + first["reward"] and md["missions"].size() == 3, "wykonana misja daje BTC i losuje się nowa")
	md["btc"] = 0
	Progression.write_save(md, "user://test_missions.cfg")
	check(Progression.load_save("user://test_missions.cfg")["missions"].size() == 3, "misje są zapisywane")
	# Nagroda dzienna
	var dd = Progression.new_save()
	var r1 = Progression.claim_daily(dd, 1000)
	check(r1["btc"] == Progression.DAILY_REWARDS[0] and dd["btc"] == r1["btc"], "pierwsza nagroda dzienna")
	check(Progression.claim_daily(dd, 1000).is_empty(), "nagrodę dzienną odbiera się raz dziennie")
	var r2 = Progression.claim_daily(dd, 1001)
	check(r2["streak"] == 2 and r2["btc"] == Progression.DAILY_REWARDS[1], "seria dni rośnie")
	check(Progression.claim_daily(dd, 1005)["streak"] == 1, "przerwa zeruje serię")
	for d in range(1006, 1012):
		Progression.claim_daily(dd, d)
	check(dd["streak"] == Progression.DAILY_KEY_DAY and dd["keys"] == 1, "7. dzień daje klucz")
	check(Progression.claim_daily(dd, 1012)["streak"] == 1, "po 7 dniach cykl od nowa")
	# Kontrakty
	var cd = Progression.new_save()
	var crng = RandomNumberGenerator.new()
	crng.seed = 5
	Progression.ensure_contract(cd, crng)
	var c0 = cd["contract"]
	check(not c0.is_empty() and Progression.contract_text(c0).contains("/"), "kontrakt jest losowany i ma postęp")
	var stat = Progression.CONTRACTS[c0["key"]]["stat"]
	check(Progression.update_contract(cd, {stat: 1}, crng).is_empty() and cd["contract"]["progress"] == 1, "postęp kontraktu sumuje się między przejazdami")
	var cbtc = cd["btc"]
	var reward = c0["reward"]
	var finished = Progression.update_contract(cd, {stat: c0["goal"]}, crng)
	check(not finished.is_empty() and cd["btc"] == cbtc + reward and cd["contract"]["key"] != c0["key"], "wykonany kontrakt wypłaca BTC i losuje nowy")
	Progression.write_save(cd, "user://test_missions.cfg")
	check(Progression.load_save("user://test_missions.cfg")["contract"]["key"] == cd["contract"]["key"], "kontrakt jest zapisywany")
	# Trasa dnia
	var dr = Progression.new_save()
	check(Progression.finish_daily_route(dr, 500, 1000) == Progression.DAILY_ROUTE_BONUS and dr["daily_best"] == 1000, "pierwsza trasa dnia daje bonus")
	check(Progression.finish_daily_route(dr, 500, 800) == 0 and dr["daily_best"] == 1000, "rekord dnia się trzyma, bonus raz dziennie")
	check(Progression.daily_seed(500) == Progression.daily_seed(500) and Progression.daily_seed(500) != Progression.daily_seed(501), "trasa dnia: ten sam układ w danym dniu")
	var goal = Progression.next_car_goal(Progression.new_save())
	check(goal["key"] == "iskra_gti" and goal["missing"] == 500, "cel: najtańsze nieposiadane auto")
	Progression.write_save(dd, "user://test_missions.cfg")
	var dl = Progression.load_save("user://test_missions.cfg")
	check(dl["daily_day"] == 1012 and dl["streak"] == 1, "nagroda dzienna jest zapisywana")
	check(dl["sound"] == true and dl["quality"] == "high", "domyślnie dźwięk wł. i grafika wysoka")
	dd["sound"] = false
	dd["quality"] = "low"
	Progression.write_save(dd, "user://test_missions.cfg")
	dl = Progression.load_save("user://test_missions.cfg")
	check(dl["sound"] == false and dl["quality"] == "low", "ustawienia są zapisywane")
	var rich = Progression.new_save()
	rich["btc"] = 200000
	check(not Progression.choose_car(rich, "molsheim_16") and rich["btc"] == 200000, "hipersamochód wymaga też kluczy")
	rich["keys"] = 5
	check(Progression.choose_car(rich, "molsheim_16") and rich["keys"] == 0, "z kluczami hipersamochód da się kupić")
	garage.browse(-2)
	check(garage.browse_key == "molsheim_16" and garage.car != null, "lista aut się zawija (najdroższe auto)")
	garage.browse(1)
	garage.queue_free()
	await process_frame


func test_game_scene():
	var main = load("res://main.tscn").instantiate()
	if not main.has_method("crash"):
		check(false, "Main.gd się wczytuje (błąd składni?)")
		return
	main.save_path = TEST_SAVE
	root.add_child(main)
	await process_frame
	main._next_chase = 1e9 # pościg sprawdzamy osobno
	main.events_enabled = false # zdarzenia drogowe sprawdzamy osobno
	main.toggle_pause()
	check(main.get_tree().paused and main.pause_panel.visible, "pauza zatrzymuje grę")
	var psnd = main.find_child("PauseSound", true, false)
	psnd.pressed.emit()
	check(AudioServer.is_bus_mute(0) and psnd.text.contains("WYŁ"), "w pauzie da się wyłączyć dźwięk")
	psnd.pressed.emit()
	main.toggle_pause()
	check(not main.get_tree().paused and not main.pause_panel.visible, "wznowienie po pauzie")
	var lambo = main.lambo
	check(lambo != null and lambo.lane == 1, "Lambo startuje na środkowym pasie")

	test_instant_swipe(lambo)
	lambo.change_lane(1)
	lambo.change_lane(1)
	check(lambo.lane == 2, "zmiana pasa zatrzymuje się na prawym pasie")
	for i in range(8):
		await physics_frame
	check(is_equal_approx(lambo.position.x, Logic.lane_x(2)), "zmiana pasa trwa ułamek sekundy")

	lambo.jump()
	for i in range(5):
		await physics_frame
	check(lambo.position.y > 0.0, "Lambo podskakuje")
	for i in range(90):
		await physics_frame
	check(lambo.position.y == 0.0 and lambo.is_on_ground(), "Lambo ląduje")

	# Gra sama generuje ruch
	for i in range(120):
		await physics_frame
	check(main.obstacles.size() > 0, "na drodze pojawiają się auta/bariery")
	check(main.game_speed > main.START_SPEED, "gra przyspiesza")

	# Usuwamy ruch i sprawdzamy monetę i wyprzedzanie w kontrolowanych warunkach
	for obs in main.obstacles:
		obs["node"].queue_free()
	main.obstacles.clear()
	for c in main.coins:
		c.queue_free()
	main.coins.clear()
	main._distance_since_row = -100000.0 # bez nowych rzędów w trakcie testu

	var score_before = main.score
	var distance_points = 20 * main.game_speed * main.ROAD_FLOW / 60.0 / 10.0
	main.spawn_coin(lambo.lane, -3.0, 0.7)
	for i in range(20):
		await physics_frame
	var gained = main.score - score_before
	check(gained >= 10 and gained <= 10 + ceili(distance_points) and main.coins_collected == 1, "zebranie monety daje 10 punktów (+ punkty za dystans)")
	check(main.score > 0 and score_before > 0, "punkty za przejechany dystans")

	await test_flying_tesla(main)
	await test_night_traffic(main)
	await test_obstacles_visible(main)
	for obs in main.obstacles:
		obs["node"].queue_free()
	main.obstacles.clear()
	await test_powerups_and_police(main)
	clear_road(main)

	# Wyprzedzenie na styk: auto jedzie na naszym pasie, w ostatniej chwili zmiana pasa
	check(not main.is_game_over, "gra trwa przed testem wyprzedzenia na styk")
	var nm_before = main.near_misses
	var lane_now = lambo.lane
	main.spawn_obstacle("car", lane_now, -30.0)
	for i in range(15):
		await physics_frame
	lambo.change_lane(1 if lane_now < 2 else -1)
	for i in range(60):
		await physics_frame
	check(not main.is_game_over and main.near_misses == nm_before + 1, "ominięcie auta w ostatniej chwili = wyprzedzenie na styk")
	check(main.combo >= 1, "wyprzedzenie na styk uruchamia combo")
	for obs in main.obstacles:
		obs["node"].queue_free()
	main.obstacles.clear()
	lambo.change_lane(1 - lambo.lane)
	for i in range(10):
		await physics_frame

	var overtaken_before = main.overtaken
	main.spawn_obstacle("car", 0, -8.0)
	for i in range(40):
		await physics_frame
	check(main.overtaken == overtaken_before + 1, "wyprzedzone auto jest liczone")
	check(not main.is_game_over, "auto na innym pasie nie powoduje wypadku")

	main.spawn_obstacle("car", lambo.lane, -6.0)
	for i in range(30):
		await physics_frame
	check(main.is_game_over, "wjechanie w auto kończy grę")
	check(main.game_over_label.visible, "pokazuje się ekran REKT")
	check(main.go_title.text == "REKT!" and main.go_score.text == str(main.score) and main.go_tip.text.begins_with("Wskazówka"), "karta wyniku: tytuł, wynik, wskazówka")
	check(main.go_goal.text.contains("brakuje") or main.go_goal.text.contains("Stać"), "karta wyniku pokazuje cel: następne auto")
	check(not lambo.controls_enabled, "po wypadku sterowanie jest wyłączone")
	check(main.game_over_panel.visible and main.find_child("GarageButton", true, false) != null, "po wypadku: przyciski JESZCZE RAZ i GARAŻ")
	check(main.find_child("PauseButton", true, false) != null and main.speed_label.text.contains("km/h"), "HUD: pauza i prędkościomierz")
	var saved = Progression.load_save(TEST_SAVE)
	check(saved["btc"] == 90 + main.btc_earned + main.mission_bonus and main.btc_earned >= 1, "zebrane BTC trafiają do garażu")
	main.queue_free()


func clear_road(main):
	main._distance_since_row = -150.0 # chwilę bez nowych losowych rzędów (stabilne testy)
	for obs in main.obstacles:
		obs["node"].queue_free()
	main.obstacles.clear()
	for c in main.coins:
		c.queue_free()
	main.coins.clear()


func test_living_logic():
	var rng = RandomNumberGenerator.new()
	rng.seed = 5
	var seen = {}
	for i in range(300):
		seen[Logic.pick_powerup(rng)] = true
	check(seen.size() == 4, "wypadają wszystkie 4 power-upy (Tesla, tarcza, magnes, nitro)")
	check(Logic.magnet_pulls(Vector3.ZERO, Vector3(Logic.LANE_WIDTH, 0.7, -15)) and not Logic.magnet_pulls(Vector3.ZERO, Vector3(0, 0.7, -60)), "magnes ściąga monety z sąsiedniego pasa, ale nie z daleka")
	var cars = [{"lane": 0, "z": -90.0}, {"lane": 0, "z": -70.0}, {"lane": 1, "z": -80.0}, {"lane": 0, "z": -150.0}]
	var wave = Logic.braking_wave(cars, 0)
	check(wave.has(0) and wave.has(1) and not wave.has(2) and not wave.has(3), "fala hamowania: hamują auta za hamującym na tym samym pasie")
	var jam = Logic.jam_lanes(rng)
	check(jam.size() == 2 and jam[0] != jam[1], "korek blokuje dwa pasy, jeden zostaje wolny")
	check(not Logic.police_can_block(1, -30.0, [{"lane": 0, "z": -32.0}, {"lane": 2, "z": -28.0}]), "radiowóz nie zajedzie drogi, gdy zablokowałby wszystkie pasy")
	check(Logic.police_can_block(1, -30.0, [{"lane": 0, "z": -32.0}]), "radiowóz zajeżdża drogę, gdy zostaje przejazd")


func test_powerups_and_police(main):
	var lambo = main.lambo
	main._distance_since_row = -100000.0
	clear_road(main)
	test_living_logic()

	# Tarcza: jedno uderzenie bez wypadku, auto odlatuje
	lambo.start_powerup("shield", 15.0)
	check(lambo.has_shield() and lambo.get_node("ShieldBubble").visible, "tarcza: widać bańkę wokół auta")
	main.spawn_obstacle("car", lambo.lane, -6.0)
	for i in range(30):
		await physics_frame
	check(not main.is_game_over and not lambo.has_shield() and main.debris.size() > 0, "tarcza przyjmuje uderzenie, auto odlatuje")
	for i in range(80):
		await physics_frame

	# Magnes: moneta z sąsiedniego pasa przylatuje
	lambo.start_powerup("magnet", 10.0)
	var before = main.coins_collected
	var other = 0 if lambo.lane != 0 else 1
	main.spawn_coin(other, -20.0, 0.7)
	for i in range(60):
		await physics_frame
	check(main.coins_collected == before + 1, "magnes ściąga monetę z sąsiedniego pasa")
	lambo.magnet_left = 0.0

	# Złota sztabka = 5 BTC
	before = main.coins_collected
	main.spawn_coin(lambo.lane, -3.0, 0.7, 5)
	for i in range(20):
		await physics_frame
	check(main.coins_collected == before + 5, "złota sztabka daje 5 BTC")

	# Nitro: taranuje auto
	var score_before = main.score
	main.spawn_powerup(lambo.lane, -4.0, "nitro")
	for i in range(15):
		await physics_frame
	check(lambo.nitro_left > 0.0 and lambo.is_invulnerable(), "zebranie nitro włącza dopalacz")
	main.spawn_obstacle("car", lambo.lane, -12.0)
	for i in range(30):
		await physics_frame
	check(not main.is_game_over and main.score >= score_before + 100, "nitro taranuje auta (+100 pkt)")
	lambo.nitro_left = 0.0
	clear_road(main)

	# Roboty drogowe: pachołki tylko na jednym pasie, zawsze jest wolny pas
	main._works_rows_left = 0
	main.spawn_roadworks_row(-120.0)
	var cone_lanes = {}
	var all_lanes = {}
	for o in main.obstacles:
		all_lanes[o["lane"]] = true
		if o["kind"] == "cone":
			cone_lanes[o["lane"]] = true
	check(cone_lanes.size() == 1 and all_lanes.size() <= 2 and main._works_rows_left == Logic.ROADWORKS_ROWS - 1, "roboty drogowe zamykają jeden pas, zostaje wolny")
	clear_road(main)
	main._works_rows_left = 0

	# Bramki: przejazd przez otwartą daje BTC, dwa pasy zamknięte szlabanem
	main.spawn_toll_row(-30.0)
	var gate = null
	var arms = 0
	for o in main.obstacles:
		if o["kind"] == "toll_gate":
			gate = o
		elif o["kind"] == "barrier":
			arms += 1
	check(gate != null and arms == 2, "bramki: jedna otwarta, dwie zamknięte")
	for o in main.obstacles.duplicate():
		if o["kind"] == "barrier":
			o["node"].queue_free()
			main.obstacles.erase(o)
	lambo.lane = gate["lane"]
	lambo.position.x = Logic.lane_x(gate["lane"])
	var toll_before = main.coins_collected
	for i in range(90):
		await physics_frame
	check(not main.is_game_over and main.coins_collected == toll_before + Logic.TOLL_REWARD and main.tolls_passed == 1, "przejazd przez otwartą bramkę daje BTC")
	clear_road(main)

	# Pieszy przechodzi w poprzek; z nitro odskakuje zamiast wypadku
	var walker = main.spawn_static("person", 0, -60.0, main.Props.make_person(main.rng), Logic.PERSON_SIZE)
	walker["dir"] = 1
	walker["state"] = "cross"
	walker["phase"] = 0.0
	var x0 = walker["node"].position.x
	for i in range(10):
		await physics_frame
	check(walker["node"].position.x > x0, "pieszy idzie w poprzek drogi")
	clear_road(main)
	var jogger = main.spawn_static("person", lambo.lane, -8.0, main.Props.make_person(main.rng), Logic.PERSON_SIZE)
	jogger["dir"] = 1
	jogger["state"] = "cross"
	jogger["phase"] = 0.0
	jogger["node"].position.x = lambo.position.x
	lambo.nitro_left = 2.0
	for i in range(30):
		await physics_frame
	check(not main.is_game_over and jogger["state"] == "dodge", "z nitro pieszy odskakuje, bez wypadku")
	lambo.nitro_left = 0.0
	clear_road(main)

	# Żywy ruch: fala hamowania ze światłami STOP
	var front = main.spawn_obstacle("car", 0, -95.0)
	var back = main.spawn_obstacle("car", 0, -75.0)
	var side = main.spawn_obstacle("car", 1, -85.0)
	main.start_braking(front)
	var brake_mi = back["node"].find_child("BrakeLights", true, false)
	check(front["mult"] > 1.0 and back["mult"] > 1.0 and side["mult"] == 1.0, "hamuje auto i auta za nim na tym samym pasie")
	check(brake_mi != null and brake_mi.material_override != null, "przy hamowaniu świecą światła STOP")
	for i in range(100):
		await physics_frame
	check(front["mult"] == 1.0, "po chwili auto przestaje hamować")
	clear_road(main)

	# Korek: dwa pasy stoją w kolumnach z awaryjnymi, trzeci wolny z monetami
	main.spawn_jam_row(-140.0)
	var hazard = 0
	var lanes = {}
	for o in main.obstacles:
		if o["hazard"]:
			hazard += 1
			lanes[o["lane"]] = true
	check(hazard == 2 * Logic.JAM_COLUMN and lanes.size() == 2 and main.coins.size() >= 3, "korek: kolumny aut na dwóch pasach, monety na wolnym")
	main._jam_rows_left = 0
	clear_road(main)

	# Pościg: radiowóz wyprzedza, ustawia się przed graczem; po czasie ucieczka = BTC
	lambo.landing_grace_left = 1e9
	main.start_chase()
	check(main.chasing and not main.police.is_empty() and main.police["kind"] == "police", "fotoradar uruchamia pościg z radiowozem")
	check(main.power_label != null, "HUD pokazuje czas pościgu")
	for i in range(220):
		await physics_frame
	var pz = main.police["node"].position.z
	check(pz < -10.0 and main.police["pstate"] in ["cruise", "block", "brake", "recover"], "radiowóz wyprzedza i jedzie przed graczem")
	before = main.coins_collected
	main.chase_time_left = 0.02
	for i in range(5):
		await physics_frame
	check(not main.chasing and main.escapes == 1 and main.coins_collected == before + Logic.POLICE_ESCAPE_BTC, "ucieczka przed policją daje BTC")
	check(main.keys_collected >= 1, "ucieczka daje klucz")
	for i in range(240):
		await physics_frame
	check(main.police.is_empty(), "radiowóz odjeżdża po ucieczce")
	main._next_chase = 1e9
	clear_road(main)

	# Laweta z najazdem i ciężarówka: jazda po dachach, klucz na górze
	check(Logic.surface_height("carrier", Logic.CARRIER_LENGTH * 0.5 - 0.1) < 0.1 and is_equal_approx(Logic.surface_height("carrier", 0.0), Logic.DECK_HEIGHT), "laweta: najazd zaczyna się przy ziemi, pokład na górze")
	check(Logic.hits_vehicle("truck", Vector3(0, 0, 0), Vector3(0, 0, -7.0)) and not Logic.hits_vehicle("carrier", Vector3(0, 0, 0), Vector3(0, 0, -9.0)), "w tył ciężarówki nie da się wjechać, na najazd lawety tak")
	main.time_alive = 5.0
	lambo.landing_grace_left = 0.0
	lambo.change_lane(1 - lambo.lane)
	for i in range(20):
		await physics_frame
	var lane_c = lambo.lane
	main.spawn_vehicle("carrier", lane_c, -20.0)
	main.spawn_vehicle("truck", lane_c, -20.0 - Logic.CARRIER_LENGTH * 0.5 - Logic.CONVOY_GAP - Logic.TRUCK_LENGTH * 0.5)
	var key = main.spawn_coin(lane_c, -20.0 - Logic.CARRIER_LENGTH * 0.5 - Logic.CONVOY_GAP - 2.0, Logic.DECK_HEIGHT + 0.7)
	main.make_key_look(key)
	var max_y = 0.0
	var keys_before = main.keys_collected
	for i in range(70):
		await physics_frame
		max_y = maxf(max_y, lambo.position.y)
	check(not main.is_game_over and max_y > Logic.DECK_HEIGHT - 0.1, "auto wjeżdża po najeździe na lawetę i jedzie po dachach")
	for i in range(90):
		await physics_frame
	check(main.keys_collected == keys_before + 1, "klucz na dachu ciężarówki da się zebrać")
	check(lambo.position.y == 0.0 and not main.is_game_over, "po końcu konwoju auto zjeżdża na drogę")
	clear_road(main)
	# Otarcie bokiem: odbicie, uszkodzenie, ale nie koniec gry
	var dmg = main.damage
	var target_lane = lambo.lane + (1 if lambo.lane < 2 else -1)
	main.spawn_obstacle("car", target_lane, 0.0)
	var from_lane = lambo.lane
	lambo.change_lane(target_lane - from_lane)
	for i in range(30):
		await physics_frame
	check(not main.is_game_over and main.damage == dmg + 1 and lambo.lane == from_lane, "otarcie bokiem: odbicie na swój pas i uszkodzenie")
	check(main.damage_smoke.emitting, "uszkodzone auto dymi")
	clear_road(main)
	main.damage = 0
	main.update_damage_look()

	# Etap DRIFT: droga wije się w zakrętach, auto jedzie bokiem, punkty za drift
	var t_before = main.time_alive
	main.time_alive = main.DRIFT_START + 0.5
	for i in range(90):
		await physics_frame
	check(main.drifting and absf(main.curve) > 0.0, "etap DRIFT: droga skręca")
	var far = main.spawn_obstacle("car", 1, -120.0)
	await physics_frame
	await physics_frame
	check(absf(far["node"].position.x - Logic.lane_x(1)) > 1.0, "zakręt: dalekie auta są przesunięte razem z drogą")
	check(main.drift_points > 0.0 and absf(lambo.drift_yaw) > 0.0, "w zakręcie auto jedzie bokiem i zbiera punkty driftu")
	var coins_b = main.coins_collected
	main.spawn_coin(lambo.lane, -4.0, 0.7)
	for i in range(20):
		await physics_frame
	check(main.coins_collected == coins_b + 1, "w zakręcie zbieranie monet działa jak na prostej")
	clear_road(main)
	main.drift_points = 500.0
	coins_b = main.coins_collected
	main.time_alive = main.DRIFT_START + main.DRIFT_LENGTH + 0.5
	for i in range(3):
		await physics_frame
	check(not main.drifting and main.coins_collected == coins_b + floori(500.0 / main.DRIFT_BTC_PER_POINTS), "koniec driftu: punkty zamieniają się na BTC")
	for i in range(120):
		await physics_frame
	check(main.curve == 0.0, "po drifcie droga znów jest prosta")
	main.time_alive = t_before
	clear_road(main)

	# Etapy: po pełnym cyklu dnia i nocy hiperprzestrzeń, potem nowe miasto
	check(Towns.index_at(0.0, Logic.CYCLE_LENGTH) == 0 and Towns.index_at(Logic.CYCLE_LENGTH + 1.0, Logic.CYCLE_LENGTH) == 1 and Towns.TOWNS.size() >= 4, "4 miasta, co cykl dnia i nocy kolejne")
	var saved_time = main.time_alive
	main.time_alive = Logic.CYCLE_LENGTH + 0.5
	for i in range(3):
		await physics_frame
	check(main.space_left > 0.0 and main.stars.emitting and main.town_index == 1, "po cyklu: etap HIPERPRZESTRZEŃ i zmiana miasta")
	var hidden = true
	for item in main.scenery:
		if item.has("kind") and item["node"].visible:
			hidden = false
	check(hidden, "w kosmosie miasto znika")
	clear_road(main)
	main.spawn_space_row(-140.0)
	var space_lanes = {}
	for o in main.obstacles:
		space_lanes[o["lane"]] = true
	check(main.obstacles.size() == 2 and not space_lanes.has(main._space_lane) and main.coins.size() == 3, "w kosmosie jeden wolny pas z monetami")
	clear_road(main)
	main.space_left = 0.01
	for i in range(3):
		await physics_frame
	check(main.space_left <= 0.0 and main.phase_label.text.contains(Towns.TOWNS[1]["name"]), "po kosmosie: witaj w nowym mieście")
	var replaced = false
	for i in range(240):
		await physics_frame
	for item in main.scenery:
		if item.has("town") and item["town"] == 1:
			replaced = true
	check(replaced, "budynki i drzewa zmieniają się na styl nowego miasta")
	main.time_alive = saved_time
	main.town_index = 0
	lambo.landing_grace_left = 0.0
	clear_road(main)
