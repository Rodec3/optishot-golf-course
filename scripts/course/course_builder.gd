extends Node3D
class_name CourseBuilder

## Procedurally generates themed 3D golf holes & mini-game arenas from CourseData:
## - Themes:
##     * "realistic": Mowed terrain shader, Fresnel water, pine & oak forests
##     * "voxel" (Minecraft): Pixelated terraced terrain + dirt cliffs, cube trees, blocky clouds
##     * "arcade" (Mario): Cel-shaded checkerboard terrain, giant green warp pipes, spotted mushrooms
## - Interactive Game Props:
##     * Glowing concentric 3D Bullseye Targets + Yardage signs (Target Shooting)
##     * Spinning golden Aerial Bonus Rings (Mario course & Target Shooting)
##     * Championship Long Drive Grid & distance boards
##     * Destructible 3D VoxelBuilding (Voxel Demolition)

const CourseDataScript = preload("res://scripts/course/course_data.gd")
const VoxelBuildingScript = preload("res://scripts/games/voxel_building.gd")
const GolfDartboardScript = preload("res://scripts/games/golf_dartboard.gd")
const CarGridArenaScript = preload("res://scripts/games/car_grid_arena.gd")
const NavalFleetArenaScript = preload("res://scripts/games/naval_fleet_arena.gd")

const TerrainRealisticShader = preload("res://shaders/terrain.gdshader")
const TerrainVoxelShader = preload("res://shaders/terrain_voxel.gdshader")
const TerrainArcadeShader = preload("res://shaders/terrain_arcade.gdshader")

const WaterRealisticShader = preload("res://shaders/water.gdshader")
const WaterVoxelShader = preload("res://shaders/water_voxel.gdshader")
const WaterArcadeShader = preload("res://shaders/water_arcade.gdshader")

const FlagShader = preload("res://shaders/flag.gdshader")
const GreenGridShader = preload("res://shaders/green_grid.gdshader")
const FoliageRealisticShader = preload("res://shaders/foliage_realistic.gdshader")
const BarkRealisticShader = preload("res://shaders/bark_realistic.gdshader")

var terrain_mesh_instance: MeshInstance3D
var water_mesh_instance: MeshInstance3D
var green_grid_instance: MeshInstance3D
var flag_root: Node3D
var flag_pennant_material: ShaderMaterial
var aim_guide_root: Node3D
var aim_line_mesh: ImmediateMesh
var aim_ring_mesh: MeshInstance3D

var active_voxel_building: VoxelBuilding
var active_dartboard: GolfDartboard
var active_car_grid: CarGridArena
var active_naval_fleet: NavalFleetArena
var active_aerial_rings: Array = [] # Array of { "node": Node3D, "pos": Vector3, "radius": float, "points": int, "label": String, "collected": bool }

var _hole_container: Node3D
var _green_grid_visible: bool = false


func _ready() -> void:
	_hole_container = Node3D.new()
	_hole_container.name = "HoleGeometry"
	add_child(_hole_container)
	_create_aim_guide()


func _process(delta: float) -> void:
	# Gently spin uncollected floating golden bonus rings
	for ring in active_aerial_rings:
		var node: Node3D = ring["node"]
		if is_instance_valid(node):
			node.rotate_y(delta * (2.6 if bool(ring["collected"]) else 0.85))


func build_hole(course: CourseData) -> void:
	for child in _hole_container.get_children():
		child.queue_free()

	terrain_mesh_instance = null
	water_mesh_instance = null
	green_grid_instance = null
	flag_root = null
	flag_pennant_material = null
	active_voxel_building = null
	active_dartboard = null
	active_car_grid = null
	active_naval_fleet = null
	active_aerial_rings.clear()

	_build_terrain(course)
	_build_water(course)
	if course.uses_cup_and_pin():
		_build_green_grid(course)
		_build_pin_and_cup(course)
	_build_tee_markers(course)
	_build_yardage_stakes(course)
	_build_forest(course)
	_build_grass_tufts(course)
	_build_distant_mountains(course)
	_build_theme_sky_props(course)
	_build_pipes(course)
	_build_aerial_rings(course)
	_build_targets(course)
	_build_long_drive_grid(course)
	_build_voxel_building(course)
	_build_dartboard(course)
	_build_car_grid(course)
	_build_naval_fleet(course)

	set_green_grid_visible(_green_grid_visible)


func set_green_grid_visible(visible_state: bool) -> void:
	_green_grid_visible = visible_state
	if green_grid_instance != null:
		green_grid_instance.visible = visible_state


func reset_aerial_rings_for_shot() -> void:
	for ring in active_aerial_rings:
		ring["collected"] = false
		var mesh_inst: MeshInstance3D = ring["mesh"]
		if is_instance_valid(mesh_inst) and mesh_inst.material_override is StandardMaterial3D:
			var m := mesh_inst.material_override as StandardMaterial3D
			m.albedo_color = Color(1.0, 0.84, 0.14)
			m.emission = Color(1.0, 0.78, 0.12)
			m.emission_energy_multiplier = 0.85


func mark_aerial_ring_collected(idx: int) -> void:
	if idx < 0 or idx >= active_aerial_rings.size():
		return
	active_aerial_rings[idx]["collected"] = true
	var mesh_inst: MeshInstance3D = active_aerial_rings[idx]["mesh"]
	if is_instance_valid(mesh_inst) and mesh_inst.material_override is StandardMaterial3D:
		var m := mesh_inst.material_override as StandardMaterial3D
		m.albedo_color = Color(0.28, 1.0, 0.64)
		m.emission = Color(0.28, 1.0, 0.64)
		m.emission_energy_multiplier = 2.2


func update_flag_visibility(ball_pos: Vector3, pin_pos: Vector3, on_green: bool) -> void:
	if flag_root == null:
		return
	var dist := Vector2(ball_pos.x - pin_pos.x, ball_pos.z - pin_pos.z).length()
	flag_root.visible = not (on_green and dist < 2.2)


func update_aim_guide(course: CourseData, ball_pos: Vector3, aim_yaw_rad: float, target_dist_m: float, visible_state: bool) -> void:
	if aim_guide_root == null:
		return
	aim_guide_root.visible = visible_state
	if not visible_state:
		return

	var fwd := Vector3(sin(aim_yaw_rad), 0.0, -cos(aim_yaw_rad))
	var clamped_dist := clampf(target_dist_m, 2.0, 290.0)
	var has_water: bool = not course.water_hazards.is_empty()

	aim_line_mesh.clear_surfaces()
	aim_line_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	var steps := 36
	for i in range(steps + 1):
		var frac := float(i) / float(steps)
		var d := frac * clamped_dist
		var wx := ball_pos.x + fwd.x * d
		var wz := ball_pos.z + fwd.z * d
		var wy := course.get_height_at(wx, wz)
		if has_water:
			wy = maxf(wy, course.water_level)
		aim_line_mesh.surface_add_vertex(Vector3(wx, wy + 0.14, wz))
	aim_line_mesh.surface_end()

	var lx := ball_pos.x + fwd.x * clamped_dist
	var lz := ball_pos.z + fwd.z * clamped_dist
	var ly := course.get_height_at(lx, lz)
	if has_water:
		ly = maxf(ly, course.water_level)
	aim_ring_mesh.global_position = Vector3(lx, ly + 0.08, lz)
	var ring_scale := clampf(clamped_dist * 0.018, 0.35, 3.6)
	aim_ring_mesh.scale = Vector3(ring_scale, 1.0, ring_scale)


func apply_environment_preset(world_env: WorldEnvironment, sun: DirectionalLight3D, preset: String, theme: String = "realistic") -> void:
	if world_env == null or world_env.environment == null or sun == null:
		return
	var env := world_env.environment
	var sky_shader_mat: ShaderMaterial = null
	var sky_proc_mat: ProceduralSkyMaterial = null
	if env.sky != null and env.sky.sky_material is ShaderMaterial:
		sky_shader_mat = env.sky.sky_material as ShaderMaterial
	elif env.sky != null and env.sky.sky_material is ProceduralSkyMaterial:
		sky_proc_mat = env.sky.sky_material as ProceduralSkyMaterial

	var top_col: Color
	var hor_col: Color
	var gnd_col: Color
	var cloud_lit: Color
	var cloud_shd: Color
	var halo_col: Color
	var cloud_cov: float = 0.44

	match preset:
		"noon":
			sun.rotation_degrees = Vector3(-56.0, -32.0, 0.0)
			sun.light_color = Color(1.0, 0.97, 0.92)
			sun.light_energy = 1.90
			env.fog_light_color = Color(0.66, 0.80, 0.94)
			env.fog_sun_scatter = 0.22
			env.fog_density = 0.00055
			env.ambient_light_energy = 0.40
			top_col = Color(0.10, 0.48, 0.90) if theme == "arcade" else Color(0.11, 0.34, 0.68)
			hor_col = Color(0.56, 0.84, 0.98) if theme == "arcade" else Color(0.58, 0.76, 0.90)
			gnd_col = Color(0.32, 0.44, 0.34)
			cloud_lit = Color(1.0, 0.99, 0.97)
			cloud_shd = Color(0.48, 0.58, 0.72)
			halo_col = Color(1.0, 0.95, 0.84)
			cloud_cov = 0.38 if theme == "realistic" else 0.12
		"golden":
			sun.rotation_degrees = Vector3(-16.0, -54.0, 0.0)
			sun.light_color = Color(1.0, 0.74, 0.46)
			sun.light_energy = 1.65
			env.fog_light_color = Color(0.88, 0.64, 0.45)
			env.fog_sun_scatter = 0.48
			env.fog_density = 0.00095
			env.ambient_light_energy = 0.32
			top_col = Color(0.16, 0.28, 0.54)
			hor_col = Color(0.92, 0.58, 0.36)
			gnd_col = Color(0.38, 0.30, 0.24)
			cloud_lit = Color(1.0, 0.80, 0.56)
			cloud_shd = Color(0.38, 0.34, 0.46)
			halo_col = Color(1.0, 0.64, 0.30)
			cloud_cov = 0.52 if theme == "realistic" else 0.18
		_:
			sun.rotation_degrees = Vector3(-34.0, -40.0, 0.0)
			sun.light_color = Color(1.0, 0.94, 0.84)
			sun.light_energy = 1.78
			env.fog_light_color = Color(0.68, 0.80, 0.90)
			env.fog_sun_scatter = 0.30
			env.fog_density = 0.00078
			env.ambient_light_energy = 0.36
			top_col = Color(0.12, 0.48, 0.88) if theme == "arcade" else Color(0.14, 0.36, 0.68)
			hor_col = Color(0.66, 0.86, 0.96) if theme == "arcade" else Color(0.62, 0.78, 0.90)
			gnd_col = Color(0.32, 0.40, 0.34)
			cloud_lit = Color(1.0, 0.97, 0.92)
			cloud_shd = Color(0.46, 0.56, 0.68)
			halo_col = Color(1.0, 0.88, 0.68)
			cloud_cov = 0.45 if theme == "realistic" else 0.14

	if sky_shader_mat != null:
		sky_shader_mat.set_shader_parameter("sky_top_color", top_col)
		sky_shader_mat.set_shader_parameter("sky_horizon_color", hor_col)
		sky_shader_mat.set_shader_parameter("ground_horizon_color", gnd_col)
		sky_shader_mat.set_shader_parameter("cloud_lit_color", cloud_lit)
		sky_shader_mat.set_shader_parameter("cloud_shadow_color", cloud_shd)
		sky_shader_mat.set_shader_parameter("sun_halo_color", halo_col)
		sky_shader_mat.set_shader_parameter("cloud_coverage", cloud_cov)
	elif sky_proc_mat != null:
		sky_proc_mat.sky_top_color = top_col
		sky_proc_mat.sky_horizon_color = hor_col
		sky_proc_mat.ground_horizon_color = gnd_col


func _build_terrain(course: CourseData) -> void:
	var min_x := course.bounds_min_x
	var max_x := course.bounds_max_x
	var min_z := course.bounds_min_z
	var max_z := course.bounds_max_z
	var size_x := max_x - min_x
	var size_z := max_z - min_z

	var cell_m := 1.8 if course.theme == "realistic" else 2.0
	var cols := clampi(int(size_x / cell_m), 110, 180)
	var rows := clampi(int(size_z / cell_m), 110, 230)
	var vert_count := (cols + 1) * (rows + 1)

	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	verts.resize(vert_count)
	normals.resize(vert_count)
	uvs.resize(vert_count)

	var idx := 0
	for r in range(rows + 1):
		var v := float(r) / float(rows)
		var z := lerpf(min_z, max_z, v)
		for c in range(cols + 1):
			var u := float(c) / float(cols)
			var x := lerpf(min_x, max_x, u)
			var y := course.get_height_at(x, z)
			verts[idx] = Vector3(x, y, z)
			normals[idx] = course.get_normal_at(x, z, 0.65 if course.theme == "voxel" else 0.45)
			uvs[idx] = Vector2(u, v)
			idx += 1

	var indices := PackedInt32Array()
	indices.resize(cols * rows * 6)
	var ii := 0
	var stride := cols + 1
	for r in range(rows):
		for c in range(cols):
			var i00 := r * stride + c
			var i10 := i00 + 1
			var i01 := (r + 1) * stride + c
			var i11 := i01 + 1
			indices[ii] = i00
			indices[ii + 1] = i10
			indices[ii + 2] = i11
			indices[ii + 3] = i00
			indices[ii + 4] = i11
			indices[ii + 5] = i01
			ii += 6

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var splat_res := 512 if course.theme == "realistic" else 256
	var splat_img := Image.create(splat_res, splat_res, false, Image.FORMAT_RGBA8)
	for py in range(splat_res):
		var v := (float(py) + 0.5) / float(splat_res)
		var wz := lerpf(min_z, max_z, v)
		for px in range(splat_res):
			var u := (float(px) + 0.5) / float(splat_res)
			var wx := lerpf(min_x, max_x, u)
			splat_img.set_pixel(px, py, course.get_splat_weights(wx, wz))
	var splat_tex := ImageTexture.create_from_image(splat_img)

	var mat := ShaderMaterial.new()
	match course.theme:
		"voxel":
			mat.shader = TerrainVoxelShader
		"arcade":
			mat.shader = TerrainArcadeShader
		_:
			mat.shader = TerrainRealisticShader

	mat.set_shader_parameter("splat_map", splat_tex)
	mat.set_shader_parameter("bounds_min", Vector2(min_x, min_z))
	mat.set_shader_parameter("bounds_size", Vector2(size_x, size_z))
	mat.set_shader_parameter("tee_center", course.tee_box_center)
	mat.set_shader_parameter("tee_half_size", course.tee_box_half_size)
	mat.set_shader_parameter("tee_rot_rad", course.tee_box_rot_rad)
	if course.theme == "realistic":
		mat.set_shader_parameter("water_level", course.water_level)
		mat.set_shader_parameter("has_water", 1.0 if not course.water_hazards.is_empty() else 0.0)

	terrain_mesh_instance = MeshInstance3D.new()
	terrain_mesh_instance.name = "Terrain"
	terrain_mesh_instance.mesh = mesh
	terrain_mesh_instance.material_override = mat
	terrain_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hole_container.add_child(terrain_mesh_instance)


func _build_water(course: CourseData) -> void:
	if course.water_hazards.is_empty():
		return

	var size_x := course.bounds_max_x - course.bounds_min_x
	var size_z := course.bounds_max_z - course.bounds_min_z
	var plane := PlaneMesh.new()
	plane.size = Vector2(size_x, size_z)
	plane.subdivide_width = 56
	plane.subdivide_depth = 56

	var mat := ShaderMaterial.new()
	match course.theme:
		"voxel":
			mat.shader = WaterVoxelShader
		"arcade":
			mat.shader = WaterArcadeShader
		_:
			mat.shader = WaterRealisticShader

	water_mesh_instance = MeshInstance3D.new()
	water_mesh_instance.name = "Water"
	water_mesh_instance.mesh = plane
	water_mesh_instance.material_override = mat
	water_mesh_instance.position = Vector3(
		(course.bounds_min_x + course.bounds_max_x) * 0.5,
		course.water_level,
		(course.bounds_min_z + course.bounds_max_z) * 0.5
	)
	water_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hole_container.add_child(water_mesh_instance)


func _build_green_grid(course: CourseData) -> void:
	var gc := course.green_center
	var pad_x := course.green_radius.x + course.green_fringe_width + 3.0
	var pad_z := course.green_radius.y + course.green_fringe_width + 3.0
	var steps_x := 44
	var steps_z := 44

	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var vert_count := (steps_x + 1) * (steps_z + 1)
	verts.resize(vert_count)
	colors.resize(vert_count)

	var idx := 0
	for rz in range(steps_z + 1):
		var vz := float(rz) / float(steps_z)
		var wz := lerpf(gc.y - pad_z, gc.y + pad_z, vz)
		for rx in range(steps_x + 1):
			var vx := float(rx) / float(steps_x)
			var wx := lerpf(gc.x - pad_x, gc.x + pad_x, vx)
			var wy := course.get_height_at(wx, wz) + 0.035
			var n := course.get_normal_at(wx, wz, 0.35)
			var splat := course.get_splat_weights(wx, wz)
			var g_mask := clampf(splat.g + splat.a * 0.35, 0.0, 1.0)
			verts[idx] = Vector3(wx, wy, wz)
			colors[idx] = Color(clampf(n.x * 2.0 + 0.5, 0.0, 1.0), clampf(n.z * 2.0 + 0.5, 0.0, 1.0), g_mask, 1.0)
			idx += 1

	var indices := PackedInt32Array()
	indices.resize(steps_x * steps_z * 6)
	var ii := 0
	var stride := steps_x + 1
	for rz in range(steps_z):
		for rx in range(steps_x):
			var i00 := rz * stride + rx
			var i10 := i00 + 1
			var i01 := (rz + 1) * stride + rx
			var i11 := i01 + 1
			indices[ii] = i00
			indices[ii + 1] = i10
			indices[ii + 2] = i11
			indices[ii + 3] = i00
			indices[ii + 4] = i11
			indices[ii + 5] = i01
			ii += 6

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var mat := ShaderMaterial.new()
	mat.shader = GreenGridShader

	green_grid_instance = MeshInstance3D.new()
	green_grid_instance.name = "GreenGrid"
	green_grid_instance.mesh = mesh
	green_grid_instance.material_override = mat
	green_grid_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	green_grid_instance.visible = _green_grid_visible
	_hole_container.add_child(green_grid_instance)


func _build_pin_and_cup(course: CourseData) -> void:
	var pin_pos := course.get_pin_position_3d()

	var cup_holder := Node3D.new()
	cup_holder.name = "CupAndPin"
	cup_holder.position = pin_pos
	_hole_container.add_child(cup_holder)

	var cup_mesh := CylinderMesh.new()
	cup_mesh.top_radius = 0.054
	cup_mesh.bottom_radius = 0.054
	cup_mesh.height = 0.03
	var cup_mat := StandardMaterial3D.new()
	cup_mat.albedo_color = Color(0.04, 0.05, 0.05)
	var cup_inst := MeshInstance3D.new()
	cup_inst.mesh = cup_mesh
	cup_inst.material_override = cup_mat
	cup_inst.position = Vector3(0.0, 0.008, 0.0)
	cup_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cup_holder.add_child(cup_inst)

	var rim_mesh := TorusMesh.new()
	rim_mesh.inner_radius = 0.050
	rim_mesh.outer_radius = 0.062
	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color(0.95, 0.95, 0.92)
	var rim_inst := MeshInstance3D.new()
	rim_inst.mesh = rim_mesh
	rim_inst.material_override = rim_mat
	rim_inst.position = Vector3(0.0, 0.018, 0.0)
	rim_inst.scale = Vector3(1.0, 0.35, 1.0)
	cup_holder.add_child(rim_inst)

	flag_root = Node3D.new()
	flag_root.name = "Flagstick"
	cup_holder.add_child(flag_root)

	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.016 if course.theme == "arcade" else 0.013
	pole_mesh.bottom_radius = 0.018 if course.theme == "arcade" else 0.014
	pole_mesh.height = 2.65 if course.theme == "arcade" else 2.45
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(1.0, 0.96, 0.28) if course.theme == "arcade" else Color(0.95, 0.95, 0.92)
	var pole_inst := MeshInstance3D.new()
	pole_inst.mesh = pole_mesh
	pole_inst.material_override = pole_mat
	pole_inst.position = Vector3(0.0, pole_mesh.height * 0.5, 0.0)
	flag_root.add_child(pole_inst)

	var pennant_mesh := PlaneMesh.new()
	pennant_mesh.size = Vector2(0.72, 0.44) if course.theme == "arcade" else Vector2(0.62, 0.40)
	pennant_mesh.subdivide_width = 12
	pennant_mesh.subdivide_depth = 4
	pennant_mesh.orientation = PlaneMesh.FACE_Z

	flag_pennant_material = ShaderMaterial.new()
	flag_pennant_material.shader = FlagShader
	flag_pennant_material.set_shader_parameter("wind_speed", course.wind_speed_mph)
	if course.theme == "voxel":
		flag_pennant_material.set_shader_parameter("flag_color", Color(0.18, 0.82, 0.42))
	elif course.theme == "arcade":
		flag_pennant_material.set_shader_parameter("flag_color", Color(0.96, 0.14, 0.18))
		flag_pennant_material.set_shader_parameter("stripe_color", Color(1.0, 0.88, 0.12))

	var flag_pivot := Node3D.new()
	flag_pivot.position = Vector3(0.0, pole_mesh.height - 0.24, 0.0)
	var wind_rad := deg_to_rad(course.wind_direction_deg)
	var wind_dir := Vector3(sin(wind_rad), 0.0, -cos(wind_rad))
	flag_pivot.rotation.y = atan2(-wind_dir.z, wind_dir.x)
	flag_root.add_child(flag_pivot)

	var pennant_inst := MeshInstance3D.new()
	pennant_inst.mesh = pennant_mesh
	pennant_inst.material_override = flag_pennant_material
	pennant_inst.position = Vector3(pennant_mesh.size.x * 0.5, 0.0, 0.0)
	flag_pivot.add_child(pennant_inst)


func _build_tee_markers(course: CourseData) -> void:
	var tee_pos := course.get_tee_position_3d()
	var mat_gold := StandardMaterial3D.new()
	if course.has_tee_sets():
		mat_gold.albedo_color = course.get_active_tee_color()
	else:
		mat_gold.albedo_color = Color(0.98, 0.22, 0.20) if course.theme == "arcade" else Color(0.92, 0.76, 0.24)
	mat_gold.metallic = 0.35
	mat_gold.roughness = 0.32

	var marker_mesh: Mesh
	if course.theme == "voxel":
		var b := BoxMesh.new()
		b.size = Vector3(0.32, 0.32, 0.32)
		marker_mesh = b
	else:
		var s := SphereMesh.new()
		s.radius = 0.14
		s.height = 0.24
		marker_mesh = s

	for side: float in [-1.0, 1.0]:
		var mx: float = tee_pos.x + side * 3.2
		var mz: float = tee_pos.z + 0.2
		var my: float = course.get_height_at(mx, mz) + 0.14
		var m := MeshInstance3D.new()
		m.mesh = marker_mesh
		m.material_override = mat_gold
		m.position = Vector3(mx, my, mz)
		_hole_container.add_child(m)


func _build_yardage_stakes(course: CourseData) -> void:
	if course.mode != "stroke_play":
		return
	var pin_2d := course.pin_pos_2d
	var tee_2d := course.tee_pos_2d
	var hole_dist_yd := pin_2d.distance_to(tee_2d) * CourseDataScript.YARDS_PER_METER
	if hole_dist_yd < 210.0:
		return

	var stake_configs := [
		{ "yards": 150.0, "color": Color(0.95, 0.95, 0.95) },
		{ "yards": 100.0, "color": Color(0.86, 0.18, 0.18) },
	]
	var post_mesh := CylinderMesh.new()
	post_mesh.top_radius = 0.055
	post_mesh.bottom_radius = 0.06
	post_mesh.height = 1.35

	for cfg in stake_configs:
		var target_m := float(cfg["yards"]) * CourseDataScript.METERS_PER_YARD
		var best_pt := _find_fairway_point_at_pin_dist(course, target_m)
		if best_pt == Vector2.INF:
			continue
		var mat := StandardMaterial3D.new()
		mat.albedo_color = cfg["color"]
		for side: float in [-1.0, 1.0]:
			var sx: float = best_pt.x + side * 22.0
			var sz: float = best_pt.y
			var sy: float = course.get_height_at(sx, sz) + 0.65
			var post := MeshInstance3D.new()
			post.mesh = post_mesh
			post.material_override = mat
			post.position = Vector3(sx, sy, sz)
			_hole_container.add_child(post)


func _find_fairway_point_at_pin_dist(course: CourseData, target_m: float) -> Vector2:
	if course.fairway_path.size() < 2:
		return Vector2.INF
	var pin := course.pin_pos_2d
	var best := Vector2.INF
	var best_err := 9999.0
	for i in range(course.fairway_path.size() - 1):
		var a_d: Dictionary = course.fairway_path[i]
		var b_d: Dictionary = course.fairway_path[i + 1]
		var a := Vector2(float(a_d["x"]), float(a_d["z"]))
		var b := Vector2(float(b_d["x"]), float(b_d["z"]))
		for s in range(11):
			var p := a.lerp(b, float(s) / 10.0)
			var err := absf(p.distance_to(pin) - target_m)
			if err < best_err:
				best_err = err
				best = p
	return best if best_err < 18.0 else Vector2.INF


func _build_forest(course: CourseData) -> void:
	var pines: Array = []
	var oaks: Array = []
	var voxel_trees: Array = []
	var mushrooms: Array = []
	var lollipops: Array = []

	for t in course.tree_colliders:
		match str(t.get("kind", "pine")):
			"oak": oaks.append(t)
			"voxel_tree": voxel_trees.append(t)
			"mushroom": mushrooms.append(t)
			"lollipop": lollipops.append(t)
			_: pines.append(t)

	if not pines.is_empty(): _add_pine_multimeshes(pines)
	if not oaks.is_empty(): _add_oak_multimeshes(oaks)
	if not voxel_trees.is_empty(): _add_voxel_tree_multimeshes(voxel_trees)
	if not mushrooms.is_empty(): _add_mushroom_multimeshes(mushrooms)
	if not lollipops.is_empty(): _add_arcade_lollipop_multimeshes(lollipops)


func _make_organic_conifer_bough_mesh(radius: float, height: float, seed_val: int) -> ArrayMesh:
	## Sculpted jagged irregular pine bough skirt (NOT a smooth toy cone!)
	## Uses fluted drooping branches and serrated outer foliage tips.
	var segs: int = 18
	var rings: int = 4
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()

	# Apex tip vertex (index 0)
	verts.append(Vector3(0.0, height * 0.52, 0.0))
	norms.append(Vector3.UP)
	uvs.append(Vector2(0.5, 0.0))

	for r_idx in range(1, rings + 1):
		var frac: float = float(r_idx) / float(rings)
		var base_y: float = lerpf(height * 0.52, -height * 0.48, frac)
		var base_r: float = radius * pow(frac, 0.85)
		for s in range(segs):
			var ang: float = (float(s) / float(segs)) * TAU
			# Jagged irregular branch lobes & drooping outer tips
			var lobe: float = 1.0 + 0.26 * sin(ang * 5.0 + float(seed_val) * 1.7 + frac * 2.1) \
				+ 0.14 * cos(ang * 9.0 - float(seed_val) * 0.9)
			var rr: float = base_r * lobe
			var droop: float = -0.34 * frac * frac * maxf(0.0, lobe - 0.85)
			var vx: float = cos(ang) * rr
			var vz: float = sin(ang) * rr
			var vy: float = base_y + droop
			verts.append(Vector3(vx, vy, vz))
			var n := Vector3(cos(ang) * 0.78, 0.55 - frac * 0.22, sin(ang) * 0.78).normalized()
			norms.append(n)
			uvs.append(Vector2(float(s) / float(segs), frac))

	# Cap triangles from apex to ring 1 (Godot 4 CW front-face winding)
	for s in range(segs):
		var next_s: int = (s + 1) % segs
		indices.append(0)
		indices.append(1 + s)
		indices.append(1 + next_s)

	# Side rings
	for r_idx in range(1, rings):
		var row_a: int = 1 + (r_idx - 1) * segs
		var row_b: int = 1 + r_idx * segs
		for s in range(segs):
			var next_s: int = (s + 1) % segs
			var a0: int = row_a + s
			var a1: int = row_a + next_s
			var b0: int = row_b + s
			var b1: int = row_b + next_s
			indices.append(a0)
			indices.append(b0)
			indices.append(b1)
			indices.append(a0)
			indices.append(b1)
			indices.append(a1)

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _make_organic_foliage_cluster_mesh(radius: float, seed_val: int) -> ArrayMesh:
	## Sculpted lumpy multi-lobe deciduous leaf cluster (no smooth toy spheres!)
	var rings: int = 8
	var segs: int = 12
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()

	for r in range(rings + 1):
		var v: float = float(r) / float(rings)
		var phi: float = v * PI
		var sp: float = sin(phi)
		var cp: float = cos(phi)
		for s in range(segs + 1):
			var u: float = float(s) / float(segs)
			var theta: float = u * TAU
			var dx: float = sp * cos(theta)
			var dy: float = cp
			var dz: float = sp * sin(theta)
			var bump: float = 1.0 + 0.22 * sin(theta * 3.0 + phi * 2.5 + float(seed_val)) \
				+ 0.14 * cos(theta * 5.0 - phi * 3.0 + float(seed_val) * 1.9)
			var pos := Vector3(dx * radius * bump * 1.12, dy * radius * bump * 0.84, dz * radius * bump * 1.06)
			verts.append(pos)
			norms.append(Vector3(dx, dy * 1.1, dz).normalized())
			uvs.append(Vector2(u, v))

	var stride: int = segs + 1
	for r in range(rings):
		for s in range(segs):
			var i00: int = r * stride + s
			var i10: int = i00 + 1
			var i01: int = (r + 1) * stride + s
			var i11: int = i01 + 1
			indices.append(i00)
			indices.append(i01)
			indices.append(i11)
			indices.append(i00)
			indices.append(i11)
			indices.append(i10)

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _make_bark_material() -> ShaderMaterial:
	var bm := ShaderMaterial.new()
	bm.shader = BarkRealisticShader
	return bm


func _make_foliage_material(wind_str: float = 0.14, leaf_sc: float = 2.6, backlight: float = 0.36) -> ShaderMaterial:
	var fm := ShaderMaterial.new()
	fm.shader = FoliageRealisticShader
	fm.set_shader_parameter("wind_strength", wind_str)
	fm.set_shader_parameter("leaf_scale", leaf_sc)
	fm.set_shader_parameter("backlight_strength", backlight)
	return fm


func _add_pine_multimeshes(pines: Array) -> void:
	var count: int = pines.size()
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.14
	trunk_mesh.bottom_radius = 0.36
	trunk_mesh.height = 5.4
	trunk_mesh.radial_segments = 10

	var trunk_mm := MultiMesh.new()
	trunk_mm.transform_format = MultiMesh.TRANSFORM_3D
	trunk_mm.mesh = trunk_mesh
	trunk_mm.instance_count = count

	# 5 irregular layered alpine pine bough tiers with realistic Douglas-fir/spruce tones
	var tier_specs: Array = [
		{ "y": 3.8, "r": 3.10, "h": 3.5, "twist": 0.0, "col": Color(0.08, 0.17, 0.09) },
		{ "y": 5.8, "r": 2.65, "h": 3.3, "twist": 1.1, "col": Color(0.10, 0.21, 0.10) },
		{ "y": 7.8, "r": 2.15, "h": 3.1, "twist": 2.3, "col": Color(0.12, 0.24, 0.11) },
		{ "y": 9.7, "r": 1.58, "h": 2.9, "twist": 3.5, "col": Color(0.14, 0.27, 0.12) },
		{ "y": 11.4, "r": 0.98, "h": 2.7, "twist": 4.7, "col": Color(0.16, 0.30, 0.13) },
	]
	var tier_mms: Array = []
	for t_i in range(tier_specs.size()):
		var spec: Dictionary = tier_specs[t_i]
		var bough_mesh := _make_organic_conifer_bough_mesh(float(spec["r"]), float(spec["h"]), 17 + t_i * 13)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = bough_mesh
		mm.instance_count = count
		tier_mms.append({ "mm": mm, "spec": spec })

	for i in range(count):
		var t: Dictionary = pines[i]
		var pos: Vector3 = t["pos"]
		var sc: float = float(t["scale"])
		var rot: float = float(t["rotation"])
		var tint: float = float(t["tint"])
		# Subtle natural trunk lean so forests look organic instead of robotic
		var lean_x: float = sin(float(i) * 3.7) * 0.035
		var lean_z: float = cos(float(i) * 2.9) * 0.035
		var lean_b := Basis.from_euler(Vector3(lean_x, rot, lean_z)).scaled(Vector3.ONE * sc)
		trunk_mm.set_instance_transform(i, Transform3D(lean_b, pos + Vector3(0.0, 2.5 * sc, 0.0)))
		for entry in tier_mms:
			var ed: Dictionary = entry
			var mm: MultiMesh = ed["mm"]
			var spec: Dictionary = ed["spec"]
			var c: Color = spec["col"]
			var tb := Basis.from_euler(Vector3(lean_x, rot + float(spec["twist"]), lean_z)).scaled(Vector3.ONE * sc)
			mm.set_instance_transform(i, Transform3D(tb, pos + Vector3(0.0, float(spec["y"]) * sc, 0.0)))
			mm.set_instance_color(i, Color(clampf(c.r * tint, 0.0, 1.0), clampf(c.g * tint, 0.0, 1.0), clampf(c.b * tint, 0.0, 1.0)))

	var trunk_inst := MultiMeshInstance3D.new()
	trunk_inst.multimesh = trunk_mm
	trunk_inst.material_override = _make_bark_material()
	_hole_container.add_child(trunk_inst)

	var foliage_mat := _make_foliage_material(0.11, 2.4, 0.28)
	for idx in range(tier_mms.size()):
		var inst := MultiMeshInstance3D.new()
		inst.multimesh = tier_mms[idx]["mm"]
		inst.material_override = foliage_mat
		_hole_container.add_child(inst)


func _add_oak_multimeshes(oaks: Array) -> void:
	var count: int = oaks.size()
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.22
	trunk_mesh.bottom_radius = 0.48
	trunk_mesh.height = 5.2
	trunk_mesh.radial_segments = 10

	var limb_mesh := CylinderMesh.new()
	limb_mesh.top_radius = 0.10
	limb_mesh.bottom_radius = 0.20
	limb_mesh.height = 3.2
	limb_mesh.radial_segments = 7

	var cluster_mesh := _make_organic_foliage_cluster_mesh(2.25, 41)

	var trunk_mm := MultiMesh.new()
	trunk_mm.transform_format = MultiMesh.TRANSFORM_3D
	trunk_mm.mesh = trunk_mesh
	trunk_mm.instance_count = count

	var limb_mm := MultiMesh.new()
	limb_mm.transform_format = MultiMesh.TRANSFORM_3D
	limb_mm.mesh = limb_mesh
	limb_mm.instance_count = count * 3

	# 6 overlapping sculpted leaf clusters per oak -> rich natural deciduous silhouette!
	var crown_offsets: Array[Vector3] = [
		Vector3(0.0, 7.6, 0.0),
		Vector3(2.0, 6.4, 0.9),
		Vector3(-1.9, 6.5, 1.1),
		Vector3(0.6, 6.2, -2.0),
		Vector3(-1.6, 7.1, -1.3),
		Vector3(1.5, 7.4, -0.7),
	]
	var crown_scales: PackedFloat32Array = [1.18, 0.94, 0.92, 0.96, 0.86, 0.88]

	var crown_mm := MultiMesh.new()
	crown_mm.transform_format = MultiMesh.TRANSFORM_3D
	crown_mm.use_colors = true
	crown_mm.mesh = cluster_mesh
	crown_mm.instance_count = count * crown_offsets.size()

	for i in range(count):
		var t: Dictionary = oaks[i]
		var pos: Vector3 = t["pos"]
		var sc: float = float(t["scale"])
		var rot: float = float(t["rotation"])
		var tint: float = float(t["tint"])
		var base_b := Basis(Vector3.UP, rot).scaled(Vector3.ONE * sc)
		trunk_mm.set_instance_transform(i, Transform3D(base_b, pos + Vector3(0.0, 2.4 * sc, 0.0)))

		# 3 angled primary limbs branching outward into the crown
		for l_i in range(3):
			var l_ang: float = rot + float(l_i) * (TAU / 3.0) + 0.4
			var l_basis := Basis(Vector3.UP, l_ang) * Basis(Vector3.RIGHT, 0.52)
			l_basis = l_basis.scaled(Vector3.ONE * sc)
			var l_off := Vector3(sin(l_ang) * 0.75 * sc, 4.8 * sc, cos(l_ang) * 0.75 * sc)
			limb_mm.set_instance_transform(i * 3 + l_i, Transform3D(l_basis, pos + l_off))

		# Natural oak & warm olive-autumn foliage tones
		var is_warm_oak: bool = (i % 5 == 0)
		var base_col: Color = Color(0.27, 0.29, 0.11) if is_warm_oak else Color(0.14, 0.26, 0.10)
		for c_i in range(crown_offsets.size()):
			var idx: int = i * crown_offsets.size() + c_i
			var c_sc: float = crown_scales[c_i] * sc
			var c_b := Basis(Vector3.UP, rot + float(c_i) * 1.05).scaled(Vector3.ONE * c_sc)
			var c_pos: Vector3 = pos + (Basis(Vector3.UP, rot) * crown_offsets[c_i]) * sc
			crown_mm.set_instance_transform(idx, Transform3D(c_b, c_pos))
			var shade: float = lerpf(0.84, 1.12, float(c_i) / float(crown_offsets.size()))
			crown_mm.set_instance_color(idx, Color(
				clampf(base_col.r * tint * shade, 0.0, 1.0),
				clampf(base_col.g * tint * shade, 0.0, 1.0),
				clampf(base_col.b * tint * shade, 0.0, 1.0)
			))

	var bark_mat := _make_bark_material()
	var trunk_inst := MultiMeshInstance3D.new()
	trunk_inst.multimesh = trunk_mm
	trunk_inst.material_override = bark_mat
	_hole_container.add_child(trunk_inst)

	var limb_inst := MultiMeshInstance3D.new()
	limb_inst.multimesh = limb_mm
	limb_inst.material_override = bark_mat
	_hole_container.add_child(limb_inst)

	var crown_inst := MultiMeshInstance3D.new()
	crown_inst.multimesh = crown_mm
	crown_inst.material_override = _make_foliage_material(0.15, 2.2, 0.42)
	_hole_container.add_child(crown_inst)


func _build_grass_tufts(course: CourseData) -> void:
	## Scatter wind-swaying 3D fescue & rough grass clumps around the tee rough,
	## bunker lips, and shoreline edges (eliminates flat bare-ground foreground look!)
	if course.theme != "realistic":
		return

	# Build a lightweight 3-crossed tapered grass-blade cluster mesh
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()

	for b in range(5):
		var ang: float = (float(b) / 5.0) * PI + float(b) * 0.35
		var off_x: float = cos(ang * 2.0) * 0.14
		var off_z: float = sin(ang * 2.0) * 0.14
		var w: float = 0.085
		var h: float = 0.48 + float(b % 3) * 0.14
		var lean_x: float = cos(ang) * 0.14
		var lean_z: float = sin(ang) * 0.14
		var rx: float = -sin(ang) * w
		var rz: float = cos(ang) * w
		var base_i: int = verts.size()
		verts.append(Vector3(off_x - rx, 0.0, off_z - rz))
		verts.append(Vector3(off_x + rx, 0.0, off_z + rz))
		verts.append(Vector3(off_x + lean_x, h, off_z + lean_z))
		for _k in range(3):
			norms.append(Vector3(lean_x, 1.0, lean_z).normalized())
		uvs.append(Vector2(0.0, 1.0))
		uvs.append(Vector2(1.0, 1.0))
		uvs.append(Vector2(0.5, 0.0))
		indices.append(base_i)
		indices.append(base_i + 1)
		indices.append(base_i + 2)

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var tuft_mesh := ArrayMesh.new()
	tuft_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var rng := RandomNumberGenerator.new()
	rng.seed = 4201 + course.active_hole_index * 71
	var spots: Array = []

	# 1. Foreground rough & coastal tufts around the tee area (visible right at address!)
	var tee2d: Vector2 = course.tee_pos_2d
	for _i in range(420):
		var ang: float = rng.randf() * TAU
		var dist: float = rng.randf_range(7.0, 68.0)
		var wx: float = tee2d.x + cos(ang) * dist
		var wz: float = tee2d.y + sin(ang) * dist
		if course.get_surface_at(wx, wz) != CourseDataScript.Surface.ROUGH:
			continue
		if not course.car_grid_spec.is_empty() and course._car_grid_pad_signed_dist(wx, wz) < 5.0:
			continue
		var wy: float = course.get_height_at(wx, wz)
		if not course.water_hazards.is_empty() and wy < course.water_level + 0.45:
			continue
		spots.append(Vector3(wx, wy, wz))

	# 2. Natural fescue collars rimming every sand bunker
	for b_item in course.bunkers:
		var b: Dictionary = b_item
		var c_arr: Array = b.get("center", [0.0, 0.0])
		var rx: float = float(b.get("radius_x", 6.0))
		var rz: float = float(b.get("radius_z", 4.0))
		for _k in range(42):
			var a: float = rng.randf() * TAU
			var mult: float = rng.randf_range(1.06, 1.32)
			var wx: float = float(c_arr[0]) + cos(a) * rx * mult
			var wz: float = float(c_arr[1]) + sin(a) * rz * mult
			if course.get_surface_at(wx, wz) == CourseDataScript.Surface.ROUGH:
				spots.append(Vector3(wx, course.get_height_at(wx, wz), wz))

	if spots.is_empty():
		return

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = tuft_mesh
	mm.instance_count = spots.size()

	for i in range(spots.size()):
		var p: Vector3 = spots[i]
		var sc: float = rng.randf_range(0.75, 1.65)
		var rot: float = rng.randf() * TAU
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rot).scaled(Vector3.ONE * sc), p - Vector3(0.0, 0.04, 0.0)))
		var is_fescue: bool = (rng.randf() < 0.35)
		var c: Color = Color(0.46, 0.42, 0.21) if is_fescue else Color(0.16, 0.29, 0.11)
		var tint: float = rng.randf_range(0.82, 1.18)
		mm.set_instance_color(i, Color(clampf(c.r * tint, 0.0, 1.0), clampf(c.g * tint, 0.0, 1.0), clampf(c.b * tint, 0.0, 1.0)))

	var inst := MultiMeshInstance3D.new()
	inst.name = "FescueGrassTufts"
	inst.multimesh = mm
	inst.material_override = _make_foliage_material(0.22, 4.0, 0.50)
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hole_container.add_child(inst)


func _build_distant_mountains(course: CourseData) -> void:
	## Sculpted alpine mountain ridge ring far beyond course bounds so the horizon
	## feels grand and cinematic instead of ending in a flat blue void!
	if course.theme != "realistic":
		return

	var segs: int = 72
	var inner_r: float = 420.0
	var peak_r: float = 540.0
	var outer_r: float = 690.0
	var cx: float = (course.bounds_min_x + course.bounds_max_x) * 0.5
	var cz: float = (course.bounds_min_z + course.bounds_max_z) * 0.5

	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var indices := PackedInt32Array()

	# 3 concentric rings: inner skirt (y=-18), jagged peaks (y=36..118), outer base (y=-25)
	for ring_i in range(3):
		for s in range(segs + 1):
			var ang: float = (float(s) / float(segs)) * TAU
			var rad: float = inner_r if ring_i == 0 else (peak_r if ring_i == 1 else outer_r)
			var y: float = -18.0
			var col := Color(0.16, 0.24, 0.18)
			if ring_i == 1:
				var ridge: float = 52.0 + 34.0 * sin(ang * 4.0 + 0.7) + 22.0 * cos(ang * 9.0 - 1.2) + 14.0 * sin(ang * 17.0)
				# Keep ocean opening slightly lower in Naval Strike mode so open sea horizon shows!
				if course.mode == "naval_fleet" and sin(ang) < -0.35:
					ridge *= 0.22
				y = maxf(6.0, ridge)
				var snow_t: float = clampf((y - 68.0) / 38.0, 0.0, 1.0)
				col = Color(0.28, 0.34, 0.36).lerp(Color(0.84, 0.88, 0.92), snow_t)
			elif ring_i == 2:
				y = -28.0
				col = Color(0.18, 0.24, 0.28)
			var wx: float = cx + cos(ang) * rad
			var wz: float = cz + sin(ang) * rad
			verts.append(Vector3(wx, y, wz))
			norms.append(Vector3(-cos(ang) * 0.45, 0.88, -sin(ang) * 0.45).normalized())
			cols.append(col)

	var stride: int = segs + 1
	for r in range(2):
		for s in range(segs):
			var i00: int = r * stride + s
			var i10: int = i00 + 1
			var i01: int = (r + 1) * stride + s
			var i11: int = i01 + 1
			indices.append(i00)
			indices.append(i01)
			indices.append(i11)
			indices.append(i00)
			indices.append(i11)
			indices.append(i10)

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = indices
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.95
	mat.metallic = 0.0

	var inst := MeshInstance3D.new()
	inst.name = "DistantMountains"
	inst.mesh = m
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hole_container.add_child(inst)


func _add_voxel_tree_multimeshes(trees: Array) -> void:
	# Iconic Minecraft oak/birch trees: blocky square trunk + 2 stacked cube foliage tiers
	var count := trees.size()

	var trunk_box := BoxMesh.new()
	trunk_box.size = Vector3(1.15, 5.2, 1.15)
	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.42, 0.28, 0.16)
	trunk_mat.roughness = 0.95

	var lower_leaf := BoxMesh.new()
	lower_leaf.size = Vector3(4.8, 2.6, 4.8)
	var upper_leaf := BoxMesh.new()
	upper_leaf.size = Vector3(3.0, 2.2, 3.0)

	var trunk_mm := MultiMesh.new()
	trunk_mm.transform_format = MultiMesh.TRANSFORM_3D
	trunk_mm.mesh = trunk_box
	trunk_mm.instance_count = count

	var low_mm := MultiMesh.new()
	low_mm.transform_format = MultiMesh.TRANSFORM_3D
	low_mm.use_colors = true
	low_mm.mesh = lower_leaf
	low_mm.instance_count = count

	var high_mm := MultiMesh.new()
	high_mm.transform_format = MultiMesh.TRANSFORM_3D
	high_mm.use_colors = true
	high_mm.mesh = upper_leaf
	high_mm.instance_count = count

	for i in range(count):
		var t: Dictionary = trees[i]
		var pos: Vector3 = t["pos"]
		var sc: float = float(t["scale"])
		var tint: float = float(t["tint"])
		# Snap voxel trees to 90-degree rotations for true grid aesthetic
		var snap_rot := float(i % 4) * (PI * 0.5)
		var base_b := Basis(Vector3.UP, snap_rot).scaled(Vector3.ONE * sc)
		trunk_mm.set_instance_transform(i, Transform3D(base_b, pos + Vector3(0.0, 2.6 * sc, 0.0)))
		low_mm.set_instance_transform(i, Transform3D(base_b, pos + Vector3(0.0, 6.2 * sc, 0.0)))
		high_mm.set_instance_transform(i, Transform3D(base_b, pos + Vector3(0.0, 8.5 * sc, 0.0)))
		low_mm.set_instance_color(i, Color(clampf(0.18 * tint, 0, 1), clampf(0.56 * tint, 0, 1), clampf(0.16 * tint, 0, 1)))
		high_mm.set_instance_color(i, Color(clampf(0.24 * tint, 0, 1), clampf(0.66 * tint, 0, 1), clampf(0.20 * tint, 0, 1)))

	var leaf_mat := StandardMaterial3D.new()
	leaf_mat.vertex_color_use_as_albedo = true
	leaf_mat.roughness = 0.92

	for pair in [[trunk_mm, trunk_mat], [low_mm, leaf_mat], [high_mm, leaf_mat]]:
		var inst := MultiMeshInstance3D.new()
		inst.multimesh = pair[0]
		inst.material_override = pair[1]
		_hole_container.add_child(inst)


func _add_mushroom_multimeshes(mushrooms: Array) -> void:
	# Giant Mario-style red & white spotted toadstools
	var count := mushrooms.size()

	var stalk_mesh := CylinderMesh.new()
	stalk_mesh.top_radius = 0.95
	stalk_mesh.bottom_radius = 1.25
	stalk_mesh.height = 5.0
	var stalk_mat := StandardMaterial3D.new()
	stalk_mat.albedo_color = Color(0.98, 0.92, 0.80)
	stalk_mat.roughness = 0.65

	var cap_mesh := SphereMesh.new()
	cap_mesh.radius = 3.4
	cap_mesh.height = 3.8
	var spot_mesh := SphereMesh.new()
	spot_mesh.radius = 0.72
	spot_mesh.height = 0.72

	var stalk_mm := MultiMesh.new()
	stalk_mm.transform_format = MultiMesh.TRANSFORM_3D
	stalk_mm.mesh = stalk_mesh
	stalk_mm.instance_count = count

	var cap_mm := MultiMesh.new()
	cap_mm.transform_format = MultiMesh.TRANSFORM_3D
	cap_mm.use_colors = true
	cap_mm.mesh = cap_mesh
	cap_mm.instance_count = count

	var spot_mm := MultiMesh.new()
	spot_mm.transform_format = MultiMesh.TRANSFORM_3D
	spot_mm.mesh = spot_mesh
	spot_mm.instance_count = count * 4

	var spot_offsets: Array[Vector3] = [
		Vector3(2.2, 6.2, 0.0),
		Vector3(-2.2, 6.2, 0.0),
		Vector3(0.0, 6.2, 2.2),
		Vector3(0.0, 7.4, -1.6),
	]

	for i in range(count):
		var t: Dictionary = mushrooms[i]
		var pos: Vector3 = t["pos"]
		var sc: float = float(t["scale"])
		var rot: float = float(t["rotation"])
		var base_b := Basis(Vector3.UP, rot).scaled(Vector3.ONE * sc)
		stalk_mm.set_instance_transform(i, Transform3D(base_b, pos + Vector3(0.0, 2.5 * sc, 0.0)))
		cap_mm.set_instance_transform(i, Transform3D(base_b, pos + Vector3(0.0, 5.7 * sc, 0.0)))
		# Mix iconic red caps with occasional green 1-UP caps!
		var cap_col := Color(0.14, 0.78, 0.24) if (i % 4 == 0) else Color(0.94, 0.16, 0.18)
		cap_mm.set_instance_color(i, cap_col)

		for s in range(4):
			var sp_world: Vector3 = pos + (base_b * spot_offsets[s])
			spot_mm.set_instance_transform(i * 4 + s, Transform3D(Basis.from_scale(Vector3.ONE * sc), sp_world))

	var cap_mat := StandardMaterial3D.new()
	cap_mat.vertex_color_use_as_albedo = true
	cap_mat.roughness = 0.45

	var spot_mat := StandardMaterial3D.new()
	spot_mat.albedo_color = Color(0.99, 0.99, 0.99)
	spot_mat.roughness = 0.5

	for pair in [[stalk_mm, stalk_mat], [cap_mm, cap_mat], [spot_mm, spot_mat]]:
		var inst := MultiMeshInstance3D.new()
		inst.multimesh = pair[0]
		inst.material_override = pair[1]
		_hole_container.add_child(inst)


func _add_arcade_lollipop_multimeshes(trees: Array) -> void:
	var count := trees.size()
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.35
	trunk_mesh.bottom_radius = 0.55
	trunk_mesh.height = 5.4
	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.56, 0.34, 0.18)

	var puff_mesh := SphereMesh.new()
	puff_mesh.radius = 3.2
	puff_mesh.height = 5.8

	var trunk_mm := MultiMesh.new()
	trunk_mm.transform_format = MultiMesh.TRANSFORM_3D
	trunk_mm.mesh = trunk_mesh
	trunk_mm.instance_count = count

	var puff_mm := MultiMesh.new()
	puff_mm.transform_format = MultiMesh.TRANSFORM_3D
	puff_mm.use_colors = true
	puff_mm.mesh = puff_mesh
	puff_mm.instance_count = count

	for i in range(count):
		var t: Dictionary = trees[i]
		var pos: Vector3 = t["pos"]
		var sc: float = float(t["scale"])
		var base_b := Basis.from_scale(Vector3.ONE * sc)
		trunk_mm.set_instance_transform(i, Transform3D(base_b, pos + Vector3(0.0, 2.7 * sc, 0.0)))
		puff_mm.set_instance_transform(i, Transform3D(base_b, pos + Vector3(0.0, 7.6 * sc, 0.0)))
		var palette := [Color(0.18, 0.78, 0.24), Color(0.32, 0.86, 0.22), Color(0.14, 0.68, 0.32)]
		puff_mm.set_instance_color(i, palette[i % palette.size()])

	var puff_mat := StandardMaterial3D.new()
	puff_mat.vertex_color_use_as_albedo = true
	puff_mat.roughness = 0.62

	for pair in [[trunk_mm, trunk_mat], [puff_mm, puff_mat]]:
		var inst := MultiMeshInstance3D.new()
		inst.multimesh = pair[0]
		inst.material_override = pair[1]
		_hole_container.add_child(inst)


func _build_theme_sky_props(course: CourseData) -> void:
	if course.theme == "realistic":
		return

	# Floating blocky Minecraft clouds OR puffy cartoon Mario clouds overhead
	var cloud_count := 16
	var rng := RandomNumberGenerator.new()
	rng.seed = 777 + course.active_hole_index

	var cloud_mesh: Mesh
	if course.theme == "voxel":
		var b := BoxMesh.new()
		b.size = Vector3(22.0, 3.5, 14.0)
		cloud_mesh = b
	else:
		var s := SphereMesh.new()
		s.radius = 9.5
		s.height = 10.0
		cloud_mesh = s

	var cloud_mat := StandardMaterial3D.new()
	cloud_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cloud_mat.albedo_color = Color(0.98, 0.99, 1.0, 0.92)
	cloud_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = cloud_mesh
	mm.instance_count = cloud_count

	for i in range(cloud_count):
		var cx := rng.randf_range(course.bounds_min_x - 40.0, course.bounds_max_x + 40.0)
		var cz := rng.randf_range(course.bounds_min_z - 40.0, course.bounds_max_z + 20.0)
		var cy := rng.randf_range(58.0, 82.0)
		var sc := rng.randf_range(0.85, 1.7)
		var basis := Basis.from_scale(Vector3(sc * 1.4, sc * 0.7, sc))
		mm.set_instance_transform(i, Transform3D(basis, Vector3(cx, cy, cz)))

	var inst := MultiMeshInstance3D.new()
	inst.name = "ThemeClouds"
	inst.multimesh = mm
	inst.material_override = cloud_mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hole_container.add_child(inst)


func _build_pipes(course: CourseData) -> void:
	if course.pipes.is_empty():
		return

	var pipe_mat := StandardMaterial3D.new()
	pipe_mat.albedo_color = Color(0.10, 0.72, 0.18)
	pipe_mat.roughness = 0.22
	pipe_mat.metallic = 0.15

	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.02, 0.08, 0.03)

	for p in course.pipes:
		var px := float(p.get("x", 0.0))
		var pz := float(p.get("z", -50.0))
		var ph := float(p.get("height", 8.0))
		var pr := float(p.get("radius", 2.5))
		var py := course.get_height_at(px, pz)

		var root := Node3D.new()
		root.position = Vector3(px, py, pz)
		_hole_container.add_child(root)

		var body := CylinderMesh.new()
		body.top_radius = pr
		body.bottom_radius = pr
		body.height = ph
		var body_inst := MeshInstance3D.new()
		body_inst.mesh = body
		body_inst.material_override = pipe_mat
		body_inst.position = Vector3(0.0, ph * 0.5, 0.0)
		root.add_child(body_inst)

		var rim := CylinderMesh.new()
		rim.top_radius = pr * 1.18
		rim.bottom_radius = pr * 1.18
		rim.height = 1.45
		var rim_inst := MeshInstance3D.new()
		rim_inst.mesh = rim
		rim_inst.material_override = pipe_mat
		rim_inst.position = Vector3(0.0, ph - 0.5, 0.0)
		root.add_child(rim_inst)

		var hole := CylinderMesh.new()
		hole.top_radius = pr * 0.88
		hole.bottom_radius = pr * 0.88
		hole.height = 0.15
		var hole_inst := MeshInstance3D.new()
		hole_inst.mesh = hole
		hole_inst.material_override = dark_mat
		hole_inst.position = Vector3(0.0, ph + 0.18, 0.0)
		root.add_child(hole_inst)


func _build_aerial_rings(course: CourseData) -> void:
	for r in course.aerial_rings:
		var rx := float(r.get("x", 0.0))
		var rz := float(r.get("z", -100.0))
		var ground_y := course.get_height_at(rx, rz)
		var ry := ground_y + float(r.get("y_offset", 16.0))
		var radius := float(r.get("radius", 6.0))

		var pivot := Node3D.new()
		pivot.position = Vector3(rx, ry, rz)
		_hole_container.add_child(pivot)

		var torus := TorusMesh.new()
		torus.inner_radius = radius - 0.55
		torus.outer_radius = radius + 0.55
		torus.rings = 24
		torus.ring_segments = 12

		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(1.0, 0.84, 0.14)
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.78, 0.12)
		mat.emission_energy_multiplier = 0.85
		mat.metallic = 0.5
		mat.roughness = 0.25

		var mesh_inst := MeshInstance3D.new()
		mesh_inst.mesh = torus
		mesh_inst.material_override = mat
		# Stand torus upright facing the tee
		mesh_inst.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		pivot.add_child(mesh_inst)

		active_aerial_rings.append({
			"node": pivot,
			"mesh": mesh_inst,
			"pos": Vector3(rx, ry, rz),
			"radius": radius,
			"points": int(r.get("points", 100)),
			"label": str(r.get("label", "Bonus Ring!")),
			"collected": false,
		})


func _build_targets(course: CourseData) -> void:
	if course.targets.is_empty():
		return

	for t in course.targets:
		var tx := float(t.get("x", 0.0))
		var tz := float(t.get("z", -80.0))
		var ty := course.get_height_at(tx, tz)
		var outer_r := float(t.get("outer_radius", 10.0))
		var mid_r := float(t.get("mid_radius", 5.5))
		var inner_r := float(t.get("inner_radius", 2.2))
		var base_col := Color(str(t.get("color", "#ff5252")))

		var root := Node3D.new()
		root.position = Vector3(tx, ty + 0.06, tz)
		_hole_container.add_child(root)

		var layers := [
			{ "r": outer_r, "y": 0.02, "col": base_col, "emit": 0.35 },
			{ "r": mid_r, "y": 0.05, "col": Color(0.98, 0.98, 0.98), "emit": 0.25 },
			{ "r": inner_r, "y": 0.08, "col": Color(1.0, 0.88, 0.14), "emit": 0.85 },
		]

		for layer in layers:
			var disc := CylinderMesh.new()
			disc.top_radius = float(layer["r"])
			disc.bottom_radius = float(layer["r"])
			disc.height = 0.06
			disc.radial_segments = 32
			var mat := StandardMaterial3D.new()
			mat.albedo_color = layer["col"]
			mat.emission_enabled = true
			mat.emission = layer["col"]
			mat.emission_energy_multiplier = float(layer["emit"])
			mat.roughness = 0.55

			var m := MeshInstance3D.new()
			m.mesh = disc
			m.material_override = mat
			m.position = Vector3(0.0, float(layer["y"]), 0.0)
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(m)

		# Floating 3D distance label over each target
		var lbl := Label3D.new()
		lbl.text = "%s\n(x%.1f)" % [str(t.get("label", "")), float(t.get("multiplier", 1.0))]
		lbl.font_size = 64
		lbl.pixel_size = 0.045
		lbl.modulate = Color(1.0, 0.98, 0.85)
		lbl.outline_modulate = Color(0.05, 0.08, 0.10)
		lbl.outline_size = 12
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.position = Vector3(0.0, 4.2, 0.0)
		root.add_child(lbl)


func _build_long_drive_grid(course: CourseData) -> void:
	if course.mode != "long_drive":
		return

	var hw := course.long_drive_grid_half_width_m
	var im := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 1.0, 1.0, 0.88)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	# Left and right corridor sidelines
	for side_x: float in [-hw, hw]:
		im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
		for z_step in range(25, 370, 5):
			var wz := -float(z_step)
			im.surface_add_vertex(Vector3(side_x, course.get_height_at(side_x, wz) + 0.12, wz))
		im.surface_end()

	# Cross yardage lines every 25 yards (150 to 350 yds)
	for yds in range(150, 375, 25):
		var wz := -float(yds) * CourseDataScript.METERS_PER_YARD
		im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
		for s in range(17):
			var wx := lerpf(-hw, hw, float(s) / 16.0)
			im.surface_add_vertex(Vector3(wx, course.get_height_at(wx, wz) + 0.12, wz))
		im.surface_end()

		# Yardage markers on both edges
		for side: float in [-1.0, 1.0]:
			var lbl := Label3D.new()
			lbl.text = "%d YDS" % yds
			lbl.font_size = 56
			lbl.pixel_size = 0.04
			lbl.modulate = Color(1.0, 0.92, 0.35)
			lbl.outline_size = 10
			lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			var lx: float = side * (hw + 4.0)
			lbl.position = Vector3(lx, course.get_height_at(lx, wz) + 2.4, wz)
			_hole_container.add_child(lbl)

	var grid_inst := MeshInstance3D.new()
	grid_inst.name = "LongDriveGrid"
	grid_inst.mesh = im
	grid_inst.material_override = mat
	grid_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hole_container.add_child(grid_inst)


func _build_voxel_building(course: CourseData) -> void:
	if course.voxel_building_spec.is_empty():
		return

	active_voxel_building = VoxelBuildingScript.new()
	active_voxel_building.name = "VoxelBuilding"
	_hole_container.add_child(active_voxel_building)

	var bx := float(course.voxel_building_spec.get("x", 0.0))
	var bz := float(course.voxel_building_spec.get("z", -90.0))
	var gh := course.get_height_at(bx, bz)
	active_voxel_building.build_from_spec(
		course.voxel_building_spec,
		gh,
		func(wx: float, wz: float) -> float: return course.get_height_at(wx, wz)
	)


func _build_dartboard(course: CourseData) -> void:
	if course.dartboard_spec.is_empty():
		return

	active_dartboard = GolfDartboardScript.new()
	active_dartboard.name = "GolfDartboard"
	_hole_container.add_child(active_dartboard)

	var dx: float = float(course.dartboard_spec.get("x", 0.0))
	var dz: float = float(course.dartboard_spec.get("z", -60.0))
	var gh: float = course.get_height_at(dx, dz)
	active_dartboard.build_from_spec(course.dartboard_spec, gh)


func _build_car_grid(course: CourseData) -> void:
	if course.car_grid_spec.is_empty():
		return

	active_car_grid = CarGridArenaScript.new()
	active_car_grid.name = "CarGridArena"
	_hole_container.add_child(active_car_grid)

	var cx: float = float(course.car_grid_spec.get("x", 0.0))
	var fz: float = float(course.car_grid_spec.get("front_z", -42.0))
	var gh: float = course.get_height_at(cx, fz)
	active_car_grid.build_from_spec(course.car_grid_spec, gh)


func _build_naval_fleet(course: CourseData) -> void:
	if course.naval_fleet_spec.is_empty():
		return

	active_naval_fleet = NavalFleetArenaScript.new()
	active_naval_fleet.name = "NavalFleetArena"
	_hole_container.add_child(active_naval_fleet)
	active_naval_fleet.build_from_spec(course.naval_fleet_spec, course.water_level)


func _create_aim_guide() -> void:
	aim_guide_root = Node3D.new()
	aim_guide_root.name = "AimGuide"
	add_child(aim_guide_root)

	aim_line_mesh = ImmediateMesh.new()
	var line_mat := StandardMaterial3D.new()
	line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line_mat.albedo_color = Color(1.0, 0.95, 0.45, 0.85)
	line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var line_inst := MeshInstance3D.new()
	line_inst.mesh = aim_line_mesh
	line_inst.material_override = line_mat
	line_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	aim_guide_root.add_child(line_inst)

	var ring := TorusMesh.new()
	ring.inner_radius = 0.82
	ring.outer_radius = 1.0
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.albedo_color = Color(1.0, 0.90, 0.28, 0.9)
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	aim_ring_mesh = MeshInstance3D.new()
	aim_ring_mesh.mesh = ring
	aim_ring_mesh.material_override = ring_mat
	aim_ring_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	aim_guide_root.add_child(aim_ring_mesh)
