extends Node

## LevelParser - autoload facade for level loading.
##
## .txt is the canonical end-user format and is parsed by LevelCodec. In a
## later phase, .tscn authoring scenes are also accepted for editor previews.


func load_level(file_path: String) -> LevelData:
	if file_path.ends_with(".tscn"):
		return LevelSceneIO.load_scene(file_path)
	return LevelCodec.parse(file_path)


# Compatibility alias used by older call sites.
func parse_level(file_path: String) -> LevelData:
	return load_level(file_path)
