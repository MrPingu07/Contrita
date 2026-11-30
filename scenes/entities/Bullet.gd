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


static func spawn_bullet(
	bullets: Array,
	pos: Vector2,
	vel: Vector2,
	radius: float,
	damage: float,
	lifetime: float,
	color: Color
) -> void:
	for bullet in bullets:
		if not bullet.is_active:
			bullet.position = pos
			bullet.velocity = vel
			bullet.radius = radius
			bullet.damage = damage
			bullet.color = color
			bullet.lifetime = lifetime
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


static func render_all(canvas: CanvasItem, bullets: Array) -> void:
	for bullet in bullets:
		if bullet.is_active:
			canvas.draw_circle(bullet.position, bullet.radius, bullet.color)
