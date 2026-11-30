extends Node

## ResolutionManager - mirror of Platformer/scenes/resolution.c.
##
## Like the C engine, the game renders at the real window resolution:
## BASE_HEIGHT=240 is only the unit used to pick an integer window scale.
## There is no low-resolution render target and no viewport stretch.

var ratio: int = Defines.AspectRatio.AR_16_9
var mode: int = Defines.WindowMode.WM_WINDOWED


func _ready() -> void:
	init_resolution()


func init_resolution() -> void:
	apply(ratio, mode)


func ratio_name(aspect: int) -> String:
	return Defines.RATIO_NAMES[aspect]


func mode_name(window_mode: int) -> String:
	return Defines.MODE_NAMES[window_mode]


func base_width(aspect: int) -> int:
	return Defines.BASE_WIDTHS[aspect]


## Actual drawable size. Matches GetScreenWidth/GetScreenHeight in the C build,
## which is what the camera (offset = screen/2) and the UI use.
func get_viewport_size() -> Vector2i:
	# Headless windows report a 64x64 framebuffer. Use the nominal window size
	# instead so camera deadzones/logic bounds keep working under --headless.
	if DisplayServer.get_name() == "headless":
		return Vector2i(1280, 720)
	if is_inside_tree() and get_viewport():
		return Vector2i(get_viewport().get_visible_rect().size)
	return Vector2i(1280, 720)


func get_camera_zoom() -> float:
	return Defines.CAMERA_ZOOM


func apply(aspect: int, window_mode: int) -> void:
	var base_w: int = base_width(aspect)
	ratio = aspect
	mode = window_mode

	# Window manipulation has no meaning in headless mode.
	if DisplayServer.get_name() == "headless":
		return

	var monitor_size := DisplayServer.screen_get_size(
		DisplayServer.window_get_current_screen()
	)
	var monitor_w: int = monitor_size.x
	var monitor_h: int = monitor_size.y
	if monitor_w <= 0 or monitor_h <= 0:
		# Some compositors report a degenerate screen before the window is
		# mapped; fall back to the project's nominal 16:9 size.
		monitor_w = 1280
		monitor_h = 720

	var scale: int = monitor_h / Defines.BASE_HEIGHT
	if scale < 1:
		scale = 1

	var win_w: int = base_w * scale
	var win_h: int = Defines.BASE_HEIGHT * scale

	while scale > 1 and win_w > monitor_w:
		scale -= 1
		win_w = base_w * scale
		win_h = Defines.BASE_HEIGHT * scale

	# Leave any special mode before changing, mirroring the C implementation.
	# Also drop any fixed-size hint first: window managers such as KWin/Mutter
	# enforce min/max size hints, which would silently reject the resize below
	# (leaving the old window size over a newly-sized viewport -> black window).
	var was_fullscreen := (
		DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_RESIZE_DISABLED, false)

	var root := get_tree().root

	match window_mode:
		Defines.WindowMode.WM_WINDOWED:
			# Exiting fullscreen restores the previous size asynchronously, so
			# resize one frame later or our size would be overwritten.
			if was_fullscreen:
				_apply_windowed.call_deferred(win_w, win_h, monitor_w, monitor_h)
			else:
				_apply_windowed(win_w, win_h, monitor_w, monitor_h)
		Defines.WindowMode.WM_BORDERLESS:
			root.size = Vector2i(monitor_w, monitor_h)
			DisplayServer.window_set_position(Vector2i(0, 0))
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
			_verify_window_size.call_deferred(Vector2i(monitor_w, monitor_h))
		Defines.WindowMode.WM_FULLSCREEN:
			root.size = Vector2i(monitor_w, monitor_h)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		_:
			pass


func _apply_windowed(win_w: int, win_h: int, monitor_w: int, monitor_h: int) -> void:
	var root := get_tree().root
	# Assigning the root Window size resizes the OS window AND keeps the
	# viewport in sync, so 1 world unit stays 1 screen pixel (C's model).
	root.size = Vector2i(win_w, win_h)
	DisplayServer.window_set_position(Vector2i(
		(monitor_w - win_w) / 2,
		(monitor_h - win_h) / 2
	))
	# Match the C window (fixed size) only after the resize was applied.
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_RESIZE_DISABLED, true)
	_verify_window_size.call_deferred(Vector2i(win_w, win_h))


## Safety net: if the window manager clamped the requested size, adopt the real
## window size so the viewport and the window cannot disagree (which shows up as
## a black window with all content drawn outside the visible area).
func _verify_window_size(expected: Vector2i) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await get_tree().process_frame
	await get_tree().process_frame
	var actual := DisplayServer.window_get_size()
	var root := get_tree().root
	if (
		actual.x > 0
		and actual.y > 0
		and actual != expected
		and Vector2i(root.size) == expected
	):
		push_warning(
			"Window manager kept %s instead of %s; syncing viewport."
			% [str(actual), str(expected)]
		)
		root.size = actual


func cycle_ratio(direction: int) -> void:
	apply(
		(ratio + direction + Defines.AspectRatio.AR_COUNT)
		% Defines.AspectRatio.AR_COUNT,
		mode
	)


func cycle_mode(direction: int) -> void:
	apply(
		ratio,
		(mode + direction + Defines.WindowMode.WM_COUNT) % Defines.WindowMode.WM_COUNT
	)
