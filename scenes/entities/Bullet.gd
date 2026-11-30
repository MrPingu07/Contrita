class_name Bullet
extends RefCounted

## Mirror of Platformer/entities/bullet.c Bullet struct and pool functions.

var position: Vector2 = Vector2.ZERO
var velocity: Vector2 = Vector2.ZERO
var radius: float = Defines.TILE_SIZE * 0.1
var damage: float = 10.0
var color: Color = Color.YELLOW
var lifetime: float = 1.0
var is_active: bool = false
var sprite_index: int = 0


static func spawn_bullet(
	bullets: Array,
	pos: Vector2,
	vel: Vector2,
	radius: float,
	damage: float,
	lifetime: float,
	color: Color,
	sprite_index: int = 0
) -> void:
	for bullet in bullets:
		if not bullet.is_active:
			bullet.position = pos
			bullet.velocity = vel
			bullet.radius = radius
			bullet.damage = damage
			bullet.color = color
			bullet.lifetime = lifetime
			bullet.sprite_index = sprite_index
			bullet.is_active = true
			return


static func update_all(bullets: Array, dt: float) -> void:
	for bullet in bullets:
		if not bullet.is_active:
			continue
		bullet.position += bullet.velocity * dt
		bullet.lifetime -= dt
		if bullet.lifetime <= 0.0:
			bullet.is_active = false


static func render_all(
	canvas: CanvasItem,
	bullets: Array,
	texture: Texture2D = null
) -> void:
	for bullet in bullets:
		if not bullet.is_active:
			continue
		if texture == null:
			canvas.draw_circle(bullet.position, bullet.radius, bullet.color)
			continue

		var cell: float = Defines.TILE_SIZE
		var cols: int = maxi(1, int(texture.get_width() / cell))
		var rows: int = maxi(1, int(texture.get_height() / cell))
		var idx := clampi(bullet.sprite_index, 0, cols * rows - 1)
		var region := Rect2(
			Vector2(float(idx % cols), float(idx / cols)) * cell,
			Vector2(cell, cell)
		)
		var size: float = maxf(cell * 0.4, bullet.radius * 2.0)
		var rect := Rect2(
			bullet.position - Vector2(size, size) * 0.5,
			Vector2(size, size)
		)
		canvas.draw_texture_rect_region(texture, rect, region)
