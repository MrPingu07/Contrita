extends Node2D
class_name Game

## Game - data-oriented port of Platformer/scenes/game*.c.
## Owns GameState (arrays), runs the exact axis-separated update pipeline,
## and renders in a single immediate-style _draw pass. No CharacterBody2D,
## no move_and_slide, no per-entity scene instancing.

# Level data (GameState)
var level_width: int = 0
var level_height: int = 0
var tileset: String = ""
var win_condition: String = ""
var kill_count: int = 0

# Resolved per-level sprite atlases (null = fall back to primitives).
var level_texture: Texture2D = null
var enemy_texture: Texture2D = null
var player_texture: Texture2D = null
var bullet_texture: Texture2D = null
var background_textures: Array[Texture2D] = []
var background_bilinear: Array[bool] = []

var player: Player = null
var player_animator := PlayerAnimator.new()
var runners: Array[Runner] = []
var boxes: Array[Box] = []
var platforms: Array[PlatformTile] = []
var bullets: Array[Bullet] = []
var drops: Array[Drop] = []
var alive_snapshot: Array[bool] = []
var exits: Array[ExitTile] = []
var moving_platforms: Array[MovingPlatform] = []
var moving_platform_groups: Array[MovingPlatformGroup] = []
var static_platform_rects: Array[Rect2] = []

var camera: GameCamera = GameCamera.new()

# Pause menu state (game_state.h)
var paused: bool = false
var pause_cursor: int = 0
var exit_to_menu: bool = false
var pause_sub_state: int = Defines.PAUSE_MAIN
var pause_settings_cursor: int = 0
var pause_ratio_cursor: int = 0
var pause_mode_cursor: int = 0

var camera_node: Camera2D = null
var overlay: Control = null
var background_layer = null

var _loaded: bool = false
var _current_level_path: String = ""


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color(0.3137255, 0.3137255, 0.3137255))

	camera_node = get_node_or_null("Camera2D") as Camera2D
	overlay = get_node_or_null("OverlayLayer/Overlay") as Control
	if overlay and overlay.has_method("set_game"):
		overlay.set_game(self)

	background_layer = get_node_or_null("BackgroundLayer/Background")
	if background_layer and background_layer.has_method("set_game"):
		background_layer.set_game(self)

	# Pre-allocate the fixed-size pools, exactly like game_init_world().
	bullets.clear()
	for _i in range(Defines.MAX_BULLETS):
		var bullet := Bullet.new()
		bullet.is_active = false
		bullets.append(bullet)

	drops.clear()
	for _i in range(Defines.MAX_DROPS):
		var drop := Drop.new()
		drop.is_collected = true
		drops.append(drop)

	var start_level: String = GameData.current_level
	if start_level.is_empty():
		start_level = "res://assets/levels/level1.txt"
	load_level(start_level)


func init(data: Dictionary) -> void:
	if data.has("level_file"):
		var level_file: String = str(data["level_file"])
		GameData.current_level = level_file
		if not _loaded or level_file != _current_level_path:
			load_level(level_file)


# ============================================================================
# game_init_world()
# ============================================================================

func load_level(level_path: String) -> void:
	_current_level_path = level_path

	var data := LevelParser.load_level(level_path)
	level_width = data.level_width
	level_height = data.level_height
	tileset = data.tileset
	win_condition = data.win_condition
	_resolve_tilesets(data)
	_resolve_backgrounds(data)

	platforms.assign(data.platforms)
	static_platform_rects.clear()
	static_platform_rects.resize(data.platforms.size())
	for i in range(data.platforms.size()):
		static_platform_rects[i] = data.platforms[i].rect
	boxes.assign(data.boxes)
	runners.assign(data.runners)
	exits.assign(data.exits)
	moving_platforms.assign(data.moving_platforms)
	moving_platform_groups.assign(data.moving_platform_groups)
	player = data.player
	player_animator.reset()

	# Pool reset, mirroring game_init_world().
	for bullet in bullets:
		bullet.is_active = false
	for drop in drops:
		drop.is_collected = true

	kill_count = 0
	alive_snapshot.clear()
	alive_snapshot.resize(runners.size())
	for i in range(runners.size()):
		alive_snapshot[i] = not runners[i].is_dead

	# Pause menu state initialization.
	paused = false
	pause_cursor = 0
	exit_to_menu = false
	pause_sub_state = Defines.PAUSE_MAIN
	pause_settings_cursor = 0
	pause_ratio_cursor = 0
	pause_mode_cursor = 0

	var screen_size := _screen_size()
	camera.init(Vector2(player.x + 20.0, player.y + 20.0), screen_size)
	_apply_camera_to_node()
	if background_layer != null:
		background_layer.queue_redraw()

	GameData.current_level = level_path
	GameData.kill_count = 0
	_loaded = true
	queue_redraw()


func _resolve_tilesets(data: LevelData) -> void:
	var enemy_pack: String = data.enemy_tileset if not data.enemy_tileset.is_empty() else data.tileset
	var player_pack: String = data.player_tileset if not data.player_tileset.is_empty() else data.tileset
	if not GameData.allow_level_player_sprites:
		player_pack = GameData.global_player_tileset
	var bullet_pack: String = data.bullet_tileset if not data.bullet_tileset.is_empty() else data.tileset

	level_texture = Assets.role_texture(data.tileset, "tiles")
	enemy_texture = Assets.role_texture(enemy_pack, "enemies")
	player_texture = Assets.role_texture(player_pack, "player")
	bullet_texture = Assets.role_texture(bullet_pack, "bullets")


func _resolve_backgrounds(data: LevelData) -> void:
	background_textures.clear()
	background_bilinear.clear()
	for i in range(5):
		var spec: String = data.backgrounds[i]
		background_textures.append(Assets.background_texture(spec))
		background_bilinear.append(Assets.background_is_bilinear(spec))


func is_level_loaded() -> bool:
	return _loaded


func _screen_size() -> Vector2:
	var viewport_size := ResolutionManager.get_viewport_size()
	return Vector2(float(viewport_size.x), float(viewport_size.y))


func _apply_camera_to_node() -> void:
	if camera_node:
		camera_node.position = camera.target
		camera_node.zoom = Vector2(camera.zoom, camera.zoom)


# ============================================================================
# game_update_world()
# ============================================================================

func _physics_process(delta: float) -> void:
	if not _loaded:
		return

	if exit_to_menu:
		exit_to_menu = false
		SceneManager.change_scene("res://scenes/Menu.tscn")
		return

	player.prev_frame_x = player.x
	player.prev_frame_y = player.y
	player.prev_world_x = player.x

	# Moving platform rider drag happens before the platforms update.
	if (
		player.ground_platform_index >= platforms.size()
		and player.ground_platform_index != -1
	):
		var mi: int = player.ground_platform_index - platforms.size()
		if mi >= 0 and mi < moving_platforms.size():
			player.x += moving_platforms[mi].delta.x
			player.y += moving_platforms[mi].delta.y
			player.prev_frame_x += moving_platforms[mi].delta.x
			player.prev_frame_y += moving_platforms[mi].delta.y

	MovingPlatform.update_all(moving_platforms, delta)

	if paused:
		return

	var static_platform_rects := _static_platform_rects()
	var platform_rects := _all_platform_rects(static_platform_rects)

	player.handle_input(delta)
	player.integrate_x(level_width, delta)

	var prev_ground_platform_index: int = player.ground_platform_index

	player.was_grounded_last_frame = player.on_ground
	player.on_ground = false
	player.ground_platform_index = -1
	player.apply_gravity(delta)
	player.prev_y = player.y
	player.integrate_y(delta)

	Collision.resolve_environment_collisions(player, static_platform_rects)
	Collision.resolve_moving_platform_collisions(
		player,
		moving_platform_groups,
		moving_platforms,
		platforms.size(),
		prev_ground_platform_index
	)
	Collision.resolve_horizontal_collisions(
		player, platforms, delta, moving_platform_groups, moving_platforms, platforms.size()
	)

	if player.on_ground and Collision.player_is_buried(player, platform_rects):
		player.respawn()
	if player.y > float(level_height):
		player.respawn()

	player.handle_combat(delta, bullets)
	player_animator.update(player, delta)
	Bullet.update_all(bullets, delta)

	Drop.update_all(drops, platform_rects, level_height, delta)
	Drop.collect(drops, player)

	for i in range(runners.size()):
		alive_snapshot[i] = not runners[i].is_dead

	Collision.resolve_bullet_hittable_collisions(runners, bullets)

	var logic_bounds: Rect2 = camera.get_logic_bounds()
	for i in range(runners.size()):
		var runner: Runner = runners[i]
		if not logic_bounds.intersects(runner.rect):
			continue

		runner.prev_frame_x = runner.rect.position.x
		runner.prev_y = runner.rect.position.y

		runner.update(player, delta, float(level_width), platform_rects)

		if alive_snapshot[i] and runner.is_dead:
			kill_count += 1
			Drop.try_spawn(
				drops,
				runner.rect.position.x + runner.rect.size.x / 2.0,
				runner.rect.position.y,
				kill_count
			)
			GameData.kill_count = kill_count

		if runner.rect.position.y > float(level_height):
			runner.is_dead = true

		# Physics pipeline for runner (mirrors player).
		runner.rect.position.x += runner.speed_x * delta
		# Same world borders as the player: hard clamp to [0, level_width].
		if runner.rect.position.x < 0.0:
			runner.rect.position.x = 0.0
			runner.speed_x = 0.0
		if runner.rect.position.x + runner.rect.size.x > float(level_width):
			runner.rect.position.x = float(level_width) - runner.rect.size.x
			runner.speed_x = 0.0
		runner.vy += Defines.GRAVITY * delta
		if runner.vy > Defines.MAX_FALL_SPEED:
			runner.vy = Defines.MAX_FALL_SPEED
		runner.rect.position.y += runner.vy * delta

		runner.on_ground = false

		Collision.resolve_runner_environment_collisions(runner, static_platform_rects)
		Collision.resolve_runner_moving_platform_collisions(
			runner, moving_platforms, platforms.size()
		)
		Collision.resolve_runner_horizontal_collisions(runner, platforms)

		# Boxes (simple vertical only).
		for box in boxes:
			if box.is_broken:
				continue
			var result := Collision.resolve_rect_collision(
				runner.rect, runner.vy, box.rect, runner.on_ground
			)
			runner.rect = result["rect"]
			runner.vy = result["vy"]
			runner.on_ground = result["on_ground"]

	# Exit tiles / win condition.
	for exit_tile in exits:
		var player_rect := Rect2(
			player.x, player.y, Defines.TILE_SIZE, Defines.TILE_SIZE
		)
		if player_rect.intersects(exit_tile.rect):
			var condition_met: bool = true
			if win_condition == "kill_all":
				for runner in runners:
					if not runner.is_dead:
						condition_met = false
						break
			if condition_met and not exit_tile.destination.is_empty():
				var next_level := _resolve_level_path(exit_tile.destination)
				GameData.current_level = next_level
				load_level(next_level)
				return

	camera.set_screen_size(_screen_size())
	camera.update(
		Vector2(player.x + 20.0, player.y + 20.0),
		level_width,
		level_height,
		delta
	)
	_apply_camera_to_node()


func _static_platform_rects() -> Array[Rect2]:
	return static_platform_rects


func _all_platform_rects(static_rects: Array[Rect2]) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	rects.assign(static_rects)
	for mp in moving_platforms:
		rects.append(mp.rect)
	return rects


func _resolve_level_path(name: String) -> String:
	if name.begins_with("res://") or name.begins_with("user://"):
		return name
	return "res://assets/levels/" + name


# ============================================================================
# Pause menu (game_update.c + game_render.c)
# ============================================================================

func _unhandled_input(event: InputEvent) -> void:
	if not _loaded:
		return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return

	var key: int = event.keycode
	if not paused:
		if key == KEY_ESCAPE:
			paused = true
			pause_sub_state = Defines.PAUSE_MAIN
			pause_cursor = 0
			get_viewport().set_input_as_handled()
		return

	var is_enter: bool = key == KEY_ENTER or key == KEY_KP_ENTER

	match pause_sub_state:
		Defines.PAUSE_MAIN:
			if key == KEY_ESCAPE:
				paused = false
				pause_sub_state = Defines.PAUSE_MAIN
				pause_cursor = 0
			elif key == KEY_DOWN:
				pause_cursor = (pause_cursor + 1) % 3
			elif key == KEY_UP:
				pause_cursor = (pause_cursor - 1 + 3) % 3
			elif is_enter:
				if pause_cursor == 0:
					paused = false
					pause_sub_state = Defines.PAUSE_MAIN
					pause_cursor = 0
				elif pause_cursor == 1:
					pause_sub_state = Defines.PAUSE_SETTINGS
					pause_settings_cursor = 0
				elif pause_cursor == 2:
					exit_to_menu = true

		Defines.PAUSE_SETTINGS:
			if key == KEY_DOWN:
				pause_settings_cursor = (pause_settings_cursor + 1) % 2
			elif key == KEY_UP:
				pause_settings_cursor = (pause_settings_cursor - 1 + 2) % 2
			elif key == KEY_ESCAPE:
				pause_sub_state = Defines.PAUSE_MAIN
			elif is_enter:
				if pause_settings_cursor == 0:
					pause_sub_state = Defines.PAUSE_RESOLUTION
					pause_ratio_cursor = 0
					pause_mode_cursor = 0
				else:
					pause_sub_state = Defines.PAUSE_MAIN

		Defines.PAUSE_RESOLUTION:
			if key == KEY_UP:
				pause_ratio_cursor = (
					pause_ratio_cursor - 1 + Defines.AspectRatio.AR_COUNT
				) % Defines.AspectRatio.AR_COUNT
			elif key == KEY_DOWN:
				pause_ratio_cursor = (
					pause_ratio_cursor + 1
				) % Defines.AspectRatio.AR_COUNT
			elif key == KEY_LEFT:
				pause_mode_cursor = (
					pause_mode_cursor - 1 + Defines.WindowMode.WM_COUNT
				) % Defines.WindowMode.WM_COUNT
			elif key == KEY_RIGHT:
				pause_mode_cursor = (
					pause_mode_cursor + 1
				) % Defines.WindowMode.WM_COUNT
			elif is_enter:
				ResolutionManager.apply(pause_ratio_cursor, pause_mode_cursor)
			elif key == KEY_ESCAPE:
				pause_sub_state = Defines.PAUSE_SETTINGS

	get_viewport().set_input_as_handled()


# ============================================================================
# game_render_world() + game_render overlay
# ============================================================================

func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if not _loaded:
		return

	for tile in platforms:
		if not _draw_tile(tile.rect, tile.sprite_index):
			draw_rect(tile.rect, Color.GRAY)

	for mp in moving_platforms:
		if not _draw_tile(mp.rect, mp.sprite_index):
			draw_rect(mp.rect, Color.GREEN)

	for box in boxes:
		if box.is_broken:
			continue
		draw_rect(box.rect, Color(0.6, 0.4, 0.2))
		draw_rect(box.rect, Color(0.35, 0.2, 0.05), false, 2.0)

	Bullet.render_all(self, bullets, bullet_texture)
	Drop.render_all(self, drops)

	var viewport_rect: Rect2 = camera.get_viewport()
	for runner in runners:
		if runner.rect.intersects(viewport_rect):
			_draw_runner(runner)

	for exit_tile in exits:
		var condition_met: bool = true
		if win_condition == "kill_all":
			for runner in runners:
				if not runner.is_dead:
					condition_met = false
					break
		draw_rect(exit_tile.rect, Color.WHITE if condition_met else Color.BLACK)

	_draw_player()


func _draw_player() -> void:
	var is_new_sheet: bool = (
		player_texture != null
		and player_texture.get_width() >= 10 * Defines.TILE_SIZE
		and player_texture.get_height() >= 12 * Defines.TILE_SIZE
	)
	if is_new_sheet:
		var sheet_rect := Rect2(player.x, player.y, Defines.TILE_SIZE, Defines.TILE_SIZE)
		if _draw_atlas_cell(
			player_texture,
			sheet_rect,
			player_animator.frame,
			player_animator.current_row(),
			player.facing < 0
		):
			return

	# Legacy 2-frame sheet (old assets or a pack that has not been expanded).
	var rect: Rect2
	var frame := 0
	if player.is_crouching:
		rect = Rect2(
			player.x - Defines.TILE_SIZE * 0.125,
			player.y + Defines.TILE_SIZE * 0.5,
			Defines.TILE_SIZE * 1.25,
			Defines.TILE_SIZE * 0.5
		)
		frame = 1
	else:
		rect = Rect2(player.x, player.y, Defines.TILE_SIZE, Defines.TILE_SIZE)

	if not _draw_frame(player_texture, rect, frame, 2, player.facing < 0):
		draw_rect(rect, Color.BLUE)


func _draw_runner(runner: Runner) -> void:
	if runner.is_dead:
		return

	var body_color := Color.RED
	var frame := 0
	if runner.detect_timer > 0.0:
		body_color = Color.YELLOW
		frame = 1
	elif runner.player_detected:
		body_color = Color.ORANGE
		frame = 2
	elif runner.has_memory:
		body_color = Color.PURPLE
		frame = 3

	if not _draw_frame(enemy_texture, runner.rect, frame, 4, runner.facing < 0):
		draw_rect(runner.rect, body_color)


func _draw_tile(rect: Rect2, index: int) -> bool:
	if level_texture == null:
		return false
	var idx := clampi(index, 0, LevelCodec.TILE_TOKENS.size() - 1)
	var region := Rect2(
		Vector2(
			float(idx % LevelCodec.TILE_COLUMNS),
			float(idx / LevelCodec.TILE_COLUMNS)
		) * Defines.TILE_SIZE,
		Vector2(Defines.TILE_SIZE, Defines.TILE_SIZE)
	)
	draw_texture_rect_region(level_texture, rect, region)
	return true


func _draw_atlas_cell(
	texture: Texture2D,
	rect: Rect2,
	col: int,
	row: int,
	flip_x: bool = false
) -> bool:
	if texture == null:
		return false
	var cell := Defines.TILE_SIZE
	if col < 0 or row < 0:
		return false
	if float((col + 1) * cell) > texture.get_width():
		return false
	if float((row + 1) * cell) > texture.get_height():
		return false
	var region := Rect2(Vector2(col * cell, row * cell), Vector2(cell, cell))
	if flip_x:
		draw_set_transform(
			Vector2(rect.position.x + rect.size.x, rect.position.y),
			0.0,
			Vector2(-1.0, 1.0)
		)
		draw_texture_rect_region(texture, Rect2(Vector2.ZERO, rect.size), region)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		draw_texture_rect_region(texture, rect, region)
	return true


func _draw_frame(
	texture: Texture2D,
	rect: Rect2,
	index: int,
	columns: int,
	flip_x: bool = false
) -> bool:
	if texture == null:
		return false
	var cell := Defines.TILE_SIZE
	var cols: int = maxi(1, int(texture.get_width() / cell))
	var rows: int = maxi(1, int(texture.get_height() / cell))
	var idx := clampi(index, 0, cols * rows - 1)
	var region := Rect2(
		Vector2(float(idx % cols), float(idx / cols)) * cell,
		Vector2(cell, cell)
	)
	if flip_x:
		draw_set_transform(
			Vector2(rect.position.x + rect.size.x, rect.position.y),
			0.0,
			Vector2(-1.0, 1.0)
		)
		draw_texture_rect_region(texture, Rect2(Vector2.ZERO, rect.size), region)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		draw_texture_rect_region(texture, rect, region)
	return true


func draw_overlay(canvas: Control) -> void:
	if not _loaded:
		return

	var font: Font = ThemeDB.fallback_font
	var screen: Vector2 = canvas.get_viewport_rect().size
	if screen.x <= 0.0 or screen.y <= 0.0:
		screen = _screen_size()

	# C draws the pause canvas first, then the HUD on top of it.
	if paused:
		_draw_pause(canvas, font, screen)

	# C's HUD targets a 720px-tall window; shrink only on smaller windows so
	# the text cannot fall outside the viewport.
	var ui: float = minf(1.0, screen.y / 720.0)

	_draw_text(
		canvas, font, Vector2(20.0, 20.0) * ui,
		"WEAPON: %s" % player.inventory[player.current_slot].name,
		maxi(8, int(round(20.0 * ui))), Color(0.96, 0.96, 0.96)
	)
	_draw_text(
		canvas, font, Vector2(20.0, 450.0) * ui,
		"A/D: Move  W: Jump  SPACE: Fire  Q: Swap",
		maxi(8, int(round(10.0 * ui))), Color.LIGHT_GRAY
	)


## draw_string takes a baseline while Raylib DrawText takes a top-left corner.
func _draw_text(
	canvas: CanvasItem,
	font: Font,
	top_left: Vector2,
	text: String,
	size: int,
	color: Color,
	align: int = HORIZONTAL_ALIGNMENT_LEFT,
	width: float = -1.0
) -> void:
	canvas.draw_string(
		font,
		Vector2(top_left.x, top_left.y + font.get_ascent(size)),
		text,
		align,
		width,
		size,
		color
	)


func _draw_pause(canvas: CanvasItem, font: Font, screen: Vector2) -> void:
	canvas.draw_rect(Rect2(Vector2.ZERO, screen), Color(0.0, 0.0, 0.0, 0.5))

	var canvas_w: float = screen.x * 0.75
	var canvas_h: float = screen.y * 0.75
	var canvas_x: float = (screen.x - canvas_w) / 2.0
	var canvas_y: float = (screen.y - canvas_h) / 2.0
	canvas.draw_rect(Rect2(canvas_x, canvas_y, canvas_w, canvas_h), Color.BLACK)

	match pause_sub_state:
		Defines.PAUSE_MAIN:
			_draw_pause_options(
				canvas, font, ["CONTINUE", "SETTINGS", "MAIN MENU"], pause_cursor,
				canvas_x, canvas_y, canvas_w, canvas_h
			)

		Defines.PAUSE_SETTINGS:
			_draw_pause_options(
				canvas, font, ["RESOLUTION", "RETURN"], pause_settings_cursor,
				canvas_x, canvas_y, canvas_w, canvas_h
			)

		Defines.PAUSE_RESOLUTION:
			var y: float = canvas_y + 60.0
			_draw_text(
				canvas, font, Vector2(canvas_x + 40.0, y),
				"ASPECT RATIO (UP/DOWN):", 20, Color.WHITE
			)
			_draw_text(
				canvas, font, Vector2(canvas_x + 40.0, y + 28.0),
				ResolutionManager.ratio_name(pause_ratio_cursor), 24, Color.WHITE
			)
			y += 70.0
			_draw_text(
				canvas, font, Vector2(canvas_x + 40.0, y),
				"WINDOW MODE (LEFT/RIGHT):", 20, Color.WHITE
			)
			_draw_text(
				canvas, font, Vector2(canvas_x + 40.0, y + 28.0),
				ResolutionManager.mode_name(pause_mode_cursor), 24, Color.WHITE
			)
			_draw_text(
				canvas, font, Vector2(canvas_x, canvas_y + canvas_h - 60.0),
				"RETURN (ESC)", 24, Color.WHITE,
				HORIZONTAL_ALIGNMENT_CENTER, canvas_w
			)


func _draw_pause_options(
	canvas: CanvasItem,
	font: Font,
	options: Array[String],
	cursor: int,
	canvas_x: float,
	canvas_y: float,
	canvas_w: float,
	canvas_h: float
) -> void:
	var item_h: float = 32.0
	var gap: float = 6.0
	var total_h: float = options.size() * item_h + (options.size() - 1) * gap
	var start_y: float = canvas_y + (canvas_h - total_h) / 2.0

	for i in range(options.size()):
		var color: Color = Color.YELLOW if i == cursor else Color.WHITE
		_draw_text(
			canvas, font,
			Vector2(canvas_x, start_y + i * (item_h + gap)),
			options[i], 24, color,
			HORIZONTAL_ALIGNMENT_CENTER, canvas_w
		)
