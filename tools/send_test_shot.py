#!/usr/bin/env python3
"""
Zero-dependency CLI tool to send simulated OptiShot shots (or status pings)
to the Godot 4 golf course over UDP, TCP, or WebSocket.

Examples:
  # Raw OptiShot club metrics over UDP (default)
  python3 tools/send_test_shot.py --club DR --club-speed 102 --face 1.5 --path -1.0

  # Direct ball launch data over TCP
  python3 tools/send_test_shot.py --proto tcp --mode ball --ball-speed 148 --vla 12.5 --hla -1.2 --backspin 2500 --sidespin -400

  # GSPro Open Connect v1 packet over TCP
  python3 tools/send_test_shot.py --proto tcp --mode gspro --ball-speed 114 --vla 17.5 --hla 0.5 --backspin 6800 --sidespin 250

  # Putt 18 feet over WebSocket
  python3 tools/send_test_shot.py --proto ws --club PT --putt-ft 18 --face 0.5

  # Query current hole/lie state
  python3 tools/send_test_shot.py --ping
"""

import argparse
import base64
import hashlib
import json
import os
import socket
import struct
import sys


def send_udp(host: str, port: int, payload: dict) -> str:
    data = json.dumps(payload).encode("utf-8")
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
        sock.settimeout(2.0)
        sock.sendto(data, (host, port))
        try:
            resp, _ = sock.recvfrom(4096)
            return resp.decode("utf-8", errors="replace")
        except socket.timeout:
            return "(no UDP response — ensure the Godot game is running)"


def send_tcp(host: str, port: int, payload: dict) -> str:
    data = (json.dumps(payload) + "\n").encode("utf-8")
    with socket.create_connection((host, port), timeout=3.0) as sock:
        sock.settimeout(2.0)
        sock.sendall(data)
        try:
            resp = sock.recv(4096)
            return resp.decode("utf-8", errors="replace").strip()
        except socket.timeout:
            return "(sent, timed out waiting for TCP reply)"


def send_ws(host: str, port: int, payload: dict) -> str:
    """Minimal RFC 6455 client using Python stdlib only."""
    key = base64.b64encode(os.urandom(16)).decode("ascii")
    handshake = (
        f"GET / HTTP/1.1\r\n"
        f"Host: {host}:{port}\r\n"
        f"Upgrade: websocket\r\n"
        f"Connection: Upgrade\r\n"
        f"Sec-WebSocket-Key: {key}\r\n"
        f"Sec-WebSocket-Version: 13\r\n\r\n"
    ).encode("ascii")

    msg = json.dumps(payload).encode("utf-8")
    mask = os.urandom(4)
    masked = bytes(b ^ mask[i % 4] for i, b in enumerate(msg))

    header = bytearray([0x81])  # FIN + text frame
    n = len(msg)
    if n < 126:
        header.append(0x80 | n)
    elif n < 65536:
        header.append(0x80 | 126)
        header.extend(struct.pack("!H", n))
    else:
        header.append(0x80 | 127)
        header.extend(struct.pack("!Q", n))
    header.extend(mask)

    with socket.create_connection((host, port), timeout=3.0) as sock:
        sock.settimeout(2.0)
        sock.sendall(handshake)
        resp = sock.recv(1024)
        if b"101 " not in resp:
            raise RuntimeError(f"WebSocket handshake failed: {resp!r}")

        sock.sendall(bytes(header) + masked)
        try:
            frame = sock.recv(4096)
            if len(frame) >= 2:
                length = frame[1] & 0x7F
                offset = 2
                if length == 126:
                    length = struct.unpack("!H", frame[2:4])[0]
                    offset = 4
                elif length == 127:
                    length = struct.unpack("!Q", frame[2:10])[0]
                    offset = 10
                return frame[offset : offset + length].decode("utf-8", errors="replace")
        except socket.timeout:
            return "(sent over WebSocket, no reply)"
    return ""


def build_payload(args: argparse.Namespace) -> dict:
    if args.ping:
        return {"type": "ping"}

    if args.mode == "gspro":
        return {
            "DeviceID": "OptiShot-Custom",
            "Units": "Yards",
            "ShotNumber": 1,
            "APIversion": "1",
            "Club": args.club,
            "BallData": {
                "Speed": args.ball_speed,
                "VLA": args.vla,
                "HLA": args.hla,
                "BackSpin": args.backspin,
                "SideSpin": args.sidespin,
            },
            "ClubData": {
                "Speed": args.club_speed,
                "FaceToTarget": args.face,
                "Path": args.path,
            },
            "ShotDataOptions": {
                "ContainsBallData": True,
                "ContainsClubData": True,
                "IsHeartBeat": False,
            },
        }

    if args.mode == "ball":
        return {
            "club": args.club,
            "ball_speed_mph": args.ball_speed,
            "launch_angle_deg": args.vla,
            "launch_direction_deg": args.hla,
            "backspin_rpm": args.backspin,
            "sidespin_rpm": args.sidespin,
        }

    # Default: raw OptiShot club metrics
    pkt = {
        "club": args.club,
        "face_angle_deg": args.face,
        "swing_path_deg": args.path,
        "contact_offset_mm": args.contact,
        "tempo": args.tempo,
    }
    if args.putt_ft is not None:
        pkt["club"] = "PT"
        pkt["putt_distance_ft"] = args.putt_ft
    else:
        pkt["club_speed_mph"] = args.club_speed
    return pkt


def main() -> int:
    parser = argparse.ArgumentParser(description="Send a test golf shot to the Godot 4 OptiShot course.")
    parser.add_argument("--proto", choices=["udp", "tcp", "ws"], default="udp")
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=None, help="Defaults to 9210 for UDP/TCP or 9211 for WS")
    parser.add_argument("--mode", choices=["club", "ball", "gspro"], default="club")
    parser.add_argument("--ping", action="store_true", help="Query current hole/lie status without hitting a shot")

    parser.add_argument("--club", default="DR", help="Club ID (DR, 3W, 5W, 4H, 5I-9I, PW, GW, SW, LW, PT)")
    parser.add_argument("--club-speed", type=float, default=98.0, help="Clubhead speed in mph")
    parser.add_argument("--face", type=float, default=0.0, help="Face angle deg (+ open/right, - closed/left)")
    parser.add_argument("--path", type=float, default=0.0, help="Swing path deg (+ in-to-out, - out-to-in)")
    parser.add_argument("--contact", type=float, default=0.0, help="Impact offset mm (+ toe, - heel)")
    parser.add_argument("--tempo", type=float, default=1.0, help="Swing tempo ratio (1.0 = neutral)")
    parser.add_argument("--putt-ft", type=float, default=None, help="Shortcut for putting distance in feet")

    parser.add_argument("--ball-speed", type=float, default=145.0, help="Ball speed in mph (ball/gspro modes)")
    parser.add_argument("--vla", type=float, default=12.0, help="Vertical launch angle deg")
    parser.add_argument("--hla", type=float, default=0.0, help="Horizontal launch angle deg")
    parser.add_argument("--backspin", type=float, default=2600.0, help="Backspin RPM")
    parser.add_argument("--sidespin", type=float, default=0.0, help="Sidespin RPM (+ slice/fade, - hook/draw)")

    args = parser.parse_args()
    port = args.port if args.port is not None else (9211 if args.proto == "ws" else 9210)
    payload = build_payload(args)

    print(f"Sending ({args.proto.upper()} -> {args.host}:{port}):")
    print(json.dumps(payload, indent=2))

    if args.proto == "udp":
        reply = send_udp(args.host, port, payload)
    elif args.proto == "tcp":
        reply = send_tcp(args.host, port, payload)
    else:
        reply = send_ws(args.host, port, payload)

    print("Reply:", reply)
    return 0


if __name__ == "__main__":
    sys.exit(main())
