# OptiShot 2 Integration Guide

## Quick Start with `tools/optishot_decoder.py` (Live OptiShot 2 Hardware)

Your OptiShot 2 HID decoder is wired directly into the Godot 4 course at `tools/optishot_decoder.py` with **two-way live sync**:

1. Launch the Godot 4 golf course (`project.godot` -> **F5**).
2. Plug in your OptiShot 2 pad and run:
   ```bash
   python3 tools/optishot_decoder.py
   ```
   - **Auto Club Sync:** Switching clubs in Godot (or walking onto the green for Putter) automatically updates `optishot_decoder.py` across all 14 clubs (`DR`–`LW`, `PT`). Pass `--lock-club --club 7I` if you prefer to fix one club manually.
   - **Hardware LED Sync:** The physical OptiShot 2 LED turns **RED** while the ball is in flight in Godot and turns back to **GREEN** once Godot is ready for your next swing.
   - **Left-handed / Air Swings:** Supports `--lefty` and `--no-ball`.
   - **No-Hardware Test:** Verify the live connection to Godot without swinging on the mat:
     ```bash
     python3 tools/optishot_decoder.py --demo-shot
     ```

---

## Built-In Local Bridge Protocols

`scripts/network/optishot_bridge.gd` listens on localhost automatically as soon as the game starts:

| Protocol | Default Address | Best For |
|---|---|---|
| **UDP JSON** | `127.0.0.1:9210` | `tools/optishot_decoder.py` (lowest latency + two-way state sync) |
| **TCP JSON** | `127.0.0.1:9210` | Persistent connection, newline-delimited JSON or GSPro Open Connect JSON |
| **WebSocket** | `ws://127.0.0.1:9211` | Web dashboards, Node.js, Electron, or Python async bridges |

---

## Supported Shot JSON Formats

`ShotModel` (`scripts/physics/shot_model.gd`) automatically detects whichever of these three formats your OptiShot project sends:

### 1. Raw OptiShot Club Metrics (Recommended for OptiShot infrared mat)
Send the club metrics your OptiShot reads; the course's built-in D-Plane model converts them to ball speed, launch angle, launch direction, backspin, sidespin, gear effect, and rough/bunker lie penalties.

```json
{
  "club": "7I",
  "club_speed_mph": 82.5,
  "face_angle_deg": 1.2,
  "swing_path_deg": -1.5,
  "contact_offset_mm": 4.0,
  "tempo": 1.0
}
```

- `club`: Optional. One of `DR`, `3W`, `5W`, `4H`, `5I`, `6I`, `7I`, `8I`, `9I`, `PW`, `GW`, `SW`, `LW`, `PT` (if omitted, uses whichever club is currently selected in the HUD).
- `face_angle_deg`: `+` = open (right for RH golfer), `-` = closed (left).
- `swing_path_deg`: `+` = in-to-out, `-` = out-to-in.
- `contact_offset_mm`: `+` = toe hit, `-` = heel hit, `0` = center.
- Putting shortcut: you can send `{"club": "PT", "club_speed_mph": 6.5, "face_angle_deg": 0.4}` or `{"club": "PT", "putt_distance_ft": 18.0, "face_angle_deg": 0.4}`.

### 2. Direct Ball Flight Telemetry
If your OptiShot project already calculates launch monitor ball flight metrics:

```json
{
  "club": "DR",
  "ball_speed_mph": 146.0,
  "launch_angle_deg": 12.2,
  "launch_direction_deg": -0.8,
  "backspin_rpm": 2550,
  "sidespin_rpm": -350
}
```

### 3. GSPro Open Connect v1 Format
If your OptiShot bridge already speaks GSPro Open Connect JSON, point it at TCP `127.0.0.1:9210` (or edit `tcp_port` in `optishot_bridge.gd` to `921`):

```json
{
  "DeviceID": "OptiShot",
  "Units": "Yards",
  "APIversion": "1",
  "Club": "7I",
  "BallData": {
    "Speed": 114.0,
    "VLA": 17.5,
    "HLA": 0.5,
    "BackSpin": 6800,
    "SideSpin": 250
  },
  "ClubData": {
    "Speed": 83.0,
    "FaceToTarget": 1.0,
    "Path": 0.0
  },
  "ShotDataOptions": {
    "ContainsBallData": true,
    "ContainsClubData": true,
    "IsHeartBeat": false
  }
}
```

---

## Reading Current Course State (Optional)
Send `{"type": "ping"}` over UDP, TCP, or WebSocket to receive the current lie, hole, distance to pin, elevation, wind, and whether the game is ready for the next shot:

```json
{
  "status": "ok",
  "state": {
    "course": "Pinecrest Links",
    "hole": 1,
    "hole_name": "Pinecrest Opener",
    "par": 4,
    "stroke": 1,
    "lie": "Tee",
    "distance_to_pin_yd": 388.0,
    "elevation_delta_ft": -4.6,
    "wind_mph": 6.0,
    "selected_club": "DR",
    "ready": true
  }
}
```

## Quick Test from Terminal
While the Godot project is running, test sending a shot with the included script:

```bash
python3 tools/send_test_shot.py --club DR --club-speed 100 --face 1.0 --path -1.5
python3 tools/send_test_shot.py --proto ws --club 7I --club-speed 82 --face -0.5 --path 1.0
python3 tools/send_test_shot.py --ping
```
