# Level Authoring

Contrita keeps two representations of every level:

- **`.txt`** in `assets/levels/` — the shipped, end-user editable format.
- **`.tscn`** in `levels_src/` — the visual authoring scene used in the Godot
  editor.

Both are committed. `.tscn` is the development source; `.txt` is the
distribution artifact. The game still loads `.txt` in exported builds, while
the editor can play a `.tscn` directly.

## Why both

`.tscn` is excellent inside the Godot editor (tile painting, marker gizmos,
undo/redo), but it is not a good hand-editing or sharing format: tile data is
serialized into packed byte arrays and node references use resource IDs. The
project philosophy requires levels to remain easy to modify and share, so the
canonical distribution format stays `.txt`.

## Scene structure

```
level1 (LevelSource)                 # scripts/level_source.gd
├── Tiles (TileMapLayer)             # resources/level_tileset.tres
└── Entities
    ├── PlayerSpawn (LevelEntity kind=player)
    ├── RunnerSpawn (LevelEntity kind=runner)
    ├── BoxSpawn (LevelEntity kind=box)
    ├── ExitSpawn (LevelEntity kind=exit, destination)
    └── MovingPlatformSpawn (LevelEntity kind=moving_platform)
```

- Grid cells are `25 × 25` px (`Defines.TILE_SIZE`), matching runtime world
  coordinates 1:1.
- `LevelSource` exports `tileset`, `win_condition`, `music`, `enemy_tileset`,
  `player_tileset`, `bullet_tileset`, `background1`..`background5`,
  `grid_size`, and `extra_headers`.
- `grid_size` may be left at `(0, 0)` to derive the size from used cells.
  Set it explicitly when the level intentionally has empty trailing rows or
  columns.
- Entity scenes live in `addons/level_editor/entities/` and are editor-only.
  They are never instantiated by the game.

### Tileset packs

Each role resolves to a folder under `assets/tilesets/<name>/`:

```
assets/tilesets/<pack>/
  tiles.png     level tiles (14×5 atlas, 25px cells)
  enemies.png   enemy frames (one row)
  player.png    player animation grid (10×16, 25px cells)
  bullets.png   bullet frames (one row)
```

Level headers select the packs:

```
tileset=<pack>          # level tiles; also accepts level=<pack>
enemy_tileset=<pack>    # also accepts enemies=<pack>
player_tileset=<pack>   # also accepts player=<pack>
bullet_tileset=<pack>   # also accepts bullets=<pack>
```

- `enemy_tileset`, `player_tileset`, and `bullet_tileset` default to `tileset`.
- A missing pack or role falls back to `assets/tilesets/default/`.
- `tileset=forest` also accepts a single file `assets/tilesets/forest.png` for
  the level tiles.
- A name ending in `.png` is treated as a direct path relative to
  `assets/tilesets/` (for example `enemy_tileset=forest/enemies.png`).

The default pack is committed as placeholder art so the whole pipeline can be
exercised before real assets exist. Replace the PNGs in place; the loader is
name-driven and needs no code changes.

### Atlas layouts

Level tiles (`tiles.png`) are a 14×5 atlas: five materials, each with nine
directional variants, one isolated tile, and four U-shaped tiles. Atlas cell
`(column, row)` maps to spritesheet index `row * 14 + column`.

```
material 0:  7 8 9 4 5 6 1 2 3  =   T U V W
material 1:  a b c d e f g h i  j   X Y Z 0
material 2:  k l m n o p q r s  t   + - * /
material 3:  u v w x y z A C D  F   ( ) [ ]
material 4:  G H I J K L N O Q  S   { } < >
```

Columns 0–8 follow the original numpad order `7 8 9 / 4 5 6 / 1 2 3`, column
9 is the material's isolated tile, and columns 10–13 are U-shaped tiles opening
left, right, down, and up. The first row keeps the original ten token meanings,
so existing `.txt` levels remain valid.

Entity sheets use one row of 25×25 frames:

- `enemies.png`: frame 0 patrol, 1 alert, 2 aggro, 3 memory.
- `bullets.png`: frame index matches the weapon type (semi-auto, shotgun,
  full-auto, flamethrower).

### Player animation sheet

`player.png` is a **10 × 16 grid** of 25×25 cells. Each row is an animation;
frames play left to right and 5-frame rows only use columns 0–4:

| Row | Animation | Frames | FPS | Loop |
|---|---|---|---|---|
| 0 | Idle | 10 | 6 | yes |
| 1 | Walking | 10 | 10 | yes |
| 2 | Running | 10 | 14 | yes |
| 3 | Jumping | 5 | 10 | hold |
| 4 | Falling | 5 | 10 | yes |
| 5 | Landing while still | 5 | 12 | once |
| 6 | Landing while running | 5 | 12 | once |
| 7 | Shooting semi-auto | 5 | 14 | once |
| 8 | Shooting full-auto | 5 | 16 | yes |
| 9 | Shooting semi-auto walking | 5 | 14 | once |
| 10 | Shooting full-auto walking | 5 | 16 | yes |
| 11 | Shooting semi-auto running | 5 | 14 | once |
| 12 | Shooting full-auto running | 5 | 16 | yes |
| 13 | Crouching (transition) | 5 | 10 | once |
| 14 | Crouch idle | 5 | 6 | yes |
| 15 | Crouch walking | 5 | 8 | yes |

Animation selection is automatic: crouch states override shooting, airborne
states override ground states, and landing/shooting play once before returning
to idle/walk/run. Shotgun uses the semi-auto set; flamethrower uses the full-auto
set. Legacy 2-frame player sheets are still accepted and render frame 0 for
idle and frame 1 for crouch.

The editor's `resources/level_tileset.tres` points at
`assets/tilesets/default/tiles.png` so the TileMap painter uses the same atlas
as the game. The current forest pack was migrated from the legacy 3×4 layout to
the 14×5 layout; rows 1–4 are placeholders until real material art arrives.
The original sheet is preserved as `assets/tilesets/forest/_legacy_3x4_tiles.png`.

### Player sprite override setting

**Main menu → Settings → “Allow levels to overwrite player sprites”**:

- **ON** — `player_tileset` from the level is used.
- **OFF** — the level's player sheet is ignored and
  `GameData.global_player_tileset` is used (currently empty, so the default
  pack is used).

The setting is persisted in `user://settings.cfg`.

### Background layers

Optional `background1=...` through `background5=...` headers add screen-space
parallax layers:

```
background1=sky
background2=mountains
background3=trees
```

- Names resolve to `assets/backgrounds/<name>.png`; `.png` and explicit
  `res://...` paths are also accepted.
- Filtering is per layer and defaults to nearest-neighbor to keep the pixel-art
  look. Add the `-bilinear` suffix to a value to smooth that layer:
  `background1=sky-bilinear`.
- `background1` is the farthest layer and stays anchored to the screen
  vertically (top/bottom tied to the viewport). `background5` is the nearest.
  Horizontal parallax factors are `0.0, 0.2, 0.4, 0.6, 0.8`. Each layer maps
  the camera's 0–100% horizontal travel through the level to the full parallax
  range, so movement is continuous and does not saturate after a short pan.
  Horizontal overscan scales with the factor to keep edges covered.
- Layers 2–5 also move vertically based on the camera's travel from the top
  of the level (camera target `y = 0`) to the camera's lowest position at the
  level bottom. Near the top they show the upper part of the art, near the
  bottom the lower part. This works even when the level is shorter than the
  viewport. Layer 1 ignores this vertical movement.
- Height always fills the screen. If the image is wider than 4:3, its extra
  width is revealed on wider displays instead of being stretched. A 4:3 or
  narrower image is stretched horizontally to fill.
- Layers draw in order `1` → `5`, behind the game world.
- Missing files are skipped silently.

## Conversion rules

- Tokens `7 8 9 4 5 6 1 2 3` are solid directional variants; `=` is an isolated
  tile.
- `P`, `R`, `B`, `E`, `M` come from the matching `LevelEntity` markers.
  Exactly one entity may occupy a cell.
- `moving:N` headers are emitted in row-major order of their `M` cells, which
  matches the loader's parse-order contract.
- Moving platform offsets are stored as signed tile offsets from the spawn.
- Headers are written in a stable order: `tileset`, `win`, `music`,
  `enemy_tileset`, `player_tileset`, `bullet_tileset`, `background1..5`,
  extra headers, `exit:N`, `moving:N`, then `---`.
- Unknown headers are preserved in `LevelSource.extra_headers`.

## Commands

Run Godot headless with the project path:

```bash
# TXT -> visual scene
godot --headless --path . --script res://tools/level_cli.gd -- import-all

# visual scene -> shipped TXT
godot --headless --path . --script res://tools/level_cli.gd -- export-all

# verify that every committed .txt matches its .tscn source (CI)
godot --headless --path . --script res://tools/level_cli.gd -- check

# single files
godot --headless --path . --script res://tools/level_cli.gd -- import res://assets/levels/level1.txt
godot --headless --path . --script res://tools/level_cli.gd -- export res://levels_src/level1.tscn
```

## Editor dock

Enable **Project Settings → Plugins → Contrita Level Authoring** (it is
enabled by default in `project.godot`). The toolbar then shows:

- **Play Level** — runs the currently edited `levels_src/*.tscn` through the
  real game.
- **Export TXT** — writes `assets/levels/<name>.txt` from the current scene.
- **Import TXT** — rebuilds and reopens the current scene from its `.txt`.
- **Export All / Import All** — batch versions of the above.

## Sync policy

- **Export** rewrites `assets/levels/<name>.txt` from the `.tscn` source.
- **Import TXT** rebuilds the `.tscn` from a user-edited `.txt`.
- `.tscn` wins by default; importing is explicit. There is no automatic
  timestamp-based syncing, to avoid surprising overwrites.
- `check` verifies that exported `.txt` matches the committed `.txt`.

Unknown grid characters are treated as air, matching the runtime parser, and
are not preserved by a round-trip.

## Playing a level

Running `levels_src/<name>.tscn` directly (F6) previews it through the real
game. `LevelSource._ready()` sets `GameData.current_level` to the scene path and
switches to `Game.tscn`; `LevelParser` accepts both `.txt` and `.tscn`.

## Status

- [x] Shared text codec (`LevelCodec`).
- [x] Authoring scene types and dedicated entity scenes.
- [x] Placeholder tileset and `LevelTileSet`.
- [x] `.tscn` runtime loader (`LevelSceneIO`).
- [x] TXT → TSCN importer.
- [x] TSCN → TXT exporter.
- [x] Headless CLI (`tools/level_cli.gd`).
- [x] Editor dock (Play / Import / Export).
- [x] Round-trip / sync checks in CI (`.github/workflows/levels.yml`).
