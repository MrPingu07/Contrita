class_name LevelData
extends RefCounted

## Mirror of LevelData from Platformer/scenes/level_loader.h.

var platforms: Array[PlatformTile] = []
var platform_count: int = 0
var boxes: Array[Box] = []
var box_count: int = 0
var runners: Array[Runner] = []
var runner_count: int = 0
var player: Player = null
var level_width: int = 0
var level_height: int = 0
var tileset: String = ""
var win_condition: String = ""
var music: String = ""
var enemy_tileset: String = ""
var player_tileset: String = ""
var bullet_tileset: String = ""
var backgrounds: Array[String] = ["", "", "", "", ""]
var extra_headers: Dictionary = {}
var exits: Array[ExitTile] = []
var exit_count: int = 0
var moving_platforms: Array[MovingPlatform] = []
var moving_platform_count: int = 0
var moving_platform_groups: Array[MovingPlatformGroup] = []
