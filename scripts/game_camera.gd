class_name GameCamera
extends RefCounted

## Mirror of Platformer/scenes/camera.c.

const CAMERA_LERP: float = 6.0

var target: Vector2 = Vector2.ZERO
var offset: Vector2 = Vector2.ZERO
var rotation: float = 0.0
var zoom: float = Defines.CAMERA_ZOOM


func init(player_center: Vector2, screen_size: Vector2) -> void:
	target = player_center
	offset = screen_size * 0.5
	rotation = 0.0
	zoom = Defines.CAMERA_ZOOM


## C keeps offset = screen/2; re-sync it if the window resolution changed.
func set_screen_size(screen_size: Vector2) -> void:
	offset = screen_size * 0.5


func update(player_center: Vector2, level_width: int, level_height: int, dt: float) -> void:
	var screen_w: float = offset.x * 2.0
	var screen_h: float = offset.y * 2.0
	var deadzone_left: float = screen_w * 0.48
	var deadzone_right: float = screen_w * 0.52
	var deadzone_top: float = screen_h * 0.48
	var deadzone_bottom: float = screen_h * 0.52

	var player_screen_x: float = (player_center.x - target.x) * zoom + offset.x
	var target_x: float = target.x
	if player_screen_x < deadzone_left:
		target_x += (player_screen_x - deadzone_left) / zoom
	if player_screen_x > deadzone_right:
		target_x += (player_screen_x - deadzone_right) / zoom
	target.x += (target_x - target.x) * CAMERA_LERP * dt

	var player_screen_y: float = (player_center.y - target.y) * zoom + offset.y
	var target_y: float = target.y
	if player_screen_y < deadzone_top:
		target_y += (player_screen_y - deadzone_top) / zoom
	if player_screen_y > deadzone_bottom:
		target_y += (player_screen_y - deadzone_bottom) / zoom
	target.y += (target_y - target.y) * CAMERA_LERP * dt

	var half_w: float = offset.x / zoom
	var half_h: float = offset.y / zoom
	if target.x < half_w:
		target.x = half_w
	if target.x > level_width - half_w:
		target.x = level_width - half_w
	if target.y > level_height - half_h:
		target.y = level_height - half_h


func get_viewport() -> Rect2:
	return Rect2(
		target.x - offset.x / zoom,
		target.y - offset.y / zoom,
		offset.x * 2.0 / zoom,
		offset.y * 2.0 / zoom
	)


func get_logic_bounds() -> Rect2:
	var w: float = (offset.x * 2.0 / zoom) * 3.0
	var h: float = (offset.y * 2.0 / zoom) * 3.0
	return Rect2(
		target.x - w / 2.0,
		target.y - h / 2.0,
		w,
		h
	)
