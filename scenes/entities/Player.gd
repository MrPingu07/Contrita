class_name Player
extends RefCounted

## Mirror of Platformer/entities/player.h/.c.
## Position is the top-left corner of the 25x25 hitbox, exactly like the C engine.

var x: float = 0.0
var y: float = 0.0
var vy: float = 0.0
var vx: float = 0.0
var prev_frame_x: float = 0.0
var prev_frame_y: float = 0.0
# Position at the start of the frame, before the ridden platform's delta is
# applied. Used for side collision against moving platforms so platform drag
# is not mistaken for the player's own horizontal movement.
var prev_world_x: float = 0.0
var spawn_x: float = 0.0
var spawn_y: float = 0.0
var on_ground: bool = false
var was_grounded_last_frame: bool = false
var prev_y: float = 0.0
var facing: int = 1

# Aiming & crouch state
var aim_dir: Vector2 = Vector2.RIGHT
var is_crouching: bool = false
var ground_platform_index: int = -1
var push_vel: Vector2 = Vector2.ZERO
var push_timer: float = 0.0
var accel_factor: float = 1.0
var push_locked: bool = false
var push_dir: Vector2 = Vector2.ZERO
# Latched from the first overlapping frame until the player is completely free
# again. Keeps a push going even if it lifts the player off the ground, and
# keeps the chosen escape direction stable while it runs.
var push_engaged: bool = false

# Combat & inventory system
var inventory: Array[Weapon] = []
var current_slot: int = 0
# Set for one frame when a shot leaves the weapon. Used by the animation layer.
var fired_this_frame: bool = false
var last_fire_type: int = Weapon.Type.SEMIAUTO

# Unit diagonal for aim vectors. The C engine returned (1, -1) etc. without
# normalizing, so diagonal shots travelled sqrt(2) faster than straight ones.
# Precomputed to keep aim resolution allocation- and sqrt-free.
const DIAGONAL: Vector2 = Vector2(0.7071067811865476, 0.7071067811865476)


func _init(px: float = 0.0, py: float = 0.0) -> void:
	x = px
	y = py
	spawn_x = px
	spawn_y = py
	prev_y = py
	prev_frame_x = px
	prev_frame_y = py
	prev_world_x = px
	inventory.append(Weapon.new(Weapon.Type.SEMIAUTO))
	inventory.append(Weapon.new(Weapon.Type.COUNT))
	current_slot = 0
	ground_platform_index = -1


func get_rect() -> Rect2:
	return Rect2(x, y, Defines.TILE_SIZE, Defines.TILE_SIZE)


func respawn() -> void:
	x = spawn_x
	y = spawn_y
	vx = 0.0
	vy = 0.0
	prev_y = spawn_y
	prev_frame_x = spawn_x
	prev_frame_y = spawn_y
	prev_world_x = spawn_x
	on_ground = false
	current_slot = 0
	ground_platform_index = -1
	fired_this_frame = false
	push_vel = Vector2.ZERO
	push_timer = 0.0
	accel_factor = 1.0
	push_locked = false
	push_dir = Vector2.ZERO
	push_engaged = false
	inventory[0] = Weapon.new(Weapon.Type.SEMIAUTO)
	inventory[1] = Weapon.new(Weapon.Type.COUNT)


func resolve_aim_direction() -> Vector2:
	var up: bool = Input.is_action_pressed("aim_up")
	var down: bool = Input.is_action_pressed("aim_down")
	var left: bool = Input.is_action_pressed("aim_left")
	var right: bool = Input.is_action_pressed("aim_right")

	if up and right:
		return Vector2(DIAGONAL.x, -DIAGONAL.y)
	if up and left:
		return Vector2(-DIAGONAL.x, -DIAGONAL.y)
	if not on_ground and down and right:
		return Vector2(DIAGONAL.x, DIAGONAL.y)
	if not on_ground and down and left:
		return Vector2(-DIAGONAL.x, DIAGONAL.y)

	if up:
		return Vector2(0.0, -1.0)
	if not on_ground and down:
		return Vector2(0.0, 1.0)

	return Vector2(float(facing), 0.0)


func handle_combat(dt: float, bullets: Array) -> void:
	fired_this_frame = false
	var current_weapon: Weapon = inventory[current_slot]

	current_weapon.update_cooldown(dt)

	if Input.is_action_just_pressed("swap_weapon") and inventory[1].type != Weapon.Type.COUNT:
		current_slot = (current_slot + 1) % 2

	var wants_to_fire: bool = (
		Input.is_action_pressed("fire")
		if current_weapon.is_automatic
		else Input.is_action_just_pressed("fire")
	)

	if wants_to_fire and current_weapon.cooldown <= 0.0:
		aim_dir = resolve_aim_direction()
		var fire_origin: Vector2
		if is_crouching:
			fire_origin = Vector2(x + Defines.TILE_SIZE * 0.5, y + Defines.TILE_SIZE * 0.75)
		else:
			fire_origin = Vector2(x + Defines.TILE_SIZE * 0.5, y + Defines.TILE_SIZE * 0.5)

		current_weapon.fire(fire_origin, aim_dir, bullets)
		current_weapon.cooldown = current_weapon.fire_rate
		fired_this_frame = true
		last_fire_type = current_weapon.type


func apply_gravity(dt: float) -> void:
	vy += Defines.GRAVITY * dt
	if vy > Defines.TILE_SIZE * 50.0:
		vy = Defines.TILE_SIZE * 50.0


func integrate_y(dt: float) -> void:
	y += vy * dt


func handle_input(dt: float) -> void:
	var speed: float = Defines.MOVE_SPEED * (0.5 if is_crouching else 1.0)
	var lock_x: bool = (
		Input.is_action_pressed("aim_up")
		and on_ground
		and not Input.is_action_pressed("aim_left")
		and not Input.is_action_pressed("aim_right")
	)

	if not lock_x:
		var accel: float = (
			(Defines.ACCELERATION if on_ground else Defines.AIR_ACCELERATION) * accel_factor
		)

		if Input.is_action_pressed("aim_right"):
			vx += accel * dt
			facing = 1
		elif Input.is_action_pressed("aim_left"):
			vx -= accel * dt
			facing = -1

		if vx > speed:
			vx = speed
		if vx < -speed:
			vx = -speed

	if not Input.is_action_pressed("aim_left") and not Input.is_action_pressed("aim_right"):
		var friction: float = Defines.FRICTION if on_ground else Defines.AIR_FRICTION
		if vx > 0.0:
			vx -= friction * dt
			if vx < 0.0:
				vx = 0.0
		if vx < 0.0:
			vx += friction * dt
			if vx > 0.0:
				vx = 0.0

	is_crouching = Input.is_action_pressed("crouch") and on_ground

	if Input.is_action_just_pressed("jump") and on_ground and not is_crouching:
		vy = Defines.JUMP_FORCE
		on_ground = false


func integrate_x(level_width: int, dt: float) -> void:
	x += vx * dt
	if x < 0.0:
		x = 0.0
		vx = 0.0
	if x + Defines.TILE_SIZE > float(level_width):
		x = float(level_width) - Defines.TILE_SIZE
		vx = 0.0
