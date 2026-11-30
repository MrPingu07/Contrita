extends Node

## GameData - minimal persistent data.
## Gameplay state itself lives in Game, mirroring the C GameState struct.
## Only cross-scene selection data is kept here.

var current_level: String = "res://assets/levels/level1.txt"
var kill_count: int = 0

# Player sprite settings (main menu).
const SETTINGS_PATH := "user://settings.cfg"
var allow_level_player_sprites: bool = true
var global_player_tileset: String = ""


func _ready() -> void:
	load_settings()


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	allow_level_player_sprites = bool(
		cfg.get_value("graphics", "allow_level_player_sprites", true)
	)
	global_player_tileset = str(
		cfg.get_value("graphics", "global_player_tileset", "")
	)


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("graphics", "allow_level_player_sprites", allow_level_player_sprites)
	cfg.set_value("graphics", "global_player_tileset", global_player_tileset)
	cfg.save(SETTINGS_PATH)


func reset_for_new_game() -> void:
	current_level = "res://assets/levels/level1.txt"
	kill_count = 0
