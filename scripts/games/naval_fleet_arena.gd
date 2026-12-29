extends Node3D
class_name NavalFleetArena

## Multiplayer Naval Strike ("Sink the Fleet") 3D Ocean Arena:
## - 5 distinct procedural 3D warship classes: Patrol Boat, Submarine, Destroyer, Cruiser, Aircraft Carrier
## - Gentle ocean wave bobbing, optional patrolling convoy motion, and wake foam
## - Swept ball-segment collision in each ship's rotated local space (hull + superstructure + Critical Hits)
## - Persistent deck fires & smoke plumes on damaged ships, dramatic capsizing & sinking animation
## - Tall white 3D ocean geyser splashes on missed water shots
## - Automatic reinforcement waves if the entire fleet is sunk before the score limit is reached

signal fleet_changed()
signal fleet_wave_cleared(wave_number: int)

const SHIP_SPECS: Dictionary = {
	"pt_boat": {
		"title": "Patrol Boat",
		"length": 11.5,
		"width": 4.4,
		"height": 3.4,
		"hp": 1,
		"hit_pts": 50,
		"sink_bonus": 100,
	},
	"submarine": {
		"title": "Submarine",
		"length": 16.0,
		"width": 4.8,
		"height": 4.2,
		"hp": 2,
		"hit_pts": 45,
		"sink_bonus": 110,
	},
	"destroyer": {
		"title": "Destroyer",
		"length": 22.0,
		"width": 6.0,
		"height": 5.6,
		"hp": 3,
		"hit_pts": 35,
		"sink_bonus": 130,
	},
	"cruiser": {
		"title": "Heavy Cruiser",
		"length": 26.5,
		"width": 6.8,
		"height": 6.2,
		"hp": 3,
		"hit_pts": 30,
		"sink_bonus": 150,
	},
	"carrier": {
		"title": "Aircraft Carrier",
		"length": 35.0,
		"width": 9.8,
		"height": 7.6,
		"hp": 4,
		"hit_pts": 25,
		"sink_bonus": 220,
	},
}

var water_y: float = 0.0
var wave_number: int = 1
var _fleet_spec: Dictionary = {}

# Active ships: Array of Dictionaries
# { "id", "class_id", "title", "root", "mesh", "label", "length", "width", "height",
#   "hp", "max_hp", "hit_pts", "sink_bonus", "pos", "yaw", "speed", "patrol_min_x", "patrol_max_x",
#   "bob_phase", "list_dir", "sinking", "sink_t", "sunk", "fire_points", "smoke_timer" }
var _ships: Array = []

var _ships_root: Node3D
var _fx_root: Node3D
var _fx_particles: Array = []
var _time: float = 0.0
var _wave_respawn_timer: float = -1.0

const PbrMetalPaintShader = preload("res://shaders/pbr_metal_paint.gdshader")

# Shared procedural meshes & materials
var _ship_meshes: Dictionary = {}
var _mat_hull_grey: Material
var _mat_hull_dark: Material
var _mat_hull_teal: Material
var _mat_deck: Material
var _mat_keel_red: Material
var _mat_accent_gold: StandardMaterial3D
var _mat_fire: StandardMaterial3D
var _mat_smoke: StandardMaterial3D
var _mat_splash: StandardMaterial3D
var _mat_ring: StandardMaterial3D
var _mat_debris: StandardMaterial3D
var _sphere_mesh: SphereMesh
var _debris_mesh: BoxMesh
var _ring_mesh: TorusMesh
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_ships_root = Node3D.new()
	_ships_root.name = "NavalFleet"
	add_child(_ships_root)

	_fx_root = Node3D.new()
	_fx_root.name = "NavalFX"
	add_child(_fx_root)

	_init_shared_assets()


func _make_steel_mat(col: Color, metal: float, rough: float, panel_sc: float, weath: float) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = PbrMetalPaintShader
	sm.set_shader_parameter("base_color", col)
	sm.set_shader_parameter("metallic_val", metal)
	sm.set_shader_parameter("roughness_val", rough)
	sm.set_shader_parameter("clearcoat_val", 0.08)
	sm.set_shader_parameter("panel_scale", panel_sc)
	sm.set_shader_parameter("weathering", weath)
	return sm


func _init_shared_assets() -> void:
	_mat_hull_grey = _make_steel_mat(Color(0.38, 0.42, 0.46), 0.42, 0.56, 0.45, 0.65)
	_mat_hull_dark = _make_steel_mat(Color(0.14, 0.16, 0.19), 0.48, 0.48, 0.55, 0.55)
	_mat_hull_teal = _make_steel_mat(Color(0.22, 0.34, 0.40), 0.38, 0.50, 0.50, 0.50)
	_mat_deck = _make_steel_mat(Color(0.20, 0.22, 0.25), 0.20, 0.78, 0.32, 0.40)
	_mat_keel_red = _make_steel_mat(Color(0.52, 0.12, 0.10), 0.22, 0.62, 0.40, 0.75)

	_mat_accent_gold = StandardMaterial3D.new()
	_mat_accent_gold.albedo_color = Color(0.86, 0.74, 0.24)
	_mat_accent_gold.metallic = 0.25
	_mat_accent_gold.roughness = 0.55

	_mat_fire = StandardMaterial3D.new()
	_mat_fire.albedo_color = Color(1.0, 0.54, 0.08)
	_mat_fire.emission_enabled = true
	_mat_fire.emission = Color(1.0, 0.62, 0.12)
	_mat_fire.emission_energy_multiplier = 3.2

	_mat_smoke = StandardMaterial3D.new()
	_mat_smoke.albedo_color = Color(0.15, 0.16, 0.18, 0.80)
	_mat_smoke.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_smoke.roughness = 0.95

	_mat_splash = StandardMaterial3D.new()
	_mat_splash.albedo_color = Color(0.92, 0.97, 1.0, 0.88)
	_mat_splash.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_splash.roughness = 0.35

	_mat_ring = StandardMaterial3D.new()
	_mat_ring.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_ring.albedo_color = Color(0.92, 0.97, 1.0, 0.80)
	_mat_ring.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	_mat_debris = StandardMaterial3D.new()
	_mat_debris.albedo_color = Color(0.28, 0.30, 0.33)
	_mat_debris.metallic = 0.45
	_mat_debris.roughness = 0.55

	_sphere_mesh = SphereMesh.new()
	_sphere_mesh.radius = 1.0
	_sphere_mesh.height = 2.0
	_sphere_mesh.radial_segments = 10
	_sphere_mesh.rings = 7

	_debris_mesh = BoxMesh.new()
	_debris_mesh.size = Vector3(0.75, 0.32, 1.05)

	_ring_mesh = TorusMesh.new()
	_ring_mesh.inner_radius = 0.80
	_ring_mesh.outer_radius = 1.0
	_ring_mesh.rings = 18
	_ring_mesh.ring_segments = 8

	for cid: String in ["pt_boat", "submarine", "destroyer", "cruiser", "carrier"]:
		_ship_meshes[cid] = _build_ship_mesh(cid)


func build_from_spec(spec: Dictionary, water_level_y: float) -> void:
	_fleet_spec = spec.duplicate(true)
	water_y = water_level_y
	wave_number = 1
	_wave_respawn_timer = -1.0
	_spawn_wave_from_spec()


func reset_fleet() -> void:
	wave_number = 1
	_wave_respawn_timer = -1.0
	_spawn_wave_from_spec()


func _spawn_wave_from_spec() -> void:
	for c in _ships_root.get_children():
		c.queue_free()
	for c in _fx_root.get_children():
		c.queue_free()
	_ships.clear()
	_fx_particles.clear()

	var ship_defs: Array = _fleet_spec.get("ships", [])
	for i in range(ship_defs.size()):
		var sd: Dictionary = ship_defs[i]
		var class_id: String = str(sd.get("class", "destroyer"))
		if not SHIP_SPECS.has(class_id):
			class_id = "destroyer"
		var bp: Dictionary = SHIP_SPECS[class_id]

		# Slightly jitter x on reinforcement waves (wave 2+) so every wave feels fresh
		var jitter_x: float = _rng.randf_range(-10.0, 10.0) if wave_number > 1 else 0.0
		var sx: float = float(sd.get("x", 0.0)) + jitter_x
		var sz: float = float(sd.get("z", -100.0))
		var yaw_deg: float = float(sd.get("yaw_deg", 0.0))
		var speed: float = float(sd.get("speed", 0.0))
		var p_min: float = float(sd.get("patrol_min_x", sx - 28.0))
		var p_max: float = float(sd.get("patrol_max_x", sx + 28.0))
		if wave_number > 1 and speed > 0.0:
			speed *= 1.12

		var root := Node3D.new()
		root.name = "Ship_%d_%s" % [i, class_id]
		root.position = Vector3(sx, water_y, sz)
		root.rotation.y = deg_to_rad(yaw_deg)
		_ships_root.add_child(root)

		var hull_inst := MeshInstance3D.new()
		hull_inst.mesh = _ship_meshes[class_id]
		var hull_mat: Material = _mat_hull_grey
		if class_id == "submarine":
			hull_mat = _mat_hull_dark
		elif class_id == "pt_boat":
			hull_mat = _mat_hull_teal
		hull_inst.set_surface_override_material(0, hull_mat)
		hull_inst.set_surface_override_material(1, _mat_deck)
		hull_inst.set_surface_override_material(2, _mat_keel_red)
		hull_inst.set_surface_override_material(3, _mat_accent_gold)
		root.add_child(hull_inst)

		# Floating 3D ship class + yardage + HP pip banner
		var lbl := Label3D.new()
		lbl.font_size = 56
		lbl.pixel_size = 0.042
		lbl.outline_modulate = Color(0.03, 0.05, 0.08)
		lbl.outline_size = 14
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.position = Vector3(0.0, float(bp["height"]) + 3.4, 0.0)
		root.add_child(lbl)

		var ship_entry := {
			"id": i,
			"class_id": class_id,
			"title": str(bp["title"]),
			"root": root,
			"label": lbl,
			"length": float(bp["length"]),
			"width": float(bp["width"]),
			"height": float(bp["height"]),
			"hp": int(bp["hp"]),
			"max_hp": int(bp["hp"]),
			"hit_pts": int(bp["hit_pts"]),
			"sink_bonus": int(bp["sink_bonus"]),
			"pos": Vector3(sx, water_y, sz),
			"yaw": deg_to_rad(yaw_deg),
			"speed": speed,
			"move_dir": 1.0 if (i % 2 == 0) else -1.0,
			"patrol_min_x": p_min,
			"patrol_max_x": p_max,
			"bob_phase": _rng.randf() * TAU,
			"list_dir": 1.0 if (i % 2 == 0) else -1.0,
			"sinking": false,
			"sink_t": 0.0,
			"sunk": false,
			"fire_points": [],
			"smoke_timer": 0.0,
		}
		if speed > 0.0:
			ship_entry["yaw"] = 0.0 if float(ship_entry["move_dir"]) > 0.0 else PI
			root.rotation.y = float(ship_entry["yaw"])

		_update_ship_label(ship_entry)
		_ships.append(ship_entry)

	emit_signal("fleet_changed")


func is_busy() -> bool:
	for s in _ships:
		var ship: Dictionary = s
		if bool(ship["sinking"]) and not bool(ship["sunk"]):
			return true
	return _wave_respawn_timer > 0.0


func get_alive_ship_count() -> int:
	var n: int = 0
	for s in _ships:
		var ship: Dictionary = s
		if not bool(ship["sinking"]) and not bool(ship["sunk"]):
			n += 1
	return n


func get_total_ship_count() -> int:
	return _ships.size()


func get_fleet_snapshot() -> Array:
	var out: Array = []
	for s in _ships:
		var ship: Dictionary = s
		if bool(ship["sunk"]):
			continue
		var p: Vector3 = ship["pos"]
		out.append({
			"x": p.x,
			"z": p.z,
			"yaw": float(ship["yaw"]),
			"length": float(ship["length"]),
			"width": float(ship["width"]),
			"hp": int(ship["hp"]),
			"max_hp": int(ship["max_hp"]),
			"sinking": bool(ship["sinking"]),
			"class_id": str(ship["class_id"]),
		})
	return out


func check_ball_segment(prev_pos: Vector3, curr_pos: Vector3, ball_vel: Vector3) -> Dictionary:
	## Swept collision test against every floating ship's oriented bounding box.
	var seg_len: float = prev_pos.distance_to(curr_pos)
	var samples: int = clampi(ceili(seg_len / 0.45), 2, 16)

	for s_idx in range(_ships.size()):
		var ship: Dictionary = _ships[s_idx]
		if bool(ship["sinking"]) or bool(ship["sunk"]):
			continue

		var sp: Vector3 = ship["pos"]
		var half_l: float = float(ship["length"]) * 0.54
		var half_w: float = float(ship["width"]) * 0.58
		var ship_h: float = float(ship["height"]) + 0.55
		var max_r: float = maxf(half_l, half_w) + 1.5

		# Fast broadphase distance check
		if minf(prev_pos.y, curr_pos.y) > water_y + ship_h:
			continue
		var mid_xz := Vector2((prev_pos.x + curr_pos.x) * 0.5 - sp.x, (prev_pos.z + curr_pos.z) * 0.5 - sp.z)
		if mid_xz.length() > max_r + seg_len * 0.6:
			continue

		var yaw: float = float(ship["yaw"])
		var cy: float = cos(-yaw)
		var sy: float = sin(-yaw)

		for k in range(samples + 1):
			var t: float = float(k) / float(samples)
			var pt: Vector3 = prev_pos.lerp(curr_pos, t)
			if pt.y < water_y - 0.35 or pt.y > water_y + ship_h:
				continue
			var dx: float = pt.x - sp.x
			var dz: float = pt.z - sp.z
			# Rotate into ship local space (ship length lies along local X, beam along local Z)
			var lx: float = dx * cy - dz * sy
			var lz: float = dx * sy + dz * cy
			if absf(lx) <= half_l and absf(lz) <= half_w:
				return _apply_ship_hit(ship, pt, Vector3(lx, maxf(0.9, pt.y - water_y), lz), ball_vel)

	return { "hit": false }


func _apply_ship_hit(ship: Dictionary, hit_world: Vector3, hit_local: Vector3, ball_vel: Vector3) -> Dictionary:
	var half_l: float = float(ship["length"]) * 0.5
	var half_w: float = float(ship["width"]) * 0.5
	var is_crit: bool = (absf(hit_local.x) <= half_l * 0.34 and absf(hit_local.z) <= half_w * 0.45)

	var new_hp: int = maxi(0, int(ship["hp"]) - 1)
	ship["hp"] = new_hp
	var sunk_now: bool = (new_hp <= 0)

	var base_pts: int = int(ship["hit_pts"])
	var crit_pts: int = 25 if is_crit else 0
	var sink_pts: int = int(ship["sink_bonus"]) if sunk_now else 0
	var total_pts: int = base_pts + crit_pts + sink_pts

	# Attach persistent deck fire point on the ship
	var fire_pts: Array = ship["fire_points"]
	fire_pts.append(hit_local)
	_spawn_impact_explosion(hit_world, sunk_now, total_pts, str(ship["title"]), is_crit)

	if sunk_now:
		ship["sinking"] = true
		ship["sink_t"] = 0.0
		var lbl: Label3D = ship["label"]
		if is_instance_valid(lbl):
			lbl.text = "%s SUNK!!" % str(ship["title"]).to_upper()
			lbl.modulate = Color(1.0, 0.36, 0.24)
		if get_alive_ship_count() == 0:
			_wave_respawn_timer = 2.6
	else:
		_update_ship_label(ship)

	emit_signal("fleet_changed")

	var rebound := Vector3(ball_vel.x * 0.2, maxf(3.2, absf(ball_vel.y) * 0.35 + 2.0), ball_vel.z * 0.2)
	return {
		"hit": true,
		"hit_pos": hit_world,
		"ship_pos": ship["pos"],
		"new_velocity": rebound,
		"ship_title": str(ship["title"]),
		"class_id": str(ship["class_id"]),
		"hp_left": new_hp,
		"max_hp": int(ship["max_hp"]),
		"sunk": sunk_now,
		"is_crit": is_crit,
		"points": total_pts,
		"sink_bonus": sink_pts,
		"alive_ships": get_alive_ship_count(),
	}


func spawn_water_splash(world_pos: Vector3) -> void:
	## Tall white ocean geyser splash + expanding concentric ripples when a ball lands in water!
	var sp := Vector3(world_pos.x, water_y + 0.08, world_pos.z)

	# Expanding white foam ripple rings on water surface
	for r_idx in range(2):
		var ring := MeshInstance3D.new()
		ring.mesh = _ring_mesh
		ring.material_override = _mat_ring
		ring.position = sp + Vector3(0.0, 0.04, 0.0)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fx_root.add_child(ring)
		_fx_particles.append({
			"node": ring,
			"vel": Vector3.ZERO,
			"rot_vel": Vector3.ZERO,
			"age": 0.0,
			"life": 0.85 + float(r_idx) * 0.35,
			"kind": "water_ring",
			"base_scale": 4.2 + float(r_idx) * 2.2,
		})

	# Tall vertical water geyser plume droplets
	for i in range(12):
		var drop := MeshInstance3D.new()
		drop.mesh = _sphere_mesh
		drop.material_override = _mat_splash
		drop.position = sp + Vector3(_rng.randf_range(-0.4, 0.4), 0.2, _rng.randf_range(-0.4, 0.4))
		drop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fx_root.add_child(drop)
		var ang: float = _rng.randf() * TAU
		var horiz: float = _rng.randf_range(0.6, 3.8)
		var up_v: float = _rng.randf_range(7.5, 14.5)
		_fx_particles.append({
			"node": drop,
			"vel": Vector3(cos(ang) * horiz, up_v, sin(ang) * horiz),
			"rot_vel": Vector3.ZERO,
			"age": 0.0,
			"life": 1.15,
			"kind": "splash_drop",
			"base_scale": _rng.randf_range(0.45, 0.95),
		})


func _spawn_impact_explosion(pos: Vector3, is_sink: bool, pts: int, title: String, is_crit: bool) -> void:
	var fire_count: int = 5 if is_sink else 2
	for f in range(fire_count):
		var fb := MeshInstance3D.new()
		fb.mesh = _sphere_mesh
		fb.material_override = _mat_fire
		fb.position = pos + Vector3(_rng.randf_range(-2.2, 2.2), _rng.randf_range(0.4, 2.0), _rng.randf_range(-1.4, 1.4))
		fb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fx_root.add_child(fb)
		_fx_particles.append({
			"node": fb,
			"vel": Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(2.2, 4.5), _rng.randf_range(-1.0, 1.0)),
			"rot_vel": Vector3.ZERO,
			"age": 0.0,
			"life": 0.58 if is_sink else 0.40,
			"kind": "fireball",
			"base_scale": 3.6 if is_sink else 2.2,
		})

	var debris_count: int = 12 if is_sink else 5
	for d in range(debris_count):
		var deb := MeshInstance3D.new()
		deb.mesh = _debris_mesh
		deb.material_override = _mat_debris if (d % 3 != 0) else _mat_keel_red
		deb.position = pos + Vector3(_rng.randf_range(-1.5, 1.5), _rng.randf_range(0.6, 2.0), _rng.randf_range(-1.2, 1.2))
		deb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fx_root.add_child(deb)
		var ang: float = _rng.randf() * TAU
		var spd: float = _rng.randf_range(4.0, 13.0)
		_fx_particles.append({
			"node": deb,
			"vel": Vector3(cos(ang) * spd, _rng.randf_range(8.0, 17.5), sin(ang) * spd),
			"rot_vel": Vector3(_rng.randf_range(-8.0, 8.0), _rng.randf_range(-8.0, 8.0), _rng.randf_range(-8.0, 8.0)),
			"age": 0.0,
			"life": 1.65,
			"kind": "debris",
			"base_scale": 1.0,
		})

	# Expanding blast shockwave ring on the water
	var ring := MeshInstance3D.new()
	ring.mesh = _ring_mesh
	ring.material_override = _mat_ring
	ring.position = Vector3(pos.x, water_y + 0.14, pos.z)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fx_root.add_child(ring)
	_fx_particles.append({
		"node": ring,
		"vel": Vector3.ZERO,
		"rot_vel": Vector3.ZERO,
		"age": 0.0,
		"life": 0.95 if is_sink else 0.55,
		"kind": "water_ring",
		"base_scale": 11.0 if is_sink else 5.5,
	})

	# Floating 3D Score Popup
	var pop := Label3D.new()
	if is_sink:
		pop.text = "%s SUNK!!  +%d PTS" % [title.to_upper(), pts]
		pop.modulate = Color(1.0, 0.92, 0.25)
		pop.font_size = 86
	elif is_crit:
		pop.text = "DIRECT CITADEL HIT!  +%d PTS" % pts
		pop.modulate = Color(1.0, 0.68, 0.22)
		pop.font_size = 76
	else:
		pop.text = "HIT!  +%d PTS" % pts
		pop.modulate = Color(0.55, 0.98, 0.72)
		pop.font_size = 72
	pop.pixel_size = 0.044
	pop.outline_modulate = Color(0.03, 0.04, 0.06)
	pop.outline_size = 16
	pop.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	pop.position = pos + Vector3(0.0, 4.2, 0.0)
	_fx_root.add_child(pop)
	_fx_particles.append({
		"node": pop,
		"vel": Vector3(0.0, 3.0, 0.0),
		"rot_vel": Vector3.ZERO,
		"age": 0.0,
		"life": 1.9 if is_sink else 1.35,
		"kind": "popup",
		"base_scale": 1.0,
	})


func _process(delta: float) -> void:
	var dt: float = minf(delta, 0.05)
	_time += dt

	var moved_any: bool = false
	for s_idx in range(_ships.size()):
		var ship: Dictionary = _ships[s_idx]
		if bool(ship["sunk"]):
			continue

		var root: Node3D = ship["root"]
		if not is_instance_valid(root):
			continue

		if bool(ship["sinking"]):
			var st: float = float(ship["sink_t"]) + dt / 2.4
			ship["sink_t"] = st
			var p: Vector3 = ship["pos"]
			var list_sign: float = float(ship["list_dir"])
			var ease_s: float = st * st
			root.position = Vector3(p.x, water_y - ease_s * 8.5, p.z)
			root.rotation.x = deg_to_rad(lerpf(0.0, 56.0 * list_sign, minf(st * 1.2, 1.0)))
			root.rotation.z = deg_to_rad(lerpf(0.0, -28.0, minf(st * 1.1, 1.0)))
			# Bubble foam & rising smoke while going under
			var sm_t: float = float(ship["smoke_timer"]) - dt
			if sm_t <= 0.0 and st < 0.85:
				sm_t = 0.14
				_spawn_smoke_puff(Vector3(p.x + _rng.randf_range(-4.0, 4.0), water_y + 0.5, p.z + _rng.randf_range(-2.0, 2.0)), true)
			ship["smoke_timer"] = sm_t
			if st >= 1.0:
				ship["sunk"] = true
				root.visible = false
				emit_signal("fleet_changed")
			continue

		# Patrol movement across bay if speed > 0
		var spd: float = float(ship["speed"])
		var pos: Vector3 = ship["pos"]
		if spd > 0.05:
			var mdir: float = float(ship["move_dir"])
			pos.x += mdir * spd * dt
			var min_x: float = float(ship["patrol_min_x"])
			var max_x: float = float(ship["patrol_max_x"])
			if pos.x >= max_x:
				pos.x = max_x
				ship["move_dir"] = -1.0
				ship["yaw"] = PI
			elif pos.x <= min_x:
				pos.x = min_x
				ship["move_dir"] = 1.0
				ship["yaw"] = 0.0
			ship["pos"] = pos
			root.rotation.y = lerpf(root.rotation.y, float(ship["yaw"]), clampf(dt * 4.5, 0.0, 1.0))
			moved_any = true

		# Ocean swell bobbing + slight damage list if hit
		var ph: float = float(ship["bob_phase"])
		var dmg_frac: float = float(int(ship["max_hp"]) - int(ship["hp"])) / float(maxi(1, int(ship["max_hp"])))
		var bob_y: float = sin(_time * 1.65 + ph) * 0.22 - dmg_frac * 0.45
		var roll_rad: float = sin(_time * 1.25 + ph * 1.3) * 0.045 + dmg_frac * 0.16 * float(ship["list_dir"])
		var pitch_rad: float = cos(_time * 1.05 + ph * 0.7) * 0.025
		root.position = Vector3(pos.x, water_y + bob_y, pos.z)
		root.rotation.x = roll_rad
		root.rotation.z = pitch_rad

		# Persistent fire & smoke plumes from damaged decks
		var fpts: Array = ship["fire_points"]
		if not fpts.is_empty():
			var sm_t: float = float(ship["smoke_timer"]) - dt
			if sm_t <= 0.0:
				sm_t = 0.22
				var chosen_local: Vector3 = fpts[_rng.randi_range(0, fpts.size() - 1)]
				var world_fire: Vector3 = root.to_global(chosen_local)
				_spawn_smoke_puff(world_fire, false)
			ship["smoke_timer"] = sm_t

	if moved_any and int(_time * 6.0) != int((_time - dt) * 6.0):
		emit_signal("fleet_changed")

	# Auto-deploy reinforcement wave once all ships in current wave finish sinking
	if _wave_respawn_timer > 0.0:
		_wave_respawn_timer -= dt
		if _wave_respawn_timer <= 0.0:
			wave_number += 1
			_spawn_wave_from_spec()
			emit_signal("fleet_wave_cleared", wave_number)

	_update_fx_particles(dt)


func _spawn_smoke_puff(pos: Vector3, is_foam: bool) -> void:
	var puff := MeshInstance3D.new()
	puff.mesh = _sphere_mesh
	puff.material_override = _mat_splash if is_foam else (_mat_fire if _rng.randf() < 0.28 else _mat_smoke)
	puff.position = pos
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fx_root.add_child(puff)
	_fx_particles.append({
		"node": puff,
		"vel": Vector3(_rng.randf_range(-0.8, 0.8), _rng.randf_range(2.6, 5.0), _rng.randf_range(-0.8, 0.8)),
		"rot_vel": Vector3.ZERO,
		"age": 0.0,
		"life": 0.95 if not is_foam else 0.75,
		"kind": "smoke",
		"base_scale": 1.15 if is_foam else 1.45,
	})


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
			var sc: float = lerpf(0.5, bscale * 1.65, u) * (1.0 - maxf(0.0, (u - 0.65) / 0.35))
			node.scale = Vector3.ONE * maxf(0.05, sc)
		elif kind == "water_ring":
			var sc: float = lerpf(0.6, bscale, u)
			node.scale = Vector3(sc, 0.22 * (1.0 - u), sc)
		elif kind == "splash_drop":
			vel.y -= 20.0 * dt
			node.position += vel * dt
			fx["vel"] = vel
			var sc: float = bscale * (1.0 - u * 0.7)
			node.scale = Vector3.ONE * maxf(0.05, sc)
		elif kind == "debris":
			vel.y -= 18.5 * dt
			node.position += vel * dt
			var rv: Vector3 = fx["rot_vel"]
			node.rotation += rv * dt
			fx["vel"] = vel
			if node.position.y < water_y - 0.8:
				node.queue_free()
				continue
		elif kind == "popup":
			node.position += vel * dt
			if node is Label3D:
				var lbl := node as Label3D
				var alpha: float = clampf(1.0 - maxf(0.0, (u - 0.55) / 0.45), 0.0, 1.0)
				var mc: Color = lbl.modulate
				mc.a = alpha
				lbl.modulate = mc

		alive.append(fx)
	_fx_particles = alive


func _update_ship_label(ship: Dictionary) -> void:
	var lbl: Label3D = ship["label"]
	if not is_instance_valid(lbl):
		return
	var p: Vector3 = ship["pos"]
	var dist_yd: int = roundi(Vector2(p.x, p.z).length() * 1.0936133)
	var hp: int = int(ship["hp"])
	var max_hp: int = int(ship["max_hp"])
	var pips: String = ""
	for i in range(max_hp):
		pips += "■" if i < hp else "□"
	var sink_b: int = int(ship["sink_bonus"])
	lbl.text = "%s • %d YDS\n%s (+%d SINK)" % [str(ship["title"]).to_upper(), dist_yd, pips, sink_b]
	if hp == 1:
		lbl.modulate = Color(1.0, 0.42, 0.32)
	elif hp < max_hp:
		lbl.modulate = Color(1.0, 0.86, 0.34)
	else:
		lbl.modulate = Color(0.92, 0.98, 1.0)


# --- PROCEDURAL 4-SURFACE SCULPTED 3D NAVAL WARSHIP MESHES ---
# Ship bow (+X) / stern (-X) runs along local X axis, beam width along local Z axis, height along +Y.

func _build_ship_mesh(class_id: String) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var bp: Dictionary = SHIP_SPECS[class_id]
	var L: float = float(bp["length"])
	var W: float = float(bp["width"])

	var s0_v := PackedVector3Array(); var s0_n := PackedVector3Array(); var s0_u := PackedVector2Array(); var s0_i := PackedInt32Array()
	var s1_v := PackedVector3Array(); var s1_n := PackedVector3Array(); var s1_u := PackedVector2Array(); var s1_i := PackedInt32Array()
	var s2_v := PackedVector3Array(); var s2_n := PackedVector3Array(); var s2_u := PackedVector2Array(); var s2_i := PackedInt32Array()
	var s3_v := PackedVector3Array(); var s3_n := PackedVector3Array(); var s3_u := PackedVector2Array(); var s3_i := PackedInt32Array()

	# Surface 2: Anti-fouling red lower hull keel with real pointed V-bow & flared hull!
	_append_pointed_hull(s2_v, s2_n, s2_u, s2_i, -0.5, 0.72, L * 0.96, W * 0.84, W * 0.92, 0.24)

	if class_id == "pt_boat":
		# Sleek fast coastal Patrol Boat with pointed prow & sloped cabin
		_append_pointed_hull(s0_v, s0_n, s0_u, s0_i, 0.65, 1.05, L, W * 0.90, W * 1.02, 0.28)
		_append_box(s1_v, s1_n, s1_u, s1_i, Vector3(-0.3, 1.72, 0.0), Vector3(L * 0.68, 0.10, W * 0.78))
		_append_box(s0_v, s0_n, s0_u, s0_i, Vector3(-0.8, 2.25, 0.0), Vector3(3.4, 1.15, W * 0.56))
		_append_box(s1_v, s1_n, s1_u, s1_i, Vector3(0.95, 2.40, 0.0), Vector3(0.25, 0.45, W * 0.50))
		_append_box(s3_v, s3_n, s3_u, s3_i, Vector3(-0.5, 3.15, 0.0), Vector3(0.18, 1.1, 0.18))
		_append_box(s1_v, s1_n, s1_u, s1_i, Vector3(2.4, 1.98, 0.0), Vector3(1.1, 0.36, 0.85))
		_append_box(s1_v, s1_n, s1_u, s1_i, Vector3(3.3, 2.04, 0.0), Vector3(1.4, 0.12, 0.14))

	elif class_id == "submarine":
		# Sleek tapered attack Submarine with pointed bow & stern, conning sail, dive planes
		_append_pointed_hull(s0_v, s0_n, s0_u, s0_i, 0.35, 1.25, L, W * 0.88, W * 0.72, 0.34)
		_append_box(s0_v, s0_n, s0_u, s0_i, Vector3(1.2, 2.38, 0.0), Vector3(3.6, 1.75, 1.48))
		_append_box(s1_v, s1_n, s1_u, s1_i, Vector3(0.0, 1.62, 0.0), Vector3(L * 0.62, 0.10, W * 0.44))
		_append_box(s1_v, s1_n, s1_u, s1_i, Vector3(1.4, 2.35, 0.0), Vector3(0.95, 0.16, 4.0))
		_append_box(s3_v, s3_n, s3_u, s3_i, Vector3(1.6, 3.80, 0.0), Vector3(0.20, 1.35, 0.20))
		_append_box(s3_v, s3_n, s3_u, s3_i, Vector3(2.05, 4.40, 0.0), Vector3(0.65, 0.18, 0.18))

	elif class_id == "destroyer" or class_id == "cruiser":
		var is_cruiser: bool = (class_id == "cruiser")
		# Flared pointed warship hull with elevated forecastle
		_append_pointed_hull(s0_v, s0_n, s0_u, s0_i, 0.65, 1.42, L, W * 0.88, W * 1.02, 0.26)
		_append_box(s1_v, s1_n, s1_u, s1_i, Vector3(-L * 0.04, 2.08, 0.0), Vector3(L * 0.72, 0.10, W * 0.82))
		# Stepped armored bridge superstructure + dark bridge windows
		_append_box(s0_v, s0_n, s0_u, s0_i, Vector3(L * 0.05, 2.90, 0.0), Vector3(L * 0.28, 1.65, W * 0.58))
		_append_box(s0_v, s0_n, s0_u, s0_i, Vector3(L * 0.09, 4.10, 0.0), Vector3(L * 0.15, 1.05, W * 0.44))
		_append_box(s1_v, s1_n, s1_u, s1_i, Vector3(L * 0.165, 4.25, 0.0), Vector3(0.20, 0.36, W * 0.42))
		# Angled smokestack funnel(s) with dark exhaust caps
		_append_box(s0_v, s0_n, s0_u, s0_i, Vector3(-L * 0.09, 3.20, 0.0), Vector3(2.1, 2.0, 1.65))
		_append_box(s1_v, s1_n, s1_u, s1_i, Vector3(-L * 0.09, 4.25, 0.0), Vector3(2.15, 0.35, 1.70))
		if is_cruiser:
			_append_box(s0_v, s0_n, s0_u, s0_i, Vector3(-L * 0.22, 3.00, 0.0), Vector3(1.9, 1.8, 1.55))
			_append_box(s1_v, s1_n, s1_u, s1_i, Vector3(-L * 0.22, 3.95, 0.0), Vector3(1.95, 0.32, 1.60))
		# Forward & Aft twin-barrel naval gun turrets
		for dir_x: float in [1.0, -1.0]:
			var tx: float = dir_x * L * 0.30
			_append_box(s0_v, s0_n, s0_u, s0_i, Vector3(tx, 2.48, 0.0), Vector3(2.4, 0.78, 1.95))
			for bz: float in [-0.34, 0.34]:
				_append_box(s1_v, s1_n, s1_u, s1_i, Vector3(tx + dir_x * 2.1, 2.60, bz), Vector3(2.8, 0.16, 0.16))
		# Lattice radar mast & cross-yardarm
		_append_box(s0_v, s0_n, s0_u, s0_i, Vector3(L * 0.09, 5.40, 0.0), Vector3(0.28, 1.85, 0.28))
		_append_box(s3_v, s3_n, s3_u, s3_i, Vector3(L * 0.09, 5.95, 0.0), Vector3(0.24, 0.26, 2.6))

	else:
		# Massive Flagship Aircraft Carrier with flared pointed lower hull, overhanging flight deck & island
		_append_pointed_hull(s0_v, s0_n, s0_u, s0_i, 0.65, 2.05, L * 0.94, W * 0.74, W * 0.86, 0.18)
		# Overhanging dark asphalt-steel flight deck
		_append_box(s1_v, s1_n, s1_u, s1_i, Vector3(0.0, 2.86, 0.0), Vector3(L * 1.00, 0.38, W * 1.04))
		# Starboard island control tower + bridge glass
		_append_box(s0_v, s0_n, s0_u, s0_i, Vector3(2.5, 4.60, -W * 0.36), Vector3(6.8, 3.2, 2.1))
		_append_box(s0_v, s0_n, s0_u, s0_i, Vector3(2.8, 6.45, -W * 0.36), Vector3(3.2, 0.95, 1.55))
		_append_box(s1_v, s1_n, s1_u, s1_i, Vector3(4.5, 5.65, -W * 0.36), Vector3(0.25, 0.45, 1.85))
		# Painted runway centerline & deck edge markings
		_append_box(s3_v, s3_n, s3_u, s3_i, Vector3(0.0, 3.07, 0.45), Vector3(L * 0.88, 0.05, 0.42))
		_append_box(s3_v, s3_n, s3_u, s3_i, Vector3(L * 0.43, 3.07, 0.0), Vector3(0.45, 0.05, W * 0.88))
		_append_box(s3_v, s3_n, s3_u, s3_i, Vector3(-L * 0.43, 3.07, 0.0), Vector3(0.45, 0.05, W * 0.88))
		# Radar mast on island
		_append_box(s0_v, s0_n, s0_u, s0_i, Vector3(2.8, 7.60, -W * 0.36), Vector3(0.32, 1.6, 0.32))
		_append_box(s3_v, s3_n, s3_u, s3_i, Vector3(2.8, 8.05, -W * 0.36), Vector3(0.24, 0.30, 2.8))
		# Parked carrier jet silhouettes on the flight deck
		for ax: float in [-10.5, -3.8, 9.2]:
			_append_box(s0_v, s0_n, s0_u, s0_i, Vector3(ax, 3.30, W * 0.26), Vector3(3.1, 0.42, 0.68))
			_append_box(s0_v, s0_n, s0_u, s0_i, Vector3(ax - 0.3, 3.26, W * 0.26), Vector3(0.92, 0.12, 2.9))

	_commit_surface(mesh, s0_v, s0_n, s0_u, s0_i)
	_commit_surface(mesh, s1_v, s1_n, s1_u, s1_i)
	_commit_surface(mesh, s2_v, s2_n, s2_u, s2_i)
	_commit_surface(mesh, s3_v, s3_n, s3_u, s3_i)
	return mesh


static func _append_pointed_hull(verts: PackedVector3Array, norms: PackedVector3Array, uvs: PackedVector2Array, indices: PackedInt32Array, y_bot: float, height: float, length: float, bot_w: float, top_w: float, bow_frac: float) -> void:
	## Realistic flared naval hull with a sharp pointed V-bow along +X and tapered transom stern along -X.
	var y_top: float = y_bot + height
	var hl: float = length * 0.5
	var x_bow_tip_bot: float = hl - height * 0.22
	var x_bow_tip_top: float = hl
	var x_bow_sh: float = hl * (1.0 - bow_frac * 2.0)
	var x_stern: float = -hl
	var bw: float = bot_w * 0.5
	var tw: float = top_w * 0.5
	var sw_bot: float = bw * 0.72
	var sw_top: float = tw * 0.78

	# Bottom ring (5 points: bow tip, bow-shoulder right, stern right, stern left, bow-shoulder left)
	var b_pts: Array[Vector3] = [
		Vector3(x_bow_tip_bot, y_bot, 0.0),
		Vector3(x_bow_sh, y_bot, bw),
		Vector3(x_stern, y_bot, sw_bot),
		Vector3(x_stern, y_bot, -sw_bot),
		Vector3(x_bow_sh, y_bot, -bw),
	]
	# Top deck ring (flared slightly wider & raked forward at the prow!)
	var t_pts: Array[Vector3] = [
		Vector3(x_bow_tip_top, y_top, 0.0),
		Vector3(x_bow_sh, y_top, tw),
		Vector3(x_stern, y_top, sw_top),
		Vector3(x_stern, y_top, -sw_top),
		Vector3(x_bow_sh, y_top, -tw),
	]

	# 5 flared hull side walls
	for i in range(5):
		var j: int = (i + 1) % 5
		var p0: Vector3 = b_pts[i]
		var p1: Vector3 = t_pts[i]
		var p2: Vector3 = t_pts[j]
		var p3: Vector3 = b_pts[j]
		var mid_out: Vector3 = ((p0 + p1 + p2 + p3) * 0.25) - Vector3(0.0, y_bot + height * 0.5, 0.0)
		var out_n: Vector3 = (p1 - p0).cross(p3 - p0).normalized()
		if out_n.dot(mid_out) < 0.0:
			out_n = -out_n
		_append_quad(verts, norms, uvs, indices, p0, p1, p2, p3, out_n)

	# Deck top cap (split into pointed bow triangle + main deck quad)
	_append_quad(verts, norms, uvs, indices, t_pts[0], t_pts[1], t_pts[4], t_pts[0], Vector3.UP)
	_append_quad(verts, norms, uvs, indices, t_pts[1], t_pts[2], t_pts[3], t_pts[4], Vector3.UP)
	# Bottom keel cap
	_append_quad(verts, norms, uvs, indices, b_pts[0], b_pts[4], b_pts[1], b_pts[0], Vector3.DOWN)
	_append_quad(verts, norms, uvs, indices, b_pts[4], b_pts[3], b_pts[2], b_pts[1], Vector3.DOWN)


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
