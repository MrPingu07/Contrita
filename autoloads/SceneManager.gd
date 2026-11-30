extends Node

## SceneManager - Minimal scene dispatcher
# No registry, no stack. Just set and go.
# Usage:
#   SceneManager.change_scene("res://scenes/Menu.tscn")
#   SceneManager.change_scene("res://scenes/Game.tscn", {"level_file": "res://assets/levels/level1.txt"})

signal scene_changed(scene_path: String)

var current_scene: Node = null
var pending_scene: String = ""
var pending_data: Dictionary = {}
var _initialized: bool = false

func _ready() -> void:
	# Don't auto-change scene here - let Main.tscn handle initial scene
	# This prevents conflicts during editor startup and project loading
	_initialized = true

func change_scene(scene_path: String, data: Dictionary = {}) -> void:
	if not _initialized:
		push_error("SceneManager not initialized yet")
		return
		
	pending_scene = scene_path
	pending_data = data
	
	if current_scene:
		current_scene.queue_free()
		current_scene = null
	
	call_deferred("_deferred_change_scene")

func _deferred_change_scene() -> void:
	var packed_scene = ResourceLoader.load(pending_scene)
	if not packed_scene:
		push_error("Failed to load scene: ", pending_scene)
		return
	
	current_scene = packed_scene.instantiate()
	get_tree().root.add_child(current_scene)
	
	# Pass data to scene if it has an init method
	if current_scene.has_method("init"):
		current_scene.init(pending_data)
	
	emit_signal("scene_changed", pending_scene)
	pending_scene = ""
	pending_data = {}

func get_current_scene() -> Node:
	return current_scene