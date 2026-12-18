extends RefCounted
# Miasta, przez które jedzie autostrada. Każdy pełny cykl dzień/noc = nowe miasto,
# a przejście między nimi to etap HIPERPRZESTRZEŃ (lot przez kosmos jednym wolnym pasem).

const TOWNS = [
	{
		"name": "KRYPTO CITY",
		"walls": [Color(0.55, 0.6, 0.68), Color(0.35, 0.4, 0.5), Color(0.62, 0.55, 0.48), Color(0.25, 0.28, 0.34), Color(0.45, 0.5, 0.55)],
		"neons": [Color(1.0, 0.1, 0.6), Color(0.1, 0.9, 1.0), Color(1.0, 0.8, 0.0), Color(0.5, 1.0, 0.2), Color(0.6, 0.3, 1.0)],
		"signs": ["₿ HODL", "LAMBO SOON", "TO THE MOON", "WAGMI", "BUY THE DIP"],
		"height": Vector2(10, 34),
		"types": ["office_a", "office_b", "glass_tower", "residential"],
		"ground": Color(0.32, 0.5, 0.25),
		"trees": "mixed",
		"horizon": Color(0.72, 0.84, 0.96),
		"hills": Color(0.2, 0.3, 0.27),
	},
	{
		"name": "PUSTYNNE EMIRATY",
		"walls": [Color(0.85, 0.75, 0.55), Color(0.92, 0.88, 0.8), Color(0.7, 0.62, 0.45), Color(0.55, 0.65, 0.75)],
		"neons": [Color(1.0, 0.75, 0.2), Color(1.0, 0.9, 0.5), Color(0.2, 0.8, 1.0)],
		"signs": ["GOLD RUSH", "OIL ₿", "SATOSHI TOWER", "DESERT MOON"],
		"height": Vector2(18, 55),
		"types": ["desert_tower", "glass_tower", "office_b"],
		"ground": Color(0.78, 0.66, 0.45),
		"trees": "palm",
		"horizon": Color(0.98, 0.86, 0.66),
		"hills": Color(0.72, 0.58, 0.4),
	},
	{
		"name": "NEO TOKIO",
		"walls": [Color(0.15, 0.16, 0.22), Color(0.25, 0.22, 0.3), Color(0.32, 0.34, 0.4), Color(0.12, 0.12, 0.15)],
		"neons": [Color(1.0, 0.15, 0.55), Color(0.1, 1.0, 0.95), Color(0.75, 0.3, 1.0), Color(1.0, 0.95, 0.2)],
		"signs": ["サトシ", "NEON ₿", "HASH RATE", "ドリフト", "KAWAII COIN"],
		"height": Vector2(14, 40),
		"types": ["neo_tower", "office_a", "residential"],
		"ground": Color(0.25, 0.32, 0.22),
		"trees": "sakura",
		"horizon": Color(0.85, 0.7, 0.9),
		"hills": Color(0.3, 0.25, 0.35),
	},
	{
		"name": "STARE MIASTO",
		"walls": [Color(0.85, 0.55, 0.4), Color(0.9, 0.8, 0.5), Color(0.55, 0.7, 0.6), Color(0.8, 0.45, 0.45), Color(0.65, 0.6, 0.8)],
		"neons": [Color(1.0, 0.85, 0.55), Color(1.0, 0.7, 0.4)],
		"signs": ["KANTOR ₿", "PIEROGI", "BAR MLECZNY", "HODL Z BABCIĄ"],
		"height": Vector2(7, 13),
		"types": ["tenement", "tenement_flat"],
		"ground": Color(0.3, 0.48, 0.24),
		"trees": "round",
		"horizon": Color(0.78, 0.86, 0.95),
		"hills": Color(0.22, 0.34, 0.24),
	},
]


# Które miasto w danej chwili biegu (co pełny cykl dzień/noc kolejne)
static func index_at(time: float, cycle: float) -> int:
	return int(floor(time / cycle)) % TOWNS.size()
