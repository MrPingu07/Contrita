class_name ExitTile
extends RefCounted

## Mirror of ExitTile from Platformer/scenes/level_loader.h.

var rect: Rect2 = Rect2()
var destination: String = ""


func _init(x: float = 0.0, y: float = 0.0, dest: String = "") -> void:
	rect = Rect2(x, y, Defines.TILE_SIZE, Defines.TILE_SIZE)
	destination = dest
