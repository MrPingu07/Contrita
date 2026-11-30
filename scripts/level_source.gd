@tool
class_name LevelSource
extends Node2D

## Root of a visual level authoring scene stored in levels_src/.
##
## Metadata lives here, tiles live in a TileMapLayer named "Tiles", and entity
## placements are LevelEntity markers. The game still ships and loads .txt;
## the authoring scene is a development-time format.
##
## Running this scene directly (F6) previews it in the real game via the
## .tscn runtime loader.

@export var tileset: String = ""
@export var win_condition: String = ""
@export var music: String = ""
@export var enemy_tileset: String = ""
@export var player_tileset: String = ""
@export var bullet_tileset: String = ""
@export_group("Backgrounds")
@export var background1: String = ""
@export var background2: String = ""
@export var background3: String = ""
@export var background4: String = ""
@export var background5: String = ""
## Leave at (0, 0) to derive the size from used tiles/entities. Set explicitly
## when the .txt level intentionally has empty trailing rows or columns.
@export var grid_size: Vector2i = Vector2i.ZERO
@export var extra_headers: Dictionary = {}


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	if get_tree().current_scene != self:
		return
	var path := scene_file_path
	if path.is_empty():
		return
	GameData.current_level = path
	SceneManager.change_scene("res://scenes/Game.tscn")


func get_tiles_layer() -> TileMapLayer:
	for child in get_children():
		if child is TileMapLayer:
			return child
	return null
