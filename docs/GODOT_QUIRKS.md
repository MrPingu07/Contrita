# Godot Engine Quirks & Gotchas

Documenting engine-specific issues encountered during port.

---

## Input Actions Must Use Engine-Serialized Events

**Symptom**: Menus work (they read raw `InputEventKey` in `_unhandled_input`),
but `Input.is_action_pressed("jump")` / `Input.is_action_just_pressed("fire")`
are always false, so the player never moves, even though
`InputMap.has_action("jump")` is true.

**Cause**: `project.godot` contained hand-written action events in this shape:

```ini
jump={
"deadzone": 0.5,
"events": [{
"physical_keycode": 87,
"type": "Key"
}]
}
```

`ProjectSettings` keeps the dictionary, but Godot 4.8 does **not** deserialize
those entries into `InputEvent` objects. The actions exist with **zero events**
(`InputMap.action_get_events("jump").is_empty()`), so no key can ever match.

**Fix**: let the engine serialize the events, which produces
`Object(InputEventKey, ...)` entries. Either edit the Input Map in the editor,
or generate them once from a script:

```gdscript
var event := InputEventKey.new()
event.device = -1
event.physical_keycode = KEY_W
ProjectSettings.set_setting("input/jump", {
    "deadzone": 0.5,
    "events": [event],
})
ProjectSettings.save()
```

Verify with `InputMap.action_get_events("jump").size() > 0` and
`InputMap.event_is_action(event, "jump")`.

---

## One-Way Landing and float vs double Precision

**Symptom**: A jump that returns to the exact takeoff altitude falls through
the platform (tunneling one tile), while jumps landing one tile higher or lower
are fine.

**Cause**: The one-way landing test is strict:

```gdscript
if player.prev_y + TILE_SIZE > platform.y:
    continue
```

Right before the landing frame, a jump that ends at the takeoff altitude leaves
`prev_y + 25` exactly on the platform top. C computes this in `float` and gets
`74.999969`, which passes. GDScript computes in `double` and can get
`75.00000000000001`, which fails, so the landing is skipped and the player is
now below the top and can never land on that tile.

**Fix**: allow a sub-pixel tolerance when comparing against the platform top
(`LAND_EPSILON = 0.5` in `Collision.gd`). This is applied to both the player and
runner static collision. The upward pass-through (`vy < 0`) is unchanged.

---

## Editor Must Run from Project Directory

**Symptom**: Godot editor segfaults on startup (signal 11) with backtrace in Vulkan/Forward+ initialization and scene tree instantiation.

**Cause**: Working directory ≠ project root. Godot's editor initialization resolves resource paths relative to the **current working directory**, not the `--path` argument.

**Fix**: Always `cd` into the project folder first:
```bash
cd /home/jdmr/Proyectos/contrita && godot --editor
```

**Don't do this**:
```bash
# These crash:
godot --editor --path /home/jdmr/Proyectos/contrita
cd /home/jdmr/Proyectos && godot --editor --path /home/jdmr/Proyectos/contrita
```

---

## CircleShape2D Requires SubResource

**Symptom**: "Parse error" on inline shape definition in `.tscn`.

**Fix**: Define as `[sub_resource]` and reference with `SubResource("id")`:
```gdscript
[sub_resource type="CircleShape2D" id="CircleShape2D_1"]
radius = 3.0

[node name="CollisionShape2D" type="CollisionShape2D" parent="."]
shape = SubResource("CircleShape2D_1")
```

Same for `RectangleShape2D` - use `size = Vector2(w, h)` not `x/y`.

---

## Node.PauseMode Enum

**Godot 4**: Use `Node.PauseMode.PROCESS` (value 2), not `Node.PAUSE_MODE_PROCESS`.

```gdscript
pause_menu.pause_mode = Node.PauseMode.PROCESS  # Correct
# pause_menu.pause_mode = Node.PAUSE_MODE_PROCESS  # Wrong - doesn't exist
```

---

## hasattr() Doesn't Exist

**Godot 4**: Use `in` operator or `has_method()`:
```gdscript
# Instead of hasattr(obj, "property")
if "property" in obj:
    ...

# For methods
if obj.has_method("method_name"):
    ...
```

---

## Ternary Operator Syntax

**Godot 4**: `value if condition else other` (not `condition ? value : other`)

```gdscript
var speed = 100.0 if is_running else 50.0
```

---

## Export Variables in @tool Scripts

Autoload scripts with `class_name` don't automatically expose `@export` variables in the editor inspector. Use a separate settings resource or ConfigFile for persistent editor-visible settings.

---

## ResourceLoader.load() vs preload()

`ResourceLoader.load()` is async-safe and works at runtime. `preload()` is compile-time only. For dynamic scene loading in autoloads, always use `ResourceLoader.load()`.

---

## CharacterBody2D move_and_slide()

In Godot 4, `move_and_slide()` no longer takes velocity as argument - it uses the built-in `velocity` property directly. Call `move_and_slide()` after setting `velocity`.

```gdscript
velocity.x = 100
velocity.y += gravity * delta
move_and_slide()  # No arguments!
```

---

## Collision Layers/Masks

Godot 4 uses 32-bit integers for layers/masks (not 20-bit). Set via `collision_layer` and `collision_mask` properties (integers or bit flags).

```gdscript
collision_layer = 1      # Layer 1
collision_mask = 2 | 4   # Layers 2 and 4
```

---

## Window Size vs Viewport Size (stretch disabled)

This project uses `window/stretch/mode="disabled"` so that one world unit equals
one screen pixel, matching Raylib. Two pitfalls:

1. **`DisplayServer.window_set_size()` does not update the root viewport.**
   With stretch disabled the root `Window.size` is authoritative, so resize it
   directly:

   ```gdscript
   get_tree().root.size = Vector2i(w, h)   # resizes window AND viewport
   ```

2. **Headless mode reports a 64×64 window.**
   `DisplayServer.window_get_size()` and `get_viewport().get_visible_rect()`
   are both 64×64 under `--headless`, regardless of project settings. Anything
   derived from the viewport size (camera deadzones, logic bounds, HUD) must
   fall back to the nominal size when headless:

   ```gdscript
   if DisplayServer.get_name() == "headless":
       return Vector2i(1280, 720)
   ```

Also note that `Window.size` in headless is fixed at 64×64, while the C engine's
window is always an integer multiple of `BASE_HEIGHT = 240`.