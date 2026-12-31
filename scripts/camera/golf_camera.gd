extends Camera3D
class_name GolfCamera

## Smooth multi-mode golf simulator camera:
##   - ADDRESS: Behind-the-ball view aligned with aim line (closer/lower when putting)
##   - FOLLOW: Dynamic chase camera tracking the ball through flight and roll
##   - FLYOVER: Elevated bird's-eye overview of the entire hole

enum Mode {
	ADDRESS,
	FOLLOW,
	FLYOVER,
	IMPACT_FOCUS,
	HOME_SHOWCASE,
}

var mode: int = Mode.ADDRESS
var course: CourseData

var _ball_pos: Vector3 = Vector3.ZERO
var _aim_yaw_rad: float = 0.0
var _is_putting: bool = false
var _shot_dir_xz: Vector3 = Vector3(0.0, 0.0, -1.0)
var _focus_center: Vector3 = Vector3.ZERO
var _focus_offset: Vector3 = Vector3(11.5, 9.5, 22.0)
var _shake_strength: float = 0.0
var _showcase_time: float = 0.0

# User orbit overrides in ADDRESS mode (right-click drag + mouse wheel)
var _orbit_yaw_offset: float = 0.0
var _orbit_pitch_offset: float = 0.0
var _zoom_mult: float = 1.0
var _is_dragging: bool = false

var _desired_pos: Vector3 = Vector3(0.0, 4.0, 8.0)
var _desired_look: Vector3 = Vector3(0.0, 1.0, -20.0)
var _current_look: Vector3 = Vector3(0.0, 1.0, -20.0)


func _ready() -> void:
	fov = 56.0
	near = 0.1
	far = 1400.0


func set_address_target(ball_pos: Vector3, aim_yaw_rad: float, is_putting: bool, snap: bool = false) -> void:
	_ball_pos = ball_pos
	_aim_yaw_rad = aim_yaw_rad
	_is_putting = is_putting
	_shot_dir_xz = Vector3(sin(aim_yaw_rad), 0.0, -cos(aim_yaw_rad)).normalized()
	if mode != Mode.FLYOVER and mode != Mode.HOME_SHOWCASE:
		mode = Mode.ADDRESS
	_compute_desired_transform()
	if snap:
		global_position = _desired_pos
		_current_look = _desired_look
		look_at(_current_look, Vector3.UP)


func start_home_showcase(snap: bool = false) -> void:
	mode = Mode.HOME_SHOWCASE
	_compute_desired_transform()
	if snap:
		global_position = _desired_pos
		_current_look = _desired_look
		look_at(_current_look, Vector3.UP)


func start_follow(ball_pos: Vector3, aim_yaw_rad: float) -> void:
	_ball_pos = ball_pos
	_aim_yaw_rad = aim_yaw_rad
	_shot_dir_xz = Vector3(sin(aim_yaw_rad), 0.0, -cos(aim_yaw_rad)).normalized()
	mode = Mode.FOLLOW


func update_follow_target(ball_pos: Vector3, ball_vel: Vector3) -> void:
	_ball_pos = ball_pos
	var horiz_vel := Vector3(ball_vel.x, 0.0, ball_vel.z)
	if horiz_vel.length() > 2.5:
		_shot_dir_xz = _shot_dir_xz.lerp(horiz_vel.normalized(), 0.05).normalized()


func focus_on_impact(target_center: Vector3, shake: float = 0.45, offset: Vector3 = Vector3(11.5, 9.5, 22.0)) -> void:
	_focus_center = target_center
	_focus_offset = offset
	_shake_strength = maxf(_shake_strength, shake)
	mode = Mode.IMPACT_FOCUS


func toggle_flyover() -> bool:
	if mode == Mode.FLYOVER:
		mode = Mode.ADDRESS
		return false
	mode = Mode.FLYOVER
	return true


func reset_orbit() -> void:
	_orbit_yaw_offset = 0.0
	_orbit_pitch_offset = 0.0
	_zoom_mult = 1.0


func _unhandled_input(event: InputEvent) -> void:
	if mode == Mode.HOME_SHOWCASE:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_is_dragging = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom_mult = clampf(_zoom_mult - 0.1, 0.55, 2.2)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom_mult = clampf(_zoom_mult + 0.1, 0.55, 2.2)
	elif event is InputEventMouseMotion and _is_dragging and mode == Mode.ADDRESS:
		var mm := event as InputEventMouseMotion
		_orbit_yaw_offset = clampf(_orbit_yaw_offset - mm.relative.x * 0.005, -1.6, 1.6)
		_orbit_pitch_offset = clampf(_orbit_pitch_offset + mm.relative.y * 0.004, -0.35, 0.85)


func _process(delta: float) -> void:
	if mode == Mode.HOME_SHOWCASE:
		_showcase_time += delta * 0.075
	_compute_desired_transform()

	var pos_speed := 6.5 if mode == Mode.ADDRESS else (2.4 if mode == Mode.HOME_SHOWCASE else (4.8 if mode == Mode.FOLLOW else 4.2))
	var look_speed := 9.0 if mode == Mode.ADDRESS else (3.0 if mode == Mode.HOME_SHOWCASE else 7.2)

	global_position = global_position.lerp(_desired_pos, clampf(delta * pos_speed, 0.0, 1.0))
	_current_look = _current_look.lerp(_desired_look, clampf(delta * look_speed, 0.0, 1.0))

	var look_pt := _current_look
	if _shake_strength > 0.01:
		_shake_strength = maxf(0.0, _shake_strength - delta * 1.4)
		look_pt += Vector3(
			randf_range(-_shake_strength, _shake_strength),
			randf_range(-_shake_strength, _shake_strength),
			randf_range(-_shake_strength, _shake_strength)
		)

	if global_position.distance_squared_to(look_pt) > 0.01:
		look_at(look_pt, Vector3.UP)


func _compute_desired_transform() -> void:
	if mode == Mode.HOME_SHOWCASE and course != null:
		var tee := course.get_tee_position_3d()
		var pin := course.get_pin_position_3d()
		var mid := tee.lerp(pin, 0.52)
		var orbit_r: float = clampf(tee.distance_to(pin) * 0.48, 72.0, 138.0)
		var ang: float = _showcase_time + 0.55
		var cx: float = mid.x + sin(ang) * orbit_r
		var cz: float = mid.z + cos(ang) * orbit_r * 0.85
		var gh: float = course.get_height_at(cx, cz)
		var cam_y: float = maxf(gh + 26.0, mid.y + 34.0 + sin(_showcase_time * 1.6) * 5.0)
		_desired_pos = Vector3(cx, cam_y, cz)
		_desired_look = mid + Vector3(0.0, 2.5, 0.0)
		return

	if mode == Mode.IMPACT_FOCUS:
		_desired_pos = _focus_center + _focus_offset
		if course != null:
			var gh := course.get_height_at(_desired_pos.x, _desired_pos.z)
			_desired_pos.y = maxf(_desired_pos.y, gh + 2.5)
		_desired_look = _focus_center
		return

	if mode == Mode.FLYOVER and course != null:
		var tee := course.get_tee_position_3d()
		var pin := course.get_pin_position_3d()
		var mid := (tee + pin) * 0.5
		var span := maxf(140.0, tee.distance_to(pin))
		var back_dir := (tee - pin)
		back_dir.y = 0.0
		if back_dir.length_squared() < 1.0:
			back_dir = Vector3(0.0, 0.0, 1.0)
		else:
			back_dir = back_dir.normalized()

		_desired_pos = mid + back_dir * (span * 0.62) + Vector3(0.0, span * 0.44, 0.0)
		_desired_look = mid.lerp(pin, 0.25)
		return

	if mode == Mode.FOLLOW:
		var ground_h := course.get_height_at(_ball_pos.x, _ball_pos.z) if course != null else 0.0
		var height_above := maxf(0.0, _ball_pos.y - ground_h)
		var back_dist := lerpf(5.8, 12.5, clampf(height_above / 28.0, 0.0, 1.0))
		var cam_height := lerpf(2.5, 5.2, clampf(height_above / 28.0, 0.0, 1.0))

		var target := _ball_pos - _shot_dir_xz * back_dist + Vector3(0.0, cam_height, 0.0)
		if course != null:
			var cam_ground := course.get_height_at(target.x, target.z)
			target.y = maxf(target.y, cam_ground + 1.8)
		_desired_pos = target
		_desired_look = _ball_pos + _shot_dir_xz * 10.0 + Vector3(0.0, 0.4, 0.0)
		return

	# ADDRESS mode
	var yaw := _aim_yaw_rad + _orbit_yaw_offset
	var fwd := Vector3(sin(yaw), 0.0, -cos(yaw)).normalized()

	var base_back := (3.1 if _is_putting else 6.2) * _zoom_mult
	var base_up := (1.55 if _is_putting else 2.65) * _zoom_mult + _orbit_pitch_offset * 4.5
	var look_ahead := 9.0 if _is_putting else 36.0

	var pos := _ball_pos - fwd * base_back + Vector3(0.0, base_up, 0.0)
	if course != null:
		var ch := course.get_height_at(pos.x, pos.z)
		pos.y = maxf(pos.y, ch + 0.85)

	_desired_pos = pos
	_desired_look = _ball_pos + fwd * look_ahead + Vector3(0.0, 0.2 if _is_putting else 1.4, 0.0)
