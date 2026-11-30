class_name LevelCodec
extends RefCounted

## LevelCodec - canonical text encoding/decoding for the .txt level format.
##
## The .txt format is the end-user editable/distribution format. Parsing lives
## here so the runtime loader and the level authoring tools share one
## implementation.

## 70 tiles: five materials, each with nine directional variants (numpad
## order 7 8 9 / 4 5 6 / 1 2 3), one isolated tile, and four corners
## (top-left, top-right, bottom-left, bottom-right).
const TILE_COLUMNS := 14
const TILE_ROWS := 5
const TILE_TOKENS := [
	"7", "8", "9", "4", "5", "6", "1", "2", "3", "=", "T", "U", "V", "W",
	"a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "X", "Y", "Z", "0",
	"k", "l", "m", "n", "o", "p", "q", "r", "s", "t", "+", "-", "*", "/",
	"u", "v", "w", "x", "y", "z", "A", "C", "D", "F", "(", ")", "[", "]",
	"G", "H", "I", "J", "K", "L", "N", "O", "Q", "S", "{", "}", "<", ">",
]

static var _token_map: Dictionary = {}

const ENTITY_TOKENS := ["P", "R", "B", "E", "M"]
const KNOWN_HEADER_PREFIXES := [
	"tileset", "level", "win", "music",
	"enemy_tileset", "enemies", "player_tileset", "player",
	"bullet_tileset", "bullets", "exit:", "moving:",
]


static func token_to_index(token: String) -> int:
	if _token_map.is_empty():
		for i in range(TILE_TOKENS.size()):
			_token_map[TILE_TOKENS[i]] = i
	return int(_token_map.get(token, -1))


static func token_for_index(index: int) -> String:
	if index >= 0 and index < TILE_TOKENS.size():
		return str(TILE_TOKENS[index])
	return "."


static func parse(path: String) -> LevelData:
	var data := LevelData.new()
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("Failed to open level file: %s" % path)
		data.player = Player.new(0.0, 0.0)
		return data

	var raw_lines: Array[String] = []
	while not file.eof_reached():
		raw_lines.append(file.get_line().replace("\r", ""))
	file.close()

	# Remove the artificial final empty line caused by a trailing newline.
	if not raw_lines.is_empty() and raw_lines[-1].is_empty():
		raw_lines.pop_back()

	var grid_start := -1
	for i in range(raw_lines.size()):
		if raw_lines[i].begins_with("---"):
			grid_start = i + 1
			break
	if grid_start < 0:
		grid_start = raw_lines.size()

	var header_lines: Array[String] = []
	for i in range(mini(grid_start - 1, raw_lines.size())):
		header_lines.append(raw_lines[i])

	var grid_lines: Array[String] = []
	for i in range(grid_start, raw_lines.size()):
		if not raw_lines[i].is_empty():
			grid_lines.append(raw_lines[i])

	var grid := _measure(grid_lines)
	var cols: int = int(grid["cols"])
	var rows: int = int(grid["rows"])
	data.level_width = cols * int(Defines.TILE_SIZE)
	data.level_height = rows * int(Defines.TILE_SIZE)

	var moving_headers: Dictionary = {}
	var exit_headers: Dictionary = {}
	var player_spawned := false

	for line in header_lines:
		var eq_pos := line.find("=")
		if eq_pos == -1:
			continue

		var key := line.substr(0, eq_pos)
		var value := line.substr(eq_pos + 1)

		if key == "tileset" or key == "level":
			data.tileset = value
		elif key == "win":
			data.win_condition = value
		elif key == "music":
			data.music = value
		elif key == "enemy_tileset" or key == "enemies":
			data.enemy_tileset = value
		elif key == "player_tileset" or key == "player":
			data.player_tileset = value
		elif key == "bullet_tileset" or key == "bullets":
			data.bullet_tileset = value
		elif key.begins_with("background"):
			var suffix := key.substr(10)
			if suffix.is_valid_int():
				var bg_index := int(suffix)
				if bg_index >= 1 and bg_index <= 5:
					data.backgrounds[bg_index - 1] = value
				else:
					data.extra_headers[key] = value
			else:
				data.extra_headers[key] = value
		elif key.begins_with("exit:"):
			var idx := int(key.substr(5))
			if idx >= 0 and idx < Defines.MAX_EXITS:
				exit_headers[idx] = value
		elif key.begins_with("moving:"):
			var idx := int(key.substr(7))
			if idx >= 0 and idx < Defines.MAX_MOVING_PLATFORMS:
				var parts := value.split(",")
				if parts.size() >= 6:
					moving_headers[idx] = {
						"dx": float(parts[0]),
						"dy": float(parts[1]),
						"speed": float(parts[2]),
						"accel": float(parts[3]),
						"decel": float(parts[4]),
						"sprite_index": int(parts[5]),
					}
		elif not _is_known_header(key):
			data.extra_headers[key] = value

	for row in range(grid_lines.size()):
		var line := grid_lines[row]
		var col := 0
		var i := 0
		while i < line.length() and col < cols:
			var ch := line[i]
			var pos_x := float(col) * Defines.TILE_SIZE
			var pos_y := float(row) * Defines.TILE_SIZE
			var sprite_index := -1

			match ch:
				"P":
					data.player = Player.new(pos_x, pos_y)
					player_spawned = true
				"B":
					if data.box_count < Defines.MAX_BOXES:
						data.boxes.append(Box.new(pos_x, pos_y))
						data.box_count += 1
				"R":
					if data.runner_count < Defines.MAX_RUNNERS:
						data.runners.append(Runner.new(pos_x, pos_y, Defines.RUNNER_SPEED))
						data.runner_count += 1
				"E":
					if data.exit_count < Defines.MAX_EXITS:
						var exit_tile := ExitTile.new(
							pos_x, pos_y, str(exit_headers.get(data.exit_count, ""))
						)
						data.exits.append(exit_tile)
						data.exit_count += 1
				"M":
					if data.moving_platform_count < Defines.MAX_MOVING_PLATFORMS:
						var mp := MovingPlatform.new(pos_x, pos_y)
						var header: Dictionary = moving_headers.get(
							data.moving_platform_count, {}
						)
						if not header.is_empty():
							mp.path_end = Vector2(
								float(header["dx"]) * Defines.TILE_SIZE,
								float(header["dy"]) * Defines.TILE_SIZE
							)
							mp.speed = float(header["speed"])
							mp.accel = float(header["accel"])
							mp.decel = float(header["decel"])
							mp.sprite_index = int(header["sprite_index"])
						data.moving_platforms.append(mp)
						data.moving_platform_count += 1
				_:
					var tile_index := token_to_index(ch)
					if tile_index >= 0:
						sprite_index = tile_index

			if sprite_index >= 0 and data.platform_count < Defines.MAX_PLATFORMS:
				data.platforms.append(PlatformTile.new(pos_x, pos_y, sprite_index))
				data.platform_count += 1

			i += 1
			col += 1

	if not player_spawned:
		data.player = Player.new(0.0, 0.0)

	# Resolve moving platform paths (spawn position + header offset).
	for mp in data.moving_platforms:
		mp.path_start = mp.rect.position
		var no_path: bool = mp.path_end.x == 0.0 and mp.path_end.y == 0.0
		if no_path:
			mp.path_end = mp.path_start
			mp.speed = 0.0
			mp.sprite_index = 9
		else:
			mp.path_end.x += mp.rect.position.x
			mp.path_end.y += mp.rect.position.y

	# Merge contiguous same-motion tiles into collision surfaces once, at load.
	_finalize(data)
	return data


static func finalize_data(data: LevelData) -> void:
	_finalize(data)


static func _finalize(data: LevelData) -> void:
	data.moving_platform_groups.assign(MovingPlatformGroup.build(data.moving_platforms))
	_compute_wall_faces(data)


static func encode(data: LevelData) -> String:
	var cols := int(data.level_width / Defines.TILE_SIZE)
	var rows := int(data.level_height / Defines.TILE_SIZE)
	if cols <= 0 or rows <= 0:
		var extents := _grid_extents(data)
		cols = maxi(cols, int(extents.x))
		rows = maxi(rows, int(extents.y))

	var grid: Array[PackedStringArray] = []
	for _row in range(rows):
		var line := PackedStringArray()
		line.resize(cols)
		for col in range(cols):
			line[col] = "."
		grid.append(line)

	# Tiles first, so an entity on the same cell wins with a clear error later.
	for tile in data.platforms:
		var cell := _cell_of(tile.rect.position)
		if not _in_grid(cell, cols, rows):
			push_error("Tile outside encoded grid at %s" % cell)
			continue
		var token: String = token_for_index(tile.sprite_index)
		_place(grid, cell, token, "tile")

	if data.player != null:
		_place(grid, _cell_of(Vector2(data.player.x, data.player.y)), "P", "player")
	for box in data.boxes:
		_place(grid, _cell_of(box.rect.position), "B", "box")
	for runner in data.runners:
		_place(grid, _cell_of(runner.rect.position), "R", "runner")
	for exit_tile in data.exits:
		_place(grid, _cell_of(exit_tile.rect.position), "E", "exit")
	for mp in data.moving_platforms:
		_place(grid, _cell_of(mp.rect.position), "M", "moving platform")

	var out := PackedStringArray()
	if not data.tileset.is_empty():
		out.append("tileset=%s" % data.tileset)
	if not data.win_condition.is_empty():
		out.append("win=%s" % data.win_condition)
	if not data.music.is_empty():
		out.append("music=%s" % data.music)
	if not data.enemy_tileset.is_empty():
		out.append("enemy_tileset=%s" % data.enemy_tileset)
	if not data.player_tileset.is_empty():
		out.append("player_tileset=%s" % data.player_tileset)
	if not data.bullet_tileset.is_empty():
		out.append("bullet_tileset=%s" % data.bullet_tileset)
	for i in range(5):
		if not data.backgrounds[i].is_empty():
			out.append("background%d=%s" % [i + 1, data.backgrounds[i]])

	var extra_keys: Array = data.extra_headers.keys()
	extra_keys.sort()
	for key in extra_keys:
		out.append("%s=%s" % [key, data.extra_headers[key]])

	for i in range(data.exits.size()):
		if not data.exits[i].destination.is_empty():
			out.append("exit:%d=%s" % [i, data.exits[i].destination])

	var ordered_mp := _moving_platforms_in_token_order(data.moving_platforms)
	for i in range(ordered_mp.size()):
		var mp: MovingPlatform = ordered_mp[i]
		var dx := int(round((mp.path_end.x - mp.rect.position.x) / Defines.TILE_SIZE))
		var dy := int(round((mp.path_end.y - mp.rect.position.y) / Defines.TILE_SIZE))
		out.append("moving:%d=%s,%s,%s,%s,%s,%d" % [
			i, _num(dx), _num(dy), _num(mp.speed), _num(mp.accel),
			_num(mp.decel), mp.sprite_index,
		])

	out.append("---")
	for row in range(rows):
		out.append("".join(grid[row]))

	return "\n".join(out) + "\n"


static func write_file(data: LevelData, path: String) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(encode(data))
	file.close()
	return OK


static func _measure(lines: Array[String]) -> Dictionary:
	var max_cols := 0
	var rows := 0
	for line in lines:
		if line.is_empty():
			continue
		max_cols = maxi(max_cols, line.length())
		rows += 1
	return {"cols": max_cols, "rows": rows}


static func _compute_wall_faces(data: LevelData) -> void:
	for i in range(data.platform_count):
		var tile: PlatformTile = data.platforms[i]
		tile.wall_left = true
		tile.wall_right = true
		var tile_x := tile.rect.position.x
		var tile_y := tile.rect.position.y
		for j in range(data.platform_count):
			if i == j:
				continue
			var other: PlatformTile = data.platforms[j]
			if other.rect.position.y != tile_y:
				continue
			if other.rect.position.x + Defines.TILE_SIZE == tile_x:
				tile.wall_left = false
			if other.rect.position.x - Defines.TILE_SIZE == tile_x:
				tile.wall_right = false


static func _is_known_header(key: String) -> bool:
	if key.begins_with("background") and key.substr(10).is_valid_int():
		return true
	for prefix in KNOWN_HEADER_PREFIXES:
		if key == prefix or (prefix.ends_with(":") and key.begins_with(prefix)):
			return true
	return false


static func _cell_of(pos: Vector2) -> Vector2i:
	return Vector2i(
		int(round(pos.x / Defines.TILE_SIZE)),
		int(round(pos.y / Defines.TILE_SIZE))
	)


static func _in_grid(cell: Vector2i, cols: int, rows: int) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < cols and cell.y < rows


static func _place(grid: Array[PackedStringArray], cell: Vector2i, token: String, what: String) -> void:
	if cell.y < 0 or cell.y >= grid.size() or cell.x < 0 or cell.x >= grid[cell.y].size():
		push_error("Level encode: %s outside grid at %s" % [what, cell])
		return
	if grid[cell.y][cell.x] != ".":
		push_error(
			"Level encode: cell %s already holds '%s', cannot place %s '%s'"
			% [cell, grid[cell.y][cell.x], what, token]
		)
		return
	grid[cell.y][cell.x] = token


static func _grid_extents(data: LevelData) -> Vector2i:
	var max_col := 0
	var max_row := 0
	for tile in data.platforms:
		var cell := _cell_of(tile.rect.position)
		max_col = maxi(max_col, cell.x + 1)
		max_row = maxi(max_row, cell.y + 1)
	if data.player != null:
		var pc := _cell_of(Vector2(data.player.x, data.player.y))
		max_col = maxi(max_col, pc.x + 1)
		max_row = maxi(max_row, pc.y + 1)
	for node_list in [data.boxes, data.runners, data.exits, data.moving_platforms]:
		for obj in node_list:
			var rect: Rect2 = obj.rect
			var cell := _cell_of(rect.position)
			max_col = maxi(max_col, cell.x + 1)
			max_row = maxi(max_row, cell.y + 1)
	return Vector2i(max_col, max_row)


static func _moving_platforms_in_token_order(platforms: Array[MovingPlatform]) -> Array[MovingPlatform]:
	var ordered: Array[MovingPlatform] = platforms.duplicate()
	ordered.sort_custom(func(a: MovingPlatform, b: MovingPlatform) -> bool:
		var ca := _cell_of(a.rect.position)
		var cb := _cell_of(b.rect.position)
		if ca.y != cb.y:
			return ca.y < cb.y
		return ca.x < cb.x
	)
	return ordered


static func _num(v: float) -> String:
	if is_equal_approx(v, round(v)):
		return str(int(round(v)))
	return str(v)
