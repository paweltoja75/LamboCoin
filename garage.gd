extends Node3D
# Garaż - tu zaczyna się gra. Auto kręci się na obrotowej platformie,
# przycisk "JEDŹ" przenosi na autostradę, "TUNING" otwiera sklep.

const Models = preload("res://models.gd")
const Progression = preload("res://progression.gd")
const CarModels = preload("res://car_models.gd")
const GAME_SCENE = "res://main.tscn"

var save_path = Progression.SAVE_PATH
var data: Dictionary
var car: Node3D
var turntable: Node3D

var btc_label: Label
var best_label: Label
var stats_label: Label
var menu: Control
var shop: Control
var shop_list: VBoxContainer
var shop_btc_label: Label
var drive_button: Button
var car_name_label: Label
var keys_label: Label
var missions_label: Label
var sound_btn: Button
var quality_btn: Button
var daily_btn: Button
var class_badge: Label
var status_label: Label
var stat_bars: Dictionary
const CLASS_COLORS = {"D": Color(0.7, 0.7, 0.72), "C": Color(0.35, 0.8, 1.0), "B": Color(0.7, 0.45, 1.0), "S": Color(1.0, 0.75, 0.15), "S+": Color(1.0, 0.3, 0.35)}
# Auto oglądane w salonie (strzałki ◀ ▶). Może być jeszcze niekupione.
var browse_key: String


func _ready():
	data = Progression.load_save(save_path)
	Progression.apply_sound(data)
	Progression.apply_quality(data, get_viewport())
	browse_key = data["car"]
	# Odbicia w lakierze w salonie: ciemny sufit, jasne pasy światła, czarna podłoga
	CarModels.set_environment(Color(0.3, 0.32, 0.38), Color(1.0, 1.0, 1.0), Color(0.02, 0.02, 0.03))
	build_showroom()
	# Muzyka w salonie
	if ResourceLoader.exists("res://assets/sounds/music.wav"):
		var st = load("res://assets/sounds/music.wav").duplicate() as AudioStreamWAV
		st.loop_mode = AudioStreamWAV.LOOP_FORWARD
		st.loop_end = st.data.size() / 2
		var player = AudioStreamPlayer.new()
		player.stream = st
		player.volume_db = -14.0
		add_child(player)
		player.play()
	build_ui()
	refresh()
	# Nagroda dzienna tylko dla prawdziwego zapisu (testy mają własny plik)
	if save_path == Progression.SAVE_PATH:
		var r = Progression.claim_daily(data, Progression.today())
		if not r.is_empty():
			Progression.write_save(data, save_path)
			show_daily(r)
			refresh()


# ---------- Salon 3D ----------

func build_showroom():
	var env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.07, 0.07, 0.1)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.5, 0.6)
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we = WorldEnvironment.new()
	we.environment = env
	add_child(we)

	# Podłoga, ściana z neonowymi pasami i logo
	add_child(Models.instance(Models.box(Vector3(30, 0.1, 30)), Models.material(Color(0.1, 0.1, 0.12), 0.7, 0.12), Vector3(0, -0.05, 0)))
	add_child(Models.instance(Models.box(Vector3(30, 12, 0.2)), Models.material(Color(0.06, 0.06, 0.08), 0.2, 0.7), Vector3(0, 6, -7)))
	for i in range(5):
		var x = -8.0 + i * 4.0
		add_child(Models.instance(Models.box(Vector3(0.12, 8, 0.05)), Models.material(Color(0.2, 1.0, 0.4), 0.0, 0.5, 2.5), Vector3(x, 4.5, -6.85)))
	var logo = Label3D.new()
	logo.text = "₿ LAMBO GARAGE"
	logo.font_size = 140
	logo.pixel_size = 0.007
	logo.outline_size = 20
	logo.modulate = Color(1.0, 0.8, 0.1)
	logo.position = Vector3(0, 4.3, -6.8)
	logo.visible = false # logo jest w górnym pasku, tu zasłaniałoby misje
	add_child(logo)

	# Obrotowa platforma ze świecącą krawędzią
	turntable = Node3D.new()
	add_child(turntable)
	turntable.add_child(Models.instance(Models.cylinder(3.0, 0.15, 40), Models.material(Color(0.15, 0.15, 0.17), 0.9, 0.2), Vector3(0, 0.075, 0)))
	turntable.add_child(Models.instance(Models.cylinder(3.05, 0.05, 40), Models.material(Color(0.2, 1.0, 0.4), 0.0, 0.5, 3.0), Vector3(0, 0.02, 0)))

	# Światła: główny reflektor z góry i dwa boczne
	var key = SpotLight3D.new()
	key.position = Vector3(0, 7, 3)
	key.rotation_degrees = Vector3(-65, 0, 0)
	key.spot_range = 15
	key.spot_angle = 35
	key.light_energy = 6.0
	add_child(key)
	for side in [-1, 1]:
		var fill = OmniLight3D.new()
		fill.position = Vector3(side * 4.5, 2.5, 2.0)
		fill.omni_range = 9
		fill.light_energy = 1.5
		fill.light_color = Color(0.6, 0.8, 1.0) if side < 0 else Color(1.0, 0.7, 0.5)
		add_child(fill)

	var cam = Camera3D.new()
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.fov = 48
	add_child(cam)
	cam.look_at_from_position(Vector3(0, 2.6, 7.4), Vector3(0, -0.6, 0))

	spawn_car()


func spawn_car():
	if car:
		car.queue_free()
	if CarModels.exists(browse_key):
		car = CarModels.make(browse_key, Progression.car_color(data))
	else:
		car = Models.huracan(Progression.car_color(data))
	car.position.y = 0.15
	turntable.add_child(car)


func _process(delta):
	turntable.rotation.y += delta * 0.4


# ---------- Interfejs ----------

func build_ui():
	var ui = CanvasLayer.new()
	add_child(ui)
	var root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(root)

	# --- Menu główne ---
	menu = Control.new()
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(menu)

	# Górny pasek: logo, portfel BTC i klucze, rekord
	var top = PanelContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 20
	top.offset_right = -20
	top.offset_top = 24
	top.add_theme_stylebox_override("panel", panel_style(Color(0.02, 0.03, 0.05, 0.72), 2, Color(0.2, 1.0, 0.45, 0.6)))
	menu.add_child(top)
	var top_row = HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 16)
	top.add_child(top_row)
	var title = label("LAMBO\nCOIN", 40, Color(0.3, 1.0, 0.45))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(title)
	var wallet = VBoxContainer.new()
	top_row.add_child(wallet)
	btc_label = label("", 40, Color(1.0, 0.82, 0.1))
	btc_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	wallet.add_child(btc_label)
	keys_label = label("", 26, Color(0.55, 0.95, 1.0))
	keys_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	wallet.add_child(keys_label)
	best_label = label("", 24, Color(0.75, 0.75, 0.8))
	best_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	wallet.add_child(best_label)

	# Misje pod górnym paskiem
	missions_label = label("", 22, Color(0.9, 0.9, 0.95))
	missions_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	missions_label.offset_left = 30
	missions_label.offset_right = -30
	missions_label.offset_top = 200
	missions_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	menu.add_child(missions_label)

	# Ustawienia: dźwięk i jakość grafiki (małe przełączniki pod misjami)
	var toggles = HBoxContainer.new()
	toggles.set_anchors_preset(Control.PRESET_TOP_WIDE)
	toggles.offset_left = 100
	toggles.offset_right = -100
	toggles.offset_top = 372
	toggles.alignment = BoxContainer.ALIGNMENT_CENTER
	toggles.add_theme_constant_override("separation", 10)
	menu.add_child(toggles)
	sound_btn = small_toggle("SoundToggle", toggle_sound)
	toggles.add_child(sound_btn)
	quality_btn = small_toggle("QualityToggle", toggle_quality)
	toggles.add_child(quality_btn)
	daily_btn = small_toggle("DailyRoute", start_daily_route)
	daily_btn.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	toggles.add_child(daily_btn)

	# Karta auta: klasa, nazwa, paski parametrów, pozycja na liście
	var card = PanelContainer.new()
	card.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	card.offset_left = 20
	card.offset_right = -20
	card.offset_top = -575
	card.offset_bottom = -295
	card.add_theme_stylebox_override("panel", panel_style(Color(0.02, 0.03, 0.05, 0.78), 2, Color(1, 1, 1, 0.15)))
	menu.add_child(card)
	var card_box = VBoxContainer.new()
	card_box.add_theme_constant_override("separation", 8)
	card.add_child(card_box)
	var name_row = HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 14)
	card_box.add_child(name_row)
	class_badge = label("", 30, Color.BLACK)
	class_badge.custom_minimum_size = Vector2(76, 56)
	class_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	class_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	class_badge.add_theme_constant_override("outline_size", 0)
	var badge_panel = PanelContainer.new()
	badge_panel.name = "ClassBadge"
	badge_panel.add_child(class_badge)
	name_row.add_child(badge_panel)
	car_name_label = label("", 44, Color.WHITE)
	car_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(car_name_label)
	status_label = label("", 24, Color(0.6, 1.0, 0.6))
	name_row.add_child(status_label)
	stat_bars = {}
	for stat in [["hp", "MOC"], ["mult", "MNOŻNIK ₿"], ["lane", "ZWROTNOŚĆ"]]:
		var row = HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card_box.add_child(row)
		var l = label(stat[1], 22, Color(0.75, 0.75, 0.8))
		l.custom_minimum_size.x = 170
		row.add_child(l)
		var bar = ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 18)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.max_value = 1.0
		var bg = StyleBoxFlat.new()
		bg.bg_color = Color(1, 1, 1, 0.1)
		bg.set_corner_radius_all(9)
		var fill = StyleBoxFlat.new()
		fill.bg_color = Color(0.25, 1.0, 0.45)
		fill.set_corner_radius_all(9)
		bar.add_theme_stylebox_override("background", bg)
		bar.add_theme_stylebox_override("fill", fill)
		row.add_child(bar)
		var v = label("", 22, Color.WHITE)
		v.custom_minimum_size.x = 120
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(v)
		stat_bars[stat[0]] = [bar, v]
	stats_label = label("", 22, Color(0.7, 0.7, 0.75))
	stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card_box.add_child(stats_label)

	var buttons = VBoxContainer.new()
	buttons.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	buttons.offset_left = 40
	buttons.offset_right = -40
	buttons.offset_top = -280
	buttons.offset_bottom = -40
	buttons.add_theme_constant_override("separation", 18)
	menu.add_child(buttons)

	# Strzałki wyboru auta po bokach platformy
	for dir in [-1, 1]:
		var arrow = big_button("‹" if dir < 0 else "›", Color(0.05, 0.06, 0.08, 0.6))
		arrow.name = "PrevCar" if dir < 0 else "NextCar"
		arrow.add_theme_font_size_override("font_size", 80)
		arrow.set_anchors_preset(Control.PRESET_CENTER_LEFT if dir < 0 else Control.PRESET_CENTER_RIGHT)
		arrow.offset_left = 10 if dir < 0 else -100
		arrow.offset_right = 100 if dir < 0 else -10
		arrow.offset_top = -330
		arrow.offset_bottom = -190
		arrow.pressed.connect(func(): browse(dir))
		menu.add_child(arrow)

	drive_button = big_button("JEDŹ  ▶", Color(0.1, 0.75, 0.25))
	drive_button.name = "DriveButton"
	drive_button.custom_minimum_size.y = 120
	drive_button.pressed.connect(drive_or_buy)
	buttons.add_child(drive_button)

	var tuning = big_button("TUNING I LAKIER", Color(0.18, 0.19, 0.24))
	tuning.name = "TuningButton"
	tuning.custom_minimum_size.y = 90
	tuning.add_theme_font_size_override("font_size", 34)
	tuning.pressed.connect(open_shop)
	buttons.add_child(tuning)

	# --- Sklep z tuningiem ---
	shop = PanelContainer.new()
	shop.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	shop.offset_top = -760
	shop.add_theme_stylebox_override("panel", panel_style(Color(0.05, 0.05, 0.08, 0.93)))
	shop.visible = false
	root.add_child(shop)

	var shop_box = VBoxContainer.new()
	shop_box.add_theme_constant_override("separation", 14)
	shop.add_child(shop_box)

	var header = HBoxContainer.new()
	shop_box.add_child(header)
	var shop_title = label("TUNING", 44, Color(0.95, 0.6, 0.1))
	shop_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(shop_title)
	shop_btc_label = label("", 36, Color(1.0, 0.82, 0.1))
	header.add_child(shop_btc_label)

	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	shop_box.add_child(scroll)
	shop_list = VBoxContainer.new()
	shop_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shop_list.add_theme_constant_override("separation", 12)
	scroll.add_child(shop_list)

	var back = big_button("WRÓĆ", Color(0.3, 0.3, 0.36))
	back.name = "BackButton"
	back.custom_minimum_size.y = 90
	back.pressed.connect(close_shop)
	shop_box.add_child(back)


func refresh():
	btc_label.text = "₿ %d BTC" % data["btc"]
	best_label.text = "Rekord: %d" % data["best_score"]
	var info = Progression.CARS[browse_key]
	var owned = data["owned_cars"].has(browse_key)
	var idx = Progression.CAR_ORDER.find(browse_key)
	keys_label.text = "KLUCZE: %d" % data["keys"]
	var mrng = RandomNumberGenerator.new()
	Progression.ensure_missions(data, mrng)
	var lines = "MISJE:"
	for m in data["missions"]:
		lines += "\n• %s  (₿ %d)" % [Progression.mission_text(m), m["reward"]]
	Progression.ensure_contract(data, mrng)
	lines += "\nKONTRAKT: " + Progression.contract_text(data["contract"])
	missions_label.text = lines
	sound_btn.text = "DŹWIĘK: " + ("WŁ" if data["sound"] else "WYŁ")
	quality_btn.text = "GRAFIKA: " + ("WYS." if data["quality"] == "high" else "NISKA")
	var today_best = data["daily_best"] if data["daily_best_day"] == Progression.today() else 0
	daily_btn.text = "TRASA DNIA" + ("  %d" % today_best if today_best > 0 else "  +₿%d" % Progression.DAILY_ROUTE_BONUS)
	car_name_label.text = info["name"]
	class_badge.text = info["class"]
	class_badge.get_parent().add_theme_stylebox_override("panel", panel_style(CLASS_COLORS[info["class"]], 0))
	var need_keys = Progression.car_keys(browse_key)
	status_label.text = ("✓ TWOJE" if data["car"] == browse_key else "KUPIONE") if owned else ("+ %d KLUCZE" % need_keys if need_keys > 0 else "")
	var hp = info["hp"] + data["levels"]["engine"] * 45
	var mult = info["mult"] * (1.0 + 0.25 * data["levels"]["engine"])
	stat_bars["hp"][0].value = hp / 1700.0
	stat_bars["hp"][1].text = "%d KM" % hp
	stat_bars["mult"][0].value = info["mult"] / 2.6
	stat_bars["mult"][1].text = "x%.2f" % mult
	stat_bars["lane"][0].value = (1.0 + info["lane"] + 0.12 * data["levels"]["gearbox"]) / 1.8
	stat_bars["lane"][1].text = "+%d%%" % roundi((info["lane"] + 0.12 * data["levels"]["gearbox"]) * 100)
	var dots = ""
	for i in range(Progression.CAR_ORDER.size()):
		dots += "●" if i == idx else "○"
	stats_label.text = "%s\n%s  •  Lot Tesli %d s" % [dots, Progression.COLORS[data["color"]]["name"], roundi(Progression.flight_duration(data, 20.0))]
	drive_button.add_theme_font_size_override("font_size", 44)
	if owned:
		drive_button.text = "JEDŹ  ▶"
		drive_button.add_theme_stylebox_override("normal", panel_style(Color(0.1, 0.75, 0.25)))
	elif data["btc"] >= info["cost"] and data["keys"] >= need_keys:
		drive_button.text = "KUP  ₿ %d" % info["cost"]
		drive_button.add_theme_stylebox_override("normal", panel_style(Color(0.85, 0.6, 0.05)))
	else:
		drive_button.text = "₿ %d  (brakuje %d)" % [info["cost"], maxi(0, info["cost"] - data["btc"])] if data["btc"] < info["cost"] else "BRAKUJE KLUCZY (%d/%d)" % [data["keys"], need_keys]
		drive_button.add_theme_font_size_override("font_size", 34)
		drive_button.add_theme_stylebox_override("normal", panel_style(Color(0.3, 0.3, 0.34)))
	shop_btc_label.text = "₿ %d" % data["btc"]
	if shop.visible:
		build_shop_list()


func build_shop_list():
	for child in shop_list.get_children():
		child.queue_free()

	shop_list.add_child(label("Lakier", 32, Color(0.8, 0.8, 0.85)))
	var grid = GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	shop_list.add_child(grid)
	for key in Progression.COLOR_ORDER:
		var info = Progression.COLORS[key]
		var owned = data["owned_colors"].has(key)
		var b = Button.new()
		b.custom_minimum_size = Vector2(150, 110)
		b.add_theme_font_size_override("font_size", 24)
		var selected = data["color"] == key
		b.text = "✓" if selected else ("" if owned else "₿ %d" % info["cost"])
		var col = info["color"]
		var frame = Color.WHITE if selected else Color(0.4, 0.4, 0.45)
		b.add_theme_stylebox_override("normal", panel_style(col, 6 if selected else 2, frame))
		b.add_theme_stylebox_override("hover", panel_style(col.lightened(0.15), 6 if selected else 2, frame))
		b.add_theme_stylebox_override("pressed", panel_style(col.darkened(0.2), 6))
		b.add_theme_color_override("font_color", Color.BLACK if col.get_luminance() > 0.5 else Color.WHITE)
		b.pressed.connect(func(): buy_color(key))
		grid.add_child(b)

	shop_list.add_child(label("Ulepszenia", 32, Color(0.8, 0.8, 0.85)))
	for key in Progression.UPGRADES:
		var info = Progression.UPGRADES[key]
		var row = HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		shop_list.add_child(row)
		var text_box = VBoxContainer.new()
		text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text_box)
		var level = data["levels"][key]
		text_box.add_child(label("%s  %s" % [info["name"], "■".repeat(level) + "□".repeat(Progression.MAX_LEVEL - level)], 28, Color.WHITE))
		var desc = label(info["desc"], 20, Color(0.7, 0.7, 0.75))
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.custom_minimum_size.x = 380
		text_box.add_child(desc)
		var cost = Progression.upgrade_cost(data, key)
		var buy = big_button("MAX" if cost < 0 else "₿ %d" % cost, Color(0.1, 0.6, 0.25) if cost >= 0 and data["btc"] >= cost else Color(0.3, 0.3, 0.34))
		buy.name = "Buy_" + key
		buy.custom_minimum_size = Vector2(170, 90)
		buy.add_theme_font_size_override("font_size", 28)
		buy.disabled = cost < 0
		buy.pressed.connect(func(): buy_upgrade(key))
		row.add_child(buy)


# ---------- Akcje ----------

func start_game():
	get_tree().change_scene_to_file(GAME_SCENE)


# Trasa dnia: ten sam układ drogi przez cały dzień, autem wybranym w garażu
func start_daily_route():
	Progression.daily_run = true
	start_game()


# Strzałki: przegląd całej drabinki aut, także tych jeszcze niekupionych
func browse(dir: int):
	var i = Progression.CAR_ORDER.find(browse_key)
	browse_key = Progression.CAR_ORDER[posmod(i + dir, Progression.CAR_ORDER.size())]
	spawn_car()
	refresh()


# Główny przycisk: kupione auto -> wybierz i jedź, niekupione -> kup (jeśli stać)
func drive_or_buy() -> bool:
	if data["owned_cars"].has(browse_key):
		Progression.choose_car(data, browse_key)
		Progression.write_save(data, save_path)
		start_game()
		return true
	return buy_car(browse_key)


func buy_car(key: String) -> bool:
	var ok = Progression.choose_car(data, key)
	if ok:
		Progression.write_save(data, save_path)
	refresh()
	return ok


func open_shop():
	shop.visible = true
	menu.visible = false
	refresh()


func close_shop():
	shop.visible = false
	menu.visible = true
	refresh()


func buy_color(key: String) -> bool:
	var ok = Progression.choose_color(data, key)
	if ok:
		Progression.write_save(data, save_path)
		spawn_car()
	refresh()
	return ok


func buy_upgrade(key: String) -> bool:
	var ok = Progression.buy_upgrade(data, key)
	if ok:
		Progression.write_save(data, save_path)
	refresh()
	return ok


# ---------- Wygląd ----------

func label(text: String, size: int, color: Color) -> Label:
	var l = Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 8)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func big_button(text: String, color: Color) -> Button:
	var b = Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 110)
	b.add_theme_font_size_override("font_size", 44)
	b.add_theme_stylebox_override("normal", panel_style(color))
	b.add_theme_stylebox_override("hover", panel_style(color.lightened(0.1)))
	b.add_theme_stylebox_override("pressed", panel_style(color.darkened(0.25)))
	b.add_theme_stylebox_override("disabled", panel_style(color.darkened(0.4)))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return b


func panel_style(color: Color, border: int = 0, border_color: Color = Color.WHITE) -> StyleBoxFlat:
	var s = StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(22)
	s.content_margin_left = 24
	s.content_margin_right = 24
	s.content_margin_top = 16
	s.content_margin_bottom = 16
	if border > 0:
		s.set_border_width_all(border)
		s.border_color = border_color
	return s


# Okienko nagrody dziennej: 7 kafelków dni, bieżący podświetlony.
func show_daily(r: Dictionary):
	var dim = ColorRect.new()
	dim.name = "DailyPopup"
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu.get_parent().add_child(dim)
	var panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", panel_style(Color(0.08, 0.09, 0.13, 0.97), 3, Color(1.0, 0.75, 0.15)))
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -330
	panel.offset_right = 330
	panel.offset_top = -260
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	dim.add_child(panel)
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	panel.add_child(box)
	var title = label("NAGRODA DZIENNA", 40, Color(1.0, 0.8, 0.2))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var sub = label("Dzień %d z rzędu" % r["streak"], 24, Color(0.85, 0.85, 0.9))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	var row = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	for i in range(Progression.DAILY_REWARDS.size()):
		var day = i + 1
		var tile = PanelContainer.new()
		var col = Color(1.0, 0.7, 0.1) if day == r["streak"] else (Color(0.2, 0.45, 0.25) if day < r["streak"] else Color(0.18, 0.18, 0.24))
		tile.add_theme_stylebox_override("panel", panel_style(col, 0))
		tile.custom_minimum_size = Vector2(76, 100)
		var t = label("D%d\n%d%s" % [day, Progression.DAILY_REWARDS[i], "\n+KLUCZ" if day == Progression.DAILY_KEY_DAY else ""], 18,
			Color(0.05, 0.05, 0.05) if day == r["streak"] else Color.WHITE)
		t.add_theme_constant_override("outline_size", 0)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		tile.add_child(t)
		row.add_child(tile)
	var got = "+ ₿ %d BTC" % r["btc"] + ("   + 1 KLUCZ" if r["keys"] > 0 else "")
	var g = label(got, 34, Color.WHITE)
	g.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(g)
	var ok = big_button("ODBIERZ", Color(0.2, 0.62, 0.12))
	ok.name = "DailyClaim"
	ok.custom_minimum_size.y = 90
	ok.pressed.connect(dim.queue_free)
	box.add_child(ok)


func small_toggle(node_name: String, callback: Callable) -> Button:
	var b = Button.new()
	b.name = node_name
	b.custom_minimum_size = Vector2(0, 56)
	b.add_theme_font_size_override("font_size", 17)
	b.add_theme_stylebox_override("normal", panel_style(Color(0.14, 0.15, 0.2, 0.9), 1, Color(0.4, 0.4, 0.5)))
	b.add_theme_stylebox_override("hover", panel_style(Color(0.2, 0.21, 0.27, 0.9), 1, Color(0.5, 0.5, 0.6)))
	b.add_theme_stylebox_override("pressed", panel_style(Color(0.1, 0.1, 0.14, 0.9), 1, Color(0.4, 0.4, 0.5)))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(callback)
	return b


func toggle_sound():
	data["sound"] = not data["sound"]
	Progression.apply_sound(data)
	Progression.write_save(data, save_path)
	refresh()


func toggle_quality():
	data["quality"] = "low" if data["quality"] == "high" else "high"
	Progression.apply_quality(data, get_viewport())
	Progression.write_save(data, save_path)
	refresh()
