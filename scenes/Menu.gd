extends Control

## Menu - keyboard menu mirroring Platformer/scenes/menu.c.
## States: MAIN -> SETTINGS -> RESOLUTION. No Control buttons are used.
## Coordinates and text sizes are the same as the C renderer.

enum MenuState { MENU_MAIN, MENU_SETTINGS, MENU_RESOLUTION }

const MAIN_ITEMS: Array[String] = ["Level Select", "Settings"]
const SETTINGS_ITEMS: Array[String] = [
	"Allow levels to overwrite player sprites",
	"Resolution",
	"Return",
]

var state: int = MenuState.MENU_MAIN
var main_cursor: int = 0
var settings_cursor: int = 0
var ratio_cursor: int = 0
var mode_cursor: int = 0

var _font: Font = ThemeDB.fallback_font
var _ui: float = 1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	state = MenuState.MENU_MAIN
	main_cursor = 0
	settings_cursor = 0
	ratio_cursor = ResolutionManager.ratio
	mode_cursor = ResolutionManager.mode
	set_process(true)
	queue_redraw()


func _process(_delta: float) -> void:
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return

	var key: int = event.keycode
	var is_enter: bool = key == KEY_ENTER or key == KEY_KP_ENTER

	match state:
		MenuState.MENU_MAIN:
			if key == KEY_DOWN:
				main_cursor = (main_cursor + 1) % MAIN_ITEMS.size()
			elif key == KEY_UP:
				main_cursor = (main_cursor - 1 + MAIN_ITEMS.size()) % MAIN_ITEMS.size()
			elif is_enter:
				if main_cursor == 0:
					SceneManager.change_scene("res://scenes/LevelSelect.tscn")
				elif main_cursor == 1:
					state = MenuState.MENU_SETTINGS
					settings_cursor = 0

		MenuState.MENU_SETTINGS:
			if key == KEY_DOWN:
				settings_cursor = (settings_cursor + 1) % SETTINGS_ITEMS.size()
			elif key == KEY_UP:
				settings_cursor = (
					settings_cursor - 1 + SETTINGS_ITEMS.size()
				) % SETTINGS_ITEMS.size()
			elif key == KEY_ESCAPE:
				state = MenuState.MENU_MAIN
			elif is_enter or key == KEY_LEFT or key == KEY_RIGHT or key == KEY_SPACE:
				if settings_cursor == 0:
					GameData.allow_level_player_sprites = (
						not GameData.allow_level_player_sprites
					)
					GameData.save_settings()
				elif settings_cursor == 1 and is_enter:
					state = MenuState.MENU_RESOLUTION
				elif settings_cursor == 2 and is_enter:
					state = MenuState.MENU_MAIN

		MenuState.MENU_RESOLUTION:
			if key == KEY_UP:
				ratio_cursor = (
					ratio_cursor - 1 + Defines.AspectRatio.AR_COUNT
				) % Defines.AspectRatio.AR_COUNT
			elif key == KEY_DOWN:
				ratio_cursor = (
					ratio_cursor + 1
				) % Defines.AspectRatio.AR_COUNT
			elif key == KEY_LEFT:
				mode_cursor = (
					mode_cursor - 1 + Defines.WindowMode.WM_COUNT
				) % Defines.WindowMode.WM_COUNT
			elif key == KEY_RIGHT:
				mode_cursor = (
					mode_cursor + 1
				) % Defines.WindowMode.WM_COUNT
			elif is_enter:
				ResolutionManager.apply(ratio_cursor, mode_cursor)
			elif key == KEY_ESCAPE:
				state = MenuState.MENU_SETTINGS

	get_viewport().set_input_as_handled()


func _draw() -> void:
	var screen := get_viewport_rect().size
	# C's layout targets a 720px-tall window. Shrink it only if the window is
	# smaller so the text can never end up entirely outside the viewport.
	_ui = minf(1.0, screen.y / 720.0)
	draw_rect(Rect2(Vector2.ZERO, screen), Color.BLACK)

	match state:
		MenuState.MENU_MAIN:
			_draw_menu("PROTOTYPE", MAIN_ITEMS, main_cursor, 260.0, screen)
		MenuState.MENU_SETTINGS:
			_draw_settings(screen)
		MenuState.MENU_RESOLUTION:
			_draw_resolution(screen)


func _text(
	top_left: Vector2,
	text: String,
	size: int,
	color: Color,
	align: int = HORIZONTAL_ALIGNMENT_LEFT,
	width: float = -1.0
) -> void:
	draw_string(
		_font,
		Vector2(top_left.x, top_left.y + _font.get_ascent(size)),
		text,
		align,
		width,
		size,
		color
	)


func _centered(text: String, y: float, size: int, color: Color, screen: Vector2) -> void:
	var w: float = _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	_text(Vector2(screen.x * 0.5 - w * 0.5, y), text, size, color)


func _s(v: float) -> float:
	return v * _ui


func _fs(v: int) -> int:
	return maxi(8, int(round(v * _ui)))


func _draw_menu(
	title: String,
	items: Array[String],
	cursor: int,
	start_y: float,
	screen: Vector2
) -> void:
	_centered(title, _s(start_y), _fs(30), Color(0.96, 0.96, 0.96), screen)

	for i in range(items.size()):
		var color: Color = Color.YELLOW if i == cursor else Color.GRAY
		var prefix: String = "> " if i == cursor else "  "
		_centered(
			prefix + items[i],
			_s(start_y + 60.0 + i * 36.0), _fs(20), color, screen
		)


func _draw_settings(screen: Vector2) -> void:
	_centered("SETTINGS", _s(260.0), _fs(30), Color(0.96, 0.96, 0.96), screen)

	for i in range(SETTINGS_ITEMS.size()):
		var label: String = SETTINGS_ITEMS[i]
		if i == 0:
			label += ": " + ("ON" if GameData.allow_level_player_sprites else "OFF")
		var color: Color = Color.YELLOW if i == settings_cursor else Color.GRAY
		var prefix: String = "> " if i == settings_cursor else "  "
		_centered(
			prefix + label,
			_s(320.0 + i * 36.0), _fs(20), color, screen
		)

	_centered(
		"LEFT/RIGHT or ENTER: toggle   ESC: back",
		_s(620.0), _fs(14), Color.DARK_GRAY, screen
	)


func _draw_resolution(screen: Vector2) -> void:
	_centered("RESOLUTION", _s(100.0), _fs(30), Color(0.96, 0.96, 0.96), screen)
	_centered("ASPECT RATIO  (UP/DOWN)", _s(160.0), _fs(14), Color.DARK_GRAY, screen)

	for i in range(Defines.AspectRatio.AR_COUNT):
		var selected: bool = i == ratio_cursor
		var color: Color = Color.YELLOW if selected else Color.GRAY
		var mark: String = " *" if i == ResolutionManager.ratio else ""
		var prefix: String = "> " if selected else "  "
		_centered(
			prefix + Defines.RATIO_NAMES[i] + mark,
			_s(184.0 + i * 32.0), _fs(20), color, screen
		)

	var wm_y: float = 184.0 + Defines.AspectRatio.AR_COUNT * 32.0 + 24.0
	_centered("WINDOW MODE  (LEFT/RIGHT)", _s(wm_y), _fs(14), Color.DARK_GRAY, screen)

	for i in range(Defines.WindowMode.WM_COUNT):
		var selected: bool = i == mode_cursor
		var color: Color = Color.YELLOW if selected else Color.GRAY
		var mark: String = " *" if i == ResolutionManager.mode else ""
		var prefix: String = "> " if selected else "  "
		_centered(
			prefix + Defines.MODE_NAMES[i] + mark,
			_s(wm_y + 24.0 + i * 32.0), _fs(20), color, screen
		)

	_centered("ENTER: apply   ESC: back", _s(620.0), _fs(14), Color.DARK_GRAY, screen)
