extends Node

## Main - root scene. Applies resolution and boots into the menu scene,
## mirroring main.c's scene_manager_set(menu_scene()).

func _ready() -> void:
	call_deferred("_deferred_boot_menu")


func _deferred_boot_menu() -> void:
	if SceneManager != null and SceneManager.get_current_scene() == null:
		SceneManager.change_scene("res://scenes/Menu.tscn")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		get_tree().quit()
