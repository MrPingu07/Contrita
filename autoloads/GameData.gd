extends Node

## GameData - minimal persistent data.
## Gameplay state itself lives in Game, mirroring the C GameState struct.
## Only cross-scene selection data is kept here.

var current_level: String = "res://assets/levels/level1.txt"
var kill_count: int = 0


func reset_for_new_game() -> void:
	current_level = "res://assets/levels/level1.txt"
	kill_count = 0
