# Contrita

A data-oriented 2D platformer ported from the C + Raylib engine in
`../Platformer` to Godot 4. Gameplay is a direct transcription: manual
axis-separated physics, `RefCounted` entity data, immediate-mode drawing, no
per-entity scene nodes.

## Running

Open the project in Godot 4.8+ and run `scenes/Main.tscn`, or:

```bash
godot --path .
```

## Levels

- `assets/levels/*.txt` — shipped, end-user editable level format.
- `levels_src/*.tscn` — visual authoring scenes for the Godot editor.

Both are committed. The `.tscn` is the development source; `.txt` is generated
for shipping. See [`docs/LEVEL_AUTHORING.md`](docs/LEVEL_AUTHORING.md) for the
scene structure, entity markers, editor dock, and conversion commands.

## Sprite packs and music

Levels select sprite packs with headers such as `tileset=forest`,
`enemy_tileset=forest`, `player_tileset=forest`, and `bullet_tileset=forest`.
Packs live in `assets/tilesets/<name>/` with `tiles.png`, `enemies.png`,
`player.png`, and `bullets.png`. Missing packs gracefully fall back to
`assets/tilesets/default/`, and finally to the original colored primitives.
The main menu setting **Allow levels to overwrite player sprites** controls
whether a level's `player_tileset` is used.

Optional `background1`..`background5` headers add parallax layers from
`assets/backgrounds/<name>.png`, ordered from farthest to nearest.

```bash
# Rebuild authored scenes from TXT
godot --headless --path . --script res://tools/level_cli.gd -- import-all

# Regenerate shipped TXT from authored scenes
godot --headless --path . --script res://tools/level_cli.gd -- export-all

# Verify they are in sync (also runs in CI)
./tools/check_levels.sh
```

## Documentation

- [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) — engine structure and C port notes.
- [`docs/GODOT_QUIRKS.md`](docs/GODOT_QUIRKS.md) — Godot-specific pitfalls.
- [`docs/LEVEL_AUTHORING.md`](docs/LEVEL_AUTHORING.md) — `.tscn` ↔ `.txt` workflow.
