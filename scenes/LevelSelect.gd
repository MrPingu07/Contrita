extends Control

## LevelSelect - paginated level list mirroring Platformer/scenes/level_select.c.

const LEVELS_PER_PAGE: int = 8
const LEVELS_DIR: String = "res://assets/levels/"

var level_names: Array[String] = []
var cursor: int = 0
var page: int = 0

var _font: Font = ThemeDB.fallback_font
var _ui: float = 1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	cursor = 0
	page = 0
	levels_load()
	set_process(true)
	queue_redraw()


func _process(_delta: float) -> void:
	queue_redraw()


func levels_load() -> void:
	level_names.clear()
	var dir := DirAccess.open(LEVELS_DIR)
	if dir == null:
		return

	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		if not dir.current_is_dir() and file_name.ends_with(".txt"):
			level_names.append(file_name)
		file_name = dir.get_next()
	dir.list_dir_end()

	level_names.sort()


func page_count() -> int:
	if level_names.is_empty():
		return 1
	return (level_names.size() + LEVELS_PER_PAGE - 1) / LEVELS_PER_PAGE


func selected_index() -> int:
	return page * LEVELS_PER_PAGE + cursor


func items_on_page() -> int:
	var start: int = page * LEVELS_PER_PAGE
	var remaining: int = level_names.size() - start
	return remaining if remaining < LEVELS_PER_PAGE else LEVELS_PER_PAGE


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return

	var key: int = event.keycode
	var is_enter: bool = key == KEY_ENTER or key == KEY_KP_ENTER
	var on_page: int = items_on_page()

	if key == KEY_UP and on_page > 0:
		cursor = (cursor - 1 + on_page) % on_page

	if key == KEY_DOWN and on_page > 0:
		cursor = (cursor + 1) % on_page

	if key == KEY_RIGHT and page < page_count() - 1:
		page += 1
		cursor = 0

	if key == KEY_LEFT and page > 0:
		page -= 1
		cursor = 0

	if is_enter and not level_names.is_empty():
		var chosen: String = level_names[selected_index()]
		var path: String = LEVELS_DIR + chosen
		GameData.current_level = path
		SceneManager.change_scene("res://scenes/Game.tscn", {"level_file": path})
		get_viewport().set_input_as_handled()
		return

	if key == KEY_ESCAPE:
		SceneManager.change_scene("res://scenes/Menu.tscn")
		get_viewport().set_input_as_handled()
		return

	get_viewport().set_input_as_handled()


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


func _draw() -> void:
	var screen := get_viewport_rect().size
	_ui = minf(1.0, screen.y / 720.0)
	draw_rect(Rect2(Vector2.ZERO, screen), Color.BLACK)

	_centered("SELECT LEVEL", _s(80.0), _fs(30), Color(0.96, 0.96, 0.96), screen)

	if level_names.is_empty():
		_centered("No levels found in assets/levels/", _s(260.0), _fs(18), Color.GRAY, screen)
	else:
		var start: int = page * LEVELS_PER_PAGE
		var on_page: int = items_on_page()

		for i in range(on_page):
			var selected: bool = i == cursor
			var color: Color = Color.YELLOW if selected else Color.GRAY
			var prefix: String = "> " if selected else "  "
			_centered(
				prefix + level_names[start + i],
				_s(160.0 + i * 36.0), _fs(20), color, screen
			)

		_centered(
			"< Page %d / %d >" % [page + 1, page_count()],
			_s(160.0 + LEVELS_PER_PAGE * 36.0 + 12.0), _fs(16), Color.DARK_GRAY, screen
		)

	_centered(
		"UP/DOWN: navigate   LEFT/RIGHT: page   ENTER: load   ESC: back",
		_s(660.0), _fs(12), Color.DARK_GRAY, screen
	)


func _s(v: float) -> float:
	return v * _ui


func _fs(v: int) -> int:
	return maxi(8, int(round(v * _ui)))
