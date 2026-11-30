class_name Box
extends RefCounted

## Mirror of Platformer/entities/box.h/.c.

var rect: Rect2 = Rect2()
var is_broken: bool = false


func _init(px: float = 0.0, py: float = 0.0) -> void:
	rect = Rect2(px, py, Defines.TILE_SIZE, Defines.TILE_SIZE)
	is_broken = false


func update(player: Player) -> void:
	if is_broken:
		return

	var player_rect := Rect2(player.x, player.y, Defines.TILE_SIZE, Defines.TILE_SIZE)

	if player.vy >= 0.0 and player_rect.intersects(rect):
		var is_stomping: bool = (
			player.y + Defines.TILE_SIZE <= rect.position.y + Defines.TILE_SIZE * 0.25
		)
		if is_stomping:
			player.y = rect.position.y - Defines.TILE_SIZE
			player.vy = Defines.TILE_SIZE * -10.0
			player.on_ground = true
			is_broken = true
