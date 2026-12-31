extends Node3D
class_name GolfBallPhysics

## 240 Hz sub-stepped 3D golf ball aerodynamics, spin-aware bounce, Stimpmeter putting roll,
## cup capture/lip-out physics, water/OOB hazard detection, and tree collision.

signal shot_bounced(pos: Vector3, surface: int, carry_m: float)
signal shot_finished(result: Dictionary)
signal aerial_ring_hit(ring_index: int, points: int, label: String)
signal voxel_building_hit(info: Dictionary)
signal dartboard_hit(info: Dictionary)
signal car_grid_hit(info: Dictionary)
signal naval_ship_hit(info: Dictionary)

const CourseDataScript = preload("res://scripts/course/course_data.gd")

const BALL_MASS := 0.04593          # kg
const BALL_RADIUS := 0.021335       # m (42.67 mm diameter)
const BALL_AREA := PI * BALL_RADIUS * BALL_RADIUS
const AIR_DENSITY := 1.205          # kg/m^3
const GRAVITY := 9.81               # m/s^2
const CUP_RADIUS := 0.054           # m (4.25 in diameter)
const SUBSTEP_DT := 1.0 / 240.0
const MAX_SIM_TIME := 22.0

enum State {
	AT_REST,
	IN_FLIGHT,
	ROLLING,
	HOLED,
}

var state: int = State.AT_REST
var course: CourseData
var course_builder: CourseBuilder

var velocity: Vector3 = Vector3.ZERO
var spin_rad_s: Vector3 = Vector3.ZERO # 3D angular velocity vector (rad/s)
var _voxel_hit_cooldown: float = 0.0
var _dartboard_hit_this_shot: bool = false
var _car_grid_hit_this_shot: bool = false
var _naval_hit_this_shot: bool = false

var _ball_mesh: MeshInstance3D
var _shadow_mesh: MeshInstance3D

var _start_pos: Vector3 = Vector3.ZERO
var _aim_yaw_rad: float = 0.0
var _has_bounced: bool = false
var _carry_m: float = 0.0
var _apex_m: float = 0.0
var _sim_time: float = 0.0
var _accum_dt: float = 0.0
var _last_launch: Dictionary = {}
var _hit_water: bool = false
var _hit_oob: bool = false
var _last_dry_pos: Vector3 = Vector3.ZERO


func _ready() -> void:
	# Visible slightly oversized golf ball (3.2x real scale in flight/distance so it reads crisply on screen,
	# smoothly scaled to 1.6x on the green near the cup)
	var sphere := SphereMesh.new()
	sphere.radius = BALL_RADIUS * 2.4
	sphere.height = BALL_RADIUS * 4.8
	sphere.radial_segments = 16
	sphere.rings = 10

	var ball_mat := StandardMaterial3D.new()
	ball_mat.albedo_color = Color(0.98, 0.98, 0.96)
	ball_mat.roughness = 0.25
	ball_mat.metallic = 0.02
	ball_mat.emission_enabled = true
	ball_mat.emission = Color(0.95, 0.96, 1.0)
	ball_mat.emission_energy_multiplier = 0.12

	_ball_mesh = MeshInstance3D.new()
	_ball_mesh.name = "BallMesh"
	_ball_mesh.mesh = sphere
	_ball_mesh.material_override = ball_mat
	add_child(_ball_mesh)

	# Ground contact shadow disc for strong depth readability
	var disc := CylinderMesh.new()
	disc.top_radius = 0.085
	disc.bottom_radius = 0.085
	disc.height = 0.008
	var shadow_mat := StandardMaterial3D.new()
	shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shadow_mat.albedo_color = Color(0.0, 0.0, 0.0, 0.38)
	shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shadow_mesh = MeshInstance3D.new()
	_shadow_mesh.name = "BallShadow"
	_shadow_mesh.mesh = disc
	_shadow_mesh.material_override = shadow_mat
	_shadow_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shadow_mesh)


func place_at(pos: Vector3) -> void:
	state = State.AT_REST
	velocity = Vector3.ZERO
	spin_rad_s = Vector3.ZERO
	_has_bounced = false
	_hit_water = false
	_hit_oob = false
	_sim_time = 0.0
	_accum_dt = 0.0
	global_position = Vector3(pos.x, pos.y + BALL_RADIUS, pos.z)
	_last_dry_pos = global_position
	_update_visual_scale_and_shadow()


func launch_shot(launch_data: Dictionary, aim_yaw_rad: float) -> void:
	if course == null:
		return

	_last_launch = launch_data.duplicate()
	_start_pos = global_position
	_aim_yaw_rad = aim_yaw_rad
	_has_bounced = false
	_carry_m = 0.0
	_apex_m = 0.0
	_sim_time = 0.0
	_accum_dt = 0.0
	_hit_water = false
	_hit_oob = false
	_dartboard_hit_this_shot = false
	_car_grid_hit_this_shot = false
	_naval_hit_this_shot = false
	_last_dry_pos = global_position

	var speed_mps := float(launch_data.get("ball_speed_mps", 45.0))
	var vla_rad := deg_to_rad(float(launch_data.get("launch_angle_deg", 12.0)))
	var hla_rad := deg_to_rad(float(launch_data.get("launch_direction_deg", 0.0)))
	var is_putt := bool(launch_data.get("is_putt", false))

	var shot_yaw := aim_yaw_rad + hla_rad
	var horiz_dir := Vector3(sin(shot_yaw), 0.0, -cos(shot_yaw)).normalized()
	var right_dir := Vector3(cos(shot_yaw), 0.0, sin(shot_yaw)).normalized()

	if is_putt or vla_rad < 0.02:
		var ground_n := course.get_normal_at(global_position.x, global_position.z)
		var tangent := (horiz_dir - ground_n * horiz_dir.dot(ground_n)).normalized()
		velocity = tangent * speed_mps
		spin_rad_s = Vector3.ZERO
		state = State.ROLLING
		_has_bounced = true
		_carry_m = 0.0
	else:
		velocity = horiz_dir * (speed_mps * cos(vla_rad)) + Vector3.UP * (speed_mps * sin(vla_rad))
		# Spin vector convention for Magnus force F_m ~ spin x velocity:
		# - Backspin lifts (+Y) when spin points along +right_dir -> (+right_dir) x fwd = +UP
		# - Positive sidespin curves right (+right_dir) when spin points along -UP -> (-UP) x fwd = +right_dir
		var backspin_rad := float(launch_data.get("backspin_rpm", 3000.0)) * TAU / 60.0
		var sidespin_rad := float(launch_data.get("sidespin_rpm", 0.0)) * TAU / 60.0
		spin_rad_s = (right_dir * backspin_rad) + (-Vector3.UP * sidespin_rad)
		state = State.IN_FLIGHT


func _physics_process(delta: float) -> void:
	if state == State.AT_REST or state == State.HOLED or course == null:
		return

	_accum_dt += minf(delta, 0.05)
	while _accum_dt >= SUBSTEP_DT and (state == State.IN_FLIGHT or state == State.ROLLING):
		_step_physics(SUBSTEP_DT)
		_accum_dt -= SUBSTEP_DT

	_update_visual_scale_and_shadow()


func _step_physics(dt: float) -> void:
	_sim_time += dt
	if _sim_time >= MAX_SIM_TIME:
		_finish_shot(false)
		return

	var pos := global_position

	# Check out-of-bounds
	var surface := course.get_surface_at(pos.x, pos.z)
	if surface == CourseDataScript.Surface.OOB:
		_hit_oob = true
		_finish_shot(false)
		return

	if state == State.IN_FLIGHT:
		_step_flight(dt)
	elif state == State.ROLLING:
		_step_rolling(dt)


func _step_flight(dt: float) -> void:
	var wind := course.get_wind_vector_mps()
	var v_rel := velocity - wind
	var speed := v_rel.length()

	var accel := Vector3(0.0, -GRAVITY, 0.0)
	if speed > 0.25:
		var omega := spin_rad_s.length()
		var spin_ratio := clampf((omega * BALL_RADIUS) / speed, 0.0, 0.55)

		# Calibrated dimpled golf ball aerodynamics (Cd & Cl)
		var cd := 0.215 + 0.16 * spin_ratio
		if speed < 24.0:
			cd += 0.06 * (1.0 - speed / 24.0)
		var cl := clampf(0.075 + 0.85 * spin_ratio - 0.35 * spin_ratio * spin_ratio, 0.0, 0.34)

		var q := 0.5 * AIR_DENSITY * BALL_AREA * speed * speed
		var drag_force := -v_rel.normalized() * (q * cd)
		var magnus_force := Vector3.ZERO
		if omega > 1.0:
			var lift_dir := spin_rad_s.cross(v_rel)
			if lift_dir.length_squared() > 0.0001:
				magnus_force = lift_dir.normalized() * (q * cl)

		accel += (drag_force + magnus_force) / BALL_MASS

	# Semi-implicit Euler at 240 Hz (stable and accurate)
	var prev_pos: Vector3 = global_position
	velocity += accel * dt
	global_position += velocity * dt

	# Gradual aerodynamic spin decay (~3.5% per second)
	spin_rad_s *= exp(-0.035 * dt)

	var rel_h := global_position.y - _start_pos.y
	if rel_h > _apex_m:
		_apex_m = rel_h

	# Visual ball spin rotation
	if spin_rad_s.length_squared() > 1.0:
		_ball_mesh.rotate(spin_rad_s.normalized(), clampf(spin_rad_s.length() * dt * 0.12, 0.0, 0.5))

	if _voxel_hit_cooldown > 0.0:
		_voxel_hit_cooldown -= dt

	# Check floating aerial bonus rings (Mario course & Target Shooting)
	_check_aerial_rings()

	# Check upright GolfDartboard swept intersection (Golf Darts)
	_check_dartboard_collision(prev_pos, global_position)

	# Check CarGridArena 8x15 car lot swept collision (Car Smash Chain Reaction)
	_check_car_grid_collision(prev_pos, global_position)

	# Check NavalFleetArena warships out in the ocean (Naval Strike)
	_check_naval_fleet_collision(prev_pos, global_position)

	# Check destructible VoxelBuilding collision (Voxel Demolition)
	_check_voxel_building_collision()

	# Tree collisions during flight
	_check_tree_collision()

	# Terrain & water impact check
	var pos := global_position
	var surf := course.get_surface_at(pos.x, pos.z)
	if surf == CourseDataScript.Surface.WATER and pos.y <= course.water_level + BALL_RADIUS:
		if not _has_bounced:
			_has_bounced = true
			_carry_m = Vector2(pos.x - _start_pos.x, pos.z - _start_pos.z).length()
		_hit_water = true
		global_position.y = course.water_level
		if course_builder != null and course_builder.active_naval_fleet != null:
			course_builder.active_naval_fleet.spawn_water_splash(global_position)
		_finish_shot(false)
		return

	var ground_h := course.get_height_at(pos.x, pos.z)
	if pos.y - BALL_RADIUS <= ground_h:
		global_position.y = ground_h + BALL_RADIUS
		if not _has_bounced:
			_has_bounced = true
			_carry_m = Vector2(pos.x - _start_pos.x, pos.z - _start_pos.z).length()
			emit_signal("shot_bounced", global_position, surf, _carry_m)

		if surf == CourseDataScript.Surface.WATER:
			_hit_water = true
			_finish_shot(false)
			return

		_last_dry_pos = global_position
		_handle_ground_bounce(surf)


func _handle_ground_bounce(surf: int) -> void:
	var n := course.get_normal_at(global_position.x, global_position.z)
	var vn := velocity.dot(n)
	if vn >= 0.0:
		return

	var v_normal := n * vn
	var v_tangent := velocity - v_normal

	# Surface-specific bounce restitution & friction
	var restitution := 0.42
	var tang_damp := 0.72
	var spin_bite := 0.0

	match surf:
		CourseDataScript.Surface.GREEN:
			restitution = 0.32
			tang_damp = 0.62
			spin_bite = 1.0
		CourseDataScript.Surface.FRINGE:
			restitution = 0.36
			tang_damp = 0.66
			spin_bite = 0.65
		CourseDataScript.Surface.FAIRWAY, CourseDataScript.Surface.TEE:
			restitution = 0.46
			tang_damp = 0.76
			spin_bite = 0.45
		CourseDataScript.Surface.ROUGH:
			restitution = 0.28
			tang_damp = 0.50
			spin_bite = 0.15
		CourseDataScript.Surface.BUNKER:
			restitution = 0.10
			tang_damp = 0.24
			spin_bite = 0.0

	var new_v_normal := -v_normal * restitution
	var new_v_tangent := v_tangent * tang_damp

	# Backspin check/zip on approach shots landing on green or fairway
	if spin_bite > 0.0 and v_tangent.length() > 0.3:
		var fwd_t := v_tangent.normalized()
		var right_t := fwd_t.cross(n).normalized()
		# Positive backspin component along +right_t
		var backspin_rad := spin_rad_s.dot(right_t)
		var backspin_rpm := backspin_rad * 60.0 / TAU
		if backspin_rpm > 1800.0:
			var check_dv := clampf((backspin_rpm - 1800.0) * 0.00058 * spin_bite, 0.0, 5.2)
			new_v_tangent -= fwd_t * check_dv

	velocity = new_v_normal + new_v_tangent
	spin_rad_s *= 0.42

	# Transition to rolling once vertical bounce energy is low
	if new_v_normal.length() < 1.35:
		velocity = new_v_tangent
		state = State.ROLLING


func _step_rolling(dt: float) -> void:
	var pos := global_position
	var surf := course.get_surface_at(pos.x, pos.z)
	if surf == CourseDataScript.Surface.WATER:
		_hit_water = true
		_finish_shot(false)
		return

	_last_dry_pos = pos
	var n := course.get_normal_at(pos.x, pos.z)

	# Gravity along terrain slope for a rolling solid sphere (I = 2/5 mR^2 -> linear accel = 5/7 * g * sin(theta))
	var g_vec := Vector3(0.0, -GRAVITY, 0.0)
	var g_slope := (g_vec - n * g_vec.dot(n)) * (5.0 / 7.0)

	# Rolling deceleration by surface (Stimpmeter-calibrated on the green)
	var decel := 0.55
	match surf:
		CourseDataScript.Surface.GREEN:
			decel = 5.5 / maxf(6.0, course.stimpmeter)
		CourseDataScript.Surface.FRINGE:
			decel = 1.05
		CourseDataScript.Surface.FAIRWAY, CourseDataScript.Surface.TEE:
			decel = 1.55
		CourseDataScript.Surface.ROUGH:
			decel = 3.45
		CourseDataScript.Surface.BUNKER:
			decel = 7.2

	# Project velocity onto ground tangent plane
	velocity = velocity - n * velocity.dot(n)
	velocity += g_slope * dt

	var spd := velocity.length()
	if spd > 0.001:
		var friction_dv := decel * dt
		if friction_dv >= spd and g_slope.length() <= decel * 1.02:
			velocity = Vector3.ZERO
		else:
			velocity -= velocity.normalized() * minf(friction_dv, spd)

	var prev_roll_pos: Vector3 = global_position
	global_position += velocity * dt
	var new_h := course.get_height_at(global_position.x, global_position.z)
	global_position.y = new_h + BALL_RADIUS

	# Visual roll rotation
	if velocity.length() > 0.05:
		var roll_axis := n.cross(velocity).normalized()
		if roll_axis.length_squared() > 0.1:
			_ball_mesh.rotate(roll_axis, (velocity.length() / BALL_RADIUS) * dt * 0.35)

	# Check low rolling impact into voxel building foundation or car grid
	if _voxel_hit_cooldown > 0.0:
		_voxel_hit_cooldown -= dt
	_check_voxel_building_collision()
	_check_car_grid_collision(prev_roll_pos, global_position)

	# Check cup capture / lip-out (only in modes that use a cup)
	if course.uses_cup_and_pin() and _check_cup_interaction():
		return

	# Check stop condition
	if velocity.length() < 0.065 and g_slope.length() <= decel * 1.05:
		velocity = Vector3.ZERO
		_finish_shot(false)


func _check_aerial_rings() -> void:
	if course_builder == null:
		return
	var rings := course_builder.active_aerial_rings
	if rings.is_empty():
		return
	var pos := global_position
	for i in range(rings.size()):
		var r: Dictionary = rings[i]
		if bool(r["collected"]):
			continue
		var center: Vector3 = r["pos"]
		var rad: float = float(r["radius"])
		if pos.distance_to(center) <= rad + 0.65:
			course_builder.mark_aerial_ring_collected(i)
			emit_signal("aerial_ring_hit", i, int(r["points"]), str(r["label"]))


func _check_voxel_building_collision() -> void:
	if course_builder == null or course_builder.active_voxel_building == null:
		return
	if _voxel_hit_cooldown > 0.0:
		return
	var vb := course_builder.active_voxel_building
	if vb.is_destroyed:
		return
	var info := vb.check_ball_collision(global_position, velocity)
	if bool(info.get("hit", false)):
		_voxel_hit_cooldown = 0.09
		if not _has_bounced:
			_has_bounced = true
			_carry_m = Vector2(global_position.x - _start_pos.x, global_position.z - _start_pos.z).length()
		velocity = info.get("new_velocity", velocity * 0.4)
		emit_signal("voxel_building_hit", info)


func _check_dartboard_collision(prev_pos: Vector3, curr_pos: Vector3) -> void:
	if _dartboard_hit_this_shot or course_builder == null or course_builder.active_dartboard == null:
		return
	var info: Dictionary = course_builder.active_dartboard.check_ball_segment(prev_pos, curr_pos, velocity)
	if bool(info.get("hit", false)):
		_dartboard_hit_this_shot = true
		var hit_pos: Vector3 = info["hit_pos"]
		global_position = hit_pos
		if not _has_bounced:
			_has_bounced = true
			_carry_m = Vector2(hit_pos.x - _start_pos.x, hit_pos.z - _start_pos.z).length()
		velocity = info.get("new_velocity", Vector3(0.0, 1.5, 2.0))
		spin_rad_s *= 0.2
		emit_signal("dartboard_hit", info)


func _check_car_grid_collision(prev_pos: Vector3, curr_pos: Vector3) -> void:
	if _car_grid_hit_this_shot or course_builder == null or course_builder.active_car_grid == null:
		return
	var info: Dictionary = course_builder.active_car_grid.check_ball_segment(prev_pos, curr_pos, velocity)
	if bool(info.get("hit_wall", false)):
		var wall_pos: Vector3 = info["hit_pos"]
		global_position = wall_pos
		velocity = info.get("new_velocity", Vector3(0.0, 1.5, 3.0))
		spin_rad_s *= 0.25
		return
	if bool(info.get("hit", false)):
		_car_grid_hit_this_shot = true
		var hit_pos: Vector3 = info["hit_pos"]
		global_position = hit_pos
		if not _has_bounced:
			_has_bounced = true
			_carry_m = Vector2(hit_pos.x - _start_pos.x, hit_pos.z - _start_pos.z).length()
		velocity = info.get("new_velocity", Vector3(0.0, 3.5, 2.5))
		spin_rad_s *= 0.15
		state = State.IN_FLIGHT
		emit_signal("car_grid_hit", info)


func _check_naval_fleet_collision(prev_pos: Vector3, curr_pos: Vector3) -> void:
	if _naval_hit_this_shot or course_builder == null or course_builder.active_naval_fleet == null:
		return
	var info: Dictionary = course_builder.active_naval_fleet.check_ball_segment(prev_pos, curr_pos, velocity)
	if bool(info.get("hit", false)):
		_naval_hit_this_shot = true
		var hit_pos: Vector3 = info["hit_pos"]
		global_position = hit_pos
		if not _has_bounced:
			_has_bounced = true
			_carry_m = Vector2(hit_pos.x - _start_pos.x, hit_pos.z - _start_pos.z).length()
		velocity = info.get("new_velocity", Vector3(0.0, 3.5, 2.5))
		spin_rad_s *= 0.2
		emit_signal("naval_ship_hit", info)


func _check_cup_interaction() -> bool:
	var pin := course.get_pin_position_3d()
	var offset := Vector2(global_position.x - pin.x, global_position.z - pin.z)
	var dist := offset.length()
	if dist > CUP_RADIUS + 0.03:
		return false

	var spd := velocity.length()
	# Center hits drop up to ~2.2 m/s; edge hits require slower speed or lip out
	var center_factor := clampf(1.0 - (dist / CUP_RADIUS), 0.0, 1.0)
	var max_capture_spd := lerpf(0.85, 2.25, center_factor)

	if dist <= CUP_RADIUS * 0.96 and spd <= max_capture_spd:
		global_position = Vector3(pin.x, pin.y - 0.03, pin.z)
		velocity = Vector3.ZERO
		state = State.HOLED
		_finish_shot(true)
		return true
	elif dist <= CUP_RADIUS * 1.15 and spd > max_capture_spd and spd < 4.5:
		# Subtle lip-out deflection around the rim
		var radial := Vector3(offset.x, 0.0, offset.y).normalized()
		velocity = (velocity + radial * 0.45).normalized() * (spd * 0.72)
	return false


func _check_tree_collision() -> void:
	var pos := global_position
	for tree in course.tree_colliders:
		var tp: Vector3 = tree["pos"]
		var canopy_r: float = float(tree["canopy_r"])
		var dx := pos.x - tp.x
		var dz := pos.z - tp.z
		var dist2 := dx * dx + dz * dz
		if dist2 > canopy_r * canopy_r:
			continue

		var rel_y := pos.y - tp.y
		var tree_h: float = float(tree["height"])
		if rel_y < 0.0 or rel_y > tree_h:
			continue

		var trunk_r: float = float(tree["trunk_r"])
		if rel_y < 4.5 and dist2 < (trunk_r + 0.12) * (trunk_r + 0.12):
			# Solid trunk ricochet
			var normal_2d := Vector3(dx, 0.0, dz).normalized()
			if normal_2d.length_squared() < 0.1:
				normal_2d = Vector3.RIGHT
			velocity = velocity.bounce(normal_2d) * 0.45
			global_position.x = tp.x + normal_2d.x * (trunk_r + 0.2)
			global_position.z = tp.z + normal_2d.z * (trunk_r + 0.2)
			return
		elif rel_y >= 3.2:
			# Leafy canopy slowdown & slight scatter
			velocity *= 0.92
			velocity.y = minf(velocity.y, 1.5)
			return


func _finish_shot(holed: bool) -> void:
	if not holed:
		state = State.AT_REST

	var end_pos := global_position
	var total_m := Vector2(end_pos.x - _start_pos.x, end_pos.z - _start_pos.z).length()
	var right_dir := Vector2(cos(_aim_yaw_rad), sin(_aim_yaw_rad))
	var delta_2d := Vector2(end_pos.x - _start_pos.x, end_pos.z - _start_pos.z)
	var offline_m := delta_2d.dot(right_dir)

	var surf := course.get_surface_at(end_pos.x, end_pos.z)
	if _hit_water:
		surf = CourseDataScript.Surface.WATER
	elif _hit_oob:
		surf = CourseDataScript.Surface.OOB

	var result := {
		"holed": holed,
		"hit_water": _hit_water,
		"hit_oob": _hit_oob,
		"surface": surf,
		"surface_name": course.get_surface_name(surf),
		"end_pos": end_pos,
		"last_dry_pos": _last_dry_pos,
		"start_pos": _start_pos,
		"carry_yd": _carry_m * CourseDataScript.YARDS_PER_METER,
		"total_yd": total_m * CourseDataScript.YARDS_PER_METER,
		"offline_yd": offline_m * CourseDataScript.YARDS_PER_METER,
		"apex_ft": _apex_m * 3.28084,
		"launch": _last_launch,
	}
	emit_signal("shot_finished", result)


func _update_visual_scale_and_shadow() -> void:
	if course == null or _ball_mesh == null or _shadow_mesh == null:
		return

	var ground_h := course.get_height_at(global_position.x, global_position.z)
	var height_above := maxf(0.0, global_position.y - ground_h)
	var surf := course.get_surface_at(global_position.x, global_position.z)

	# Keep ball realistic on the green, slightly scaled up at long distance for clear visibility
	var target_scale := 0.72 if surf == CourseDataScript.Surface.GREEN else lerpf(1.0, 1.55, clampf(height_above / 25.0, 0.0, 1.0))
	_ball_mesh.scale = Vector3.ONE * target_scale

	_shadow_mesh.global_position = Vector3(global_position.x, ground_h + 0.025, global_position.z)
	var shadow_scale := clampf(1.0 - height_above * 0.015, 0.35, 1.1)
	_shadow_mesh.scale = Vector3(shadow_scale, 1.0, shadow_scale)
	_shadow_mesh.visible = (state != State.HOLED)
