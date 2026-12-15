extends SceneTree
# Testy uruchamiane w trybie headless:
#   godot --headless --import
#   godot --headless -s res://tests/run_tests.gd
# Kod wyjścia 0 = wszystko przeszło.

const Logic = preload("res://lane_logic.gd")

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
	await test_game_scene()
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


func test_game_scene():
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var lambo = main.lambo
	check(lambo != null and lambo.lane == 1, "Lambo startuje na środkowym pasie")

	lambo.change_lane(1)
	lambo.change_lane(1)
	check(lambo.lane == 2, "zmiana pasa zatrzymuje się na prawym pasie")
	for i in range(30):
		await physics_frame
	check(is_equal_approx(lambo.position.x, Logic.lane_x(2)), "Lambo dojeżdża do prawego pasa")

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

	main.spawn_coin(lambo.lane, -3.0, 0.7)
	for i in range(20):
		await physics_frame
	check(main.score == 10 and main.coins_collected == 1, "zebranie monety daje 10 punktów")

	await test_flying_tesla(main)
	for obs in main.obstacles:
		obs["node"].queue_free()
	main.obstacles.clear()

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
	check(not lambo.controls_enabled, "po wypadku sterowanie jest wyłączone")
	main.queue_free()
