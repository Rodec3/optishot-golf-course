extends Node3D
class_name VoxelBuilding

## High-detail destructible 3D voxel building with gravity-driven structural collapse:
## - Small beveled architectural cubes (0.60m - 0.65m, 1,000 - 1,900+ voxels per building)
## - 3 detailed multi-story blueprints: Clocktower Keep, Glass Skyscraper, Grand Castle Citadel
## - Vertical column + horizontal cantilever gravity solver (unsupported overhangs drop immediately)
## - Floor load-stress buckling & Center-of-Mass tipping when base columns are destroyed
## - Multi-block Rigid-Body Toppling Chunks that visibly tilt, fall under gravity, and shatter on impact
## - 3D heightfield rubble piling + expanding impact/collapse dust cloud puffs

signal impact_occurred(blocks_blasted: int, blocks_collapsed: int, integrity_pct: float)
signal building_destroyed(total_blocks: int)

const VoxelBlockShader = preload("res://shaders/voxel_block.gdshader")

const BLOCK_STONE := 1
const BLOCK_BRICK := 2
const BLOCK_CONCRETE := 3
const BLOCK_WOOD := 4
const BLOCK_STEEL := 5
const BLOCK_ROOF := 6
const BLOCK_GLASS := 7
const BLOCK_LIT_WINDOW := 8
const BLOCK_GOLD := 9

const GRAVITY_CHUNK := 15.5
const GRAVITY_DEBRIS := 19.5
const MAX_CANTILEVER_SOLID := 4
const MAX_CANTILEVER_GLASS := 3

var voxel_size: float = 0.62
var origin_world: Vector3 = Vector3.ZERO
var grid_w: int = 13
var grid_h: int = 24
var grid_d: int = 13
var collapse_threshold: float = 0.28

var initial_block_count: int = 0
var initial_ground_anchors: int = 1
var remaining_block_count: int = 0
var is_destroyed: bool = false

# Intact structural grid: Vector3i -> int block_type
var _blocks: Dictionary = {}
# Rubble pile heightfield: Vector2i(rx, rz) -> float accumulated rubble height
var _rubble_heights: Dictionary = {}

# Active physics entities
var _chunks: Array = []      # Toppling multi-voxel rigid chunks that shatter on ground impact
var _debris_list: Array = [] # Individual bouncing/piling voxel cubes
var _dust_puffs: Array = []  # Expanding translucent dust clouds on impact & collapse

# Delayed structural cascade timer (makes pillars buckle & collapse over 1-2s!)
var _cascade_timer: float = 0.0
var _cascade_checks_left: int = 0
var _last_epicenter: Vector3 = Vector3.ZERO

var _intact_mm_inst: MultiMeshInstance3D
var _debris_mm_inst: MultiMeshInstance3D
var _dust_mm_inst: MultiMeshInstance3D

var _box_mesh: BoxMesh
var _dust_mesh: SphereMesh
var _voxel_mat: ShaderMaterial
var _dust_mat: StandardMaterial3D
var _ground_y_fn: Callable


func _ready() -> void:
	_box_mesh = BoxMesh.new()
	_box_mesh.size = Vector3.ONE

	_voxel_mat = ShaderMaterial.new()
	_voxel_mat.shader = VoxelBlockShader

	_intact_mm_inst = MultiMeshInstance3D.new()
	_intact_mm_inst.name = "IntactVoxels"
	_intact_mm_inst.material_override = _voxel_mat
	add_child(_intact_mm_inst)

	_debris_mm_inst = MultiMeshInstance3D.new()
	_debris_mm_inst.name = "FallingDebrisAndChunks"
	_debris_mm_inst.material_override = _voxel_mat
	add_child(_debris_mm_inst)

	_dust_mesh = SphereMesh.new()
	_dust_mesh.radius = 0.5
	_dust_mesh.height = 1.0
	_dust_mesh.radial_segments = 10
	_dust_mesh.rings = 6

	_dust_mat = StandardMaterial3D.new()
	_dust_mat.vertex_color_use_as_albedo = true
	_dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dust_mat.roughness = 1.0
	_dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_dust_mm_inst = MultiMeshInstance3D.new()
	_dust_mm_inst.name = "CollapseDust"
	_dust_mm_inst.material_override = _dust_mat
	_dust_mm_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_dust_mm_inst)


func build_from_spec(spec: Dictionary, ground_height: float, ground_query: Callable) -> void:
	_blocks.clear()
	_rubble_heights.clear()
	_chunks.clear()
	_debris_list.clear()
	_dust_puffs.clear()
	is_destroyed = false
	_cascade_checks_left = 0
	_ground_y_fn = ground_query

	voxel_size = float(spec.get("voxel_size", 0.62))
	grid_w = int(spec.get("width", 13))
	grid_d = int(spec.get("depth", 13))
	grid_h = int(spec.get("height", 24))
	collapse_threshold = float(spec.get("collapse_threshold", 0.28))

	var bx: float = float(spec.get("x", 0.0))
	var bz: float = float(spec.get("z", -82.0))
	origin_world = Vector3(bx, ground_height, bz)

	var style: String = str(spec.get("style", "clocktower"))
	match style:
		"skyscraper":
			_generate_skyscraper()
		"citadel":
			_generate_citadel()
		_:
			_generate_clocktower()

	initial_block_count = _blocks.size()
	initial_ground_anchors = maxi(1, _count_ground_anchors())
	remaining_block_count = initial_block_count
	_rebuild_intact_multimesh()
	_rebuild_dynamic_multimesh()
	_rebuild_dust_multimesh()


func get_integrity_pct() -> float:
	if initial_block_count <= 0:
		return 0.0
	return (float(remaining_block_count) / float(initial_block_count)) * 100.0


func get_destroyed_count() -> int:
	return maxi(0, initial_block_count - remaining_block_count)


func get_center_world() -> Vector3:
	return origin_world + Vector3(0.0, float(grid_h) * voxel_size * 0.42, 0.0)


func is_collapsing() -> bool:
	return (not _chunks.is_empty()) or _cascade_checks_left > 0


func check_ball_collision(ball_pos: Vector3, ball_vel: Vector3) -> Dictionary:
	if is_destroyed or _blocks.is_empty():
		return { "hit": false }

	var half_w: float = float(grid_w) * voxel_size * 0.5 + 1.4
	var half_d: float = float(grid_d) * voxel_size * 0.5 + 1.4
	var max_h: float = float(grid_h) * voxel_size + 1.4
	if absf(ball_pos.x - origin_world.x) > half_w or absf(ball_pos.z - origin_world.z) > half_d:
		return { "hit": false }
	if ball_pos.y < origin_world.y - 1.0 or ball_pos.y > origin_world.y + max_h:
		return { "hit": false }

	var local_g: Vector3i = _world_to_grid(ball_pos)
	var hit_cell := Vector3i(-999, -999, -999)
	var best_d2: float = 999.0

	for dx in range(-2, 3):
		for dy in range(-2, 3):
			for dz in range(-2, 3):
				var c := Vector3i(local_g.x + dx, local_g.y + dy, local_g.z + dz)
				if not _blocks.has(c):
					continue
				var cw: Vector3 = _grid_to_world(c)
				var d2: float = ball_pos.distance_squared_to(cw)
				var thresh: float = voxel_size * 0.85
				if d2 <= thresh * thresh and d2 < best_d2:
					best_d2 = d2
					hit_cell = c

	if hit_cell.x == -999:
		return { "hit": false }

	var speed: float = ball_vel.length()
	# Generous kinetic blast radius for small cubes (blasts dramatic 2m-3.8m holes!)
	var blast_radius_m: float = clampf(1.35 + speed * 0.052, 1.4, 3.8)
	var hit_world: Vector3 = _grid_to_world(hit_cell)
	var hit_type: int = int(_blocks[hit_cell])
	_last_epicenter = hit_world

	var blasted_cells: Array[Vector3i] = []
	var cell_r: int = ceili(blast_radius_m / voxel_size) + 1
	for dx in range(-cell_r, cell_r + 1):
		for dy in range(-cell_r, cell_r + 1):
			for dz in range(-cell_r, cell_r + 1):
				var c := Vector3i(hit_cell.x + dx, hit_cell.y + dy, hit_cell.z + dz)
				if not _blocks.has(c):
					continue
				var cw: Vector3 = _grid_to_world(c)
				var dist: float = hit_world.distance_to(cw)
				var btype: int = int(_blocks[c])
				var eff_r: float = blast_radius_m * (1.42 if btype in [BLOCK_GLASS, BLOCK_LIT_WINDOW] else (0.90 if btype in [BLOCK_STONE, BLOCK_STEEL] else 1.12))
				if dist <= eff_r:
					blasted_cells.append(c)

	var blast_dir: Vector3 = ball_vel.normalized() if speed > 0.5 else Vector3(0.0, 0.2, -1.0)
	for c: Vector3i in blasted_cells:
		var btype: int = int(_blocks[c])
		_blocks.erase(c)
		_spawn_debris(c, btype, hit_world, blast_dir, speed, false)

	_spawn_dust_burst(hit_world, 12, 1.6, Color(0.86, 0.82, 0.76, 0.55))

	# Run immediate gravity-driven structural stability & collapse check
	var collapse_res: Dictionary = _evaluate_structural_stability(hit_world)
	var collapsed_count: int = int(collapse_res.get("collapsed_count", 0))
	var collapsed_all: bool = bool(collapse_res.get("collapsed_all", false))

	# Schedule 3 follow-up structural stress ticks so buckling pillars cascade naturally over time!
	if not collapsed_all:
		_cascade_checks_left = 3
		_cascade_timer = 0.22

	_rebuild_intact_multimesh()
	_rebuild_dynamic_multimesh()
	_rebuild_dust_multimesh()

	# Ball penetrates glass/wood cleanly and ricochets off heavy masonry
	var new_vel: Vector3
	if hit_type in [BLOCK_GLASS, BLOCK_LIT_WINDOW] or (hit_type == BLOCK_WOOD and speed > 30.0):
		new_vel = ball_vel * 0.74
	else:
		var out_n: Vector3 = (ball_pos - hit_world).normalized()
		if out_n.length_squared() < 0.05:
			out_n = Vector3(0.0, 0.25, 1.0).normalized()
		new_vel = ball_vel.bounce(out_n) * 0.34

	emit_signal("impact_occurred", blasted_cells.size(), collapsed_count, get_integrity_pct())
	if collapsed_all:
		emit_signal("building_destroyed", initial_block_count)

	return {
		"hit": true,
		"new_velocity": new_vel,
		"blocks_blasted": blasted_cells.size(),
		"blocks_collapsed": collapsed_count,
		"collapsed_all": collapsed_all,
	}


func _process(delta: float) -> void:
	var dt: float = minf(delta, 0.04)

	# 1. Delayed structural cascade ticks (delayed pillar buckling & secondary collapses)
	if _cascade_checks_left > 0 and not is_destroyed:
		_cascade_timer -= dt
		if _cascade_timer <= 0.0:
			_cascade_checks_left -= 1
			_cascade_timer = 0.24
			var res: Dictionary = _evaluate_structural_stability(_last_epicenter)
			var c_cnt: int = int(res.get("collapsed_count", 0))
			var c_all: bool = bool(res.get("collapsed_all", false))
			if c_cnt > 0 or c_all:
				_rebuild_intact_multimesh()
				emit_signal("impact_occurred", 0, c_cnt, get_integrity_pct())
				if c_all:
					emit_signal("building_destroyed", initial_block_count)

	var any_dynamic_moved := false

	# 2. Simulate rigid-body tilting/falling structural chunks!
	for i in range(_chunks.size() - 1, -1, -1):
		any_dynamic_moved = true
		var ch: Dictionary = _chunks[i]
		var pos: Vector3 = ch["pos"]
		var vel: Vector3 = ch["vel"]
		var basis: Basis = ch["basis"]
		var avel: Vector3 = ch["avel"]
		var age: float = float(ch["age"]) + dt
		ch["age"] = age

		vel.y -= GRAVITY_CHUNK * dt
		pos += vel * dt

		var avel_mag: float = avel.length()
		if avel_mag > 0.001:
			basis = Basis(avel / avel_mag, avel_mag * dt) * basis
			basis = basis.orthonormalized()

		ch["pos"] = pos
		ch["vel"] = vel
		ch["basis"] = basis

		# Check if lowest corner of the falling chunk has slammed into ground/rubble
		var offsets: Array = ch["offsets"]
		var hit_ground := false
		var lowest_y: float = 9999.0
		var impact_pt: Vector3 = pos
		for off_v in offsets:
			var wp: Vector3 = pos + (basis * (off_v as Vector3))
			var gy: float = _get_rubble_floor_y(wp.x, wp.z)
			if wp.y <= gy + voxel_size * 0.55:
				hit_ground = true
				if wp.y < lowest_y:
					lowest_y = wp.y
					impact_pt = wp
				break

		if hit_ground or age > 3.2:
			_shatter_chunk(ch, impact_pt)
			_chunks.remove_at(i)

	# 3. Simulate individual bouncing, spinning, piling voxel debris cubes
	for item in _debris_list:
		if bool(item["sleeping"]):
			continue
		any_dynamic_moved = true
		var vel: Vector3 = item["vel"]
		var pos: Vector3 = item["pos"]
		var rot: Vector3 = item["rot"]
		var avel: Vector3 = item["avel"]

		vel.y -= GRAVITY_DEBRIS * dt
		pos += vel * dt
		rot += avel * dt

		var floor_y: float = _get_rubble_floor_y(pos.x, pos.z) + voxel_size * 0.46
		if pos.y <= floor_y:
			pos.y = floor_y
			if absf(vel.y) > 2.4:
				vel.y = -vel.y * randf_range(0.24, 0.38)
				vel.x *= 0.62
				vel.z *= 0.62
				avel *= 0.58
			else:
				# Settle onto the 3D rubble pile and raise the local rubble mound height!
				vel = Vector3.ZERO
				avel = Vector3.ZERO
				item["sleeping"] = true
				_add_to_rubble_pile(pos.x, pos.z)

		item["pos"] = pos
		item["vel"] = vel
		item["rot"] = rot
		item["avel"] = avel

	if any_dynamic_moved:
		_rebuild_dynamic_multimesh()

	# 4. Animate expanding/fading impact & collapse dust clouds
	if not _dust_puffs.is_empty():
		for i in range(_dust_puffs.size() - 1, -1, -1):
			var puff: Dictionary = _dust_puffs[i]
			var age: float = float(puff["age"]) + dt
			var max_age: float = float(puff["max_age"])
			if age >= max_age:
				_dust_puffs.remove_at(i)
				continue
			puff["age"] = age
			var ppos: Vector3 = puff["pos"]
			var pvel: Vector3 = puff["vel"]
			pvel *= exp(-1.8 * dt)
			pvel.y += 0.9 * dt
			puff["pos"] = ppos + pvel * dt
			puff["vel"] = pvel
			puff["scale"] = float(puff["scale"]) + float(puff["grow_rate"]) * dt
		_rebuild_dust_multimesh()


func _evaluate_structural_stability(epicenter: Vector3) -> Dictionary:
	if is_destroyed or _blocks.is_empty():
		return { "collapsed_count": 0, "collapsed_all": false }

	var detached_total: Array[Vector3i] = []

	# A. Vertical-Load + Horizontal-Cantilever Gravity Support Solver
	#    Each cell gets its minimum horizontal cantilever distance from a vertical load-bearing column.
	var cantilever_dist: Dictionary = {}
	var queue: Array[Vector3i] = []

	# 1. Mark all ground-anchored blocks (y == 0) with cantilever distance 0
	for cell: Vector3i in _blocks.keys():
		if cell.y == 0:
			cantilever_dist[cell] = 0
			queue.append(cell)

	# 2. Propagate vertical support upward first, and limited horizontal cantilever sideways
	var head := 0
	var side_dirs: Array[Vector3i] = [
		Vector3i(1, 0, 0), Vector3i(-1, 0, 0),
		Vector3i(0, 0, 1), Vector3i(0, 0, -1),
	]
	while head < queue.size():
		var cur: Vector3i = queue[head]
		head += 1
		var cur_cost: int = int(cantilever_dist[cur])
		var cur_type: int = int(_blocks[cur])

		# Straight up (+Y): masonry/steel/wood transfers vertical load at 0 extra cantilever cost
		var up := Vector3i(cur.x, cur.y + 1, cur.z)
		if _blocks.has(up):
			var up_extra: int = 1 if cur_type in [BLOCK_GLASS, BLOCK_LIT_WINDOW] else 0
			var new_up_cost: int = cur_cost + up_extra
			var max_up: int = MAX_CANTILEVER_GLASS if int(_blocks[up]) in [BLOCK_GLASS, BLOCK_LIT_WINDOW] else MAX_CANTILEVER_SOLID
			if new_up_cost <= max_up and (not cantilever_dist.has(up) or new_up_cost < int(cantilever_dist[up])):
				cantilever_dist[up] = new_up_cost
				queue.append(up)

		# Sideways cantilever (+1 cost per horizontal step, capped at MAX_CANTILEVER)
		for d: Vector3i in side_dirs:
			var nxt: Vector3i = cur + d
			if not _blocks.has(nxt):
				continue
			var ntype: int = int(_blocks[nxt])
			var max_c: int = MAX_CANTILEVER_GLASS if ntype in [BLOCK_GLASS, BLOCK_LIT_WINDOW] else MAX_CANTILEVER_SOLID
			var new_cost: int = cur_cost + 1
			if new_cost <= max_c and (not cantilever_dist.has(nxt) or new_cost < int(cantilever_dist[nxt])):
				cantilever_dist[nxt] = new_cost
				queue.append(nxt)

	# Any block that failed vertical+cantilever support detaches under gravity!
	var unsupported: Array[Vector3i] = []
	for cell: Vector3i in _blocks.keys():
		if not cantilever_dist.has(cell):
			unsupported.append(cell)

	if not unsupported.is_empty():
		_detach_cells_as_gravity_chunks(unsupported, epicenter, Vector3.ZERO)
		detached_total.append_array(unsupported)

	# B. Floor Load-Stress Buckling & Center-of-Mass Tipping Check
	remaining_block_count = _blocks.size()
	var collapsed_all := false

	if remaining_block_count > 0:
		var ground_anchors: int = _count_ground_anchors()
		var anchor_ratio: float = float(ground_anchors) / float(initial_ground_anchors)
		var integrity_ratio: float = float(remaining_block_count) / maxf(1.0, float(initial_block_count))

		# Check Center-of-Mass offset vs base support bounding box (causes realistic sideways topple!)
		var tip_dir := _compute_tip_direction()
		var overloaded := _check_floor_overload()

		if integrity_ratio <= collapse_threshold or anchor_ratio <= 0.36 or overloaded or tip_dir.length() > 0.1 or remaining_block_count <= 25:
			collapsed_all = true
			var leftover: Array[Vector3i] = []
			for c: Vector3i in _blocks.keys():
				leftover.append(c)
			var fall_dir: Vector3 = tip_dir if tip_dir.length() > 0.1 else (origin_world - epicenter)
			fall_dir.y = 0.0
			if fall_dir.length_squared() < 0.05:
				fall_dir = Vector3(1.0, 0.0, -0.4)
			fall_dir = fall_dir.normalized()
			_detach_cells_as_gravity_chunks(leftover, epicenter, fall_dir, true)
			detached_total.append_array(leftover)
			remaining_block_count = 0
			is_destroyed = true
			_spawn_dust_burst(origin_world + Vector3(0.0, 3.0, 0.0), 28, 3.4, Color(0.84, 0.80, 0.74, 0.62))

	return {
		"collapsed_count": detached_total.size(),
		"collapsed_all": collapsed_all,
	}


func _compute_tip_direction() -> Vector3:
	# If the center of mass of upper floors drifts outside (or right to the edge of)
	# the remaining ground-level support footprint, return the lean/topple vector!
	var min_bx: float = 9999.0
	var max_bx: float = -9999.0
	var min_bz: float = 9999.0
	var max_bz: float = -9999.0
	var base_cnt := 0

	var com_x: float = 0.0
	var com_z: float = 0.0
	var total_w: float = 0.0

	for cell: Vector3i in _blocks.keys():
		if cell.y <= 1:
			base_cnt += 1
			min_bx = minf(min_bx, float(cell.x))
			max_bx = maxf(max_bx, float(cell.x))
			min_bz = minf(min_bz, float(cell.z))
			max_bz = maxf(max_bz, float(cell.z))
		var weight: float = 1.0 + float(cell.y) * 0.15
		com_x += float(cell.x) * weight
		com_z += float(cell.z) * weight
		total_w += weight

	if base_cnt == 0 or total_w <= 0.0:
		return Vector3(1.0, 0.0, 0.0)

	com_x /= total_w
	com_z /= total_w

	# Slight stability margin inset (1.2 voxels) so heavily undermined sides topple dramatically!
	var margin := 1.2
	var tip_x: float = 0.0
	var tip_z: float = 0.0
	if com_x < min_bx + margin:
		tip_x = -1.0
	elif com_x > max_bx - margin:
		tip_x = 1.0
	if com_z < min_bz + margin:
		tip_z = -1.0
	elif com_z > max_bz - margin:
		tip_z = 1.0

	return Vector3(tip_x, 0.0, tip_z)


func _check_floor_overload() -> bool:
	# Check lower structural floors (y = 0..4): if remaining load-bearing columns cannot
	# hold the weight of upper stories above them, trigger a catastrophic pancake collapse!
	var blocks_by_y: Dictionary = {}
	var solid_by_y: Dictionary = {}
	for cell: Vector3i in _blocks.keys():
		var y: int = cell.y
		blocks_by_y[y] = int(blocks_by_y.get(y, 0)) + 1
		var bt: int = int(_blocks[cell])
		if not (bt in [BLOCK_GLASS, BLOCK_LIT_WINDOW]):
			solid_by_y[y] = int(solid_by_y.get(y, 0)) + 1

	var weight_above := 0
	for y in range(grid_h, -1, -1):
		var floor_cnt: int = int(blocks_by_y.get(y, 0))
		var solid_cnt: int = int(solid_by_y.get(y, 0))
		if y <= 5 and weight_above > 180:
			# If fewer than 1 load-bearing column block per 42 upper blocks remains, floor buckles!
			if solid_cnt == 0 or (float(weight_above) / float(solid_cnt)) > 42.0:
				return true
		weight_above += floor_cnt
	return false


func _detach_cells_as_gravity_chunks(cells: Array[Vector3i], epicenter: Vector3, forced_tip_dir: Vector3, split_for_full_collapse: bool = false) -> void:
	# Group detached cells into connected clusters so large roof/wall sections fall & tilt TOGETHER!
	var cell_set: Dictionary = {}
	for c: Vector3i in cells:
		if _blocks.has(c):
			cell_set[c] = int(_blocks[c])
			_blocks.erase(c)

	var visited: Dictionary = {}
	var dirs: Array[Vector3i] = [
		Vector3i(1, 0, 0), Vector3i(-1, 0, 0),
		Vector3i(0, 1, 0), Vector3i(0, -1, 0),
		Vector3i(0, 0, 1), Vector3i(0, 0, -1),
	]

	for start_c: Vector3i in cell_set.keys():
		if visited.has(start_c):
			continue
		var cluster: Array[Vector3i] = []
		var q: Array[Vector3i] = [start_c]
		visited[start_c] = true
		var h := 0
		# Cap individual chunk size during full collapse (~140 blocks) so the building breaks into
		# 3-6 awesome crashing chunks instead of 1 monolithic solid cube!
		var max_chunk_blocks := 135 if split_for_full_collapse else 180
		while h < q.size() and cluster.size() < max_chunk_blocks:
			var cur: Vector3i = q[h]
			h += 1
			cluster.append(cur)
			for d: Vector3i in dirs:
				var nxt: Vector3i = cur + d
				if cell_set.has(nxt) and not visited.has(nxt):
					visited[nxt] = true
					q.append(nxt)

		if cluster.size() < 6:
			for c: Vector3i in cluster:
				_spawn_debris(c, int(cell_set[c]), epicenter, Vector3(0.0, -0.4, 0.0), 6.0, true)
		else:
			_spawn_falling_chunk(cluster, cell_set, epicenter, forced_tip_dir)


func _spawn_falling_chunk(cluster: Array[Vector3i], cell_types: Dictionary, epicenter: Vector3, forced_tip_dir: Vector3) -> void:
	var com := Vector3.ZERO
	for c: Vector3i in cluster:
		com += _grid_to_world(c)
	com /= float(cluster.size())

	var offsets: Array = []
	var colors: Array = []
	for c: Vector3i in cluster:
		offsets.append(_grid_to_world(c) - com)
		colors.append(_color_for_block(int(cell_types[c]), c))

	# Tilt naturally toward the blown-out crater / tip direction under gravity torque!
	var lean_dir: Vector3 = forced_tip_dir
	if lean_dir.length_squared() < 0.05:
		lean_dir = (epicenter - com)
		lean_dir.y = 0.0
		if lean_dir.length_squared() < 0.05:
			lean_dir = Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
		lean_dir = lean_dir.normalized()

	var rot_axis: Vector3 = Vector3.UP.cross(lean_dir)
	if rot_axis.length_squared() < 0.05:
		rot_axis = Vector3.RIGHT
	else:
		rot_axis = rot_axis.normalized()

	var avel: Vector3 = rot_axis * randf_range(0.65, 1.45) + Vector3(randf_range(-0.2, 0.2), randf_range(-0.35, 0.35), randf_range(-0.2, 0.2))
	var vel: Vector3 = lean_dir * randf_range(0.8, 2.6) + Vector3(0.0, -0.8, 0.0)

	_chunks.append({
		"pos": com,
		"vel": vel,
		"basis": Basis.IDENTITY,
		"avel": avel,
		"offsets": offsets,
		"colors": colors,
		"age": 0.0,
	})


func _shatter_chunk(ch: Dictionary, impact_pt: Vector3) -> void:
	var pos: Vector3 = ch["pos"]
	var vel: Vector3 = ch["vel"]
	var basis: Basis = ch["basis"]
	var offsets: Array = ch["offsets"]
	var colors: Array = ch["colors"]

	_spawn_dust_burst(impact_pt + Vector3(0.0, 0.6, 0.0), mini(14, maxi(4, offsets.size() / 10)), 2.2, Color(0.84, 0.80, 0.74, 0.52))

	for i in range(offsets.size()):
		var off: Vector3 = offsets[i]
		var wp: Vector3 = pos + (basis * off)
		var out: Vector3 = wp - impact_pt
		out.y = absf(out.y) * 0.4 + 0.5
		if out.length_squared() < 0.01:
			out = Vector3(randf_range(-1.0, 1.0), 0.6, randf_range(-1.0, 1.0))
		out = out.normalized()

		var scatter_spd: float = clampf(vel.length() * 0.45, 2.2, 9.5)
		var dvel: Vector3 = vel * 0.25 + out * (scatter_spd * randf_range(0.55, 1.25))
		dvel.y = maxf(dvel.y, randf_range(1.2, 4.8))

		_debris_list.append({
			"pos": wp,
			"vel": dvel,
			"rot": basis.get_euler(),
			"avel": Vector3(randf_range(-7.0, 7.0), randf_range(-7.0, 7.0), randf_range(-7.0, 7.0)),
			"color": colors[i],
			"sleeping": false,
		})

	# Keep debris count bounded for smooth 60+ FPS even on giant 1,900-voxel collapses
	while _debris_list.size() > 1800:
		_debris_list.remove_at(0)


func _spawn_debris(cell: Vector3i, btype: int, epicenter: Vector3, blast_dir: Vector3, impact_speed: float, is_collapse: bool) -> void:
	var pos: Vector3 = _grid_to_world(cell)
	var outward: Vector3 = pos - epicenter
	if outward.length_squared() < 0.01:
		outward = Vector3(randf_range(-1.0, 1.0), 0.5, randf_range(-1.0, 1.0))
	outward = outward.normalized()

	var vel: Vector3
	if is_collapse:
		vel = Vector3(
			outward.x * randf_range(0.8, 3.5) + randf_range(-1.2, 1.2),
			randf_range(-0.6, 2.2),
			outward.z * randf_range(0.8, 3.5) + randf_range(-1.2, 1.2)
		)
	else:
		var impulse: float = clampf(impact_speed * 0.34, 4.5, 21.0)
		vel = (blast_dir * 0.52 + outward * 0.48).normalized() * impulse * randf_range(0.7, 1.35)
		vel.y += randf_range(2.2, 7.2)

	_debris_list.append({
		"pos": pos,
		"vel": vel,
		"rot": Vector3.ZERO,
		"avel": Vector3(randf_range(-8.0, 8.0), randf_range(-8.0, 8.0), randf_range(-8.0, 8.0)),
		"color": _color_for_block(btype, cell),
		"sleeping": false,
	})


func _spawn_dust_burst(center: Vector3, count: int, base_scale: float, tint: Color) -> void:
	for _i in range(count):
		_dust_puffs.append({
			"pos": center + Vector3(randf_range(-1.2, 1.2), randf_range(-0.4, 1.2), randf_range(-1.2, 1.2)),
			"vel": Vector3(randf_range(-3.6, 3.6), randf_range(0.8, 3.8), randf_range(-3.6, 3.6)),
			"scale": base_scale * randf_range(0.55, 1.15),
			"grow_rate": randf_range(1.4, 3.0),
			"age": 0.0,
			"max_age": randf_range(1.1, 2.3),
			"color": tint,
		})
	while _dust_puffs.size() > 140:
		_dust_puffs.remove_at(0)


func _get_rubble_floor_y(wx: float, wz: float) -> float:
	var base_y: float = origin_world.y
	if _ground_y_fn.is_valid():
		base_y = float(_ground_y_fn.call(wx, wz))
	var cell_sz: float = voxel_size * 1.15
	var key := Vector2i(floori(wx / cell_sz), floori(wz / cell_sz))
	return base_y + float(_rubble_heights.get(key, 0.0))


func _add_to_rubble_pile(wx: float, wz: float) -> void:
	var cell_sz: float = voxel_size * 1.15
	var key := Vector2i(floori(wx / cell_sz), floori(wz / cell_sz))
	var cur: float = float(_rubble_heights.get(key, 0.0))
	# Cap rubble mound nicely so fallen cubes form an organic jagged heap up to ~3.5m tall
	_rubble_heights[key] = minf(cur + voxel_size * 0.42, 3.6)


func _count_ground_anchors() -> int:
	var count := 0
	for cell: Vector3i in _blocks.keys():
		if cell.y == 0:
			count += 1
	return count


func _rebuild_intact_multimesh() -> void:
	var count: int = _blocks.size()
	if count == 0:
		_intact_mm_inst.multimesh = null
		return

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _box_mesh
	mm.instance_count = count

	var scale_vec := Vector3.ONE * (voxel_size * 0.985)
	var i := 0
	for cell: Vector3i in _blocks.keys():
		var btype: int = int(_blocks[cell])
		var pos: Vector3 = _grid_to_world(cell)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(scale_vec), pos))
		mm.set_instance_color(i, _color_for_block(btype, cell))
		i += 1

	_intact_mm_inst.multimesh = mm


func _rebuild_dynamic_multimesh() -> void:
	var chunk_voxels := 0
	for ch in _chunks:
		chunk_voxels += (ch["offsets"] as Array).size()

	var total: int = _debris_list.size() + chunk_voxels
	if total == 0:
		_debris_mm_inst.multimesh = null
		return

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _box_mesh
	mm.instance_count = total

	var idx := 0
	var chunk_scale := Vector3.ONE * (voxel_size * 0.98)
	for ch in _chunks:
		var cpos: Vector3 = ch["pos"]
		var cbasis: Basis = ch["basis"]
		var scaled_b: Basis = cbasis.scaled(chunk_scale)
		var offsets: Array = ch["offsets"]
		var colors: Array = ch["colors"]
		for k in range(offsets.size()):
			var wp: Vector3 = cpos + (cbasis * (offsets[k] as Vector3))
			mm.set_instance_transform(idx, Transform3D(scaled_b, wp))
			mm.set_instance_color(idx, colors[k])
			idx += 1

	var debris_scale := Vector3.ONE * (voxel_size * 0.92)
	for item in _debris_list:
		var rot: Vector3 = item["rot"]
		var basis := Basis.from_euler(rot).scaled(debris_scale)
		mm.set_instance_transform(idx, Transform3D(basis, item["pos"]))
		mm.set_instance_color(idx, item["color"])
		idx += 1

	_debris_mm_inst.multimesh = mm


func _rebuild_dust_multimesh() -> void:
	var count: int = _dust_puffs.size()
	if count == 0:
		_dust_mm_inst.multimesh = null
		return

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _dust_mesh
	mm.instance_count = count

	for i in range(count):
		var puff: Dictionary = _dust_puffs[i]
		var age_frac: float = clampf(float(puff["age"]) / maxf(0.1, float(puff["max_age"])), 0.0, 1.0)
		var sc: float = float(puff["scale"])
		var c: Color = puff["color"]
		var fade_c := Color(c.r, c.g, c.b, c.a * (1.0 - age_frac) * (1.0 - age_frac))
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * sc), puff["pos"]))
		mm.set_instance_color(i, fade_c)

	_dust_mm_inst.multimesh = mm


func _grid_to_world(c: Vector3i) -> Vector3:
	var x: float = origin_world.x + (float(c.x) - float(grid_w - 1) * 0.5) * voxel_size
	var y: float = origin_world.y + (float(c.y) + 0.5) * voxel_size
	var z: float = origin_world.z + (float(c.z) - float(grid_d - 1) * 0.5) * voxel_size
	return Vector3(x, y, z)


func _world_to_grid(pos: Vector3) -> Vector3i:
	var gx: int = roundi((pos.x - origin_world.x) / voxel_size + float(grid_w - 1) * 0.5)
	var gy: int = floori((pos.y - origin_world.y) / voxel_size)
	var gz: int = roundi((pos.z - origin_world.z) / voxel_size + float(grid_d - 1) * 0.5)
	return Vector3i(gx, gy, gz)


func _color_for_block(btype: int, cell: Vector3i) -> Color:
	var h: int = absi((cell.x * 73856093) ^ (cell.y * 19349663) ^ (cell.z * 83492791)) % 100
	var shade: float = 0.90 + float(h) * 0.002 # subtle 0.90..1.10 masonry variation
	match btype:
		BLOCK_STONE:
			return Color(0.50 * shade, 0.53 * shade, 0.56 * shade, 1.0)
		BLOCK_BRICK:
			return Color(0.76 * shade, 0.30 * shade, 0.22 * shade, 1.0)
		BLOCK_CONCRETE:
			return Color(0.80 * shade, 0.79 * shade, 0.74 * shade, 1.0)
		BLOCK_WOOD:
			return Color(0.56 * shade, 0.38 * shade, 0.21 * shade, 1.0)
		BLOCK_STEEL:
			return Color(0.24 * shade, 0.28 * shade, 0.33 * shade, 1.0)
		BLOCK_ROOF:
			return Color(0.22 * shade, 0.32 * shade, 0.54 * shade, 1.0)
		BLOCK_GLASS:
			return Color(0.38, 0.72, 0.94, 0.65)
		BLOCK_LIT_WINDOW:
			return Color(1.0, 0.88, 0.48, 0.35)
		BLOCK_GOLD:
			return Color(1.0, 0.84, 0.22, 0.35)
		_:
			return Color(0.7, 0.7, 0.7, 1.0)


# ==============================================================================
# ARCHITECTURAL VOXEL BLUEPRINTS (Detailed Small Cubes, 100% Ground-Supported)
# ==============================================================================

func _generate_clocktower() -> void:
	# Stage 1: Detailed 4-Story Medieval Clocktower Keep (13 x 24 x 13)
	var cx: int = grid_w / 2
	var cz: int = grid_d / 2
	for y in range(grid_h):
		for x in range(grid_w):
			for z in range(grid_d):
				if y <= 17:
					# Main tower shaft (x: 1..w-2, z: 1..d-2), with wider stone base plinth & cornice ledges
					var in_plinth: bool = (y == 0 or y == 5 or y == 10 or y == 15)
					var min_e: int = 0 if in_plinth else 1
					var max_ex: int = (grid_w - 1) if in_plinth else (grid_w - 2)
					var max_ez: int = (grid_d - 1) if in_plinth else (grid_d - 2)
					if x < min_e or x > max_ex or z < min_e or z > max_ez:
						continue
					var on_edge: bool = (x == min_e or x == max_ex or z == min_e or z == max_ez)
					var is_corner: bool = (x <= 2 or x >= grid_w - 3) and (z <= 2 or z >= grid_d - 3)

					# Solid floor slabs at y = 5, 10, 15
					if y == 5 or y == 10 or y == 15:
						_blocks[Vector3i(x, y, z)] = BLOCK_CONCRETE if on_edge else BLOCK_WOOD
						continue

					var is_inner_post: bool = (absi(x - cx) == 2 and absi(z - cz) == 2)

					# Ground floor (y = 0..4): thick stone foundation plinth at y=0 + stone piers & interior oak posts
					if y <= 4:
						var is_arch: bool = (absi(x - cx) <= 1 and (z <= 1 or z >= grid_d - 2) and y >= 1 and y <= 3) or (absi(z - cz) <= 1 and (x <= 1 or x >= grid_w - 2) and y >= 1 and y <= 3)
						if y == 0:
							var on_plinth_ring: bool = (x <= 1 or x >= grid_w - 2 or z <= 1 or z >= grid_d - 2)
							if on_plinth_ring or is_inner_post:
								_blocks[Vector3i(x, y, z)] = BLOCK_STONE
						elif is_inner_post:
							_blocks[Vector3i(x, y, z)] = BLOCK_WOOD
						elif on_edge and not is_arch:
							_blocks[Vector3i(x, y, z)] = BLOCK_STONE if is_corner else BLOCK_BRICK
						continue

					# Belfry open gallery (y = 16..17): corner stone columns + oak belfry posts + golden bell
					if y >= 16:
						if (x <= 2 or x >= grid_w - 3) and (z <= 2 or z >= grid_d - 3):
							_blocks[Vector3i(x, y, z)] = BLOCK_STONE
						elif is_inner_post:
							_blocks[Vector3i(x, y, z)] = BLOCK_WOOD
						elif absi(x - cx) <= 1 and absi(z - cz) <= 1 and y == 16:
							_blocks[Vector3i(x, y, z)] = BLOCK_GOLD
						continue

					# Interior timber support columns visible when outer walls are blasted open!
					if is_inner_post:
						_blocks[Vector3i(x, y, z)] = BLOCK_WOOD
						continue

					# Middle stories (y = 6..14): brick facade, stone corner quoins, tall windows, and 4 glowing clock faces!
					if on_edge:
						var is_clock_zone: bool = (y >= 11 and y <= 13) and ((absi(x - cx) <= 1 and (z == 1 or z == grid_d - 2)) or (absi(z - cz) <= 1 and (x == 1 or x == grid_w - 2)))
						if is_clock_zone:
							var is_hand: bool = (y == 12 and (x == cx or z == cz)) or (y == 13 and (x == cx or z == cz))
							_blocks[Vector3i(x, y, z)] = BLOCK_STEEL if is_hand else BLOCK_LIT_WINDOW
						elif is_corner:
							_blocks[Vector3i(x, y, z)] = BLOCK_STONE if (y % 2 == 0) else BLOCK_CONCRETE
						elif (y >= 7 and y <= 9) and (x == cx - 2 or x == cx + 2 or z == cz - 2 or z == cz + 2):
							_blocks[Vector3i(x, y, z)] = BLOCK_LIT_WINDOW if ((x + y + z) % 3 == 0) else BLOCK_GLASS
						else:
							_blocks[Vector3i(x, y, z)] = BLOCK_BRICK
				else:
					# Stepped spire roof (y = 18..23): solid stone roof base at y=18 + steep pyramid + golden finial
					var inset: int = (y - 18) + 1
					if y == 18:
						if x >= 1 and x <= grid_w - 2 and z >= 1 and z <= grid_d - 2:
							_blocks[Vector3i(x, y, z)] = BLOCK_STONE
					elif x >= inset and x <= grid_w - 1 - inset and z >= inset and z <= grid_d - 1 - inset:
						_blocks[Vector3i(x, y, z)] = BLOCK_ROOF
					if y >= grid_h - 2 and x == cx and z == cz:
						_blocks[Vector3i(x, y, z)] = BLOCK_GOLD


func _generate_skyscraper() -> void:
	# Stage 2: Sleek 6-Story Modern Glass & Steel Skyscraper (15 x 26 x 13)
	var cx: int = grid_w / 2
	var cz: int = grid_d / 2
	for y in range(grid_h):
		for x in range(grid_w):
			for z in range(grid_d):
				# Radio antenna & gold beacon on top (y = 24..25)
				if y >= 24:
					if x == cx and z == cz:
						_blocks[Vector3i(x, y, z)] = BLOCK_GOLD if y == grid_h - 1 else BLOCK_STEEL
					continue

				# Setback penthouse (y = 20..23) anchored around central elevator core
				if y >= 20:
					if x < 4 or x > grid_w - 5 or z < 3 or z > grid_d - 4:
						continue
					var on_pe: bool = (x == 4 or x == grid_w - 5 or z == 3 or z == grid_d - 4)
					var in_pcore: bool = absi(x - cx) <= 1 and absi(z - cz) <= 1 and (x == cx - 1 or x == cx + 1 or z == cz - 1 or z == cz + 1)
					if y == 23:
						_blocks[Vector3i(x, y, z)] = BLOCK_CONCRETE
					elif in_pcore:
						_blocks[Vector3i(x, y, z)] = BLOCK_STEEL
					elif on_pe:
						var is_pcol: bool = ((x == 4 or x == grid_w - 5) and (z == 3 or z == grid_d - 4)) or x == cx or z == cz
						if y == 20:
							_blocks[Vector3i(x, y, z)] = BLOCK_CONCRETE
						elif y == 22:
							_blocks[Vector3i(x, y, z)] = BLOCK_STEEL
						else:
							_blocks[Vector3i(x, y, z)] = BLOCK_STEEL if is_pcol else (BLOCK_LIT_WINDOW if (x + z) % 2 == 0 else BLOCK_GLASS)
					continue

				# Ground floor open lobby (y = 0..3): perimeter columns + central elevator core!
				# Knocking out these lobby columns collapses the whole skyscraper under gravity!
				if y <= 3:
					var on_e: bool = (x == 0 or x == grid_w - 1 or z == 0 or z == grid_d - 1)
					var is_col: bool = on_e and ((x % 4 == 0 or x == grid_w - 1) and (z % 4 == 0 or z == grid_d - 1))
					var is_core: bool = absi(x - cx) <= 1 and absi(z - cz) <= 1 and (x == cx - 1 or x == cx + 1 or z == cz - 1 or z == cz + 1)
					var is_lobby_glass: bool = on_e and y >= 1 and (not is_col) and (absi(x - cx) > 1 or z != grid_d - 1)
					if is_col:
						_blocks[Vector3i(x, y, z)] = BLOCK_STONE if y == 0 else BLOCK_CONCRETE
					elif is_core:
						_blocks[Vector3i(x, y, z)] = BLOCK_STEEL
					elif is_lobby_glass and y == 3:
						_blocks[Vector3i(x, y, z)] = BLOCK_GLASS
					continue

				# Office tower stories (y = 4..19): concrete floor slabs every 4 blocks + glass curtain wall + steel elevator core
				var on_edge: bool = (x == 0 or x == grid_w - 1 or z == 0 or z == grid_d - 1)
				var is_core_wall: bool = absi(x - cx) <= 1 and absi(z - cz) <= 1 and (x == cx - 1 or x == cx + 1 or z == cz - 1 or z == cz + 1)
				if y % 4 == 0 or y == 19:
					if on_edge or x == 1 or x == grid_w - 2 or z == 1 or z == grid_d - 2 or (absi(x - cx) <= 2 and absi(z - cz) <= 2) or y == 19:
						_blocks[Vector3i(x, y, z)] = BLOCK_CONCRETE if on_edge else BLOCK_STEEL
				elif is_core_wall:
					_blocks[Vector3i(x, y, z)] = BLOCK_STEEL
				elif on_edge:
					var is_mullion: bool = (x == 0 or x == grid_w - 1) and (z == 0 or z == grid_d - 1)
					var is_pillar: bool = (x % 4 == 0 and (z == 0 or z == grid_d - 1)) or (z % 4 == 0 and (x == 0 or x == grid_w - 1))
					if is_mullion or is_pillar:
						_blocks[Vector3i(x, y, z)] = BLOCK_STEEL
					else:
						# Mix reflective glass with realistic warm-lit office rooms!
						var room_hash: int = ((x / 2) * 17 + (y / 4) * 31 + (z / 2) * 13) % 5
						_blocks[Vector3i(x, y, z)] = BLOCK_LIT_WINDOW if room_hash == 0 else BLOCK_GLASS


func _generate_citadel() -> void:
	# Stage 3: Grand Twin-Turret Gothic Castle Citadel (21 x 22 x 13)
	var cx: int = grid_w / 2
	var cz: int = grid_d / 2
	for y in range(grid_h):
		for x in range(grid_w):
			for z in range(grid_d):
				var in_left: bool = (x <= 6 and z >= 2 and z <= grid_d - 3)
				var in_right: bool = (x >= grid_w - 7 and z >= 2 and z <= grid_d - 3)
				var in_hall: bool = (x >= 7 and x <= grid_w - 8 and z >= 3 and z <= grid_d - 4)

				# Twin flanking castle turrets (height 0..20)
				if in_left or in_right:
					var lx: int = x if in_left else (x - (grid_w - 7))
					var lz: int = z - 2
					var tw: int = 7
					var td: int = grid_d - 4
					var on_te: bool = (lx == 0 or lx == tw - 1 or lz == 0 or lz == td - 1)
					var is_tcorner: bool = (lx == 0 or lx == tw - 1) and (lz == 0 or lz == td - 1)

					if y <= 14:
						if y == 0 or y == 5 or y == 10 or y == 14:
							if on_te or y == 14 or y == 5:
								_blocks[Vector3i(x, y, z)] = BLOCK_STONE if on_te else BLOCK_WOOD
						elif on_te:
							var is_door: bool = (y <= 3 and lx == 3 and (lz == 0 or lz == td - 1))
							var is_win: bool = (not is_tcorner) and (y in [7, 8, 12]) and (lx == 3 or lz == td / 2)
							if not is_door:
								if is_win:
									_blocks[Vector3i(x, y, z)] = BLOCK_LIT_WINDOW if y == 12 else BLOCK_GLASS
								else:
									_blocks[Vector3i(x, y, z)] = BLOCK_STONE if (is_tcorner or y <= 2) else BLOCK_BRICK
					elif y == 15:
						if on_te and ((lx + lz) % 2 == 0):
							_blocks[Vector3i(x, y, z)] = BLOCK_STONE
						elif lx >= 1 and lx <= tw - 2 and lz >= 1 and lz <= td - 2:
							_blocks[Vector3i(x, y, z)] = BLOCK_ROOF
					elif y <= 19:
						var inset: int = (y - 15)
						if lx >= inset and lx <= tw - 1 - inset and lz >= inset and lz <= td - 1 - inset:
							_blocks[Vector3i(x, y, z)] = BLOCK_GOLD if y == 19 else BLOCK_ROOF

				# Central Arched Gatehouse & Skybridge Keep (y = 0..21)
				elif in_hall:
					var on_he: bool = (z == 3 or z == grid_d - 4)
					if y <= 4:
						var in_pier_z: bool = (z <= 4 or z >= grid_d - 5)
						if in_pier_z and (x == 8 or x == grid_w - 9):
							_blocks[Vector3i(x, y, z)] = BLOCK_STONE
					elif y == 5 or y == 11:
						_blocks[Vector3i(x, y, z)] = BLOCK_STONE if on_he else BLOCK_WOOD
					elif y >= 6 and y <= 10:
						if on_he:
							var is_win: bool = (y >= 7 and y <= 9) and ((x - 7) % 2 == 1)
							_blocks[Vector3i(x, y, z)] = BLOCK_LIT_WINDOW if is_win else BLOCK_BRICK
						elif (z == 4 or z == grid_d - 5) and (x == 8 or x == grid_w - 9):
							_blocks[Vector3i(x, y, z)] = BLOCK_WOOD
					elif y == 12 and on_he and (x % 2 == 0):
						_blocks[Vector3i(x, y, z)] = BLOCK_STONE

					# Central Keep Spire rising from bridge roof (y = 12..21)
					if y >= 12 and absi(x - cx) <= 2 and absi(z - cz) <= 2:
						if y <= 16:
							var on_ke: bool = (absi(x - cx) == 2 or absi(z - cz) == 2)
							if y == 16 or on_ke:
								_blocks[Vector3i(x, y, z)] = BLOCK_LIT_WINDOW if (y == 14 and (x == cx or z == cz)) else BLOCK_CONCRETE
						elif y <= 18:
							var kin: int = y - 16
							if absi(x - cx) <= 2 - kin and absi(z - cz) <= 2 - kin:
								_blocks[Vector3i(x, y, z)] = BLOCK_ROOF
						elif x == cx and z == cz:
							_blocks[Vector3i(x, y, z)] = BLOCK_GOLD
