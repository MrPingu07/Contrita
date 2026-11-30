class_name Runner
extends RefCounted

## Mirror of Platformer/entities/runner.h/.c.

const EDGE_RAY_LENGTH: float = Defines.TILE_SIZE * 2.0
const EDGE_RAY_STEPS: int = 8
## How long a patrolling runner pauses at a ledge or before a wall. Also the
## interval between facing flips when it is stuck with no walkable direction.
const TURN_WAIT_TIME: float = 2.0

var rect: Rect2 = Rect2()
var speed_x: float = 0.0
var vy: float = 0.0
var facing: int = 1
var health: float = 100.0
var player_detected: bool = false
var detect_timer: float = 0.0
var last_known_pos: Vector2 = Vector2.ZERO
var memory_timer: float = 0.0
var has_memory: bool = false
var is_aggro: bool = false
var on_ground: bool = false
var is_dead: bool = false

# Patrol turn pause: counts down while the runner stands still before turning.
var turn_wait_timer: float = 0.0

# For collision (mirrors Player)
var prev_y: float = 0.0
var prev_frame_x: float = 0.0

# C stores these as 32-bit floats; the residual after subtracting dt 60 times
# decides whether the freeze lasts one extra frame. Round through a
# PackedFloat32Array to reproduce that exactly.
var _f32_buf := PackedFloat32Array([0.0])


func _f32(v: float) -> float:
	_f32_buf[0] = v
	return _f32_buf[0]


func _init(px: float = 0.0, py: float = 0.0, sx: float = 0.0) -> void:
	rect = Rect2(px, py, Defines.TILE_SIZE, Defines.TILE_SIZE)
	speed_x = sx
	vy = 0.0
	facing = 1 if sx >= 0.0 else -1
	health = 100.0
	player_detected = false
	last_known_pos = Vector2.ZERO
	memory_timer = 0.0
	has_memory = false
	on_ground = false
	is_aggro = false
	detect_timer = 0.0
	is_dead = false
	turn_wait_timer = 0.0


func check_edge(platforms: Array[Rect2]) -> bool:
	var start_x: float = rect.position.x + rect.size.x if facing == 1 else rect.position.x
	var start_y: float = rect.position.y

	var dir_x: float = facing * 0.707
	var dir_y: float = 0.707

	for s in range(1, EDGE_RAY_STEPS + 1):
		var t: float = (EDGE_RAY_LENGTH / float(EDGE_RAY_STEPS)) * float(s)
		var px: float = start_x + dir_x * t
		var py: float = start_y + dir_y * t
		for platform in platforms:
			if platform.has_point(Vector2(px, py)):
				return false

	return true


func check_wall_ahead(platforms: Array[Rect2], level_width: float) -> bool:
	# World borders count as walls. Detect with up to one tile of clearance
	# left, matching the anticipatory ledge check.
	if facing == 1:
		if rect.position.x + rect.size.x + Defines.TILE_SIZE >= level_width:
			return true
	elif rect.position.x - Defines.TILE_SIZE <= 0.0:
		return true

	# Probe the one-tile band in front of the runner at its own height. Floors
	# sit directly below the hitbox and do not overlap this band, so only
	# walls and raised terrain match.
	var probe := Rect2(
		rect.position.x + rect.size.x if facing == 1 else rect.position.x - Defines.TILE_SIZE,
		rect.position.y,
		Defines.TILE_SIZE,
		rect.size.y
	)
	for platform in platforms:
		if probe.intersects(platform):
			return true
	return false


func _blocked_ahead(platforms: Array[Rect2], level_width: float) -> bool:
	return check_wall_ahead(platforms, level_width) or check_edge(platforms)


func detect_player(player: Player) -> bool:
	var dx: float = (player.x + 20.0) - (rect.position.x + rect.size.x / 2.0)
	var dy: float = (player.y + 20.0) - (rect.position.y + rect.size.y / 2.0)
	var dist: float = sqrt(dx * dx + dy * dy)
	var detect_range: float = (
		Defines.RUNNER_DETECT_RANGE * 2.0
		if is_aggro
		else Defines.RUNNER_DETECT_RANGE
	)
	return dist <= detect_range


func update(player: Player, dt: float, level_width: float, platforms: Array[Rect2]) -> void:
	if is_dead:
		return

	# Resolve player contact before the AI state machine so the runner can be
	# stomped in every state, including while frozen in Alert (yellow). This
	# used to run at the end of update(), so the Alert early-return skipped it
	# entirely and the player passed through a frozen runner.
	if _resolve_player_contact(player):
		return

	var was_detected: bool = player_detected
	player_detected = detect_player(player)

	if player_detected:
		last_known_pos = Vector2(player.x, player.y)
		memory_timer = Defines.RUNNER_MEMORY_TIME
		has_memory = true

	if player_detected and not was_detected:
		detect_timer = 1.0

	# Freeze de realization. Only stall the AI: gravity and integration are
	# handled once by the shared pipeline in Game._physics_process, so runners
	# fall at the same rate as the player. (The C original applied its own
	# extra gravity here and integrated position a second time, which made
	# runners plummet at 5x gravity while frozen.)
	if detect_timer > 0.0:
		detect_timer = _f32(detect_timer - dt)
		# Returning early only stalls the AI. The shared physics pipeline in
		# Game._physics_process still advances rect.position by speed_x, so the
		# body kept sliding during Alert. Zero it to actually hold still.
		speed_x = 0.0
		return

	if has_memory and not player_detected:
		memory_timer = _f32(memory_timer - dt)
		if memory_timer <= 0.0:
			has_memory = false

	if detect_timer <= 0.0 and player_detected:
		is_aggro = true
	if not player_detected and not has_memory:
		is_aggro = false

	if player_detected or has_memory:
		# Chasing overrides any turn pause; re-evaluate once patrol resumes.
		turn_wait_timer = 0.0

		var target_x: float = player.x if player_detected else last_known_pos.x
		var target_y: float = player.y if player_detected else last_known_pos.y

		var dx: float = target_x - rect.position.x
		var _dy: float = target_y - rect.position.y

		speed_x = Defines.RUNNER_SPEED * 1.5 if dx > 0.0 else -Defines.RUNNER_SPEED * 1.5
		facing = 1 if dx > 0.0 else -1

		if not player_detected and has_memory and absf(dx) < 20.0:
			has_memory = false

		if target_y < rect.position.y - 20.0 and on_ground:
			vy = -(Defines.TILE_SIZE * 12.5)
	else:
		if turn_wait_timer > 0.0:
			# Stand still and wait. When the pause ends, turn around and resume
			# only if the new direction is walkable; otherwise keep alternating
			# facing every TURN_WAIT_TIME instead of flipping every frame.
			turn_wait_timer -= dt
			speed_x = 0.0
			if turn_wait_timer <= 0.0:
				turn_wait_timer = 0.0
				facing *= -1
				if on_ground and _blocked_ahead(platforms, level_width):
					turn_wait_timer = TURN_WAIT_TIME
				else:
					speed_x = Defines.RUNNER_SPEED * facing
		else:
			# Stop with one tile of clearance left before a ledge or a wall,
			# wait, and only then turn around. Detecting walls a tile early
			# avoids bumping into them, and the pause prevents rapid
			# flip-flopping where no direction is walkable.
			if on_ground and _blocked_ahead(platforms, level_width):
				speed_x = 0.0
				turn_wait_timer = TURN_WAIT_TIME
			# Fallback: collision already zeroed speed_x against a wall. The
			# old code turned instantly; pause for the same TURN_WAIT_TIME.
			elif on_ground and speed_x == 0.0:
				speed_x = 0.0
				turn_wait_timer = TURN_WAIT_TIME

	# Turn at the level bounds only when actually moving outward. The C code
	# reversed unconditionally, which sent left-edge spawns off the map and
	# made runners resting on the right edge flip direction every frame
	# (so they jittered in place instead of patrolling).
	var moving_out: bool = (
		(rect.position.x <= 0.001 and speed_x < 0.0)
		or (rect.position.x + rect.size.x >= level_width - 0.001 and speed_x > 0.0)
	)
	if moving_out:
		speed_x *= -1.0
		facing = 1 if speed_x > 0.0 else -1


func _resolve_player_contact(player: Player) -> bool:
	var player_rect := Rect2(player.x, player.y, Defines.TILE_SIZE, Defines.TILE_SIZE)
	if not player_rect.intersects(rect):
		return false

	var is_stomping: bool = (
		player.vy > 0.0
		and player.y + Defines.TILE_SIZE < rect.position.y + Defines.TILE_SIZE * 0.5
	)
	if is_stomping:
		is_dead = true
		player.vy = -(Defines.TILE_SIZE * 10.0) * 0.5
	else:
		player.respawn()

	return is_dead


func take_damage(amount: float) -> void:
	health -= amount
	if health <= 0.0:
		is_dead = true
