extends Control

## GameOverlay - screen-space HUD and pause menu for Game.
## Game.draw_overlay() owns the drawing logic, mirroring game_render.c.

var game = null


func set_game(value) -> void:
	game = value
	queue_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(true)


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if game:
		game.draw_overlay(self)
