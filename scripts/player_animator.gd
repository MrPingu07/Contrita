class_name PlayerAnimator
extends RefCounted

## Player animation state machine. Visual only; gameplay stays in Player.
##
## The player sheet is 10 columns x 16 rows of 25px cells. Rows are:
##   0 idle (10)          1 walk (10)          2 run (10)
##   3 jump (5)           4 fall (5)           5 land still (5)
##   6 land running (5)   7 shoot semiauto (5) 8 shoot fullauto (5)
##   9 shoot semi walking 10 shoot full walking
##  11 shoot semi running 12 shoot full running
##  13 crouch (5)        14 crouch idle (5)   15 crouch walking (5)

const ANIMS := {
	"idle": {"row": 0, "frames": 10, "fps": 6.0, "loop": true},
	"walk": {"row": 1, "frames": 10, "fps": 10.0, "loop": true},
	"run": {"row": 2, "frames": 10, "fps": 14.0, "loop": true},
	"jump": {"row": 3, "frames": 5, "fps": 10.0, "loop": false},
	"fall": {"row": 4, "frames": 5, "fps": 10.0, "loop": true},
	"land_still": {"row": 5, "frames": 5, "fps": 12.0, "loop": false},
	"land_running": {"row": 6, "frames": 5, "fps": 12.0, "loop": false},
	"shoot_semiauto": {"row": 7, "frames": 5, "fps": 14.0, "loop": false},
	"shoot_fullauto": {"row": 8, "frames": 5, "fps": 16.0, "loop": true},
	"shoot_semiauto_walking": {"row": 9, "frames": 5, "fps": 14.0, "loop": false},
	"shoot_fullauto_walking": {"row": 10, "frames": 5, "fps": 16.0, "loop": true},
	"shoot_semiauto_running": {"row": 11, "frames": 5, "fps": 14.0, "loop": false},
	"shoot_fullauto_running": {"row": 12, "frames": 5, "fps": 16.0, "loop": true},
	"crouch": {"row": 13, "frames": 5, "fps": 10.0, "loop": false},
	"crouch_idle": {"row": 14, "frames": 5, "fps": 6.0, "loop": true},
	"crouch_walking": {"row": 15, "frames": 5, "fps": 8.0, "loop": true},
}

const FRAME_SIZE := 25

var name: String = "idle"
var frame: int = 0

var walk_threshold: float = 12.0
var run_threshold: float = Defines.MOVE_SPEED * 0.7

var _acc: float = 0.0
var _initialized: bool = false
var _was_on_ground: bool = false
var _was_crouching: bool = false
var _land_running: bool = false
var landing_timer: float = 0.0
var crouch_timer: float = 0.0
var shoot_timer: float = 0.0
var shoot_mode: String = "semiauto"


func reset() -> void:
	name = "idle"
	frame = 0
	_acc = 0.0
	_initialized = false
	_was_on_ground = false
	_was_crouching = false
	_land_running = false
	landing_timer = 0.0
	crouch_timer = 0.0
	shoot_timer = 0.0
	shoot_mode = "semiauto"


func update(player: Player, dt: float) -> void:
	if not _initialized:
		_initialized = true
		_was_on_ground = player.on_ground
		_was_crouching = player.is_crouching
		_set_anim(_choose(player))
		return

	if player.on_ground and not _was_on_ground:
		_land_running = absf(player.vx) > run_threshold
		landing_timer = _duration("land_running" if _land_running else "land_still")
	_was_on_ground = player.on_ground

	if player.is_crouching and not _was_crouching:
		crouch_timer = _duration("crouch")
	_was_crouching = player.is_crouching

	if player.fired_this_frame:
		shoot_mode = "fullauto" if (
			player.last_fire_type == Weapon.Type.FULLAUTO
			or player.last_fire_type == Weapon.Type.FLAMETHROWER
		) else "semiauto"
		shoot_timer = _duration(_shoot_anim(player))

	landing_timer = maxf(0.0, landing_timer - dt)
	crouch_timer = maxf(0.0, crouch_timer - dt)
	shoot_timer = maxf(0.0, shoot_timer - dt)

	_set_anim(_choose(player))
	_advance(dt)


func current_row() -> int:
	return int(ANIMS[name]["row"])


func current_frames() -> int:
	return int(ANIMS[name]["frames"])


func _choose(player: Player) -> String:
	if player.is_crouching:
		if crouch_timer > 0.0:
			return "crouch"
		if absf(player.vx) > walk_threshold:
			return "crouch_walking"
		return "crouch_idle"

	if not player.on_ground:
		return "jump" if player.vy < 0.0 else "fall"

	if landing_timer > 0.0:
		return "land_running" if _land_running else "land_still"

	if shoot_timer > 0.0:
		return _shoot_anim(player)

	if absf(player.vx) > run_threshold:
		return "run"
	if absf(player.vx) > walk_threshold:
		return "walk"
	return "idle"


func _shoot_anim(player: Player) -> String:
	var suffix := ""
	if absf(player.vx) > run_threshold:
		suffix = "_running"
	elif absf(player.vx) > walk_threshold:
		suffix = "_walking"
	return "shoot_" + shoot_mode + suffix


func _set_anim(anim: String) -> void:
	if name == anim:
		return
	name = anim
	frame = 0
	_acc = 0.0


func _advance(dt: float) -> void:
	var def: Dictionary = ANIMS[name]
	_acc += dt
	var frame_time: float = 1.0 / float(def["fps"])
	while _acc >= frame_time:
		_acc -= frame_time
		frame += 1
		var frames: int = int(def["frames"])
		if frame >= frames:
			frame = 0 if bool(def["loop"]) else frames - 1


func _duration(anim: String) -> float:
	var def: Dictionary = ANIMS[anim]
	return float(def["frames"]) / float(def["fps"])
