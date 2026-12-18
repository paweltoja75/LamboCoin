extends RefCounted
# Czysta logika gry (bez węzłów), żeby dało się ją testować w trybie headless.

const LANE_COUNT = 3
const LANE_WIDTH = 3.2

# Wymiary w metrach (x = szerokość, z = długość)
const LAMBO_SIZE = Vector3(1.8, 1.0, 3.8)
const CAR_SIZE = Vector3(2.0, 1.4, 4.2)
const COIN_RADIUS = 0.6

# Niska bariera ("czerwona świeca") - da się ją przeskoczyć
const BARRIER_SIZE = Vector3(2.6, 0.8, 0.6)


static func lane_x(lane: int) -> float:
	return (lane - 1) * LANE_WIDTH


static func clamp_lane(lane: int) -> int:
	return clampi(lane, 0, LANE_COUNT - 1)


# Wybiera pasy z autami dla jednego "rzędu" ruchu.
# Zawsze zostaje co najmniej jeden wolny pas, więc da się przejechać.
static func pick_blocked_lanes(rng: RandomNumberGenerator, max_blocked: int = 2) -> Array:
	max_blocked = clampi(max_blocked, 1, LANE_COUNT - 1)
	var lanes = [0, 1, 2]
	# Tasowanie Fisher-Yates na podanym RNG (deterministyczne w testach)
	for i in range(lanes.size() - 1, 0, -1):
		var j = rng.randi_range(0, i)
		var tmp = lanes[i]
		lanes[i] = lanes[j]
		lanes[j] = tmp
	var count = rng.randi_range(1, max_blocked)
	var blocked = lanes.slice(0, count)
	blocked.sort()
	return blocked


static func free_lanes(blocked: Array) -> Array:
	var result = []
	for lane in range(LANE_COUNT):
		if not blocked.has(lane):
			result.append(lane)
	return result


# Ile aut maksymalnie w rzędzie - na początku 1, później do 2.
static func max_blocked_for_speed(speed: float) -> int:
	return 1 if speed < 30.0 else 2


# Kolizja Lambo z przeszkodą (auto albo bariera): nakładanie się w x i z,
# chyba że Lambo jest w powietrzu wyżej niż przeszkoda.
static func hits_obstacle(lambo_pos: Vector3, obs_pos: Vector3, obs_size: Vector3) -> bool:
	if lambo_pos.y >= obs_size.y:
		return false
	var dx = absf(lambo_pos.x - obs_pos.x)
	var dz = absf(lambo_pos.z - obs_pos.z)
	return dx < (LAMBO_SIZE.x + obs_size.x) * 0.5 and dz < (LAMBO_SIZE.z + obs_size.z) * 0.5


static func hits_coin(lambo_pos: Vector3, coin_pos: Vector3) -> bool:
	var dx = absf(lambo_pos.x - coin_pos.x)
	var dy = absf((lambo_pos.y + LAMBO_SIZE.y * 0.5) - coin_pos.y)
	var dz = absf(lambo_pos.z - coin_pos.z)
	return dx < LAMBO_SIZE.x * 0.5 + COIN_RADIUS \
		and dy < LAMBO_SIZE.y * 0.5 + COIN_RADIUS + 0.4 \
		and dz < LAMBO_SIZE.z * 0.5 + COIN_RADIUS


# Rozpoznawanie gestu z wektora przesunięcia palca (w pikselach).
# Zwraca "left", "right", "up", "down" albo "" (zbyt krótki ruch = stuknięcie).
static func swipe_direction(delta: Vector2, min_distance: float = 60.0) -> String:
	if delta.length() < min_distance:
		return ""
	if absf(delta.x) > absf(delta.y):
		return "right" if delta.x > 0 else "left"
	return "up" if delta.y < 0 else "down"


# ---------- Power-up: latająca Tesla ----------

const FLIGHT_DURATION = 20.0 # sekundy w powietrzu
const FLY_HEIGHT = 6.0
const POWERUP_CHANCE = 0.08 # szansa na power-up w rzędzie
const POWERUP_MIN_ROWS = 6 # nie od razu po starcie


# W trakcie lotu na ziemi dalej jeździ ruch, ale przed lądowaniem przestajemy
# go generować, żeby Lambo nie spadło komuś na dach.
static func ground_rows_allowed(flight_time_left: float, speed: float, spawn_distance: float) -> bool:
	if flight_time_left <= 0.0:
		return true
	return flight_time_left > spawn_distance / speed + 1.5


# Monety w powietrzu idą wężykiem: pas obok albo ten sam.
static func next_sky_lane(rng: RandomNumberGenerator, current: int) -> int:
	return clamp_lane(current + rng.randi_range(-1, 1))


# ---------- Dzień i noc ----------

const DAY_LENGTH = 45.0 # sekundy pełnego dnia
const NIGHT_LENGTH = 35.0
const DUSK_LENGTH = 6.0 # zmierzch i świt
const CYCLE_LENGTH = DAY_LENGTH + DUSK_LENGTH + NIGHT_LENGTH + DUSK_LENGTH

# Nocne auta jadą szybciej niż dzienny ruch, więc zbliżają się do Lambo wolniej
# (dzienne auta zbliżają się z mnożnikiem 1.0). Trudność dają zmiany pasów.
const NIGHT_SPEED_MULT = 0.72
const NIGHT_LANE_CHANGE_CHANCE = 0.55
const BLINK_TIME = 0.9 # tyle sekund kierunkowskaz miga przed zmianą pasa
const NIGHT_SAFE_GAP = 85.0 # pusta przerwa przed pierwszym nocnym rzędem


# 0 = pełny dzień, 1 = pełna noc, pomiędzy = zmierzch/świt
static func darkness(time: float) -> float:
	var t = fmod(time, CYCLE_LENGTH)
	if t < DAY_LENGTH:
		return 0.0
	t -= DAY_LENGTH
	if t < DUSK_LENGTH:
		return smoothstep(0.0, 1.0, t / DUSK_LENGTH)
	t -= DUSK_LENGTH
	if t < NIGHT_LENGTH:
		return 1.0
	t -= NIGHT_LENGTH
	return 1.0 - smoothstep(0.0, 1.0, t / DUSK_LENGTH)


static func is_night(time: float) -> bool:
	return darkness(time) >= 0.5


# Odstęp między rzędami: w dzień gęsty ruch, w nocy luźniej.
static func row_gap(speed: float, night: bool) -> float:
	if night:
		return 30.0 + speed * 0.35
	return 21.0 + speed * 0.22


# Ile pasów może być zajętych w jednym rzędzie.
static func max_blocked(speed: float, night: bool) -> int:
	if night:
		return 1 # mało aut, ale szybkie i zmieniają pasy
	return max_blocked_for_speed(speed)


# Czy nocne auto może teraz zjechać na pas target_lane? Sprawdza, czy na tym pasie
# nic nie jedzie w pobliżu i czy po zmianie dalej zostaje wolny pas w okolicy.
# others: [{lane, z}] - pozostałe przeszkody (bez tego auta).
static func lane_change_is_safe(target_lane: int, z: float, others: Array, window: float = 14.0) -> bool:
	if target_lane < 0 or target_lane >= LANE_COUNT:
		return false
	var used = {target_lane: true}
	for o in others:
		if absf(o["z"] - z) < window:
			if o["lane"] == target_lane:
				return false
			used[o["lane"]] = true
	return used.size() < LANE_COUNT


# ---------- Power-upy ----------

# Waga = jak często wypada. Tesla to lot, tarcza przyjmuje jedno uderzenie,
# magnes ściąga monety z sąsiednich pasów, nitro: rozpędza i taranuje auta.
const POWERUPS = {
	"tesla": {"weight": 3, "duration": FLIGHT_DURATION, "name": "LATAJĄCA TESLA"},
	"shield": {"weight": 3, "duration": 15.0, "name": "TARCZA"},
	"magnet": {"weight": 3, "duration": 10.0, "name": "MAGNES"},
	"nitro": {"weight": 2, "duration": 4.0, "name": "NITRO"},
}
const MAGNET_RANGE = 7.5 # m - zasięg magnesu (sąsiednie pasy)
const NITRO_FLOW = 3.0 # nitro: droga płynie tyle razy szybciej (zamiast ROAD_FLOW)


static func pick_powerup(rng: RandomNumberGenerator) -> String:
	var total = 0
	for k in POWERUPS:
		total += POWERUPS[k]["weight"]
	var r = rng.randi_range(1, total)
	for k in POWERUPS:
		r -= POWERUPS[k]["weight"]
		if r <= 0:
			return k
	return "tesla"


static func magnet_pulls(lambo_pos: Vector3, coin_pos: Vector3) -> bool:
	return absf(coin_pos.x - lambo_pos.x) < MAGNET_RANGE and coin_pos.z > lambo_pos.z - 30.0 and coin_pos.z < lambo_pos.z + 2.0 and coin_pos.y < 4.0


# ---------- Żywy ruch: hamowanie i korki ----------

const BRAKE_CHANCE = 0.35 # szansa, że dzienne auto zahamuje przed graczem
const BRAKE_MULT = 1.25 # hamujące auto zbliża się szybciej
const BRAKE_TIME = 1.3
const JAM_CHANCE = 0.06 # szansa na korek w rzędzie (dzień)
const JAM_ROWS = 4 # długość korka w rzędach
const JAM_COLUMN = 3 # aut jedno za drugim na zablokowanym pasie
const JAM_CAR_GAP = 6.5


# Auta za hamującym (bliżej gracza, ten sam pas) też hamują - fala hamowania.
# cars: [{lane, z}]. Zwraca indeksy aut, które mają zahamować.
static func braking_wave(cars: Array, leader: int) -> Array:
	var result = [leader]
	var lane = cars[leader]["lane"]
	var z = cars[leader]["z"]
	for i in range(cars.size()):
		if i != leader and cars[i]["lane"] == lane and cars[i]["z"] > z and cars[i]["z"] < z + 45.0:
			result.append(i)
	return result


# Korek: dwa sąsiednie pasy stoją, trzeci zostaje wolny
static func jam_lanes(rng: RandomNumberGenerator) -> Array:
	var free = rng.randi_range(0, LANE_COUNT - 1)
	var lanes = []
	for i in range(LANE_COUNT):
		if i != free:
			lanes.append(i)
	return lanes


# ---------- Pościg policji ----------

const POLICE_FIRST_CHASE = 35.0 # s od startu do pierwszego fotoradaru
const POLICE_CHASE_EVERY = 75.0
const POLICE_CHASE_TIME = 22.0 # tyle trzeba uciekać
const POLICE_ESCAPE_BTC = 25
const POLICE_AHEAD_Z = -20.0 # radiowóz wyprzedza i ustawia się tu przed graczem
const POLICE_BLOCK_EVERY = 3.2 # co tyle sekund próbuje zajechać drogę
const POLICE_OVERTAKE_SPEED = 18.0 # m/s szybciej niż gracz


# Kiedy następny pościg (w sekundach jazdy)
static func next_chase_time(now: float, first: bool) -> float:
	return POLICE_FIRST_CHASE if first else now + POLICE_CHASE_EVERY


# Radiowóz zajeżdża drogę tylko wtedy, gdy na innych pasach zostaje przejazd.
static func police_can_block(target_lane: int, police_z: float, others: Array) -> bool:
	return lane_change_is_safe(target_lane, police_z, others, 16.0)


# ---------- Lawety i ciężarówki: jazda po dachach ----------
# Laweta ma z tyłu najazd (rampa) na górny pokład, przed nią jedzie ciężarówka
# z płaskim dachem na tej samej wysokości. Na górze są monety i klucze.

const DECK_HEIGHT = 2.1
const CARRIER_LENGTH = 15.0
const RAMP_LENGTH = 6.0
const TRUCK_LENGTH = 11.0
const CONVOY_GAP = 2.5 # przerwa między lawetą a ciężarówką (do przejechania/przeskoczenia)
const TRUCK_WIDTH = 2.5
const CONVOY_CHANCE = 0.07
const STEP_UP = 0.6 # niższy uskok niż tyle auto pokonuje samo; wyższy = zderzenie


# Wysokość nawierzchni pojazdu w punkcie dz (odległość od środka pojazdu, + = do tyłu)
static func surface_height(kind: String, dz: float) -> float:
	match kind:
		"carrier":
			var rear = CARRIER_LENGTH * 0.5
			if dz > rear or dz < -rear:
				return 0.0
			if dz > rear - RAMP_LENGTH:
				return DECK_HEIGHT * (rear - dz) / RAMP_LENGTH
			return DECK_HEIGHT
		"truck":
			if absf(dz) <= TRUCK_LENGTH * 0.5:
				return DECK_HEIGHT
	return 0.0


static func vehicle_length(kind: String) -> float:
	return CARRIER_LENGTH if kind == "carrier" else TRUCK_LENGTH


# Czy auto stoi na pojeździe (środek auta nad pojazdem, ten sam pas)
static func supports(kind: String, lambo_pos: Vector3, obs_pos: Vector3) -> float:
	if absf(lambo_pos.x - obs_pos.x) > 1.3:
		return 0.0
	# Punkt podparcia trochę przed środkiem auta: na najeździe auto wjeżdża płynnie w górę
	return maxf(surface_height(kind, lambo_pos.z - obs_pos.z), surface_height(kind, lambo_pos.z - 1.0 - obs_pos.z))


# Zderzenie z lawetą/ciężarówką: przód auta wjeżdża w coś wyższego niż uskok
static func hits_vehicle(kind: String, lambo_pos: Vector3, obs_pos: Vector3) -> bool:
	if absf(lambo_pos.x - obs_pos.x) >= (LAMBO_SIZE.x + TRUCK_WIDTH) * 0.5:
		return false
	var front = lambo_pos.z - LAMBO_SIZE.z * 0.5 - obs_pos.z
	var h = maxf(surface_height(kind, front), surface_height(kind, lambo_pos.z - obs_pos.z))
	return h - lambo_pos.y > STEP_UP


# ---------- Uszkodzenia ----------

const MAX_DAMAGE = 3 # tyle otarć wytrzyma auto


# Otarcie bokiem: zderzenie w trakcie zmiany pasa, gdy auta są obok siebie, a nie jedno za drugim
static func is_side_swipe(changing_lane: bool, lambo_pos: Vector3, obs_pos: Vector3) -> bool:
	return changing_lane and absf(lambo_pos.x - obs_pos.x) > 1.0


# ---------- Zdarzenia na drodze: roboty drogowe, bramki, piesi ----------

const ROADWORKS_CHANCE = 0.05  # szansa na rząd, w dzień
const ROADWORKS_ROWS = 4       # ile rzędów trwa zwężenie
const CONE_SIZE = Vector3(0.6, 0.8, 0.6)
const CONES_PER_ROW = 4
const TOLL_EVERY = 45          # bramki co tyle rzędów (w dzień, bez pościgu)
const TOLL_REWARD = 3          # BTC za przejazd otwartą bramką
const PEDESTRIAN_CHANCE = 0.04
const PERSON_SIZE = Vector3(0.7, 1.8, 0.6)
const PERSON_SPEED = 2.6       # m/s w poprzek drogi


# Bramki: jedna otwarta, dwie zamknięte (losowo).
static func toll_open_lane(rng: RandomNumberGenerator) -> int:
	return rng.randi_range(0, LANE_COUNT - 1)


# Pas najbliższy pozycji x (pieszy idący w poprzek).
static func nearest_lane(x: float) -> int:
	var best = 0
	for i in range(LANE_COUNT):
		if absf(lane_x(i) - x) < absf(lane_x(best) - x):
			best = i
	return best
