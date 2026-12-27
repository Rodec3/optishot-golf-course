extends RefCounted
class_name ShotModel

## Converts OptiShot club metrics, direct ball launch telemetry, or GSPro Open Connect JSON
## into standardized 3D launch parameters (ball speed, VLA, HLA, backspin, sidespin).

const CourseDataScript = preload("res://scripts/course/course_data.gd")

const MPH_TO_MPS := 0.44704
const MPS_TO_MPH := 2.2369363

const CLUBS: Array = [
	{ "id": "DR", "name": "Driver", "loft": 10.5, "smash": 1.48, "std_speed": 98.0, "carry_yd": 227, "base_spin": 2650.0, "launch_ratio": 1.12 },
	{ "id": "3W", "name": "3 Wood", "loft": 15.0, "smash": 1.44, "std_speed": 94.0, "carry_yd": 222, "base_spin": 3500.0, "launch_ratio": 0.90 },
	{ "id": "5W", "name": "5 Wood", "loft": 18.5, "smash": 1.41, "std_speed": 91.0, "carry_yd": 216, "base_spin": 4300.0, "launch_ratio": 0.84 },
	{ "id": "4H", "name": "4 Hybrid", "loft": 22.0, "smash": 1.38, "std_speed": 88.0, "carry_yd": 203, "base_spin": 4900.0, "launch_ratio": 0.78 },
	{ "id": "5I", "name": "5 Iron", "loft": 25.0, "smash": 1.35, "std_speed": 85.0, "carry_yd": 188, "base_spin": 5400.0, "launch_ratio": 0.72 },
	{ "id": "6I", "name": "6 Iron", "loft": 29.0, "smash": 1.33, "std_speed": 83.0, "carry_yd": 176, "base_spin": 6100.0, "launch_ratio": 0.68 },
	{ "id": "7I", "name": "7 Iron", "loft": 33.0, "smash": 1.31, "std_speed": 81.0, "carry_yd": 165, "base_spin": 6900.0, "launch_ratio": 0.65 },
	{ "id": "8I", "name": "8 Iron", "loft": 37.0, "smash": 1.28, "std_speed": 79.0, "carry_yd": 153, "base_spin": 7700.0, "launch_ratio": 0.63 },
	{ "id": "9I", "name": "9 Iron", "loft": 41.0, "smash": 1.25, "std_speed": 77.0, "carry_yd": 141, "base_spin": 8400.0, "launch_ratio": 0.62 },
	{ "id": "PW", "name": "Pitching Wedge", "loft": 46.0, "smash": 1.20, "std_speed": 74.0, "carry_yd": 126, "base_spin": 9100.0, "launch_ratio": 0.60 },
	{ "id": "GW", "name": "Gap Wedge", "loft": 51.0, "smash": 1.15, "std_speed": 71.0, "carry_yd": 111, "base_spin": 9600.0, "launch_ratio": 0.58 },
	{ "id": "SW", "name": "Sand Wedge", "loft": 56.0, "smash": 1.10, "std_speed": 67.0, "carry_yd": 95, "base_spin": 10200.0, "launch_ratio": 0.56 },
	{ "id": "LW", "name": "Lob Wedge", "loft": 60.0, "smash": 1.04, "std_speed": 63.0, "carry_yd": 79, "base_spin": 10800.0, "launch_ratio": 0.55 },
	{ "id": "PT", "name": "Putter", "loft": 3.5, "smash": 1.42, "std_speed": 10.0, "carry_yd": 20, "base_spin": 180.0, "launch_ratio": 0.35 },
]


static func get_club_by_id(club_id: String) -> Dictionary:
	var norm := normalize_club_id(club_id)
	for c in CLUBS:
		if c["id"] == norm:
			return c
	return CLUBS[6] # 7 Iron fallback


static func get_club_index(club_id: String) -> int:
	var norm := normalize_club_id(club_id)
	for i in range(CLUBS.size()):
		if CLUBS[i]["id"] == norm:
			return i
	return 6


static func normalize_club_id(raw: String) -> String:
	var s := raw.strip_edges().to_upper().replace(" ", "").replace("-", "").replace("_", "")
	match s:
		"DR", "DRIVER", "1W", "1WOOD", "D":
			return "DR"
		"3W", "3WOOD":
			return "3W"
		"5W", "5WOOD":
			return "5W"
		"4H", "3H", "HYBRID", "4HYBRID":
			return "4H"
		"5I", "5IRON", "4I", "4IRON":
			return "5I"
		"6I", "6IRON":
			return "6I"
		"7I", "7IRON":
			return "7I"
		"8I", "8IRON":
			return "8I"
		"9I", "9IRON":
			return "9I"
		"PW", "PITCHINGWEDGE", "P":
			return "PW"
		"GW", "AW", "GAPWEDGE", "APPROACHWEDGE":
			return "GW"
		"SW", "SANDWEDGE":
			return "SW"
		"LW", "LOBWEDGE":
			return "LW"
		"PT", "PUTTER", "PUTT":
			return "PT"
		_:
			return "7I"


static func recommend_club_index(distance_to_pin_yd: float, lie_surface: int) -> int:
	if lie_surface == CourseDataScript.Surface.GREEN:
		return CLUBS.size() - 1 # Putter
	if lie_surface == CourseDataScript.Surface.BUNKER and distance_to_pin_yd < 45.0:
		return get_club_index("SW")
	if distance_to_pin_yd < 12.0 and lie_surface == CourseDataScript.Surface.FRINGE:
		return CLUBS.size() - 1

	# Pick shortest club whose carry >= distance_to_pin_yd (skipping putter)
	var best_idx := 0
	for i in range(CLUBS.size() - 2, -1, -1):
		var c: Dictionary = CLUBS[i]
		if float(c["carry_yd"]) >= distance_to_pin_yd * 0.94:
			best_idx = i
			break
	if lie_surface != CourseDataScript.Surface.TEE and best_idx == 0:
		best_idx = 1 # Use 3W off the deck instead of Driver
	return best_idx


static func compute_launch(packet: Dictionary, selected_club_id: String, lie_surface: int, stimpmeter: float = 10.5) -> Dictionary:
	# 1. GSPro Open Connect v1 format: { "BallData": { ... }, "ClubData": { ... } }
	if packet.has("BallData") and typeof(packet["BallData"]) == TYPE_DICTIONARY:
		return _from_gspro_packet(packet, selected_club_id, lie_surface)

	# 2. Direct ball flight format: { "ball_speed_mph": ..., "launch_angle_deg": ... }
	if packet.has("ball_speed_mph") or packet.has("ball_speed_mps"):
		return _from_ball_packet(packet, selected_club_id, lie_surface)

	# 3. Raw OptiShot club telemetry (or manual test swing)
	return _from_optishot_club_packet(packet, selected_club_id, lie_surface, stimpmeter)


static func _from_gspro_packet(packet: Dictionary, selected_club_id: String, lie_surface: int) -> Dictionary:
	var bd: Dictionary = packet.get("BallData", {})
	var cd: Dictionary = packet.get("ClubData", {})
	var club_id := selected_club_id
	if packet.has("Club"):
		club_id = normalize_club_id(str(packet["Club"]))

	var ball_speed_mph := float(bd.get("Speed", 100.0))
	var vla_deg := float(bd.get("VLA", 12.0))
	var hla_deg := float(bd.get("HLA", 0.0))
	var total_spin := float(bd.get("TotalSpin", 3000.0))
	var spin_axis := float(bd.get("SpinAxis", 0.0))
	var backspin := float(bd.get("BackSpin", total_spin * cos(deg_to_rad(spin_axis))))
	var sidespin := float(bd.get("SideSpin", total_spin * sin(deg_to_rad(spin_axis))))

	var is_putt := (club_id == "PT") or (lie_surface == CourseDataScript.Surface.GREEN and vla_deg < 6.0 and ball_speed_mph < 35.0)
	if is_putt:
		vla_deg = 0.0
		backspin = 120.0
		sidespin = 0.0

	return {
		"source_type": "gspro",
		"club_id": club_id,
		"club_name": get_club_by_id(club_id)["name"],
		"is_putt": is_putt,
		"club_speed_mph": float(cd.get("Speed", ball_speed_mph / 1.35)),
		"face_angle_deg": float(cd.get("FaceToTarget", hla_deg)),
		"swing_path_deg": float(cd.get("Path", 0.0)),
		"contact_offset_mm": 0.0,
		"ball_speed_mph": clampf(ball_speed_mph, 1.0, 215.0),
		"ball_speed_mps": clampf(ball_speed_mph, 1.0, 215.0) * MPH_TO_MPS,
		"launch_angle_deg": clampf(vla_deg, 0.0, 62.0),
		"launch_direction_deg": clampf(hla_deg, -45.0, 45.0),
		"backspin_rpm": clampf(backspin, 0.0, 14000.0),
		"sidespin_rpm": clampf(sidespin, -6500.0, 6500.0),
	}


static func _from_ball_packet(packet: Dictionary, selected_club_id: String, lie_surface: int) -> Dictionary:
	var club_id := normalize_club_id(str(packet.get("club", selected_club_id)))
	var ball_speed_mph: float
	if packet.has("ball_speed_mph"):
		ball_speed_mph = float(packet["ball_speed_mph"])
	else:
		ball_speed_mph = float(packet.get("ball_speed_mps", 45.0)) * MPS_TO_MPH

	var vla_deg := float(packet.get("launch_angle_deg", packet.get("vla_deg", 14.0)))
	var hla_deg := float(packet.get("launch_direction_deg", packet.get("launch_dir_deg", packet.get("hla_deg", 0.0))))
	var backspin := float(packet.get("backspin_rpm", 3500.0))
	var sidespin := float(packet.get("sidespin_rpm", 0.0))

	var is_putt := (club_id == "PT") or (lie_surface == CourseDataScript.Surface.GREEN and vla_deg < 5.0 and ball_speed_mph < 35.0)
	if is_putt:
		vla_deg = 0.0
		backspin = 120.0
		sidespin = 0.0
	elif bool(packet.get("apply_lie_penalty", true)):
		# Apply realistic course lie penalties when playing off rough or out of sand bunkers
		match lie_surface:
			CourseDataScript.Surface.ROUGH:
				ball_speed_mph *= 0.85
				backspin *= 0.72
				vla_deg += 1.8
			CourseDataScript.Surface.BUNKER:
				ball_speed_mph *= 0.68
				backspin *= 0.82
				vla_deg += 5.5
			CourseDataScript.Surface.FRINGE:
				ball_speed_mph *= 0.96
				backspin *= 0.95

	return {
		"source_type": str(packet.get("source", "ball")),
		"club_id": club_id,
		"club_name": get_club_by_id(club_id)["name"],
		"is_putt": is_putt,
		"club_speed_mph": float(packet.get("club_speed_mph", ball_speed_mph / 1.35)),
		"face_angle_deg": float(packet.get("face_angle_deg", hla_deg)),
		"face_label": str(packet.get("face_label", "")),
		"swing_path_deg": float(packet.get("swing_path_deg", packet.get("path_deg", 0.0))),
		"path_label": str(packet.get("path_label", "")),
		"contact_offset_mm": float(packet.get("contact_offset_mm", 0.0)),
		"contact_label": str(packet.get("contact_label", "")),
		"shot_shape": str(packet.get("shot_shape", "")),
		"ball_speed_mph": clampf(ball_speed_mph, 1.0, 215.0),
		"ball_speed_mps": clampf(ball_speed_mph, 1.0, 215.0) * MPH_TO_MPS,
		"launch_angle_deg": clampf(vla_deg, 0.0, 62.0),
		"launch_direction_deg": clampf(hla_deg, -45.0, 45.0),
		"backspin_rpm": clampf(backspin, 0.0, 14000.0),
		"sidespin_rpm": clampf(sidespin, -6500.0, 6500.0),
	}


static func _from_optishot_club_packet(packet: Dictionary, selected_club_id: String, lie_surface: int, stimpmeter: float) -> Dictionary:
	var club_id := normalize_club_id(str(packet.get("club", selected_club_id)))
	var club := get_club_by_id(club_id)

	var face_deg := clampf(float(packet.get("face_angle_deg", 0.0)), -28.0, 28.0)
	var path_deg := clampf(float(packet.get("swing_path_deg", 0.0)), -28.0, 28.0)
	var contact_mm := clampf(float(packet.get("contact_offset_mm", 0.0)), -35.0, 35.0)
	var tempo := clampf(float(packet.get("tempo", 1.0)), 0.5, 1.5)

	# Putting mode
	if club_id == "PT":
		var putt_mps: float
		if packet.has("putt_distance_ft"):
			var target_m := maxf(0.2, float(packet["putt_distance_ft"]) * 0.3048)
			var decel := 5.5 / maxf(5.0, stimpmeter)
			putt_mps = sqrt(2.0 * decel * target_m)
		elif packet.has("club_speed_mph"):
			var cs_mph := clampf(float(packet["club_speed_mph"]), 0.8, 32.0)
			putt_mps = cs_mph * float(club["smash"]) * MPH_TO_MPS
		else:
			var power := clampf(float(packet.get("power_pct", 50.0)) / 100.0, 0.05, 1.2)
			# Maps 0..100% power smoothly to ~1 ft .. 75 ft putt
			var target_m := pow(power, 1.65) * 23.0
			var decel := 5.5 / maxf(5.0, stimpmeter)
			putt_mps = sqrt(2.0 * decel * maxf(0.3, target_m))

		# Putter start line is ~85% face angle, 15% path
		var putt_hla := face_deg * 0.85 + path_deg * 0.15
		return {
			"source_type": "optishot_club",
			"club_id": club_id,
			"club_name": club["name"],
			"is_putt": true,
			"club_speed_mph": (putt_mps * MPS_TO_MPH) / float(club["smash"]),
			"face_angle_deg": face_deg,
			"swing_path_deg": path_deg,
			"contact_offset_mm": contact_mm,
			"ball_speed_mph": putt_mps * MPS_TO_MPH,
			"ball_speed_mps": putt_mps,
			"launch_angle_deg": 0.0,
			"launch_direction_deg": clampf(putt_hla, -35.0, 35.0),
			"backspin_rpm": 120.0,
			"sidespin_rpm": 0.0,
		}

	# Full / partial golf swing (D-Plane physics)
	var club_speed_mph: float
	if packet.has("club_speed_mph"):
		club_speed_mph = clampf(float(packet["club_speed_mph"]), 12.0, 145.0)
	else:
		var power_pct := clampf(float(packet.get("power_pct", 100.0)), 10.0, 125.0)
		club_speed_mph = float(club["std_speed"]) * (power_pct / 100.0)

	# Off-center strike penalty (heel = negative mm, toe = positive mm)
	var off_center_ratio := clampf(absf(contact_mm) / 30.0, 0.0, 1.0)
	var strike_efficiency := 1.0 - 0.19 * off_center_ratio * off_center_ratio

	# Lie penalties for rough / bunker
	var lie_speed_mult := 1.0
	var lie_spin_mult := 1.0
	var lie_loft_bonus := 0.0
	match lie_surface:
		CourseDataScript.Surface.ROUGH:
			lie_speed_mult = 0.85
			lie_spin_mult = 0.72
			lie_loft_bonus = 2.0
		CourseDataScript.Surface.BUNKER:
			lie_speed_mult = 0.68
			lie_spin_mult = 0.82
			lie_loft_bonus = 6.0
		CourseDataScript.Surface.FRINGE:
			lie_speed_mult = 0.96
			lie_spin_mult = 0.95

	var smash := float(club["smash"]) * strike_efficiency * lie_speed_mult
	var ball_speed_mph := clampf(club_speed_mph * smash, 8.0, 210.0)

	# Dynamic loft and vertical launch angle
	var static_loft := float(club["loft"])
	var dynamic_loft := static_loft + lie_loft_bonus + clampf((tempo - 1.0) * 2.5, -2.0, 2.0)
	var launch_angle_deg := clampf(dynamic_loft * float(club["launch_ratio"]), 4.0, 52.0)

	# Horizontal Launch Angle (D-Plane: ~82% face on driver, ~74% face on irons/wedges)
	var face_weight := 0.84 if club_id == "DR" else (0.79 if club_id in ["3W", "5W", "4H"] else 0.74)
	var hla_deg := face_deg * face_weight + path_deg * (1.0 - face_weight)

	# Face-to-path differential drives spin axis tilt (positive = slice/fade right, negative = hook/draw left)
	var face_to_path := face_deg - path_deg
	var speed_ratio := club_speed_mph / maxf(1.0, float(club["std_speed"]))
	var base_backspin := float(club["base_spin"]) * clampf(speed_ratio, 0.45, 1.35) * lie_spin_mult

	# Gear effect on woods (toe hit adds draw spin, heel hit adds fade spin)
	var gear_sidespin := 0.0
	if club_id in ["DR", "3W", "5W"]:
		gear_sidespin = -contact_mm * 32.0

	# Sidespin from face-to-path (stronger curve effect on lower-lofted clubs)
	var curve_gain := 265.0 if club_id == "DR" else (235.0 if static_loft < 24.0 else 190.0)
	var sidespin := clampf(face_to_path * curve_gain * clampf(speed_ratio, 0.5, 1.35) + gear_sidespin, -5500.0, 5500.0)

	return {
		"source_type": "optishot_club",
		"club_id": club_id,
		"club_name": club["name"],
		"is_putt": false,
		"club_speed_mph": club_speed_mph,
		"face_angle_deg": face_deg,
		"swing_path_deg": path_deg,
		"contact_offset_mm": contact_mm,
		"ball_speed_mph": ball_speed_mph,
		"ball_speed_mps": ball_speed_mph * MPH_TO_MPS,
		"launch_angle_deg": launch_angle_deg,
		"launch_direction_deg": clampf(hla_deg, -40.0, 40.0),
		"backspin_rpm": clampf(base_backspin, 400.0, 13000.0),
		"sidespin_rpm": sidespin,
	}
