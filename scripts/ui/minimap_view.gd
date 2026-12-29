extends Control
class_name MinimapView

## Renders a crisp overhead hole radar cached as an ImageTexture, overlaid with
## live ball position, pin location, aim line, carry circle, and wind arrow.

const CourseDataScript = preload("res://scripts/course/course_data.gd")

var course: CourseData
var _map_tex: ImageTexture
var _ball_xz: Vector2 = Vector2.ZERO
var _aim_yaw_rad: float = 0.0
var _carry_m: float = 150.0
var _show_aim: bool = true
var _car_grid_snapshot: Dictionary = {}
var _naval_fleet_snapshot: Array = []


func _ready() -> void:
	custom_minimum_size = Vector2(180, 240)


func set_car_grid_snapshot(snap: Dictionary) -> void:
	_car_grid_snapshot = snap
	queue_redraw()


func set_naval_fleet_snapshot(ships: Array) -> void:
	_naval_fleet_snapshot = ships
	queue_redraw()


func rebuild_for_hole(c: CourseData) -> void:
	course = c
	_car_grid_snapshot = {}
	_naval_fleet_snapshot = []
	if course == null:
		return

	var tex_w := 144
	var tex_h := 196
	var img := Image.create(tex_w, tex_h, false, Image.FORMAT_RGBA8)

	for py in range(tex_h):
		var v := float(py) / float(tex_h - 1)
		var wz := lerpf(course.bounds_min_z, course.bounds_max_z, v)
		for px in range(tex_w):
			var u := float(px) / float(tex_w - 1)
			var wx := lerpf(course.bounds_min_x, course.bounds_max_x, u)
			var surf := course.get_surface_at(wx, wz)
			var col: Color
			match surf:
				CourseDataScript.Surface.GREEN:
					col = Color(0.32, 0.78, 0.36)
				CourseDataScript.Surface.FRINGE:
					col = Color(0.24, 0.62, 0.28)
				CourseDataScript.Surface.FAIRWAY:
					col = Color(0.26, 0.56, 0.22)
				CourseDataScript.Surface.TEE:
					col = Color(0.34, 0.64, 0.28)
				CourseDataScript.Surface.BUNKER:
					col = Color(0.88, 0.80, 0.58)
				CourseDataScript.Surface.WATER:
					col = Color(0.14, 0.45, 0.72)
				CourseDataScript.Surface.OOB:
					col = Color(0.08, 0.14, 0.09)
				_:
					col = Color(0.14, 0.28, 0.13)
			img.set_pixel(px, py, col)

	_map_tex = ImageTexture.create_from_image(img)
	queue_redraw()


func update_state(ball_pos: Vector3, aim_yaw_rad: float, carry_m: float, show_aim: bool) -> void:
	_ball_xz = Vector2(ball_pos.x, ball_pos.z)
	_aim_yaw_rad = aim_yaw_rad
	_carry_m = carry_m
	_show_aim = show_aim
	queue_redraw()


func _world_to_ui(wx: float, wz: float) -> Vector2:
	if course == null:
		return Vector2.ZERO
	var u := (wx - course.bounds_min_x) / maxf(1.0, course.bounds_max_x - course.bounds_min_x)
	var v := (wz - course.bounds_min_z) / maxf(1.0, course.bounds_max_z - course.bounds_min_z)
	return Vector2(u * size.x, v * size.y)


func _draw() -> void:
	# Rounded frame background
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.06, 0.10, 0.09, 0.92), true)

	if _map_tex != null:
		draw_texture_rect(_map_tex, Rect2(Vector2(3, 3), size - Vector2(6, 6)), false)

	draw_rect(Rect2(Vector2.ZERO, size), Color(0.32, 0.52, 0.44, 0.75), false, 2.0)

	if course == null:
		return

	# Draw target pads (Target Shooting)
	for t in course.targets:
		var t_pt := _world_to_ui(float(t.get("x", 0.0)), float(t.get("z", 0.0)))
		var base_c := Color(str(t.get("color", "#ff5252")))
		draw_circle(t_pt, 7.5, base_c)
		draw_circle(t_pt, 4.5, Color.WHITE)
		draw_circle(t_pt, 2.2, Color(1.0, 0.88, 0.14))

	# Draw voxel building footprint (Voxel Demolition)
	if not course.voxel_building_spec.is_empty():
		var b_pt := _world_to_ui(float(course.voxel_building_spec.get("x", 0.0)), float(course.voxel_building_spec.get("z", -90.0)))
		draw_rect(Rect2(b_pt - Vector2(6, 6), Vector2(12, 12)), Color(0.86, 0.34, 0.24))
		draw_rect(Rect2(b_pt - Vector2(6, 6), Vector2(12, 12)), Color(1.0, 0.88, 0.24), false, 1.5)

	# Draw giant dartboard icon (Golf Darts)
	if not course.dartboard_spec.is_empty():
		var db_pt := _world_to_ui(float(course.dartboard_spec.get("x", 0.0)), float(course.dartboard_spec.get("z", -60.0)))
		draw_line(db_pt - Vector2(12, 0), db_pt + Vector2(12, 0), Color(0.95, 0.92, 0.82), 4.0)
		draw_circle(db_pt, 5.0, Color(0.88, 0.16, 0.16))
		draw_circle(db_pt, 2.2, Color(0.18, 0.78, 0.32))

	# Draw live 8x15 color-coded Car Smash lot + Power-Up markers + back GARAGE bar
	if not _car_grid_snapshot.is_empty():
		var g_cols: int = int(_car_grid_snapshot.get("cols", 8))
		var g_rows: int = int(_car_grid_snapshot.get("rows", 15))
		var g_cx: float = float(_car_grid_snapshot.get("center_x", 0.0))
		var g_fz: float = float(_car_grid_snapshot.get("front_z", -42.0))
		var g_cell_x: float = float(_car_grid_snapshot.get("cell_x", 3.5))
		var g_cell_z: float = float(_car_grid_snapshot.get("cell_z", 4.9))
		var g_gz: float = float(_car_grid_snapshot.get("garage_z", -116.0))
		var g_colors: PackedInt32Array = _car_grid_snapshot.get("colors", PackedInt32Array())
		var g_powerups: PackedInt32Array = _car_grid_snapshot.get("powerups", PackedInt32Array())
		var g_pal: Array = _car_grid_snapshot.get("palette", [])
		var hw: float = float(g_cols) * g_cell_x * 0.5

		# Dark asphalt pad backdrop
		var tl_lot := _world_to_ui(g_cx - hw - 2.0, g_gz)
		var br_lot := _world_to_ui(g_cx + hw + 2.0, g_fz + g_cell_z * 0.6)
		draw_rect(Rect2(tl_lot, br_lot - tl_lot), Color(0.12, 0.13, 0.16, 0.92), true)
		# Back GARAGE building bar
		var tl_gar := _world_to_ui(g_cx - hw - 4.0, g_gz - 10.5)
		var br_gar := _world_to_ui(g_cx + hw + 4.0, g_gz)
		draw_rect(Rect2(tl_gar, br_gar - tl_gar), Color(0.32, 0.36, 0.42), true)
		draw_line(Vector2(tl_gar.x, br_gar.y), Vector2(br_gar.x, br_gar.y), Color(0.86, 0.18, 0.16), 2.2)

		var dot_w: float = maxf(2.8, (br_lot.x - tl_lot.x) / float(g_cols) - 0.8)
		var dot_h: float = maxf(2.8, (br_lot.y - tl_lot.y) / float(g_rows) - 0.8)
		for r in range(g_rows):
			for c in range(g_cols):
				var idx: int = r * g_cols + c
				if idx >= g_colors.size():
					continue
				var cid: int = g_colors[idx]
				if cid < 0 or cid >= g_pal.size():
					continue
				var pu_id: int = g_powerups[idx] if idx < g_powerups.size() else 0
				var wx: float = g_cx - hw + (float(c) + 0.5) * g_cell_x
				var wz: float = g_fz - float(r) * g_cell_z
				var pt := _world_to_ui(wx, wz)
				var cell_rect := Rect2(pt - Vector2(dot_w * 0.5, dot_h * 0.5), Vector2(dot_w, dot_h))
				if pu_id == 1:
					# Bomb 3x3 car: dark body + glowing red-orange border & hot core dot
					draw_rect(cell_rect, Color(0.10, 0.10, 0.12), true)
					draw_rect(cell_rect, Color(1.0, 0.32, 0.12), false, 1.4)
					draw_circle(pt, maxf(1.4, minf(dot_w, dot_h) * 0.32), Color(1.0, 0.55, 0.12))
				elif pu_id == 2:
					# Rainbow Wild car: bright cyan fill + crisp white border
					draw_rect(cell_rect, Color(0.28, 0.94, 1.0), true)
					draw_rect(cell_rect, Color(1.0, 1.0, 1.0), false, 1.2)
				elif pu_id == 3:
					# 2X Gold multiplier car: brilliant gold + white highlight
					draw_rect(cell_rect, Color(1.0, 0.84, 0.16), true)
					draw_rect(cell_rect, Color(1.0, 0.98, 0.78), false, 1.2)
				else:
					var car_col: Color = g_pal[cid]
					draw_rect(cell_rect, car_col, true)

	# Draw live Naval Strike warships on the ocean radar
	if not _naval_fleet_snapshot.is_empty():
		var px_per_m_x: float = size.x / maxf(1.0, course.bounds_max_x - course.bounds_min_x)
		var px_per_m_z: float = size.y / maxf(1.0, course.bounds_max_z - course.bounds_min_z)
		for sh_item in _naval_fleet_snapshot:
			var sh: Dictionary = sh_item
			var sx: float = float(sh.get("x", 0.0))
			var sz: float = float(sh.get("z", -100.0))
			var yaw: float = float(sh.get("yaw", 0.0))
			var half_l: float = maxf(4.5, float(sh.get("length", 18.0)) * 0.5 * px_per_m_x)
			var half_w: float = maxf(2.4, float(sh.get("width", 5.5)) * 0.5 * px_per_m_z)
			var hp: int = int(sh.get("hp", 1))
			var max_hp: int = int(sh.get("max_hp", 1))
			var is_sinking: bool = bool(sh.get("sinking", false))
			var sc: Color = Color(0.92, 0.96, 1.0)
			if is_sinking:
				sc = Color(1.0, 0.25, 0.15, 0.65)
			elif hp == 1:
				sc = Color(1.0, 0.36, 0.28)
			elif hp < max_hp:
				sc = Color(1.0, 0.84, 0.24)
			var center_pt := _world_to_ui(sx, sz)
			var fwd := Vector2(cos(yaw), -sin(yaw))
			var right := Vector2(-fwd.y, fwd.x)
			var hull_poly := PackedVector2Array([
				center_pt + fwd * (half_l * 1.15),
				center_pt + fwd * (half_l * 0.45) + right * half_w,
				center_pt - fwd * half_l + right * (half_w * 0.85),
				center_pt - fwd * half_l - right * (half_w * 0.85),
				center_pt + fwd * (half_l * 0.45) - right * half_w,
			])
			draw_colored_polygon(hull_poly, sc)
			draw_polyline(hull_poly, Color(0.05, 0.08, 0.12), 1.1, true)

	# Draw Mario warp pipes
	for p in course.pipes:
		var p_pt := _world_to_ui(float(p.get("x", 0.0)), float(p.get("z", 0.0)))
		draw_circle(p_pt, 3.2, Color(0.10, 0.84, 0.22))

	# Draw aim line and expected carry dot
	var ball_pt := _world_to_ui(_ball_xz.x, _ball_xz.y)
	if _show_aim:
		var fwd := Vector2(sin(_aim_yaw_rad), -cos(_aim_yaw_rad))
		var target_xz := _ball_xz + fwd * _carry_m
		var target_pt := _world_to_ui(target_xz.x, target_xz.y)
		draw_line(ball_pt, target_pt, Color(1.0, 0.92, 0.35, 0.85), 2.0, true)
		draw_circle(target_pt, 4.0, Color(1.0, 0.92, 0.35, 0.95))

	# Draw pin flag (only when mode uses cup & pin)
	if course.uses_cup_and_pin():
		var pin_pt := _world_to_ui(course.pin_pos_2d.x, course.pin_pos_2d.y)
		draw_line(pin_pt, pin_pt + Vector2(0, -11), Color.WHITE, 1.8)
		var flag_pts := PackedVector2Array([
			pin_pt + Vector2(0, -11),
			pin_pt + Vector2(8, -8),
			pin_pt + Vector2(0, -5),
		])
		draw_colored_polygon(flag_pts, Color(0.92, 0.20, 0.20))
		draw_circle(pin_pt, 2.5, Color(0.08, 0.08, 0.08))

	# Draw golf ball dot
	draw_circle(ball_pt, 4.5, Color(0.05, 0.08, 0.10))
	draw_circle(ball_pt, 3.2, Color.WHITE)
