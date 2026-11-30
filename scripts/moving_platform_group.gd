class_name MovingPlatformGroup
extends RefCounted

## A contiguous run of moving-platform tiles that share one row and one motion
## vector. Treating the run as a single surface keeps collision from catching
## on the internal tile boundaries and gives one-way/side behaviour equivalent
## to a single static tile with exposed faces.
##
## Geometry is cached from the spawn layout; since every tile in the run moves
## by the same delta, the live rect is the representative tile's position
## shifted by the precomputed left offset.

var first_tile: int = 0
var tiles: PackedInt32Array = PackedInt32Array()
var spawn_min_x: float = 0.0
var spawn_max_x: float = 0.0
var height: float = Defines.TILE_SIZE


func get_rect(platforms: Array[MovingPlatform]) -> Rect2:
	var first: MovingPlatform = platforms[first_tile]
	var offset_left: float = first.path_start.x - spawn_min_x
	return Rect2(
		first.rect.position.x - offset_left,
		first.rect.position.y,
		spawn_max_x - spawn_min_x,
		height
	)


func get_prev_rect(platforms: Array[MovingPlatform]) -> Rect2:
	var first: MovingPlatform = platforms[first_tile]
	var offset_left: float = first.path_start.x - spawn_min_x
	return Rect2(
		first.rect.position.x - first.delta.x - offset_left,
		first.rect.position.y - first.delta.y,
		spawn_max_x - spawn_min_x,
		height
	)


func contains_tile(index: int) -> bool:
	return tiles.has(index)


static func build(platforms: Array[MovingPlatform]) -> Array[MovingPlatformGroup]:
	var groups: Array[MovingPlatformGroup] = []

	for i in range(platforms.size()):
		var platform: MovingPlatform = platforms[i]
		var motion: Vector2 = platform.path_end - platform.path_start
		var x0: float = platform.path_start.x
		var x1: float = x0 + platform.rect.size.x
		var y0: float = platform.path_start.y

		var found_index: int = -1
		for g in range(groups.size()):
			var group: MovingPlatformGroup = groups[g]
			var rep: MovingPlatform = platforms[group.first_tile]
			var rep_motion: Vector2 = rep.path_end - rep.path_start
			if (
				absf(rep.path_start.y - y0) < Defines.TILE_SIZE * 0.5
				and absf(rep_motion.x - motion.x) < 0.1
				and absf(rep_motion.y - motion.y) < 0.1
				and x0 <= group.spawn_max_x + 0.5
				and x1 >= group.spawn_min_x - 0.5
			):
				found_index = g
				break

		if found_index >= 0:
			var existing: MovingPlatformGroup = groups[found_index]
			existing.spawn_min_x = minf(existing.spawn_min_x, x0)
			existing.spawn_max_x = maxf(existing.spawn_max_x, x1)
			existing.tiles.append(i)
		else:
			var group := MovingPlatformGroup.new()
			group.first_tile = i
			group.spawn_min_x = x0
			group.spawn_max_x = x1
			group.height = platform.rect.size.y
			group.tiles.append(i)
			groups.append(group)

	return groups
