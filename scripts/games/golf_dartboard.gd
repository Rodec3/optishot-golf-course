extends Node3D
class_name GolfDartboard

## Upright giant 3D regulation dartboard for multiplayer Golf Darts (First to 200):
## - Exact regulation 20-segment clockwise layout & Double / Triple / Bullseye scoring
## - Swept 3D segment intersection so fast golf balls never tunnel through the board
## - Color-coded 3D dart pins that stick into the board where each shot lands

const DartboardShader = preload("res://shaders/dartboard.gdshader")

const WEDGE_NUMBERS: PackedInt32Array = [
	20, 1, 18, 4, 13, 6, 10, 15, 2, 17,
	3, 19, 7, 16, 8, 11, 14, 9, 12, 5,
]

# Outer scoring ring fraction of full board disc (matches dartboard.gdshader)
const SCORING_RADIUS_RATIO := 0.84

var full_radius: float = 7.2        # Total circular disc radius in meters (including black number ring)
var scoring_radius: float = 6.048   # Outer edge of Double ring in meters
var board_center: Vector3 = Vector3(0.0, 8.2, -68.5)

var _board_mat: ShaderMaterial
var _markers_container: Node3D
var _flash_timer: float = 0.0


func _ready() -> void:
	_markers_container = Node3D.new()
	_markers_container.name = "DartMarkers"
	add_child(_markers_container)


func _process(delta: float) -> void:
	if _flash_timer > 0.0 and _board_mat != null:
		_flash_timer = maxf(0.0, _flash_timer - delta * 1.8)
		_board_mat.set_shader_parameter("flash_amount", _flash_timer)


func build_from_spec(spec: Dictionary, ground_y: float) -> void:
	for child in get_children():
		if child != _markers_container:
			child.queue_free()
	clear_markers()

	full_radius = float(spec.get("radius", 7.2))
	scoring_radius = full_radius * SCORING_RADIUS_RATIO
	var bx: float = float(spec.get("x", 0.0))
	var bz: float = float(spec.get("z", -68.5))
	var bottom_clearance: float = float(spec.get("bottom_clearance", 1.1))
	board_center = Vector3(bx, ground_y + bottom_clearance + full_radius, bz)

	# 1. Backing cylinder cabinet so the board has sturdy 3D thickness from any angle
	var backing_mesh := CylinderMesh.new()
	backing_mesh.top_radius = full_radius * 1.01
	backing_mesh.bottom_radius = full_radius * 1.01
	backing_mesh.height = 0.75
	backing_mesh.radial_segments = 48

	var backing_mat := StandardMaterial3D.new()
	backing_mat.albedo_color = Color(0.11, 0.12, 0.14)
	backing_mat.roughness = 0.72
	backing_mat.metallic = 0.25

	var backing_inst := MeshInstance3D.new()
	backing_inst.mesh = backing_mesh
	backing_inst.material_override = backing_mat
	backing_inst.position = board_center + Vector3(0.0, 0.0, -0.40)
	backing_inst.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	add_child(backing_inst)

	# 2. Front dartboard face with procedural regulation shader
	var face_plane := PlaneMesh.new()
	face_plane.size = Vector2(full_radius * 2.0, full_radius * 2.0)
	face_plane.orientation = PlaneMesh.FACE_Z

	_board_mat = ShaderMaterial.new()
	_board_mat.shader = DartboardShader

	var face_inst := MeshInstance3D.new()
	face_inst.name = "DartboardFace"
	face_inst.mesh = face_plane
	face_inst.material_override = _board_mat
	face_inst.position = board_center
	face_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(face_inst)

	# 3. Crisp 3D numbers around the outer black surround ring
	var num_r: float = full_radius * 0.92
	for i in range(20):
		var ang: float = (float(i) / 20.0) * TAU
		var nx: float = board_center.x + sin(ang) * num_r
		var ny: float = board_center.y + cos(ang) * num_r
		var nz: float = board_center.z + 0.08
		var lbl := Label3D.new()
		lbl.text = str(WEDGE_NUMBERS[i])
		lbl.font_size = 76
		lbl.pixel_size = clampf(full_radius * 0.0022, 0.012, 0.022)
		lbl.modulate = Color(0.98, 0.96, 0.88)
		lbl.outline_modulate = Color(0.02, 0.03, 0.04)
		lbl.outline_size = 12
		lbl.position = Vector3(nx, ny, nz)
		add_child(lbl)

	# 4. Sturdy steel support legs anchoring the board cleanly to the ground
	var leg_mat := StandardMaterial3D.new()
	leg_mat.albedo_color = Color(0.22, 0.25, 0.28)
	leg_mat.metallic = 0.55
	leg_mat.roughness = 0.45

	var leg_h: float = (board_center.y - ground_y) + 1.0
	var leg_mesh := CylinderMesh.new()
	leg_mesh.top_radius = 0.24
	leg_mesh.bottom_radius = 0.30
	leg_mesh.height = leg_h

	for side: float in [-1.0, 1.0]:
		var leg := MeshInstance3D.new()
		leg.mesh = leg_mesh
		leg.material_override = leg_mat
		leg.position = Vector3(
			board_center.x + side * (full_radius * 0.62),
			ground_y + leg_h * 0.5 - 0.5,
			board_center.z - 0.65
		)
		add_child(leg)

		# Rear diagonal brace strut
		var brace := MeshInstance3D.new()
		brace.mesh = leg_mesh
		brace.material_override = leg_mat
		brace.position = Vector3(
			board_center.x + side * (full_radius * 0.62),
			ground_y + leg_h * 0.45,
			board_center.z - 3.0
		)
		brace.rotation_degrees = Vector3(-26.0, 0.0, 0.0)
		add_child(brace)


func clear_markers() -> void:
	if _markers_container == null:
		return
	for c in _markers_container.get_children():
		c.queue_free()


func get_center_world() -> Vector3:
	return board_center


func check_ball_segment(prev_pos: Vector3, curr_pos: Vector3, ball_vel: Vector3) -> Dictionary:
	## Swept segment check against the dartboard plane at z == board_center.z.
	## Prevents fast golf balls from tunneling through the board.
	var bz: float = board_center.z
	# Ball plays from +Z toward -Z, crossing z = bz from front (>= bz) to back (<= bz)
	var prev_d: float = prev_pos.z - bz
	var curr_d: float = curr_pos.z - bz
	if not (prev_d >= -0.15 and curr_d <= 0.15 and (prev_d > curr_d)):
		return { "hit": false }

	var denom: float = prev_pos.z - curr_pos.z
	var t: float = clampf((prev_pos.z - bz) / denom, 0.0, 1.0) if absf(denom) > 0.0001 else 0.5
	var hit_pt: Vector3 = prev_pos.lerp(curr_pos, t)

	var local_x: float = hit_pt.x - board_center.x
	var local_y: float = hit_pt.y - board_center.y
	var dist_m: float = Vector2(local_x, local_y).length()
	if dist_m > full_radius:
		return { "hit": false }

	var eval: Dictionary = score_local_hit(local_x, local_y, scoring_radius)

	# Trigger shader impact ripple
	if _board_mat != null:
		var uv_x: float = 0.5 + (local_x / (full_radius * 2.0))
		var uv_y: float = 0.5 - (local_y / (full_radius * 2.0))
		_board_mat.set_shader_parameter("last_hit_uv", Vector2(uv_x, uv_y))
		_flash_timer = 1.0
		_board_mat.set_shader_parameter("flash_amount", 1.0)

	# Realistic dull thud rebound off the sisal dartboard face
	var rebound_vel := Vector3(ball_vel.x * 0.25, maxf(1.0, ball_vel.y * 0.2), absf(ball_vel.z) * 0.22 + 1.5)

	return {
		"hit": true,
		"hit_pos": Vector3(hit_pt.x, hit_pt.y, bz + 0.08),
		"new_velocity": rebound_vel,
		"points": int(eval["points"]),
		"label": str(eval["label"]),
		"ring": str(eval["ring"]),
		"segment": int(eval["segment"]),
		"multiplier": int(eval["multiplier"]),
	}


func add_dart_marker(hit_pos: Vector3, player_color: Color) -> void:
	var root := Node3D.new()
	root.position = hit_pos
	_markers_container.add_child(root)

	# Glowing color-coded dart pin + flights stuck straight into the board!
	var pin_mat := StandardMaterial3D.new()
	pin_mat.albedo_color = player_color
	pin_mat.emission_enabled = true
	pin_mat.emission = player_color
	pin_mat.emission_energy_multiplier = 1.15
	pin_mat.roughness = 0.25

	var tip_sphere := SphereMesh.new()
	tip_sphere.radius = 0.22
	tip_sphere.height = 0.44
	var tip_inst := MeshInstance3D.new()
	tip_inst.mesh = tip_sphere
	tip_inst.material_override = pin_mat
	root.add_child(tip_inst)

	var shaft := CylinderMesh.new()
	shaft.top_radius = 0.06
	shaft.bottom_radius = 0.04
	shaft.height = 1.15
	var shaft_inst := MeshInstance3D.new()
	shaft_inst.mesh = shaft
	shaft_inst.material_override = pin_mat
	shaft_inst.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	shaft_inst.position = Vector3(0.0, 0.0, 0.58)
	root.add_child(shaft_inst)

	# Crossed dart tail flights
	var fin := BoxMesh.new()
	fin.size = Vector3(0.46, 0.05, 0.40)
	for rot_z: float in [0.0, 90.0]:
		var f_inst := MeshInstance3D.new()
		f_inst.mesh = fin
		f_inst.material_override = pin_mat
		f_inst.rotation_degrees = Vector3(0.0, 0.0, rot_z)
		f_inst.position = Vector3(0.0, 0.0, 1.05)
		root.add_child(f_inst)


static func score_local_hit(local_x: float, local_y: float, score_r: float) -> Dictionary:
	var r: float = Vector2(local_x, local_y).length() / maxf(0.1, score_r)
	if r > 1.0:
		return { "points": 0, "label": "OUTER RIM (0)", "ring": "rim", "segment": 0, "multiplier": 0 }
	if r <= 0.065:
		return { "points": 50, "label": "DOUBLE BULLSEYE! (50)", "ring": "double_bull", "segment": 25, "multiplier": 2 }
	if r <= 0.155:
		return { "points": 25, "label": "OUTER BULL (25)", "ring": "outer_bull", "segment": 25, "multiplier": 1 }

	# Clockwise angle from 12 o'clock (+Y up, +X right)
	var ang: float = atan2(local_x, local_y)
	if ang < 0.0:
		ang += TAU
	var slice_w: float = TAU / 20.0
	var shifted: float = fmod(ang + slice_w * 0.5, TAU)
	var idx: int = clampi(floori(shifted / slice_w), 0, 19)
	var seg: int = WEDGE_NUMBERS[idx]

	if r >= 0.56 and r <= 0.64:
		return {
			"points": seg * 3,
			"label": "TRIPLE %d! (%d)" % [seg, seg * 3],
			"ring": "triple",
			"segment": seg,
			"multiplier": 3,
		}
	if r >= 0.90 and r <= 1.00:
		return {
			"points": seg * 2,
			"label": "DOUBLE %d! (%d)" % [seg, seg * 2],
			"ring": "double",
			"segment": seg,
			"multiplier": 2,
		}
	return {
		"points": seg,
		"label": "SINGLE %d (%d)" % [seg, seg],
		"ring": "single",
		"segment": seg,
		"multiplier": 1,
	}
