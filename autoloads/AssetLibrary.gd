extends Node

## Assets - resolves per-level tileset packs into textures.
##
## A pack is a folder under assets/tilesets/<name>/ containing:
##   tiles.png    level tile atlas (3x4, 25px cells)
##   enemies.png  enemy frames (one row)
##   player.png   player frames (one row)
##   bullets.png  bullet frames (one row)
##
## Missing packs or roles fall back to the "default" pack. The game keeps its
## primitive renderers if no texture is found at all.

const TILESET_ROOT := "res://assets/tilesets/"
const DEFAULT_PACK := "default"
const ROLE_FILES := {
	"tiles": "tiles.png",
	"enemies": "enemies.png",
	"player": "player.png",
	"bullets": "bullets.png",
}

var _cache: Dictionary = {}


func role_texture(pack_name: String, role: String) -> Texture2D:
	var tex := _resolve(pack_name, role)
	if tex == null:
		tex = _resolve(DEFAULT_PACK, role)
	return tex


func background_texture(image_name: String) -> Texture2D:
	var name := background_image_name(image_name)
	if name.is_empty():
		return null
	var path: String
	if name.begins_with("res://"):
		path = name
	elif name.ends_with(".png"):
		path = "res://assets/backgrounds/" + name
	else:
		path = "res://assets/backgrounds/" + name + ".png"
	return _load_cached(path)


func background_image_name(image_name: String) -> String:
	var name := image_name.strip_edges()
	if name.ends_with("-bilinear"):
		name = name.substr(0, name.length() - 9).strip_edges()
	return name


func background_is_bilinear(image_name: String) -> bool:
	return image_name.strip_edges().ends_with("-bilinear")


func clear_cache() -> void:
	_cache.clear()


func _resolve(pack_name: String, role: String) -> Texture2D:
	var name := pack_name.strip_edges()
	if name.is_empty():
		return null
	for path in _candidates(name, role):
		var tex := _load_cached(path)
		if tex != null:
			return tex
	return null


func _load_cached(path: String) -> Texture2D:
	if _cache.has(path):
		return _cache[path]
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	_cache[path] = tex
	return tex


func _candidates(name: String, role: String) -> Array[String]:
	var out: Array[String] = []
	if name.ends_with(".png"):
		out.append(name if name.begins_with("res://") else TILESET_ROOT + name)
		return out
	if name.begins_with("res://"):
		out.append(name)
		return out

	var role_file: String = ROLE_FILES.get(role, role + ".png")
	out.append(TILESET_ROOT + name + "/" + role_file)
	if role == "tiles":
		out.append(TILESET_ROOT + name + ".png")
	return out
