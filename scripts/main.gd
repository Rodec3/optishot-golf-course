extends Node3D

## Main Golf Simulator Game Controller.
## Supports:
##   - 3 themed 3-hole courses: Realistic (Pinecrest Links), Voxel/Minecraft (Blockcraft Valley), Arcade/Mario (Mushroom Kingdom Links)
##   - 4 golf mini-games: Target Shooting, Voxel Demolition, Closest to the Pin, Long Drive Championship
##   - Live theme swapping on any course or mini-game
##   - Multi-protocol OptiShot Bridge (UDP 9210 / TCP 9210 / WebSocket 9211) + built-in Test Swing UI

const CourseDataScript = preload("res://scripts/course/course_data.gd")
const CourseBuilderScript = preload("res://scripts/course/course_builder.gd")
const ShotTracerScript = preload("res://scripts/course/shot_tracer.gd")
const ShotModelScript = preload("res://scripts/physics/shot_model.gd")
const BallPhysicsScript = preload("res://scripts/physics/ball_physics.gd")
const OptiShotBridgeScript = preload("res://scripts/network/optishot_bridge.gd")
const GolfCameraScript = preload("res://scripts/camera/golf_camera.gd")
const GolfHUDScript = preload("res://scripts/ui/golf_hud.gd")

const LIGHTING_PRESETS := ["morning", "noon", "golden"]
const THEME_CYCLE := ["realistic", "voxel", "arcade"]

const CATALOG_COURSES := [
	{
		"title": "Granite Ridge — Ruby Course",
		"badge": "18 Holes • Par 70",
		"art_id": "ruby_course",
		"default_sky": "morning",
		"description": "Full 18-hole championship course on the Niagara Escarpment with 5 tee sets, ponds, creeks, mossy granite outcrops, and mixed maple/birch forests.",
		"stats": ["18 Holes", "Par 70", "5 Tee Sets", "5,747 yds"],
		"tee_preview": [
			{ "label": "Blue\n5747", "color": Color(0.10, 0.36, 0.84) },
			{ "label": "B/W\n5524", "color": Color(0.36, 0.62, 0.94) },
			{ "label": "White\n5300", "color": Color(0.94, 0.95, 0.96) },
			{ "label": "W/R\n4797", "color": Color(0.94, 0.50, 0.50) },
			{ "label": "Red\n4649", "color": Color(0.84, 0.14, 0.16) },
		],
		"path": "res://courses/granite_ridge_ruby.json",
		"accent": Color(0.62, 0.14, 0.20),
	},
	{
		"title": "Pinecrest Links",
		"badge": "Realistic • 3 Holes",
		"art_id": "pinecrest",
		"default_sky": "morning",
		"description": "Scenic 3-hole alpine signature loop featuring a gentle dogleg Par 4 opener, Mirror Pond Par 3 over water, and a sweeping Ridgeview Par 5.",
		"stats": ["3 Holes", "Par 12", "Alpine Vista"],
		"path": "res://courses/pinecrest_3hole.json",
		"accent": Color(0.14, 0.42, 0.28),
	},
	{
		"title": "Blockcraft Valley",
		"badge": "Minecraft • 3 Holes",
		"art_id": "blockcraft",
		"default_sky": "noon",
		"description": "Terraced voxel cliffs, square emerald lakes, cube trees, and floating blocky clouds across a playful 3-hole voxel golf adventure.",
		"stats": ["3 Holes", "Voxel Theme", "Cube Forest"],
		"path": "res://courses/blockcraft_valley.json",
		"accent": Color(0.20, 0.48, 0.22),
	},
	{
		"title": "Mushroom Kingdom Links",
		"badge": "Mario • 3 Holes",
		"art_id": "mushroom",
		"default_sky": "noon",
		"description": "Vibrant cel-shaded checkerboard fairways lined with giant glossy green Warp Pipes, spotted toadstools, and floating golden Sky Rings.",
		"stats": ["3 Holes", "Arcade Theme", "Sky Rings"],
		"path": "res://courses/mushroom_kingdom_links.json",
		"accent": Color(0.66, 0.18, 0.22),
	},
]

const CATALOG_GAMES := [
	{
		"title": "Car Smash — Chain Reaction",
		"badge": "1-4 Players",
		"art_id": "car_smash",
		"supports_multiplayer": true,
		"description": "Blast an 8x15 lot of 5-color sports cars plus Bomb 3x3, Rainbow Wild & 2X Gold power-up cars! Matching colors chain-explode and refill from the GARAGE!",
		"stats": ["1-4 Players", "8x15 Lot", "Power-Up Cars"],
		"path": "res://courses/game_car_smash.json",
		"accent": Color(0.68, 0.24, 0.12),
	},
	{
		"title": "Naval Strike — Sink the Fleet",
		"badge": "1-4 Players",
		"art_id": "naval_fleet",
		"supports_multiplayer": true,
		"description": "Launch shots off a coastal cliff into the bay to strike and sink Patrol Boats, Submarines, Destroyers, Cruisers, and Aircraft Carriers!",
		"stats": ["1-4 Players", "5 Ship Classes", "3 Harbors"],
		"path": "res://courses/game_naval_fleet.json",
		"accent": Color(0.10, 0.38, 0.56),
	},
	{
		"title": "Golf Darts — Race to 200",
		"badge": "1-4 Players",
		"art_id": "golf_darts",
		"supports_multiplayer": true,
		"description": "Fire wedges and irons at a giant regulation 20-segment upright dartboard with exact Double, Triple, and Bullseye scoring!",
		"stats": ["1-4 Players", "Race to 200", "3 Distances"],
		"path": "res://courses/game_dartboard.json",
		"accent": Color(0.62, 0.16, 0.24),
	},
	{
		"title": "Voxel Demolition",
		"badge": "Destroy Building",
		"art_id": "voxel_demo",
		"description": "Smash 1,400+ voxel buildings (Clocktower Keep, Glass Skyscraper, Grand Castle) until gravity collapses the entire structure!",
		"stats": ["3 Buildings", "Gravity Collapse", "1,400+ Voxels"],
		"path": "res://courses/game_voxel_demolition.json",
		"accent": Color(0.54, 0.20, 0.36),
	},
	{
		"title": "Target Shooting (Bullseye)",
		"badge": "10 Shots",
		"art_id": "target_range",
		"description": "Topgolf-style arena featuring 6 glowing concentric bullseye pads (55-235 yds), floating aerial Sky Rings, and up to 4x combo streaks!",
		"stats": ["10 Shots", "6 Targets", "4x Streaks"],
		"path": "res://courses/game_target_range.json",
		"accent": Color(0.58, 0.28, 0.14),
	},
	{
		"title": "Closest to the Pin",
		"badge": "5 Shots",
		"art_id": "closest_pin",
		"description": "Five precision par-3 approaches from 85 to 195 yards, scored by exact proximity in feet to the cup.",
		"stats": ["5 Par-3 Pins", "85-195 yds", "Precision"],
		"path": "res://courses/game_closest_to_pin.json",
		"accent": Color(0.18, 0.38, 0.58),
	},
	{
		"title": "Long Drive Championship",
		"badge": "5 Drives",
		"art_id": "long_drive",
		"description": "Unleash 5 full-power drives inside the 55-yard championship grid corridor to set your longest distance record!",
		"stats": ["5 Drives", "55-yd Grid", "Distance Record"],
		"path": "res://courses/game_long_drive.json",
		"accent": Color(0.42, 0.32, 0.14),
	},
]

const CAR_SCORE_LIMITS: PackedInt32Array = [250, 500, 1000, 2000]
const NAVAL_SCORE_LIMITS: PackedInt32Array = [300, 500, 800, 1200]

const DART_PLAYER_COLORS: Array[Color] = [
	Color(0.32, 0.84, 1.0),
	Color(1.0, 0.42, 0.40),
	Color(1.0, 0.86, 0.28),
	Color(0.42, 0.96, 0.58),
]

@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var sun_light: DirectionalLight3D = $SunLight

var course: CourseData
var course_builder: CourseBuilder
var ball: GolfBallPhysics
var tracer: ShotTracer
var cam: GolfCamera
var bridge: OptiShotBridge
var hud: GolfHUD

var active_course_path: String = "res://courses/granite_ridge_ruby.json"
var has_started_session: bool = false
var current_hole_idx: int = 0
var hole_scores: Array = []
var current_stroke: int = 1
var current_club_idx: int = 0

var base_aim_yaw_rad: float = 0.0
var aim_offset_deg: float = 0.0
var last_shot_start_pos: Vector3 = Vector3.ZERO
var green_grid_enabled: bool = false
var lighting_idx: int = 0
var hole_completed: bool = false

# Mini-game & arcade tracking state
var arcade_ring_points: int = 0
var shot_ring_points: int = 0

var target_score: int = 0
var target_streak: int = 0
var target_hits: int = 0
var target_best_shot_pts: int = 0
var target_shot_log: Array = []

var ctp_total_points: int = 0
var ctp_best_ft: float = 9999.0
var ctp_results: Array = []

var ld_best_yd: float = 0.0
var ld_in_grid_count: int = 0
var ld_results: Array = []

var demo_shots_taken: int = 0
var demo_blocks_blasted_total: int = 0
var demo_blocks_collapsed_total: int = 0
var demo_building_destroyed_flag: bool = false

# Multiplayer Golf Darts (First to 200) state
var dart_player_count: int = 2
var dart_darts_per_turn: int = 3
var dart_players: Array = []
var dart_active_player_idx: int = 0
var dart_shot_in_turn: int = 1
var dart_turn_points: int = 0
var dart_last_hit_info: Dictionary = {}
var dart_winner_idx: int = -1

# Multiplayer Car Smash Chain Reaction state
var car_player_count: int = 2
var car_shots_per_turn: int = 1
var car_score_limit_idx: int = 1 # Default 500 pts
var car_players: Array = []
var car_active_player_idx: int = 0
var car_shot_in_turn: int = 1
var car_turn_points: int = 0
var car_last_hit_info: Dictionary = {}
var car_winner_idx: int = -1

# Multiplayer Naval Strike (Sink the Fleet) state
var naval_player_count: int = 2
var naval_shots_per_turn: int = 1
var naval_score_limit_idx: int = 1 # Default 500 pts
var naval_players: Array = []
var naval_active_player_idx: int = 0
var naval_shot_in_turn: int = 1
var naval_turn_points: int = 0
var naval_last_hit_info: Dictionary = {}
var naval_winner_idx: int = -1


func _ready() -> void:
	course = CourseDataScript.new()

	course_builder = CourseBuilderScript.new()
	course_builder.name = "CourseBuilder"
	add_child(course_builder)

	tracer = ShotTracerScript.new()
	tracer.name = "ShotTracer"
	add_child(tracer)

	ball = BallPhysicsScript.new()
	ball.name = "GolfBall"
	ball.course = course
	ball.course_builder = course_builder
	add_child(ball)
	ball.shot_bounced.connect(_on_ball_bounced)
	ball.shot_finished.connect(_on_shot_finished)
	ball.aerial_ring_hit.connect(_on_aerial_ring_hit)
	ball.voxel_building_hit.connect(_on_voxel_building_hit)
	ball.dartboard_hit.connect(_on_dartboard_hit)
	ball.car_grid_hit.connect(_on_car_grid_hit)
	ball.naval_ship_hit.connect(_on_naval_ship_hit)

	cam = GolfCameraScript.new()
	cam.name = "GolfCamera"
	cam.course = course
	add_child(cam)
	cam.make_current()

	bridge = OptiShotBridgeScript.new()
	bridge.name = "OptiShotBridge"
	add_child(bridge)
	bridge.shot_packet_received.connect(_on_optishot_packet_received)
	bridge.status_changed.connect(_on_bridge_status_changed)

	hud = GolfHUDScript.new()
	hud.name = "GolfHUD"
	add_child(hud)
	hud.populate_catalog(CATALOG_COURSES, CATALOG_GAMES)
	hud.club_change_requested.connect(_change_club)
	hud.aim_reset_requested.connect(_reset_aim)
	hud.manual_shot_requested.connect(_on_manual_shot_requested)
	hud.mulligan_requested.connect(_on_mulligan_requested)
	hud.toggle_grid_requested.connect(_toggle_green_grid)
	hud.toggle_flyover_requested.connect(_toggle_flyover)
	hud.cycle_lighting_requested.connect(_cycle_lighting)
	hud.cycle_theme_requested.connect(_cycle_theme)
	hud.cycle_tee_requested.connect(_cycle_tee)
	hud.hole_jump_requested.connect(_load_hole)
	hud.next_hole_requested.connect(_advance_next_hole)
	hud.restart_round_requested.connect(_restart_round)
	hud.scorecard_toggle_requested.connect(_toggle_scorecard)
	hud.catalog_item_selected.connect(_load_course_file)
	hud.dart_players_changed.connect(_on_dart_players_changed)
	hud.dart_turn_mode_toggled.connect(_on_dart_turn_mode_toggled)
	hud.score_limit_cycled.connect(_on_score_limit_cycled)
	hud.home_launch_requested.connect(_on_home_launch_requested)
	hud.home_open_requested.connect(_open_home_screen)
	hud.home_resume_requested.connect(_resume_from_home)

	hud.update_bridge_status(bridge.get_status_summary())
	_load_course_file(active_course_path)
	# Boot straight onto the new Home Screen over a sweeping live 3D aerial showcase!
	_open_home_screen(true)


func _open_home_screen(snap_camera: bool = false) -> void:
	hud.open_home_screen(has_started_session)
	course_builder.update_aim_guide(course, ball.global_position, _get_total_aim_yaw(), _get_selected_carry_m(), false)
	cam.start_home_showcase(snap_camera)


func _resume_from_home() -> void:
	if not has_started_session:
		return
	hud.close_home_screen()
	cam.mode = GolfCameraScript.Mode.ADDRESS
	cam.reset_orbit()
	_refresh_aim_and_camera(false)
	_refresh_hud_and_bridge()


func _on_home_launch_requested(cfg: Dictionary) -> void:
	var target_path: String = str(cfg.get("path", active_course_path))
	var tee_idx: int = int(cfg.get("tee_index", 0))
	var sky_preset: String = str(cfg.get("sky_preset", ""))
	var players_cnt: int = clampi(int(cfg.get("players", 2)), 1, 4)
	var cat: String = str(cfg.get("category", "courses"))

	# Apply chosen multiplayer player count before loading game arenas
	if cat == "games":
		car_player_count = players_cnt
		naval_player_count = players_cnt
		dart_player_count = players_cnt

	has_started_session = true
	hud.close_home_screen()
	_load_course_file(target_path)

	# Apply selected tee set (e.g. Blue / White / Red on Granite Ridge Ruby Course)
	if course.has_tee_sets():
		var clamped_tee: int = clampi(tee_idx, 0, course.tee_sets.size() - 1)
		if clamped_tee != course.active_tee_index:
			course.active_tee_index = clamped_tee
			hud.set_tee_button_state(true, course.get_active_tee_name(), course.get_total_yardage(), course.get_active_tee_color())
			_load_hole(0)

	# Apply selected time-of-day sky lighting preset for courses
	if cat == "courses" and not sky_preset.is_empty():
		var s_idx: int = LIGHTING_PRESETS.find(sky_preset)
		if s_idx >= 0:
			lighting_idx = s_idx
			course_builder.apply_environment_preset(world_env, sun_light, LIGHTING_PRESETS[lighting_idx], course.theme)
			hud.set_lighting_button_label(LIGHTING_PRESETS[lighting_idx])

	cam.mode = GolfCameraScript.Mode.ADDRESS
	cam.reset_orbit()
	_refresh_aim_and_camera(true)
	_refresh_hud_and_bridge()


func _load_course_file(path: String) -> void:
	if not course.load_from_file(path):
		hud.show_toast("Failed to load: %s" % path, 3.0)
		return
	active_course_path = path

	# Sync lighting preset from course default
	var def_env := course.default_environment
	var found_idx := LIGHTING_PRESETS.find(def_env)
	lighting_idx = found_idx if found_idx >= 0 else 0
	course_builder.apply_environment_preset(world_env, sun_light, LIGHTING_PRESETS[lighting_idx], course.theme)
	hud.set_lighting_button_label(LIGHTING_PRESETS[lighting_idx])
	hud.set_theme_button_label(course.theme)
	hud.set_tee_button_state(course.has_tee_sets(), course.get_active_tee_name(), course.get_total_yardage(), course.get_active_tee_color())

	var btn_prefix := "Hole"
	if course.mode == "voxel_demolition":
		btn_prefix = "Bldg"
	elif course.mode == "closest_to_pin":
		btn_prefix = "Pin"
	elif course.mode == "dartboard":
		btn_prefix = "Board"
	elif course.mode == "car_grid":
		btn_prefix = "Lot"
	elif course.mode == "naval_fleet":
		btn_prefix = "Harbor"
	hud.rebuild_hole_buttons(course.get_hole_count(), btn_prefix)

	_reset_all_round_stats()
	_load_hole(0)


func _reset_all_round_stats() -> void:
	hole_scores.resize(course.get_hole_count())
	for i in range(hole_scores.size()):
		hole_scores[i] = 0

	arcade_ring_points = 0
	target_score = 0
	target_streak = 0
	target_hits = 0
	target_best_shot_pts = 0
	target_shot_log.clear()

	ctp_total_points = 0
	ctp_best_ft = 9999.0
	ctp_results.clear()

	ld_best_yd = 0.0
	ld_in_grid_count = 0
	ld_results.clear()

	demo_shots_taken = 0
	demo_blocks_blasted_total = 0
	demo_blocks_collapsed_total = 0
	demo_building_destroyed_flag = false


func _process(delta: float) -> void:
	if course == null or ball == null:
		return

	var is_at_rest := (ball.state == BallPhysicsScript.State.AT_REST) and not hole_completed

	if is_at_rest and not hud.is_any_modal_visible():
		var aim_input := Input.get_axis("aim_left", "aim_right")
		if absf(aim_input) > 0.01:
			aim_offset_deg = clampf(aim_offset_deg + aim_input * 38.0 * delta, -55.0, 55.0)
			_refresh_aim_and_camera(false)

	if ball.state == BallPhysicsScript.State.IN_FLIGHT or ball.state == BallPhysicsScript.State.ROLLING:
		cam.update_follow_target(ball.global_position, ball.velocity)
		hud.minimap.update_state(ball.global_position, _get_total_aim_yaw(), _get_selected_carry_m(), false)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			if hud.is_home_visible():
				_resume_from_home()
			else:
				_open_home_screen(false)
			return

	if hud.is_home_visible():
		return

	if event.is_action_pressed("toggle_scorecard"):
		_toggle_scorecard()
		return

	if hud.is_any_modal_visible():
		return

	if event.is_action_pressed("toggle_grid"):
		_toggle_green_grid()
	elif event.is_action_pressed("toggle_flyover"):
		_toggle_flyover()
	elif event.is_action_pressed("club_up"):
		_change_club(1)
	elif event.is_action_pressed("club_down"):
		_change_club(-1)
	elif event.is_action_pressed("reset_shot"):
		_on_mulligan_requested()
	elif event.is_action_pressed("hit_shot"):
		if ball.state == BallPhysicsScript.State.AT_REST and not hole_completed:
			var club: Dictionary = ShotModelScript.CLUBS[current_club_idx]
			_execute_shot(hud.get_manual_shot_packet(str(club["id"])), "Test Swing")


func _load_hole(index: int) -> void:
	current_hole_idx = clampi(index, 0, course.get_hole_count() - 1)
	course.select_hole(current_hole_idx)
	course_builder.build_hole(course)
	hud.minimap.rebuild_for_hole(course)
	hud.update_active_hole_nav(current_hole_idx)
	hud.hide_scorecard()
	hud.hide_mode_menu()

	current_stroke = 1
	hole_completed = false
	tracer.clear_trace()

	if course.mode == "voxel_demolition":
		demo_shots_taken = 0
		demo_blocks_blasted_total = 0
		demo_blocks_collapsed_total = 0
		demo_building_destroyed_flag = false
		if course_builder.active_voxel_building != null:
			course_builder.active_voxel_building.building_destroyed.connect(_on_voxel_building_destroyed)
	elif course.mode == "dartboard":
		_reset_darts_match()
	elif course.mode == "car_grid":
		_reset_car_grid_match()
		_connect_car_grid_signals()
	elif course.mode == "naval_fleet":
		_reset_naval_match()
		_connect_naval_fleet_signals()

	var tee_3d := course.get_tee_position_3d()
	ball.place_at(tee_3d)
	last_shot_start_pos = tee_3d

	_aim_toward(course.get_aim_target_3d())
	_auto_select_club()

	green_grid_enabled = false
	course_builder.set_green_grid_visible(false)
	hud.set_grid_button_state(false)
	hud.set_flyover_button_state(false)
	hud.set_shots_locked(false)

	cam.mode = GolfCameraScript.Mode.ADDRESS
	cam.reset_orbit()
	_refresh_aim_and_camera(true)
	_refresh_hud_and_bridge()

	var h := course.active_hole
	if course.mode == "naval_fleet":
		var n_goal: int = NAVAL_SCORE_LIMITS[naval_score_limit_idx]
		hud.show_toast("NAVAL STRIKE (First to %d) — Sink the fleet! Player 1's Turn (%dP)" % [n_goal, naval_player_count], 3.5)
	elif course.mode == "car_grid":
		var goal_pts: int = CAR_SCORE_LIMITS[car_score_limit_idx]
		hud.show_toast("CAR SMASH (First to %d) — Player 1's Turn! (%dP)" % [goal_pts, car_player_count], 3.4)
	elif course.mode == "dartboard":
		hud.show_toast("GOLF DARTS (First to %d) — Player 1's Turn! (%dP)" % [course.target_score, dart_player_count], 3.4)
	elif course.mode == "voxel_demolition":
		hud.show_toast("VOXEL DEMOLITION: %s — Destroy the building!" % str(h.get("name", "")), 3.4)
	elif course.mode == "target_range":
		hud.show_toast("TARGET SHOOTING: 10 shots — hit the bullseyes & sky rings!", 3.4)
	elif course.mode == "long_drive":
		hud.show_toast("LONG DRIVE: 5 bombs inside the 55-yd grid!", 3.2)
	elif course.mode == "closest_to_pin":
		hud.show_toast("CLOSEST TO THE PIN — Shot %d/5: %s" % [current_hole_idx + 1, str(h.get("name", ""))], 3.0)
	else:
		hud.show_toast("Hole %d: %s (Par %d, %d yds)" % [
			int(h.get("hole_number", 1)),
			str(h.get("name", "")),
			int(h.get("par", 4)),
			int(h.get("yardage", 350)),
		], 3.2)


func _execute_shot(packet: Dictionary, source_label: String) -> void:
	if ball.state != BallPhysicsScript.State.AT_REST or hole_completed:
		return

	shot_ring_points = 0
	dart_last_hit_info = {}
	car_last_hit_info = {}
	naval_last_hit_info = {}
	course_builder.reset_aerial_rings_for_shot()

	var selected_club_id := str(ShotModelScript.CLUBS[current_club_idx]["id"])
	var lie_surf := course.get_surface_at(ball.global_position.x, ball.global_position.z)

	if packet.has("club"):
		current_club_idx = ShotModelScript.get_club_index(str(packet["club"]))
		selected_club_id = str(ShotModelScript.CLUBS[current_club_idx]["id"])

	var launch := ShotModelScript.compute_launch(packet, selected_club_id, lie_surf, course.stimpmeter)

	last_shot_start_pos = Vector3(
		ball.global_position.x,
		course.get_height_at(ball.global_position.x, ball.global_position.z),
		ball.global_position.z
	)

	if course.mode == "voxel_demolition":
		demo_shots_taken += 1

	hud.set_shots_locked(true)
	course_builder.update_aim_guide(course, ball.global_position, _get_total_aim_yaw(), _get_selected_carry_m(), false)
	tracer.start_trace(ball.global_position)

	var aim_yaw := _get_total_aim_yaw()
	ball.launch_shot(launch, aim_yaw)
	cam.start_follow(ball.global_position, aim_yaw)
	hud.set_flyover_button_state(false)

	if source_label != "Test Swing":
		hud.show_toast("OptiShot (%s): %s • %.0f mph" % [
			source_label,
			str(launch.get("club_name", "")),
			float(launch.get("ball_speed_mph", 0.0)),
		], 2.0)

	_refresh_hud_and_bridge()


func _on_optishot_packet_received(packet: Dictionary, source: String) -> void:
	if hud.is_home_visible():
		return
	if hole_completed or ball.state != BallPhysicsScript.State.AT_REST or hud.is_any_modal_visible():
		hud.show_toast("Shot ignored — wait for ready state", 1.8)
		return
	_execute_shot(packet, source)


func _on_manual_shot_requested(packet: Dictionary) -> void:
	if hud.is_home_visible():
		return
	var club: Dictionary = ShotModelScript.CLUBS[current_club_idx]
	packet["club"] = str(club["id"])
	_execute_shot(packet, "Test Swing")


func _on_aerial_ring_hit(_ring_index: int, points: int, label: String) -> void:
	shot_ring_points += points
	arcade_ring_points += points
	hud.show_toast("%s  +%d PTS!" % [label, points], 2.2)
	_refresh_hud_and_bridge()


func _on_voxel_building_hit(info: Dictionary) -> void:
	var blasted := int(info.get("blocks_blasted", 0))
	var collapsed := int(info.get("blocks_collapsed", 0))
	demo_blocks_blasted_total += blasted
	demo_blocks_collapsed_total += collapsed

	var vb := course_builder.active_voxel_building
	if vb != null:
		var shake := 0.85 if bool(info.get("collapsed_all", false)) else (0.48 if collapsed > 10 else 0.25)
		cam.focus_on_impact(vb.get_center_world(), shake)

	if bool(info.get("collapsed_all", false)):
		hud.show_toast("BUILDING COLLAPSED!!  DESTROYED IN %d SHOTS!" % demo_shots_taken, 4.2)
	elif collapsed > 0:
		hud.show_toast("GRAVITY COLLAPSE! %d blasted + %d collapsed!" % [blasted, collapsed], 2.6)
	else:
		hud.show_toast("DIRECT HIT! %d voxels shattered!" % blasted, 2.0)

	_refresh_hud_and_bridge()


func _on_voxel_building_destroyed(_total_blocks: int) -> void:
	demo_building_destroyed_flag = true
	hole_completed = true
	var vb := course_builder.active_voxel_building
	if vb != null:
		cam.focus_on_impact(vb.get_center_world(), 0.95)
	_refresh_hud_and_bridge()


func _on_dartboard_hit(info: Dictionary) -> void:
	if course.mode != "dartboard" or dart_players.is_empty():
		return
	dart_last_hit_info = info
	var pl: Dictionary = dart_players[dart_active_player_idx]
	var pts: int = int(info.get("points", 0))
	var label: String = str(info.get("label", "HIT"))
	var pcol: Color = pl["color"]
	var db := course_builder.active_dartboard
	if db != null:
		db.add_dart_marker(info["hit_pos"], pcol)
		# Frame the dartboard straight-on so everyone can read the exact wedge & pin!
		cam.focus_on_impact(db.get_center_world(), 0.20 if pts >= 40 else 0.10, Vector3(0.0, 0.5, 19.5))

	pl["score"] = int(pl["score"]) + pts
	dart_turn_points += pts
	if pts > int(pl["best_dart"]):
		pl["best_dart"] = pts
		pl["best_label"] = label

	var new_score: int = int(pl["score"])
	if new_score >= course.target_score:
		dart_winner_idx = dart_active_player_idx
		hole_completed = true
		hud.show_toast("%s WINS!!  %s -> %d PTS!" % [str(pl["name"]).to_upper(), label, new_score], 4.5)
	else:
		hud.show_toast("%s: %s  (%d / %d)" % [str(pl["name"]), label, new_score, course.target_score], 2.6)

	_refresh_hud_and_bridge()


func _on_car_grid_hit(info: Dictionary) -> void:
	if course.mode != "car_grid" or car_players.is_empty():
		return
	car_last_hit_info = info
	var pl: Dictionary = car_players[car_active_player_idx]
	var pts: int = int(info.get("points", 0))
	var cluster_sz: int = int(info.get("cluster_size", 1))
	var col_name: String = str(info.get("color_name", "Car"))
	var mult: int = int(info.get("multiplier", 1))
	var bombs_hit: int = int(info.get("bombs_hit", 0))
	var rainbows_hit: int = int(info.get("rainbows_hit", 0))
	var cluster_center: Vector3 = info.get("cluster_center", info["hit_pos"])
	var goal_pts: int = CAR_SCORE_LIMITS[car_score_limit_idx]

	var shake: float = clampf(0.18 + float(cluster_sz) * 0.06 + float(bombs_hit) * 0.14, 0.22, 0.85)
	cam.focus_on_impact(cluster_center, shake, Vector3(0.0, 18.0, 28.0))

	pl["score"] = int(pl["score"]) + pts
	pl["cars_smashed"] = int(pl["cars_smashed"]) + cluster_sz
	car_turn_points += pts
	if cluster_sz > int(pl["best_chain"]):
		pl["best_chain"] = cluster_sz
		pl["best_chain_pts"] = pts

	var pu_tags: PackedStringArray = PackedStringArray()
	if bombs_hit > 0:
		pu_tags.append("BOMB 3x3")
	if rainbows_hit > 0:
		pu_tags.append("WILD")
	if mult > 1:
		pu_tags.append("%dX GOLD" % mult)
	var pu_str: String = (" [%s]" % " + ".join(pu_tags)) if not pu_tags.is_empty() else ""

	var new_score: int = int(pl["score"])
	if new_score >= goal_pts:
		car_winner_idx = car_active_player_idx
		hole_completed = true
		hud.show_toast("%s WINS!!  %dx CHAIN%s (+%d) -> %d PTS!" % [
			str(pl["name"]).to_upper(), cluster_sz, pu_str, pts, new_score
		], 4.6)
	elif cluster_sz >= 2 or not pu_tags.is_empty():
		hud.show_toast("%s: %dx %s CHAIN%s  +%d PTS  (%d / %d)" % [
			str(pl["name"]), cluster_sz, col_name.to_upper(), pu_str, pts, new_score, goal_pts
		], 3.4)
	else:
		hud.show_toast("%s: %s CAR BOOM!  +%d PTS  (%d / %d)" % [
			str(pl["name"]), col_name.to_upper(), pts, new_score, goal_pts
		], 2.5)

	_refresh_hud_and_bridge()


func _on_naval_ship_hit(info: Dictionary) -> void:
	if course.mode != "naval_fleet" or naval_players.is_empty():
		return
	naval_last_hit_info = info
	var pl: Dictionary = naval_players[naval_active_player_idx]
	var pts: int = int(info.get("points", 0))
	var ship_title: String = str(info.get("ship_title", "Ship"))
	var sunk_now: bool = bool(info.get("sunk", false))
	var is_crit: bool = bool(info.get("is_crit", false))
	var hp_left: int = int(info.get("hp_left", 0))
	var ship_pos: Vector3 = info.get("ship_pos", info["hit_pos"])
	var goal_pts: int = NAVAL_SCORE_LIMITS[naval_score_limit_idx]

	var shake: float = 0.72 if sunk_now else (0.34 if is_crit else 0.22)
	cam.focus_on_impact(ship_pos + Vector3(0.0, 2.2, 0.0), shake, Vector3(0.0, 14.0, 26.0))

	pl["score"] = int(pl["score"]) + pts
	pl["hits"] = int(pl["hits"]) + 1
	if sunk_now:
		pl["ships_sunk"] = int(pl["ships_sunk"]) + 1
	naval_turn_points += pts

	var new_score: int = int(pl["score"])
	if new_score >= goal_pts:
		naval_winner_idx = naval_active_player_idx
		hole_completed = true
		hud.show_toast("%s WINS!!  %s %s (+%d) -> %d PTS!" % [
			str(pl["name"]).to_upper(),
			ship_title.to_upper(),
			"SUNK!!" if sunk_now else "HIT!",
			pts,
			new_score,
		], 4.6)
	elif sunk_now:
		hud.show_toast("%s SUNK THE %s!!  +%d PTS  (%d / %d)" % [
			str(pl["name"]).to_upper(), ship_title.to_upper(), pts, new_score, goal_pts
		], 3.5)
	elif is_crit:
		hud.show_toast("%s: DIRECT CITADEL HIT on %s! +%d PTS (%d HP left)" % [
			str(pl["name"]), ship_title, pts, hp_left
		], 2.8)
	else:
		hud.show_toast("%s: HIT %s! +%d PTS (%d HP left)" % [
			str(pl["name"]), ship_title, pts, hp_left
		], 2.6)

	_refresh_hud_and_bridge()


func _on_ball_bounced(_pos: Vector3, surface: int, carry_m: float) -> void:
	if course.mode in ["voxel_demolition", "dartboard", "car_grid", "naval_fleet"]:
		return
	if surface == CourseDataScript.Surface.WATER:
		hud.show_toast("SPLASH! Water Hazard", 2.2)
	elif carry_m > 30.0 and course.mode == "stroke_play":
		hud.show_toast("Carry: %d yds (%s)" % [
			roundi(carry_m * CourseDataScript.YARDS_PER_METER),
			course.get_surface_name(surface),
		], 1.8)


func _on_shot_finished(result: Dictionary) -> void:
	hud.update_shot_telemetry(result)

	match course.mode:
		"naval_fleet":
			_handle_naval_shot_end(result)
		"car_grid":
			_handle_car_grid_shot_end(result)
		"dartboard":
			_handle_dartboard_shot_end(result)
		"target_range":
			_handle_target_range_shot_end(result)
		"voxel_demolition":
			_handle_voxel_demolition_shot_end(result)
		"closest_to_pin":
			_handle_ctp_shot_end(result)
		"long_drive":
			_handle_long_drive_shot_end(result)
		_:
			_handle_stroke_play_shot_end(result)


func _handle_stroke_play_shot_end(result: Dictionary) -> void:
	if bool(result.get("holed", false)):
		hole_completed = true
		hole_scores[current_hole_idx] = current_stroke
		var par := int(course.active_hole.get("par", 4))
		var score_term := _golf_score_term(current_stroke, par)
		hud.show_toast("IN THE CUP!  %s (%d)" % [score_term, current_stroke], 3.5)
		hud.set_shots_locked(true)
		_refresh_hud_and_bridge()
		await get_tree().create_timer(1.8).timeout
		if hole_completed and course.mode == "stroke_play":
			hud.show_scorecard(course.course_name, course.holes, hole_scores, current_hole_idx, true, _is_round_complete(), arcade_ring_points, course.get_active_tee_id(), course.get_active_tee_name())
		return

	if bool(result.get("hit_water", false)):
		current_stroke += 2
		ball.place_at(last_shot_start_pos)
		tracer.clear_trace()
		hud.show_toast("Water Hazard (+1 Penalty) — Playing Stroke %d" % current_stroke, 2.8)
	elif bool(result.get("hit_oob", false)):
		current_stroke += 2
		ball.place_at(last_shot_start_pos)
		tracer.clear_trace()
		hud.show_toast("Out of Bounds (+1 Penalty) — Re-hitting Stroke %d" % current_stroke, 2.8)
	else:
		current_stroke += 1

	_aim_toward(course.get_pin_position_3d())
	_auto_select_club()

	var lie_surf := course.get_surface_at(ball.global_position.x, ball.global_position.z)
	if lie_surf == CourseDataScript.Surface.GREEN:
		green_grid_enabled = true
		course_builder.set_green_grid_visible(true)
		hud.set_grid_button_state(true)

	hud.set_shots_locked(false)
	cam.mode = GolfCameraScript.Mode.ADDRESS
	cam.reset_orbit()
	_refresh_aim_and_camera(false)
	_refresh_hud_and_bridge()


func _handle_target_range_shot_end(result: Dictionary) -> void:
	var end_pos: Vector3 = result.get("end_pos", Vector3.ZERO)
	var eval := course.evaluate_target_hit(end_pos)
	var earned := shot_ring_points

	if bool(eval.get("hit", false)):
		target_streak += 1
		target_hits += 1
		var streak_mult := mini(target_streak, 4)
		var pad_pts := int(eval.get("points", 0)) * streak_mult
		earned += pad_pts
		target_score += earned
		target_best_shot_pts = maxi(target_best_shot_pts, earned)
		var msg := "%s (%s)  +%d PTS!%s" % [
			str(eval.get("ring_name", "HIT")),
			str(eval.get("target_label", "")),
			earned,
			("  (%dx STREAK!)" % streak_mult) if streak_mult > 1 else "",
		]
		target_shot_log.append("Shot %d: %s" % [current_stroke, msg])
		hud.show_toast(msg, 2.8)
	else:
		target_streak = 0
		if earned > 0:
			target_score += earned
			target_shot_log.append("Shot %d: Sky Ring Only (+%d pts)" % [current_stroke, earned])
			hud.show_toast("Missed target pad, Sky Ring +%d pts" % earned, 2.4)
		else:
			target_shot_log.append("Shot %d: Miss (%.1f yds)" % [current_stroke, float(result.get("total_yd", 0.0))])
			hud.show_toast("Missed target (%.1f yds) — Streak reset" % float(result.get("total_yd", 0.0)), 2.2)

	if current_stroke >= course.shots_per_round:
		hole_completed = true
		hud.set_shots_locked(true)
		_refresh_hud_and_bridge()
		await get_tree().create_timer(1.6).timeout
		if hole_completed and course.mode == "target_range":
			_show_target_range_summary(true)
		return

	current_stroke += 1
	await get_tree().create_timer(1.2).timeout
	if course.mode != "target_range":
		return
	ball.place_at(course.get_tee_position_3d())
	hud.set_shots_locked(false)
	cam.mode = GolfCameraScript.Mode.ADDRESS
	_refresh_aim_and_camera(false)
	_refresh_hud_and_bridge()


func _handle_voxel_demolition_shot_end(_result: Dictionary) -> void:
	var vb := course_builder.active_voxel_building
	# Let active gravity collapses / toppling chunks play out smoothly!
	var wait_s := 0.0
	while vb != null and vb.is_collapsing() and wait_s < 3.6:
		await get_tree().create_timer(0.25).timeout
		wait_s += 0.25
		if course.mode != "voxel_demolition":
			return

	var destroyed := demo_building_destroyed_flag or (vb != null and vb.is_destroyed)
	if destroyed:
		hole_completed = true
		hud.set_shots_locked(true)
		_refresh_hud_and_bridge()
		await get_tree().create_timer(2.4).timeout
		if hole_completed and course.mode == "voxel_demolition":
			_show_demolition_summary(true)
		return

	current_stroke = demo_shots_taken + 1
	await get_tree().create_timer(1.4).timeout
	if course.mode != "voxel_demolition" or hole_completed:
		return
	ball.place_at(course.get_tee_position_3d())
	hud.set_shots_locked(false)
	cam.mode = GolfCameraScript.Mode.ADDRESS
	_refresh_aim_and_camera(false)
	_refresh_hud_and_bridge()


func _handle_ctp_shot_end(result: Dictionary) -> void:
	var pin := course.get_pin_position_3d()
	var end_pos: Vector3 = result.get("end_pos", Vector3.ZERO)
	var hit_water := bool(result.get("hit_water", false))
	var hit_oob := bool(result.get("hit_oob", false))
	var dist_ft := Vector2(end_pos.x - pin.x, end_pos.z - pin.z).length() * 3.28084
	var pts := 0
	var line := ""

	if bool(result.get("holed", false)):
		dist_ft = 0.0
		pts = 500
		line = "Hole %d (%s): HOLE IN ONE! (+500 pts)" % [current_hole_idx + 1, str(course.active_hole.get("name", ""))]
		hud.show_toast("HOLE IN ONE!!  +500 PTS!", 3.2)
	elif hit_water or hit_oob:
		pts = 0
		line = "Hole %d (%s): Hazard (0 pts)" % [current_hole_idx + 1, str(course.active_hole.get("name", ""))]
		hud.show_toast("Hazard — 0 pts", 2.2)
	else:
		ctp_best_ft = minf(ctp_best_ft, dist_ft)
		pts = maxi(0, int(round(250.0 - dist_ft * 3.5)))
		line = "Hole %d (%s): %.1f ft from pin (+%d pts)" % [current_hole_idx + 1, str(course.active_hole.get("name", "")), dist_ft, pts]
		hud.show_toast("%.1f FT FROM PIN!  +%d PTS" % [dist_ft, pts], 2.6)

	ctp_total_points += pts
	ctp_results.append(line)
	hole_completed = true
	hud.set_shots_locked(true)
	_refresh_hud_and_bridge()

	await get_tree().create_timer(1.8).timeout
	if course.mode != "closest_to_pin":
		return
	if current_hole_idx + 1 < course.get_hole_count():
		_load_hole(current_hole_idx + 1)
	else:
		_show_ctp_summary(true)


func _handle_long_drive_shot_end(result: Dictionary) -> void:
	var end_pos: Vector3 = result.get("end_pos", Vector3.ZERO)
	var total_yd := float(result.get("total_yd", 0.0))
	var carry_yd := float(result.get("carry_yd", 0.0))
	var in_grid := (absf(end_pos.x) <= course.long_drive_grid_half_width_m) and not bool(result.get("hit_oob", false))

	if in_grid:
		ld_in_grid_count += 1
		if total_yd > ld_best_yd:
			ld_best_yd = total_yd
		ld_results.append("Drive %d: %.1f yds IN GRID (Carry %.1f yds)" % [current_stroke, total_yd, carry_yd])
		hud.show_toast("IN THE GRID!  %.1f YARDS!" % total_yd, 2.8)
	else:
		ld_results.append("Drive %d: %.1f yds OUT OF GRID" % [current_stroke, total_yd])
		hud.show_toast("OUT OF GRID (%.1f yds)" % total_yd, 2.4)

	if current_stroke >= course.shots_per_round:
		hole_completed = true
		hud.set_shots_locked(true)
		_refresh_hud_and_bridge()
		await get_tree().create_timer(1.6).timeout
		if hole_completed and course.mode == "long_drive":
			_show_long_drive_summary(true)
		return

	current_stroke += 1
	await get_tree().create_timer(1.2).timeout
	if course.mode != "long_drive":
		return
	ball.place_at(course.get_tee_position_3d())
	hud.set_shots_locked(false)
	cam.mode = GolfCameraScript.Mode.ADDRESS
	_refresh_aim_and_camera(false)
	_refresh_hud_and_bridge()


func _reset_darts_match() -> void:
	dart_players.clear()
	for i in range(dart_player_count):
		dart_players.append({
			"name": "Player %d" % (i + 1),
			"color": DART_PLAYER_COLORS[i % DART_PLAYER_COLORS.size()],
			"score": 0,
			"darts_thrown": 0,
			"best_dart": 0,
			"best_label": "--",
		})
	dart_active_player_idx = 0
	dart_shot_in_turn = 1
	dart_turn_points = 0
	dart_last_hit_info = {}
	dart_winner_idx = -1
	if course_builder.active_dartboard != null:
		course_builder.active_dartboard.clear_markers()


func _on_dart_players_changed(player_count: int) -> void:
	if course.mode == "dartboard":
		dart_player_count = clampi(player_count, 1, 4)
		_load_hole(current_hole_idx)
	elif course.mode == "car_grid":
		car_player_count = clampi(player_count, 1, 4)
		_load_hole(current_hole_idx)
	elif course.mode == "naval_fleet":
		naval_player_count = clampi(player_count, 1, 4)
		_load_hole(current_hole_idx)


func _on_dart_turn_mode_toggled() -> void:
	if course.mode == "dartboard":
		dart_darts_per_turn = 1 if dart_darts_per_turn == 3 else 3
		dart_shot_in_turn = mini(dart_shot_in_turn, dart_darts_per_turn)
		_refresh_hud_and_bridge()
		hud.show_toast("Turn mode: %d %s per turn" % [dart_darts_per_turn, "Dart" if dart_darts_per_turn == 1 else "Darts"], 2.0)
	elif course.mode == "car_grid":
		car_shots_per_turn = 3 if car_shots_per_turn == 1 else 1
		car_shot_in_turn = mini(car_shot_in_turn, car_shots_per_turn)
		_refresh_hud_and_bridge()
		hud.show_toast("Turn mode: %d %s per turn" % [car_shots_per_turn, "Shot" if car_shots_per_turn == 1 else "Shots"], 2.0)
	elif course.mode == "naval_fleet":
		naval_shots_per_turn = 3 if naval_shots_per_turn == 1 else 1
		naval_shot_in_turn = mini(naval_shot_in_turn, naval_shots_per_turn)
		_refresh_hud_and_bridge()
		hud.show_toast("Turn mode: %d %s per turn" % [naval_shots_per_turn, "Shot" if naval_shots_per_turn == 1 else "Shots"], 2.0)


func _on_score_limit_cycled() -> void:
	if course.mode == "car_grid":
		car_score_limit_idx = (car_score_limit_idx + 1) % CAR_SCORE_LIMITS.size()
		var new_limit: int = CAR_SCORE_LIMITS[car_score_limit_idx]
		hud.show_toast("Score Limit set to %d PTS — New Match!" % new_limit, 2.2)
		_load_hole(current_hole_idx)
	elif course.mode == "naval_fleet":
		naval_score_limit_idx = (naval_score_limit_idx + 1) % NAVAL_SCORE_LIMITS.size()
		var n_limit: int = NAVAL_SCORE_LIMITS[naval_score_limit_idx]
		hud.show_toast("Naval Goal set to %d PTS — New Match!" % n_limit, 2.2)
		_load_hole(current_hole_idx)


func _reset_naval_match() -> void:
	naval_players.clear()
	for i in range(naval_player_count):
		naval_players.append({
			"name": "Player %d" % (i + 1),
			"color": DART_PLAYER_COLORS[i % DART_PLAYER_COLORS.size()],
			"score": 0,
			"shots_taken": 0,
			"hits": 0,
			"ships_sunk": 0,
		})
	naval_active_player_idx = 0
	naval_shot_in_turn = 1
	naval_turn_points = 0
	naval_last_hit_info = {}
	naval_winner_idx = -1


func _connect_naval_fleet_signals() -> void:
	var nf := course_builder.active_naval_fleet
	if nf == null:
		return
	if not nf.fleet_changed.is_connected(_on_naval_fleet_changed):
		nf.fleet_changed.connect(_on_naval_fleet_changed)
	if not nf.fleet_wave_cleared.is_connected(_on_naval_wave_cleared):
		nf.fleet_wave_cleared.connect(_on_naval_wave_cleared)
	hud.minimap.set_naval_fleet_snapshot(nf.get_fleet_snapshot())


func _on_naval_fleet_changed() -> void:
	if course_builder.active_naval_fleet != null:
		hud.minimap.set_naval_fleet_snapshot(course_builder.active_naval_fleet.get_fleet_snapshot())


func _on_naval_wave_cleared(new_wave: int) -> void:
	if course.mode == "naval_fleet":
		hud.show_toast("FLEET WIPED OUT!  WAVE %d REINFORCEMENTS DEPLOYED!" % new_wave, 3.2)
		_refresh_hud_and_bridge()


func _handle_naval_shot_end(_result: Dictionary) -> void:
	if naval_players.is_empty():
		return
	var pl: Dictionary = naval_players[naval_active_player_idx]
	pl["shots_taken"] = int(pl["shots_taken"]) + 1

	if naval_last_hit_info.is_empty():
		hud.show_toast("%s: SPLASH! Missed the fleet (0 pts)" % str(pl["name"]), 2.2)

	# Let any sinking ship capsizing animation play out cleanly!
	var nf := course_builder.active_naval_fleet
	var wait_s: float = 0.0
	while nf != null and nf.is_busy() and wait_s < 4.5:
		await get_tree().create_timer(0.2).timeout
		wait_s += 0.2
		if course.mode != "naval_fleet":
			return

	if naval_winner_idx >= 0:
		hole_completed = true
		hud.set_shots_locked(true)
		_refresh_hud_and_bridge()
		await get_tree().create_timer(1.6).timeout
		if hole_completed and course.mode == "naval_fleet":
			_show_naval_summary(true)
		return

	await get_tree().create_timer(0.9).timeout
	if course.mode != "naval_fleet" or hole_completed:
		return

	var goal_pts: int = NAVAL_SCORE_LIMITS[naval_score_limit_idx]
	if naval_shot_in_turn < naval_shots_per_turn:
		naval_shot_in_turn += 1
	else:
		var prev_name: String = str(pl["name"])
		var prev_turn_pts: int = naval_turn_points
		naval_active_player_idx = (naval_active_player_idx + 1) % naval_player_count
		naval_shot_in_turn = 1
		naval_turn_points = 0
		var nxt_pl: Dictionary = naval_players[naval_active_player_idx]
		if naval_player_count > 1:
			hud.show_toast("%s +%d PTS  •  UP NEXT: %s!" % [prev_name, prev_turn_pts, str(nxt_pl["name"]).to_upper()], 2.6)
		else:
			hud.show_toast("Fire again — Race to %d PTS!" % goal_pts, 1.8)

	ball.place_at(course.get_tee_position_3d())
	hud.set_shots_locked(false)
	cam.mode = GolfCameraScript.Mode.ADDRESS
	_refresh_aim_and_camera(false)
	_refresh_hud_and_bridge()


func _show_naval_summary(is_final: bool) -> void:
	var goal_pts: int = NAVAL_SCORE_LIMITS[naval_score_limit_idx]
	var ranked: Array = naval_players.duplicate()
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["score"]) > int(b["score"]))

	var rows: Array = []
	for i in range(ranked.size()):
		var pl: Dictionary = ranked[i]
		rows.append("#%d  %s — %d / %d PTS  (Sunk: %d | Hits: %d / %d)" % [
			i + 1,
			str(pl["name"]),
			int(pl["score"]),
			goal_pts,
			int(pl["ships_sunk"]),
			int(pl["hits"]),
			int(pl["shots_taken"]),
		])

	var summary := "First Admiral to %d points wins! Sink damaged ships for huge Sink Bonuses." % goal_pts
	if is_final and naval_winner_idx >= 0 and naval_winner_idx < naval_players.size():
		var w: Dictionary = naval_players[naval_winner_idx]
		summary = "ADMIRAL VICTORY: %s with %d POINTS (%d ships sunk)!" % [
			str(w["name"]).to_upper(), int(w["score"]), int(w["ships_sunk"])
		]

	var has_next := is_final and (current_hole_idx + 1 < course.get_hole_count())
	hud.show_game_summary("Naval Strike — Race to %d" % goal_pts, rows, summary, has_next, "Next Harbor", "Rematch", not is_final)


func _reset_car_grid_match() -> void:
	car_players.clear()
	for i in range(car_player_count):
		car_players.append({
			"name": "Player %d" % (i + 1),
			"color": DART_PLAYER_COLORS[i % DART_PLAYER_COLORS.size()],
			"score": 0,
			"shots_taken": 0,
			"cars_smashed": 0,
			"best_chain": 0,
			"best_chain_pts": 0,
		})
	car_active_player_idx = 0
	car_shot_in_turn = 1
	car_turn_points = 0
	car_last_hit_info = {}
	car_winner_idx = -1


func _connect_car_grid_signals() -> void:
	var cg := course_builder.active_car_grid
	if cg == null:
		return
	if not cg.grid_changed.is_connected(_on_car_grid_changed):
		cg.grid_changed.connect(_on_car_grid_changed)
	if not cg.refill_started.is_connected(_on_car_grid_refill_started):
		cg.refill_started.connect(_on_car_grid_refill_started)
	hud.minimap.set_car_grid_snapshot(cg.get_grid_snapshot())


func _on_car_grid_changed() -> void:
	if course_builder.active_car_grid != null:
		hud.minimap.set_car_grid_snapshot(course_builder.active_car_grid.get_grid_snapshot())


func _on_car_grid_refill_started(garage_focus: Vector3) -> void:
	if course.mode != "car_grid":
		return
	# Smoothly frame the lot & giant back garage door opening as new cars roll out!
	cam.focus_on_impact(garage_focus, 0.06, Vector3(0.0, 21.0, 48.0))
	hud.show_toast("GARAGE DOOR OPENING — Refilling cars!", 2.0)


func _handle_car_grid_shot_end(_result: Dictionary) -> void:
	if car_players.is_empty():
		return
	var pl: Dictionary = car_players[car_active_player_idx]
	pl["shots_taken"] = int(pl["shots_taken"]) + 1

	if car_last_hit_info.is_empty():
		hud.show_toast("%s: MISSED THE CAR LOT (0 pts)" % str(pl["name"]), 2.2)

	# Wait for the slower chain explosion waves + 2-second pause + GARAGE door refill animation to finish!
	var cg := course_builder.active_car_grid
	var wait_s: float = 0.0
	while cg != null and cg.is_busy() and wait_s < 24.0:
		await get_tree().create_timer(0.18).timeout
		wait_s += 0.18
		if course.mode != "car_grid":
			return

	if car_winner_idx >= 0:
		hole_completed = true
		hud.set_shots_locked(true)
		_refresh_hud_and_bridge()
		await get_tree().create_timer(1.6).timeout
		if hole_completed and course.mode == "car_grid":
			_show_car_grid_summary(true)
		return

	await get_tree().create_timer(0.75).timeout
	if course.mode != "car_grid" or hole_completed:
		return

	var goal_pts: int = CAR_SCORE_LIMITS[car_score_limit_idx]
	if car_shot_in_turn < car_shots_per_turn:
		car_shot_in_turn += 1
	else:
		var prev_name: String = str(pl["name"])
		var prev_turn_pts: int = car_turn_points
		car_active_player_idx = (car_active_player_idx + 1) % car_player_count
		car_shot_in_turn = 1
		car_turn_points = 0
		var nxt_pl: Dictionary = car_players[car_active_player_idx]
		if car_player_count > 1:
			hud.show_toast("%s +%d PTS  •  UP NEXT: %s!" % [prev_name, prev_turn_pts, str(nxt_pl["name"]).to_upper()], 2.6)
		else:
			hud.show_toast("Lot Refilled! Keep chaining to %d PTS!" % goal_pts, 2.0)

	ball.place_at(course.get_tee_position_3d())
	hud.set_shots_locked(false)
	cam.mode = GolfCameraScript.Mode.ADDRESS
	_refresh_aim_and_camera(false)
	_refresh_hud_and_bridge()


func _show_car_grid_summary(is_final: bool) -> void:
	var goal_pts: int = CAR_SCORE_LIMITS[car_score_limit_idx]
	var ranked: Array = car_players.duplicate()
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["score"]) > int(b["score"]))

	var rows: Array = []
	for i in range(ranked.size()):
		var pl: Dictionary = ranked[i]
		rows.append("#%d  %s — %d / %d PTS  (Cars: %d | Best Chain: %dx | Shots: %d)" % [
			i + 1,
			str(pl["name"]),
			int(pl["score"]),
			goal_pts,
			int(pl["cars_smashed"]),
			int(pl["best_chain"]),
			int(pl["shots_taken"]),
		])

	var summary := "First player to %d points wins! Hit matching car colors for mega chains." % goal_pts
	if is_final and car_winner_idx >= 0 and car_winner_idx < car_players.size():
		var w: Dictionary = car_players[car_winner_idx]
		summary = "WINNER: %s with %d POINTS (%d cars smashed, best %dx chain)!" % [
			str(w["name"]).to_upper(), int(w["score"]), int(w["cars_smashed"]), int(w["best_chain"])
		]

	var has_next := is_final and (current_hole_idx + 1 < course.get_hole_count())
	hud.show_game_summary("Car Smash — Race to %d" % goal_pts, rows, summary, has_next, "Next Auto Lot", "Rematch", not is_final)


func _handle_dartboard_shot_end(_result: Dictionary) -> void:
	if dart_players.is_empty():
		return
	var pl: Dictionary = dart_players[dart_active_player_idx]
	pl["darts_thrown"] = int(pl["darts_thrown"]) + 1

	if dart_last_hit_info.is_empty():
		hud.show_toast("%s: MISSED BOARD (0 pts)" % str(pl["name"]), 2.0)

	if dart_winner_idx >= 0:
		hole_completed = true
		hud.set_shots_locked(true)
		_refresh_hud_and_bridge()
		await get_tree().create_timer(2.0).timeout
		if hole_completed and course.mode == "dartboard":
			_show_darts_summary(true)
		return

	await get_tree().create_timer(1.4).timeout
	if course.mode != "dartboard" or hole_completed:
		return

	# Advance dart within turn or rotate to next player!
	if dart_shot_in_turn < dart_darts_per_turn:
		dart_shot_in_turn += 1
	else:
		var prev_name: String = str(pl["name"])
		var prev_turn_pts: int = dart_turn_points
		dart_active_player_idx = (dart_active_player_idx + 1) % dart_player_count
		dart_shot_in_turn = 1
		dart_turn_points = 0
		if course_builder.active_dartboard != null:
			course_builder.active_dartboard.clear_markers()
		var nxt_pl: Dictionary = dart_players[dart_active_player_idx]
		if dart_player_count > 1:
			hud.show_toast("%s scored +%d  •  UP NEXT: %s!" % [prev_name, prev_turn_pts, str(nxt_pl["name"]).to_upper()], 2.8)
		else:
			hud.show_toast("New Turn (+%d last turn) — Keep going to %d!" % [prev_turn_pts, course.target_score], 2.2)

	ball.place_at(course.get_tee_position_3d())
	hud.set_shots_locked(false)
	cam.mode = GolfCameraScript.Mode.ADDRESS
	_refresh_aim_and_camera(false)
	_refresh_hud_and_bridge()


func _show_darts_summary(is_final: bool) -> void:
	# Sort standings by highest score first
	var ranked: Array = dart_players.duplicate()
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["score"]) > int(b["score"]))

	var rows: Array = []
	for i in range(ranked.size()):
		var pl: Dictionary = ranked[i]
		rows.append("#%d  %s — %d / %d PTS  (Darts: %d | Best: %s)" % [
			i + 1,
			str(pl["name"]),
			int(pl["score"]),
			course.target_score,
			int(pl["darts_thrown"]),
			str(pl["best_label"]),
		])

	var summary := "First to %d points wins!" % course.target_score
	if is_final and dart_winner_idx >= 0 and dart_winner_idx < dart_players.size():
		var w: Dictionary = dart_players[dart_winner_idx]
		summary = "WINNER: %s with %d POINTS in %d darts!" % [str(w["name"]).to_upper(), int(w["score"]), int(w["darts_thrown"])]

	var has_next := is_final and (current_hole_idx + 1 < course.get_hole_count())
	hud.show_game_summary("Golf Darts — Race to %d" % course.target_score, rows, summary, has_next, "Next Distance", "Rematch", not is_final)


func _show_target_range_summary(is_final: bool) -> void:
	var rows := target_shot_log.duplicate()
	if rows.is_empty():
		rows.append("No shots taken yet — swing away at the bullseye pads!")
	var summary := "Total Score: %d PTS  |  Hits: %d / %d  |  Best Shot: %d PTS" % [
		target_score, target_hits, course.shots_per_round, target_best_shot_pts
	]
	hud.show_game_summary("Target Shooting — Results", rows, summary, false, "", "Play 10 Shots Again", not is_final)


func _show_demolition_summary(is_final: bool) -> void:
	var vb := course_builder.active_voxel_building
	var h_name := str(course.active_hole.get("name", "Voxel Building"))
	var tot_voxels := vb.initial_block_count if vb != null else 0
	var rem_voxels := vb.remaining_block_count if vb != null else 0
	var integrity := vb.get_integrity_pct() if vb != null else 0.0
	var rows := [
		"Target Structure: %s" % h_name,
		"Shots Taken: %d" % demo_shots_taken,
		"Voxels Blasted Directly: %d  |  Collapsed: %d" % [demo_blocks_blasted_total, demo_blocks_collapsed_total],
		"Building Status: %s" % ("COMPLETELY DESTROYED!" if is_final else ("%.0f%% Integrity (%d / %d left)" % [integrity, rem_voxels, tot_voxels])),
	]
	var score := maxi(100, 1500 - (demo_shots_taken - 1) * 180 + demo_blocks_collapsed_total * 5) if is_final else 0
	var summary := ("GAME OVER — BUILDING DESTROYED IN %d SHOTS! (Score: %d)" % [demo_shots_taken, score]) if is_final else "Destroy the building to finish the game!"
	var has_next := is_final and (current_hole_idx + 1 < course.get_hole_count())
	hud.show_game_summary("Voxel Demolition", rows, summary, has_next, "Next Building", "Rebuild Building", not is_final)


func _show_ctp_summary(is_final: bool) -> void:
	var rows := ctp_results.duplicate()
	if rows.is_empty():
		rows.append("Hit your approach toward the pin!")
	var best_str := ("%.1f ft" % ctp_best_ft) if ctp_best_ft < 9000.0 else "--"
	var summary := "Total Score: %d PTS  |  Closest Shot: %s" % [ctp_total_points, best_str]
	hud.show_game_summary("Closest to the Pin — Shootout", rows, summary, false, "", "Play 5 Pins Again", not is_final)


func _show_long_drive_summary(is_final: bool) -> void:
	var rows := ld_results.duplicate()
	if rows.is_empty():
		rows.append("Swing for the fences inside the 55-yd corridor!")
	var summary := "Longest In-Grid Drive: %.1f YDS  |  In Grid: %d / %d" % [ld_best_yd, ld_in_grid_count, course.shots_per_round]
	hud.show_game_summary("Long Drive Championship", rows, summary, false, "", "Hit 5 Drives Again", not is_final)


func _on_mulligan_requested() -> void:
	if hole_completed or course.mode != "stroke_play":
		hud.show_toast("Mulligan is available in 3-Hole Course Play", 1.8)
		return
	tracer.clear_trace()
	ball.place_at(last_shot_start_pos)
	current_stroke = maxi(1, current_stroke - 1) if ball.state == BallPhysicsScript.State.AT_REST else current_stroke
	_aim_toward(course.get_aim_target_3d() if current_stroke == 1 else course.get_pin_position_3d())
	_auto_select_club()
	hud.set_shots_locked(false)
	cam.mode = GolfCameraScript.Mode.ADDRESS
	cam.reset_orbit()
	_refresh_aim_and_camera(false)
	_refresh_hud_and_bridge()
	hud.show_toast("Mulligan — Ball reset", 1.8)


func _change_club(delta: int) -> void:
	if ball.state != BallPhysicsScript.State.AT_REST or hole_completed:
		return
	current_club_idx = clampi(current_club_idx + delta, 0, ShotModelScript.CLUBS.size() - 1)
	_refresh_aim_and_camera(false)
	_refresh_hud_and_bridge()


func _reset_aim() -> void:
	aim_offset_deg = 0.0
	cam.reset_orbit()
	_refresh_aim_and_camera(false)
	_refresh_hud_and_bridge()


func _toggle_green_grid() -> void:
	green_grid_enabled = not green_grid_enabled
	course_builder.set_green_grid_visible(green_grid_enabled)
	hud.set_grid_button_state(green_grid_enabled)


func _toggle_flyover() -> void:
	var is_fly := cam.toggle_flyover()
	hud.set_flyover_button_state(is_fly)


func _toggle_scorecard() -> void:
	if hud.is_scorecard_visible():
		hud.hide_scorecard()
		return
	match course.mode:
		"naval_fleet": _show_naval_summary(hole_completed)
		"car_grid": _show_car_grid_summary(hole_completed)
		"dartboard": _show_darts_summary(hole_completed)
		"target_range": _show_target_range_summary(hole_completed)
		"voxel_demolition": _show_demolition_summary(hole_completed)
		"closest_to_pin": _show_ctp_summary(hole_completed)
		"long_drive": _show_long_drive_summary(hole_completed)
		_: hud.show_scorecard(course.course_name, course.holes, hole_scores, current_hole_idx, hole_completed, _is_round_complete(), arcade_ring_points, course.get_active_tee_id(), course.get_active_tee_name())


func _cycle_lighting() -> void:
	lighting_idx = (lighting_idx + 1) % LIGHTING_PRESETS.size()
	var preset: String = LIGHTING_PRESETS[lighting_idx]
	course_builder.apply_environment_preset(world_env, sun_light, preset, course.theme)
	hud.set_lighting_button_label(preset)


func _cycle_theme() -> void:
	var idx := THEME_CYCLE.find(course.theme)
	course.theme = THEME_CYCLE[(idx + 1) % THEME_CYCLE.size()]
	hud.set_theme_button_label(course.theme)
	course.select_hole(current_hole_idx)
	course_builder.build_hole(course)
	if course.mode == "voxel_demolition" and course_builder.active_voxel_building != null:
		course_builder.active_voxel_building.building_destroyed.connect(_on_voxel_building_destroyed)
	course_builder.apply_environment_preset(world_env, sun_light, LIGHTING_PRESETS[lighting_idx], course.theme)
	hud.minimap.rebuild_for_hole(course)
	if course.mode == "car_grid":
		_connect_car_grid_signals()
	elif course.mode == "naval_fleet":
		_connect_naval_fleet_signals()
	# Keep ball seated cleanly on new terrain height
	var bx := ball.global_position.x
	var bz := ball.global_position.z
	if ball.state == BallPhysicsScript.State.AT_REST:
		ball.place_at(Vector3(bx, course.get_height_at(bx, bz), bz))
	_refresh_aim_and_camera(false)
	_refresh_hud_and_bridge()
	hud.show_toast("Course Style switched to %s!" % course.theme.capitalize(), 2.0)


func _cycle_tee() -> void:
	if not course.has_tee_sets() or ball.state != BallPhysicsScript.State.AT_REST:
		return
	course.cycle_tee_set()
	hud.set_tee_button_state(true, course.get_active_tee_name(), course.get_total_yardage(), course.get_active_tee_color())
	_load_hole(current_hole_idx)
	hud.show_toast("Tees switched to %s (%d yds total)" % [course.get_active_tee_name().to_upper(), course.get_total_yardage()], 2.4)


func _advance_next_hole() -> void:
	if current_hole_idx + 1 < course.get_hole_count():
		_load_hole(current_hole_idx + 1)


func _restart_round() -> void:
	if course.mode in ["voxel_demolition", "dartboard", "car_grid", "naval_fleet"]:
		_load_hole(current_hole_idx)
		return
	_reset_all_round_stats()
	_load_hole(0)


func _on_bridge_status_changed(status_text: String) -> void:
	if hud != null:
		hud.update_bridge_status(status_text)


func _aim_toward(target_3d: Vector3) -> void:
	var dx := target_3d.x - ball.global_position.x
	var dz := target_3d.z - ball.global_position.z
	base_aim_yaw_rad = atan2(dx, -dz)
	aim_offset_deg = 0.0


func _get_total_aim_yaw() -> float:
	return base_aim_yaw_rad + deg_to_rad(aim_offset_deg)


func _get_selected_carry_m() -> float:
	var club: Dictionary = ShotModelScript.CLUBS[current_club_idx]
	if str(club["id"]) == "PT":
		var pin := course.get_pin_position_3d()
		return clampf(Vector2(ball.global_position.x - pin.x, ball.global_position.z - pin.z).length(), 1.5, 30.0)
	return float(club["carry_yd"]) * CourseDataScript.METERS_PER_YARD


func _auto_select_club() -> void:
	if course.mode == "long_drive":
		current_club_idx = ShotModelScript.get_club_index("DR")
		return
	if course.mode == "target_range":
		current_club_idx = ShotModelScript.get_club_index("8I")
		return
	if course.mode in ["voxel_demolition", "dartboard"]:
		var dist_yd := Vector2(ball.global_position.x - course.aim_target_2d.x, ball.global_position.z - course.aim_target_2d.y).length() * CourseDataScript.YARDS_PER_METER
		current_club_idx = ShotModelScript.recommend_club_index(dist_yd + 14.0, CourseDataScript.Surface.TEE)
		return
	if course.mode in ["car_grid", "naval_fleet"]:
		var dist_yd := Vector2(ball.global_position.x - course.aim_target_2d.x, ball.global_position.z - course.aim_target_2d.y).length() * CourseDataScript.YARDS_PER_METER
		current_club_idx = ShotModelScript.recommend_club_index(dist_yd, CourseDataScript.Surface.TEE)
		return

	var pin := course.get_pin_position_3d()
	var dist_m := Vector2(ball.global_position.x - pin.x, ball.global_position.z - pin.z).length()
	var dist_yd := dist_m * CourseDataScript.YARDS_PER_METER
	var lie_surf := course.get_surface_at(ball.global_position.x, ball.global_position.z)
	current_club_idx = ShotModelScript.recommend_club_index(dist_yd, lie_surf)


func _refresh_aim_and_camera(snap: bool) -> void:
	var aim_yaw := _get_total_aim_yaw()
	var club: Dictionary = ShotModelScript.CLUBS[current_club_idx]
	var is_putt := (str(club["id"]) == "PT")
	var carry_m := _get_selected_carry_m()

	cam.set_address_target(ball.global_position, aim_yaw, is_putt, snap)
	var show_aim := (ball.state == BallPhysicsScript.State.AT_REST) and not hole_completed
	course_builder.update_aim_guide(course, ball.global_position, aim_yaw, carry_m, show_aim)
	if course.uses_cup_and_pin():
		course_builder.update_flag_visibility(
			ball.global_position,
			course.get_pin_position_3d(),
			course.get_surface_at(ball.global_position.x, ball.global_position.z) == CourseDataScript.Surface.GREEN
		)
	hud.minimap.update_state(ball.global_position, aim_yaw, carry_m, show_aim)
	hud.update_club_hud(club, aim_offset_deg)


func _refresh_hud_and_bridge() -> void:
	var pin := course.get_pin_position_3d()
	var dist_m := Vector2(ball.global_position.x - pin.x, ball.global_position.z - pin.z).length()
	var dist_yd := dist_m * CourseDataScript.YARDS_PER_METER
	var elev_ft := (pin.y - ball.global_position.y) * 3.28084
	var lie_surf := course.get_surface_at(ball.global_position.x, ball.global_position.z)
	var lie_name := course.get_surface_name(lie_surf)
	var h := course.active_hole
	var club: Dictionary = ShotModelScript.CLUBS[current_club_idx]

	var hud_payload := {
		"course_name": course.course_name,
		"theme": course.theme,
		"distance_to_pin_yd": dist_yd,
		"elevation_delta_ft": elev_ft,
		"lie_name": lie_name,
		"wind_mph": course.wind_speed_mph,
		"wind_deg": course.wind_direction_deg,
		"show_building_integrity": false,
		"show_darts_board": false,
		"show_score_limit_btn": false,
		"turn_mode_label": "",
	}

	match course.mode:
		"naval_fleet":
			var n_goal: int = NAVAL_SCORE_LIMITS[naval_score_limit_idx]
			var nf := course_builder.active_naval_fleet
			var alive_n: int = nf.get_alive_ship_count() if nf != null else 0
			var total_n: int = nf.get_total_ship_count() if nf != null else 0
			var wave_n: int = nf.wave_number if nf != null else 1
			var cur_p_name := "Player 1"
			var cur_p_score := 0
			if not naval_players.is_empty():
				var cp: Dictionary = naval_players[naval_active_player_idx]
				cur_p_name = str(cp["name"])
				cur_p_score = int(cp["score"])
			hud_payload["headline"] = "%s  •  FIRST TO %d" % [str(h.get("name", "NAVAL STRIKE")).to_upper(), n_goal]
			hud_payload["subline"] = "WAVE %d  |  SHIPS AFLOAT: %d / %d  |  SINK FOR BIG BONUS!" % [wave_n, alive_n, total_n]
			hud_payload["status_line"] = "UP NOW: %s  (SHOT %d / %d)  •  TURN +%d" % [cur_p_name.to_upper(), naval_shot_in_turn, naval_shots_per_turn, naval_turn_points]
			hud_payload["primary_metric_text"] = "%d SHIPS" % alive_n
			hud_payload["secondary_metric_text"] = "%s: %d/%d" % [cur_p_name.to_upper(), cur_p_score, n_goal]
			hud_payload["show_darts_board"] = true
			hud_payload["show_score_limit_btn"] = true
			hud_payload["dart_players"] = naval_players
			hud_payload["dart_active_idx"] = naval_active_player_idx
			hud_payload["dart_target_score"] = n_goal
			hud_payload["darts_per_turn"] = naval_shots_per_turn
			hud_payload["turn_mode_label"] = "%d Shots/Turn" % naval_shots_per_turn if naval_shots_per_turn > 1 else "1 Shot/Turn"
		"car_grid":
			var goal_pts: int = CAR_SCORE_LIMITS[car_score_limit_idx]
			var cur_p_name := "Player 1"
			var cur_p_score := 0
			if not car_players.is_empty():
				var cp: Dictionary = car_players[car_active_player_idx]
				cur_p_name = str(cp["name"])
				cur_p_score = int(cp["score"])
			hud_payload["headline"] = "%s  •  FIRST TO %d" % [str(h.get("name", "CAR SMASH")).to_upper(), goal_pts]
			hud_payload["subline"] = "8x15 LOT (5 COLORS)  |  BOMB 3x3 • WILD • 2X GOLD POWER-UPS!"
			hud_payload["status_line"] = "UP NOW: %s  (SHOT %d / %d)  •  TURN +%d" % [cur_p_name.to_upper(), car_shot_in_turn, car_shots_per_turn, car_turn_points]
			hud_payload["primary_metric_text"] = "%d YDS" % roundi(dist_yd)
			hud_payload["secondary_metric_text"] = "%s: %d/%d" % [cur_p_name.to_upper(), cur_p_score, goal_pts]
			hud_payload["show_darts_board"] = true
			hud_payload["show_score_limit_btn"] = true
			hud_payload["dart_players"] = car_players
			hud_payload["dart_active_idx"] = car_active_player_idx
			hud_payload["dart_target_score"] = goal_pts
			hud_payload["darts_per_turn"] = car_shots_per_turn
			hud_payload["turn_mode_label"] = "%d Shots/Turn" % car_shots_per_turn if car_shots_per_turn > 1 else "1 Shot/Turn"
		"dartboard":
			var cur_p_name := "Player 1"
			var cur_p_score := 0
			if not dart_players.is_empty():
				var cp: Dictionary = dart_players[dart_active_player_idx]
				cur_p_name = str(cp["name"])
				cur_p_score = int(cp["score"])
			hud_payload["headline"] = "%s  •  FIRST TO %d" % [str(h.get("name", "GOLF DARTS")).to_upper(), course.target_score]
			hud_payload["subline"] = "TRIPLE RING = 3x  |  DOUBLE RING = 2x  |  BULLSEYE = 50"
			hud_payload["status_line"] = "UP NOW: %s  (DART %d / %d)  •  TURN +%d" % [cur_p_name.to_upper(), dart_shot_in_turn, dart_darts_per_turn, dart_turn_points]
			hud_payload["primary_metric_text"] = "%d YDS" % roundi(dist_yd)
			hud_payload["secondary_metric_text"] = "%s: %d/%d" % [cur_p_name.to_upper(), cur_p_score, course.target_score]
			hud_payload["show_darts_board"] = true
			hud_payload["dart_players"] = dart_players
			hud_payload["dart_active_idx"] = dart_active_player_idx
			hud_payload["dart_target_score"] = course.target_score
			hud_payload["darts_per_turn"] = dart_darts_per_turn
		"target_range":
			hud_payload["headline"] = "TARGET SHOOTING  •  BULLSEYE ARENA"
			hud_payload["subline"] = "6 TARGETS (55–235 YDS) + SKY RINGS"
			hud_payload["status_line"] = "SHOT %d / %d   |   STREAK: %dx" % [mini(current_stroke, course.shots_per_round), course.shots_per_round, maxi(1, target_streak)]
			hud_payload["primary_metric_text"] = "%d PTS" % target_score
			hud_payload["secondary_metric_text"] = "HITS %d/%d" % [target_hits, maxi(1, current_stroke - (0 if hole_completed else 1))]
		"voxel_demolition":
			var vb := course_builder.active_voxel_building
			var integ := vb.get_integrity_pct() if vb != null else 0.0
			var rem := vb.remaining_block_count if vb != null else 0
			var tot := vb.initial_block_count if vb != null else 1
			hud_payload["headline"] = "BUILDING %d  •  %s" % [current_hole_idx + 1, str(h.get("name", ""))]
			hud_payload["subline"] = "SMASH BASE PILLARS TO COLLAPSE THE BUILDING!"
			hud_payload["status_line"] = "SHOTS TAKEN: %d   |   VOXELS SMASHED: %d" % [demo_shots_taken, tot - rem]
			hud_payload["primary_metric_text"] = "%d YDS" % roundi(dist_yd)
			hud_payload["secondary_metric_text"] = "TARGET"
			hud_payload["show_building_integrity"] = true
			hud_payload["building_integrity_pct"] = integ
			hud_payload["building_remaining"] = rem
			hud_payload["building_total"] = tot
		"closest_to_pin":
			hud_payload["headline"] = "PIN %d / %d  •  %s" % [current_hole_idx + 1, course.get_hole_count(), str(h.get("name", ""))]
			hud_payload["subline"] = "CLOSEST TO THE PIN SHOOTOUT"
			hud_payload["status_line"] = "SCORE: %d PTS   |   BEST: %s" % [ctp_total_points, ("%.1f ft" % ctp_best_ft) if ctp_best_ft < 9000.0 else "--"]
		"long_drive":
			hud_payload["headline"] = "LONG DRIVE  •  55-YD CORRIDOR"
			hud_payload["subline"] = "KEEP DRIVES IN BOUNDS TO RECORD DISTANCE"
			hud_payload["status_line"] = "DRIVE %d / %d   |   IN GRID: %d" % [mini(current_stroke, course.shots_per_round), course.shots_per_round, ld_in_grid_count]
			hud_payload["primary_metric_text"] = "%.1f YDS" % ld_best_yd if ld_best_yd > 0.0 else "0.0 YDS"
			hud_payload["secondary_metric_text"] = "BEST DRIVE"
		_:
			var ring_txt := ("  |  RINGS +%d" % arcade_ring_points) if arcade_ring_points > 0 else ""
			var hole_yd: int = course.get_hole_yardage(current_hole_idx)
			var tee_tag: String = ("%s TEES  |  " % course.get_active_tee_name().to_upper()) if course.has_tee_sets() else ""
			var hcp_val: int = int(h.get("handicap", 0))
			var hcp_tag: String = ("  |  HCP %d" % hcp_val) if hcp_val > 0 else ("  |  STIMP %.1f" % course.stimpmeter)
			hud_payload["headline"] = "HOLE %d  •  %s" % [int(h.get("hole_number", 1)), str(h.get("name", ""))]
			hud_payload["subline"] = "%sPAR %d  |  %d YDS%s" % [tee_tag, int(h.get("par", 4)), hole_yd, hcp_tag]
			hud_payload["status_line"] = "STROKE %d   (ROUND %s)%s" % [current_stroke, _format_round_to_par(), ring_txt]

	hud.update_hole_hud(hud_payload)
	hud.update_club_hud(club, aim_offset_deg)

	var active_pl_name: String = "Player 1"
	if course.mode == "dartboard" and not dart_players.is_empty():
		active_pl_name = str(dart_players[dart_active_player_idx]["name"])
	elif course.mode == "car_grid" and not car_players.is_empty():
		active_pl_name = str(car_players[car_active_player_idx]["name"])
	elif course.mode == "naval_fleet" and not naval_players.is_empty():
		active_pl_name = str(naval_players[naval_active_player_idx]["name"])

	bridge.game_state_snapshot = {
		"course": course.course_name,
		"theme": course.theme,
		"mode": course.mode,
		"hole": int(h.get("hole_number", 1)),
		"hole_name": str(h.get("name", "")),
		"par": int(h.get("par", 4)),
		"stroke": current_stroke,
		"lie": lie_name,
		"distance_to_pin_yd": snappedf(dist_yd, 0.1),
		"elevation_delta_ft": snappedf(elev_ft, 0.1),
		"wind_mph": course.wind_speed_mph,
		"selected_club": str(club["id"]),
		"active_player": active_pl_name,
		"ready": (ball.state == BallPhysicsScript.State.AT_REST and not hole_completed and not hud.is_any_modal_visible()),
	}


func _is_round_complete() -> bool:
	for s in hole_scores:
		if int(s) <= 0:
			return false
	return true


func _format_round_to_par() -> String:
	var total_diff := 0
	for i in range(hole_scores.size()):
		if int(hole_scores[i]) > 0:
			total_diff += int(hole_scores[i]) - int(course.holes[i].get("par", 4))
	if total_diff == 0:
		return "E"
	return "%+d" % total_diff


func _golf_score_term(strokes: int, par: int) -> String:
	if strokes == 1:
		return "HOLE IN ONE!"
	var diff := strokes - par
	match diff:
		-3: return "ALBATROSS!"
		-2: return "EAGLE!"
		-1: return "BIRDIE!"
		0: return "PAR"
		1: return "BOGEY"
		2: return "DOUBLE BOGEY"
		_: return "%+d" % diff
