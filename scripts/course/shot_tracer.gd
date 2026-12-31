extends Node3D
class_name ShotTracer

## Renders a glowing 3D shot trajectory ribbon following the golf ball in flight.

var enabled: bool = false
var _mesh_instance: MeshInstance3D
var _ribbon_mesh: ImmediateMesh
var _points: Array[Vector3] = []
var _min_step_dist: float = 0.55


func _ready() -> void:
	_ribbon_mesh = ImmediateMesh.new()

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.name = "TracerRibbon"
	_mesh_instance.mesh = _ribbon_mesh
	_mesh_instance.material_override = mat
	_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh_instance.visible = enabled
	add_child(_mesh_instance)


func clear_trace() -> void:
	_points.clear()
	_ribbon_mesh.clear_surfaces()


func start_trace(start_pos: Vector3) -> void:
	clear_trace()
	if not enabled:
		return
	_points.append(start_pos)
	_rebuild_mesh()


func add_point(pos: Vector3) -> void:
	if not enabled:
		return
	if _points.is_empty():
		_points.append(pos)
		return
	var last: Vector3 = _points[_points.size() - 1]
	if last.distance_to(pos) < _min_step_dist:
		return
	_points.append(pos)
	if _points.size() > 600:
		_points.remove_at(0)
	_rebuild_mesh()


func _rebuild_mesh() -> void:
	_ribbon_mesh.clear_surfaces()
	var n := _points.size()
	if n < 2:
		return

	_ribbon_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in range(n):
		var p: Vector3 = _points[i]
		var t := float(i) / float(n - 1)

		var tangent: Vector3
		if i == 0:
			tangent = (_points[1] - p).normalized()
		elif i == n - 1:
			tangent = (p - _points[n - 2]).normalized()
		else:
			tangent = (_points[i + 1] - _points[i - 1]).normalized()

		var side := tangent.cross(Vector3.UP)
		if side.length_squared() < 0.001:
			side = Vector3.RIGHT
		else:
			side = side.normalized()

		# Slightly wider ribbon further downrange so tracer stays crisp from the tee camera
		var half_w := lerpf(0.06, 0.22, t)
		var col := Color(0.24, 0.88, 1.0, lerpf(0.18, 0.88, t)).lerp(Color(1.0, 0.86, 0.28, 0.92), t * t)

		_ribbon_mesh.surface_set_color(col)
		_ribbon_mesh.surface_add_vertex(p - side * half_w)
		_ribbon_mesh.surface_set_color(col)
		_ribbon_mesh.surface_add_vertex(p + side * half_w)

	_ribbon_mesh.surface_end()
