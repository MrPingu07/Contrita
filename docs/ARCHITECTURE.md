# Architecture Documentation

Ported from the C engine at `/home/jdmr/Proyectos/Platformer`.
The gameplay layer is a direct, data-oriented transcription: no physics engine,
no per-entity nodes, no signals. Godot only provides the window, input, scene
switching and immediate-mode drawing.

---

## Overview

- **Physics**: manual axis-separated pipeline (X → gravity → Y → collisions)
- **Collision**: plain `Rect2` arrays with C's exact algorithms
- **Data-driven**: levels are `.txt` files with metadata headers + tile grids
- **Zero-heap gameplay**: fixed-size bullet/drop pools, flat entity arrays
- **Rendering**: immediate-mode `_draw()` with primitives (same as Raylib)
- **Resolution**: window is sized in integer multiples of `BASE_HEIGHT=240`;
  there is no low-resolution render target and no stretch

---

## Project Layout

```
.
├── assets/
│   ├── levels/             # .txt levels (shipped, end-user format)
│   └── tilesets/           # per-pack tiles/enemies/player/bullets atlases
├── levels_src/             # .tscn visual authoring scenes (dev format)
├── addons/level_editor/    # editor plugin + entity placement scenes
├── tools/                  # headless level converter CLI
├── autoloads/
│   ├── SceneManager.gd     # minimal scene dispatcher
│   ├── LevelParser.gd      # .txt/.tscn -> LevelData (no TileMap at runtime)
│   ├── ResolutionManager.gd# window sizing + aspect/window mode
│   └── GameData.gd         # cross-scene data (current level)
├── scripts/
│   ├── defines.gd          # every constant from defines.h
│   ├── platform_tile.gd    # PlatformTile
│   ├── exit_tile.gd        # ExitTile
│   ├── level_data.gd       # LevelData
│   ├── level_codec.gd      # canonical .txt parse/encode
│   ├── level_source.gd     # authoring scene root
│   ├── level_entity.gd     # editor-only placement marker
│   ├── player_animator.gd  # player sprite state machine
│   └── game_camera.gd      # camera.c
├── resources/
│   ├── Weapon.gd           # weapon_create + fire functions
│   └── level_tileset.tres  # shared authoring TileSet
├── scenes/
│   ├── entities/
│   │   ├── Player.gd       # player.c
│   │   ├── Runner.gd       # runner.c
│   │   ├── Box.gd          # box.c
│   │   ├── Bullet.gd       # bullet.c
│   │   ├── Drop.gd         # drop.c
│   │   ├── MovingPlatform.gd
│   │   └── Collision.gd    # collision.c
│   ├── Game.gd/.tscn       # game_init/game_update/game_render
│   ├── Menu.gd/.tscn       # menu.c
│   ├── LevelSelect.gd/.tscn
│   ├── ui/GameOverlay.gd   # HUD + pause canvas
│   └── Main.gd/.tscn       # boot -> Menu
└── docs/
```

See `docs/LEVEL_AUTHORING.md` for the `.tscn` ↔ `.txt` workflow.


All entity classes are `RefCounted` data holders (`class_name` used only for
typing, never instantiated as scenes).

---

## Core Systems

### SceneManager (autoload)
Minimal dispatcher. Frees the current scene and defers the new one; calls
`init(data)` if the new scene defines it.

```gdscript
SceneManager.change_scene("res://scenes/Game.tscn",
    {"level_file": "res://assets/levels/level1.txt"})
```

### LevelParser (autoload)
`load_level(path) -> LevelData`. Thin facade over `LevelCodec` and
`LevelSceneIO`:
- `.txt` files are decoded by `LevelCodec.parse()` (headers + tile grid) into
  `LevelData` exactly like `level_loader.c`.
- `.tscn` authoring scenes are decoded by `LevelSceneIO.load_scene()` for
  editor previews (F6 on `levels_src/*.tscn`). Exported builds still use `.txt`.
- `LevelCodec.encode()` writes a `LevelData` back to canonical `.txt`; the
  authoring tools use it so runtime loading and export share one format.
- Recognized headers: `tileset` (alias `level`), `win`, `music`,
  `enemy_tileset` (alias `enemies`), `player_tileset` (alias `player`),
  `bullet_tileset` (alias `bullets`), `background1`..`background5`, `exit:N`,
  `moving:N`. Unknown `key=value` headers are preserved in
  `LevelData.extra_headers`.
- maps the 70-entry material token table to sprite indices
- turns `M` tiles into `MovingPlatform`s matched to `moving:N` by parse order
- resolves moving paths (header offset + spawn position)
- computes exposed `wall_left` / `wall_right` per tile

### ResolutionManager (autoload)
Mirrors `resolution.c`:
- integer scale = `monitor_height / 240` (reduced until the width fits)
- windowed: `baseW*scale x 240*scale`, centered
- borderless: monitor size, undecorated at (0,0)
- fullscreen: monitor size + fullscreen mode

The root `Window.size` is assigned directly (not `window_set_size`) because
that is what keeps the viewport in sync with the OS window and therefore keeps
1 world unit == 1 screen pixel, exactly like Raylib.

In headless mode the framebuffer is 64×64, so `get_viewport_size()` returns
1280×720 to keep camera deadzones and logic bounds meaningful.

### GameData (autoload)
Persists `current_level` between menu/level-select/game.

---

## Game Loop (`Game._physics_process`)

Mirrors `game_update_world()` in this exact order:

```
player.prevFrameX/Y = player.x/y
if riding a moving platform: apply that platform's last delta to x/y and prev
moving_platforms_update()
if paused: handle pause input, return
build static rects and static+moving rects
player_handle_input()
player_integrate_x()          (clamped to level width)
prevGroundPlatformIndex = groundPlatformIndex
wasGroundedLastFrame = onGround
onGround = false; groundPlatformIndex = -1
player_apply_gravity()
prevY = y
player_integrate_y()
resolve_environment_collisions(static)
resolve_moving_platform_collisions(prevGroundPlatformIndex)
resolve_horizontal_collisions(static)
if onGround and buried: respawn
if y > levelHeight: respawn
player_handle_combat(); bullets_update()
drops_update(); drops_collect()
snapshot alive runners
resolve_bullet_hittable_collisions()
for runners inside camera logic bounds:
    prevFrameX/prevY
    runner_update()
    kill counting + drop spawn
    if y > levelHeight: dead
    x += speedX*dt; vy += GRAVITY*dt; y += vy*dt
    onGround = false
    resolve_runner_environment / moving / horizontal
    resolve boxes (vertical only)
exits + win condition -> load next level
camera_update()
```

Pause input is event-driven (`_unhandled_input`) instead of polled; everything
else is polled from input actions with the same key bindings as the C build.

---

## Physics Pipeline (Player)

1. `handle_input()` → vx, vy (jump), isCrouching, aiming
2. `integrate_x()` → x, clamped to `[0, levelWidth - TILE_SIZE]`
3. `apply_gravity()` → vy, clamped to `MAX_FALL_SPEED`
4. `integrate_y()` → y
5. static vertical collision (one-way from above, uses `prevY`)
6. moving platform vertical + lateral collision
7. horizontal collision (exposed faces only)
8. buried / out-of-level respawn

**Constants** (from `defines.h`):
```
TILE_SIZE        = 25.0
MOVE_SPEED       = 187.5   (TILE_SIZE * 7.5)
ACCELERATION     = 1250.0  (TILE_SIZE * 50)
AIR_ACCELERATION = 250.0   (TILE_SIZE * 10)
FRICTION         = 875.0   (TILE_SIZE * 35)
AIR_FRICTION     = 187.5   (TILE_SIZE * 7.5)
GRAVITY          = 500.0   (TILE_SIZE * 20)
JUMP_FORCE       = -250.0  (TILE_SIZE * -10)
MAX_FALL_SPEED   = 1250.0  (TILE_SIZE * 50)
CAMERA_ZOOM      = 1.6     (40 / TILE_SIZE)
```

---

## Collision Model

### Static Platforms (One-Way from Above)
- Landing only while `vy >= 0` and `prevY + TILE_SIZE <= platform.y`
- Requires ≥4px horizontal overlap
- Snap: `y = platform.y - TILE_SIZE`, `vy = 0`

### Horizontal Collision (Exposed Faces Only)
- A tile blocks on a side only when no same-row neighbor occupies that side
- Crossing is detected with `prevFrameX` vs current x
- Grounded overlap activates `push_locked` (wall sticking): `push_vel` eases
  to `MOVE_SPEED * 2`, control decays to 25% over 1s, and the push is
  released the moment the player overlaps nothing

### Moving Platforms
- Contiguous same-row/same-motion tiles are merged once at load into
  `MovingPlatformGroup`s; collision always works on the group, never on the
  individual tiles, so the player cannot snag on internal boundaries
- Trapezoidal `t` motion (accel/decel), reversed at 0/1
- Rider drag applied before the platform update, using the previous delta
- Vertical landing mirrors the static one-way rule (`vy >= 0`, previous feet
  above the previous top with `LAND_EPSILON`, any positive horizontal overlap)
- Side faces block when the player crosses one of them, comparing the current
  position against the platform's previous rect. This includes a platform
  moving into the player, but the correction is only the distance actually
  crossed, never a snap to the nearest edge
- The comparison uses the player's pre-drag world position (`prevWorldX`), so
  the drag from a platform being ridden is not mistaken for the player's own
  movement against another platform. A small contact tolerance keeps a
  player clamped to a moving face from being treated as already inside, which
  would let a held direction tunnel through
- Side blocking applies regardless of vertical velocity (rising, still or
  falling). Passing through the underside of a one-way still works because a
  straight vertical traversal never crosses an outer side face
- A grounded player who ends up overlapping a moving platform without
  crossing a face (for example a platform descending around them) feeds the
  same gradual push used by static tiles. Airborne players are never pushed
  sideways this way, so one-way traversal stays passable

### Push Resolution
When a grounded player is embedded in static or moving geometry, the push
chooses the shortest displacement that leaves **every** collider, not just the
one being resolved. Directions are evaluated Up, Left, Right, Down and ties go
to the earlier one. A direction is discarded if the shifted player would still
overlap anything, which stops pushes from climbing through a wall or sinking
into the floor. The correction eases toward `MOVE_SPEED * 2` (twice the
player's top speed) and is clamped there, so it can never be outrun and never
lurches. A push latches on the first overlapping frame and keeps its chosen
direction until the player overlaps nothing at all, even if the push lifts them
off the ground; the force is cut the moment they are clear, so they stop
exactly on the contact face rather than taking an extra step.

### Buried Check
Four 1px probes (left/right/top/bottom) around the **standing** 25×25 body,
against all platforms, static and moving. Crouching never changes the box, so
crouching can neither dodge nor trigger the check. If all four touch geometry,
the player respawns.

---

## Entities

### Player
- 25×25 hitbox; crouch = 31.25×12.5 with a 0.125-tile left offset
- Two weapon slots; `Weapon` holds the C fire behavior
- 8-direction aim; W/S only aim vertically in the air
- Jump only when grounded and not crouching
- Stomping a runner: runner dies, player `vy = -125`
- Touching a runner otherwise (or getting shot): respawn

### Runner
```
PATROL → FREEZE (1s, gravity applies) → AGGRO → MEMORY (10s) → PATROL
```
- Detection range 5 tiles, doubles while aggro
- Edge ray (8 steps, 2 tiles, 45°): a grounded patroller stops at a ledge, waits
  2s, then turns around. Where no direction has ground (ground too narrow to
  patrol), it stands still and alternates facing every 2s.
- Wall probe: a grounded patroller also stops with one tile of clearance before
  a wall (platform tile or world border), waits 2s, then turns around.
- World borders match the player: `x` is hard-clamped to `[0, level_width]`.
- Jumps toward targets more than 20px above while grounded
- Health 100; bullets subtract `damage` and deactivate

### Box
- Solid for runner vertical collision
- `box_update()` exists but the C loop never calls it (kept for parity)

### MovingPlatform
- `t`/`tVelocity` trapezoidal profile; delta stored per frame
- Purely data; `Game` applies rider movement

### Bullet
- Fixed pool of 100 inactive structs
- `spawn_bullet` fills the first inactive slot
- Position integrated manually; lifetime counts down

### Drop
- Fixed pool of 32
- Spawn chance `min(5 + killCount, 80)%`
- Gravity 800, lands on platforms, collected by player overlap

---

## Rendering

`Game._draw()` reproduces `game_render_world()` one-to-one. When a tileset
pack is available, static tiles, moving platforms, runners, the player, and
bullets are drawn from atlases; otherwise the original colored primitives are
used as fallbacks. Boxes, drops, and exits remain primitives.

Colors for the fallback/state rendering: gray static tiles, green moving
platforms, brown boxes, bullets as circles, sky-blue drops with SG/FA/FT
labels, runners colored by AI state (yellow freeze / orange detected / purple
memory / red patrol), white or black exit depending on `win=kill_all`, blue
player.

Tileset packs live in `assets/tilesets/<name>/` (`tiles.png`, `enemies.png`,
`player.png`, `bullets.png`) and are selected by the level headers, defaulting
to the level `tileset` pack and then to `assets/tilesets/default/`. See
`docs/LEVEL_AUTHORING.md` for the full header and atlas conventions.

`background1`..`background5` add screen-space parallax layers drawn behind the
world from `assets/backgrounds/<name>.png`. Layers use automatic horizontal
depth factors; layers 2–5 additionally track the camera's vertical depth in
the level while layer 1 stays screen-bound. Filtering is per layer (nearest by
default, `-bilinear` suffix to smooth). See `docs/LEVEL_AUTHORING.md`.

`PlayerAnimator` selects animation rows from the player's movement, ground,
firing, landing, and crouch state, then advances frames at the per-animation
FPS declared in `docs/LEVEL_AUTHORING.md`. Rendering reads the animation row
and frame from that state machine; legacy 2-frame player sheets still work.

`GameOverlay` draws the HUD (`WEAPON: ...` at 20,20 and the controls hint at
20,450) and the pause canvas (75% of the screen, same options and sizes as C).

---

## Data-Driven Level Format

```
tileset=forest
enemy_tileset=forest
player_tileset=forest
bullet_tileset=forest
background1=sky
background2=mountains
win=kill_all
exit:0=level2.txt
moving:0=-30,0,3,0.5,1,9
---
....P....
88888888.
=........
```

| Token | Entity |
|-------|--------|
| `.`   | Air |
| `P`   | Player spawn |
| `1-9` | Solid tile (material 0, numpad variants) |
| `a-i, k-s, u-z, A,C,D,G,H,I,J,K,L,N,O,Q` | Solid tiles (materials 1–4) |
| `T,U,V,W, X,Y,Z,0, +,-,*,/, (,),[,], {,},<,>` | U-shaped tiles, opening left/right/down/up |
| `=, j, t, F, S` | Isolated tile, one per material |
| `=`   | Isolated tile |
| `B`   | Destructible box |
| `R`   | Runner |
| `M`   | Moving platform (`moving:N` by parse order) |
| `E`   | Exit tile |

---

## Verification

- `--headless --import` must finish without script errors.
- All four levels load and simulate through the real `Game` pipeline.
- A C parity harness (real C modules + stubbed Raylib) was used to diff
  frame-by-frame state: player physics and moving platforms match exactly;
  runner AI matches except for a one-frame difference when a sub-frame timer
  rounds differently between C `float` and GDScript `float`.

### Deliberate divergences from the C engine

These are C bugs the port fixes rather than reproduces:

- **Runner freeze gravity.** In C, `runner_update()`'s `detectTimer` freeze
  branch added `TILE_SIZE * 80` gravity and integrated `rect.y` itself, then
  `game_update.c` applied `GRAVITY` and integrated again. Frozen runners thus
  fell at 5× gravity with doubled displacement. The port keeps the AI stall
  only and lets the shared pipeline apply gravity/integration once, so runners
  fall at the same rate as the player.
- **Runners stuck after a wall hit.** `resolve_runner_horizontal_collisions()`
  zeroes `speedX` on a wall contact, but the patrol branch never restored it,
  so a grounded runner stayed motionless until the player aggroed it. This was
  most visible on runners spawned in the air, which graze a platform side while
  falling. The port turns a grounded, zero-speed patroller around and resumes
  patrol.
- **Patrol direction at ledges and walls.** C flipped `facing` on every frame the
  edge ray found no ground ahead. On platforms too narrow for the 2-tile ray to
  find a path, that flipped the sprite every frame (a visible seizure). C also
  only reacted to walls after colliding with them. The port makes a grounded
  patroller stop for 2s at a ledge or with one tile of clearance before a wall,
  then turn around; where neither direction is walkable it stands still with
  `facing` alternating only every 2s. Edge and wall checks are ignored while
  airborne.
- **Runner level bounds.** C reversed `speedX` unconditionally whenever a
  runner touched the level edge, which sent left-edge spawns (`x = 0`) off the
  map and made runners resting on the right edge flip every frame (jittering in
  place). The port clamps runners to the same `[0, level_width]` borders as the
  player, treats each border as a wall one tile ahead, and only turns when
  actually moving outward.
- **Diagonal bullet speed.** C's `resolve_aim_direction()` returned `(1, -1)`
  for diagonals without normalizing, so diagonal shots travelled `√2` faster
  than straight ones. The port returns a precomputed unit diagonal, giving
  every shot the same speed regardless of aim direction.
- **Moving-platform lateral teleport.** C's `resolve_moving_platform_collisions()`
  resolved side contact by minimum penetration. Any slight overlap (most
  visibly while jumping up through a one-way platform) snapped the player to
  the nearest outer edge of the merged platform, up to half its width per
  frame. The port blocks/pushes only on a real side crossing, measured against
  the platform's previous rect, so the correction is the distance actually
  crossed instead of a snap to the nearest edge. Tiles are grouped once at load
  instead of every frame, so the correction can never catch on an internal tile
  boundary.
- **Moving-platform side tunneling.** In C, a player clamped against a moving
  platform's face could be read as "already inside" on the next frame (the
  platform moved, the player did not), letting a held direction pass through.
  The port measures the crossing from the player's pre-drag world position and
  allows a small contact tolerance, so the face keeps blocking while the
  platform moves and while the player is riding another platform.
- **Enclosed by a moving platform on the ground.** If a platform slides or
  descends around a grounded player without crossing an outer face, the
  overlap is fed into the same gradual push static tiles use rather than
  snapping the player to the nearest edge. The push picks the shortest
  displacement that actually leaves every collider (ties Up, Left, Right,
  Down) and rejects any direction that would still overlap geometry, so it
  cannot climb through a wall or sink through the floor. It eases toward twice
  the player's top speed (clamped there), so it cannot be outrun and never
  looks like a teleport. A push latches on engagement and keeps its direction
  until nothing overlaps, even if it lifts the player off the ground; the force
  stops the moment they are clear and they settle exactly on the face instead
  of taking one more step past it. This only runs while grounded at the moment
  the push starts; airborne one-ways are never pushed sideways.
- **Edge standing.** C required 4 px of horizontal overlap before a one-way
  landing counted, so a player standing on the last few pixels of a tile fell
  straight through it. The port lands on any positive overlap, static or
  moving.
- **Crouch and the buried check.** C sized the four buried probes from the
  crouch-aware hitbox, so crouching in a low pocket could avoid the respawn.
  The port always probes the standing 25×25 body.
