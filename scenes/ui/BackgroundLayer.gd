extends Control

## Screen-space parallax backgrounds (background1..5 level headers).
## Layer 1 is the farthest (static); 5 is the nearest (moves the most).

const PARALLAX := [0.0, 0.2, 0.4, 0.6, 0.8]
const OVERSCAN := 0.15
const VERTICAL_OVERSCAN := 0.12

var game = null


func set_game(value) -> void:
	game = value
	queue_redraw()


func _process(_delta: float) -> void:
	if game != null:
		queue_redraw()


func _draw() -> void:
	if game == null or not game.is_level_loaded():
		return

	var screen := size
	if screen.x <= 0.0 or screen.y <= 0.0:
		screen = get_viewport_rect().size
	if screen.x <= 0.0 or screen.y <= 0.0:
		return

	var cam = game.camera
	var progress_x: float = _level_progress_x()
	var depth: float = _level_depth()

	for i in range(5):
		if i >= game.background_textures.size():
			break
		var tex: Texture2D = game.background_textures[i]
		if tex == null:
			continue

		# Height fills the screen. Wider art reveals its extra width instead of
		# stretching; 4:3-or-narrower art is stretched to fill.
		var aspect: float = float(tex.get_width()) / float(tex.get_height())
		var scaled_w: float = screen.y * aspect
		var base_w: float = maxf(screen.x, scaled_w) if aspect > 4.0 / 3.0 else screen.x

		var factor: float = PARALLAX[i]
		var h_overscan: float = OVERSCAN * factor
		# Layers 2-5 also move vertically with level depth. Layer 1 stays
		# anchored to the screen's top and bottom.
		var v_overscan: float = VERTICAL_OVERSCAN * factor if i > 0 else 0.0
		var draw_w: float = base_w * (1.0 + h_overscan * 2.0)
		var draw_h: float = screen.y * (1.0 + v_overscan * 2.0)
		var max_x: float = maxf(0.0, (draw_w - screen.x) * 0.5)
		var v_room: float = draw_h - screen.y

		# Map 0%..100% of level travel to the full overscan range. This keeps
		# the parallax moving continuously instead of saturating after a few
		# pixels of camera motion.
		var px: float = lerpf(max_x, -max_x, progress_x)
		# Show the top of the art near the level top and the bottom near the
		# level bottom. Layer 1 has v_room = 0, so it ignores this.
		var py: float = (0.5 - depth) * v_room
		var pos := Vector2(
			(screen.x - draw_w) * 0.5 + px,
			(screen.y - draw_h) * 0.5 + py
		)
		draw_texture_rect(tex, Rect2(pos, Vector2(draw_w, draw_h)), false)


func _level_progress_x() -> float:
	if game == null:
		return 0.5
	var cam = game.camera
	var half_w: float = cam.offset.x / cam.zoom
	var left: float = half_w
	var right: float = float(game.level_width) - half_w
	var span: float = right - left
	if span <= 0.001:
		return 0.5
	return clampf((cam.target.x - left) / span, 0.0, 1.0)


func _level_depth() -> float:
	if game == null:
		return 0.5
	var cam = game.camera
	var half_h: float = cam.offset.y / cam.zoom
	# The camera is only clamped at the bottom of the level; at the top it can
	# follow the player above y=0. Normalize from the level top (0) to the
	# camera's lowest target, which also works for levels shorter than the
	# viewport.
	var top: float = 0.0
	var bottom: float = maxf(float(game.level_height) - half_h, 1.0)
	return clampf((cam.target.y - top) / bottom, 0.0, 1.0)
