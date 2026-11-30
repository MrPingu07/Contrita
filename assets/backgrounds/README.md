# Backgrounds

Background images referenced by level headers `background1`..`background5`.

- Header example: `background1=sky` → `assets/backgrounds/sky.png`.
- Filtering defaults to nearest (pixel art). Append `-bilinear` to a value for
  a smoothed layer: `background1=sky-bilinear`.
- Layer `1` is the farthest and stays anchored to the screen vertically;
  layers `2`–`5` also move vertically with the camera's depth in the level
  (top art near the level top, bottom art near the level bottom).
- Horizontal parallax factors: `0.0, 0.2, 0.4, 0.6, 0.8`.
- Horizontal motion spans the camera's full 0–100% travel through the level,
  rather than saturating after a short pan.
- Height always fills the screen. Images wider than 4:3 reveal their extra
  width on wider displays; 4:3-or-narrower images are stretched horizontally.
- A small overscan is applied to moving layers so parallax never exposes empty
  edges. Transparent images are allowed.

All layers are optional. Missing files are skipped silently.

See `docs/LEVEL_AUTHORING.md` for the full level-authoring workflow.
