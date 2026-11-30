# Backgrounds

Background images referenced by level headers `background1`..`background5`.

- Header example: `background1=sky` → `assets/backgrounds/sky.png`.
- Layer `1` is the farthest (fixed); layer `5` is the nearest.
- Parallax factors: `0.0, 0.2, 0.4, 0.6, 0.8`.
- Height always fills the screen. Images wider than 4:3 reveal their extra
  width on wider displays; 4:3-or-narrower images are stretched horizontally.
- A small overscan is applied to moving layers so parallax never exposes empty
  edges. Transparent images are allowed.

All layers are optional. Missing files are skipped silently.

See `docs/LEVEL_AUTHORING.md` for the full level-authoring workflow.
