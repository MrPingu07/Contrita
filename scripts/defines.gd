class_name Defines
extends RefCounted

## defines.gd - Single source of truth for all engine constants.
## Mirrors Platformer/defines.h.

# ============================================================================
# Core geometry
# ============================================================================
const TILE_SIZE: float = 25.0
const CAMERA_ZOOM: float = 40.0 / TILE_SIZE

# ============================================================================
# Player physics (all derived from TILE_SIZE)
# ============================================================================
const MOVE_SPEED: float = TILE_SIZE * 7.5
const ACCELERATION: float = TILE_SIZE * 50.0
const AIR_ACCELERATION: float = TILE_SIZE * 10.0
const FRICTION: float = TILE_SIZE * 35.0
const AIR_FRICTION: float = TILE_SIZE * 7.5

const GRAVITY: float = TILE_SIZE * 20.0
const JUMP_FORCE: float = TILE_SIZE * -10.0
const MAX_FALL_SPEED: float = TILE_SIZE * 50.0

# ============================================================================
# Runner / Enemy constants
# ============================================================================
const RUNNER_SPEED: float = TILE_SIZE * 2.5
const RUNNER_DETECT_RANGE: float = TILE_SIZE * 5.0
const RUNNER_MEMORY_TIME: float = 10.0

# ============================================================================
# Drop / Weapon pickup constants
# ============================================================================
const DROP_GRAVITY: float = 800.0
const DROP_SIZE: float = TILE_SIZE * 1.0

# ============================================================================
# Static array limits (zero-heap guarantee in the C engine)
# ============================================================================
const MAX_PLATFORMS: int = 2048
const MAX_BOXES: int = 2048
const MAX_RUNNERS: int = 2048
const MAX_BULLETS: int = 100
const MAX_DROPS: int = 32
const MAX_MOVING_PLATFORMS: int = 64
const MAX_EXITS: int = 16

# ============================================================================
# Resolution / Aspect ratio (base height = 240)
# ============================================================================
const BASE_HEIGHT: int = 240

const AR_4_3_W: int = 320
const AR_3_2_W: int = 360
const AR_16_9_W: int = 426
const AR_21_9_W: int = 560
const AR_32_9_W: int = 853

enum AspectRatio {
	AR_4_3 = 0,
	AR_3_2 = 1,
	AR_16_9 = 2,
	AR_21_9 = 3,
	AR_32_9 = 4,
	AR_COUNT = 5,
}

enum WindowMode {
	WM_WINDOWED = 0,
	WM_BORDERLESS = 1,
	WM_FULLSCREEN = 2,
	WM_COUNT = 3,
}

const RATIO_NAMES: Array[String] = ["4:3", "3:2", "16:9", "21:9", "32:9"]
const MODE_NAMES: Array[String] = ["Windowed", "Borderless", "Fullscreen"]
const BASE_WIDTHS: Array[int] = [AR_4_3_W, AR_3_2_W, AR_16_9_W, AR_21_9_W, AR_32_9_W]

# Pause menu sub-states (game_state.h)
const PAUSE_MAIN: int = 0
const PAUSE_SETTINGS: int = 1
const PAUSE_RESOLUTION: int = 2
