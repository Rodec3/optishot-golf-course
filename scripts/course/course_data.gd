extends RefCounted
class_name CourseData

## Data-driven golf course & mini-game loader and deterministic terrain/surface query engine.
## Supports themes: "realistic", "voxel" (Minecraft-style), "arcade" (Mario-style)
## Supports modes: "stroke_play", "target_range", "closest_to_pin", "long_drive", "voxel_demolition"

enum Surface {
	TEE,
	FAIRWAY,
	FRINGE,
	GREEN,
	ROUGH,
	BUNKER,
	WATER,
	OOB,
}

const YARDS_PER_METER := 1.0936133
const METERS_PER_YARD := 0.9144

var course_name: String = "Pinecrest Links"
var subtitle: String = ""
var theme: String = "realistic"
var biome: String = "alpine"
var mode: String = "stroke_play"
var shots_per_round: int = 10
var target_score: int = 200
var stimpmeter: float = 10.5
var default_environment: String = "morning"
var tee_sets: Array = []
var active_tee_index: int = 0
var holes: Array = []

var active_hole_index: int = 0
var active_hole: Dictionary = {}

# Cached active-hole geometry for fast physics and mesh queries
var bounds_min_x: float = -120.0
var bounds_max_x: float = 120.0
var bounds_min_z: float = -400.0
var bounds_max_z: float = 45.0
var water_level: float = -4.0

var tee_pos_2d: Vector2 = Vector2.ZERO
var aim_target_2d: Vector2 = Vector2(0.0, -200.0)
var pin_pos_2d: Vector2 = Vector2(0.0, -300.0)

var wind_speed_mph: float = 5.0
var wind_direction_deg: float = 0.0

var elevation_features: Array = []
var fairway_path: Array = []
var bunkers: Array = []
var water_hazards: Array = []
var tree_zones: Array = []

# Theme & mini-game extras
var pipes: Array = []
var aerial_rings: Array = []
var targets: Array = []
var voxel_building_spec: Dictionary = {}
var dartboard_spec: Dictionary = {}
var car_grid_spec: Dictionary = {}
var naval_fleet_spec: Dictionary = {}
var long_drive_grid_half_width_m: float = 25.5

var tee_box_center: Vector2 = Vector2.ZERO
var tee_box_half_size: Vector2 = Vector2(7.0, 9.0)
var tee_box_cos: float = 1.0
var tee_box_sin: float = 0.0
var tee_box_rot_rad: float = 0.0

var green_center: Vector2 = Vector2(0.0, -300.0)
var green_radius: Vector2 = Vector2(16.0, 14.0)
var green_cos: float = 1.0
var green_sin: float = 0.0
var green_fringe_width: float = 2.4
var green_base_height: float = 0.0

var tree_colliders: Array = []


func load_from_file(path: String) -> bool:
	if not FileAccess.file_exists(path):
		push_error("CourseData: File not found: %s" % path)
		return false

	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("CourseData: Failed to open: %s" % path)
		return false

	var text := file.get_as_text()
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("CourseData: Invalid JSON in %s" % path)
		return false

	course_name = str(parsed.get("course_name", "Custom Course"))
	subtitle = str(parsed.get("subtitle", ""))
	theme = str(parsed.get("theme", "realistic")).to_lower()
	biome = str(parsed.get("biome", "alpine")).to_lower()
	mode = str(parsed.get("mode", "stroke_play")).to_lower()
	shots_per_round = int(parsed.get("shots_per_round", 10))
	target_score = int(parsed.get("target_score", 200))
	stimpmeter = float(parsed.get("stimpmeter", 10.5))
	default_environment = str(parsed.get("default_environment", "morning"))
	tee_sets = parsed.get("tee_sets", [])
	active_tee_index = 0
	holes = parsed.get("holes", [])

	if holes.is_empty():
		push_error("CourseData: No holes found in %s" % path)
		return false

	select_hole(0)
	return true


func get_hole_count() -> int:
	return holes.size()


func uses_cup_and_pin() -> bool:
	return mode in ["stroke_play", "closest_to_pin"]


func has_tee_sets() -> bool:
	return tee_sets.size() > 1


func get_active_tee_set() -> Dictionary:
	if tee_sets.is_empty():
		return {}
	return tee_sets[clampi(active_tee_index, 0, tee_sets.size() - 1)]


func get_active_tee_id() -> String:
	return str(get_active_tee_set().get("id", ""))


func get_active_tee_name() -> String:
	return str(get_active_tee_set().get("name", ""))


func get_active_tee_color() -> Color:
	var ts: Dictionary = get_active_tee_set()
	var col_arr: Array = ts.get("color", [])
	if col_arr.size() >= 3:
		return Color(float(col_arr[0]), float(col_arr[1]), float(col_arr[2]))
	return Color(0.92, 0.76, 0.24)


func get_hole_yardage(index: int) -> int:
	if index < 0 or index >= holes.size():
		return 350
	var h: Dictionary = holes[index]
	var tid: String = get_active_tee_id()
	if not tid.is_empty():
		var ty: Dictionary = h.get("tee_yardages", {})
		if ty.has(tid):
			return int(ty[tid])
	return int(h.get("yardage", 350))


func get_total_yardage() -> int:
	var total: int = 0
	for i in range(holes.size()):
		total += get_hole_yardage(i)
	return total


func cycle_tee_set() -> void:
	if tee_sets.size() <= 1:
		return
	active_tee_index = (active_tee_index + 1) % tee_sets.size()
	select_hole(active_hole_index)


func select_hole(index: int) -> void:
	if holes.is_empty():
		return
	active_hole_index = clampi(index, 0, holes.size() - 1)
	active_hole = holes[active_hole_index]

	var b: Dictionary = active_hole.get("bounds", {})
	bounds_min_x = float(b.get("min_x", -130.0))
	bounds_max_x = float(b.get("max_x", 130.0))
	bounds_min_z = float(b.get("min_z", -420.0))
	bounds_max_z = float(b.get("max_z", 45.0))
	water_level = float(active_hole.get("water_level", -4.0))

	var t: Array = active_hole.get("tee", [0.0, 0.0])
	var base_tee := Vector2(float(t[0]), float(t[1]))
	tee_pos_2d = base_tee

	var a: Array = active_hole.get("aim_target", [0.0, -200.0])
	aim_target_2d = Vector2(float(a[0]), float(a[1]))

	var p: Array = active_hole.get("pin", [0.0, -320.0])
	pin_pos_2d = Vector2(float(p[0]), float(p[1]))

	var w: Dictionary = active_hole.get("wind", {})
	wind_speed_mph = float(w.get("speed_mph", 5.0))
	wind_direction_deg = float(w.get("direction_deg", 0.0))

	elevation_features = active_hole.get("elevation_features", [])
	fairway_path = active_hole.get("fairway_path", [])
	bunkers = active_hole.get("bunkers", [])
	water_hazards = active_hole.get("water_hazards", [])
	tree_zones = active_hole.get("tree_zones", [])

	pipes = active_hole.get("pipes", [])
	aerial_rings = active_hole.get("aerial_rings", [])
	targets = active_hole.get("targets", [])
	voxel_building_spec = active_hole.get("voxel_building", {})
	dartboard_spec = active_hole.get("dartboard", {})
	car_grid_spec = active_hole.get("car_grid", {})
	naval_fleet_spec = active_hole.get("naval_fleet", {})
	long_drive_grid_half_width_m = float(active_hole.get("long_drive_grid_half_width_m", 25.5))

	var tb: Dictionary = active_hole.get("tee_box", {})
	var tbc: Array = tb.get("center", [tee_pos_2d.x, tee_pos_2d.y])
	var tbs: Array = tb.get("size", [14.0, 16.0])
	tee_box_center = Vector2(float(tbc[0]), float(tbc[1]))
	tee_box_half_size = Vector2(float(tbs[0]) * 0.5, float(tbs[1]) * 0.5)
	tee_box_rot_rad = deg_to_rad(float(tb.get("rotation_deg", 0.0)))
	tee_box_cos = cos(-tee_box_rot_rad)
	tee_box_sin = sin(-tee_box_rot_rad)

	# Apply active tee-set offset (e.g. Blue -> White -> Red tees on real scorecard courses)
	var tid: String = get_active_tee_id()
	if not tid.is_empty():
		var tpos_map: Dictionary = active_hole.get("tee_positions", {})
		if tpos_map.has(tid):
			var tp_arr: Array = tpos_map[tid]
			var new_tee := Vector2(float(tp_arr[0]), float(tp_arr[1]))
			var delta_v := new_tee - base_tee
			tee_pos_2d = new_tee
			tee_box_center += delta_v
		else:
			var ty_map: Dictionary = active_hole.get("tee_yardages", {})
			if ty_map.has(tid):
				var base_yd: float = float(active_hole.get("yardage", 350))
				var sel_yd: float = float(ty_map[tid])
				var shift_m: float = (base_yd - sel_yd) * METERS_PER_YARD
				if absf(shift_m) > 0.5:
					var aim_dir := aim_target_2d - base_tee
					if aim_dir.length_squared() < 16.0:
						aim_dir = pin_pos_2d - base_tee
					if aim_dir.length_squared() > 1.0:
						var shift_v := aim_dir.normalized() * shift_m
						tee_pos_2d = base_tee + shift_v
						tee_box_center += shift_v

	var gr: Dictionary = active_hole.get("green", {})
	var gc: Array = gr.get("center", [pin_pos_2d.x, pin_pos_2d.y])
	green_center = Vector2(float(gc[0]), float(gc[1]))
	green_radius = Vector2(float(gr.get("radius_x", 16.0)), float(gr.get("radius_z", 14.0)))
	var g_rot := deg_to_rad(float(gr.get("rotation_deg", 0.0)))
	green_cos = cos(-g_rot)
	green_sin = sin(-g_rot)
	green_fringe_width = float(gr.get("fringe_width", 2.4))
	green_base_height = _raw_macro_height(green_center.x, green_center.y)
	if not water_hazards.is_empty():
		green_base_height = maxf(green_base_height, water_level + 1.35)

	_generate_tree_colliders()


func get_tee_position_3d() -> Vector3:
	return Vector3(tee_pos_2d.x, get_height_at(tee_pos_2d.x, tee_pos_2d.y), tee_pos_2d.y)


func get_pin_position_3d() -> Vector3:
	return Vector3(pin_pos_2d.x, get_height_at(pin_pos_2d.x, pin_pos_2d.y), pin_pos_2d.y)


func get_aim_target_3d() -> Vector3:
	return Vector3(aim_target_2d.x, get_height_at(aim_target_2d.x, aim_target_2d.y), aim_target_2d.y)


func get_wind_vector_mps() -> Vector3:
	var mps := wind_speed_mph * 0.44704
	var rad := deg_to_rad(wind_direction_deg)
	return Vector3(sin(rad) * mps, 0.0, -cos(rad) * mps)


func get_height_at(x: float, z: float) -> float:
	var h := _get_smooth_height_at(x, z)

	# In Voxel (Minecraft) mode, step surrounding hills/cliffs into crisp 1.4m blocky terraces
	# while keeping the putting green, tee pad, and car lot smooth!
	if theme == "voxel":
		var g_nd := _green_normalized_dist(x, z)
		var tee_sd := _tee_box_signed_dist(x, z)
		var fw_sd := _fairway_signed_dist(x, z)
		var in_building_pad := false
		if not voxel_building_spec.is_empty():
			var bx := float(voxel_building_spec.get("x", 0.0))
			var bz := float(voxel_building_spec.get("z", -90.0))
			if Vector2(x - bx, z - bz).length() < 16.0:
				in_building_pad = true
		var in_car_lot := (_car_grid_pad_signed_dist(x, z) < 3.0)

		if g_nd > 1.2 and tee_sd > 3.0 and not in_building_pad and not in_car_lot:
			var step_h := 1.4 if fw_sd > 2.0 else 0.7
			var quantized: float = roundf(h / step_h) * step_h
			var blend := clampf((g_nd - 1.2) / 0.35, 0.0, 1.0)
			h = lerpf(h, quantized, blend)
		elif in_building_pad:
			# Level foundation pad directly under the voxel building
			h = _raw_macro_height(float(voxel_building_spec.get("x", 0.0)), float(voxel_building_spec.get("z", -90.0)))

	return h


func _car_grid_pad_signed_dist(x: float, z: float) -> float:
	if car_grid_spec.is_empty():
		return 999.0
	var cx: float = float(car_grid_spec.get("x", 0.0))
	var fz: float = float(car_grid_spec.get("front_z", -42.0))
	var g_cols: int = int(car_grid_spec.get("cols", 8))
	var g_rows: int = int(car_grid_spec.get("rows", 15))
	var g_cx: float = float(car_grid_spec.get("cell_x", 3.5))
	var g_cz: float = float(car_grid_spec.get("cell_z", 4.9))
	var half_w: float = float(g_cols) * g_cx * 0.5 + 8.5
	var z_max: float = fz + 5.0
	var z_min: float = fz - float(g_rows) * g_cz - 22.0
	var dx: float = absf(x - cx) - half_w
	var z_mid: float = (z_max + z_min) * 0.5
	var z_half: float = (z_max - z_min) * 0.5
	var dz: float = absf(z - z_mid) - z_half
	return maxf(dx, dz)


func _get_smooth_height_at(x: float, z: float) -> float:
	var h: float = 0.0

	for feat in elevation_features:
		var fx: float = float(feat.get("x", 0.0))
		var fz: float = float(feat.get("z", 0.0))
		var rx: float = maxf(1.0, float(feat.get("radius_x", 20.0)))
		var rz: float = maxf(1.0, float(feat.get("radius_z", 20.0)))
		var fh: float = float(feat.get("height", 0.0))
		var dx := (x - fx) / rx
		var dz := (z - fz) / rz
		var d2 := dx * dx + dz * dz
		if d2 < 9.0:
			h += fh * exp(-d2 * 1.15)

	var undulation := (
		sin(x * 0.031 + z * 0.019) * 0.48
		+ cos(x * 0.023 - z * 0.037) * 0.40
		+ sin((x + z) * 0.055) * 0.18
	)

	var tee_dist := _tee_box_signed_dist(x, z)
	var tee_flat_factor := clampf((tee_dist + 2.0) / 8.0, 0.0, 1.0)
	var green_norm_dist := _green_normalized_dist(x, z)
	var green_damp := clampf((green_norm_dist - 0.85) / 0.45, 0.18, 1.0)

	# Keep target range / long drive / demolition / car grid range floor cleaner and flatter
	var mode_damp := 0.35 if mode in ["target_range", "long_drive", "voxel_demolition", "car_grid"] else 1.0
	h += undulation * tee_flat_factor * green_damp * mode_damp

	for b in bunkers:
		var nd := _ellipse_normalized_dist(x, z, b)
		if nd < 1.25:
			var t := clampf(1.0 - nd / 1.25, 0.0, 1.0)
			h -= 0.55 * t * t

	if tee_dist < 4.5:
		var center_h := _raw_macro_height(tee_box_center.x, tee_box_center.y)
		var blend := clampf((tee_dist + 0.5) / 5.0, 0.0, 1.0)
		blend = blend * blend * (3.0 - 2.0 * blend)
		h = lerpf(center_h, h, blend)

	# USGA-grade putting green leveling: shields the putting surface & fringe collar from steep
	# surrounding ridge/pond/bunker slopes while preserving subtle, fair 0.8%-1.8% putting contours!
	if uses_cup_and_pin() and green_norm_dist < 1.66:
		var gx: float = x - green_center.x
		var gz: float = z - green_center.y
		var phase: float = float(active_hole_index) * 1.65 + 0.4
		var subtle_contour: float = -gz * 0.010 + sin(gx * 0.13 + phase) * 0.065 + cos(gz * 0.12 - phase) * 0.045
		var target_green_h: float = green_base_height + subtle_contour
		var g_blend: float = clampf((green_norm_dist - 1.14) / 0.52, 0.0, 1.0)
		g_blend = g_blend * g_blend * (3.0 - 2.0 * g_blend)
		h = lerpf(target_green_h, h, g_blend)

	# Level flat asphalt pad for Car Smash 8x15 parking lot and back GARAGE building
	if not car_grid_spec.is_empty():
		var lot_sd: float = _car_grid_pad_signed_dist(x, z)
		if lot_sd < 10.0:
			var lot_blend: float = clampf(lot_sd / 10.0, 0.0, 1.0)
			lot_blend = lot_blend * lot_blend * (3.0 - 2.0 * lot_blend)
			h = lerpf(0.0, h, lot_blend)

	return h


func _raw_macro_height(x: float, z: float) -> float:
	var h: float = 0.0
	for feat in elevation_features:
		var fx: float = float(feat.get("x", 0.0))
		var fz: float = float(feat.get("z", 0.0))
		var rx: float = maxf(1.0, float(feat.get("radius_x", 20.0)))
		var rz: float = maxf(1.0, float(feat.get("radius_z", 20.0)))
		var fh: float = float(feat.get("height", 0.0))
		var dx := (x - fx) / rx
		var dz := (z - fz) / rz
		var d2 := dx * dx + dz * dz
		if d2 < 9.0:
			h += fh * exp(-d2 * 1.15)
	return h


func get_normal_at(x: float, z: float, eps: float = 0.35) -> Vector3:
	var h_l := get_height_at(x - eps, z)
	var h_r := get_height_at(x + eps, z)
	var h_d := get_height_at(x, z - eps)
	var h_u := get_height_at(x, z + eps)
	var dh_dx := (h_r - h_l) / (2.0 * eps)
	var dh_dz := (h_u - h_d) / (2.0 * eps)
	return Vector3(-dh_dx, 1.0, -dh_dz).normalized()


func get_surface_at(x: float, z: float) -> int:
	var margin := 8.0
	if x < bounds_min_x + margin or x > bounds_max_x - margin or z < bounds_min_z + margin or z > bounds_max_z - margin:
		return Surface.OOB

	if not water_hazards.is_empty():
		for wh in water_hazards:
			if _ellipse_normalized_dist(x, z, wh) <= 1.0:
				return Surface.WATER
		if get_height_at(x, z) <= water_level + 0.04:
			return Surface.WATER

	var g_dist := _green_normalized_dist(x, z)
	if g_dist <= 1.0:
		return Surface.GREEN
	var avg_r := (green_radius.x + green_radius.y) * 0.5
	if g_dist <= 1.0 + green_fringe_width / maxf(1.0, avg_r):
		return Surface.FRINGE

	for b in bunkers:
		if _ellipse_normalized_dist(x, z, b) <= 1.0:
			return Surface.BUNKER

	if _tee_box_signed_dist(x, z) <= 0.0:
		return Surface.TEE

	if _fairway_signed_dist(x, z) <= 0.0:
		return Surface.FAIRWAY

	return Surface.ROUGH


func get_surface_name(surface_id: int) -> String:
	match surface_id:
		Surface.TEE: return "Tee"
		Surface.FAIRWAY: return "Fairway"
		Surface.FRINGE: return "Fringe"
		Surface.GREEN: return "Green"
		Surface.ROUGH: return "Rough"
		Surface.BUNKER: return "Bunker"
		Surface.WATER: return "Water"
		Surface.OOB: return "Out of Bounds"
		_: return "Rough"


func get_splat_weights(x: float, z: float) -> Color:
	var fw_d := _fairway_signed_dist(x, z)
	var w_fairway := clampf(1.0 - (fw_d + 0.6) / 2.2, 0.0, 1.0)

	var avg_r := (green_radius.x + green_radius.y) * 0.5
	var g_dist_m := (_green_normalized_dist(x, z) - 1.0) * avg_r
	var w_green := clampf(1.0 - (g_dist_m + 0.25) / 0.85, 0.0, 1.0)
	var w_fringe := clampf(1.0 - absf(g_dist_m - green_fringe_width * 0.5) / (green_fringe_width * 0.65), 0.0, 1.0) * (1.0 - w_green)

	var w_bunker := 0.0
	for b in bunkers:
		var br := (float(b.get("radius_x", 6.0)) + float(b.get("radius_z", 6.0))) * 0.5
		var bd_m := (_ellipse_normalized_dist(x, z, b) - 1.0) * br
		var wb := clampf(1.0 - (bd_m + 0.2) / 1.1, 0.0, 1.0)
		w_bunker = maxf(w_bunker, wb)

	w_fairway *= (1.0 - w_bunker * 0.9)
	return Color(w_fairway, w_green, w_bunker, w_fringe)


func evaluate_target_hit(pos_3d: Vector3) -> Dictionary:
	## For Target Shooting mode: checks whether a landed ball scored on any bullseye target.
	for t in targets:
		var tx := float(t.get("x", 0.0))
		var tz := float(t.get("z", 0.0))
		var dist := Vector2(pos_3d.x - tx, pos_3d.z - tz).length()
		var outer_r := float(t.get("outer_radius", 10.0))
		if dist <= outer_r:
			var mid_r := float(t.get("mid_radius", 5.5))
			var inner_r := float(t.get("inner_radius", 2.2))
			var mult := float(t.get("multiplier", 1.0))
			var ring_name := "Outer Ring"
			var base_pts := 25
			if dist <= inner_r:
				ring_name = "BULLSEYE!"
				base_pts = 100
			elif dist <= mid_r:
				ring_name = "Middle Ring"
				base_pts = 50
			return {
				"hit": true,
				"target_id": str(t.get("id", "")),
				"target_label": str(t.get("label", "")),
				"ring_name": ring_name,
				"points": int(round(float(base_pts) * mult)),
				"distance_from_center_ft": dist * 3.28084,
			}
	return { "hit": false, "points": 0 }


func _tee_box_signed_dist(x: float, z: float) -> float:
	var dx := x - tee_box_center.x
	var dz := z - tee_box_center.y
	var lx := dx * tee_box_cos - dz * tee_box_sin
	var lz := dx * tee_box_sin + dz * tee_box_cos
	var qx := absf(lx) - tee_box_half_size.x
	var qz := absf(lz) - tee_box_half_size.y
	var outside := Vector2(maxf(qx, 0.0), maxf(qz, 0.0)).length()
	var inside := minf(maxf(qx, qz), 0.0)
	return outside + inside


func _green_normalized_dist(x: float, z: float) -> float:
	var dx := x - green_center.x
	var dz := z - green_center.y
	var lx := (dx * green_cos - dz * green_sin) / maxf(1.0, green_radius.x)
	var lz := (dx * green_sin + dz * green_cos) / maxf(1.0, green_radius.y)
	var ang := atan2(lz, lx)
	var organic := 1.0 if theme == "voxel" else (1.0 + 0.07 * sin(ang * 2.0 + 0.8) + 0.045 * cos(ang * 3.0 - 0.5))
	return sqrt(lx * lx + lz * lz) / organic


func _ellipse_normalized_dist(x: float, z: float, shape: Dictionary) -> float:
	var c: Array = shape.get("center", [0.0, 0.0])
	var rx := maxf(1.0, float(shape.get("radius_x", 6.0)))
	var rz := maxf(1.0, float(shape.get("radius_z", 6.0)))
	var rot := deg_to_rad(float(shape.get("rotation_deg", 0.0)))
	var dx := x - float(c[0])
	var dz := z - float(c[1])
	var cr := cos(-rot)
	var sr := sin(-rot)
	var lx := (dx * cr - dz * sr) / rx
	var lz := (dx * sr + dz * cr) / rz
	if theme == "voxel":
		# Crisp boxy/rounded-square shapes for voxel bunkers & lakes
		return maxf(absf(lx), absf(lz))
	var ang := atan2(lz, lx)
	var organic := 1.0 + 0.09 * sin(ang * 2.0 + float(c[0]) * 0.1) + 0.05 * cos(ang * 3.0)
	return sqrt(lx * lx + lz * lz) / organic


func _fairway_signed_dist(x: float, z: float) -> float:
	if fairway_path.size() < 2:
		return 999.0

	var p := Vector2(x, z)
	var min_sd := 999.0
	for i in range(fairway_path.size() - 1):
		var a_dict: Dictionary = fairway_path[i]
		var b_dict: Dictionary = fairway_path[i + 1]
		var a := Vector2(float(a_dict.get("x", 0.0)), float(a_dict.get("z", 0.0)))
		var b := Vector2(float(b_dict.get("x", 0.0)), float(b_dict.get("z", 0.0)))
		var wa := float(a_dict.get("width", 20.0))
		var wb := float(b_dict.get("width", 20.0))

		var ab := b - a
		var ab_len2 := ab.length_squared()
		var t := 0.0
		if ab_len2 > 0.0001:
			t = clampf((p - a).dot(ab) / ab_len2, 0.0, 1.0)
		var closest := a + ab * t
		var half_w := lerpf(wa, wb, t)
		var edge_wave := 0.0 if theme == "voxel" else sin(closest.y * 0.045 + closest.x * 0.03) * 1.4
		var sd := p.distance_to(closest) - (half_w + edge_wave)
		min_sd = minf(min_sd, sd)
	return min_sd


func _generate_tree_colliders() -> void:
	tree_colliders.clear()
	var rng := RandomNumberGenerator.new()

	for zone in tree_zones:
		var zx := float(zone.get("x", 0.0))
		var zz := float(zone.get("z", 0.0))
		var zrad := float(zone.get("radius", 30.0))
		var count := int(zone.get("count", 20))
		rng.seed = int(zone.get("seed", 1))

		var attempts := 0
		var placed := 0
		while placed < count and attempts < count * 6:
			attempts += 1
			var angle := rng.randf() * TAU
			var dist := sqrt(rng.randf()) * zrad
			var tx := zx + cos(angle) * dist
			var tz := zz + sin(angle) * dist

			if not _is_valid_tree_spot(tx, tz):
				continue

			var min_dist_sq: float = 18.0 if (theme == "realistic" and biome == "escarpment") else 24.0
			var too_close := false
			for existing in tree_colliders:
				var ep: Vector3 = existing["pos"]
				if Vector2(tx - ep.x, tz - ep.z).length_squared() < min_dist_sq:
					too_close = true
					break
			if too_close:
				continue

			var h := get_height_at(tx, tz)
			var scale_f := rng.randf_range(0.80, 1.44)
			var kind := "pine"
			if theme == "voxel":
				kind = "voxel_tree"
			elif theme == "arcade":
				kind = "mushroom" if rng.randf() < 0.45 else "lollipop"
			elif biome == "escarpment":
				var r_sp: float = rng.randf()
				if r_sp < 0.36:
					kind = "maple"
				elif r_sp < 0.58:
					kind = "birch"
				elif r_sp < 0.74:
					kind = "oak"
				else:
					kind = "pine"
			else:
				kind = "oak" if rng.randf() < 0.25 else "pine"

			tree_colliders.append({
				"pos": Vector3(tx, h, tz),
				"scale": scale_f,
				"rotation": rng.randf() * TAU,
				"trunk_r": 0.48 * scale_f,
				"canopy_r": 3.0 * scale_f,
				"height": 12.0 * scale_f,
				"kind": kind,
				"tint": rng.randf_range(0.84, 1.16),
			})
			placed += 1


func _is_valid_tree_spot(x: float, z: float) -> bool:
	if x < bounds_min_x + 12.0 or x > bounds_max_x - 12.0 or z < bounds_min_z + 12.0 or z > bounds_max_z - 12.0:
		return false
	if _tee_box_signed_dist(x, z) < 12.0:
		return false
	var tpos_map: Dictionary = active_hole.get("tee_positions", {})
	for t_key in tpos_map:
		var tp_arr: Array = tpos_map[t_key]
		if Vector2(x - float(tp_arr[0]), z - float(tp_arr[1])).length() < 13.5:
			return false
	if _fairway_signed_dist(x, z) < 7.0:
		return false
	if _green_normalized_dist(x, z) < 1.55:
		return false
	for b in bunkers:
		if _ellipse_normalized_dist(x, z, b) < 1.55:
			return false
	for wh in water_hazards:
		if _ellipse_normalized_dist(x, z, wh) < 1.25:
			return false
	for p in pipes:
		if Vector2(x - float(p.get("x", 0.0)), z - float(p.get("z", 0.0))).length() < 9.0:
			return false
	for tg in targets:
		if Vector2(x - float(tg.get("x", 0.0)), z - float(tg.get("z", 0.0))).length() < float(tg.get("outer_radius", 10.0)) + 8.0:
			return false
	if not voxel_building_spec.is_empty():
		var bx := float(voxel_building_spec.get("x", 0.0))
		var bz := float(voxel_building_spec.get("z", -90.0))
		if Vector2(x - bx, z - bz).length() < 22.0:
			return false
	if not dartboard_spec.is_empty():
		var dbx := float(dartboard_spec.get("x", 0.0))
		var dbz := float(dartboard_spec.get("z", -65.0))
		if Vector2(x - dbx, z - dbz).length() < 20.0:
			return false
	if not car_grid_spec.is_empty():
		if _car_grid_pad_signed_dist(x, z) < 7.0:
			return false
	if not water_hazards.is_empty() and get_height_at(x, z) < water_level + 0.65:
		return false
	return true
