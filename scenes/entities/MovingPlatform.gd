class_name MovingPlatform
extends RefCounted

## Mirror of Platformer/scenes/moving_platform.h/.c.

var rect: Rect2 = Rect2()
var path_start: Vector2 = Vector2.ZERO
var path_end: Vector2 = Vector2.ZERO
var t: float = 0.0
var t_velocity: float = 0.0
var t_direction: int = 1
var speed: float = 0.0
var accel: float = 0.5
var decel: float = 1.0
var sprite_index: int = 9
var delta: Vector2 = Vector2.ZERO

# C stores t/tVelocity as 32-bit floats; round through a PackedFloat32Array so
# long runs keep the same turnarounds as the reference build.
var _f32_buf := PackedFloat32Array([0.0])


func _f32(v: float) -> float:
	_f32_buf[0] = v
	return _f32_buf[0]


func _init(px: float = 0.0, py: float = 0.0) -> void:
	rect = Rect2(px, py, Defines.TILE_SIZE, Defines.TILE_SIZE)
	path_start = Vector2(px, py)
	path_end = Vector2(px, py)
	t = 0.0
	t_velocity = 0.0
	t_direction = 1
	delta = Vector2.ZERO


func compute_tspeed() -> float:
	var dx: float = path_end.x - path_start.x
	var dy: float = path_end.y - path_start.y
	var dist: float = sqrt(dx * dx + dy * dy)
	if dist < 0.001:
		return 0.0
	return (speed * Defines.TILE_SIZE) / dist


func update(dt: float) -> void:
	var t_speed: float = compute_tspeed()
	if t_speed < 0.001:
		return

	delta = Vector2.ZERO

	var t_accel: float = t_speed / accel if accel > 0.0 else t_speed * 1000.0
	var t_decel: float = t_speed / decel if decel > 0.0 else t_speed * 1000.0

	var decel_dist: float = (
		(t_velocity * t_velocity) / (2.0 * t_decel) if t_decel > 0.0 else 0.0
	)

	var dist_to_edge: float = (1.0 - t) if t_direction > 0 else t
	var in_decel_zone: bool = dist_to_edge <= decel_dist and decel_dist > 0.0

	if in_decel_zone:
		t_velocity = _f32(t_velocity - t_decel * dt)
		if t_velocity < 0.0:
			t_velocity = 0.0
	else:
		t_velocity = _f32(t_velocity + t_accel * dt)
		if t_velocity > t_speed:
			t_velocity = t_speed

	t = _f32(t + t_velocity * float(t_direction) * dt)

	if t >= 1.0:
		t = 1.0
		t_direction = -1
		t_velocity = 0.0
	elif t <= 0.0:
		t = 0.0
		t_direction = 1
		t_velocity = 0.0

	delta.x = (path_start.x + (path_end.x - path_start.x) * t) - rect.position.x
	delta.y = (path_start.y + (path_end.y - path_start.y) * t) - rect.position.y

	rect.position.x += delta.x
	rect.position.y += delta.y


static func update_all(platforms: Array[MovingPlatform], dt: float) -> void:
	for platform in platforms:
		platform.update(dt)


func get_delta() -> Vector2:
	return delta
