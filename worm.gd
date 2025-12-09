extends Node2D

# --- Movement / shape ---
@export var initial_segment_count: int = 15
@export var segment_spacing: float = 10.0
@export var speed: float = 140.0
@export var wiggle_amplitude: float = 0.7
@export var wiggle_frequency: float = 2.0

# --- Screen wrap ---
@export var wrap_margin: float = 0.0  # not used in this approach, but kept for tweaking if needed

# --- Growth / apples ---
@export var grow_segments_per_apple: int = 6
@export var apple_count: int = 3
@export var apple_size: float = 30.0
@export var apple_margin: float = 60.0

# --- Steering ---
@export var steer_strength: float = 4.0  # how fast it turns toward click

# --- Background ---
@export var background_color: Color = Color(0.0, 0.0, 0.0)  # white

# --- Click effect ---
@export var click_effect_duration: float = 0.4
@export var click_effect_max_radius: float = 80.0

# Body segment positions (0 = head)
var _positions: Array[Vector2] = []
var _time: float = 0.0
var _base_direction: float = 0.0
var _target_direction: float = 0.0

# Apples and click effects
var _apple_positions: Array[Vector2] = []
var _click_effects: Array[Dictionary] = []  # { "pos": Vector2, "age": float, "duration": float }

@onready var _line: Line2D = $Line2D


func _ready() -> void:
	randomize()
	_base_direction = randf() * TAU
	_target_direction = _base_direction

	var viewport_size: Vector2 = get_viewport_rect().size
	var start_pos: Vector2 = viewport_size * 0.5

	_positions.clear()
	_positions.resize(initial_segment_count)
	var i: int = 0
	while i < initial_segment_count:
		_positions[i] = start_pos
		i += 1

	_spawn_initial_apples()
	_update_line_points()


func _process(delta: float) -> void:
	_time += delta

	_update_head(delta)
	_update_body()
	_wrap_worm()
	_check_apple_collisions()
	_update_click_effects(delta)

	_update_line_points()
	queue_redraw()


# --- Worm movement ----------------------------------------------------------

func _update_head(delta: float) -> void:
	var head: Vector2 = _positions[0]

	# Smoothly turn base direction toward target direction (from mouse clicks)
	_base_direction = lerp_angle(_base_direction, _target_direction, steer_strength * delta)

	# Procedural heading (base direction + sine wiggle)
	var wiggle: float = sin(_time * wiggle_frequency) * wiggle_amplitude
	var direction: float = _base_direction + wiggle

	var velocity: Vector2 = Vector2(cos(direction), sin(direction)) * speed
	head += velocity * delta

	_positions[0] = head


func _update_body() -> void:
	var count: int = _positions.size()
	var i: int = 1
	while i < count:
		var prev: Vector2 = _positions[i - 1]
		var curr: Vector2 = _positions[i]

		var diff: Vector2 = prev - curr
		var dist: float = diff.length()
		if dist != 0.0:
			var target_dist: float = segment_spacing
			var t: float = (dist - target_dist) / dist
			curr += diff * t
			_positions[i] = curr

		i += 1


# --- Seamless wrap: shift entire worm when head crosses edge ----------------

func _wrap_worm() -> void:
	if _positions.is_empty():
		return

	var rect: Rect2 = get_viewport_rect()
	var w: float = rect.size.x
	var h: float = rect.size.y

	var head: Vector2 = _positions[0]
	var offset: Vector2 = Vector2.ZERO

	# Horizontal
	if head.x < 0.0:
		offset.x = w
	elif head.x > w:
		offset.x = -w

	# Vertical
	if head.y < 0.0:
		offset.y = h
	elif head.y > h:
		offset.y = -h

	if offset != Vector2.ZERO:
		var count: int = _positions.size()
		var i: int = 0
		while i < count:
			_positions[i] += offset
			i += 1


# --- Line drawing -----------------------------------------------------------

func _update_line_points() -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	var count: int = _positions.size()
	var i: int = 0
	while i < count:
		pts.append(_positions[i])
		i += 1
	_line.points = pts


# --- Apples / growth --------------------------------------------------------

func _spawn_initial_apples() -> void:
	_apple_positions.clear()
	var i: int = 0
	while i < apple_count:
		_apple_positions.append(_random_apple_position())
		i += 1


func _random_apple_position() -> Vector2:
	var rect: Rect2 = get_viewport_rect()
	var pos: Vector2 = Vector2.ZERO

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
	var collision_radius: float = apple_size * 0.7  # a bit generous

	var i: int = _apple_positions.size() - 1
	while i >= 0:
		var apple_pos: Vector2 = _apple_positions[i]
		if head.distance_to(apple_pos) <= collision_radius:
			_eat_apple(i)
		i -= 1


func _eat_apple(index: int) -> void:
	_apple_positions.remove_at(index)
	_apple_positions.append(_random_apple_position())

	if _positions.is_empty():
		return

	var tail: Vector2 = _positions[_positions.size() - 1]
	var i: int = 0
	while i < grow_segments_per_apple:
		_positions.append(tail)
		i += 1


# --- Click effects ----------------------------------------------------------

func _update_click_effects(delta: float) -> void:
	var i: int = _click_effects.size() - 1
	while i >= 0:
		var effect: Dictionary = _click_effects[i]
		var age: float = float(effect["age"]) + delta
		effect["age"] = age
		_click_effects[i] = effect

		var duration: float = float(effect["duration"])
		if age >= duration:
			_click_effects.remove_at(i)

		i -= 1


# --- Drawing: background, click effects & apples ----------------------------

func _draw() -> void:
	var rect: Rect2 = get_viewport_rect()

	# Background (white)
	draw_rect(Rect2(Vector2.ZERO, rect.size), background_color, true)

	# Click effects: expanding, fading rings
	for effect in _click_effects:
		var d: Dictionary = effect
		var age: float = float(d["age"])
		var duration: float = float(d["duration"])
		if duration <= 0.0:
			continue

		var t: float = age / duration
		if t < 0.0:
			t = 0.0
		elif t > 1.0:
			t = 1.0

		var radius: float = lerp(10.0, click_effect_max_radius, t)
		var alpha: float = 1.0 - t

		var c: Color = _line.default_color
		c.a = alpha * 0.6
		var pos: Vector2 = d["pos"]
		draw_circle(pos, radius, c)

	# Apples as red squares
	var apple_color: Color = Color(1.0, 0.2, 0.2)
	for pos in _apple_positions:
		var half: float = apple_size * 0.5
		var top_left: Vector2 = pos - Vector2(half, half)
		var size_vec: Vector2 = Vector2(apple_size, apple_size)
		draw_rect(Rect2(top_left, size_vec), apple_color, true)


# --- Input: left click influences direction & spawns ripple -----------------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _positions.is_empty():
			return

		var head: Vector2 = _positions[0]
		var click_pos: Vector2 = event.position

		# Aim toward the mouse click position
		_target_direction = (click_pos - head).angle()

		# Spawn visual click effect
		var effect: Dictionary = {
			"pos": click_pos,
			"age": 0.0,
			"duration": click_effect_duration,
		}
		_click_effects.append(effect)
