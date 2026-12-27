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

# Shared procedural meshes & materials
var _ship_meshes: Dictionary = {}
var _mat_hull_grey: StandardMaterial3D
var _mat_hull_dark: StandardMaterial3D
var _mat_hull_teal: StandardMaterial3D
var _mat_deck: StandardMaterial3D
var _mat_keel_red: StandardMaterial3D
var _mat_accent_gold: StandardMaterial3D
var _mat_wake: StandardMaterial3D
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


func _init_shared_assets() -> void:
	_mat_hull_grey = StandardMaterial3D.new()
	_mat_hull_grey.albedo_color = Color(0.46, 0.51, 0.56)
	_mat_hull_grey.metallic = 0.35
	_mat_hull_grey.roughness = 0.45

	_mat_hull_dark = StandardMaterial3D.new()
	_mat_hull_dark.albedo_color = Color(0.18, 0.21, 0.25)
	_mat_hull_dark.metallic = 0.40
	_mat_hull_dark.roughness = 0.38

	_mat_hull_teal = StandardMaterial3D.new()
	_mat_hull_teal.albedo_color = Color(0.14, 0.48, 0.62)
	_mat_hull_teal.metallic = 0.22
	_mat_hull_teal.roughness = 0.36

	_mat_deck = StandardMaterial3D.new()
	_mat_deck.albedo_color = Color(0.28, 0.32, 0.36)
	_mat_deck.roughness = 0.72

	_mat_keel_red = StandardMaterial3D.new()
	_mat_keel_red.albedo_color = Color(0.76, 0.16, 0.14)
	_mat_keel_red.roughness = 0.52

	_mat_accent_gold = StandardMaterial3D.new()
	_mat_accent_gold.albedo_color = Color(1.0, 0.84, 0.20)
	_mat_accent_gold.emission_enabled = true
	_mat_accent_gold.emission = Color(1.0, 0.82, 0.18)
	_mat_accent_gold.emission_energy_multiplier = 0.45
	_mat_accent_gold.roughness = 0.32

	_mat_wake = StandardMaterial3D.new()
	_mat_wake.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_wake.albedo_color = Color(0.88, 0.96, 1.0, 0.58)
	_mat_wake.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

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
	_mat_debris.albedo_color = Color(0.32, 0.34, 0.36)
	_mat_debris.metallic = 0.4
	_mat_debris.roughness = 0.5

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
		var hull_mat: StandardMaterial3D = _mat_hull_grey
		if class_id == "submarine":
			hull_mat = _mat_hull_dark
		elif class_id == "pt_boat":
			hull_mat = _mat_hull_teal
		hull_inst.set_surface_override_material(0, hull_mat)
		hull_inst.set_surface_override_material(1, _mat_deck)
		hull_inst.set_surface_override_material(2, _mat_keel_red)
		hull_inst.set_surface_override_material(3, _mat_accent_gold)
		root.add_child(hull_inst)

		# Subtle white waterline wake collar around the ship
		var wake_mesh := BoxMesh.new()
		wake_mesh.size = Vector3(float(bp["length"]) * 1.08, 0.06, float(bp["width"]) * 1.18)
		var wake_inst := MeshInstance3D.new()
		wake_inst.mesh = wake_mesh
		wake_inst.material_override = _mat_wake
		wake_inst.position = Vector3(0.0, 0.05, 0.0)
		wake_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(wake_inst)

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


# --- PROCEDURAL 4-SURFACE 3D NAVAL WARSHIP MESHES ---
# Ship bow/stern runs along local X axis, beam width along local Z axis, height along +Y.

func _build_ship_mesh(class_id: String) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var bp: Dictionary = SHIP_SPECS[class_id]
	var L: float = float(bp["length"])
	var W: float = float(bp["width"])

	var s0_v := PackedVector3Array(); var s0_n := PackedVector3Array(); var s0_u := PackedVector2Array(); var s0_i := PackedInt32Array()
	var s1_v := PackedVector3Array(); var s1_n := PackedVector3Array(); var s1_u := PackedVector2Array(); var s1_i := PackedInt32Array()
	var s2_v := PackedVector3Array(); var s2_n := PackedVector3Array(); var s2_u := PackedVector2Array(); var s2_i := PackedInt32Array()
	var s3_v := PackedVector3Array(); var s3_n := PackedVector3Array(); var s3_u := PackedVector2Array(); var s3_i := PackedInt32Array()

	# Surface 2: Red waterline lower hull keel (shared style across warships)
	_append_box(s2_v, s2_n, s2_u, s2_i, Vector3(0.0, 0.35, 0.0), Vector3(L * 0.86, 0.72, W * 0.86))
	_append_box(s2_v, s2_n, s2_u, s2_i, Vector3(L * 0.44, 0.38, 0.0), Vector3(L * 0.14, 0.68, W * 0.50))

	if class_id == "pt_boat":
		# Sleek fast Patrol Boat
		_append_box(s0_v, s0_n, s0_u, s0_i, Vector3(0.0, 1.05, 0.0), Vector3(L * 0.82, 0.95, W * 0.94))
		_append_box(s0_v, s0_n, s0_u, s0_i, Vector3(L * 0.44, 1.08, 0.0), Vector3(L * 0.22, 0.85, W * 0.56))
		_append_box(s0_v, s0_n, s0_u, s0_i, Vector3(-0.6, 2.05, 0.0), Vector3(3.6, 1.25, W * 0.62))
		_append_box(s1_v, s1_n, s1_u, s1_i, Vector3(0.2, 1.56, 0.0), Vector3(L * 0.74, 0.14, W * 0.82))
		_append_box(s3_v, s3_n, s3_u, s3_i, Vector3(0.0, 2.85, 0.0), Vector3(0.28, 1.1, 0.28))
		_append_box(s3_v, s3_n, s3_u, s3_i, Vector3(2.8, 1.82, 0.0), Vector3(1.6, 0.35, 0.9))

	elif class_id == "submarine":
		# Sleek dark Submarine with conning tower & periscope
		_append_box(s0_v, s0_n, s0_u, s0_i, Vector3(0.0, 0.95, 0.0), Vector3(L * 0.84, 1.15, W * 0.88))
		_append_box(s0_v, s0_n, s0_u, s0_i, Vector3(L * 0.44, 0.88, 0.0), Vector3(L * 0.18, 0.95, W * 0.55))
		_append_box(s0_v, s0_n, s0_u, s0_i, Vector3(-L * 0.44, 0.88, 0.0), Vector3(L * 0.18, 0.90, W * 0.48))
		# Conning tower / sail
		_append_box(s0_v, s0_n, s0_u, s0_i, Vector3(1.2, 2.35, 0.0), Vector3(3.6, 1.85, 1.65))
		# Dive planes & deck walkway
		_append_box(s1_v, s1_n, s1_u, s1_i, Vector3(0.0, 1.56, 0.0), Vector3(L * 0.72, 0.14, W * 0.52))
		_append_box(s1_v, s1_n, s1_u, s1_i, Vector3(1.4, 2.25, 0.0), Vector3(0.9, 0.18, 3.8))
		# Periscope + beacon tip
		_append_box(s3_v, s3_n, s3_u, s3_i, Vector3(1.6, 3.85, 0.0), Vector3(0.24, 1.35, 0.24))
		_append_box(s3_v, s3_n, s3_u, s3_i, Vector3(2.1, 4.45, 0.0), Vector3(0.75, 0.22, 0.22))

	elif class_id == "destroyer" or class_id == "cruiser":
		# Classic Grey Naval Warship with stepped bridge, funnels, radar mast, and front/aft turrets
		var is_cruiser: bool = (class_id == "cruiser")
		_append_box(s0_v, s0_n, s0_u, s0_i, Vector3(0.0, 1.25, 0.0), Vector3(L * 0.84, 1.35, W * 0.94))
		_append_box(s0_v, s0_n, s0_u, s0_i, Vector3(L * 0.45, 1.35, 0.0), Vector3(L * 0.18, 1.25, W * 0.52))
		_append_box(s0_v, s0_n, s0_u, s0_i, Vector3(-L * 0.44, 1.22, 0.0), Vector3(L * 0.14, 1.15, W * 0.68))
		# Bridge superstructure
		_append_box(s0_v, s0_n, s0_u, s0_i, Vector3(L * 0.06, 2.75, 0.0), Vector3(L * 0.26, 1.85, W * 0.62))
		_append_box(s0_v, s0_n, s0_u, s0_i, Vector3(L * 0.10, 4.05, 0.0), Vector3(L * 0.14, 1.05, W * 0.46))
		# Smokestack funnel(s)
		_append_box(s1_v, s1_n, s1_u, s1_i, Vector3(-L * 0.08, 3.25, 0.0), Vector3(2.2, 2.2, 1.7))
		if is_cruiser:
			_append_box(s1_v, s1_n, s1_u, s1_i, Vector3(-L * 0.21, 3.05, 0.0), Vector3(2.0, 1.9, 1.6))
		# Main deck plate
		_append_box(s1_v, s1_n, s1_u, s1_i, Vector3(0.0, 1.96, 0.0), Vector3(L * 0.82, 0.14, W * 0.86))
		# Forward & Aft gun turrets + barrels
		_append_box(s0_v, s0_n, s0_u, s0_i, Vector3(L * 0.29, 2.38, 0.0), Vector3(2.4, 0.85, 2.0))
		_append_box(s1_v, s1_n, s1_u, s1_i, Vector3(L * 0.39, 2.50, 0.0), Vector3(2.8, 0.24, 0.55))
		_append_box(s0_v, s0_n, s0_u, s0_i, Vector3(-L * 0.32, 2.38, 0.0), Vector3(2.4, 0.85, 2.0))
		_append_box(s1_v, s1_n, s1_u, s1_i, Vector3(-L * 0.42, 2.50, 0.0), Vector3(2.8, 0.24, 0.55))
		# Gold radar mast & bridge trim
		_append_box(s3_v, s3_n, s3_u, s3_i, Vector3(L * 0.10, 5.25, 0.0), Vector3(0.32, 1.75, 0.32))
		_append_box(s3_v, s3_n, s3_u, s3_i, Vector3(L * 0.10, 5.85, 0.0), Vector3(0.30, 0.32, 2.4))

	else:
		# Massive Flagship Aircraft Carrier with flat flight deck, yellow runway stripes & island tower
		_append_box(s0_v, s0_n, s0_u, s0_i, Vector3(0.0, 1.55, 0.0), Vector3(L * 0.90, 2.05, W * 0.80))
		# Wide overhanging flight deck
		_append_box(s1_v, s1_n, s1_u, s1_i, Vector3(0.0, 2.75, 0.0), Vector3(L * 1.00, 0.45, W * 1.02))
		# Starboard island control tower
		_append_box(s0_v, s0_n, s0_u, s0_i, Vector3(2.5, 4.55, -W * 0.34), Vector3(6.8, 3.2, 2.2))
		_append_box(s0_v, s0_n, s0_u, s0_i, Vector3(2.8, 6.45, -W * 0.34), Vector3(3.2, 0.95, 1.6))
		# Bright yellow flight deck centerline & angled landing stripes
		_append_box(s3_v, s3_n, s3_u, s3_i, Vector3(0.0, 3.01, 0.4), Vector3(L * 0.88, 0.08, 0.55))
		_append_box(s3_v, s3_n, s3_u, s3_i, Vector3(L * 0.42, 3.01, 0.0), Vector3(0.65, 0.08, W * 0.86))
		_append_box(s3_v, s3_n, s3_u, s3_i, Vector3(-L * 0.42, 3.01, 0.0), Vector3(0.65, 0.08, W * 0.86))
		# Radar mast on island
		_append_box(s3_v, s3_n, s3_u, s3_i, Vector3(2.8, 7.55, -W * 0.34), Vector3(0.35, 1.4, 2.6))
		# 3 tiny parked deck aircraft silhouettes
		for ax: float in [-10.0, -3.5, 9.5]:
			_append_box(s0_v, s0_n, s0_u, s0_i, Vector3(ax, 3.28, W * 0.24), Vector3(2.8, 0.45, 0.75))
			_append_box(s0_v, s0_n, s0_u, s0_i, Vector3(ax - 0.2, 3.24, W * 0.24), Vector3(0.95, 0.16, 2.8))

	_commit_surface(mesh, s0_v, s0_n, s0_u, s0_i)
	_commit_surface(mesh, s1_v, s1_n, s1_u, s1_i)
	_commit_surface(mesh, s2_v, s2_n, s2_u, s2_i)
	_commit_surface(mesh, s3_v, s3_n, s3_u, s3_i)
	return mesh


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
