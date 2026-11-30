class_name LevelSceneIO
extends RefCounted

## Bidirectional conversion between the visual .tscn authoring format and
## LevelData / .txt.
##
## The runtime uses extract()/load_scene(); the authoring tools use
## build_scene()/save_scene()/export_to_txt().

const TILE := 25
const TILESET_PATH := "res://resources/level_tileset.tres"
const ENTITY_DIR := "res://addons/level_editor/entities/"
const ENTITY_SCENES := {
	"player": ENTITY_DIR + "player_spawn.tscn",
	"runner": ENTITY_DIR + "runner_spawn.tscn",
	"box": ENTITY_DIR + "box_spawn.tscn",
	"exit": ENTITY_DIR + "exit_spawn.tscn",
	"moving_platform": ENTITY_DIR + "moving_platform_spawn.tscn",
}


static func load_scene(path: String) -> LevelData:
	var packed := load(path) as PackedScene
	if packed == null:
		push_error("Failed to load level scene: %s" % path)
		var empty := LevelData.new()
		empty.player = Player.new(0.0, 0.0)
		return empty
	var root := packed.instantiate()
	var data := extract(root)
	root.free()
	return data


static func extract(root: Node) -> LevelData:
	var data := LevelData.new()
	data.tileset = str(root.get("tileset")) if root.get("tileset") != null else ""
	data.win_condition = str(root.get("win_condition")) if root.get("win_condition") != null else ""
	data.music = str(root.get("music")) if root.get("music") != null else ""
	data.enemy_tileset = str(root.get("enemy_tileset")) if root.get("enemy_tileset") != null else ""
	data.player_tileset = str(root.get("player_tileset")) if root.get("player_tileset") != null else ""
	data.bullet_tileset = str(root.get("bullet_tileset")) if root.get("bullet_tileset") != null else ""
	for i in range(5):
		var key := "background%d" % (i + 1)
		var value = root.get(key)
		data.backgrounds[i] = str(value) if value != null else ""
	var extras = root.get("extra_headers")
	if extras is Dictionary:
		data.extra_headers = (extras as Dictionary).duplicate(true)

	var max_col := 0
	var max_row := 0
	var layer := _find_tiles_layer(root)
	if layer != null:
		for cell in layer.get_used_cells():
			var atlas := layer.get_cell_atlas_coords(cell)
			var index := atlas.y * LevelCodec.TILE_COLUMNS + atlas.x
			if index < 0 or index >= LevelCodec.TILE_TOKENS.size():
				push_error(
					"Level scene '%s': unsupported atlas cell %s at %s"
					% [root.name, atlas, cell]
				)
				continue
			data.platforms.append(PlatformTile.new(
				float(cell.x) * TILE, float(cell.y) * TILE, index
			))
			data.platform_count += 1
			max_col = maxi(max_col, cell.x + 1)
			max_row = maxi(max_row, cell.y + 1)

	var player_found := false
	for entity in _collect_entities(root):
		var pos := _local_to_root(entity, root)
		var cell := Vector2i(
			int(round(pos.x / TILE)),
			int(round(pos.y / TILE))
		)
		var snapped := Vector2(float(cell.x) * TILE, float(cell.y) * TILE)
		max_col = maxi(max_col, cell.x + 1)
		max_row = maxi(max_row, cell.y + 1)

		match entity.kind:
			"player":
				if player_found:
					push_error("Level scene '%s': multiple player spawns" % root.name)
					continue
				data.player = Player.new(snapped.x, snapped.y)
				player_found = true
			"runner":
				data.runners.append(Runner.new(snapped.x, snapped.y, Defines.RUNNER_SPEED))
				data.runner_count += 1
			"box":
				data.boxes.append(Box.new(snapped.x, snapped.y))
				data.box_count += 1
			"exit":
				data.exits.append(ExitTile.new(snapped.x, snapped.y, entity.destination))
				data.exit_count += 1
			"moving_platform":
				var mp := MovingPlatform.new(snapped.x, snapped.y)
				mp.path_end = snapped + Vector2(entity.offset_tiles) * TILE
				mp.speed = entity.speed
				mp.accel = entity.accel
				mp.decel = entity.decel
				mp.sprite_index = entity.sprite_index
				data.moving_platforms.append(mp)
				data.moving_platform_count += 1
			var other:
				push_error("Level scene '%s': unknown entity kind '%s'" % [root.name, other])

	if not player_found:
		data.player = Player.new(0.0, 0.0)

	var explicit := Vector2i.ZERO
	var gs = root.get("grid_size")
	if gs is Vector2i:
		explicit = gs
	var cols := explicit.x if explicit.x > 0 else max_col
	var rows := explicit.y if explicit.y > 0 else max_row
	data.level_width = maxi(cols, 1) * TILE
	data.level_height = maxi(rows, 1) * TILE

	LevelCodec.finalize_data(data)
	return data


static func build_scene(data: LevelData, level_name: String = "Level") -> Node2D:
	var root := Node2D.new()
	root.name = level_name
	root.set_script(load("res://scripts/level_source.gd"))
	root.set("tileset", data.tileset)
	root.set("win_condition", data.win_condition)
	root.set("music", data.music)
	root.set("enemy_tileset", data.enemy_tileset)
	root.set("player_tileset", data.player_tileset)
	root.set("bullet_tileset", data.bullet_tileset)
	for i in range(5):
		root.set("background%d" % (i + 1), data.backgrounds[i])
	root.set("grid_size", Vector2i(
		int(data.level_width / TILE), int(data.level_height / TILE)
	))
	root.set("extra_headers", data.extra_headers.duplicate(true))

	var tiles := TileMapLayer.new()
	tiles.name = "Tiles"
	tiles.tile_set = load(TILESET_PATH)
	root.add_child(tiles)

	for tile in data.platforms:
		var index: int = tile.sprite_index
		if index < 0 or index >= LevelCodec.TILE_TOKENS.size():
			push_error("Level build: unsupported sprite index %d" % index)
			continue
		var cell := Vector2i(
			int(round(tile.rect.position.x / TILE)),
			int(round(tile.rect.position.y / TILE))
		)
		tiles.set_cell(
			cell,
			0,
			Vector2i(index % LevelCodec.TILE_COLUMNS, index / LevelCodec.TILE_COLUMNS)
		)

	var entities := Node2D.new()
	entities.name = "Entities"
	root.add_child(entities)

	if data.player != null:
		_add_entity(entities, "player", Vector2(data.player.x, data.player.y), {})

	var runner_i := 0
	for runner in data.runners:
		_add_entity(entities, "runner", runner.rect.position, {
			"name": "Runner_%d" % runner_i,
		})
		runner_i += 1

	var box_i := 0
	for box in data.boxes:
		_add_entity(entities, "box", box.rect.position, {
			"name": "Box_%d" % box_i,
		})
		box_i += 1

	var exit_i := 0
	for exit_tile in data.exits:
		_add_entity(entities, "exit", exit_tile.rect.position, {
			"name": "Exit_%d" % exit_i,
			"destination": exit_tile.destination,
		})
		exit_i += 1

	var mp_i := 0
	for mp in data.moving_platforms:
		var offset := Vector2i(
			int(round((mp.path_end.x - mp.rect.position.x) / TILE)),
			int(round((mp.path_end.y - mp.rect.position.y) / TILE))
		)
		_add_entity(entities, "moving_platform", mp.rect.position, {
			"name": "MovingPlatform_%d" % mp_i,
			"offset_tiles": offset,
			"speed": mp.speed,
			"accel": mp.accel,
			"decel": mp.decel,
			"sprite_index": mp.sprite_index,
		})
		mp_i += 1

	_set_owner_recursive(root, root)
	return root


static func save_scene(data: LevelData, path: String, level_name: String = "Level") -> Error:
	var root := build_scene(data, level_name)
	var packed := PackedScene.new()
	var err := packed.pack(root)
	if err == OK:
		err = ResourceSaver.save(packed, path)
	root.free()
	return err


static func export_to_txt(root: Node, txt_path: String) -> Error:
	return LevelCodec.write_file(extract(root), txt_path)


static func _find_tiles_layer(node: Node) -> TileMapLayer:
	if node.has_method("get_tiles_layer"):
		var own = node.call("get_tiles_layer")
		if own is TileMapLayer:
			return own
	for child in node.get_children():
		var found := _find_tiles_layer(child)
		if found != null:
			return found
	return null


static func _collect_entities(node: Node) -> Array[LevelEntity]:
	var result: Array[LevelEntity] = []
	for child in node.get_children():
		if child is LevelEntity:
			result.append(child)
		else:
			result.append_array(_collect_entities(child))
	return result


static func _local_to_root(node: Node2D, root: Node) -> Vector2:
	var pos := node.position
	var parent := node.get_parent()
	while parent != null and parent != root:
		if parent is Node2D:
			pos = (parent as Node2D).transform * pos
		parent = parent.get_parent()
	return pos


static func _add_entity(
	parent: Node,
	kind: String,
	pos: Vector2,
	props: Dictionary
) -> void:
	var scene_path: String = ENTITY_SCENES[kind]
	var packed := load(scene_path) as PackedScene
	if packed == null:
		push_error("Missing entity scene: %s" % scene_path)
		return
	var entity := packed.instantiate() as LevelEntity
	entity.name = str(props.get("name", kind.capitalize() + "Spawn"))
	entity.position = pos
	for key in props.keys():
		if key == "name":
			continue
		entity.set(key, props[key])
	parent.add_child(entity)


static func _set_owner_recursive(node: Node, owner: Node) -> void:
	for child in node.get_children():
		child.owner = owner
		_set_owner_recursive(child, owner)
