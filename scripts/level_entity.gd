@tool
class_name LevelEntity
extends Marker2D

## Editor-only placement marker used by level authoring scenes.
## The converter turns these into P/R/B/E/M tokens in the .txt level.
## They are never instantiated by the game at runtime.

@export_enum("player", "runner", "box", "exit", "moving_platform")
var kind: String = "runner"

@export_group("Exit")
@export var destination: String = ""

@export_group("Moving Platform")
@export var offset_tiles: Vector2i = Vector2i.ZERO
@export var speed: float = 3.0
@export var accel: float = 0.5
@export var decel: float = 1.0
@export var sprite_index: int = 9

const COLORS := {
	"player": Color(0.2, 0.45, 1.0),
	"runner": Color(1.0, 0.2, 0.2),
	"box": Color(0.65, 0.4, 0.15),
	"exit": Color(0.95, 0.95, 0.95),
	"moving_platform": Color(0.2, 0.9, 0.2),
}


func _draw() -> void:
	if not Engine.is_editor_hint():
		return

	var color: Color = COLORS.get(kind, Color.MAGENTA)
	draw_rect(
		Rect2(Vector2.ZERO, Vector2(Defines.TILE_SIZE, Defines.TILE_SIZE)),
		color,
		false,
		1.0
	)
	var label := _label()
	if not label.is_empty():
		draw_string(
			ThemeDB.fallback_font,
			Vector2(2.0, Defines.TILE_SIZE - 2.0),
			label,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			9,
			color
		)

	if kind == "moving_platform":
		var target := Vector2(offset_tiles) * Defines.TILE_SIZE
		var center := Vector2(Defines.TILE_SIZE, Defines.TILE_SIZE) * 0.5
		draw_line(center, center + target, color, 1.0)
		draw_circle(center + target, 2.5, color)


func _label() -> String:
	match kind:
		"player":
			return "P"
		"runner":
			return "R"
		"box":
			return "B"
		"exit":
			return "E"
		"moving_platform":
			return "M"
	return "?"
