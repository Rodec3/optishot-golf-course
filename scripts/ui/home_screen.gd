extends Control
class_name HomeScreen

## Broadcast-grade Home Screen for OptiShot Golf Simulator & Arcade Suite:
## - Renders over a live sweeping 3D aerial flyover of the course
## - Category filter tabs (All / Courses / Golf Games)
## - Custom vector-illustrated 2-column visual card grid
## - Right-hand Preview & Quick Setup Inspector (Tee Set, Time of Day, 1P-4P Players)
## - Live OptiShot 2 sensor status badge & Resume button when opened mid-round

signal launch_requested(config: Dictionary)
signal resume_requested()


class HomeCardArt extends Control:
	var art_id: String = "ruby_course"
	var accent: Color = Color(0.16, 0.44, 0.30)
	var badge_text: String = ""

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if w <= 2.0 or h <= 2.0:
			return

		# Base sky / backdrop gradient via horizontal strips
		var top_c: Color = Color(0.08, 0.22, 0.38)
		var bot_c: Color = Color(0.24, 0.46, 0.56)
		match art_id:
			"ruby_course":
				top_c = Color(0.10, 0.28, 0.52)
				bot_c = Color(0.46, 0.66, 0.78)
			"pinecrest":
				top_c = Color(0.09, 0.24, 0.48)
				bot_c = Color(0.48, 0.70, 0.84)
			"blockcraft":
				top_c = Color(0.16, 0.52, 0.88)
				bot_c = Color(0.56, 0.82, 0.96)
			"mushroom":
				top_c = Color(0.10, 0.50, 0.92)
				bot_c = Color(0.48, 0.84, 0.98)
			"naval_fleet":
				top_c = Color(0.05, 0.14, 0.28)
				bot_c = Color(0.12, 0.34, 0.48)
			"car_smash":
				top_c = Color(0.18, 0.14, 0.24)
				bot_c = Color(0.42, 0.24, 0.20)
			"golf_darts":
				top_c = Color(0.12, 0.10, 0.18)
				bot_c = Color(0.26, 0.14, 0.20)
			"voxel_demo":
				top_c = Color(0.18, 0.16, 0.30)
				bot_c = Color(0.44, 0.26, 0.32)
			"target_range":
				top_c = Color(0.12, 0.20, 0.36)
				bot_c = Color(0.42, 0.34, 0.28)
			"closest_pin":
				top_c = Color(0.10, 0.30, 0.54)
				bot_c = Color(0.44, 0.68, 0.80)
			"long_drive":
				top_c = Color(0.18, 0.16, 0.32)
				bot_c = Color(0.68, 0.42, 0.24)

		var strips: int = 12
		for i in range(strips):
			var t0: float = float(i) / float(strips)
			var t1: float = float(i + 1) / float(strips)
			var c: Color = top_c.lerp(bot_c, t0)
			draw_rect(Rect2(0.0, h * t0, w, h * (t1 - t0) + 1.0), c, true)

		# Custom scene illustration per course / game
		match art_id:
			"ruby_course":
				_draw_ruby_course(w, h)
			"pinecrest":
				_draw_pinecrest(w, h)
			"blockcraft":
				_draw_blockcraft(w, h)
			"mushroom":
				_draw_mushroom(w, h)
			"naval_fleet":
				_draw_naval_fleet(w, h)
			"car_smash":
				_draw_car_smash(w, h)
			"golf_darts":
				_draw_golf_darts(w, h)
			"voxel_demo":
				_draw_voxel_demo(w, h)
			"target_range":
				_draw_target_range(w, h)
			"closest_pin":
				_draw_closest_pin(w, h)
			"long_drive":
				_draw_long_drive(w, h)

		# Subtle bottom dark gradient scrim for crisp card polish
		draw_rect(Rect2(0.0, h * 0.72, w, h * 0.28), Color(0.03, 0.06, 0.08, 0.45), true)

	func _draw_ruby_course(w: float, h: float) -> void:
		# Sunlit Niagara Escarpment forested ridges + twin ponds + winding fairway + crimson maple accents
		draw_circle(Vector2(w * 0.80, h * 0.24), h * 0.14, Color(1.0, 0.94, 0.74, 0.82))
		var far_ridge := PackedVector2Array([
			Vector2(0, h * 0.62), Vector2(w * 0.18, h * 0.42), Vector2(w * 0.42, h * 0.48),
			Vector2(w * 0.68, h * 0.36), Vector2(w * 0.88, h * 0.46), Vector2(w, h * 0.40),
			Vector2(w, h), Vector2(0, h),
		])
		draw_colored_polygon(far_ridge, Color(0.14, 0.26, 0.18))
		var mid_hills := PackedVector2Array([
			Vector2(0, h * 0.68), Vector2(w * 0.28, h * 0.54), Vector2(w * 0.58, h * 0.58),
			Vector2(w * 0.82, h * 0.50), Vector2(w, h * 0.58), Vector2(w, h), Vector2(0, h),
		])
		draw_colored_polygon(mid_hills, Color(0.13, 0.31, 0.12))
		# Mowed emerald fairway ribbon
		var fw := PackedVector2Array([
			Vector2(w * 0.36, h), Vector2(w * 0.64, h), Vector2(w * 0.56, h * 0.60), Vector2(w * 0.42, h * 0.60)
		])
		draw_colored_polygon(fw, Color(0.24, 0.48, 0.18))
		# Scenic parkland ponds left & right
		draw_circle(Vector2(w * 0.22, h * 0.78), h * 0.16, Color(0.08, 0.32, 0.32))
		draw_circle(Vector2(w * 0.80, h * 0.74), h * 0.14, Color(0.08, 0.34, 0.36))
		# Ruby maple & birch tree accents
		for tx: float in [0.10, 0.16, 0.88, 0.94]:
			var tc: Color = Color(0.56, 0.16, 0.12) if tx > 0.5 else Color(0.16, 0.36, 0.14)
			draw_circle(Vector2(w * tx, h * 0.56), h * 0.11, tc)
		# Flagstick on elevated green
		draw_circle(Vector2(w * 0.49, h * 0.61), h * 0.08, Color(0.32, 0.60, 0.22))
		draw_line(Vector2(w * 0.49, h * 0.61), Vector2(w * 0.49, h * 0.42), Color.WHITE, 1.8)
		draw_colored_polygon(PackedVector2Array([Vector2(w * 0.49, h * 0.42), Vector2(w * 0.56, h * 0.46), Vector2(w * 0.49, h * 0.50)]), Color(0.84, 0.14, 0.18))

	func _draw_pinecrest(w: float, h: float) -> void:
		# Snow-capped alpine peaks + emerald pond + pine silhouettes
		var peaks := PackedVector2Array([
			Vector2(0, h * 0.68), Vector2(w * 0.20, h * 0.22), Vector2(w * 0.38, h * 0.52),
			Vector2(w * 0.60, h * 0.16), Vector2(w * 0.82, h * 0.48), Vector2(w, h * 0.28),
			Vector2(w, h), Vector2(0, h),
		])
		draw_colored_polygon(peaks, Color(0.28, 0.36, 0.44))
		var snow1 := PackedVector2Array([Vector2(w * 0.20, h * 0.22), Vector2(w * 0.14, h * 0.36), Vector2(w * 0.26, h * 0.36)])
		var snow2 := PackedVector2Array([Vector2(w * 0.60, h * 0.16), Vector2(w * 0.52, h * 0.33), Vector2(w * 0.68, h * 0.33)])
		draw_colored_polygon(snow1, Color(0.92, 0.95, 0.98))
		draw_colored_polygon(snow2, Color(0.92, 0.95, 0.98))
		draw_rect(Rect2(0.0, h * 0.60, w, h * 0.40), Color(0.14, 0.34, 0.14), true)
		draw_circle(Vector2(w * 0.68, h * 0.80), h * 0.16, Color(0.10, 0.38, 0.48))
		draw_line(Vector2(w * 0.36, h * 0.72), Vector2(w * 0.36, h * 0.50), Color.WHITE, 1.8)
		draw_colored_polygon(PackedVector2Array([Vector2(w * 0.36, h * 0.50), Vector2(w * 0.43, h * 0.54), Vector2(w * 0.36, h * 0.58)]), Color(0.94, 0.22, 0.20))

	func _draw_blockcraft(w: float, h: float) -> void:
		# Terraced blocky Minecraft hills + cube trees + square water
		draw_rect(Rect2(0.0, h * 0.64, w, h * 0.36), Color(0.24, 0.58, 0.18), true)
		draw_rect(Rect2(0.0, h * 0.76, w, h * 0.24), Color(0.40, 0.28, 0.16), true)
		draw_rect(Rect2(w * 0.14, h * 0.48, w * 0.24, h * 0.18), Color(0.28, 0.64, 0.20), true)
		draw_rect(Rect2(w * 0.62, h * 0.44, w * 0.26, h * 0.22), Color(0.26, 0.60, 0.18), true)
		# Square voxel pond
		draw_rect(Rect2(w * 0.36, h * 0.70, w * 0.28, h * 0.18), Color(0.14, 0.54, 0.82), true)
		# Cube trees
		for tx: float in [0.18, 0.74, 0.84]:
			draw_rect(Rect2(w * tx, h * 0.34, w * 0.04, h * 0.16), Color(0.42, 0.28, 0.16), true)
			draw_rect(Rect2(w * (tx - 0.04), h * 0.22, w * 0.12, h * 0.16), Color(0.20, 0.62, 0.18), true)
		# Blocky white clouds
		draw_rect(Rect2(w * 0.34, h * 0.16, w * 0.20, h * 0.10), Color(0.96, 0.98, 1.0, 0.92), true)

	func _draw_mushroom(w: float, h: float) -> void:
		# Vibrant checkerboard turf + glossy Warp Pipe + golden Sky Ring + red spotted toadstool
		draw_rect(Rect2(0.0, h * 0.58, w, h * 0.42), Color(0.18, 0.72, 0.22), true)
		for cx in range(8):
			if cx % 2 == 0:
				draw_rect(Rect2(w * float(cx) / 8.0, h * 0.66, w / 8.0, h * 0.34), Color(0.24, 0.82, 0.26), true)
		# Giant Warp Pipe
		draw_rect(Rect2(w * 0.14, h * 0.46, w * 0.14, h * 0.28), Color(0.10, 0.68, 0.18), true)
		draw_rect(Rect2(w * 0.12, h * 0.40, w * 0.18, h * 0.09), Color(0.16, 0.84, 0.24), true)
		# Spotted Toadstool Mushroom
		draw_rect(Rect2(w * 0.74, h * 0.52, w * 0.08, h * 0.20), Color(0.96, 0.90, 0.78), true)
		draw_circle(Vector2(w * 0.78, h * 0.46), h * 0.16, Color(0.90, 0.16, 0.16))
		draw_circle(Vector2(w * 0.74, h * 0.43), h * 0.05, Color.WHITE)
		draw_circle(Vector2(w * 0.82, h * 0.48), h * 0.045, Color.WHITE)
		# Floating Golden Sky Ring
		draw_arc(Vector2(w * 0.50, h * 0.34), h * 0.16, 0.0, TAU, 24, Color(1.0, 0.86, 0.18), 4.0)

	func _draw_naval_fleet(w: float, h: float) -> void:
		# Deep ocean horizon + warship silhouette + radar rings + splash
		draw_rect(Rect2(0.0, h * 0.44, w, h * 0.56), Color(0.04, 0.18, 0.32), true)
		for wy: float in [0.54, 0.68, 0.82]:
			draw_line(Vector2(0, h * wy), Vector2(w, h * wy), Color(0.18, 0.48, 0.66, 0.35), 1.5)
		# Radar pulse ring
		draw_arc(Vector2(w * 0.52, h * 0.68), h * 0.24, 0.0, TAU, 28, Color(0.24, 0.86, 0.98, 0.45), 1.8)
		draw_arc(Vector2(w * 0.52, h * 0.68), h * 0.14, 0.0, TAU, 24, Color(0.24, 0.86, 0.98, 0.65), 1.5)
		# Battleship silhouette
		var hull := PackedVector2Array([
			Vector2(w * 0.24, h * 0.64), Vector2(w * 0.76, h * 0.64),
			Vector2(w * 0.70, h * 0.74), Vector2(w * 0.30, h * 0.74),
		])
		draw_colored_polygon(hull, Color(0.32, 0.38, 0.44))
		draw_rect(Rect2(w * 0.42, h * 0.48, w * 0.16, h * 0.16), Color(0.42, 0.48, 0.54), true)
		draw_line(Vector2(w * 0.50, h * 0.48), Vector2(w * 0.50, h * 0.32), Color(0.75, 0.82, 0.88), 2.0)
		# Deck fire accent
		draw_circle(Vector2(w * 0.62, h * 0.60), h * 0.07, Color(1.0, 0.46, 0.12))

	func _draw_car_smash(w: float, h: float) -> void:
		# Architectural GARAGE facade at back + colorful car lot + glowing explosion burst!
		draw_rect(Rect2(0.0, h * 0.48, w, h * 0.52), Color(0.14, 0.15, 0.18), true)
		# Garage building
		draw_rect(Rect2(w * 0.16, h * 0.12, w * 0.68, h * 0.38), Color(0.24, 0.27, 0.32), true)
		draw_rect(Rect2(w * 0.16, h * 0.20, w * 0.68, h * 0.05), Color(0.80, 0.14, 0.14), true)
		draw_rect(Rect2(w * 0.24, h * 0.30, w * 0.52, h * 0.20), Color(0.64, 0.68, 0.74), true)
		# Colorful parked cars grid
		var car_cols: Array[Color] = [
			Color(0.82, 0.14, 0.16), Color(0.12, 0.40, 0.84), Color(0.95, 0.74, 0.10),
			Color(0.12, 0.62, 0.26), Color(0.58, 0.18, 0.78), Color(1.0, 0.84, 0.20),
		]
		for r in range(2):
			for c in range(6):
				var cx: float = w * (0.14 + float(c) * 0.125)
				var cy: float = h * (0.58 + float(r) * 0.18)
				draw_rect(Rect2(cx, cy, w * 0.09, h * 0.11), car_cols[(r * 3 + c) % car_cols.size()], true)
		# Chain explosion burst
		draw_circle(Vector2(w * 0.54, h * 0.68), h * 0.16, Color(1.0, 0.45, 0.08, 0.88))
		draw_circle(Vector2(w * 0.54, h * 0.68), h * 0.09, Color(1.0, 0.90, 0.35, 0.95))

	func _draw_golf_darts(w: float, h: float) -> void:
		var center := Vector2(w * 0.50, h * 0.52)
		var r: float = minf(w, h) * 0.40
		draw_circle(center, r, Color(0.08, 0.08, 0.10))
		draw_circle(center, r * 0.86, Color(0.84, 0.16, 0.16))
		draw_circle(center, r * 0.76, Color(0.94, 0.90, 0.80))
		draw_circle(center, r * 0.54, Color(0.14, 0.64, 0.26))
		draw_circle(center, r * 0.44, Color(0.12, 0.12, 0.14))
		draw_circle(center, r * 0.18, Color(0.16, 0.72, 0.28))
		draw_circle(center, r * 0.09, Color(0.90, 0.16, 0.16))

	func _draw_voxel_demo(w: float, h: float) -> void:
		draw_rect(Rect2(0.0, h * 0.72, w, h * 0.28), Color(0.18, 0.36, 0.16), true)
		# Voxel castle/tower with shattered blocks flying out
		draw_rect(Rect2(w * 0.36, h * 0.22, w * 0.28, h * 0.52), Color(0.56, 0.58, 0.62), true)
		for row in range(4):
			for col in range(3):
				draw_rect(Rect2(w * (0.40 + float(col) * 0.075), h * (0.28 + float(row) * 0.10), w * 0.045, h * 0.06), Color(0.28, 0.54, 0.74), true)
		# Explosion & flying voxel debris
		draw_circle(Vector2(w * 0.56, h * 0.50), h * 0.14, Color(1.0, 0.52, 0.12, 0.90))
		draw_rect(Rect2(w * 0.68, h * 0.34, h * 0.08, h * 0.08), Color(0.72, 0.68, 0.60), true)
		draw_rect(Rect2(w * 0.76, h * 0.46, h * 0.07, h * 0.07), Color(0.58, 0.60, 0.64), true)

	func _draw_target_range(w: float, h: float) -> void:
		draw_rect(Rect2(0.0, h * 0.48, w, h * 0.52), Color(0.14, 0.36, 0.16), true)
		var c1 := Vector2(w * 0.34, h * 0.74)
		var c2 := Vector2(w * 0.68, h * 0.66)
		var centers: Array[Vector2] = [c1, c2]
		for pt: Vector2 in centers:
			draw_circle(pt, h * 0.16, Color(0.92, 0.22, 0.18))
			draw_circle(pt, h * 0.11, Color(0.98, 0.96, 0.92))
			draw_circle(pt, h * 0.06, Color(1.0, 0.82, 0.16))
		draw_arc(Vector2(w * 0.50, h * 0.30), h * 0.14, 0.0, TAU, 24, Color(1.0, 0.86, 0.20), 3.5)

	func _draw_closest_pin(w: float, h: float) -> void:
		draw_rect(Rect2(0.0, h * 0.52, w, h * 0.48), Color(0.14, 0.36, 0.16), true)
		var c := Vector2(w * 0.52, h * 0.74)
		draw_circle(c, h * 0.24, Color(0.24, 0.56, 0.22))
		draw_arc(c, h * 0.16, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.65), 1.6)
		draw_arc(c, h * 0.08, 0.0, TAU, 20, Color(1.0, 0.90, 0.30, 0.85), 1.8)
		draw_line(c, c + Vector2(0.0, -h * 0.42), Color.WHITE, 2.0)
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -h * 0.42), c + Vector2(w * 0.09, -h * 0.36), c + Vector2(0, -h * 0.30)]), Color(0.92, 0.18, 0.18))

	func _draw_long_drive(w: float, h: float) -> void:
		draw_rect(Rect2(0.0, h * 0.48, w, h * 0.52), Color(0.14, 0.34, 0.14), true)
		var corridor := PackedVector2Array([
			Vector2(w * 0.18, h), Vector2(w * 0.82, h), Vector2(w * 0.60, h * 0.48), Vector2(w * 0.40, h * 0.48)
		])
		draw_colored_polygon(corridor, Color(0.22, 0.48, 0.18))
		for fy: float in [0.60, 0.74, 0.88]:
			draw_line(Vector2(w * 0.30, h * fy), Vector2(w * 0.70, h * fy), Color(1.0, 1.0, 1.0, 0.65), 1.5)
		# Soaring drive arc
		var arc_pts := PackedVector2Array()
		for i in range(18):
			var u: float = float(i) / 17.0
			var ax: float = lerpf(w * 0.14, w * 0.84, u)
			var ay: float = h * 0.86 - sin(u * PI) * h * 0.64
			arc_pts.append(Vector2(ax, ay))
		draw_polyline(arc_pts, Color(1.0, 0.88, 0.28), 2.5, true)
		draw_circle(arc_pts[arc_pts.size() - 1], 4.0, Color.WHITE)


var _all_items: Array = []
var _active_tab: String = "all" # "all", "courses", "games"
var _selected_item: Dictionary = {}
var _selected_tee_idx: int = 0
var _selected_sky_preset: String = "morning"
var _selected_players: int = 2
var _can_resume: bool = false

# UI nodes
var _lbl_sensor: Label
var _btn_resume: Button
var _tab_buttons: Dictionary = {}
var _cards_grid: GridContainer
var _card_buttons: Dictionary = {}

# Inspector panel nodes
var _insp_art: HomeCardArt
var _insp_badge: Label
var _insp_title: Label
var _insp_desc: Label
var _insp_stats_row: HFlowContainer
var _insp_tee_box: VBoxContainer
var _insp_tee_row: GridContainer
var _insp_sky_box: VBoxContainer
var _insp_sky_row: HBoxContainer
var _insp_players_box: VBoxContainer
var _insp_players_row: HBoxContainer
var _btn_play_now: Button


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()


func setup_catalog(courses_list: Array, games_list: Array) -> void:
	_all_items.clear()
	for c_item in courses_list:
		var d: Dictionary = (c_item as Dictionary).duplicate(true)
		d["category"] = "courses"
		_all_items.append(d)
	for g_item in games_list:
		var d: Dictionary = (g_item as Dictionary).duplicate(true)
		d["category"] = "games"
		_all_items.append(d)

	_update_tab_counts(courses_list.size(), games_list.size())
	_rebuild_cards()
	if not _all_items.is_empty():
		_select_item(_all_items[0])


func set_sensor_status(status_text: String) -> void:
	if _lbl_sensor != null:
		_lbl_sensor.text = "●  %s" % status_text


func set_resume_available(can_res: bool) -> void:
	_can_resume = can_res
	if _btn_resume != null:
		_btn_resume.visible = can_res


func open_home(can_res: bool = false) -> void:
	set_resume_available(can_res)
	visible = true


func close_home() -> void:
	visible = false


func _build_ui() -> void:
	# Soft dark scenic scrim so live 3D aerial course view glows smoothly behind the UI
	var scrim := ColorRect.new()
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(0.02, 0.05, 0.08, 0.56)
	add_child(scrim)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 36)
	margin.add_theme_constant_override("margin_right", 36)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 26)
	add_child(margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 18)
	margin.add_child(root_vbox)

	# --- TOP HERO NAVIGATION BAR ---
	var header_panel := _make_glass_panel(Color(0.04, 0.08, 0.11, 0.86), Color(0.28, 0.58, 0.48, 0.65), 14, 18, 12)
	root_vbox.add_child(header_panel)

	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 18)
	header_panel.add_child(header_row)

	# Brand title stack
	var brand_box := VBoxContainer.new()
	brand_box.add_theme_constant_override("separation", 2)
	var brand_title := _make_label("OPTISHOT GOLF", 26, Color(0.98, 0.99, 1.0))
	var brand_sub := _make_label("CHAMPIONSHIP SIMULATOR & ARCADE SUITE", 11, Color(0.42, 0.92, 0.68))
	brand_box.add_child(brand_title)
	brand_box.add_child(brand_sub)
	header_row.add_child(brand_box)

	var spacer_l := Control.new()
	spacer_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_row.add_child(spacer_l)

	# Category filter pills
	var tabs_row := HBoxContainer.new()
	tabs_row.add_theme_constant_override("separation", 8)
	tabs_row.alignment = BoxContainer.ALIGNMENT_CENTER
	header_row.add_child(tabs_row)

	var tab_specs: Array = [
		{ "id": "all", "label": "ALL" },
		{ "id": "courses", "label": "COURSES" },
		{ "id": "games", "label": "GOLF GAMES" },
	]
	for tab_spec in tab_specs:
		var td: Dictionary = tab_spec
		var tid: String = str(td["id"])
		var btn := _make_pill_btn(str(td["label"]), func(): _switch_tab(tid), Color(0.12, 0.22, 0.28))
		btn.custom_minimum_size = Vector2(124, 38)
		tabs_row.add_child(btn)
		_tab_buttons[tid] = btn

	var spacer_r := Control.new()
	spacer_r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_row.add_child(spacer_r)

	# OptiShot sensor status pill + Resume button
	var right_bar := HBoxContainer.new()
	right_bar.add_theme_constant_override("separation", 10)
	right_bar.alignment = BoxContainer.ALIGNMENT_END
	header_row.add_child(right_bar)

	var sensor_pill := _make_glass_panel(Color(0.06, 0.16, 0.18, 0.92), Color(0.24, 0.72, 0.74, 0.65), 18, 14, 7)
	_lbl_sensor = _make_label("●  OptiShot Ready", 12, Color(0.45, 0.96, 0.92))
	sensor_pill.add_child(_lbl_sensor)
	right_bar.add_child(sensor_pill)

	_btn_resume = _make_pill_btn("RESUME  [ESC]", func(): emit_signal("resume_requested"), Color(0.18, 0.34, 0.44))
	_btn_resume.custom_minimum_size = Vector2(132, 38)
	_btn_resume.visible = false
	right_bar.add_child(_btn_resume)

	# --- MAIN SPLIT BODY: 2-COL ILLUSTRATED GRID + RIGHT PREVIEW / LAUNCH PANEL ---
	var body_row := HBoxContainer.new()
	body_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_row.add_theme_constant_override("separation", 20)
	root_vbox.add_child(body_row)

	# Left Catalog Container
	var left_panel := _make_glass_panel(Color(0.03, 0.07, 0.10, 0.78), Color(0.24, 0.46, 0.42, 0.48), 14, 16, 16)
	left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_panel.size_flags_stretch_ratio = 1.65
	body_row.add_child(left_panel)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_panel.add_child(scroll)

	_cards_grid = GridContainer.new()
	_cards_grid.columns = 2
	_cards_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cards_grid.add_theme_constant_override("h_separation", 14)
	_cards_grid.add_theme_constant_override("v_separation", 14)
	scroll.add_child(_cards_grid)

	# Right Inspector / Setup & Launch Panel
	var right_panel := _make_glass_panel(Color(0.04, 0.08, 0.11, 0.90), Color(0.32, 0.66, 0.52, 0.72), 14, 18, 18)
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.size_flags_stretch_ratio = 1.0
	right_panel.custom_minimum_size = Vector2(360, 0)
	body_row.add_child(right_panel)

	var insp_vbox := VBoxContainer.new()
	insp_vbox.add_theme_constant_override("separation", 12)
	right_panel.add_child(insp_vbox)

	# Hero artwork frame
	var art_frame := PanelContainer.new()
	var art_sb := StyleBoxFlat.new()
	art_sb.bg_color = Color(0.05, 0.09, 0.12)
	art_sb.corner_radius_top_left = 10
	art_sb.corner_radius_top_right = 10
	art_sb.corner_radius_bottom_left = 10
	art_sb.corner_radius_bottom_right = 10
	art_sb.border_width_left = 1
	art_sb.border_width_right = 1
	art_sb.border_width_top = 1
	art_sb.border_width_bottom = 1
	art_sb.border_color = Color(0.45, 0.72, 0.62, 0.55)
	art_frame.add_theme_stylebox_override("panel", art_sb)
	art_frame.clip_contents = true
	insp_vbox.add_child(art_frame)

	_insp_art = HomeCardArt.new()
	_insp_art.custom_minimum_size = Vector2(0, 168)
	art_frame.add_child(_insp_art)

	_insp_badge = _make_label("18 HOLES • PAR 70", 12, Color(0.45, 0.96, 0.68))
	insp_vbox.add_child(_insp_badge)

	_insp_title = _make_label("Granite Ridge — Ruby Course", 24, Color.WHITE)
	_insp_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	insp_vbox.add_child(_insp_title)

	_insp_desc = _make_label("", 14, Color(0.80, 0.88, 0.90))
	_insp_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	insp_vbox.add_child(_insp_desc)

	_insp_stats_row = HFlowContainer.new()
	_insp_stats_row.add_theme_constant_override("h_separation", 8)
	_insp_stats_row.add_theme_constant_override("v_separation", 6)
	insp_vbox.add_child(_insp_stats_row)

	insp_vbox.add_child(HSeparator.new())

	# Tee Set Selector (for multi-tee courses like Granite Ridge Ruby)
	_insp_tee_box = VBoxContainer.new()
	_insp_tee_box.add_theme_constant_override("separation", 6)
	_insp_tee_box.add_child(_make_label("SELECT TEES", 11, Color(0.68, 0.82, 0.86)))
	_insp_tee_row = GridContainer.new()
	_insp_tee_row.columns = 3
	_insp_tee_row.add_theme_constant_override("h_separation", 6)
	_insp_tee_row.add_theme_constant_override("v_separation", 6)
	_insp_tee_box.add_child(_insp_tee_row)
	insp_vbox.add_child(_insp_tee_box)

	# Time of Day Selector (for Courses)
	_insp_sky_box = VBoxContainer.new()
	_insp_sky_box.add_theme_constant_override("separation", 6)
	_insp_sky_box.add_child(_make_label("TIME OF DAY", 11, Color(0.68, 0.82, 0.86)))
	_insp_sky_row = HBoxContainer.new()
	_insp_sky_row.add_theme_constant_override("separation", 6)
	_insp_sky_box.add_child(_insp_sky_row)
	insp_vbox.add_child(_insp_sky_box)

	# Multiplayer Player Count Selector (for Car Smash, Naval Strike, Golf Darts)
	_insp_players_box = VBoxContainer.new()
	_insp_players_box.add_theme_constant_override("separation", 6)
	_insp_players_box.add_child(_make_label("PLAYERS", 11, Color(0.68, 0.82, 0.86)))
	_insp_players_row = HBoxContainer.new()
	_insp_players_row.add_theme_constant_override("separation", 8)
	_insp_players_box.add_child(_insp_players_row)
	insp_vbox.add_child(_insp_players_box)

	var flex_spacer := Control.new()
	flex_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	insp_vbox.add_child(flex_spacer)

	_btn_play_now = _make_pill_btn("PLAY NOW   ▶", _on_play_pressed, Color(0.14, 0.58, 0.32))
	_btn_play_now.custom_minimum_size = Vector2(0, 52)
	_btn_play_now.add_theme_font_size_override("font_size", 18)
	insp_vbox.add_child(_btn_play_now)

	var tip_lbl := _make_label("Tip: Double-click any card to launch immediately", 11, Color(0.58, 0.72, 0.76))
	tip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	insp_vbox.add_child(tip_lbl)

	_refresh_tab_styles()


func _update_tab_counts(course_cnt: int, game_cnt: int) -> void:
	if _tab_buttons.has("all"):
		(_tab_buttons["all"] as Button).text = "ALL  (%d)" % (course_cnt + game_cnt)
	if _tab_buttons.has("courses"):
		(_tab_buttons["courses"] as Button).text = "COURSES  (%d)" % course_cnt
	if _tab_buttons.has("games"):
		(_tab_buttons["games"] as Button).text = "GOLF GAMES  (%d)" % game_cnt


func _switch_tab(tab_id: String) -> void:
	_active_tab = tab_id
	_refresh_tab_styles()
	_rebuild_cards()


func _refresh_tab_styles() -> void:
	for tid_key in _tab_buttons:
		var tid: String = str(tid_key)
		var btn: Button = _tab_buttons[tid] as Button
		var active: bool = (tid == _active_tab)
		var col: Color = Color(0.16, 0.54, 0.34) if active else Color(0.10, 0.18, 0.24)
		_apply_btn_color(btn, col, Color(0.45, 0.96, 0.68, 0.85) if active else Color(0.25, 0.42, 0.48, 0.45))


func _rebuild_cards() -> void:
	for c in _cards_grid.get_children():
		c.queue_free()
	_card_buttons.clear()

	var first_visible: Dictionary = {}
	for entry in _all_items:
		var item: Dictionary = entry
		var cat: String = str(item.get("category", "courses"))
		if _active_tab != "all" and cat != _active_tab:
			continue
		if first_visible.is_empty():
			first_visible = item
		var card := _make_visual_card(item)
		_cards_grid.add_child(card)
		_card_buttons[str(item.get("path", ""))] = card

	# Keep selection valid within active tab
	var sel_path: String = str(_selected_item.get("path", ""))
	if not _card_buttons.has(sel_path) and not first_visible.is_empty():
		_select_item(first_visible)
	else:
		_refresh_card_selection_borders()


func _make_visual_card(item: Dictionary) -> Button:
	var path: String = str(item.get("path", ""))
	var title: String = str(item.get("title", "Course"))
	var badge: String = str(item.get("badge", ""))
	var desc: String = str(item.get("description", ""))
	var art_id: String = str(item.get("art_id", "ruby_course"))
	var accent: Color = item.get("accent", Color(0.16, 0.42, 0.30))
	var is_course: bool = (str(item.get("category", "courses")) == "courses")

	var btn := Button.new()
	btn.focus_mode = Control.FOCUS_NONE
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(240, 198)
	btn.clip_contents = true

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.11, 0.15, 0.94)
	sb.border_color = Color(0.24, 0.42, 0.48, 0.55)
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.corner_radius_top_left = 12
	sb.corner_radius_top_right = 12
	sb.corner_radius_bottom_left = 12
	sb.corner_radius_bottom_right = 12
	btn.add_theme_stylebox_override("normal", sb)

	var sb_h := sb.duplicate() as StyleBoxFlat
	sb_h.bg_color = Color(0.09, 0.16, 0.21, 0.98)
	sb_h.border_color = Color(0.42, 0.86, 0.68, 0.85)
	btn.add_theme_stylebox_override("hover", sb_h)
	btn.add_theme_stylebox_override("pressed", sb_h)

	var inner := VBoxContainer.new()
	inner.set_anchors_preset(Control.PRESET_FULL_RECT)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_theme_constant_override("separation", 0)
	btn.add_child(inner)

	# Artwork header
	var art_wrap := Control.new()
	art_wrap.custom_minimum_size = Vector2(0, 102)
	art_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(art_wrap)

	var art := HomeCardArt.new()
	art.art_id = art_id
	art.accent = accent
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art_wrap.add_child(art)

	# Floating top-left badge pill
	var pill := PanelContainer.new()
	pill.position = Vector2(10, 9)
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pill_sb := StyleBoxFlat.new()
	pill_sb.bg_color = accent.darkened(0.20)
	pill_sb.bg_color.a = 0.92
	pill_sb.corner_radius_top_left = 6
	pill_sb.corner_radius_top_right = 6
	pill_sb.corner_radius_bottom_left = 6
	pill_sb.corner_radius_bottom_right = 6
	pill_sb.content_margin_left = 8
	pill_sb.content_margin_right = 8
	pill_sb.content_margin_top = 3
	pill_sb.content_margin_bottom = 3
	pill.add_theme_stylebox_override("panel", pill_sb)
	var pill_lbl := _make_label(badge.to_upper(), 10, Color(0.98, 0.98, 0.96))
	pill_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(pill_lbl)
	art_wrap.add_child(pill)

	# Floating top-right type tag (COURSE vs GAME)
	var type_lbl := _make_label("COURSE" if is_course else "GAME", 10, Color(0.96, 0.98, 1.0, 0.90))
	type_lbl.anchor_left = 1.0
	type_lbl.anchor_right = 1.0
	type_lbl.offset_left = -64
	type_lbl.offset_right = -10
	type_lbl.offset_top = 10
	type_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	type_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art_wrap.add_child(type_lbl)

	# Card text body
	var txt_pad := MarginContainer.new()
	txt_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	txt_pad.add_theme_constant_override("margin_left", 12)
	txt_pad.add_theme_constant_override("margin_right", 12)
	txt_pad.add_theme_constant_override("margin_top", 8)
	txt_pad.add_theme_constant_override("margin_bottom", 8)
	inner.add_child(txt_pad)

	var txt_box := VBoxContainer.new()
	txt_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	txt_box.add_theme_constant_override("separation", 3)
	txt_pad.add_child(txt_box)

	var t_lbl := _make_label(title, 15, Color.WHITE)
	t_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	t_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	txt_box.add_child(t_lbl)

	var d_lbl := _make_label(desc, 12, Color(0.72, 0.82, 0.86))
	d_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d_lbl.max_lines_visible = 2
	d_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	d_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	txt_box.add_child(d_lbl)

	btn.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton:
			var mb := ev as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				_select_item(item)
				if mb.double_click:
					_on_play_pressed()
	)
	btn.pressed.connect(func():
		_select_item(item)
	)
	btn.set_meta("item_path", path)
	return btn


func _select_item(item: Dictionary) -> void:
	var prev_path: String = str(_selected_item.get("path", ""))
	var new_path: String = str(item.get("path", ""))
	var is_new_item: bool = (prev_path != new_path)
	_selected_item = item
	if is_new_item:
		_selected_tee_idx = 0
		_selected_sky_preset = str(item.get("default_sky", "morning"))

	_insp_art.art_id = str(item.get("art_id", "ruby_course"))
	_insp_art.accent = item.get("accent", Color(0.16, 0.44, 0.30))
	_insp_art.queue_redraw()

	var is_course: bool = (str(item.get("category", "courses")) == "courses")
	_insp_badge.text = "%s  •  %s" % ["GOLF COURSE" if is_course else "ARCADE GAME", str(item.get("badge", "")).to_upper()]
	_insp_title.text = str(item.get("title", "Course"))
	_insp_desc.text = str(item.get("description", ""))

	# Stat chips
	for c in _insp_stats_row.get_children():
		c.queue_free()
	var stats: Array = item.get("stats", [])
	for st in stats:
		var chip := _make_glass_panel(Color(0.08, 0.16, 0.21, 0.92), Color(0.28, 0.54, 0.50, 0.55), 8, 10, 5)
		chip.add_child(_make_label(str(st), 12, Color(0.86, 0.96, 0.92)))
		_insp_stats_row.add_child(chip)

	# Tee selector (when course provides tee_preview options)
	var tees: Array = item.get("tee_preview", [])
	_insp_tee_box.visible = not tees.is_empty()
	_rebuild_tee_pills(tees)

	# Sky preset selector (for Courses)
	_insp_sky_box.visible = is_course
	_rebuild_sky_pills()

	# Player count selector (for Multiplayer Games)
	var supports_mp: bool = bool(item.get("supports_multiplayer", false))
	_insp_players_box.visible = supports_mp
	_rebuild_player_pills()

	_btn_play_now.text = "TEE OFF   ▶" if is_course else "PLAY GAME   ▶"
	_refresh_card_selection_borders()


func _rebuild_tee_pills(tees: Array) -> void:
	for c in _insp_tee_row.get_children():
		c.queue_free()
	for i in range(tees.size()):
		var td: Dictionary = tees[i]
		var idx: int = i
		var active: bool = (idx == _selected_tee_idx)
		var t_col: Color = td.get("color", Color(0.16, 0.42, 0.80))
		var base_bg: Color = t_col.darkened(0.30) if active else Color(0.09, 0.15, 0.20)
		if active and t_col.get_luminance() > 0.72:
			base_bg = Color(0.36, 0.40, 0.44)
		var btn := _make_pill_btn(str(td.get("label", "Blue")), func():
			_selected_tee_idx = idx
			_rebuild_tee_pills(tees)
		, base_bg)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 11)
		_apply_btn_color(btn, base_bg, Color(1.0, 0.94, 0.56, 0.95) if active else Color(0.24, 0.38, 0.44, 0.45))
		_insp_tee_row.add_child(btn)


func _rebuild_sky_pills() -> void:
	for c in _insp_sky_row.get_children():
		c.queue_free()
	var sky_specs: Array = [
		{ "id": "morning", "label": "Morning" },
		{ "id": "noon", "label": "Midday" },
		{ "id": "golden", "label": "Golden Hour" },
	]
	for sky_item in sky_specs:
		var sd: Dictionary = sky_item
		var sid: String = str(sd["id"])
		var active: bool = (sid == _selected_sky_preset)
		var bg: Color = Color(0.16, 0.46, 0.36) if active else Color(0.09, 0.15, 0.20)
		var btn := _make_pill_btn(str(sd["label"]), func():
			_selected_sky_preset = sid
			_rebuild_sky_pills()
		, bg)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_apply_btn_color(btn, bg, Color(0.45, 0.96, 0.68, 0.90) if active else Color(0.24, 0.38, 0.44, 0.45))
		_insp_sky_row.add_child(btn)


func _rebuild_player_pills() -> void:
	for c in _insp_players_row.get_children():
		c.queue_free()
	for p in range(1, 5):
		var cnt: int = p
		var active: bool = (cnt == _selected_players)
		var bg: Color = Color(0.18, 0.48, 0.66) if active else Color(0.09, 0.15, 0.20)
		var btn := _make_pill_btn("%dP" % cnt, func():
			_selected_players = cnt
			_rebuild_player_pills()
		, bg)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 13)
		_apply_btn_color(btn, bg, Color(0.48, 0.90, 1.0, 0.95) if active else Color(0.24, 0.38, 0.44, 0.45))
		_insp_players_row.add_child(btn)


func _refresh_card_selection_borders() -> void:
	var sel_path: String = str(_selected_item.get("path", ""))
	for p_key in _card_buttons:
		var path: String = str(p_key)
		var btn: Button = _card_buttons[path] as Button
		var active: bool = (path == sel_path)
		var sb := btn.get_theme_stylebox("normal") as StyleBoxFlat
		if sb != null:
			sb.border_color = Color(0.42, 0.96, 0.68, 0.98) if active else Color(0.24, 0.42, 0.48, 0.55)
			sb.border_width_left = 2 if active else 1
			sb.border_width_right = 2 if active else 1
			sb.border_width_top = 2 if active else 1
			sb.border_width_bottom = 2 if active else 1
			sb.bg_color = Color(0.09, 0.18, 0.22, 0.98) if active else Color(0.06, 0.11, 0.15, 0.94)


func _on_play_pressed() -> void:
	if _selected_item.is_empty():
		return
	emit_signal("launch_requested", {
		"path": str(_selected_item.get("path", "")),
		"tee_index": _selected_tee_idx,
		"sky_preset": _selected_sky_preset,
		"players": _selected_players,
		"category": str(_selected_item.get("category", "courses")),
	})


func _make_glass_panel(bg: Color, border: Color, radius: int, pad_x: int, pad_y: int) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	p.add_theme_stylebox_override("panel", sb)
	return p


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l


func _make_pill_btn(label_text: String, cb: Callable, bg_col: Color) -> Button:
	var b := Button.new()
	b.text = label_text
	b.focus_mode = Control.FOCUS_NONE
	_apply_btn_color(b, bg_col, Color(0.45, 0.72, 0.64, 0.45))
	b.add_theme_font_size_override("font_size", 13)
	b.pressed.connect(cb)
	return b


func _apply_btn_color(b: Button, bg_col: Color, border_col: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.corner_radius_top_left = 8
	sb.corner_radius_top_right = 8
	sb.corner_radius_bottom_left = 8
	sb.corner_radius_bottom_right = 8
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 7
	sb.content_margin_bottom = 7
	b.add_theme_stylebox_override("normal", sb)
	var sb_h := sb.duplicate() as StyleBoxFlat
	sb_h.bg_color = bg_col.lightened(0.14)
	b.add_theme_stylebox_override("hover", sb_h)
	b.add_theme_stylebox_override("pressed", sb_h)
