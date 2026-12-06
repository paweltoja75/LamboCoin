extends Node2D

var score = 0
var game_speed = 520.0
var is_game_over = false
var lambo: CharacterBody2D
var score_label: Label
var game_over_label: Label
var coin_sound: AudioStreamPlayer

func _ready():
	setup_environment()
	setup_lambo()
	setup_ui()

func setup_environment():
	# Tło nocnego miasta crypto
	var bg = ColorRect.new()
	bg.color = Color(0.08, 0.09, 0.14)
	bg.size = Vector2(1280, 720)
	add_child(bg)

	# Droga (podłoga fizyczna)
	var floor_body = StaticBody2D.new()
	floor_body.position = Vector2(640, 650)
	var col = CollisionShape2D.new()
	var shape = RectangleShape2D.new()
	shape.size = Vector2(1400, 140)
	col.shape = shape
	floor_body.add_child(col)

	var road_visual = ColorRect.new()
	road_visual.color = Color(0.18, 0.2, 0.25)
	road_visual.size = Vector2(1400, 140)
	road_visual.position = Vector2(-700, -70)
	floor_body.add_child(road_visual)
	add_child(floor_body)

	# Timer generujący monety i przeszkody
	var timer = Timer.new()
	timer.wait_time = 1.25
	timer.autostart = true
	timer.timeout.connect(_on_spawn_timer)
	add_child(timer)

	# Dźwięk monety (jeśli wrzucisz plik coin.wav do folderu)
	coin_sound = AudioStreamPlayer.new()
	if ResourceLoader.exists("res://coin.wav"):
		coin_sound.stream = load("res://coin.wav")
	add_child(coin_sound)

func setup_lambo():
	lambo = CharacterBody2D.new()
	lambo.name = "Lambo"
	lambo.position = Vector2(220, 540)
	lambo.set_script(load("res://Lambo.gd"))

	var col = CollisionShape2D.new()
	var shape = RectangleShape2D.new()
	shape.size = Vector2(110, 44)
	col.shape = shape
	lambo.add_child(col)

	# Wygląd Lambo (zielony bolid z kabiną)
	var body_rect = ColorRect.new()
	body_rect.color = Color(0.1, 0.85, 0.25)
	body_rect.size = Vector2(110, 28)
	body_rect.position = Vector2(-55, -6)
	lambo.add_child(body_rect)

	var cabin_rect = ColorRect.new()
	cabin_rect.color = Color(0.05, 0.65, 0.18)
	cabin_rect.size = Vector2(55, 18)
	cabin_rect.position = Vector2(-25, -22)
	lambo.add_child(cabin_rect)

	add_child(lambo)

func setup_ui():
	score_label = Label.new()
	score_label.text = "BTC SCORE: 0"
	score_label.position = Vector2(40, 30)
	score_label.add_theme_font_size_override("font_size", 36)
	add_child(score_label)

	game_over_label = Label.new()
	game_over_label.text = "REKT! Wypadek na wykresie!\nKliknij / Dotknij, aby zagrać ponownie"
	game_over_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	game_over_label.position = Vector2(340, 260)
	game_over_label.add_theme_font_size_override("font_size", 34)
	game_over_label.visible = false
	add_child(game_over_label)

func _process(delta):
	if is_game_over:
		if Input.is_action_just_pressed("ui_accept") or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			get_tree().reload_current_scene()
		return

	# Stopniowe przyspieszanie gry
	game_speed += 8.0 * delta

	for child in get_children():
		if child.is_in_group("moving"):
			child.position.x -= game_speed * delta
			if child.position.x < -100:
				child.queue_free()

func _on_spawn_timer():
	if is_game_over:
		return

	var roll = randi() % 3
	if roll == 0:
		spawn_coin(540) # Bitcoin na poziomie drogi
	elif roll == 1:
		spawn_coin(410) # Bitcoin w powietrzu (do złapania w skoku)
		spawn_obstacle(545, 50) # Dolna przeszkoda (czerwona świeca - przeskocz!)
	else:
		spawn_obstacle(485, 45) # Górna bariera (FUD - kucnij pod nią!)

func spawn_coin(y_pos: float):
	var coin = Area2D.new()
	coin.position = Vector2(1350, y_pos)
	coin.add_to_group("moving")

	var col = CollisionShape2D.new()
	var shape = CircleShape2D.new()
	shape.radius = 18
	col.shape = shape
	coin.add_child(col)

	var visual = ColorRect.new()
	visual.color = Color(1.0, 0.82, 0.0) # Złoty Bitcoin
	visual.size = Vector2(32, 32)
	visual.position = Vector2(-16, -16)
	coin.add_child(visual)

	coin.body_entered.connect(func(body):
		if body.name == "Lambo" and not is_game_over:
			score += 10
			score_label.text = "BTC SCORE: " + str(score)
			if coin_sound.stream:
				coin_sound.play()
			coin.queue_free()
	)
	add_child(coin)

func spawn_obstacle(y_pos: float, height: float):
	var obs = Area2D.new()
	obs.position = Vector2(1350, y_pos)
	obs.add_to_group("moving")

	var col = CollisionShape2D.new()
	var shape = RectangleShape2D.new()
	shape.size = Vector2(36, height)
	col.shape = shape
	obs.add_child(col)

	var visual = ColorRect.new()
	visual.color = Color(0.95, 0.15, 0.2) # Czerwona świeca krachu
	visual.size = Vector2(36, height)
	visual.position = Vector2(-18, -height / 2.0)
	obs.add_child(visual)

	obs.body_entered.connect(func(body):
		if body.name == "Lambo" and not is_game_over:
			is_game_over = true
			game_over_label.visible = true
	)
	add_child(obs)
