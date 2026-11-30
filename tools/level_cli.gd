extends SceneTree

## Headless level conversion CLI.
##
## Usage (Godot must be invoked with the project path):
##   godot --headless --path . --script res://tools/level_cli.gd -- import-all
##   godot --headless --path . --script res://tools/level_cli.gd -- export-all
##   godot --headless --path . --script res://tools/level_cli.gd -- check
##   godot --headless --path . --script res://tools/level_cli.gd -- import res://assets/levels/level1.txt
##   godot --headless --path . --script res://tools/level_cli.gd -- export res://levels_src/level1.tscn

const TXT_DIR := "res://assets/levels"
const SRC_DIR := "res://levels_src"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		_help()
		quit(1)
		return

	var command := args[0]
	var paths: Array[String] = []
	for i in range(1, args.size()):
		paths.append(args[i])

	var failed := false
	match command:
		"import":
			if paths.is_empty():
				paths = _list(TXT_DIR, ".txt")
			for path in paths:
				failed = _import(path) or failed
		"export":
			if paths.is_empty():
				paths = _list(SRC_DIR, ".tscn")
			for path in paths:
				failed = _export(path) or failed
		"import-all":
			for path in _list(TXT_DIR, ".txt"):
				failed = _import(path) or failed
		"export-all":
			for path in _list(SRC_DIR, ".tscn"):
				failed = _export(path) or failed
		"check":
			failed = _check_all()
		"help", "--help", "-h":
			_help()
		_:
			push_error("Unknown command: %s" % command)
			_help()
			failed = true

	quit(1 if failed else 0)


func _help() -> void:
	print("Level CLI commands:")
	print("  import [txt...]    TXT -> levels_src/*.tscn")
	print("  export [tscn...]   levels_src/*.tscn -> TXT")
	print("  import-all         import every assets/levels/*.txt")
	print("  export-all         export every levels_src/*.tscn")
	print("  check              verify committed TXT matches sources")


func _import(txt_path: String) -> bool:
	if not txt_path.ends_with(".txt"):
		txt_path = _resolve(txt_path, TXT_DIR, ".txt")
	if not FileAccess.file_exists(txt_path):
		push_error("Missing level: %s" % txt_path)
		return true
	var data := LevelCodec.parse(txt_path)
	var base := txt_path.get_file().get_basename()
	var out := "%s/%s.tscn" % [SRC_DIR, base]
	var err := LevelSceneIO.save_scene(data, out, base)
	if err != OK:
		push_error("Failed to write %s (%s)" % [out, err])
		return true
	print("import %s -> %s" % [txt_path, out])
	return false


func _export(tscn_path: String) -> bool:
	if not tscn_path.ends_with(".tscn"):
		tscn_path = _resolve(tscn_path, SRC_DIR, ".tscn")
	if not FileAccess.file_exists(tscn_path):
		push_error("Missing level source: %s" % tscn_path)
		return true
	var data := LevelSceneIO.load_scene(tscn_path)
	var base := tscn_path.get_file().get_basename()
	var out := "%s/%s.txt" % [TXT_DIR, base]
	var err := LevelCodec.write_file(data, out)
	if err != OK:
		push_error("Failed to write %s (%s)" % [out, err])
		return true
	print("export %s -> %s" % [tscn_path, out])
	return false


func _check_all() -> bool:
	var failed := false
	if not _check_tileset():
		failed = true
	var sources := _list(SRC_DIR, ".tscn")
	if sources.is_empty():
		push_error("No .tscn sources found in %s" % SRC_DIR)
		return true
	for tscn_path in sources:
		var base := tscn_path.get_file().get_basename()
		var txt_path := "%s/%s.txt" % [TXT_DIR, base]
		if not FileAccess.file_exists(txt_path):
			push_error("Missing generated level: %s" % txt_path)
			failed = true
			continue
		var from_scene := LevelCodec.encode(LevelSceneIO.load_scene(tscn_path))
		var from_txt := LevelCodec.encode(LevelCodec.parse(txt_path))
		if from_scene != from_txt:
			push_error("Out of sync: %s (export it with `export %s`)" % [txt_path, tscn_path])
			failed = true
		else:
			print("ok %s" % txt_path)
	return failed


func _check_tileset() -> bool:
	var seen := {}
	for token in LevelCodec.TILE_TOKENS:
		if seen.has(token):
			push_error("Duplicate tile token: %s" % token)
			return false
		seen[token] = true

	var tileset := load("res://resources/level_tileset.tres") as TileSet
	if tileset == null:
		push_error("Missing resources/level_tileset.tres")
		return false
	var source := tileset.get_source(0) as TileSetAtlasSource
	if source == null:
		push_error("level_tileset.tres has no atlas source")
		return false
	if source.get_tiles_count() != LevelCodec.TILE_TOKENS.size():
		push_error(
			"TileSet has %d tiles but the token table has %d"
			% [source.get_tiles_count(), LevelCodec.TILE_TOKENS.size()]
		)
		return false
	return true


func _resolve(value: String, dir: String, ext: String) -> String:
	if value.begins_with("res://") or value.begins_with("user://") or value.is_absolute_path():
		return value
	return "%s/%s%s" % [dir, value.get_basename() if value.ends_with(ext) else value, ext]


func _list(dir: String, ext: String) -> Array[String]:
	var out: Array[String] = []
	var handle := DirAccess.open(dir)
	if handle == null:
		push_error("Cannot open directory: %s" % dir)
		return out
	for file in handle.get_files():
		if file.ends_with(ext):
			out.append("%s/%s" % [dir, file])
	out.sort()
	return out
