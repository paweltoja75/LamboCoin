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
# Auto oglądane w salonie (strzałki ◀ ▶). Może być jeszcze niekupione.
var browse_key: String


func _ready():
	data = Progression.load_save(save_path)
	browse_key = data["car"]
	build_showroom()
	build_ui()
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
	add_child(Models.instance(Models.box(Vector3(30, 0.1, 30)), Models.material(Color(0.22, 0.22, 0.26), 0.6, 0.3), Vector3(0, -0.05, 0)))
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
	logo.position = Vector3(0, 3.2, -6.8)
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
	cam.look_at_from_position(Vector3(0, 1.9, 6.6), Vector3(0, 1.1, 0))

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

	var title = label("LAMBO COIN", 72, Color(0.3, 1.0, 0.45))
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.offset_top = 60
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu.add_child(title)

	btc_label = label("", 44, Color(1.0, 0.82, 0.1))
	btc_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	btc_label.offset_top = 160
	btc_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu.add_child(btc_label)

	best_label = label("", 30, Color(0.85, 0.85, 0.9))
	best_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	best_label.offset_top = 220
	best_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu.add_child(best_label)

	stats_label = label("", 28, Color(0.9, 0.9, 0.95))
	stats_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	stats_label.offset_top = -420
	stats_label.offset_bottom = -330
	stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu.add_child(stats_label)

	var buttons = VBoxContainer.new()
	buttons.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	buttons.offset_left = 80
	buttons.offset_right = -80
	buttons.offset_top = -310
	buttons.offset_bottom = -60
	buttons.add_theme_constant_override("separation", 24)
	menu.add_child(buttons)

	# Wybór auta: strzałki po bokach platformy, nazwa i klasa nad przyciskami
	car_name_label = label("", 46, Color.WHITE)
	car_name_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	car_name_label.offset_top = -500
	car_name_label.offset_bottom = -430
	car_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu.add_child(car_name_label)
	for dir in [-1, 1]:
		var arrow = big_button("◀" if dir < 0 else "▶", Color(0.15, 0.15, 0.2, 0.85))
		arrow.name = "PrevCar" if dir < 0 else "NextCar"
		arrow.set_anchors_preset(Control.PRESET_CENTER_LEFT if dir < 0 else Control.PRESET_CENTER_RIGHT)
		arrow.custom_minimum_size = Vector2(100, 130)
		arrow.offset_left = 16 if dir < 0 else -116
		arrow.offset_right = 116 if dir < 0 else -16
		arrow.offset_top = -40
		arrow.offset_bottom = 90
		arrow.pressed.connect(func(): browse(dir))
		menu.add_child(arrow)

	drive_button = big_button("JEDŹ  ▶", Color(0.1, 0.75, 0.25))
	drive_button.name = "DriveButton"
	drive_button.pressed.connect(drive_or_buy)
	buttons.add_child(drive_button)

	var tuning = big_button("TUNING", Color(0.95, 0.55, 0.05))
	tuning.name = "TuningButton"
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
	var idx = Progression.CAR_ORDER.find(browse_key) + 1
	car_name_label.text = "%s   klasa %s" % [info["name"], info["class"]]
	var hp = info["hp"] + data["levels"]["engine"] * 45
	stats_label.text = "Auto %d/%d  •  %d KM  •  BTC x%.2f\n%s   Lot Tesli %d s" % [
		idx, Progression.CAR_ORDER.size(), hp,
		info["mult"] * (1.0 + 0.25 * data["levels"]["engine"]),
		Progression.COLORS[data["color"]]["name"], roundi(Progression.flight_duration(data, 20.0))]
	drive_button.add_theme_font_size_override("font_size", 44)
	if owned:
		drive_button.text = "JEDŹ  ▶"
		drive_button.add_theme_stylebox_override("normal", panel_style(Color(0.1, 0.75, 0.25)))
	elif data["btc"] >= info["cost"]:
		drive_button.text = "KUP  ₿ %d" % info["cost"]
		drive_button.add_theme_stylebox_override("normal", panel_style(Color(0.85, 0.6, 0.05)))
	else:
		drive_button.text = "₿ %d  (brakuje %d)" % [info["cost"], info["cost"] - data["btc"]]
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
