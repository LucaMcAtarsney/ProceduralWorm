extends Node2D

# --- Movement / shape ---
@export var initial_segment_count: int = 15
@export var segment_spacing: float = 10.0
@export var speed: float = 140.0
@export var wiggle_amplitude: float = 0.7
@export var wiggle_frequency: float = 2.0
@export var wrap_margin: float = 50.0

# --- Growth / apples ---
@export var grow_segments_per_apple: int = 6
@export var apple_count: int = 3
@export var apple_size: float = 20.0
@export var apple_margin: float = 60.0

# --- Steering ---
@export var steer_strength: float = 4.0  # how fast it turns toward click

# --- Background ---
@export var background_color: Color = Color(0.0, 0.0, 0.0)  # white

var _positions: Array[Vector2] = []   # body segment positions (0 = head)
var _time: float = 0.0
var _base_direction: float = 0.0
var _target_direction: float = 0.0

var _apple_positions: Array[Vector2] = []

@onready var _line: Line2D = $Line2D

var _click_effects: Array = []  # each: {pos, age, duration}
@export var click_effect_duration: float = 0.4
@export var click_effect_max_radius: float = 80.0

func _ready() -> void:
	randomize()
	_base_direction = randf() * TAU
	_target_direction = _base_direction

	var viewport_size: Vector2 = get_viewport_rect().size
	var start_pos: Vector2 = viewport_size * 0.5

	_positions.clear()
	_positions.resize(initial_segment_count)
	for i in range(initial_segment_count):
		_positions[i] = start_pos

	_spawn_initial_apples()
	_update_line_points()


func _process(delta: float) -> void:
	_time += delta

	_update_head(delta)
	_update_body()
	_check_apple_collisions()

	_update_line_points()
	_update_click_effects(delta)
	queue_redraw()  # so _draw() runs each frame

func _update_click_effects(delta: float) -> void:
	for i in range(_click_effects.size() - 1, -1, -1):
		_click_effects[i].age += delta
		if _click_effects[i].age >= _click_effects[i].duration:
			_click_effects.remove_at(i)

# --- Worm movement ----------------------------------------------------------

func _update_head(delta: float) -> void:
	var head: Vector2 = _positions[0]

	_base_direction = lerp_angle(_base_direction, _target_direction, steer_strength * delta)

	var wiggle: float = sin(_time * wiggle_frequency) * wiggle_amplitude
	var direction: float = _base_direction + wiggle

	var velocity: Vector2 = Vector2(cos(direction), sin(direction)) * speed
	head += velocity * delta

	var rect := get_viewport_rect()
	if head.x < -wrap_margin:
		head.x = rect.size.x + wrap_margin
	elif head.x > rect.size.x + wrap_margin:
		head.x = -wrap_margin

	if head.y < -wrap_margin:
		head.y = rect.size.y + wrap_margin
	elif head.y > rect.size.y + wrap_margin:
		head.y = -wrap_margin

	_positions[0] = head


func _update_body() -> void:
	for i in range(1, _positions.size()):
		var prev: Vector2 = _positions[i - 1]
		var curr: Vector2 = _positions[i]

		var diff: Vector2 = prev - curr
		var dist: float = diff.length()
		if dist == 0.0:
			continue

		var target_dist: float = segment_spacing
		var t: float = (dist - target_dist) / dist
		curr += diff * t

		_positions[i] = curr


func _update_line_points() -> void:
	var pts := PackedVector2Array()
	for p in _positions:
		pts.append(p)
	_line.points = pts


# --- Apples --------------------------------------------------------

func _spawn_initial_apples() -> void:
	_apple_positions.clear()
	for i in range(apple_count):
		_apple_positions.append(_random_apple_position())


func _random_apple_position() -> Vector2:
	var rect := get_viewport_rect()
	var pos := Vector2.ZERO
	while true:
		pos.x = randf_range(apple_margin, rect.size.x - apple_margin)
		pos.y = randf_range(apple_margin, rect.size.y - apple_margin)

		if _positions.is_empty():
			break
		if pos.distance_to(_positions[0]) > 100.0:
			break

	return pos


func _check_apple_collisions() -> void:
	if _positions.is_empty():
		return

	var head: Vector2 = _positions[0]
	var collision_radius := apple_size

	for i in range(_apple_positions.size() - 1, -1, -1):
		var apple_pos: Vector2 = _apple_positions[i]
		if head.distance_to(apple_pos) <= collision_radius:
			_eat_apple(i)


func _eat_apple(index: int) -> void:
	_apple_positions.remove_at(index)
	_apple_positions.append(_random_apple_position())

	if _positions.is_empty():
		return

	var tail: Vector2 = _positions[_positions.size() - 1]
	for i in range(grow_segments_per_apple):
		_positions.append(tail)


# --- Drawing -------------------------------------------

func _draw() -> void:
	var rect := get_viewport_rect()
	draw_rect(Rect2(Vector2.ZERO, rect.size), background_color, true)

 # Click effects: expanding, fading rings
	for effect in _click_effects:
		var age: float = float(effect["age"])
		var duration: float = float(effect["duration"])
		var t: float = age / duration
		t = clampf(t, 0.0, 1.0)

		var radius: float = lerpf(10.0, click_effect_max_radius, t)
		var alpha: float = 1.0 - t

		var c: Color = _line.default_color
		c.a = alpha * 0.6
		draw_circle(effect["pos"], radius, c)
		
	var apple_color := Color(1.0, 0.2, 0.2)
	for pos in _apple_positions:
		var half := apple_size * 0.5
		var top_left := pos - Vector2(half, half)
		var size_vec := Vector2(apple_size, apple_size)
		draw_rect(Rect2(top_left, size_vec), apple_color, true)


# --- Input: left click influences direction --------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _positions.is_empty():
			return

		# Aim toward the mouse click position
		var head: Vector2 = _positions[0]
		var click_pos: Vector2 = event.position
		_target_direction = (click_pos - head).angle()
		
		# Spawn visual click effect
		_click_effects.append({
			"pos": click_pos,
			"age": 0.0,
			"duration": click_effect_duration,
		})
