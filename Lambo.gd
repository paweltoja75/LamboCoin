extends Node3D
# Lambo widziane od tyłu. Zmiana pasa: strzałki / A-D / przesunięcie palcem w bok
# (albo stuknięcie w lewą/prawą połowę ekranu). Skok: strzałka w górę / spacja /
# przesunięcie palcem w górę. Przesunięcie w dół = szybkie lądowanie.
# Power-up zamienia Lambo na ~20 s w latającą Teslę (węzły "Huracan" i "Tesla").

signal flight_ended

const Logic = preload("res://lane_logic.gd")

const JUMP_VELOCITY = 9.5
const GRAVITY = 26.0
const FAST_FALL_GRAVITY = 80.0
const LANE_CHANGE_SPEED = 32.0 # m/s w bok: zmiana pasa trwa ok. 0,1 s
const FLY_CLIMB_SPEED = 7.0
const LANDING_GRACE = 1.0 # sekundy nietykalności po wylądowaniu

var lane = 1
var vertical_velocity = 0.0
var fast_falling = false
var controls_enabled = true
var lane_speed_mult = 1.0 # ulepszenie "Skrzynia biegów"
var flight_duration = Logic.FLIGHT_DURATION # ulepszenie "Turbo Tesli"
var flight_time_left = 0.0
var landing_grace_left = 0.0
var _landing = false

var _touch_start = Vector2.ZERO
var _touching = false
var _swiped = false # w tym dotknięciu gest już zadziałał
const SWIPE_TRIGGER = 40.0 # pikseli - gest działa od razu w trakcie przesuwania


func _ready():
	position = Vector3(Logic.lane_x(lane), 0.0, 0.0)


func is_on_ground() -> bool:
	return position.y <= 0.0 and vertical_velocity <= 0.0 and not is_flying()


# Leci albo jeszcze opada po skończonym locie
func is_flying() -> bool:
	return flight_time_left > 0.0 or _landing


func is_invulnerable() -> bool:
	return is_flying() or landing_grace_left > 0.0


func start_flying(duration: float = -1.0):
	flight_time_left = duration if duration > 0.0 else flight_duration
	_landing = false
	vertical_velocity = 0.0
	fast_falling = false
	_set_model(true)


func change_lane(direction: int):
	if not controls_enabled:
		return
	lane = Logic.clamp_lane(lane + direction)


func jump():
	if controls_enabled and is_on_ground():
		vertical_velocity = JUMP_VELOCITY
		fast_falling = false


func fast_fall():
	if controls_enabled and not is_on_ground() and not is_flying():
		fast_falling = true


func _unhandled_input(event):
	if not controls_enabled:
		return

	if event.is_action_pressed("ui_left") or (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_A):
		change_lane(-1)
	elif event.is_action_pressed("ui_right") or (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_D):
		change_lane(1)
	elif event.is_action_pressed("ui_up") or (event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_SPACE, KEY_W]):
		jump()
	elif event.is_action_pressed("ui_down") or (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_S):
		fast_fall()
	elif event is InputEventScreenTouch:
		if event.pressed:
			_touch_start = event.position
			_touching = true
			_swiped = false
		elif _touching:
			_touching = false
			if not _swiped:
				_swiped = _apply_swipe(event.position - _touch_start, SWIPE_TRIGGER)
			if not _swiped:
				# Krótkie stuknięcie: lewa połowa = pas w lewo, prawa = pas w prawo
				var width = get_viewport().get_visible_rect().size.x
				change_lane(-1 if event.position.x < width * 0.5 else 1)
	elif event is InputEventScreenDrag and _touching and not _swiped:
		# Jak w Subway Surfers: pas zmienia się od razu, bez czekania na puszczenie palca
		_swiped = _apply_swipe(event.position - _touch_start, SWIPE_TRIGGER)


# Zwraca true, jeśli ruch palca był gestem i został wykonany.
func _apply_swipe(delta: Vector2, min_distance: float) -> bool:
	match Logic.swipe_direction(delta, min_distance):
		"left":
			change_lane(-1)
		"right":
			change_lane(1)
		"up":
			jump()
		"down":
			fast_fall()
		_:
			return false
	return true


func _physics_process(delta):
	# Płynny ruch między pasami + lekki przechył w stronę skrętu
	var target_x = Logic.lane_x(lane)
	position.x = move_toward(position.x, target_x, LANE_CHANGE_SPEED * lane_speed_mult * delta)
	rotation.z = lerp(rotation.z, clampf((position.x - target_x) * 0.12, -0.25, 0.25), 10.0 * delta)

	if landing_grace_left > 0.0:
		landing_grace_left = maxf(0.0, landing_grace_left - delta)

	if is_flying():
		_process_flight(delta)
		return

	# Skok i grawitacja
	if not is_on_ground():
		var g = FAST_FALL_GRAVITY if fast_falling else GRAVITY
		vertical_velocity -= g * delta
		position.y += vertical_velocity * delta
		if position.y <= 0.0:
			position.y = 0.0
			vertical_velocity = 0.0
			fast_falling = false


func _process_flight(delta):
	if flight_time_left > 0.0:
		flight_time_left = maxf(0.0, flight_time_left - delta)
		position.y = move_toward(position.y, Logic.FLY_HEIGHT, FLY_CLIMB_SPEED * delta)
		# Miganie przez ostatnie 3 sekundy - zaraz koniec lotu
		var tesla = get_node_or_null("Tesla")
		if tesla:
			tesla.visible = flight_time_left > 3.0 or fmod(flight_time_left, 0.4) > 0.2
		if flight_time_left == 0.0:
			_landing = true
	else:
		position.y = move_toward(position.y, 0.0, FLY_CLIMB_SPEED * 1.3 * delta)
		if position.y == 0.0:
			_landing = false
			landing_grace_left = LANDING_GRACE
			_set_model(false)
			flight_ended.emit()


func _set_model(flying: bool):
	var huracan = get_node_or_null("Huracan")
	var tesla = get_node_or_null("Tesla")
	if huracan:
		huracan.visible = not flying
	if tesla:
		tesla.visible = flying
		# Dym spod kół i biały "hiperdopalacz" z tyłu
		for child in tesla.get_children():
			if child is CPUParticles3D:
				child.emitting = flying
