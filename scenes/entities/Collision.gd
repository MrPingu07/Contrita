class_name Collision
extends RefCounted

## Mirror of Platformer/entities/collision.c.
## All routines operate on plain Rect2 / data objects, never on nodes.

# Push correction must always be able to outrun the player, otherwise holding a
# direction against a face can win the race. Twice the top movement speed.
const PUSH_MAX_SPEED: float = Defines.MOVE_SPEED * 2.0
const PUSH_MIN_SPEED: float = Defines.TILE_SIZE * 0.6
const PUSH_EASE_RATE: float = 100.0
const PUSH_CONTROL_TIME: float = 1.0
const PUSH_CONTROL_MIN: float = 0.25

# C stores positions as 32-bit floats; GDScript uses doubles. After a jump that
# returns to the exact takeoff altitude, the previous feet can land on
# 75.00000000000001 instead of 75.0, which would fail the strict one-way check
# and let the player fall through the platform. Half a pixel of tolerance
# absorbs that drift without changing gameplay.
const LAND_EPSILON: float = 0.5
const SIDE_CONTACT_EPSILON: float = 0.01
# A push only starts when the overlap is a real area, not just two rectangles
# touching at a face (Godot's Rect2.intersects() counts touching).
const PUSH_OVERLAP_EPSILON: float = 0.01


static func _player_box(p: Player) -> Array:
	var player_h: float = Defines.TILE_SIZE * 0.5 if p.is_crouching else Defines.TILE_SIZE
	var player_w: float = Defines.TILE_SIZE * 1.25 if p.is_crouching else Defines.TILE_SIZE
	var offset_x: float = -Defines.TILE_SIZE * 0.125 if p.is_crouching else 0.0
	return [player_h, player_w, offset_x]


static func resolve_environment_collisions(p: Player, platforms: Array[Rect2]) -> void:
	var dims := _player_box(p)
	var player_h: float = dims[0]
	var player_w: float = dims[1]
	var offset_x: float = dims[2]

	for i in range(platforms.size()):
		var platform: Rect2 = platforms[i]
		var player_rect := Rect2(
			p.x + offset_x, p.y + (Defines.TILE_SIZE - player_h), player_w, player_h
		)

		if p.vy < 0.0:
			continue
		if not player_rect.intersects(platform):
			continue
		if p.prev_y + Defines.TILE_SIZE > platform.position.y + LAND_EPSILON:
			continue

		var overlap: float = (
			minf(
				player_rect.position.x + player_rect.size.x,
				platform.position.x + platform.size.x
			)
			- maxf(player_rect.position.x, platform.position.x)
		)

		# Any positive overlap supports the player. The old 4px minimum let a
		# player standing on the very edge fall straight through the tile.
		if overlap <= 0.0:
			continue

		p.y = platform.position.y - player_h - (Defines.TILE_SIZE - player_h)
		p.vy = 0.0
		p.on_ground = true
		p.ground_platform_index = i


static func resolve_moving_platform_collisions(
	p: Player,
	groups: Array[MovingPlatformGroup],
	platforms: Array[MovingPlatform],
	index_offset: int,
	prev_ground_platform_index: int
) -> void:
	var dims := _player_box(p)
	var player_h: float = dims[0]
	var player_w: float = dims[1]
	var offset_x: float = dims[2]

	var prev_ground_tile: int = prev_ground_platform_index - index_offset

	# --- Pass 1: one-way landing, resolved against whole groups ---
	# Merging at load time means the player can never catch an internal tile
	# boundary, and the landing test matches the static one-way tiles.
	for group in groups:
		var rep: MovingPlatform = platforms[group.first_tile]
		var rect: Rect2 = group.get_rect(platforms)
		var player_rect := Rect2(
			p.x + offset_x, p.y + (Defines.TILE_SIZE - player_h), player_w, player_h
		)

		if p.vy < 0.0 or not player_rect.intersects(rect):
			continue

		var already_on_this: bool = false
		if prev_ground_tile >= 0 and prev_ground_tile < platforms.size():
			var prior: MovingPlatform = platforms[prev_ground_tile]
			already_on_this = (
				absf(prior.rect.position.y - rep.rect.position.y) < 0.5
				and absf(prior.delta.x - rep.delta.x) < 0.1
				and absf(prior.delta.y - rep.delta.y) < 0.1
			)

		if not already_on_this:
			var prev_rect: Rect2 = group.get_prev_rect(platforms)
			if p.prev_y + Defines.TILE_SIZE > prev_rect.position.y + LAND_EPSILON:
				continue

		var overlap: float = (
			minf(player_rect.position.x + player_rect.size.x, rect.position.x + rect.size.x)
			- maxf(player_rect.position.x, rect.position.x)
		)
		# Any positive overlap supports the player, including a sliver at the
		# platform edge (the old 4px minimum dropped them through it).
		if overlap <= 0.0:
			continue

		p.y = rect.position.y - player_h - (Defines.TILE_SIZE - player_h)
		p.vy = 0.0
		p.on_ground = true
		p.ground_platform_index = index_offset + group.first_tile

	# --- Pass 2: side blocking, using the static-tile crossing rule ---
	# The old code resolved by minimum penetration: any slight overlap (for
	# example while jumping up through a one-way platform) teleported the
	# player to the nearest outer edge. Instead, only block when the player
	# crossed an exposed side face this frame, comparing against the
	# platform's previous rect. This still blocks and pushes when the platform
	# itself moves into the player, but the correction is only the distance
	# actually crossed, never half the platform width.
	var standing_group: int = -1
	var gl: int = p.ground_platform_index - index_offset
	if gl >= 0 and gl < platforms.size():
		for g in range(groups.size()):
			if groups[g].contains_tile(gl):
				standing_group = g
				break

	for g in range(groups.size()):
		if g == standing_group:
			continue

		var rect: Rect2 = groups[g].get_rect(platforms)
		var prev_rect: Rect2 = groups[g].get_prev_rect(platforms)
		var player_rect := Rect2(
			p.x + offset_x, p.y + (Defines.TILE_SIZE - player_h), player_w, player_h
		)
		if not player_rect.intersects(rect):
			continue

		# Already standing on / landing on the top: no side resolution.
		if player_rect.position.y + player_h <= rect.position.y + Defines.TILE_SIZE * 0.2:
			continue

		# Use the player's world position from before the ridden platform
		# shifted them: platform drag is not the player's own movement here.
		# A tiny tolerance keeps exact edge contact (the player was clamped to
		# the face last frame while the platform moved) from being read as
		# "already inside" and letting a held direction tunnel through.
		var prev_right: float = p.prev_world_x + offset_x + player_w
		var curr_right: float = p.x + offset_x + player_w
		if (
			prev_right <= prev_rect.position.x + SIDE_CONTACT_EPSILON
			and curr_right > rect.position.x
		):
			p.x = rect.position.x - player_w - offset_x
			if p.vx > 0.0:
				p.vx = 0.0

		var prev_left: float = p.prev_world_x + offset_x
		var curr_left: float = p.x + offset_x
		var right_x: float = rect.position.x + rect.size.x
		if (
			prev_left >= prev_rect.position.x + prev_rect.size.x - SIDE_CONTACT_EPSILON
			and curr_left < right_x
		):
			p.x = right_x - offset_x
			if p.vx < 0.0:
				p.vx = 0.0

		# Grounded overlap is resolved by the shared push in
		# resolve_horizontal_collisions(), exactly like a static tile. A moving
		# platform can envelop the player without ever crossing an outer face
		# (for example descending around them); that push moves the player out
		# gradually instead of teleporting them to the nearest edge.


static func resolve_rect_collision(
	rect: Rect2,
	vy: float,
	platform: Rect2,
	on_ground: bool
) -> Dictionary:
	if (
		vy >= 0.0
		and rect.intersects(platform)
		and rect.position.y + rect.size.y <= platform.position.y + 20.0
	):
		rect.position.y = platform.position.y - rect.size.y
		vy = 0.0
		on_ground = true
	return {"rect": rect, "vy": vy, "on_ground": on_ground}


static func resolve_bullet_hittable_collisions(
	runners: Array[Runner],
	bullets: Array
) -> void:
	for runner in runners:
		if runner.is_dead:
			continue
		for bullet in bullets:
			if not bullet.is_active:
				continue
			if _circle_intersects_rect(bullet.position, bullet.radius, runner.rect):
				runner.health -= bullet.damage
				bullet.is_active = false
				if runner.health <= 0.0:
					runner.is_dead = true


static func _circle_intersects_rect(center: Vector2, radius: float, rect: Rect2) -> bool:
	var closest := Vector2(
		clampf(center.x, rect.position.x, rect.position.x + rect.size.x),
		clampf(center.y, rect.position.y, rect.position.y + rect.size.y)
	)
	return center.distance_squared_to(closest) <= radius * radius


static func resolve_horizontal_collisions(
	p: Player,
	platforms: Array[PlatformTile],
	dt: float,
	moving_groups: Array[MovingPlatformGroup],
	moving_platforms: Array[MovingPlatform],
	moving_index_offset: int
) -> void:
	var dims := _player_box(p)
	var player_h: float = dims[0]
	var player_w: float = dims[1]
	var offset_x: float = dims[2]
	var player_rect := Rect2(
		p.x + offset_x, p.y + (Defines.TILE_SIZE - player_h), player_w, player_h
	)

	# Re-evaluate the push every frame. Previously the lock persisted for one
	# extra frame after the player was already clear, so the correction kept
	# moving them another whole step past the face. Clearing it here means the
	# force only exists while something actually overlaps.
	p.push_locked = false

	var push_needed: bool = false

	for i in range(platforms.size()):
		var tile: PlatformTile = platforms[i]
		var platform: Rect2 = tile.rect

		# Cheap reject: the detailed checks below all require an overlap.
		player_rect = Rect2(
			p.x + offset_x, p.y + (Defines.TILE_SIZE - player_h), player_w, player_h
		)
		if not player_rect.intersects(platform):
			continue

		# The loader already computed which faces are exposed.
		var has_left: bool = not tile.wall_left
		var has_right: bool = not tile.wall_right

		if not has_left:
			var wall_x: float = platform.position.x
			var prev_right: float = p.prev_frame_x + offset_x + player_w
			var curr_right: float = p.x + offset_x + player_w

			if (
				prev_right <= wall_x
				and curr_right > wall_x
				and player_rect.intersects(platform)
			):
				p.x = wall_x - player_w - offset_x
				if p.vx > 0.0:
					p.vx = 0.0

		if not has_right:
			var wall_x: float = platform.position.x + platform.size.x
			var prev_left: float = p.prev_frame_x + offset_x
			var curr_left: float = p.x + offset_x

			if (
				prev_left >= wall_x
				and curr_left < wall_x
				and player_rect.intersects(platform)
			):
				p.x = wall_x - offset_x
				if p.vx < 0.0:
					p.vx = 0.0

		player_rect = Rect2(
			p.x + offset_x, p.y + (Defines.TILE_SIZE - player_h), player_w, player_h
		)

		if p.on_ground and _overlaps_deeply(player_rect, platform):
			push_needed = true

	# Moving platforms feed the exact same push state as static tiles. A whole
	# platform (merged group) can envelop a grounded player without the player
	# ever crossing one of its outer faces, for example when it descends around
	# them or slides in while they stand still. The push resolves along the
	# shortest path that actually leaves every collider, then the shared ease
	# below moves the player out gradually.
	if p.on_ground and not push_needed and not moving_groups.is_empty():
		var standing_group: int = -1
		var gl: int = p.ground_platform_index - moving_index_offset
		if gl >= 0 and gl < moving_platforms.size():
			for g in range(moving_groups.size()):
				if moving_groups[g].contains_tile(gl):
					standing_group = g
					break

		for g in range(moving_groups.size()):
			if g == standing_group:
				continue

			var rect: Rect2 = moving_groups[g].get_rect(moving_platforms)
			player_rect = Rect2(
				p.x + offset_x, p.y + (Defines.TILE_SIZE - player_h), player_w, player_h
			)
			if not _overlaps_deeply(player_rect, rect):
				continue

			# Standing on / landing on the top is not a side overlap.
			if player_rect.position.y + player_h <= rect.position.y + Defines.TILE_SIZE * 0.2:
				continue

			push_needed = true
			break

	if push_needed or p.push_engaged:
		player_rect = Rect2(
			p.x + offset_x, p.y + (Defines.TILE_SIZE - player_h), player_w, player_h
		)
		var blockers: Array[Rect2] = []
		blockers.resize(platforms.size() + moving_groups.size())
		for i in range(platforms.size()):
			blockers[i] = platforms[i].rect
		for g in range(moving_groups.size()):
			blockers[platforms.size() + g] = moving_groups[g].get_rect(moving_platforms)

		if p.push_engaged:
			# Already pushing: keep the same escape direction and keep going
			# until nothing overlaps, even if the push left the ground.
			p.push_locked = false
			for blocker in blockers:
				if _overlaps_deeply(player_rect, blocker):
					p.push_locked = true
					break
			if not p.push_locked:
				p.push_engaged = false
		else:
			var escape_dir: Vector2 = _shortest_free_escape(player_rect, blockers)
			if escape_dir != Vector2.ZERO:
				p.push_dir = escape_dir
				p.push_engaged = true
				p.push_locked = true

	if p.push_locked:
		var target_vel: Vector2 = p.push_dir * PUSH_MAX_SPEED
		p.push_vel += (target_vel - p.push_vel) * PUSH_EASE_RATE * dt
		# The ease must never overshoot the correction speed (the raw formula
		# exceeds 1.0 per frame at 60 fps). Clamping keeps the push a steady
		# glide at PUSH_MAX_SPEED instead of a faster lurch.
		p.push_vel.x = clampf(p.push_vel.x, -PUSH_MAX_SPEED, PUSH_MAX_SPEED)
		p.push_vel.y = clampf(p.push_vel.y, -PUSH_MAX_SPEED, PUSH_MAX_SPEED)
		p.x += p.push_vel.x * dt
		p.y += p.push_vel.y * dt

		# A vertical correction would be immediately cancelled by gravity, so
		# clear fall speed for the duration of the push.
		if p.push_dir.y != 0.0:
			p.vy = 0.0

		p.push_timer += dt
		var t: float = p.push_timer / PUSH_CONTROL_TIME
		if t > 1.0:
			t = 1.0
		p.accel_factor = PUSH_CONTROL_MIN * (1.0 - t * t)

		# Losing input control only makes sense for a horizontal shove.
		if p.push_dir.x != 0.0:
			var max_allowed_speed: float = Defines.MOVE_SPEED * p.accel_factor
			if p.vx > max_allowed_speed:
				p.vx = max_allowed_speed
			if p.vx < -max_allowed_speed:
				p.vx = -max_allowed_speed

	if not p.push_locked:
		p.push_timer = 0.0
		p.accel_factor = 1.0
		p.push_vel = Vector2.ZERO
		p.push_engaged = false


static func _overlaps_deeply(a: Rect2, b: Rect2) -> bool:
	var overlap_x: float = (
		minf(a.position.x + a.size.x, b.position.x + b.size.x)
		- maxf(a.position.x, b.position.x)
	)
	var overlap_y: float = (
		minf(a.position.y + a.size.y, b.position.y + b.size.y)
		- maxf(a.position.y, b.position.y)
	)
	return overlap_x > PUSH_OVERLAP_EPSILON and overlap_y > PUSH_OVERLAP_EPSILON


static func _shortest_free_escape(player_rect: Rect2, blockers: Array[Rect2]) -> Vector2:
	# Pick the shortest displacement that clears every collider, not just the
	# one being pushed from. Directions are tried in the tie-priority order
	# Up > Left > Right > Down, and strict comparison keeps the earlier one on
	# equal distances.
	var best_direction: Vector2 = Vector2.ZERO
	var best_distance: float = INF

	for direction in [Vector2.UP, Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN]:
		var distance: float = 0.0
		for blocker in blockers:
			if not _overlaps_deeply(player_rect, blocker):
				continue
			if direction == Vector2.UP:
				distance = maxf(
					distance,
					player_rect.position.y + player_rect.size.y - blocker.position.y
				)
			elif direction == Vector2.LEFT:
				distance = maxf(
					distance,
					player_rect.position.x + player_rect.size.x - blocker.position.x
				)
			elif direction == Vector2.RIGHT:
				distance = maxf(
					distance,
					blocker.position.x + blocker.size.x - player_rect.position.x
				)
			else:
				distance = maxf(
					distance,
					blocker.position.y + blocker.size.y - player_rect.position.y
				)

		if distance <= PUSH_OVERLAP_EPSILON or distance >= best_distance:
			continue

		# A direction is only valid if the shifted player is actually free.
		# This rejects pushing up through the rest of a wall, or down into the
		# floor, even when those directions are geometrically shortest.
		var moved := Rect2(
			player_rect.position + direction * (distance + PUSH_OVERLAP_EPSILON),
			player_rect.size
		)
		var clear: bool = true
		for blocker in blockers:
			if _overlaps_deeply(moved, blocker):
				clear = false
				break

		if clear:
			best_distance = distance
			best_direction = direction

	return best_direction



static func player_is_buried(p: Player, platforms: Array[Rect2]) -> bool:
	# Deliberately ignores crouch: the check always uses the standing 25x25
	# body. Crouching could otherwise shrink the box enough to dodge the check,
	# or widen it enough to fail it.
	var player_rect := Rect2(
		p.x, p.y, Defines.TILE_SIZE, Defines.TILE_SIZE
	)

	var left_probe := Rect2(
		player_rect.position.x - 1.0,
		player_rect.position.y + 1.0,
		1.0,
		player_rect.size.y - 2.0
	)
	var right_probe := Rect2(
		player_rect.position.x + player_rect.size.x,
		player_rect.position.y + 1.0,
		1.0,
		player_rect.size.y - 2.0
	)
	var top_probe := Rect2(
		player_rect.position.x + 1.0,
		player_rect.position.y - 1.0,
		player_rect.size.x - 2.0,
		1.0
	)
	var bottom_probe := Rect2(
		player_rect.position.x + 1.0,
		player_rect.position.y + player_rect.size.y,
		player_rect.size.x - 2.0,
		1.0
	)

	var left: bool = false
	var right: bool = false
	var top: bool = false
	var bottom: bool = false

	for platform in platforms:
		if not left and left_probe.intersects(platform):
			left = true
		if not right and right_probe.intersects(platform):
			right = true
		if not top and top_probe.intersects(platform):
			top = true
		if not bottom and bottom_probe.intersects(platform):
			bottom = true

	return left and right and top and bottom


# ============================================================================
# Runner collision (mirrors Player)
# ============================================================================

static func resolve_runner_environment_collisions(
	r: Runner,
	platforms: Array[Rect2]
) -> void:
	var runner_h: float = Defines.TILE_SIZE
	var runner_w: float = Defines.TILE_SIZE

	for platform in platforms:
		var runner_rect := Rect2(r.rect.position.x, r.rect.position.y, runner_w, runner_h)

		if r.vy < 0.0:
			continue
		if not runner_rect.intersects(platform):
			continue
		if r.prev_y + Defines.TILE_SIZE > platform.position.y + LAND_EPSILON:
			continue

		var overlap: float = (
			minf(
				runner_rect.position.x + runner_rect.size.x,
				platform.position.x + platform.size.x
			)
			- maxf(runner_rect.position.x, platform.position.x)
		)

		if overlap < 4.0:
			continue

		r.rect.position.y = platform.position.y - runner_h
		r.vy = 0.0
		r.on_ground = true


static func resolve_runner_moving_platform_collisions(
	r: Runner,
	platforms: Array[MovingPlatform],
	_index_offset: int
) -> void:
	var runner_h: float = Defines.TILE_SIZE
	var runner_w: float = Defines.TILE_SIZE

	for platform in platforms:
		var rect: Rect2 = platform.rect
		var runner_rect := Rect2(r.rect.position.x, r.rect.position.y, runner_w, runner_h)

		var prev_platform_y: float = rect.position.y - platform.delta.y

		if (
			r.vy >= 0.0
			and runner_rect.intersects(rect)
			and runner_rect.position.y + runner_h
				<= rect.position.y + Defines.TILE_SIZE * 0.75
			and r.prev_y + runner_h <= prev_platform_y
		):
			r.rect.position.y = rect.position.y - runner_h
			r.vy = 0.0
			r.on_ground = true


static func resolve_runner_horizontal_collisions(
	r: Runner,
	platforms: Array[PlatformTile]
) -> void:
	var runner_h: float = Defines.TILE_SIZE
	var runner_w: float = Defines.TILE_SIZE
	var runner_rect := Rect2(r.rect.position.x, r.rect.position.y, runner_w, runner_h)

	for i in range(platforms.size()):
		var tile: PlatformTile = platforms[i]
		var platform: Rect2 = tile.rect

		runner_rect = Rect2(r.rect.position.x, r.rect.position.y, runner_w, runner_h)
		if not runner_rect.intersects(platform):
			continue

		var has_left: bool = not tile.wall_left
		var has_right: bool = not tile.wall_right

		if not has_left:
			var wall_x: float = platform.position.x
			var prev_right: float = r.prev_frame_x + runner_w
			var curr_right: float = r.rect.position.x + runner_w

			if (
				prev_right <= wall_x
				and curr_right > wall_x
				and runner_rect.intersects(platform)
			):
				r.rect.position.x = wall_x - runner_w
				if r.speed_x > 0.0:
					r.speed_x = 0.0

		if not has_right:
			var wall_x: float = platform.position.x + platform.size.x
			var prev_left: float = r.prev_frame_x
			var curr_left: float = r.rect.position.x

			if (
				prev_left >= wall_x
				and curr_left < wall_x
				and runner_rect.intersects(platform)
			):
				r.rect.position.x = wall_x
				if r.speed_x < 0.0:
					r.speed_x = 0.0

		runner_rect = Rect2(r.rect.position.x, r.rect.position.y, runner_w, runner_h)
