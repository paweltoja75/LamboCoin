extends CharacterBody2D

const JUMP_VELOCITY = -820.0
const GRAVITY = 2400.0

var is_ducking = false

func _physics_process(delta):
	if not is_on_floor():
		var current_gravity = GRAVITY * 2.5 if is_ducking else GRAVITY
		velocity.y += current_gravity * delta

	# Sterowanie: Klawiatura LUB Dotyk (Prawa połowa ekranu = Skok, Lewa = Kucanie)
	var jump_pressed = Input.is_action_just_pressed("ui_up")
	var duck_held = Input.is_action_pressed("ui_down")

	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		var touch_pos = get_viewport().get_mouse_position()
		if touch_pos.x >= 640:
			jump_pressed = true
		else:
			duck_held = true

	if jump_pressed and is_on_floor() and not is_ducking:
		velocity.y = JUMP_VELOCITY

	if duck_held:
		if not is_ducking:
			duck(true)
	elif is_ducking:
		duck(false)

	move_and_slide()

func duck(enable: bool):
	is_ducking = enable
	scale.y = 0.5 if enable else 1.0
