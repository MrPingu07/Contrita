extends Node

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	var main = load("res://scenes/Main.tscn").instantiate()
	add_child(main)
	for i in range(60):
		await get_tree().process_frame
	print("initialized? current=", SceneManager.get_current_scene())
	print("root children=", get_tree().root.get_children())
	print("viewport=", get_viewport().get_visible_rect(), " window=", DisplayServer.window_get_size())
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/opencode/boot.png")
	get_tree().quit(0)
