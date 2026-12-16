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
	"green": {"name": "Zielony Verde Mantis", "color": Color(0.12, 0.85, 0.2), "cost": 0},
	"orange": {"name": "Pomarańczowy Arancio", "color": Color(1.0, 0.45, 0.05), "cost": 150},
	"yellow": {"name": "Żółty Giallo", "color": Color(1.0, 0.82, 0.05), "cost": 150},
	"black": {"name": "Czarny Nero", "color": Color(0.05, 0.05, 0.06), "cost": 200},
	"white": {"name": "Biały Bianco", "color": Color(0.93, 0.93, 0.95), "cost": 200},
	"purple": {"name": "Fioletowy Viola", "color": Color(0.45, 0.12, 0.8), "cost": 250},
	"blue": {"name": "Niebieski Blu", "color": Color(0.1, 0.35, 1.0), "cost": 250},
}
const COLOR_ORDER = ["green", "orange", "yellow", "black", "white", "purple", "blue"]


static func new_save() -> Dictionary:
	return {
		"btc": 0,
		"best_score": 0,
		"color": "green",
		"owned_colors": ["green"],
		"levels": {"engine": 0, "gearbox": 0, "turbo": 0},
	}


static func load_save(path: String = SAVE_PATH) -> Dictionary:
	var data = new_save()
	var cfg = ConfigFile.new()
	if cfg.load(path) != OK:
		return data
	data["btc"] = int(cfg.get_value("wallet", "btc", 0))
	data["best_score"] = int(cfg.get_value("wallet", "best_score", 0))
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
	return data


static func write_save(data: Dictionary, path: String = SAVE_PATH) -> int:
	var cfg = ConfigFile.new()
	cfg.set_value("wallet", "btc", data["btc"])
	cfg.set_value("wallet", "best_score", data["best_score"])
	cfg.set_value("garage", "color", data["color"])
	cfg.set_value("garage", "owned_colors", data["owned_colors"])
	for key in data["levels"]:
		cfg.set_value("upgrades", key, data["levels"][key])
	return cfg.save(path)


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

static func coin_multiplier(data: Dictionary) -> float:
	return 1.0 + 0.25 * data["levels"]["engine"]


static func lane_speed_multiplier(data: Dictionary) -> float:
	return 1.0 + 0.12 * data["levels"]["gearbox"]


static func flight_duration(data: Dictionary, base: float) -> float:
	return base + 3.0 * data["levels"]["turbo"]


static func car_color(data: Dictionary) -> Color:
	return COLORS[data["color"]]["color"]


# Moc silnika do wyświetlania w garażu (Huracan EVO ma 640 KM)
static func horsepower(data: Dictionary) -> int:
	return 640 + 45 * data["levels"]["engine"]


# Po wypadku: monety z przejazdu trafiają do portfela, aktualizujemy rekord.
# Zwraca ile BTC dopisano.
static func finish_run(data: Dictionary, coins_collected: int, score: int) -> int:
	var earned = roundi(coins_collected * coin_multiplier(data))
	data["btc"] += earned
	data["best_score"] = maxi(data["best_score"], score)
	return earned
