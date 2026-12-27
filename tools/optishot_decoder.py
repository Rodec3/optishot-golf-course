#!/usr/bin/env python3
"""
OptiShot 2 Live Swing Decoder & Godot 4 Golf Course Bridge (VID=0x0547, PID=0x3294)

Decodes the 60-byte HID input reports from the OptiShot 2 infrared swing pad into:
  - Clubhead Speed (MPH)
  - Face Angle (deg Open / Closed / Square)
  - Swing Path (deg In-to-Out / Out-to-In + label)
  - Impact Location (Center / Toe / Heel)
  - Calibrated 3D Ball Flight (Ball Speed, Launch, Spin, Carry, Total, Offline, Apex, Shape)

Two-way Godot 4 Golf Simulator integration (enabled by default on UDP 127.0.0.1:9210):
  - Streams every decoded SwingResult directly into the running Godot 4 golf game
  - Auto-syncs the active club from Godot's HUD bag (unless --lock-club is passed)
  - Syncs the physical OptiShot 2 pad LED: RED while ball is in flight, GREEN when ready
"""

import argparse
import json
import math
import socket
import sys
import time
from dataclasses import asdict, dataclass
from pathlib import Path
from typing import Optional

VID = 0x0547
PID = 0x3294

CMD_SENSORS_ON = 0x50
CMD_LED_RED = 0x51
CMD_LED_GREEN = 0x52
CMD_SHUTDOWN = 0x80

SENSOR_SPACING_MM = 185.0  # Distance between back and front IR rows (mm)
LED_SPACING_MM = 15.0      # Spacing between adjacent IR sensors in a row (mm)
TICK_US = 18.0             # Hardware timer resolution (microseconds per tick)
MS_TO_MPH = 2.23694

# Full 14-club bag matching Godot ShotModel & launch monitor averages
CLUBS = {
    "DR": {"name": "Driver",      "launch": 12.0, "smash": 1.48, "ref_spd": 95.0, "base_spin": 2600,  "roll": 0.09},
    "3W": {"name": "3 Wood",      "launch": 11.5, "smash": 1.44, "ref_spd": 92.0, "base_spin": 3600,  "roll": 0.07},
    "5W": {"name": "5 Wood",      "launch": 13.0, "smash": 1.41, "ref_spd": 89.0, "base_spin": 4300,  "roll": 0.06},
    "4H": {"name": "4 Hybrid",    "launch": 14.5, "smash": 1.39, "ref_spd": 86.0, "base_spin": 4700,  "roll": 0.05},
    "5I": {"name": "5 Iron",      "launch": 14.5, "smash": 1.37, "ref_spd": 84.0, "base_spin": 5200,  "roll": 0.05},
    "6I": {"name": "6 Iron",      "launch": 16.5, "smash": 1.35, "ref_spd": 82.0, "base_spin": 6000,  "roll": 0.04},
    "7I": {"name": "7 Iron",      "launch": 18.5, "smash": 1.33, "ref_spd": 80.0, "base_spin": 6800,  "roll": 0.035},
    "8I": {"name": "8 Iron",      "launch": 20.5, "smash": 1.30, "ref_spd": 78.0, "base_spin": 7600,  "roll": 0.03},
    "9I": {"name": "9 Iron",      "launch": 23.0, "smash": 1.26, "ref_spd": 75.0, "base_spin": 8300,  "roll": 0.02},
    "PW": {"name": "Pitching W",  "launch": 26.0, "smash": 1.22, "ref_spd": 72.0, "base_spin": 9000,  "roll": 0.015},
    "GW": {"name": "Gap Wedge",   "launch": 28.5, "smash": 1.18, "ref_spd": 69.0, "base_spin": 9400,  "roll": 0.012},
    "SW": {"name": "Sand Wedge",  "launch": 31.0, "smash": 1.13, "ref_spd": 66.0, "base_spin": 9800,  "roll": 0.01},
    "LW": {"name": "Lob Wedge",   "launch": 33.5, "smash": 1.07, "ref_spd": 63.0, "base_spin": 10400, "roll": 0.008},
    "PT": {"name": "Putter",      "launch": 2.0,  "smash": 1.45, "ref_spd": 10.0, "base_spin": 250,   "roll": 0.0},
}


@dataclass
class SwingResult:
    club: str
    club_speed_mph: float
    face_angle_deg: float       # + = open, - = closed
    face_label: str
    path_deg: float             # + = inside-out, - = outside-in
    path_label: str
    contact_label: str
    smash_factor: float
    ball_speed_mph: float
    launch_angle_deg: float
    launch_dir_deg: float       # + = right, - = left
    backspin_rpm: float
    sidespin_rpm: float         # + = curves right, - = curves left
    carry_yards: float
    total_yards: float
    offline_yards: float        # + = right, - = left
    apex_feet: float
    shot_shape: str
    ball_filtered: bool


class GodotGolfClient:
    """Lightweight UDP JSON client for two-way communication with Godot OptiShotBridge."""

    def __init__(self, host: str = "127.0.0.1", port: int = 9210, timeout_s: float = 0.08) -> None:
        self.addr = (host, port)
        self.timeout_s = timeout_s
        self.sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        self.sock.settimeout(timeout_s)
        self.connected = False

    def close(self) -> None:
        try:
            self.sock.close()
        except Exception:
            pass

    def _exchange(self, payload: dict) -> Optional[dict]:
        try:
            data = json.dumps(payload).encode("utf-8")
            self.sock.sendto(data, self.addr)
            resp_bytes, _ = self.sock.recvfrom(4096)
            parsed = json.loads(resp_bytes.decode("utf-8", errors="replace"))
            if isinstance(parsed, dict):
                self.connected = True
                return parsed
        except (socket.timeout, OSError, json.JSONDecodeError):
            self.connected = False
        return None

    def poll_state(self) -> Optional[dict]:
        resp = self._exchange({"type": "ping"})
        if resp and isinstance(resp.get("state"), dict):
            return resp["state"]
        return None

    def send_shot(self, result: SwingResult, shot_num: int) -> Optional[dict]:
        payload = {
            "source": "optishot_decoder",
            "shot": shot_num,
            "ts": time.time(),
            **asdict(result),
        }
        return self._exchange(payload)


def _active_bits(mask: int) -> list[int]:
    return [j for j in range(8) if (mask >> j) & 1]


def _classify_shape(launch_dir: float, sidespin: float, lefty: bool) -> str:
    # Normalize to golfer's perspective: +fade/slice, -draw/hook
    fade_spin = -sidespin if lefty else sidespin
    push_dir = -launch_dir if lefty else launch_dir

    if abs(fade_spin) < 350:
        if push_dir > 2.5:
            return "Push"
        if push_dir < -2.5:
            return "Pull"
        return "Straight"
    if fade_spin >= 1200:
        return "Slice" if push_dir >= -1.0 else "Pull Slice"
    if fade_spin >= 350:
        return "Fade" if push_dir >= -1.0 else "Pull Fade"
    if fade_spin <= -1200:
        return "Hook" if push_dir <= 1.0 else "Push Hook"
    return "Draw" if push_dir <= 1.0 else "Push Draw"


def simulate_ball_flight(
    club_key: str,
    club_speed_mph: float,
    face_right_deg: float,
    path_right_deg: float,
    contact_penalty: float,
    lefty: bool = False,
) -> dict:
    """Calibrated 3D aerodynamic golf ball trajectory (gravity + drag + 3D Magnus lift)."""
    spec = CLUBS[club_key]
    smash = spec["smash"] * contact_penalty
    ball_speed_mph = club_speed_mph * smash

    if club_key == "PT":
        # Putting roll estimate on Stimp ~10 green (typical putt club speed 3-15 mph)
        roll_ft = max(0.5, (ball_speed_mph ** 1.65) * 0.40)
        offline_ft = roll_ft * math.tan(math.radians(face_right_deg))
        return {
            "smash_factor": round(smash, 2),
            "ball_speed_mph": round(ball_speed_mph, 1),
            "launch_angle_deg": 1.0,
            "launch_dir_deg": round(face_right_deg, 1),
            "backspin_rpm": 200.0,
            "sidespin_rpm": 0.0,
            "carry_yards": round(roll_ft / 3.0, 1),
            "total_yards": round(roll_ft / 3.0, 1),
            "offline_yards": round(offline_ft / 3.0, 1),
            "apex_feet": 0.0,
            "shot_shape": "Putt",
        }

    # D-Plane launch mechanics (world frame: +x forward, +y up, +z right)
    launch_angle_deg = spec["launch"]
    launch_dir_deg = 0.75 * face_right_deg + 0.25 * path_right_deg
    face_to_path = face_right_deg - path_right_deg

    speed_ratio = max(0.25, min(1.35, club_speed_mph / spec["ref_spd"]))
    backspin_rpm = spec["base_spin"] * speed_ratio
    sidespin_rpm = face_to_path * 220.0 * speed_ratio

    v0 = ball_speed_mph / MS_TO_MPH
    el = math.radians(launch_angle_deg)
    az = math.radians(launch_dir_deg)
    vx = v0 * math.cos(el) * math.cos(az)
    vy = v0 * math.sin(el)
    vz = v0 * math.cos(el) * math.sin(az)

    # Angular velocity vector in right-handed (x=forward, y=up, z=right):
    # Backspin -> omega along +z gives (omega x v) along +y (upward lift)
    # Positive sidespin (fade/slice curving +z right) -> omega along -y gives (omega x v) along +z
    wx = 0.0
    wy = -sidespin_rpm * 2.0 * math.pi / 60.0
    wz = backspin_rpm * 2.0 * math.pi / 60.0

    mass = 0.04593
    radius = 0.02135
    area = math.pi * radius * radius
    rho = 1.225
    g = 9.81

    x = y = z = 0.0
    max_y = 0.0
    dt = 0.01

    for _ in range(1500):
        speed = math.sqrt(vx * vx + vy * vy + vz * vz)
        if speed < 0.2:
            break

        w_mag = math.sqrt(wx * wx + wy * wy + wz * wz)
        spin_ratio = (w_mag * radius) / speed

        # Dimpled golf ball drag & lift coefficients (calibrated to TrackMan averages)
        cd = 0.195 + 0.34 * min(spin_ratio, 0.55)
        cl = min(0.30, 0.09 + 0.90 * spin_ratio)

        # Drag acceleration opposite velocity
        q = 0.5 * rho * area * speed / mass
        ax = -q * cd * vx
        ay = -q * cd * vy - g
        az_acc = -q * cd * vz

        # True 3D Magnus acceleration along (omega x v)
        cx = wy * vz - wz * vy
        cy = wz * vx - wx * vz
        cz = wx * vy - wy * vx
        c_mag = math.sqrt(cx * cx + cy * cy + cz * cz)
        if c_mag > 1e-6:
            lift_acc = q * cl * speed
            ax += lift_acc * (cx / c_mag)
            ay += lift_acc * (cy / c_mag)
            az_acc += lift_acc * (cz / c_mag)

        vx += ax * dt
        vy += ay * dt
        vz += az_acc * dt
        x += vx * dt
        y += vy * dt
        z += vz * dt

        # Gradual aerodynamic spin decay
        decay = 1.0 - 0.04 * dt
        wx *= decay
        wy *= decay
        wz *= decay

        if y > max_y:
            max_y = y
        if y <= 0.0 and vy < 0.0:
            break

    carry_yards = max(0.0, x * 1.09361)
    offline_yards = z * 1.09361
    apex_feet = max_y * 3.28084
    total_yards = carry_yards * (1.0 + spec["roll"])

    return {
        "smash_factor": round(smash, 2),
        "ball_speed_mph": round(ball_speed_mph, 1),
        "launch_angle_deg": round(launch_angle_deg, 1),
        "launch_dir_deg": round(launch_dir_deg, 1),
        "backspin_rpm": round(backspin_rpm, 0),
        "sidespin_rpm": round(sidespin_rpm, 0),
        "carry_yards": round(carry_yards, 1),
        "total_yards": round(total_yards, 1),
        "offline_yards": round(offline_yards, 1),
        "apex_feet": round(apex_feet, 1),
        "shot_shape": _classify_shape(launch_dir_deg, sidespin_rpm, lefty),
    }


def decode_swing_packet(
    data: bytes,
    club: str = "7I",
    lefty: bool = False,
    using_ball: bool = True,
) -> Optional[SwingResult]:
    """Decode a 60-byte OptiShot 2 HID packet into a SwingResult (or None if not a full swing)."""
    if club not in CLUBS:
        club = "7I"
    if len(data) == 61 and data[0] == 0x00:
        data = data[1:]
    if len(data) < 60:
        return None

    has_back_origin = False
    has_front = False
    for i in range(0, 60, 5):
        if data[i + 2] == 0x81 and data[i] == 0 and data[i + 1] != 0:
            has_back_origin = True
        if data[i + 2] == 0x4A and data[i] != 0:
            has_front = True
    if not (has_back_origin and has_front):
        return None

    elapsed_ticks = 0
    first_front = True
    swing_speed_mph = 0.0
    potential_ball = False
    no_ball = False
    ball_filtered = False
    ball_skip_idx = 0

    min_front, max_front = 7, 0
    min_back, max_back = 7, 0

    for i in range(0, 60, 5):
        front_mask, back_mask, tag, dt_hi, dt_lo = data[i : i + 5]
        dt = (dt_hi << 8) | dt_lo

        if tag == 0x81:
            bits = _active_bits(back_mask if front_mask == 0 else front_mask)
            if bits:
                if front_mask == 0:
                    min_back = min(min_back, min(bits))
                    max_back = max(max_back, max(bits))
                else:
                    min_front = min(min_front, min(bits))
                    max_front = max(max_front, max(bits))
        elif tag == 0x52:
            elapsed_ticks += dt
            bits = _active_bits(back_mask)
            if bits:
                min_back = min(min_back, min(bits))
                max_back = max(max_back, max(bits))
        elif tag == 0x4A:
            elapsed_ticks += dt
            bits = _active_bits(front_mask)
            if bits:
                min_front = min(min_front, min(bits))
                max_front = max(max_front, max(bits))
            if first_front and elapsed_ticks > 0:
                first_front = False
                swing_speed_mph = (SENSOR_SPACING_MM / (elapsed_ticks * TICK_US)) * (1000.0 * MS_TO_MPH)
            elif using_ball and not no_ball:
                if potential_ball:
                    if dt < 0x20 and i >= 5:
                        prev_dt = (data[i - 2] << 8) | data[i - 1]
                        adj_ticks = max(1, elapsed_ticks - prev_dt)
                        swing_speed_mph = (SENSOR_SPACING_MM / (adj_ticks * TICK_US)) * (1000.0 * MS_TO_MPH)
                        ball_skip_idx = i - 5
                        ball_filtered = True
                    else:
                        no_ball = True
                if dt > 0x25:
                    potential_ball = True

    if elapsed_ticks <= 0 or swing_speed_mph <= 0:
        return None

    # Face angle estimation from sensor arrival timing across each row
    speed_per_tick = SENSOR_SPACING_MM / float(elapsed_ticks)
    back_angles: list[float] = []
    front_angles: list[float] = []
    in_front = False
    prev_min = prev_max = 0

    for i in range(0, 60, 5):
        front_mask, back_mask, tag, dt_hi, dt_lo = data[i : i + 5]
        mask = back_mask if front_mask == 0 else front_mask
        if mask == 0:
            continue
        bits = _active_bits(mask)
        cur_min, cur_max = min(bits), max(bits)

        if i == 0:
            prev_min, prev_max = cur_min, cur_max
            continue
        if i < ball_skip_idx:
            continue

        if front_mask != 0 and not in_front:
            prev_min, prev_max = cur_min, cur_max
            in_front = True
            continue

        dt = (dt_hi << 8) | dt_lo
        x_travel = speed_per_tick * dt
        y_min = (prev_min - cur_min) * LED_SPACING_MM
        y_max = (prev_max - cur_max) * LED_SPACING_MM

        ang_min = math.degrees(math.atan(x_travel / y_min)) if y_min != 0 else None
        ang_max = math.degrees(math.atan(x_travel / y_max)) if y_max != 0 else None

        if ang_min is not None and ang_max is not None:
            chosen = 0.5 * (ang_min + ang_max)
        elif ang_min is not None:
            chosen = ang_min
        elif ang_max is not None:
            chosen = ang_max
        else:
            chosen = None

        if chosen is not None:
            (front_angles if in_front else back_angles).append(chosen)

        prev_min, prev_max = cur_min, cur_max

    if front_angles and back_angles:
        raw_face = ((sum(front_angles) / len(front_angles)) + 2.0 * (sum(back_angles) / len(back_angles))) / 3.0
    elif back_angles:
        raw_face = sum(back_angles) / len(back_angles)
    elif front_angles:
        raw_face = sum(front_angles) / len(front_angles)
    else:
        raw_face = 0.0

    raw_face = max(-25.0, min(25.0, raw_face))
    face_open_deg = raw_face if lefty else -raw_face
    if abs(face_open_deg) < 0.5:
        face_label = "Square"
    elif face_open_deg > 0:
        face_label = f"{abs(face_open_deg):.1f}° Open"
    else:
        face_label = f"{abs(face_open_deg):.1f}° Closed"

    # Swing path
    back_center = 0.5 * (min_back + max_back)
    front_center = 0.5 * (min_front + max_front)
    raw_path_deg = math.degrees(math.atan(((front_center - back_center) * LED_SPACING_MM) / SENSOR_SPACING_MM))
    path_in_out_deg = -raw_path_deg if lefty else raw_path_deg

    path_idx = (max_front - max_back) + (min_front - min_back)
    signed_idx = -path_idx if lefty else path_idx
    if abs(signed_idx) > 3:
        path_label = "Very Inside/Out" if signed_idx > 0 else "Very Outside/In"
    elif abs(signed_idx) > 1:
        path_label = "Inside/Out" if signed_idx > 0 else "Outside/In"
    else:
        path_label = "On Plane"

    # Impact location (back row, closest to ball impact)
    if lefty:
        if min_back == 7:
            contact_label, penalty = "Missed", 0.50
        elif min_back >= 5:
            contact_label, penalty = "Extreme Toe", 0.94
        elif min_back == 4:
            contact_label, penalty = "Toe", 0.98
        elif max_back <= 2:
            contact_label, penalty = "Far Heel", 0.94
        elif max_back == 3:
            contact_label, penalty = "Heel", 0.98
        else:
            contact_label, penalty = "Center", 1.00
    else:
        if max_back == 0:
            contact_label, penalty = "Missed", 0.50
        elif max_back <= 2:
            contact_label, penalty = "Extreme Toe", 0.94
        elif max_back == 3:
            contact_label, penalty = "Toe", 0.98
        elif min_back >= 5:
            contact_label, penalty = "Far Heel", 0.94
        elif min_back == 4:
            contact_label, penalty = "Heel", 0.98
        else:
            contact_label, penalty = "Center", 1.00

    flight = simulate_ball_flight(
        club_key=club,
        club_speed_mph=swing_speed_mph,
        face_right_deg=-face_open_deg if lefty else face_open_deg,
        path_right_deg=-path_in_out_deg if lefty else path_in_out_deg,
        contact_penalty=penalty,
        lefty=lefty,
    )

    return SwingResult(
        club=club,
        club_speed_mph=round(swing_speed_mph, 1),
        face_angle_deg=round(face_open_deg, 1),
        face_label=face_label,
        path_deg=round(path_in_out_deg, 1),
        path_label=path_label,
        contact_label=contact_label,
        ball_filtered=ball_filtered,
        **flight,
    )


def print_swing_result(shot_num: int, result: SwingResult, sent_to_godot: bool) -> None:
    side_str = (
        f"{abs(result.offline_yards):.1f} yd R"
        if result.offline_yards > 0.3
        else (f"{abs(result.offline_yards):.1f} yd L" if result.offline_yards < -0.3 else "Center")
    )
    bridge_tag = " -> Sent to Godot" if sent_to_godot else ""
    print(
        f"Shot #{shot_num:02d} [{result.club}] -> {result.shot_shape}{bridge_tag}\n"
        f"  Club Speed : {result.club_speed_mph:5.1f} mph | Ball Speed: {result.ball_speed_mph:5.1f} mph (Smash {result.smash_factor:.2f})\n"
        f"  Face Angle : {result.face_label:13s} | Path: {result.path_deg:+5.1f}° ({result.path_label})\n"
        f"  Contact    : {result.contact_label:13s} | Launch: {result.launch_angle_deg:.1f}° | Spin: {result.backspin_rpm:.0f} rpm (Side {result.sidespin_rpm:+.0f})\n"
        f"  Carry      : {result.carry_yards:5.1f} yds   | Total: {result.total_yards:5.1f} yds | Offline: {side_str} | Apex: {result.apex_feet:.0f} ft\n"
    )


def run_demo_shot(club: str, lefty: bool, godot_host: str, godot_port: int, lock_club: bool) -> None:
    """Send a synthetic SwingResult through the exact Godot bridge without needing USB hardware."""
    client = GodotGolfClient(godot_host, godot_port, timeout_s=0.5)
    try:
        state = client.poll_state()
        active_club = club
        if state:
            print(f"[Godot Sync] Connected to {state.get('course', 'Godot')} | Hole {state.get('hole')} | "
                  f"{state.get('distance_to_pin_yd')} yds | Lie: {state.get('lie')} | Club: {state.get('selected_club')}")
            if not lock_club and state.get("selected_club") in CLUBS:
                active_club = state["selected_club"]
        else:
            print(f"[Godot Sync] No reply on UDP {godot_host}:{godot_port} — sending anyway...")

        spec = CLUBS[active_club]
        spd = 5.5 if active_club == "PT" else spec["ref_spd"]
        face_open = 1.2
        path_io = -0.8
        flight = simulate_ball_flight(
            club_key=active_club,
            club_speed_mph=spd,
            face_right_deg=-face_open if lefty else face_open,
            path_right_deg=-path_io if lefty else path_io,
            contact_penalty=1.0,
            lefty=lefty,
        )
        result = SwingResult(
            club=active_club,
            club_speed_mph=round(spd, 1),
            face_angle_deg=face_open,
            face_label=f"{abs(face_open):.1f}° Open",
            path_deg=path_io,
            path_label="On Plane",
            contact_label="Center",
            ball_filtered=True,
            **flight,
        )
        resp = client.send_shot(result, 1)
        print_swing_result(1, result, resp is not None)
        if resp:
            print("[Godot Ack]", json.dumps(resp))
    finally:
        client.close()


def run_live(
    club: str,
    lefty: bool,
    using_ball: bool,
    enable_godot: bool = True,
    godot_host: str = "127.0.0.1",
    godot_port: int = 9210,
    lock_club: bool = False,
) -> None:
    import hid

    matches = hid.enumerate(VID, PID)
    if not matches:
        print("OptiShot 2 (0x0547:0x3294) not found. Plug it in and try again.")
        sys.exit(1)

    dev = hid.device()
    dev.open_path(matches[0]["path"])
    dev.set_nonblocking(False)

    def send(cmd: int) -> None:
        dev.write([0x00, cmd])

    client = GodotGolfClient(godot_host, godot_port) if enable_godot else None
    active_club = club
    godot_ready = True
    led_is_green = True
    last_poll_ts = 0.0
    was_connected = False

    log_path = Path.home() / "optishot" / "decoded_swings.jsonl"
    log_path.parent.mkdir(parents=True, exist_ok=True)

    try:
        send(CMD_SENSORS_ON)
        time.sleep(0.05)
        send(CMD_LED_GREEN)
        time.sleep(0.05)
        send(CMD_LED_RED)
        time.sleep(0.05)
        send(CMD_LED_GREEN)

        godot_msg = f"UDP {godot_host}:{godot_port} ({'club locked' if lock_club else 'auto-club + LED sync'})" if enable_godot else "OFF"
        print(f"OptiShot 2 ARMED (LED Green) | Club: {active_club} ({CLUBS[active_club]['name']}) | "
              f"Hand: {'LH' if lefty else 'RH'} | Ball filter: {'ON' if using_ball else 'OFF'}")
        print(f"Godot Bridge : {godot_msg}")
        print("Take full swings (back row -> front row). Press Ctrl+C to quit.\n")

        prev_data: Optional[bytes] = None
        shot_num = 0

        with open(log_path, "a", encoding="utf-8") as log_fp:
            while True:
                # Periodically sync club & ready LED state with Godot (~3 Hz)
                now = time.monotonic()
                if client is not None and (now - last_poll_ts) >= 0.35:
                    last_poll_ts = now
                    state = client.poll_state()
                    if state is not None:
                        if not was_connected:
                            was_connected = True
                            print(f"[Godot Sync] Connected to {state.get('course', 'Godot')} "
                                  f"(Mode: {state.get('mode', 'stroke_play')}, Hole {state.get('hole', 1)})")
                        if not lock_club:
                            godot_club = str(state.get("selected_club", active_club)).upper()
                            if godot_club in CLUBS and godot_club != active_club:
                                active_club = godot_club
                                print(f"[Godot Sync] Club -> {active_club} ({CLUBS[active_club]['name']}) | "
                                      f"Lie: {state.get('lie', '?')} | {state.get('distance_to_pin_yd', '?')} yds")
                        godot_ready = bool(state.get("ready", True))
                    else:
                        if was_connected:
                            was_connected = False
                            print("[Godot Sync] Waiting for Godot game...")
                        godot_ready = True

                    # Sync physical OptiShot 2 LED with Godot ready state
                    if godot_ready and not led_is_green:
                        # Flush stale packets before re-arming green LED
                        for _ in range(8):
                            flushed = dev.read(61, timeout_ms=20)
                            if not flushed:
                                break
                            fdata = bytes(flushed)
                            if len(fdata) == 61 and fdata[0] == 0x00:
                                fdata = fdata[1:]
                            prev_data = fdata
                        send(CMD_LED_GREEN)
                        led_is_green = True
                    elif (not godot_ready) and led_is_green:
                        send(CMD_LED_RED)
                        led_is_green = False

                raw = dev.read(61, timeout_ms=100)
                if not raw:
                    continue
                data = bytes(raw)
                if len(data) == 61 and data[0] == 0x00:
                    data = data[1:]
                if data == prev_data or not any(data):
                    continue
                prev_data = data

                # Ignore mat bumps while ball is still in play in Godot
                if not godot_ready:
                    continue

                result = decode_swing_packet(data, club=active_club, lefty=lefty, using_ball=using_ball)
                if result is None:
                    continue

                shot_num += 1
                ack = client.send_shot(result, shot_num) if client is not None else None
                print_swing_result(shot_num, result, ack is not None)

                log_fp.write(json.dumps({"shot": shot_num, "ts": time.time(), **asdict(result)}) + "\n")
                log_fp.flush()

                send(CMD_LED_RED)
                led_is_green = False
                time.sleep(1.2)
                for _ in range(10):
                    flushed = dev.read(61, timeout_ms=30)
                    if not flushed:
                        break
                    fdata = bytes(flushed)
                    if len(fdata) == 61 and fdata[0] == 0x00:
                        fdata = fdata[1:]
                    if fdata == prev_data:
                        break
                    prev_data = fdata

                # Only re-arm green immediately if Godot isn't connected; otherwise let poll_state re-arm when ball stops
                if client is None or not client.connected:
                    send(CMD_LED_GREEN)
                    led_is_green = True
    except KeyboardInterrupt:
        print("\nShutting down OptiShot 2...")
    finally:
        if client is not None:
            client.close()
        try:
            send(CMD_SHUTDOWN)
        except Exception:
            pass
        dev.close()


def main() -> None:
    p = argparse.ArgumentParser(description="OptiShot 2 live swing decoder + Godot 4 golf course bridge")
    p.add_argument("--club", choices=list(CLUBS.keys()), default="7I", help="Initial/fallback club (default: 7I)")
    p.add_argument("--lefty", action="store_true", help="Left-handed golfer mode")
    p.add_argument("--no-ball", action="store_true", help="Disable ball-ahead-of-club filter (for air swings)")
    p.add_argument("--godot-host", default="127.0.0.1", help="Godot OptiShotBridge host (default: 127.0.0.1)")
    p.add_argument("--godot-port", type=int, default=9210, help="Godot OptiShotBridge UDP port (default: 9210)")
    p.add_argument("--no-godot", action="store_true", help="Run standalone without sending shots to Godot")
    p.add_argument("--lock-club", action="store_true", help="Keep --club fixed instead of auto-syncing from Godot")
    p.add_argument("--demo-shot", action="store_true", help="Send one synthetic SwingResult to Godot and exit")
    args = p.parse_args()

    if args.demo_shot:
        run_demo_shot(
            club=args.club,
            lefty=args.lefty,
            godot_host=args.godot_host,
            godot_port=args.godot_port,
            lock_club=args.lock_club,
        )
        return

    run_live(
        club=args.club,
        lefty=args.lefty,
        using_ball=not args.no_ball,
        enable_godot=not args.no_godot,
        godot_host=args.godot_host,
        godot_port=args.godot_port,
        lock_club=args.lock_club,
    )


if __name__ == "__main__":
    main()
