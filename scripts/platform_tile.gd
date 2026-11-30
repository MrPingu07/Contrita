class_name PlatformTile
extends RefCounted

## Mirror of PlatformTile from Platformer/scenes/level_loader.h.

var rect: Rect2 = Rect2()
var sprite_index: int = -1
var wall_left: bool = true
var wall_right: bool = true


func _init(x: float = 0.0, y: float = 0.0, sprite: int = -1) -> void:
	rect = Rect2(x, y, Defines.TILE_SIZE, Defines.TILE_SIZE)
	sprite_index = sprite
