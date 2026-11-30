class_name Drop
extends RefCounted

## Mirror of Platformer/entities/drop.h/.c.

var position: Vector2 = Vector2.ZERO
var velocity: Vector2 = Vector2.ZERO
var weapon_type: int = Weapon.Type.SHOTGUN
var is_collected: bool = true
var on_ground: bool = false


func _init() -> void:
	position = Vector2.ZERO
	velocity = Vector2.ZERO
	weapon_type = Weapon.Type.SHOTGUN
	is_collected = true
	on_ground = false


static func roll_weapon_type() -> int:
	var roll: int = randi_range(1, 150)
	if roll <= 75:
		return Weapon.Type.SHOTGUN
	if roll <= 125:
		return Weapon.Type.FULLAUTO
	return Weapon.Type.FLAMETHROWER


static func create(px: float, py: float) -> Drop:
	var drop := Drop.new()
	drop.position = Vector2(px, py)
	drop.velocity = Vector2(float(randi_range(-80, 80)), -300.0)
	drop.weapon_type = roll_weapon_type()
	drop.is_collected = false
	drop.on_ground = false
	return drop


static func update_all(
	drops: Array[Drop],
	platforms: Array[Rect2],
	level_height: int,
	dt: float
) -> void:
	for drop in drops:
		if drop.is_collected:
			continue
		if drop.on_ground:
			continue

		if drop.position.y > float(level_height):
			drop.is_collected = true
			continue

		drop.velocity.y += Defines.DROP_GRAVITY * dt
		drop.position.x += drop.velocity.x * dt
		drop.position.y += drop.velocity.y * dt

		var rect := Rect2(drop.position, Vector2(Defines.DROP_SIZE, Defines.DROP_SIZE))
		for platform in platforms:
			if (
				drop.velocity.y >= 0.0
				and rect.intersects(platform)
				and rect.position.y + Defines.DROP_SIZE
					<= platform.position.y + Defines.TILE_SIZE * 2.0
			):
				drop.position.y = platform.position.y - Defines.DROP_SIZE
				drop.velocity.y = 0.0
				drop.velocity.x = 0.0
				drop.on_ground = true


static func render_all(canvas: CanvasItem, drops: Array[Drop]) -> void:
	var font: Font = ThemeDB.fallback_font
	for drop in drops:
		if drop.is_collected:
			continue
		canvas.draw_rect(
			Rect2(drop.position, Vector2(Defines.DROP_SIZE, Defines.DROP_SIZE)),
			Color.SKY_BLUE
		)
		var label := "?"
		if drop.weapon_type == Weapon.Type.SHOTGUN:
			label = "SG"
		elif drop.weapon_type == Weapon.Type.FULLAUTO:
			label = "FA"
		elif drop.weapon_type == Weapon.Type.FLAMETHROWER:
			label = "FT"
		canvas.draw_string(
			font,
			drop.position + Vector2(Defines.TILE_SIZE * 0.2, Defines.TILE_SIZE * 0.65),
			label,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			10,
			Color.WHITE
		)


static func collect(drops: Array[Drop], player: Player) -> bool:
	var player_rect := Rect2(player.x, player.y, Defines.TILE_SIZE, Defines.TILE_SIZE)
	for drop in drops:
		if drop.is_collected:
			continue
		var drop_rect := Rect2(
			drop.position, Vector2(Defines.DROP_SIZE, Defines.DROP_SIZE)
		)
		if player_rect.intersects(drop_rect):
			player.inventory[1] = Weapon.new(drop.weapon_type)
			drop.is_collected = true
			return true
	return false


static func try_spawn(
	drops: Array[Drop],
	px: float,
	py: float,
	kill_count: int
) -> void:
	var chance: int = 5 + kill_count
	if chance > 80:
		chance = 80
	if randi_range(1, 100) > chance:
		return
	for i in range(drops.size()):
		if drops[i].is_collected:
			drops[i] = create(px, py)
			return
