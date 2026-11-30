extends Node

## LevelParser - autoload wrapper around the C-style load_level().
## Parses .txt files into LevelData; it never creates nodes or TileMaps.

# Numpad to sprite index mapping (matches level_loader.c)
const NUMPAD_TO_SPRITE := {
	"7": 0, "8": 1, "9": 2,
	"4": 3, "5": 4, "6": 5,
	"1": 6, "2": 7, "3": 8,
}


func _measure(lines: Array[String]) -> Dictionary:
	var max_cols: int = 0
	var rows: int = 0
	for line in lines:
		if line.is_empty():
			continue
		if line.length() > max_cols:
			max_cols = line.length()
		rows += 1
	return {"cols": max_cols, "rows": rows}


func load_level(file_path: String) -> LevelData:
	var data := LevelData.new()

	var file := FileAccess.open(file_path, FileAccess.READ)
	if file == null:
		push_error("Failed to open level file: %s" % file_path)
		data.player = Player.new(0.0, 0.0)
		return data

	var all_lines: Array[String] = []
	while not file.eof_reached():
		var raw := file.get_line()
		all_lines.append(raw.replace("\r", ""))
	file.close()

	# Remove the artificial final empty line caused by a trailing newline.
	if not all_lines.is_empty() and all_lines[-1].is_empty():
		all_lines.pop_back()

	# Locate the grid separator exactly like the C loader: first "---" line.
	var grid_start: int = -1
	for i in range(all_lines.size()):
		if all_lines[i].begins_with("---"):
			grid_start = i + 1
			break
	if grid_start < 0:
		grid_start = all_lines.size()

	var header_lines: Array[String] = []
	for i in range(mini(grid_start - 1, all_lines.size())):
		header_lines.append(all_lines[i])

	var grid_lines: Array[String] = []
	for i in range(grid_start, all_lines.size()):
		if not all_lines[i].is_empty():
			grid_lines.append(all_lines[i])

	var grid := _measure(grid_lines)
	data.level_width = int(grid["cols"]) * int(Defines.TILE_SIZE)
	data.level_height = int(grid["rows"]) * int(Defines.TILE_SIZE)

	var moving_headers: Dictionary = {}
	var exit_headers: Dictionary = {}
	var player_spawned: bool = false

	for line in header_lines:
		var eq_pos := line.find("=")
		if eq_pos == -1:
			continue

		var key := line.substr(0, eq_pos)
		var value := line.substr(eq_pos + 1)

		if key == "tileset":
			data.tileset = value
		elif key == "win":
			data.win_condition = value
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

	for row in range(grid_lines.size()):
		var line := grid_lines[row]
		var col: int = 0
		var i: int = 0
		while i < line.length() and col < int(grid["cols"]):
			var ch := line[i]
			var pos_x: float = float(col) * Defines.TILE_SIZE
			var pos_y: float = float(row) * Defines.TILE_SIZE
			var sprite_index: int = -1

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
				"=":
					sprite_index = 9
				_:
					if NUMPAD_TO_SPRITE.has(ch):
						sprite_index = int(NUMPAD_TO_SPRITE[ch])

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

	# Merge contiguous same-motion tiles into single collision surfaces once,
	# at load time. They never split (all tiles share one delta), so this
	# removes the per-frame merge from the collision path.
	data.moving_platform_groups.assign(MovingPlatformGroup.build(data.moving_platforms))

	# Compute exposed wall faces exactly like the C loader.
	for i in range(data.platform_count):
		var tile: PlatformTile = data.platforms[i]
		tile.wall_left = true
		tile.wall_right = true
		var tile_x: float = tile.rect.position.x
		var tile_y: float = tile.rect.position.y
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

	return data


# Compatibility alias used by older call sites.
func parse_level(file_path: String) -> LevelData:
	return load_level(file_path)
