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
