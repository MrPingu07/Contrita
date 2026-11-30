class_name Weapon
extends RefCounted

## Mirror of Weapon / WeaponType from Platformer/entities/bullet.h/.c.
## The C engine stores a fireFunc pointer; here the type selects the same
## behavior in fire(). Both are created by the same factory-style constructor.

enum Type {
	SEMIAUTO = 0,
	SHOTGUN = 1,
	FULLAUTO = 2,
	FLAMETHROWER = 3,
	COUNT = 4,
}

var type: int = Type.SEMIAUTO
var name: String = "Semi-Auto"
var fire_rate: float = 0.25
var cooldown: float = 0.0
var is_automatic: bool = false

var damage: float = 34.0
var projectile_speed: float = Defines.TILE_SIZE * 15.0
var spread: float = 0.0
var pellet_count: int = 1
var lifetime: float = 2.0
var color: Color = Color.YELLOW


func _init(weapon_type: int = Type.SEMIAUTO) -> void:
	configure(weapon_type)


func configure(weapon_type: int) -> void:
	type = weapon_type
	cooldown = 0.0

	match type:
		Type.SEMIAUTO:
			name = "Semi-Auto"
			fire_rate = 0.25
			is_automatic = false
			damage = 34.0
			projectile_speed = Defines.TILE_SIZE * 15.0
			spread = 0.0
			pellet_count = 1
			lifetime = 2.0
			color = Color.YELLOW
		Type.SHOTGUN:
			name = "Shotgun"
			fire_rate = 0.6
			is_automatic = false
			damage = 15.0
			projectile_speed = Defines.TILE_SIZE * 12.5
			spread = 0.3
			pellet_count = 5
			lifetime = 0.5
			color = Color.GOLD
		Type.FULLAUTO:
			name = "Full-Auto"
			fire_rate = 0.1
			is_automatic = true
			damage = 10.0
			projectile_speed = Defines.TILE_SIZE * 13.75
			spread = Defines.TILE_SIZE * 0.75
			pellet_count = 1
			lifetime = 1.5
			color = Color.ORANGE
		Type.FLAMETHROWER:
			name = "Flamethrower"
			fire_rate = 0.05
			is_automatic = true
			damage = 5.0
			projectile_speed = Defines.TILE_SIZE * 11.25
			spread = Defines.TILE_SIZE * 2.5
			pellet_count = 1
			lifetime = 0.8
			color = Color.RED
		_:
			name = "Unknown"
			fire_rate = 1.0
			is_automatic = false
			damage = 0.0
			projectile_speed = 0.0
			spread = 0.0
			pellet_count = 0
			lifetime = 0.0
			color = Color.WHITE


func fire(origin: Vector2, aim_dir: Vector2, bullets: Array) -> void:
	# Mirrors fire_semiauto / fire_fullauto / fire_shotgun / fire_flamethrower.
	match type:
		Type.SEMIAUTO:
			Bullet.spawn_bullet(
				bullets,
				origin,
				aim_dir * (Defines.TILE_SIZE * 15.0),
				Defines.TILE_SIZE * 0.1,
				34.0,
				2.0,
				Color.YELLOW,
				type
			)

		Type.FULLAUTO:
			var roll: int = randi_range(
				int(-Defines.TILE_SIZE * 0.75),
				int(Defines.TILE_SIZE * 0.75)
			)
			var vel := Vector2(
				aim_dir.x * Defines.TILE_SIZE * 13.75 + (roll if aim_dir.y != 0.0 else 0.0),
				aim_dir.y * Defines.TILE_SIZE * 13.75 + (roll if aim_dir.x != 0.0 else 0.0)
			)
			Bullet.spawn_bullet(
				bullets, origin, vel, Defines.TILE_SIZE * 0.1, 10.0, 1.5, Color.ORANGE, type
			)

		Type.SHOTGUN:
			var base_speed: float = Defines.TILE_SIZE * 12.5
			var perp := Vector2(-aim_dir.y, aim_dir.x)
			var spreads: Array[float] = [0.0, -0.3, 0.3, -0.15, 0.15]
			for s in spreads:
				var vel := Vector2(
					(aim_dir.x + perp.x * s) * base_speed,
					(aim_dir.y + perp.y * s) * base_speed
				)
				Bullet.spawn_bullet(
					bullets, origin, vel, Defines.TILE_SIZE * 0.1, 15.0, 0.5, Color.GOLD, type
				)

		Type.FLAMETHROWER:
			var speed: float = float(randi_range(
				int(Defines.TILE_SIZE * 10.0),
				int(Defines.TILE_SIZE * 12.5)
			))
			var spread: float = float(randi_range(
				int(-Defines.TILE_SIZE * 2.5),
				int(Defines.TILE_SIZE * 2.5)
			))
			var perp := Vector2(-aim_dir.y, aim_dir.x)
			var vel := Vector2(
				aim_dir.x * speed + perp.x * spread,
				aim_dir.y * speed + perp.y * spread
			)
			var size: float = Defines.TILE_SIZE * float(randi_range(15, 35)) * 0.01
			Bullet.spawn_bullet(bullets, origin, vel, size, 5.0, 0.8, Color.RED, type)

		_:
			pass


func update_cooldown(dt: float) -> void:
	if cooldown > 0.0:
		cooldown -= dt


func can_fire() -> bool:
	return type != Type.COUNT and cooldown <= 0.0


func reset_cooldown() -> void:
	cooldown = fire_rate
