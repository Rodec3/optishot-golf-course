extends CanvasLayer
class_name GolfHUD

## Full multi-mode golf simulator HUD:
## - Top-left dynamic telemetry card (Hole/Par OR Target Score OR Building Integrity Bar OR Long Drive Best)
## - Top-right minimap radar + quick toolbar + Courses & Games launcher button + Live Style switcher
## - Bottom-left club bag & aim readout
## - Bottom-right OptiShot bridge monitor, shot telemetry, and manual test swing controls
## - Courses & Games Launcher Modal + Mode-Aware Scorecard / Game-Over Summary Modal

signal club_change_requested(delta: int)
signal aim_reset_requested()
signal manual_shot_requested(packet: Dictionary)
signal mulligan_requested()
signal toggle_grid_requested()
signal toggle_flyover_requested()
signal cycle_lighting_requested()
signal cycle_theme_requested()
signal cycle_tee_requested()
signal hole_jump_requested(hole_index: int)
signal next_hole_requested()
signal restart_round_requested()
signal scorecard_toggle_requested()
signal catalog_item_selected(course_path: String)
signal dart_players_changed(player_count: int)
signal dart_turn_mode_toggled()
signal score_limit_cycled()
signal home_launch_requested(config: Dictionary)
signal home_open_requested()
signal home_resume_requested()

const MinimapViewScript = preload("res://scripts/ui/minimap_view.gd")
const HomeScreenScript = preload("res://scripts/ui/home_screen.gd")

var minimap: MinimapView
var home_screen: HomeScreen
var _hud_root: Control

# Top-left HUD
var _lbl_course: Label
var _lbl_hole_title: Label
var _lbl_hole_meta: Label
var _lbl_stroke: Label
var _lbl_distance: Label
var _lbl_elevation: Label
var _lbl_lie: Label
var _lbl_wind: Label
var _integrity_box: VBoxContainer
var _integrity_label: Label
var _integrity_bar: ProgressBar
var _darts_box: VBoxContainer
var _darts_players_list: VBoxContainer
var _btn_dart_turn_mode: Button
var _btn_score_limit: Button

# Top-right toolbar
var _btn_grid: Button
var _btn_flyover: Button
var _btn_lighting: Button
var _btn_theme: Button
var _btn_tee: Button
var _hole_btn_row: HBoxContainer
var _btn_hole_indicator: Button
var _hole_nav_count: int = 1
var _hole_nav_idx: int = 0
var _hole_nav_prefix: String = "Hole"

# Bottom-left club & aim
var _lbl_club_name: Label
var _lbl_club_meta: Label
var _lbl_aim: Label

# Bottom-right OptiShot bridge + telemetry + manual swing controls
var _lbl_bridge_status: Label
var _lbl_telem_a: Label
var _lbl_telem_b: Label
var _power_slider: HSlider
var _lbl_power_val: Label
var _face_slider: HSlider
var _lbl_face_val: Label
var _path_slider: HSlider
var _lbl_path_val: Label
var _btn_hit: Button

# Center toast
var _toast_panel: PanelContainer
var _toast_label: Label
var _toast_timer: float = 0.0

# Scorecard / Mode Results modal
var _scorecard_overlay: ColorRect
var _scorecard_title: Label
var _scorecard_scroll: ScrollContainer
var _scorecard_rows_box: VBoxContainer
var _scorecard_summary: Label
var _btn_next_hole: Button
var _btn_play_again: Button
var _btn_open_menu_from_sc: Button
var _btn_close_scorecard: Button

# Courses & Games Launcher Modal
var _menu_overlay: ColorRect
var _menu_courses_box: VBoxContainer
var _menu_games_box: VBoxContainer

var _shots_locked: bool = false


func _ready() -> void:
	_build_ui()


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0 and _toast_panel != null:
			_toast_panel.visible = false


func populate_catalog(courses_list: Array, games_list: Array) -> void:
	for c in _menu_courses_box.get_children():
		c.queue_free()
	for g in _menu_games_box.get_children():
		g.queue_free()

	for item in courses_list:
		_menu_courses_box.add_child(_make_catalog_card(item))
	for item in games_list:
		_menu_games_box.add_child(_make_catalog_card(item))
	if home_screen != null:
		home_screen.setup_catalog(courses_list, games_list)


func rebuild_hole_buttons(hole_count: int, label_prefix: String = "Hole") -> void:
	for c in _hole_btn_row.get_children():
		c.queue_free()
	_btn_hole_indicator = null
	_hole_nav_count = maxi(1, hole_count)
	_hole_nav_idx = 0
	_hole_nav_prefix = label_prefix
	_hole_btn_row.visible = (hole_count > 1)
	if hole_count <= 5:
		for i in range(hole_count):
			var idx := i
			var hb := _make_button("%s %d" % [label_prefix, idx + 1], func(): emit_signal("hole_jump_requested", idx))
			hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_hole_btn_row.add_child(hb)
	else:
		var btn_prev := _make_button("<", func():
			var prev_idx: int = (_hole_nav_idx - 1 + _hole_nav_count) % _hole_nav_count
			emit_signal("hole_jump_requested", prev_idx)
		)
		_btn_hole_indicator = _make_button("%s 1 / %d" % [label_prefix, hole_count], func():
			emit_signal("scorecard_toggle_requested")
		, Color(0.16, 0.30, 0.38))
		_btn_hole_indicator.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var btn_next := _make_button(">", func():
			var next_idx: int = (_hole_nav_idx + 1) % _hole_nav_count
			emit_signal("hole_jump_requested", next_idx)
		)
		_hole_btn_row.add_child(btn_prev)
		_hole_btn_row.add_child(_btn_hole_indicator)
		_hole_btn_row.add_child(btn_next)


func update_active_hole_nav(hole_idx: int) -> void:
	_hole_nav_idx = clampi(hole_idx, 0, maxi(0, _hole_nav_count - 1))
	if _btn_hole_indicator != null and is_instance_valid(_btn_hole_indicator):
		_btn_hole_indicator.text = "%s %d / %d" % [_hole_nav_prefix, _hole_nav_idx + 1, _hole_nav_count]


func update_hole_hud(data: Dictionary) -> void:
	var theme_str := str(data.get("theme", "realistic")).to_upper()
	_lbl_course.text = "%s  [%s]" % [str(data.get("course_name", "Pinecrest Links")).to_upper(), theme_str]
	_lbl_hole_title.text = str(data.get("headline", "HOLE 1"))
	_lbl_hole_meta.text = str(data.get("subline", "PAR 4 | 388 YDS"))
	_lbl_stroke.text = str(data.get("status_line", "STROKE 1"))

	var dist_yd := float(data.get("distance_to_pin_yd", 0.0))
	var dist_label_override := str(data.get("primary_metric_text", ""))
	if not dist_label_override.is_empty():
		_lbl_distance.text = dist_label_override
	elif dist_yd < 32.0:
		_lbl_distance.text = "%.1f FT" % (dist_yd * 3.0)
	else:
		_lbl_distance.text = "%d YDS" % roundi(dist_yd)

	var elev_override := str(data.get("secondary_metric_text", ""))
	if not elev_override.is_empty():
		_lbl_elevation.text = elev_override
	else:
		var elev_ft := float(data.get("elevation_delta_ft", 0.0))
		if absf(elev_ft) < 1.0:
			_lbl_elevation.text = "LEVEL"
		elif elev_ft > 0.0:
			_lbl_elevation.text = "UP %d FT" % roundi(elev_ft)
		else:
			_lbl_elevation.text = "DOWN %d FT" % roundi(absf(elev_ft))

	var lie_name := str(data.get("lie_name", "Tee"))
	_lbl_lie.text = "LIE: %s" % lie_name.to_upper()
	match lie_name:
		"Green": _lbl_lie.add_theme_color_override("font_color", Color(0.45, 0.98, 0.62))
		"Bunker": _lbl_lie.add_theme_color_override("font_color", Color(0.98, 0.86, 0.48))
		"Rough": _lbl_lie.add_theme_color_override("font_color", Color(0.96, 0.66, 0.36))
		_: _lbl_lie.add_theme_color_override("font_color", Color(0.75, 0.94, 0.80))

	var wind_mph := float(data.get("wind_mph", 0.0))
	var wind_deg := float(data.get("wind_deg", 0.0))
	_lbl_wind.text = "WIND: %.1f MPH (%s)" % [wind_mph, _wind_compass_label(wind_deg)]

	# Building integrity bar (shown only in Voxel Demolition mode)
	var show_integrity := bool(data.get("show_building_integrity", false))
	_integrity_box.visible = show_integrity
	if show_integrity:
		var pct := clampf(float(data.get("building_integrity_pct", 100.0)), 0.0, 100.0)
		var rem := int(data.get("building_remaining", 0))
		var tot := int(data.get("building_total", 1))
		_integrity_label.text = "BUILDING INTEGRITY: %.0f%%  (%d / %d voxels)" % [pct, rem, tot]
		_integrity_bar.value = pct

	# Multiplayer Race-to-Goal Scoreboard (Golf Darts & Car Smash Chain Reaction)
	var show_darts := bool(data.get("show_darts_board", false))
	_darts_box.visible = show_darts
	if show_darts:
		var players: Array = data.get("dart_players", [])
		var active_idx: int = int(data.get("dart_active_idx", 0))
		var target_pts: int = int(data.get("dart_target_score", 200))
		var darts_per_turn: int = int(data.get("darts_per_turn", 3))
		var turn_label_override: String = str(data.get("turn_mode_label", ""))
		if not turn_label_override.is_empty():
			_btn_dart_turn_mode.text = turn_label_override
		else:
			_btn_dart_turn_mode.text = "%d Darts/Turn" % darts_per_turn if darts_per_turn > 1 else "1 Dart/Turn"
		var show_limit_btn: bool = bool(data.get("show_score_limit_btn", false))
		_btn_score_limit.visible = show_limit_btn
		if show_limit_btn:
			_btn_score_limit.text = "Goal: %d" % target_pts
		for c in _darts_players_list.get_children():
			c.queue_free()
		for i in range(players.size()):
			var pl: Dictionary = players[i]
			var pname: String = str(pl.get("name", "Player %d" % (i + 1)))
			var pscore: int = int(pl.get("score", 0))
			var pcol: Color = pl.get("color", Color.WHITE)
			var is_cur: bool = (i == active_idx)
			var row_box := HBoxContainer.new()
			row_box.add_theme_constant_override("separation", 8)
			var marker := "▶ " if is_cur else "   "
			var lbl_p := _make_label("%s%s" % [marker, pname], 14 if is_cur else 13, pcol if is_cur else pcol.darkened(0.15))
			lbl_p.custom_minimum_size = Vector2(104, 0)
			var bar := ProgressBar.new()
			bar.min_value = 0.0
			bar.max_value = float(maxi(1, target_pts))
			bar.value = float(mini(pscore, target_pts))
			bar.show_percentage = false
			bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bar.custom_minimum_size = Vector2(110, 14)
			var lbl_s := _make_label("%d / %d" % [pscore, target_pts], 14 if is_cur else 13, Color.WHITE if is_cur else Color(0.80, 0.85, 0.88))
			lbl_s.custom_minimum_size = Vector2(82, 0)
			lbl_s.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			row_box.add_child(lbl_p)
			row_box.add_child(bar)
			row_box.add_child(lbl_s)
			_darts_players_list.add_child(row_box)


func update_club_hud(club: Dictionary, aim_offset_deg: float) -> void:
	_lbl_club_name.text = "%s  (%s)" % [str(club.get("name", "7 Iron")), str(club.get("id", "7I"))]
	if str(club.get("id", "")) == "PT":
		_lbl_club_meta.text = "Loft 3.5°  •  Putting Mode"
	else:
		_lbl_club_meta.text = "Loft %.1f°  •  Carry ~%d yds" % [float(club.get("loft", 33.0)), int(club.get("carry_yd", 150))]

	if absf(aim_offset_deg) < 0.25:
		_lbl_aim.text = "Aim: On Target  (A/D to aim)"
	elif aim_offset_deg > 0.0:
		_lbl_aim.text = "Aim: %.1f° Right  (A/D to aim)" % aim_offset_deg
	else:
		_lbl_aim.text = "Aim: %.1f° Left  (A/D to aim)" % absf(aim_offset_deg)


func update_bridge_status(status_text: String) -> void:
	if _lbl_bridge_status != null:
		_lbl_bridge_status.text = status_text
	if home_screen != null:
		home_screen.set_sensor_status(status_text)


func update_shot_telemetry(result: Dictionary) -> void:
	var launch: Dictionary = result.get("launch", {})
	var club_spd := float(launch.get("club_speed_mph", 0.0))
	var ball_spd := float(launch.get("ball_speed_mph", 0.0))
	var vla := float(launch.get("launch_angle_deg", 0.0))
	var backspin := float(launch.get("backspin_rpm", 0.0))
	var sidespin := float(launch.get("sidespin_rpm", 0.0))
	var shape := str(launch.get("shot_shape", ""))
	var contact := str(launch.get("contact_label", ""))

	var carry_yd := float(result.get("carry_yd", 0.0))
	var total_yd := float(result.get("total_yd", 0.0))
	var offline_yd := float(result.get("offline_yd", 0.0))
	var apex_ft := float(result.get("apex_ft", 0.0))

	var off_str := "Center"
	if absf(offline_yd) >= 0.5:
		off_str = "%.1f yd %s" % [absf(offline_yd), "R" if offline_yd > 0.0 else "L"]

	var prefix := ""
	if not shape.is_empty():
		prefix = "%s%s | " % [shape, (" (" + contact + ")") if not contact.is_empty() else ""]

	_lbl_telem_a.text = "%sClub %.1f | Ball %.1f mph | VLA %.1f° | Spin %d/%+d" % [
		prefix, club_spd, ball_spd, vla, roundi(backspin), roundi(sidespin)
	]
	_lbl_telem_b.text = "Carry %.1f yd | Total %.1f yd | Apex %.0f ft | Offline %s" % [
		carry_yd, total_yd, apex_ft, off_str
	]


func set_shots_locked(locked: bool) -> void:
	_shots_locked = locked
	if _btn_hit != null:
		_btn_hit.disabled = locked
		_btn_hit.text = "BALL IN PLAY..." if locked else "HIT TEST SHOT  [SPACE]"


func set_grid_button_state(enabled: bool) -> void:
	if _btn_grid != null:
		_btn_grid.text = "Grid: ON [G]" if enabled else "Grid: OFF [G]"


func set_flyover_button_state(enabled: bool) -> void:
	if _btn_flyover != null:
		_btn_flyover.text = "Back [M]" if enabled else "Flyover [M]"


func set_lighting_button_label(preset: String) -> void:
	if _btn_lighting != null:
		_btn_lighting.text = "Sky: %s" % preset.capitalize()


func set_theme_button_label(theme: String) -> void:
	if _btn_theme != null:
		var nice := "Minecraft" if theme == "voxel" else ("Mario" if theme == "arcade" else "Realistic")
		_btn_theme.text = "Style: %s" % nice


func set_tee_button_state(show_btn: bool, tee_name: String = "", total_yd: int = 0, tee_color: Color = Color(0.16, 0.38, 0.72)) -> void:
	if _btn_tee == null:
		return
	_btn_tee.visible = show_btn
	if show_btn:
		_btn_tee.text = "Tees: %s (%d yds)" % [tee_name, total_yd]
		var sb := _btn_tee.get_theme_stylebox("normal") as StyleBoxFlat
		if sb != null:
			var bg := tee_color.darkened(0.32)
			if tee_color.get_luminance() > 0.72:
				bg = Color(0.32, 0.36, 0.40)
			sb.bg_color = bg
			var sb_h := _btn_tee.get_theme_stylebox("hover") as StyleBoxFlat
			if sb_h != null:
				sb_h.bg_color = bg.lightened(0.14)


func show_toast(message: String, duration: float = 3.0) -> void:
	_toast_label.text = message
	_toast_panel.visible = true
	_toast_timer = duration


func get_manual_shot_packet(club_id: String) -> Dictionary:
	return {
		"club": club_id,
		"power_pct": _power_slider.value,
		"face_angle_deg": _face_slider.value,
		"swing_path_deg": _path_slider.value,
		"contact_offset_mm": 0.0,
		"tempo": 1.0,
	}


func open_home_screen(can_resume: bool) -> void:
	if _scorecard_overlay != null:
		_scorecard_overlay.visible = false
	if _menu_overlay != null:
		_menu_overlay.visible = false
	if _hud_root != null:
		_hud_root.visible = false
	if home_screen != null:
		home_screen.open_home(can_resume)


func close_home_screen() -> void:
	if home_screen != null:
		home_screen.close_home()
	if _hud_root != null:
		_hud_root.visible = true


func is_home_visible() -> bool:
	return home_screen != null and home_screen.visible


func toggle_mode_menu() -> void:
	_menu_overlay.visible = not _menu_overlay.visible
	if _menu_overlay.visible:
		_scorecard_overlay.visible = false


func hide_mode_menu() -> void:
	_menu_overlay.visible = false


func is_any_modal_visible() -> bool:
	return is_home_visible() or (_scorecard_overlay != null and _scorecard_overlay.visible) or (_menu_overlay != null and _menu_overlay.visible)


func is_scorecard_visible() -> bool:
	return _scorecard_overlay != null and _scorecard_overlay.visible


func show_scorecard(course_title: String, holes: Array, scores: Array, current_hole_idx: int, hole_completed: bool, round_completed: bool, bonus_points: int = 0, active_tee_id: String = "", active_tee_name: String = "") -> void:
	var tee_suffix: String = (" (%s TEES)" % active_tee_name.to_upper()) if not active_tee_name.is_empty() else ""
	_scorecard_title.text = "%s%s — SCORECARD" % [course_title.to_upper(), tee_suffix]
	for child in _scorecard_rows_box.get_children():
		child.queue_free()

	var is_18: bool = (holes.size() >= 18)
	if _scorecard_scroll != null:
		_scorecard_scroll.custom_minimum_size = Vector2(610, 390 if holes.size() > 7 else 160)

	var total_par: int = 0
	var total_yds: int = 0
	var total_strokes: int = 0
	var played_par: int = 0
	var out_par: int = 0
	var out_yds: int = 0
	var out_strokes: int = 0
	var in_par: int = 0
	var in_yds: int = 0
	var in_strokes: int = 0

	_scorecard_rows_box.add_child(_make_score_row("HOLE", "NAME", "YDS", "PAR", "SCORE", true, -1))

	for i in range(holes.size()):
		var h: Dictionary = holes[i]
		var par: int = int(h.get("par", 4))
		var yds: int = int(h.get("yardage", 350))
		if not active_tee_id.is_empty():
			var ty: Dictionary = h.get("tee_yardages", {})
			if ty.has(active_tee_id):
				yds = int(ty[active_tee_id])
		total_par += par
		total_yds += yds
		var sc: int = int(scores[i]) if i < scores.size() else 0
		var score_str := "-"
		if sc > 0:
			total_strokes += sc
			played_par += par
			var diff := sc - par
			var diff_s := "E" if diff == 0 else ("%+d" % diff)
			score_str = "%d (%s)" % [sc, diff_s]
		elif i == current_hole_idx:
			score_str = "▶ Playing"

		if i < 9:
			out_par += par
			out_yds += yds
			out_strokes += sc
		else:
			in_par += par
			in_yds += yds
			in_strokes += sc

		var hcp_val: int = int(h.get("handicap", 0))
		var hname: String = str(h.get("name", ""))
		if hcp_val > 0:
			hname = "%s (HCP %d)" % [hname, hcp_val]

		_scorecard_rows_box.add_child(_make_score_row(
			str(h.get("hole_number", i + 1)),
			hname,
			str(yds),
			str(par),
			score_str,
			false,
			i
		))

		if is_18 and i == 8:
			_scorecard_rows_box.add_child(_make_score_row(
				"OUT",
				"Front 9 Subtotal",
				str(out_yds),
				str(out_par),
				str(out_strokes) if out_strokes > 0 else "-",
				true,
				-1
			))
		elif is_18 and i == 17:
			_scorecard_rows_box.add_child(_make_score_row(
				"IN",
				"Back 9 Subtotal",
				str(in_yds),
				str(in_par),
				str(in_strokes) if in_strokes > 0 else "-",
				true,
				-1
			))

	var net_diff := total_strokes - played_par
	var diff_txt := "E" if net_diff == 0 else ("%+d" % net_diff)
	var bonus_txt := ("  |  Arcade Ring Bonus: +%d pts" % bonus_points) if bonus_points > 0 else ""
	if total_strokes == 0:
		_scorecard_summary.text = "Course Par: %d  •  Total: %d yds%s  (Click any hole # to jump)" % [total_par, total_yds, bonus_txt]
	else:
		_scorecard_summary.text = "Total: %d (%s)  •  Par %d  •  %d yds%s" % [total_strokes, diff_txt, total_par, total_yds, bonus_txt]

	_btn_next_hole.text = "Next Hole"
	_btn_next_hole.visible = hole_completed and not round_completed
	_btn_play_again.text = "Play Course Again"
	_btn_play_again.visible = round_completed
	_btn_close_scorecard.visible = not round_completed
	_scorecard_overlay.visible = true


func show_game_summary(title: String, rows: Array, summary_text: String, show_next_btn: bool, next_label: String, replay_label: String, can_close: bool) -> void:
	_scorecard_title.text = title.to_upper()
	for child in _scorecard_rows_box.get_children():
		child.queue_free()

	if _scorecard_scroll != null:
		_scorecard_scroll.custom_minimum_size = Vector2(610, 220 if rows.size() > 6 else 140)

	for r in rows:
		var lbl := _make_label(str(r), 15, Color(0.92, 0.96, 0.98))
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_scorecard_rows_box.add_child(lbl)

	_scorecard_summary.text = summary_text
	_btn_next_hole.text = next_label
	_btn_next_hole.visible = show_next_btn
	_btn_play_again.text = replay_label
	_btn_play_again.visible = true
	_btn_close_scorecard.visible = can_close
	_scorecard_overlay.visible = true


func hide_scorecard() -> void:
	_scorecard_overlay.visible = false


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root = root
	add_child(root)

	# --- TOP-LEFT: Dynamic Telemetry / Mode Card ---
	var tl_panel := _make_card_panel()
	tl_panel.position = Vector2(20, 18)
	tl_panel.custom_minimum_size = Vector2(418, 0)
	root.add_child(tl_panel)

	var tl_box := VBoxContainer.new()
	tl_box.add_theme_constant_override("separation", 4)
	tl_panel.add_child(tl_box)

	_lbl_course = _make_label("PINECREST LINKS [REALISTIC]", 12, Color(0.56, 0.86, 0.68))
	_lbl_hole_title = _make_label("HOLE 1  •  Pinecrest Opener", 21, Color.WHITE)
	_lbl_hole_meta = _make_label("PAR 4  |  388 YDS  |  STIMP 10.5", 13, Color(0.82, 0.88, 0.90))
	_lbl_stroke = _make_label("STROKE 1   (ROUND E)", 14, Color(1.0, 0.90, 0.42))

	var dist_row := HBoxContainer.new()
	dist_row.add_theme_constant_override("separation", 14)
	_lbl_distance = _make_label("388 YDS", 28, Color(0.36, 0.94, 0.72))
	_lbl_elevation = _make_label("DOWN 4 FT", 14, Color(0.82, 0.92, 0.98))
	_lbl_elevation.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	dist_row.add_child(_lbl_distance)
	dist_row.add_child(_lbl_elevation)

	var cond_row := HBoxContainer.new()
	cond_row.add_theme_constant_override("separation", 16)
	_lbl_lie = _make_label("LIE: TEE", 13, Color(0.75, 0.94, 0.80))
	_lbl_wind = _make_label("WIND: 6.0 MPH (NE)", 13, Color(0.72, 0.88, 0.98))
	cond_row.add_child(_lbl_lie)
	cond_row.add_child(_lbl_wind)

	# Voxel Demolition Integrity Meter
	_integrity_box = VBoxContainer.new()
	_integrity_box.visible = false
	_integrity_box.add_theme_constant_override("separation", 3)
	_integrity_label = _make_label("BUILDING INTEGRITY: 100%", 13, Color(1.0, 0.68, 0.35))
	_integrity_bar = ProgressBar.new()
	_integrity_bar.min_value = 0.0
	_integrity_bar.max_value = 100.0
	_integrity_bar.value = 100.0
	_integrity_bar.show_percentage = false
	_integrity_bar.custom_minimum_size = Vector2(0, 14)
	_integrity_box.add_child(_integrity_label)
	_integrity_box.add_child(_integrity_bar)

	# Multiplayer Race-to-Goal Scoreboard & Player Count Picker (Golf Darts & Car Smash)
	_darts_box = VBoxContainer.new()
	_darts_box.visible = false
	_darts_box.add_theme_constant_override("separation", 5)

	var darts_ctrl_row := HBoxContainer.new()
	darts_ctrl_row.add_theme_constant_override("separation", 5)
	for p_cnt in range(1, 5):
		var cnt: int = p_cnt
		var pb := _make_button("%dP" % cnt, func(): emit_signal("dart_players_changed", cnt))
		darts_ctrl_row.add_child(pb)
	_btn_dart_turn_mode = _make_button("3 Darts/Turn", func(): emit_signal("dart_turn_mode_toggled"), Color(0.22, 0.34, 0.44))
	_btn_dart_turn_mode.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	darts_ctrl_row.add_child(_btn_dart_turn_mode)
	_btn_score_limit = _make_button("Goal: 500", func(): emit_signal("score_limit_cycled"), Color(0.46, 0.28, 0.16))
	_btn_score_limit.visible = false
	darts_ctrl_row.add_child(_btn_score_limit)
	_darts_box.add_child(darts_ctrl_row)

	_darts_players_list = VBoxContainer.new()
	_darts_players_list.add_theme_constant_override("separation", 4)
	_darts_box.add_child(_darts_players_list)

	tl_box.add_child(_lbl_course)
	tl_box.add_child(_lbl_hole_title)
	tl_box.add_child(_lbl_hole_meta)
	tl_box.add_child(_lbl_stroke)
	tl_box.add_child(dist_row)
	tl_box.add_child(cond_row)
	tl_box.add_child(_integrity_box)
	tl_box.add_child(_darts_box)

	# --- TOP-RIGHT: Home Screen Button + Minimap + Toolbar ---
	var tr_vbox := VBoxContainer.new()
	tr_vbox.anchor_left = 1.0
	tr_vbox.anchor_right = 1.0
	tr_vbox.offset_left = -234
	tr_vbox.offset_right = -18
	tr_vbox.offset_top = 18
	tr_vbox.add_theme_constant_override("separation", 7)
	root.add_child(tr_vbox)

	var btn_modes := _make_button("HOME SCREEN  [ESC]", func(): emit_signal("home_open_requested"), Color(0.16, 0.44, 0.68))
	tr_vbox.add_child(btn_modes)

	var map_panel := _make_card_panel()
	tr_vbox.add_child(map_panel)
	minimap = MinimapViewScript.new()
	minimap.custom_minimum_size = Vector2(192, 224)
	map_panel.add_child(minimap)

	var tools_grid := GridContainer.new()
	tools_grid.columns = 2
	tools_grid.add_theme_constant_override("h_separation", 6)
	tools_grid.add_theme_constant_override("v_separation", 6)
	tr_vbox.add_child(tools_grid)

	_btn_grid = _make_button("Grid: OFF [G]", func(): emit_signal("toggle_grid_requested"))
	_btn_flyover = _make_button("Flyover [M]", func(): emit_signal("toggle_flyover_requested"))
	_btn_lighting = _make_button("Sky: Morning", func(): emit_signal("cycle_lighting_requested"))
	_btn_theme = _make_button("Style: Realistic", func(): emit_signal("cycle_theme_requested"))
	tools_grid.add_child(_btn_grid)
	tools_grid.add_child(_btn_flyover)
	tools_grid.add_child(_btn_lighting)
	tools_grid.add_child(_btn_theme)

	_btn_tee = _make_button("Tees: Blue", func(): emit_signal("cycle_tee_requested"), Color(0.14, 0.30, 0.62))
	_btn_tee.visible = false
	tr_vbox.add_child(_btn_tee)

	var btn_card := _make_button("Scorecard / Stats  [Tab]", func(): emit_signal("scorecard_toggle_requested"))
	tr_vbox.add_child(btn_card)

	_hole_btn_row = HBoxContainer.new()
	_hole_btn_row.add_theme_constant_override("separation", 5)
	tr_vbox.add_child(_hole_btn_row)

	# --- BOTTOM-LEFT: Club Bag & Aim Card ---
	var bl_panel := _make_card_panel()
	bl_panel.anchor_top = 1.0
	bl_panel.anchor_bottom = 1.0
	bl_panel.offset_left = 20
	bl_panel.offset_top = -148
	bl_panel.offset_bottom = -18
	bl_panel.custom_minimum_size = Vector2(335, 130)
	root.add_child(bl_panel)

	var bl_box := VBoxContainer.new()
	bl_box.add_theme_constant_override("separation", 6)
	bl_panel.add_child(bl_box)

	var club_row := HBoxContainer.new()
	club_row.add_theme_constant_override("separation", 8)
	var btn_prev_club := _make_button("< [Q]", func(): emit_signal("club_change_requested", -1))
	var btn_next_club := _make_button("[E] >", func(): emit_signal("club_change_requested", 1))
	_lbl_club_name = _make_label("Driver (DR)", 20, Color.WHITE)
	_lbl_club_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_club_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	club_row.add_child(btn_prev_club)
	club_row.add_child(_lbl_club_name)
	club_row.add_child(btn_next_club)

	_lbl_club_meta = _make_label("Loft 10.5°  •  Carry ~227 yds", 13, Color(0.76, 0.90, 0.84))
	_lbl_club_meta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var aim_row := HBoxContainer.new()
	aim_row.add_theme_constant_override("separation", 8)
	_lbl_aim = _make_label("Aim: On Target  (A/D to aim)", 13, Color(1.0, 0.92, 0.48))
	_lbl_aim.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var btn_aim_reset := _make_button("Center Aim", func(): emit_signal("aim_reset_requested"))
	aim_row.add_child(_lbl_aim)
	aim_row.add_child(btn_aim_reset)

	bl_box.add_child(club_row)
	bl_box.add_child(_lbl_club_meta)
	bl_box.add_child(aim_row)

	# --- BOTTOM-RIGHT: OptiShot Bridge + Telemetry + Manual Test Swing ---
	var br_panel := _make_card_panel()
	br_panel.anchor_left = 1.0
	br_panel.anchor_right = 1.0
	br_panel.anchor_top = 1.0
	br_panel.anchor_bottom = 1.0
	br_panel.offset_left = -485
	br_panel.offset_right = -18
	br_panel.offset_top = -238
	br_panel.offset_bottom = -18
	root.add_child(br_panel)

	var br_box := VBoxContainer.new()
	br_box.add_theme_constant_override("separation", 5)
	br_panel.add_child(br_box)

	_lbl_bridge_status = _make_label("Listening (UDP:9210, TCP:9210, WS:9211)", 12, Color(0.45, 0.92, 0.98))
	_lbl_telem_a = _make_label("Ready — send an OptiShot JSON packet or use Test Swing below", 12, Color(0.86, 0.90, 0.92))
	_lbl_telem_b = _make_label("Carry -- | Total -- | Apex -- | Offline --", 12, Color(0.74, 0.86, 0.82))

	br_box.add_child(_lbl_bridge_status)
	br_box.add_child(_lbl_telem_a)
	br_box.add_child(_lbl_telem_b)
	br_box.add_child(HSeparator.new())

	var p_row := _make_slider_row("Power", 10.0, 110.0, 100.0, 1.0, "%")
	_power_slider = p_row["slider"]
	_lbl_power_val = p_row["label"]
	br_box.add_child(p_row["container"])

	var f_row := _make_slider_row("Face", -10.0, 10.0, 0.0, 0.5, "°")
	_face_slider = f_row["slider"]
	_lbl_face_val = f_row["label"]
	br_box.add_child(f_row["container"])

	var sp_row := _make_slider_row("Path", -10.0, 10.0, 0.0, 0.5, "°")
	_path_slider = sp_row["slider"]
	_lbl_path_val = sp_row["label"]
	br_box.add_child(sp_row["container"])

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 8)
	_btn_hit = _make_button("HIT TEST SHOT  [SPACE]", _on_hit_pressed, Color(0.16, 0.56, 0.30))
	_btn_hit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var btn_mull := _make_button("Mulligan [R]", func(): emit_signal("mulligan_requested"))
	action_row.add_child(_btn_hit)
	action_row.add_child(btn_mull)
	br_box.add_child(action_row)

	# --- CENTER TOAST ---
	_toast_panel = _make_card_panel()
	_toast_panel.anchor_left = 0.5
	_toast_panel.anchor_right = 0.5
	_toast_panel.offset_left = -260
	_toast_panel.offset_right = 260
	_toast_panel.offset_top = 82
	_toast_panel.visible = false
	root.add_child(_toast_panel)

	_toast_label = _make_label("BIRDIE!", 22, Color(1.0, 0.92, 0.40))
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_panel.add_child(_toast_label)

	# --- SCORECARD / GAME OVER MODAL ---
	_scorecard_overlay = ColorRect.new()
	_scorecard_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scorecard_overlay.color = Color(0.02, 0.05, 0.06, 0.76)
	_scorecard_overlay.visible = false
	root.add_child(_scorecard_overlay)

	var center_box := CenterContainer.new()
	center_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scorecard_overlay.add_child(center_box)

	var sc_panel := _make_card_panel()
	sc_panel.custom_minimum_size = Vector2(650, 0)
	center_box.add_child(sc_panel)

	var sc_vbox := VBoxContainer.new()
	sc_vbox.add_theme_constant_override("separation", 12)
	sc_panel.add_child(sc_vbox)

	_scorecard_title = _make_label("SCORECARD", 21, Color.WHITE)
	_scorecard_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sc_vbox.add_child(_scorecard_title)

	_scorecard_scroll = ScrollContainer.new()
	_scorecard_scroll.custom_minimum_size = Vector2(610, 390)
	_scorecard_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc_vbox.add_child(_scorecard_scroll)

	_scorecard_rows_box = VBoxContainer.new()
	_scorecard_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scorecard_rows_box.add_theme_constant_override("separation", 5)
	_scorecard_scroll.add_child(_scorecard_rows_box)

	_scorecard_summary = _make_label("", 15, Color(0.45, 0.96, 0.68))
	_scorecard_summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sc_vbox.add_child(_scorecard_summary)

	var sc_btns := HBoxContainer.new()
	sc_btns.alignment = BoxContainer.ALIGNMENT_CENTER
	sc_btns.add_theme_constant_override("separation", 12)
	sc_vbox.add_child(sc_btns)

	_btn_next_hole = _make_button("Next Hole", func(): emit_signal("next_hole_requested"), Color(0.16, 0.56, 0.30))
	_btn_play_again = _make_button("Play Again", func(): emit_signal("restart_round_requested"), Color(0.16, 0.56, 0.30))
	_btn_open_menu_from_sc = _make_button("Home Screen", func(): emit_signal("home_open_requested"), Color(0.16, 0.44, 0.68))
	_btn_close_scorecard = _make_button("Close", func(): hide_scorecard())
	sc_btns.add_child(_btn_next_hole)
	sc_btns.add_child(_btn_play_again)
	sc_btns.add_child(_btn_open_menu_from_sc)
	sc_btns.add_child(_btn_close_scorecard)

	# --- COURSES & GAMES LAUNCHER MODAL (Legacy fallback) ---
	_menu_overlay = ColorRect.new()
	_menu_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu_overlay.color = Color(0.02, 0.05, 0.08, 0.82)
	_menu_overlay.visible = false
	root.add_child(_menu_overlay)

	var menu_center := CenterContainer.new()
	menu_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu_overlay.add_child(menu_center)

	var menu_panel := _make_card_panel()
	menu_panel.custom_minimum_size = Vector2(920, 0)
	menu_center.add_child(menu_panel)

	var menu_vbox := VBoxContainer.new()
	menu_vbox.add_theme_constant_override("separation", 12)
	menu_panel.add_child(menu_vbox)

	var m_title := _make_label("OPTISHOT GOLF — COURSES & GAMES", 24, Color.WHITE)
	m_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_vbox.add_child(m_title)

	var m_sub := _make_label("Play real 18-hole scorecard courses, themed 3-hole courses, or arcade golf games!", 14, Color(0.75, 0.88, 0.92))
	m_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_vbox.add_child(m_sub)

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 18)
	menu_vbox.add_child(cols)

	var col_l := VBoxContainer.new()
	col_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col_l.add_theme_constant_override("separation", 8)
	col_l.add_child(_make_label("GOLF COURSES", 15, Color(0.45, 0.95, 0.68)))
	var courses_scroll := ScrollContainer.new()
	courses_scroll.custom_minimum_size = Vector2(420, 420)
	courses_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col_l.add_child(courses_scroll)
	_menu_courses_box = VBoxContainer.new()
	_menu_courses_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_menu_courses_box.add_theme_constant_override("separation", 8)
	courses_scroll.add_child(_menu_courses_box)

	var col_r := VBoxContainer.new()
	col_r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col_r.add_theme_constant_override("separation", 8)
	col_r.add_child(_make_label("GOLF GAMES & CHALLENGES", 15, Color(1.0, 0.86, 0.34)))
	var games_scroll := ScrollContainer.new()
	games_scroll.custom_minimum_size = Vector2(420, 420)
	games_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col_r.add_child(games_scroll)
	_menu_games_box = VBoxContainer.new()
	_menu_games_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_menu_games_box.add_theme_constant_override("separation", 8)
	games_scroll.add_child(_menu_games_box)

	cols.add_child(col_l)
	cols.add_child(col_r)

	var close_row := HBoxContainer.new()
	close_row.alignment = BoxContainer.ALIGNMENT_CENTER
	close_row.add_child(_make_button("Resume Current Game  [ESC]", func(): hide_mode_menu()))
	menu_vbox.add_child(close_row)

	# --- BROADCAST HOME SCREEN (Overlay above gameplay HUD) ---
	home_screen = HomeScreenScript.new()
	home_screen.name = "HomeScreen"
	home_screen.visible = false
	home_screen.launch_requested.connect(func(cfg: Dictionary): emit_signal("home_launch_requested", cfg))
	home_screen.resume_requested.connect(func(): emit_signal("home_resume_requested"))
	add_child(home_screen)


func _make_catalog_card(item: Dictionary) -> Button:
	var path := str(item.get("path", ""))
	var title := str(item.get("title", "Course"))
	var badge := str(item.get("badge", ""))
	var desc := str(item.get("description", ""))
	var accent: Color = item.get("accent", Color(0.16, 0.36, 0.28))

	var btn := _make_button("%s  [%s]\n%s" % [title, badge, desc], func():
		hide_mode_menu()
		emit_signal("catalog_item_selected", path)
	, accent)
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.custom_minimum_size = Vector2(0, 54)
	return btn


func _on_hit_pressed() -> void:
	if _shots_locked:
		return
	emit_signal("manual_shot_requested", {
		"power_pct": _power_slider.value,
		"face_angle_deg": _face_slider.value,
		"swing_path_deg": _path_slider.value,
		"contact_offset_mm": 0.0,
		"tempo": 1.0,
	})


func _make_card_panel() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.09, 0.11, 0.86)
	sb.border_color = Color(0.28, 0.52, 0.44, 0.72)
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.corner_radius_top_left = 10
	sb.corner_radius_top_right = 10
	sb.corner_radius_bottom_left = 10
	sb.corner_radius_bottom_right = 10
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	p.add_theme_stylebox_override("panel", sb)
	return p


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l


func _make_button(label_text: String, cb: Callable, bg_col: Color = Color(0.13, 0.22, 0.26)) -> Button:
	var b := Button.new()
	b.text = label_text
	b.focus_mode = Control.FOCUS_NONE
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.corner_radius_top_left = 6
	sb.corner_radius_top_right = 6
	sb.corner_radius_bottom_left = 6
	sb.corner_radius_bottom_right = 6
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	b.add_theme_stylebox_override("normal", sb)
	var sb_h := sb.duplicate() as StyleBoxFlat
	sb_h.bg_color = bg_col.lightened(0.15)
	b.add_theme_stylebox_override("hover", sb_h)
	b.add_theme_font_size_override("font_size", 13)
	b.pressed.connect(cb)
	return b


func _make_slider_row(title: String, min_v: float, max_v: float, init_v: float, step_v: float, suffix: String) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	var lbl_name := _make_label(title, 13, Color(0.84, 0.90, 0.92))
	lbl_name.custom_minimum_size = Vector2(46, 0)

	var sl := HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.value = init_v
	sl.focus_mode = Control.FOCUS_NONE
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var lbl_val := _make_label("%.1f%s" % [init_v, suffix], 13, Color(1.0, 0.92, 0.50))
	lbl_val.custom_minimum_size = Vector2(54, 0)
	lbl_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	sl.value_changed.connect(func(v: float):
		lbl_val.text = "%.1f%s" % [v, suffix]
	)

	row.add_child(lbl_name)
	row.add_child(sl)
	row.add_child(lbl_val)
	return { "container": row, "slider": sl, "label": lbl_val }


func _make_score_row(c1: String, c2: String, c3: String, c4: String, c5: String, is_header: bool, hole_jump_idx: int = -1) -> HBoxContainer:
	var row := HBoxContainer.new()
	var col := Color(0.62, 0.88, 0.78) if is_header else Color.WHITE
	var fsz := 13 if is_header else 14
	var widths: PackedInt32Array = [56, 250, 64, 52, 120]
	var texts: PackedStringArray = [c1, c2, c3, c4, c5]
	for i in range(5):
		if i == 0 and hole_jump_idx >= 0:
			var j_idx: int = hole_jump_idx
			var hb := _make_button(texts[0], func():
				hide_scorecard()
				emit_signal("hole_jump_requested", j_idx)
			, Color(0.14, 0.26, 0.30))
			hb.custom_minimum_size = Vector2(widths[0], 0)
			row.add_child(hb)
		else:
			var l := _make_label(texts[i], fsz, col)
			l.custom_minimum_size = Vector2(widths[i], 0)
			if i != 1:
				l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			row.add_child(l)
	return row


func _wind_compass_label(deg_val: float) -> String:
	var norm := fmod(deg_val + 360.0, 360.0)
	var dirs: PackedStringArray = ["Tail", "Tail-R", "L→R", "Head-R", "Head", "Head-L", "R→L", "Tail-L"]
	var idx: int = roundi(norm / 45.0) % 8
	return dirs[idx]
