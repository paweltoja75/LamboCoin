extends RefCounted
# Portfel BTC, rekord, kolory i ulepszenia - zapisywane na telefonie (user://).
# Czysta logika + zapis do pliku, bez węzłów, żeby dało się to testować.

const SAVE_PATH = "user://lambo_save.cfg"
const MAX_LEVEL = 5

# Ulepszenia w sklepie z tuningiem. Każdy poziom daje odczuwalny bonus.
const UPGRADES = {
	"engine": {
		"name": "Silnik V10",
		"desc": "Więcej koni = więcej BTC z każdej monety (+25% za poziom)",
		"costs": [60, 120, 220, 360, 550],
	},
	"gearbox": {
		"name": "Skrzynia biegów",
		"desc": "Szybsza zmiana pasa (+12% za poziom)",
		"costs": [40, 90, 160, 260, 400],
	},
	"turbo": {
		"name": "Turbo Tesli",
		"desc": "Dłuższy lot latającą Teslą (+3 s za poziom)",
		"costs": [80, 150, 250, 400, 600],
	},
}

const COLORS = {
	"green": {"name": "Zielony Verde Mantis", "color": Color(0.3, 0.72, 0.08), "cost": 0},
	"orange": {"name": "Pomarańczowy Arancio", "color": Color(1.0, 0.45, 0.05), "cost": 150},
	"yellow": {"name": "Żółty Giallo", "color": Color(1.0, 0.82, 0.05), "cost": 150},
	"black": {"name": "Czarny Nero", "color": Color(0.05, 0.05, 0.06), "cost": 200},
	"white": {"name": "Biały Bianco", "color": Color(0.93, 0.93, 0.95), "cost": 200},
	"purple": {"name": "Fioletowy Viola", "color": Color(0.45, 0.12, 0.8), "cost": 250},
	"blue": {"name": "Niebieski Blu", "color": Color(0.1, 0.35, 1.0), "cost": 250},
}
const COLOR_ORDER = ["green", "orange", "yellow", "black", "white", "purple", "blue"]

# Drabinka aut (modele z assets/cars). Od taniego hatchbacka do hipersamochodów.
# mult = mnożnik BTC z monet, lane = szybsza zmiana pasa, hp = moc do pokazania w garażu.
const CARS = {
	"pchelka": {"name": "Pchełka", "class": "D", "cost": 0, "mult": 1.0, "lane": 0.0, "hp": 75},
	"iskra_gti": {"name": "Iskra GTi", "class": "D", "cost": 500, "mult": 1.1, "lane": 0.03, "hp": 245},
	"sedan_rs": {"name": "Sedan RS", "class": "C", "cost": 2000, "mult": 1.2, "lane": 0.05, "hp": 400},
	"kaze_r": {"name": "Kaze R", "class": "C", "cost": 5000, "mult": 1.35, "lane": 0.07, "hp": 570},
	"stallion_v8": {"name": "Stallion V8", "class": "C", "cost": 8000, "mult": 1.45, "lane": 0.06, "hp": 480},
	"stuttgart_9": {"name": "Stuttgart 9", "class": "B", "cost": 15000, "mult": 1.6, "lane": 0.1, "hp": 650},
	"toro_verde": {"name": "Toro Verde", "class": "S", "cost": 30000, "mult": 1.8, "lane": 0.12, "hp": 640},
	"cavallo_rosso": {"name": "Cavallo Rosso", "class": "S", "cost": 38000, "mult": 1.9, "lane": 0.13, "hp": 720},
	"woking_sport": {"name": "Woking Sport", "class": "S", "cost": 45000, "mult": 2.0, "lane": 0.14, "hp": 720},
	"spektr": {"name": "Spektr", "class": "S+", "cost": 80000, "keys": 2, "mult": 2.3, "lane": 0.16, "hp": 1600},
	"vento": {"name": "Vento", "class": "S+", "cost": 95000, "keys": 3, "mult": 2.4, "lane": 0.17, "hp": 800},
	"molsheim_16": {"name": "Molsheim 16", "class": "S+", "cost": 120000, "keys": 5, "mult": 2.6, "lane": 0.18, "hp": 1500},
}
const CAR_ORDER = ["pchelka", "iskra_gti", "sedan_rs", "kaze_r", "stallion_v8", "stuttgart_9",
	"toro_verde", "cavallo_rosso", "woking_sport", "spektr", "vento", "molsheim_16"]
const START_CAR = "pchelka"
# Kto grał przed garażem aut, zachowuje swoje zielone Lambo
const LEGACY_CAR = "toro_verde"


static func new_save() -> Dictionary:
	return {
		"btc": 0,
		"keys": 0, # druga waluta: klucze z dachów ciężarówek i ucieczek przed policją
		"best_score": 0,
		"color": "green",
		"owned_colors": ["green"],
		"levels": {"engine": 0, "gearbox": 0, "turbo": 0},
		"car": START_CAR,
		"owned_cars": [START_CAR],
		"daily_day": -1, # numer dnia (od 1970) ostatniej odebranej nagrody dziennej
		"streak": 0,
		"sound": true,
		"contract": {},
		"daily_best_day": -1,
		"daily_best": 0,
		"quality": "high", # "high" albo "low" (słabsze telefony)
	}


static func load_save(path: String = SAVE_PATH) -> Dictionary:
	var data = new_save()
	var cfg = ConfigFile.new()
	if cfg.load(path) != OK:
		return data
	data["btc"] = int(cfg.get_value("wallet", "btc", 0))
	data["keys"] = int(cfg.get_value("wallet", "keys", 0))
	var ms = []
	for line in cfg.get_value("missions", "list", []):
		var parts = str(line).split(":")
		if parts.size() == 3 and MISSIONS.has(parts[0]):
			ms.append({"key": parts[0], "goal": int(parts[1]), "reward": int(parts[2])})
	data["missions"] = ms
	data["best_score"] = int(cfg.get_value("wallet", "best_score", 0))
	data["daily_day"] = int(cfg.get_value("daily", "day", -1))
	data["streak"] = int(cfg.get_value("daily", "streak", 0))
	data["sound"] = bool(cfg.get_value("settings", "sound", true))
	var cparts = str(cfg.get_value("contract", "value", "")).split(":")
	data["contract"] = {}
	if cparts.size() == 5 and CONTRACTS.has(cparts[0]):
		data["contract"] = {"key": cparts[0], "goal": int(cparts[1]), "progress": int(cparts[2]), "reward": int(cparts[3]), "keys": int(cparts[4])}
	data["daily_best_day"] = int(cfg.get_value("daily", "best_day", -1))
	data["daily_best"] = int(cfg.get_value("daily", "best", 0))
	var q = str(cfg.get_value("settings", "quality", "high"))
	data["quality"] = q if q in ["high", "low"] else "high"
	var owned = cfg.get_value("garage", "owned_colors", ["green"])
	data["owned_colors"] = []
	for c in owned:
		if COLORS.has(c):
			data["owned_colors"].append(c)
	if not data["owned_colors"].has("green"):
		data["owned_colors"].append("green")
	var color = cfg.get_value("garage", "color", "green")
	data["color"] = color if data["owned_colors"].has(color) else "green"
	for key in UPGRADES:
		data["levels"][key] = clampi(int(cfg.get_value("upgrades", key, 0)), 0, MAX_LEVEL)
	# Auta: stary zapis (bez sekcji "cars") dostaje Toro Verde, którym grał
	var legacy = not cfg.has_section("cars")
	var cars = cfg.get_value("cars", "owned", [START_CAR, LEGACY_CAR] if legacy else [START_CAR])
	data["owned_cars"] = []
	for c in cars:
		if CARS.has(c) and not data["owned_cars"].has(c):
			data["owned_cars"].append(c)
	if not data["owned_cars"].has(START_CAR):
		data["owned_cars"].insert(0, START_CAR)
	var car = cfg.get_value("cars", "selected", LEGACY_CAR if legacy else START_CAR)
	data["car"] = car if data["owned_cars"].has(car) else START_CAR
	return data


static func write_save(data: Dictionary, path: String = SAVE_PATH) -> int:
	var cfg = ConfigFile.new()
	cfg.set_value("wallet", "btc", data["btc"])
	cfg.set_value("wallet", "keys", data["keys"])
	var ms = []
	for m in data.get("missions", []):
		ms.append("%s:%d:%d" % [m["key"], m["goal"], m["reward"]])
	cfg.set_value("missions", "list", ms)
	cfg.set_value("wallet", "best_score", data["best_score"])
	cfg.set_value("daily", "day", data.get("daily_day", -1))
	cfg.set_value("daily", "streak", data.get("streak", 0))
	cfg.set_value("settings", "sound", data.get("sound", true))
	var c = data.get("contract", {})
	cfg.set_value("contract", "value", "%s:%d:%d:%d:%d" % [c["key"], c["goal"], c["progress"], c["reward"], c["keys"]] if not c.is_empty() else "")
	cfg.set_value("daily", "best_day", data.get("daily_best_day", -1))
	cfg.set_value("daily", "best", data.get("daily_best", 0))
	cfg.set_value("settings", "quality", data.get("quality", "high"))
	cfg.set_value("garage", "color", data["color"])
	cfg.set_value("garage", "owned_colors", data["owned_colors"])
	for key in data["levels"]:
		cfg.set_value("upgrades", key, data["levels"][key])
	cfg.set_value("cars", "selected", data["car"])
	cfg.set_value("cars", "owned", data["owned_cars"])
	return cfg.save(path)


# ---------- Auta ----------

# Kupuje auto (jeśli trzeba) i od razu je wybiera.
static func choose_car(data: Dictionary, key: String) -> bool:
	if not CARS.has(key):
		return false
	if not data["owned_cars"].has(key):
		var cost = CARS[key]["cost"]
		var keys = car_keys(key)
		if data["btc"] < cost or data["keys"] < keys:
			return false
		data["btc"] -= cost
		data["keys"] -= keys
		data["owned_cars"].append(key)
	data["car"] = key
	return true


# Hipersamochody wymagają też kluczy
# Najtańsze auto, którego gracz jeszcze nie ma (cel do odłożenia), albo {} gdy ma wszystkie.
static func next_car_goal(data: Dictionary) -> Dictionary:
	for key in CAR_ORDER:
		if not data["owned_cars"].has(key):
			var c = CARS[key]
			return {"key": key, "name": c["name"], "cost": c["cost"], "missing": maxi(0, c["cost"] - data["btc"])}
	return {}


static func car_keys(key: String) -> int:
	return CARS[key].get("keys", 0)


static func car_info(data: Dictionary) -> Dictionary:
	return CARS[data["car"]]


# ---------- Sklep ----------

# Koszt następnego poziomu albo -1, gdy już maksymalny.
static func upgrade_cost(data: Dictionary, key: String) -> int:
	var level = data["levels"][key]
	if level >= MAX_LEVEL:
		return -1
	return UPGRADES[key]["costs"][level]


static func buy_upgrade(data: Dictionary, key: String) -> bool:
	var cost = upgrade_cost(data, key)
	if cost < 0 or data["btc"] < cost:
		return false
	data["btc"] -= cost
	data["levels"][key] += 1
	return true


# Kupuje kolor (jeśli trzeba) i od razu go wybiera.
static func choose_color(data: Dictionary, key: String) -> bool:
	if not COLORS.has(key):
		return false
	if not data["owned_colors"].has(key):
		var cost = COLORS[key]["cost"]
		if data["btc"] < cost:
			return false
		data["btc"] -= cost
		data["owned_colors"].append(key)
	data["color"] = key
	return true


# ---------- Efekty w grze ----------

# Silnik (+25% za poziom) razy mnożnik auta
static func coin_multiplier(data: Dictionary) -> float:
	return (1.0 + 0.25 * data["levels"]["engine"]) * car_info(data)["mult"]


static func lane_speed_multiplier(data: Dictionary) -> float:
	return 1.0 + 0.12 * data["levels"]["gearbox"] + car_info(data)["lane"]


static func flight_duration(data: Dictionary, base: float) -> float:
	return base + 3.0 * data["levels"]["turbo"]


static func car_color(data: Dictionary) -> Color:
	return COLORS[data["color"]]["color"]


# Moc silnika do wyświetlania w garażu: moc auta + ulepszenia
static func horsepower(data: Dictionary) -> int:
	return car_info(data)["hp"] + 45 * data["levels"]["engine"]


# Po wypadku: monety z przejazdu trafiają do portfela, aktualizujemy rekord.
# Zwraca ile BTC dopisano.
static func finish_run(data: Dictionary, coins_collected: int, score: int, keys: int = 0) -> int:
	var earned = roundi(coins_collected * coin_multiplier(data))
	data["btc"] += earned
	data["keys"] += keys
	data["best_score"] = maxi(data["best_score"], score)
	return earned


# ---------- Misje: 3 naraz, nagroda w BTC, po wykonaniu losuje się nowa ----------

const MISSIONS = {
	"overtake": {"text": "Wyprzedź %d aut w jednym przejeździe", "goals": [25, 50, 90], "reward": [40, 90, 180]},
	"coins": {"text": "Zbierz %d monet w jednym przejeździe", "goals": [15, 30, 50], "reward": [40, 90, 180]},
	"near": {"text": "Minij %d aut na styk", "goals": [5, 12, 25], "reward": [50, 110, 220]},
	"escape": {"text": "Ucieknij policji %d raz(y)", "goals": [1, 2, 3], "reward": [80, 160, 300]},
	"score": {"text": "Zdobądź %d punktów", "goals": [1500, 4000, 8000], "reward": [50, 120, 250]},
	"keys": {"text": "Zbierz %d klucz(e)", "goals": [1, 2, 4], "reward": [60, 130, 260]},
}


static func new_mission(rng: RandomNumberGenerator, exclude: Array) -> Dictionary:
	var keys = []
	for k in MISSIONS:
		if not exclude.has(k):
			keys.append(k)
	var key = keys[rng.randi_range(0, keys.size() - 1)]
	var tier = rng.randi_range(0, 2)
	return {"key": key, "goal": MISSIONS[key]["goals"][tier], "reward": MISSIONS[key]["reward"][tier]}


static func mission_text(m: Dictionary) -> String:
	return MISSIONS[m["key"]]["text"] % m["goal"]


static func ensure_missions(data: Dictionary, rng: RandomNumberGenerator):
	if not data.has("missions"):
		data["missions"] = []
	while data["missions"].size() < 3:
		var used = []
		for m in data["missions"]:
			used.append(m["key"])
		data["missions"].append(new_mission(rng, used))


# stats: {overtake, coins, near, escape, score, keys} z jednego przejazdu.
# Zwraca listę wykonanych misji (już wypłaconych i zastąpionych nowymi).
static func complete_missions(data: Dictionary, stats: Dictionary, rng: RandomNumberGenerator) -> Array:
	ensure_missions(data, rng)
	var done = []
	for i in range(data["missions"].size()):
		var m = data["missions"][i]
		if stats.get(m["key"], 0) >= m["goal"]:
			data["btc"] += m["reward"]
			done.append(m)
	for m in done:
		data["missions"].erase(m)
	ensure_missions(data, rng)
	return done


# ---------- Nagroda dzienna ----------

# Nagrody za kolejne dni z rzędu; 7. dzień daje też klucz, potem cykl od nowa.
const DAILY_REWARDS = [100, 150, 250, 350, 500, 700, 1000]
const DAILY_KEY_DAY = 7


static func today() -> int:
	return int(Time.get_unix_time_from_system() / 86400.0)


# Odbiera nagrodę za dzień `day`. Zwraca {} gdy już odebrana dziś,
# inaczej {"btc", "keys", "streak"}. Przerwa > 1 dzień zeruje serię.
static func claim_daily(data: Dictionary, day: int) -> Dictionary:
	var last = int(data.get("daily_day", -1))
	if day <= last:
		return {}
	var streak = int(data.get("streak", 0))
	streak = streak + 1 if day == last + 1 else 1
	if streak > DAILY_REWARDS.size():
		streak = 1
	var btc = DAILY_REWARDS[streak - 1]
	var keys = 1 if streak == DAILY_KEY_DAY else 0
	data["daily_day"] = day
	data["streak"] = streak
	data["btc"] += btc
	data["keys"] += keys
	return {"btc": btc, "keys": keys, "streak": streak}


# ---------- Ustawienia ----------

# Dźwięk: wycisza główną szynę audio (gra + garaż).
static func apply_sound(data: Dictionary):
	AudioServer.set_bus_mute(0, not data.get("sound", true))


# Grafika niska: mniejsza rozdzielczość 3D (z wygładzaniem FSR), bez cieni i poświaty.
static func apply_quality(data: Dictionary, viewport: Viewport):
	var low = data.get("quality", "high") == "low"
	viewport.scaling_3d_scale = 0.7 if low else 1.0


# ---------- Kontrakty: długie zadania na wiele przejazdów ----------

# stat: która statystyka z przejazdu się liczy; scale: dzielnik do tekstu (metry -> km)
const CONTRACTS = {
	"distance": {"text": "Przejedź łącznie %s km", "stat": "distance", "scale": 1000, "goals": [5, 10, 20], "reward": [600, 1200, 2500], "keys": [0, 1, 1]},
	"overtake": {"text": "Wyprzedź łącznie %s aut", "stat": "overtake", "scale": 1, "goals": [300, 600, 1200], "reward": [500, 1000, 2200], "keys": [0, 0, 1]},
	"escape": {"text": "Ucieknij policji łącznie %s razy", "stat": "escape", "scale": 1, "goals": [3, 6, 10], "reward": [700, 1400, 2600], "keys": [1, 1, 2]},
	"tolls": {"text": "Przejedź przez %s bramek", "stat": "tolls", "scale": 1, "goals": [3, 6, 10], "reward": [500, 1000, 2000], "keys": [0, 1, 1]},
	"near": {"text": "Minij łącznie %s aut na styk", "stat": "near", "scale": 1, "goals": [60, 120, 250], "reward": [600, 1200, 2400], "keys": [0, 1, 1]},
}


static func new_contract(rng: RandomNumberGenerator, exclude: String = "") -> Dictionary:
	var keys = CONTRACTS.keys()
	keys.erase(exclude)
	var key = keys[rng.randi_range(0, keys.size() - 1)]
	var c = CONTRACTS[key]
	var tier = rng.randi_range(0, 2)
	return {"key": key, "goal": c["goals"][tier] * c["scale"], "progress": 0, "reward": c["reward"][tier], "keys": c["keys"][tier]}


static func ensure_contract(data: Dictionary, rng: RandomNumberGenerator):
	if data.get("contract", {}).is_empty():
		data["contract"] = new_contract(rng)


static func contract_text(c: Dictionary) -> String:
	var info = CONTRACTS[c["key"]]
	var sc = info["scale"]
	var goal = str(c["goal"] / sc)
	var prog = ("%.1f" % (c["progress"] / float(sc))) if sc > 1 else str(c["progress"])
	var reward = "₿ %d" % c["reward"] + (" + %d klucz" % c["keys"] if c["keys"] > 0 else "")
	return "%s  (%s/%s)  %s" % [info["text"] % goal, prog, goal, reward]


# Dodaje wynik przejazdu do kontraktu. Gdy wykonany: wypłata i nowy kontrakt; zwraca wykonany (albo {}).
static func update_contract(data: Dictionary, stats: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	ensure_contract(data, rng)
	var c = data["contract"]
	c["progress"] = mini(c["goal"], c["progress"] + int(stats.get(CONTRACTS[c["key"]]["stat"], 0)))
	if c["progress"] < c["goal"]:
		return {}
	data["btc"] += c["reward"]
	data["keys"] += c["keys"]
	data["contract"] = new_contract(rng, c["key"])
	return c


# ---------- Trasa dnia: ten sam układ drogi dla wszystkich przez cały dzień ----------

const DAILY_ROUTE_BONUS = 150 # za pierwszy przejazd trasy dnia
static var daily_run = false   # garaż ustawia przed startem gry


static func daily_seed(day: int) -> int:
	return day * 7919 + 1337


# Zapisuje wynik trasy dnia; zwraca bonus BTC (tylko za pierwszy przejazd danego dnia).
static func finish_daily_route(data: Dictionary, day: int, score: int) -> int:
	var bonus = 0
	if int(data.get("daily_best_day", -1)) != day:
		data["daily_best_day"] = day
		data["daily_best"] = 0
		bonus = DAILY_ROUTE_BONUS
		data["btc"] += bonus
	data["daily_best"] = maxi(int(data["daily_best"]), score)
	return bonus
