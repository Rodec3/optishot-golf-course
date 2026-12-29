extends Node3D
class_name CarGridArena

## 10x20 Car Grid Chain-Reaction Demolition Arena:
## - 10 wide x 20 deep parking lot packed with randomly 5-colored stylized 3D cars
## - Large industrial garage building & animated segmented roll-up garage door at the back
## - Swept ball collision detonates the impacted car and travels in BFS waves across all
##   matching-color adjacent cars in ANY direction (8-way: orthogonal + diagonal)
## - Fireball bursts, flying gravity debris, floating combo popups, and flashing garage beacons
## - After the chain explosion, the back garage door rolls open, surviving cars pull forward,
##   and new randomly colored cars drive out of the garage to refill all empty rows/slots!

signal grid_changed()
signal refill_started(garage_focus: Vector3)
signal sequence_completed()

enum ArenaState {
	IDLE,
	EXPLODING,
	DOOR_OPENING,
	REFILLING,
	DOOR_CLOSING,
}

const PbrMetalPaintShader = preload("res://shaders/pbr_metal_paint.gdshader")

const COLOR_NAMES: PackedStringArray = ["Red", "Blue", "Yellow", "Green", "Purple"]
const CAR_PALETTE: Array[Color] = [
	Color(0.76, 0.08, 0.11), # 0: Metallic Crimson Red
	Color(0.06, 0.28, 0.72), # 1: Sapphire Metallic Blue
	Color(0.92, 0.68, 0.04), # 2: Racing Gold Yellow
	Color(0.06, 0.50, 0.20), # 3: British Racing Emerald
	Color(0.46, 0.12, 0.68), # 4: Deep Metallic Amethyst
]

const CAR_WIDTH: float = 2.40
const CAR_LENGTH: float = 4.15
const CAR_HEIGHT: float = 1.65
const WAVE_INTERVAL_SEC: float = 0.105
const POST_BLAST_PAUSE_SEC: float = 0.45
const DOOR_SLAT_COUNT: int = 8
const DOOR_OPEN_HEIGHT: float = 5.4
const DOOR_ANIM_SPEED: float = 1.65

var cols: int = 10
var rows: int = 20
var cell_x: float = 3.2
var cell_z: float = 4.6
var lot_center_x: float = 0.0
var front_row_z: float = -42.0
var lot_ground_y: float = 0.0
var garage_z: float = -136.0
var lot_half_width: float = 16.0

var state: int = ArenaState.IDLE

# Flat grid arrays of size cols * rows: idx = r * cols + c
# Row 0 = front row (closest to tee, most positive Z); Row (rows - 1) = back row (closest to garage)
var _grid_colors: PackedInt32Array = PackedInt32Array()
var _grid_nodes: Array = [] # MeshInstance3D or null

# Shared procedural 4-surface car mesh & materials
var _car_mesh: ArrayMesh
var _paint_mats: Array = []
var _glass_mat: StandardMaterial3D
var _tire_mat: StandardMaterial3D
var _lights_mat: StandardMaterial3D
var _fire_mat: StandardMaterial3D
var _smoke_mat: StandardMaterial3D
var _ring_mat: StandardMaterial3D
var _debris_mesh: BoxMesh
var _wheel_debris_mesh: CylinderMesh
var _fire_sphere_mesh: SphereMesh
var _ring_mesh: TorusMesh

# Scene containers
var _static_root: Node3D
var _cars_root: Node3D
var _fx_root: Node3D
var _door_slats: Array = []
var _door_slat_base_y: PackedFloat32Array = PackedFloat32Array()
var _beacon_mats: Array = []
var _door_open_amount: float = 0.0
var _door_lintel_y: float = 5.5

# Active chain-reaction explosion wave queue
var _pending_waves: Array = []   # Array of { "time": float, "col": int, "row": int, "color_idx": int, "step_pts": int, "is_last": bool }
var _wave_clock: float = 0.0
var _post_blast_timer: float = 0.0
var _last_cluster_size: int = 0
var _last_cluster_points: int = 0
var _last_cluster_color_idx: int = 0
var _last_cluster_center: Vector3 = Vector3.ZERO
var _beacon_blink_time: float = 0.0

# Active animated refill cars
var _moving_cars: Array = [] # Array of { "node": MeshInstance3D, "start_pos": Vector3, "end_pos": Vector3, "t": float, "duration": float, "col": int, "row": int }

# Active visual effects (fireballs, smoke, debris chunks, popups)
var _fx_particles: Array = [] # Array of { "node": Node3D, "vel": Vector3, "rot_vel": Vector3, "age": float, "life": float, "kind": String, "base_scale": float }

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_static_root = Node3D.new()
	_static_root.name = "LotAndGarage"
	add_child(_static_root)

	_cars_root = Node3D.new()
	_cars_root.name = "CarFleet"
	add_child(_cars_root)

	_fx_root = Node3D.new()
	_fx_root.name = "ExplosionFX"
	add_child(_fx_root)

	_init_shared_assets()


func _init_shared_assets() -> void:
	_paint_mats.clear()
	for i in range(CAR_PALETTE.size()):
		var col: Color = CAR_PALETTE[i]
		var pm := ShaderMaterial.new()
		pm.shader = PbrMetalPaintShader
		pm.set_shader_parameter("base_color", col)
		pm.set_shader_parameter("metallic_val", 0.58)
		pm.set_shader_parameter("roughness_val", 0.22)
		pm.set_shader_parameter("clearcoat_val", 0.92)
		pm.set_shader_parameter("panel_scale", 0.0)
		pm.set_shader_parameter("weathering", 0.0)
		_paint_mats.append(pm)

	_glass_mat = StandardMaterial3D.new()
	_glass_mat.albedo_color = Color(0.04, 0.07, 0.11)
	_glass_mat.metallic = 0.72
	_glass_mat.roughness = 0.06
	_glass_mat.clearcoat_enabled = true
	_glass_mat.clearcoat = 1.0
	_glass_mat.clearcoat_roughness = 0.04

	_tire_mat = StandardMaterial3D.new()
	_tire_mat.albedo_color = Color(0.07, 0.08, 0.09)
	_tire_mat.roughness = 0.88
	_tire_mat.metallic = 0.08

	_lights_mat = StandardMaterial3D.new()
	_lights_mat.albedo_color = Color(0.95, 0.96, 1.0)
	_lights_mat.metallic = 0.75
	_lights_mat.roughness = 0.15
	_lights_mat.emission_enabled = true
	_lights_mat.emission = Color(1.0, 0.96, 0.86)
	_lights_mat.emission_energy_multiplier = 1.35

	_fire_mat = StandardMaterial3D.new()
	_fire_mat.albedo_color = Color(1.0, 0.52, 0.08)
	_fire_mat.emission_enabled = true
	_fire_mat.emission = Color(1.0, 0.62, 0.12)
	_fire_mat.emission_energy_multiplier = 3.2
	_fire_mat.roughness = 0.35

	_smoke_mat = StandardMaterial3D.new()
	_smoke_mat.albedo_color = Color(0.18, 0.17, 0.17, 0.85)
	_smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_smoke_mat.roughness = 0.95

	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.albedo_color = Color(1.0, 0.76, 0.22, 0.85)
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	_debris_mesh = BoxMesh.new()
	_debris_mesh.size = Vector3(0.55, 0.24, 0.72)

	_wheel_debris_mesh = CylinderMesh.new()
	_wheel_debris_mesh.top_radius = 0.34
	_wheel_debris_mesh.bottom_radius = 0.34
	_wheel_debris_mesh.height = 0.26
	_wheel_debris_mesh.radial_segments = 10

	_fire_sphere_mesh = SphereMesh.new()
	_fire_sphere_mesh.radius = 1.0
	_fire_sphere_mesh.height = 2.0
	_fire_sphere_mesh.radial_segments = 12
	_fire_sphere_mesh.rings = 8

	_ring_mesh = TorusMesh.new()
	_ring_mesh.inner_radius = 0.78
	_ring_mesh.outer_radius = 1.0
	_ring_mesh.rings = 16
	_ring_mesh.ring_segments = 8

	_car_mesh = _build_stylized_car_mesh()


func build_from_spec(spec: Dictionary, ground_y: float) -> void:
	for c in _static_root.get_children():
		c.queue_free()
	for c in _cars_root.get_children():
		c.queue_free()
	for c in _fx_root.get_children():
		c.queue_free()

	_door_slats.clear()
	_door_slat_base_y.clear()
	_beacon_mats.clear()
	_pending_waves.clear()
	_moving_cars.clear()
	_fx_particles.clear()

	cols = clampi(int(spec.get("cols", 10)), 4, 16)
	rows = clampi(int(spec.get("rows", 20)), 4, 28)
	cell_x = float(spec.get("cell_x", 3.2))
	cell_z = float(spec.get("cell_z", 4.6))
	lot_center_x = float(spec.get("x", 0.0))
	front_row_z = float(spec.get("front_z", -42.0))
	lot_ground_y = ground_y
	lot_half_width = float(cols) * cell_x * 0.5
	garage_z = front_row_z - float(rows) * cell_z - 1.6
	_door_open_amount = 0.0
	state = ArenaState.IDLE

	_build_parking_lot_surface()
	_build_garage_building()
	reset_car_grid()


func reset_car_grid() -> void:
	for c in _cars_root.get_children():
		c.queue_free()
	for c in _fx_root.get_children():
		c.queue_free()
	_pending_waves.clear()
	_moving_cars.clear()
	_fx_particles.clear()
	state = ArenaState.IDLE
	_door_open_amount = 0.0
	_apply_door_pose()
	_set_beacons_active(false)

	var total_cells: int = cols * rows
	_grid_colors.resize(total_cells)
	_grid_nodes.resize(total_cells)

	for r in range(rows):
		for c in range(cols):
			var idx: int = r * cols + c
			var color_idx: int = _rng.randi_range(0, CAR_PALETTE.size() - 1)
			_grid_colors[idx] = color_idx
			var car_node := _spawn_car_mesh(color_idx, _cell_to_world(c, r))
			_grid_nodes[idx] = car_node

	emit_signal("grid_changed")


func is_busy() -> bool:
	return state != ArenaState.IDLE


func get_lot_center_world() -> Vector3:
	var mid_z: float = front_row_z - float(rows - 1) * cell_z * 0.5
	return Vector3(lot_center_x, lot_ground_y + 1.5, mid_z)


func get_garage_focus_point() -> Vector3:
	# Point overlooking the back half of the car lot + giant garage door
	var focus_z: float = lerpf(front_row_z, garage_z, 0.72)
	return Vector3(lot_center_x, lot_ground_y + 3.2, focus_z)


func get_grid_snapshot() -> Dictionary:
	return {
		"cols": cols,
		"rows": rows,
		"center_x": lot_center_x,
		"front_z": front_row_z,
		"cell_x": cell_x,
		"cell_z": cell_z,
		"colors": _grid_colors,
		"palette": CAR_PALETTE,
		"garage_z": garage_z,
	}


static func compute_chain_points(count: int) -> int:
	if count <= 0:
		return 0
	# Escalating combo scoring: 1st car = 10, 2nd = 15, 3rd = 20, ...
	# Total = 5 * n * (n + 3) / 2
	return (5 * count * (count + 3)) / 2


static func find_connected_cluster(grid_colors: PackedInt32Array, grid_cols: int, grid_rows: int, start_c: int, start_r: int) -> Array:
	## 8-directional BFS (orthogonal + diagonal) across matching-color cars.
	## Returns an Array of Dictionaries: { "col": int, "row": int, "wave": int }
	if start_c < 0 or start_c >= grid_cols or start_r < 0 or start_r >= grid_rows:
		return []
	var start_idx: int = start_r * grid_cols + start_c
	var target_color: int = grid_colors[start_idx]
	if target_color < 0:
		return []

	var visited: PackedByteArray = PackedByteArray()
	visited.resize(grid_cols * grid_rows)
	visited.fill(0)

	var queue: Array = [{ "col": start_c, "row": start_r, "wave": 0 }]
	visited[start_idx] = 1
	var results: Array = []
	var head: int = 0

	while head < queue.size():
		var cur: Dictionary = queue[head]
		head += 1
		results.append(cur)
		var cc: int = int(cur["col"])
		var cr: int = int(cur["row"])
		var cw: int = int(cur["wave"])

		for dr in range(-1, 2):
			for dc in range(-1, 2):
				if dc == 0 and dr == 0:
					continue
				var nc: int = cc + dc
				var nr: int = cr + dr
				if nc < 0 or nc >= grid_cols or nr < 0 or nr >= grid_rows:
					continue
				var nidx: int = nr * grid_cols + nc
				if visited[nidx] != 0:
					continue
				if grid_colors[nidx] != target_color:
					continue
				visited[nidx] = 1
				queue.append({ "col": nc, "row": nr, "wave": cw + 1 })

	return results


func check_ball_segment(prev_pos: Vector3, curr_pos: Vector3, ball_vel: Vector3) -> Dictionary:
	## Swept check against parked cars AND the back garage building facade.
	if state != ArenaState.IDLE:
		return { "hit": false }

	# 1. Check back garage wall/door rebound so long shots don't pass through the garage
	var wall_z: float = garage_z + 0.5
	var wall_half_w: float = lot_half_width + 4.0
	if prev_pos.z >= wall_z and curr_pos.z <= wall_z:
		var denom_w: float = prev_pos.z - curr_pos.z
		var tw: float = clampf((prev_pos.z - wall_z) / denom_w, 0.0, 1.0) if absf(denom_w) > 0.0001 else 0.5
		var wpt: Vector3 = prev_pos.lerp(curr_pos, tw)
		if absf(wpt.x - lot_center_x) <= wall_half_w and wpt.y <= lot_ground_y + 11.5:
			var bounce_v := Vector3(ball_vel.x * 0.35, maxf(1.2, absf(ball_vel.y) * 0.25), absf(ball_vel.z) * 0.32 + 2.0)
			return {
				"hit": false,
				"hit_wall": true,
				"hit_pos": Vector3(wpt.x, wpt.y, wall_z + 0.15),
				"new_velocity": bounce_v,
			}

	# 2. Fast reject if segment is well above all cars or outside lot footprint
	var max_car_y: float = lot_ground_y + CAR_HEIGHT + 0.45
	if prev_pos.y > max_car_y and curr_pos.y > max_car_y:
		return { "hit": false }

	var min_x: float = lot_center_x - lot_half_width - 1.5
	var max_x: float = lot_center_x + lot_half_width + 1.5
	var max_z: float = front_row_z + cell_z * 0.65
	var min_z: float = front_row_z - float(rows - 1) * cell_z - cell_z * 0.65

	if maxf(prev_pos.x, curr_pos.x) < min_x or minf(prev_pos.x, curr_pos.x) > max_x:
		return { "hit": false }
	if maxf(prev_pos.z, curr_pos.z) < min_z or minf(prev_pos.z, curr_pos.z) > max_z:
		return { "hit": false }

	# Sample swept segment against car AABBs (handles steep wedges & fast low stingers accurately)
	var seg_len: float = prev_pos.distance_to(curr_pos)
	var samples: int = clampi(ceili(seg_len / 0.35), 2, 14)
	var half_w: float = CAR_WIDTH * 0.56
	var half_l: float = CAR_LENGTH * 0.54
	var car_top: float = lot_ground_y + CAR_HEIGHT + 0.22

	for s in range(samples + 1):
		var t: float = float(s) / float(samples)
		var pt: Vector3 = prev_pos.lerp(curr_pos, t)
		if pt.y > car_top or pt.y < lot_ground_y - 0.3:
			continue

		var c_est: int = roundi((pt.x - (lot_center_x - lot_half_width + cell_x * 0.5)) / cell_x)
		var r_est: int = roundi((front_row_z - pt.z) / cell_z)
		if c_est < 0 or c_est >= cols or r_est < 0 or r_est >= rows:
			continue

		var idx: int = r_est * cols + c_est
		if _grid_colors[idx] < 0 or _grid_nodes[idx] == null:
			continue

		var car_pos: Vector3 = _cell_to_world(c_est, r_est)
		if absf(pt.x - car_pos.x) <= half_w and absf(pt.z - car_pos.z) <= half_l:
			return _start_chain_explosion(c_est, r_est, pt, ball_vel)

	return { "hit": false }


func _start_chain_explosion(start_c: int, start_r: int, hit_pt: Vector3, ball_vel: Vector3) -> Dictionary:
	var color_idx: int = _grid_colors[start_r * cols + start_c]
	var cluster: Array = find_connected_cluster(_grid_colors, cols, rows, start_c, start_r)
	var cluster_size: int = cluster.size()
	var total_pts: int = compute_chain_points(cluster_size)

	var max_wave: int = 0
	var center_acc: Vector3 = Vector3.ZERO
	_pending_waves.clear()

	for i in range(cluster_size):
		var item: Dictionary = cluster[i]
		var cc: int = int(item["col"])
		var cr: int = int(item["row"])
		var wave: int = int(item["wave"])
		max_wave = maxi(max_wave, wave)
		center_acc += _cell_to_world(cc, cr)
		var step_pts: int = 10 + i * 5
		_pending_waves.append({
			"time": float(wave) * WAVE_INTERVAL_SEC,
			"col": cc,
			"row": cr,
			"color_idx": color_idx,
			"step_pts": step_pts,
			"is_last": (i == cluster_size - 1),
		})

	_last_cluster_size = cluster_size
	_last_cluster_points = total_pts
	_last_cluster_color_idx = color_idx
	_last_cluster_center = (center_acc / float(maxi(1, cluster_size))) + Vector3(0.0, 1.5, 0.0)
	_wave_clock = 0.0
	_post_blast_timer = POST_BLAST_PAUSE_SEC
	state = ArenaState.EXPLODING

	# Immediately detonate wave 0 (the directly impacted car!) on the impact frame
	_process_pending_waves(0.0)

	var rebound_vel := Vector3(ball_vel.x * 0.22, maxf(3.0, absf(ball_vel.y) * 0.32 + 2.5), ball_vel.z * 0.15 + 1.8)
	return {
		"hit": true,
		"hit_pos": hit_pt,
		"new_velocity": rebound_vel,
		"col": start_c,
		"row": start_r,
		"color_idx": color_idx,
		"color_name": COLOR_NAMES[color_idx],
		"color": CAR_PALETTE[color_idx],
		"cluster_size": cluster_size,
		"max_wave": max_wave,
		"points": total_pts,
		"cluster_center": _last_cluster_center,
	}


func _process(delta: float) -> void:
	var dt: float = minf(delta, 0.05)

	# Always animate active debris, fireballs, smoke, and floating score popups
	_update_fx_particles(dt)

	if state == ArenaState.IDLE:
		return

	if state == ArenaState.EXPLODING:
		_wave_clock += dt
		_process_pending_waves(_wave_clock)
		if _pending_waves.is_empty():
			_post_blast_timer -= dt
			if _post_blast_timer <= 0.0:
				state = ArenaState.DOOR_OPENING
				_set_beacons_active(true)
				emit_signal("refill_started", get_garage_focus_point())

	elif state == ArenaState.DOOR_OPENING:
		_pulse_beacons(dt)
		_door_open_amount = minf(1.0, _door_open_amount + dt * DOOR_ANIM_SPEED)
		_apply_door_pose()
		if _door_open_amount >= 0.999:
			_door_open_amount = 1.0
			_apply_door_pose()
			_begin_column_refill()
			state = ArenaState.REFILLING

	elif state == ArenaState.REFILLING:
		_pulse_beacons(dt)
		_update_refilling_cars(dt)
		if _moving_cars.is_empty():
			emit_signal("grid_changed")
			state = ArenaState.DOOR_CLOSING

	elif state == ArenaState.DOOR_CLOSING:
		_pulse_beacons(dt)
		_door_open_amount = maxf(0.0, _door_open_amount - dt * DOOR_ANIM_SPEED)
		_apply_door_pose()
		if _door_open_amount <= 0.001:
			_door_open_amount = 0.0
			_apply_door_pose()
			_set_beacons_active(false)
			state = ArenaState.IDLE
			emit_signal("sequence_completed")


func _process_pending_waves(now_t: float) -> void:
	var remaining: Array = []
	var exploded_any: bool = false
	for entry in _pending_waves:
		var ev: Dictionary = entry
		if float(ev["time"]) <= now_t + 0.0001:
			_detonate_cell(int(ev["col"]), int(ev["row"]), int(ev["color_idx"]), int(ev["step_pts"]), bool(ev["is_last"]))
			exploded_any = true
		else:
			remaining.append(ev)
	_pending_waves = remaining
	if exploded_any:
		emit_signal("grid_changed")


func _detonate_cell(col: int, row: int, color_idx: int, step_pts: int, is_last: bool) -> void:
	var idx: int = row * cols + col
	var pos: Vector3 = _cell_to_world(col, row)

	var node = _grid_nodes[idx]
	if node != null and is_instance_valid(node):
		(node as Node3D).queue_free()
	_grid_nodes[idx] = null
	_grid_colors[idx] = -1

	var car_col: Color = CAR_PALETTE[color_idx]

	# 1. Expanding fireball sphere
	var fire_inst := MeshInstance3D.new()
	fire_inst.mesh = _fire_sphere_mesh
	fire_inst.material_override = _fire_mat
	fire_inst.position = pos + Vector3(0.0, 1.1, 0.0)
	fire_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fx_root.add_child(fire_inst)
	_fx_particles.append({
		"node": fire_inst,
		"vel": Vector3(0.0, 2.2, 0.0),
		"rot_vel": Vector3.ZERO,
		"age": 0.0,
		"life": 0.36,
		"kind": "fireball",
		"base_scale": 2.4,
	})

	# 2. Rising smoke puff
	var smoke_inst := MeshInstance3D.new()
	smoke_inst.mesh = _fire_sphere_mesh
	smoke_inst.material_override = _smoke_mat
	smoke_inst.position = pos + Vector3(_rng.randf_range(-0.4, 0.4), 1.4, _rng.randf_range(-0.4, 0.4))
	smoke_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fx_root.add_child(smoke_inst)
	_fx_particles.append({
		"node": smoke_inst,
		"vel": Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(3.8, 5.8), _rng.randf_range(-1.0, 1.0)),
		"rot_vel": Vector3.ZERO,
		"age": 0.0,
		"life": 0.95,
		"kind": "smoke",
		"base_scale": 1.9,
	})

	# 3. Ground blast shockwave ring
	var ring_inst := MeshInstance3D.new()
	ring_inst.mesh = _ring_mesh
	ring_inst.material_override = _ring_mat
	ring_inst.position = pos + Vector3(0.0, 0.14, 0.0)
	ring_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fx_root.add_child(ring_inst)
	_fx_particles.append({
		"node": ring_inst,
		"vel": Vector3.ZERO,
		"rot_vel": Vector3.ZERO,
		"age": 0.0,
		"life": 0.34,
		"kind": "ring",
		"base_scale": 3.0,
	})

	# 4. Flying car debris (painted hood/roof shards + bouncing tires)
	var debris_count: int = 5 if _last_cluster_size <= 10 else 3
	for d in range(debris_count):
		var deb := MeshInstance3D.new()
		var is_wheel: bool = (d == 0)
		deb.mesh = _wheel_debris_mesh if is_wheel else _debris_mesh
		deb.material_override = _tire_mat if is_wheel else _paint_mats[color_idx]
		deb.position = pos + Vector3(_rng.randf_range(-0.8, 0.8), _rng.randf_range(0.5, 1.4), _rng.randf_range(-1.2, 1.2))
		deb.rotation = Vector3(_rng.randf() * TAU, _rng.randf() * TAU, _rng.randf() * TAU)
		deb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fx_root.add_child(deb)
		var ang: float = _rng.randf() * TAU
		var spd: float = _rng.randf_range(3.5, 9.5)
		_fx_particles.append({
			"node": deb,
			"vel": Vector3(cos(ang) * spd, _rng.randf_range(7.0, 14.5), sin(ang) * spd),
			"rot_vel": Vector3(_rng.randf_range(-9.0, 9.0), _rng.randf_range(-9.0, 9.0), _rng.randf_range(-9.0, 9.0)),
			"age": 0.0,
			"life": 1.35,
			"kind": "debris",
			"base_scale": 1.0,
		})

	# 5. Floating 3D per-car score popup
	var pop := Label3D.new()
	pop.text = "+%d" % step_pts
	pop.font_size = 64
	pop.pixel_size = 0.032
	pop.modulate = car_col.lightened(0.45)
	pop.outline_modulate = Color(0.04, 0.04, 0.06)
	pop.outline_size = 12
	pop.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	pop.position = pos + Vector3(0.0, 2.6, 0.0)
	_fx_root.add_child(pop)
	_fx_particles.append({
		"node": pop,
		"vel": Vector3(0.0, 3.6, 0.0),
		"rot_vel": Vector3.ZERO,
		"age": 0.0,
		"life": 1.05,
		"kind": "popup",
		"base_scale": 1.0,
	})

	# 6. Big chain banner when final car in cluster detonates
	if is_last and _last_cluster_size >= 2:
		var banner := Label3D.new()
		banner.text = "%dx %s CHAIN!  +%d PTS" % [
			_last_cluster_size,
			COLOR_NAMES[_last_cluster_color_idx].to_upper(),
			_last_cluster_points,
		]
		banner.font_size = 84
		banner.pixel_size = 0.044
		banner.modulate = Color(1.0, 0.94, 0.35)
		banner.outline_modulate = Color(0.04, 0.04, 0.06)
		banner.outline_size = 16
		banner.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		banner.position = _last_cluster_center + Vector3(0.0, 4.2, 0.0)
		_fx_root.add_child(banner)
		_fx_particles.append({
			"node": banner,
			"vel": Vector3(0.0, 2.2, 0.0),
			"rot_vel": Vector3.ZERO,
			"age": 0.0,
			"life": 1.9,
			"kind": "popup",
			"base_scale": 1.0,
		})


func _begin_column_refill() -> void:
	## Compact every column forward toward row 0 (+Z) to close exploded gaps,
	## and drive fresh randomly colored cars out through the open back garage door
	## to refill all vacated back rows/slots!
	_moving_cars.clear()

	for c in range(cols):
		var write_r: int = 0
		for r in range(rows):
			var src_idx: int = r * cols + c
			var col_id: int = _grid_colors[src_idx]
			var node = _grid_nodes[src_idx]
			if col_id >= 0 and node != null:
				if write_r != r:
					var dst_idx: int = write_r * cols + c
					_grid_colors[dst_idx] = col_id
					_grid_nodes[dst_idx] = node
					_grid_colors[src_idx] = -1
					_grid_nodes[src_idx] = null
					var start_p: Vector3 = (node as Node3D).position
					var end_p: Vector3 = _cell_to_world(c, write_r)
					var dist_m: float = start_p.distance_to(end_p)
					var dur: float = clampf(0.38 + dist_m * 0.025, 0.42, 1.25)
					_moving_cars.append({
						"node": node,
						"start_pos": start_p,
						"end_pos": end_p,
						"t": 0.0,
						"duration": dur,
					})
				write_r += 1

		# Fill vacated back slots [write_r .. rows - 1] with fresh cars emerging from the garage!
		var spawned_in_col: int = 0
		for new_r in range(write_r, rows):
			var dst_idx: int = new_r * cols + c
			var new_color: int = _rng.randi_range(0, CAR_PALETTE.size() - 1)
			var end_p: Vector3 = _cell_to_world(c, new_r)
			var start_z: float = garage_z - 3.6 - float(spawned_in_col) * cell_z
			var start_p: Vector3 = Vector3(end_p.x, lot_ground_y, start_z)
			var new_car := _spawn_car_mesh(new_color, start_p)
			_grid_colors[dst_idx] = new_color
			_grid_nodes[dst_idx] = new_car

			var dist_m: float = start_p.distance_to(end_p)
			var dur: float = clampf(0.55 + dist_m * 0.024, 0.58, 1.45)
			_moving_cars.append({
				"node": new_car,
				"start_pos": start_p,
				"end_pos": end_p,
				"t": 0.0,
				"duration": dur,
			})
			spawned_in_col += 1


func _update_refilling_cars(dt: float) -> void:
	var still_moving: Array = []
	for entry in _moving_cars:
		var mv: Dictionary = entry
		var node: Node3D = mv["node"]
		if not is_instance_valid(node):
			continue
		var t_val: float = float(mv["t"]) + dt / maxf(0.05, float(mv["duration"]))
		mv["t"] = t_val
		var sp: Vector3 = mv["start_pos"]
		var ep: Vector3 = mv["end_pos"]
		if t_val >= 1.0:
			node.position = ep
			node.rotation.x = 0.0
		else:
			# Smooth ease-in-out driving motion with subtle suspension pitch on braking
			var smooth_t: float = t_val * t_val * (3.0 - 2.0 * t_val)
			node.position = sp.lerp(ep, smooth_t)
			var pitch: float = sin(t_val * PI) * 0.035 if t_val < 0.7 else -sin((t_val - 0.7) / 0.3 * PI) * 0.045
			node.rotation.x = pitch
			still_moving.append(mv)
	_moving_cars = still_moving


func _update_fx_particles(dt: float) -> void:
	var alive: Array = []
	for entry in _fx_particles:
		var fx: Dictionary = entry
		var node: Node3D = fx["node"]
		if not is_instance_valid(node):
			continue
		var age: float = float(fx["age"]) + dt
		var life: float = float(fx["life"])
		if age >= life:
			node.queue_free()
			continue
		fx["age"] = age
		var u: float = age / life
		var kind: String = str(fx["kind"])
		var vel: Vector3 = fx["vel"]
		var bscale: float = float(fx["base_scale"])

		if kind == "fireball":
			node.position += vel * dt
			var sc: float = bscale * (sin(u * PI) * 1.15 + 0.15)
			node.scale = Vector3.ONE * maxf(0.05, sc)
		elif kind == "smoke":
			node.position += vel * dt
			var sc: float = lerpf(0.6, bscale * 1.5, u) * (1.0 - maxf(0.0, (u - 0.65) / 0.35))
			node.scale = Vector3.ONE * maxf(0.05, sc)
		elif kind == "ring":
			var sc: float = lerpf(0.4, bscale * 1.45, u)
			node.scale = Vector3(sc, 0.35 * (1.0 - u), sc)
		elif kind == "debris":
			vel.y -= 19.0 * dt
			node.position += vel * dt
			var rv: Vector3 = fx["rot_vel"]
			node.rotation += rv * dt
			if node.position.y < lot_ground_y + 0.16:
				node.position.y = lot_ground_y + 0.16
				vel.y = absf(vel.y) * 0.35
				vel.x *= 0.65
				vel.z *= 0.65
				fx["rot_vel"] = rv * 0.6
			fx["vel"] = vel
			if u > 0.72:
				var shrink: float = clampf((1.0 - u) / 0.28, 0.05, 1.0)
				node.scale = Vector3.ONE * shrink
		elif kind == "popup":
			node.position += vel * dt
			if node is Label3D:
				var lbl := node as Label3D
				var alpha: float = clampf(1.0 - maxf(0.0, (u - 0.55) / 0.45), 0.0, 1.0)
				var mod_c: Color = lbl.modulate
				mod_c.a = alpha
				lbl.modulate = mod_c

		alive.append(fx)
	_fx_particles = alive


func _cell_to_world(col: int, row: int) -> Vector3:
	var wx: float = lot_center_x - lot_half_width + (float(col) + 0.5) * cell_x
	var wz: float = front_row_z - float(row) * cell_z
	return Vector3(wx, lot_ground_y, wz)


func _spawn_car_mesh(color_idx: int, pos: Vector3) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	inst.mesh = _car_mesh
	inst.set_surface_override_material(0, _paint_mats[color_idx % _paint_mats.size()])
	inst.set_surface_override_material(1, _glass_mat)
	inst.set_surface_override_material(2, _tire_mat)
	inst.set_surface_override_material(3, _lights_mat)
	inst.position = pos
	_cars_root.add_child(inst)
	return inst


func _build_parking_lot_surface() -> void:
	var lot_w: float = float(cols) * cell_x + 6.0
	var lot_d: float = float(rows) * cell_z + 10.0
	var lot_mid_z: float = front_row_z - float(rows - 1) * cell_z * 0.5 - 1.5

	# Dark asphalt parking lot deck
	var asphalt := BoxMesh.new()
	asphalt.size = Vector3(lot_w, 0.14, lot_d)
	var asphalt_mat := StandardMaterial3D.new()
	asphalt_mat.albedo_color = Color(0.14, 0.15, 0.17)
	asphalt_mat.roughness = 0.88
	var asphalt_inst := MeshInstance3D.new()
	asphalt_inst.mesh = asphalt
	asphalt_inst.material_override = asphalt_mat
	asphalt_inst.position = Vector3(lot_center_x, lot_ground_y - 0.04, lot_mid_z)
	asphalt_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_static_root.add_child(asphalt_inst)

	# Concrete perimeter curbs on left, right, and front edges
	var curb_mat := StandardMaterial3D.new()
	curb_mat.albedo_color = Color(0.68, 0.70, 0.72)
	curb_mat.roughness = 0.78

	var side_curb := BoxMesh.new()
	side_curb.size = Vector3(0.65, 0.34, lot_d)
	for side: float in [-1.0, 1.0]:
		var sc := MeshInstance3D.new()
		sc.mesh = side_curb
		sc.material_override = curb_mat
		sc.position = Vector3(lot_center_x + side * (lot_w * 0.5 + 0.32), lot_ground_y + 0.14, lot_mid_z)
		_static_root.add_child(sc)

	# Painted white lane dividers between car columns + yellow garage caution line
	var line_mat := StandardMaterial3D.new()
	line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line_mat.albedo_color = Color(0.92, 0.94, 0.96, 0.72)
	line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var im := ImmediateMesh.new()
	var z_front_line: float = front_row_z + cell_z * 0.55
	var z_back_line: float = front_row_z - float(rows - 1) * cell_z - cell_z * 0.55
	var line_y: float = lot_ground_y + 0.045

	im.surface_begin(Mesh.PRIMITIVE_LINES)
	for c in range(cols + 1):
		var lx: float = lot_center_x - lot_half_width + float(c) * cell_x
		im.surface_add_vertex(Vector3(lx, line_y, z_front_line))
		im.surface_add_vertex(Vector3(lx, line_y, z_back_line))
	for r in range(rows + 1):
		var lz: float = front_row_z + cell_z * 0.5 - float(r) * cell_z
		im.surface_add_vertex(Vector3(lot_center_x - lot_half_width, line_y, lz))
		im.surface_add_vertex(Vector3(lot_center_x + lot_half_width, line_y, lz))
	im.surface_end()

	var lines_inst := MeshInstance3D.new()
	lines_inst.mesh = im
	lines_inst.material_override = line_mat
	lines_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_static_root.add_child(lines_inst)

	# Yellow caution stripe right in front of the garage bay
	var caution_mesh := BoxMesh.new()
	caution_mesh.size = Vector3(lot_w - 2.0, 0.04, 0.55)
	var caution_mat := StandardMaterial3D.new()
	caution_mat.albedo_color = Color(0.98, 0.80, 0.12)
	caution_mat.roughness = 0.6
	var caution_inst := MeshInstance3D.new()
	caution_inst.mesh = caution_mesh
	caution_inst.material_override = caution_mat
	caution_inst.position = Vector3(lot_center_x, lot_ground_y + 0.04, garage_z + 1.1)
	caution_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_static_root.add_child(caution_inst)

	# Side yardage markers every 5 rows so players can pick the exact club for any cluster!
	for r_mark: int in [0, 5, 10, 15, 19]:
		if r_mark >= rows:
			continue
		var wz: float = front_row_z - float(r_mark) * cell_z
		var yds: int = roundi(absf(wz) * 1.0936133)
		for side: float in [-1.0, 1.0]:
			var lbl := Label3D.new()
			lbl.text = "%d YDS" % yds
			lbl.font_size = 54
			lbl.pixel_size = 0.036
			lbl.modulate = Color(1.0, 0.92, 0.38)
			lbl.outline_modulate = Color(0.04, 0.06, 0.08)
			lbl.outline_size = 10
			lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			lbl.position = Vector3(lot_center_x + side * (lot_half_width + 5.2), lot_ground_y + 2.2, wz)
			_static_root.add_child(lbl)


func _build_garage_building() -> void:
	## Large industrial garage structure spanning the entire back of the 10-car lot,
	## complete with dark interior bay, overhead lights, hazard lintel, 3D sign,
	## flashing warning beacons, and an 8-slat animated roll-up garage door.
	var door_w: float = float(cols) * cell_x + 1.8
	var bldg_w: float = door_w + 7.2
	var bldg_h: float = 11.0
	var bldg_d: float = 15.0
	var door_h: float = DOOR_OPEN_HEIGHT
	_door_lintel_y = lot_ground_y + door_h

	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.32, 0.35, 0.39)
	wall_mat.roughness = 0.72
	wall_mat.metallic = 0.22

	var dark_int_mat := StandardMaterial3D.new()
	dark_int_mat.albedo_color = Color(0.05, 0.06, 0.08)
	dark_int_mat.roughness = 0.95

	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.95, 0.74, 0.12)
	trim_mat.roughness = 0.45

	var pillar_w: float = (bldg_w - door_w) * 0.5

	# Left and right front facade pillars framing the giant garage opening
	var pillar_mesh := BoxMesh.new()
	pillar_mesh.size = Vector3(pillar_w, bldg_h, 1.4)
	for side: float in [-1.0, 1.0]:
		var p_inst := MeshInstance3D.new()
		p_inst.mesh = pillar_mesh
		p_inst.material_override = wall_mat
		p_inst.position = Vector3(
			lot_center_x + side * (door_w * 0.5 + pillar_w * 0.5),
			lot_ground_y + bldg_h * 0.5,
			garage_z
		)
		_static_root.add_child(p_inst)

	# Upper front facade wall above the garage door (houses the rolled-up door!)
	var upper_h: float = bldg_h - door_h
	var upper_mesh := BoxMesh.new()
	upper_mesh.size = Vector3(door_w + 0.4, upper_h, 1.5)
	var upper_inst := MeshInstance3D.new()
	upper_inst.mesh = upper_mesh
	upper_inst.material_override = wall_mat
	upper_inst.position = Vector3(lot_center_x, lot_ground_y + door_h + upper_h * 0.5, garage_z)
	_static_root.add_child(upper_inst)

	# Yellow hazard header beam directly above the door opening
	var header_mesh := BoxMesh.new()
	header_mesh.size = Vector3(door_w + 1.2, 0.65, 1.85)
	var header_inst := MeshInstance3D.new()
	header_inst.mesh = header_mesh
	header_inst.material_override = trim_mat
	header_inst.position = Vector3(lot_center_x, lot_ground_y + door_h + 0.32, garage_z + 0.08)
	_static_root.add_child(header_inst)

	# Garage side walls, roof, and dark back wall (hollow interior so cars emerge from inside!)
	var side_wall := BoxMesh.new()
	side_wall.size = Vector3(1.2, bldg_h, bldg_d)
	for side: float in [-1.0, 1.0]:
		var sw := MeshInstance3D.new()
		sw.mesh = side_wall
		sw.material_override = wall_mat
		sw.position = Vector3(
			lot_center_x + side * (bldg_w * 0.5 - 0.6),
			lot_ground_y + bldg_h * 0.5,
			garage_z - bldg_d * 0.5
		)
		_static_root.add_child(sw)

	var roof_mesh := BoxMesh.new()
	roof_mesh.size = Vector3(bldg_w + 1.2, 0.8, bldg_d + 1.2)
	var roof_inst := MeshInstance3D.new()
	roof_inst.mesh = roof_mesh
	roof_inst.material_override = wall_mat
	roof_inst.position = Vector3(lot_center_x, lot_ground_y + bldg_h + 0.4, garage_z - bldg_d * 0.5)
	_static_root.add_child(roof_inst)

	var back_wall := BoxMesh.new()
	back_wall.size = Vector3(bldg_w, bldg_h, 1.0)
	var back_inst := MeshInstance3D.new()
	back_inst.mesh = back_wall
	back_inst.material_override = dark_int_mat
	back_inst.position = Vector3(lot_center_x, lot_ground_y + bldg_h * 0.5, garage_z - bldg_d)
	_static_root.add_child(back_inst)

	# Dark garage interior floor + glowing overhead bay lamps
	var bay_floor := BoxMesh.new()
	bay_floor.size = Vector3(door_w + 2.0, 0.14, bldg_d)
	var bf_inst := MeshInstance3D.new()
	bf_inst.mesh = bay_floor
	bf_inst.material_override = dark_int_mat
	bf_inst.position = Vector3(lot_center_x, lot_ground_y - 0.04, garage_z - bldg_d * 0.5)
	_static_root.add_child(bf_inst)

	var lamp_mat := StandardMaterial3D.new()
	lamp_mat.albedo_color = Color(1.0, 0.96, 0.85)
	lamp_mat.emission_enabled = true
	lamp_mat.emission = Color(1.0, 0.92, 0.72)
	lamp_mat.emission_energy_multiplier = 2.6
	var lamp_mesh := BoxMesh.new()
	lamp_mesh.size = Vector3(3.4, 0.18, 0.7)
	for lx_idx in range(-2, 3):
		var lamp := MeshInstance3D.new()
		lamp.mesh = lamp_mesh
		lamp.material_override = lamp_mat
		lamp.position = Vector3(lot_center_x + float(lx_idx) * 6.4, lot_ground_y + door_h - 0.4, garage_z - 4.0)
		_static_root.add_child(lamp)

	# Bold 3D Garage Title Sign on upper facade
	var sign_lbl := Label3D.new()
	sign_lbl.text = "CAR REFILL GARAGE"
	sign_lbl.font_size = 112
	sign_lbl.pixel_size = 0.028
	sign_lbl.modulate = Color(1.0, 0.94, 0.42)
	sign_lbl.outline_modulate = Color(0.05, 0.06, 0.08)
	sign_lbl.outline_size = 18
	sign_lbl.position = Vector3(lot_center_x, lot_ground_y + door_h + upper_h * 0.54, garage_z + 0.82)
	_static_root.add_child(sign_lbl)

	# Flashing amber warning beacons on left & right of the garage door lintel
	var beacon_mesh := SphereMesh.new()
	beacon_mesh.radius = 0.52
	beacon_mesh.height = 1.04
	for side: float in [-1.0, 1.0]:
		var b_mat := StandardMaterial3D.new()
		b_mat.albedo_color = Color(0.45, 0.24, 0.05)
		b_mat.emission_enabled = true
		b_mat.emission = Color(1.0, 0.56, 0.05)
		b_mat.emission_energy_multiplier = 0.1
		_beacon_mats.append(b_mat)
		var b_inst := MeshInstance3D.new()
		b_inst.mesh = beacon_mesh
		b_inst.material_override = b_mat
		b_inst.position = Vector3(
			lot_center_x + side * (door_w * 0.5 + 1.5),
			lot_ground_y + door_h + 0.9,
			garage_z + 0.85
		)
		_static_root.add_child(b_inst)

	# 8-slat corrugated metallic roll-up garage door
	var slat_h: float = door_h / float(DOOR_SLAT_COUNT)
	var slat_mesh := BoxMesh.new()
	slat_mesh.size = Vector3(door_w + 0.1, slat_h - 0.05, 0.34)

	var slat_mat_a := StandardMaterial3D.new()
	slat_mat_a.albedo_color = Color(0.76, 0.80, 0.84)
	slat_mat_a.metallic = 0.58
	slat_mat_a.roughness = 0.36

	var slat_mat_b := StandardMaterial3D.new()
	slat_mat_b.albedo_color = Color(0.66, 0.70, 0.75)
	slat_mat_b.metallic = 0.58
	slat_mat_b.roughness = 0.40

	_door_slats.clear()
	_door_slat_base_y.resize(DOOR_SLAT_COUNT)
	for i in range(DOOR_SLAT_COUNT):
		var by: float = lot_ground_y + (float(i) + 0.5) * slat_h
		_door_slat_base_y[i] = by
		var slat := MeshInstance3D.new()
		slat.mesh = slat_mesh
		slat.material_override = slat_mat_a if (i % 2 == 0) else slat_mat_b
		slat.position = Vector3(lot_center_x, by, garage_z + 0.12)
		_static_root.add_child(slat)
		_door_slats.append(slat)


func _apply_door_pose() -> void:
	var lift: float = _door_open_amount * DOOR_OPEN_HEIGHT
	for i in range(_door_slats.size()):
		var slat: MeshInstance3D = _door_slats[i]
		if not is_instance_valid(slat):
			continue
		var ny: float = _door_slat_base_y[i] + lift
		# Hide slats cleanly once they retract up behind the garage header box
		slat.visible = (ny <= _door_lintel_y + 0.25)
		slat.position.y = minf(ny, _door_lintel_y + 0.25)


func _set_beacons_active(active: bool) -> void:
	_beacon_blink_time = 0.0
	for m in _beacon_mats:
		var bm := m as StandardMaterial3D
		if bm != null:
			bm.albedo_color = Color(1.0, 0.62, 0.10) if active else Color(0.38, 0.20, 0.05)
			bm.emission_energy_multiplier = 3.5 if active else 0.1


func _pulse_beacons(dt: float) -> void:
	_beacon_blink_time += dt * 11.0
	var pulse: float = 0.5 + 0.5 * sin(_beacon_blink_time)
	for i in range(_beacon_mats.size()):
		var bm := _beacon_mats[i] as StandardMaterial3D
		if bm != null:
			var p: float = pulse if (i % 2 == 0) else (1.0 - pulse)
			bm.emission_energy_multiplier = lerpf(0.4, 4.6, p)


# --- PROCEDURAL 4-SURFACE SCULPTED 3D SPORTS COUPE MESH ---

func _build_stylized_car_mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()

	# Surface 0: Painted Sculpted Sports-Coupe Body (tapered nose, flared fenders, sloped greenhouse roof, spoiler)
	var b_v := PackedVector3Array()
	var b_n := PackedVector3Array()
	var b_u := PackedVector2Array()
	var b_i := PackedInt32Array()
	# Lower sculpted beltline chassis (slightly flared sides, faces +Z toward tee)
	_append_tapered_block(b_v, b_n, b_u, b_i, Vector3(0.0, 0.34, 0.0), 2.30, 3.85, 2.18, 3.55, 0.56)
	# Sloped aerodynamic hood tapering gently downward toward the front grille (+Z)
	_append_tapered_block(b_v, b_n, b_u, b_i, Vector3(0.0, 0.88, 1.32), 2.12, 1.48, 1.92, 1.12, 0.16)
	# Sculpted front nose bumper lip
	_append_tapered_block(b_v, b_n, b_u, b_i, Vector3(0.0, 0.30, 1.94), 2.16, 0.44, 1.96, 0.30, 0.52)
	# Rear quarter deck / trunk
	_append_tapered_block(b_v, b_n, b_u, b_i, Vector3(0.0, 0.88, -1.52), 2.14, 0.92, 1.98, 0.78, 0.18)
	# Tapered roof panel (clear metallic paint reads crisply from tee!)
	_append_tapered_block(b_v, b_n, b_u, b_i, Vector3(0.0, 1.42, -0.22), 1.66, 1.72, 1.54, 1.52, 0.14)
	# Side wing mirrors
	for side: float in [-1.0, 1.0]:
		_append_box(b_v, b_n, b_u, b_i, Vector3(side * 1.14, 1.02, 0.45), Vector3(0.24, 0.14, 0.22))
	# Rear aerodynamic wing spoiler + struts
	_append_box(b_v, b_n, b_u, b_i, Vector3(0.0, 1.18, -1.86), Vector3(2.04, 0.08, 0.30))
	for sx: float in [-0.72, 0.72]:
		_append_box(b_v, b_n, b_u, b_i, Vector3(sx, 1.08, -1.82), Vector3(0.08, 0.18, 0.16))
	_commit_surface(mesh, b_v, b_n, b_u, b_i)

	# Surface 1: Sloped Tinted Glass Cabin (raked windshield + fastback rear glass + side windows)
	var g_v := PackedVector3Array()
	var g_n := PackedVector3Array()
	var g_u := PackedVector2Array()
	var g_i := PackedInt32Array()
	_append_tapered_block(g_v, g_n, g_u, g_i, Vector3(0.0, 0.90, -0.16), 2.02, 2.52, 1.62, 1.66, 0.54)
	_commit_surface(mesh, g_v, g_n, g_u, g_i)

	# Surface 2: 4 Cylindrical 12-Sided Tires + Front Mesh Grille + Rear Diffuser
	var t_v := PackedVector3Array()
	var t_n := PackedVector3Array()
	var t_u := PackedVector2Array()
	var t_i := PackedInt32Array()
	for wx: float in [-1.06, 1.06]:
		for wz: float in [-1.26, 1.26]:
			_append_wheel_cyl(t_v, t_n, t_u, t_i, Vector3(wx, 0.37, wz), 0.37, 0.30, 12)
	# Front dark intake grille & splitter
	_append_box(t_v, t_n, t_u, t_i, Vector3(0.0, 0.40, 2.12), Vector3(1.68, 0.24, 0.12))
	_append_box(t_v, t_n, t_u, t_i, Vector3(0.0, 0.22, 2.10), Vector3(2.14, 0.08, 0.22))
	# Rear sports diffuser
	_append_box(t_v, t_n, t_u, t_i, Vector3(0.0, 0.30, -2.02), Vector3(1.98, 0.22, 0.16))
	_commit_surface(mesh, t_v, t_n, t_u, t_i)

	# Surface 3: Alloy Wheel Rims + Sleek LED Headlights (+Z) & Rear Light Bar (-Z)
	var l_v := PackedVector3Array()
	var l_n := PackedVector3Array()
	var l_u := PackedVector2Array()
	var l_i := PackedInt32Array()
	for hx: float in [-0.74, 0.74]:
		_append_box(l_v, l_n, l_u, l_i, Vector3(hx, 0.64, 2.12), Vector3(0.46, 0.14, 0.08))
		_append_box(l_v, l_n, l_u, l_i, Vector3(hx, 0.74, -2.00), Vector3(0.54, 0.12, 0.08))
	# Chrome alloy rim caps on each wheel
	for wx: float in [-1.18, 1.18]:
		for wz: float in [-1.26, 1.26]:
			_append_wheel_cyl(l_v, l_n, l_u, l_i, Vector3(wx, 0.37, wz), 0.22, 0.08, 10)
	_commit_surface(mesh, l_v, l_n, l_u, l_i)

	return mesh


static func _append_tapered_block(verts: PackedVector3Array, norms: PackedVector3Array, uvs: PackedVector2Array, indices: PackedInt32Array, base_center: Vector3, bot_w: float, bot_l: float, top_w: float, top_l: float, height: float) -> void:
	## Frustum / sloped prism resting at base_center.y and rising +height along +Y.
	var bw: float = bot_w * 0.5
	var bl: float = bot_l * 0.5
	var tw: float = top_w * 0.5
	var tl: float = top_l * 0.5
	var y0: float = base_center.y
	var y1: float = base_center.y + height
	var cx: float = base_center.x
	var cz: float = base_center.z

	var b00 := Vector3(cx - bw, y0, cz - bl)
	var b10 := Vector3(cx + bw, y0, cz - bl)
	var b11 := Vector3(cx + bw, y0, cz + bl)
	var b01 := Vector3(cx - bw, y0, cz + bl)

	var t00 := Vector3(cx - tw, y1, cz - tl)
	var t10 := Vector3(cx + tw, y1, cz - tl)
	var t11 := Vector3(cx + tw, y1, cz + tl)
	var t01 := Vector3(cx - tw, y1, cz + tl)

	_append_quad(verts, norms, uvs, indices, t00, t10, t11, t01, Vector3.UP)
	_append_quad(verts, norms, uvs, indices, b01, b11, b10, b00, Vector3.DOWN)
	var n_back: Vector3 = (t01 - b01).cross(b11 - b01).normalized()
	if n_back.z < 0.0:
		n_back = -n_back
	_append_quad(verts, norms, uvs, indices, b01, t01, t11, b11, n_back)
	var n_front: Vector3 = (t10 - b10).cross(b00 - b10).normalized()
	if n_front.z > 0.0:
		n_front = -n_front
	_append_quad(verts, norms, uvs, indices, b10, t10, t00, b00, n_front)
	var n_right: Vector3 = (t11 - b11).cross(b10 - b11).normalized()
	if n_right.x < 0.0:
		n_right = -n_right
	_append_quad(verts, norms, uvs, indices, b11, t11, t10, b10, n_right)
	var n_left: Vector3 = (t00 - b00).cross(b01 - b00).normalized()
	if n_left.x > 0.0:
		n_left = -n_left
	_append_quad(verts, norms, uvs, indices, b00, t00, t01, b01, n_left)


static func _append_wheel_cyl(verts: PackedVector3Array, norms: PackedVector3Array, uvs: PackedVector2Array, indices: PackedInt32Array, center: Vector3, radius: float, width_x: float, segs: int) -> void:
	## Cylindrical wheel oriented along the X axle.
	var hx: float = width_x * 0.5
	var left_c := center + Vector3(-hx, 0.0, 0.0)
	var right_c := center + Vector3(hx, 0.0, 0.0)
	for i in range(segs):
		var a0: float = (float(i) / float(segs)) * TAU
		var a1: float = (float(i + 1) / float(segs)) * TAU
		var p0_l := left_c + Vector3(0.0, cos(a0) * radius, sin(a0) * radius)
		var p1_l := left_c + Vector3(0.0, cos(a1) * radius, sin(a1) * radius)
		var p0_r := right_c + Vector3(0.0, cos(a0) * radius, sin(a0) * radius)
		var p1_r := right_c + Vector3(0.0, cos(a1) * radius, sin(a1) * radius)
		var mid_a: float = (a0 + a1) * 0.5
		var tread_n := Vector3(0.0, cos(mid_a), sin(mid_a)).normalized()
		_append_quad(verts, norms, uvs, indices, p0_l, p1_l, p1_r, p0_r, tread_n)
		# Left & right wheel hub caps
		_append_quad(verts, norms, uvs, indices, left_c, p1_l, p0_l, left_c, Vector3.LEFT)
		_append_quad(verts, norms, uvs, indices, right_c, p0_r, p1_r, right_c, Vector3.RIGHT)


static func _commit_surface(mesh: ArrayMesh, verts: PackedVector3Array, norms: PackedVector3Array, uvs: PackedVector2Array, indices: PackedInt32Array) -> void:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


static func _append_box(verts: PackedVector3Array, norms: PackedVector3Array, uvs: PackedVector2Array, indices: PackedInt32Array, center: Vector3, sz: Vector3) -> void:
	var hx: float = sz.x * 0.5
	var hy: float = sz.y * 0.5
	var hz: float = sz.z * 0.5

	var p000 := center + Vector3(-hx, -hy, -hz)
	var p100 := center + Vector3(hx, -hy, -hz)
	var p110 := center + Vector3(hx, hy, -hz)
	var p010 := center + Vector3(-hx, hy, -hz)
	var p001 := center + Vector3(-hx, -hy, hz)
	var p101 := center + Vector3(hx, -hy, hz)
	var p111 := center + Vector3(hx, hy, hz)
	var p011 := center + Vector3(-hx, hy, hz)

	# 6 outward-oriented faces (Godot 4 CW front-face winding guaranteed by _append_quad)
	_append_quad(verts, norms, uvs, indices, p010, p110, p111, p011, Vector3.UP)
	_append_quad(verts, norms, uvs, indices, p001, p101, p100, p000, Vector3.DOWN)
	_append_quad(verts, norms, uvs, indices, p001, p011, p111, p101, Vector3.BACK)
	_append_quad(verts, norms, uvs, indices, p100, p110, p010, p000, Vector3.FORWARD)
	_append_quad(verts, norms, uvs, indices, p101, p111, p110, p100, Vector3.RIGHT)
	_append_quad(verts, norms, uvs, indices, p000, p010, p011, p001, Vector3.LEFT)


static func _append_quad(verts: PackedVector3Array, norms: PackedVector3Array, uvs: PackedVector2Array, indices: PackedInt32Array, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, outward_n: Vector3) -> void:
	var base: int = verts.size()
	verts.append(p0)
	verts.append(p1)
	verts.append(p2)
	verts.append(p3)
	for _k in range(4):
		norms.append(outward_n)
	uvs.append(Vector2(0.0, 0.0))
	uvs.append(Vector2(0.0, 1.0))
	uvs.append(Vector2(1.0, 1.0))
	uvs.append(Vector2(1.0, 0.0))

	# Godot 4 front-face winding is CW from outward_n -> (p1 - p0).cross(p2 - p0) points opposite outward_n
	var cross_n: Vector3 = (p1 - p0).cross(p2 - p0)
	if cross_n.dot(outward_n) > 0.0:
		indices.append(base)
		indices.append(base + 2)
		indices.append(base + 1)
		indices.append(base)
		indices.append(base + 3)
		indices.append(base + 2)
	else:
		indices.append(base)
		indices.append(base + 1)
		indices.append(base + 2)
		indices.append(base)
		indices.append(base + 2)
		indices.append(base + 3)
