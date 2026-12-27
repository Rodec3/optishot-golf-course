extends Node
class_name OptiShotBridge

## Multi-protocol local network listener for connecting an external OptiShot simulator project.
## Listens simultaneously on:
##   - UDP JSON port 9210 (lowest latency, fire-and-forget packets)
##   - TCP JSON port 9210 (newline-delimited JSON or GSPro Open Connect v1 JSON)
##   - WebSocket port 9211 (easy for Python, Node.js, C#, or web bridges)
##
## Regardless of protocol, valid shot JSON payloads emit `shot_packet_received(packet, source)`.

signal shot_packet_received(packet: Dictionary, source: String)
signal status_changed(status_text: String)

@export var udp_port: int = 9210
@export var tcp_port: int = 9210
@export var ws_port: int = 9211
@export var bind_address: String = "127.0.0.1"

var _udp_server: UDPServer = UDPServer.new()
var _tcp_server: TCPServer = TCPServer.new()
var _ws_tcp_server: TCPServer = TCPServer.new()

var _tcp_clients: Array = [] # Array of { "peer": StreamPeerTCP, "buffer": String }
var _ws_clients: Array = []  # Array of WebSocketPeer

var _udp_ok: bool = false
var _tcp_ok: bool = false
var _ws_ok: bool = false
var _last_packet_info: String = "Waiting for OptiShot..."

var game_state_snapshot: Dictionary = {
	"course": "Pinecrest Links",
	"hole": 1,
	"par": 4,
	"lie": "Tee",
	"distance_to_pin_yd": 388.0,
	"selected_club": "DR",
	"ready": true,
}


func _ready() -> void:
	start_servers()


func _exit_tree() -> void:
	stop_servers()


func start_servers() -> void:
	stop_servers()

	_udp_ok = (_udp_server.listen(udp_port, bind_address) == OK)
	_tcp_ok = (_tcp_server.listen(tcp_port, bind_address) == OK)
	_ws_ok = (_ws_tcp_server.listen(ws_port, bind_address) == OK)

	_emit_status()


func stop_servers() -> void:
	_udp_server.stop()
	_tcp_server.stop()
	_ws_tcp_server.stop()
	for c in _tcp_clients:
		var p: StreamPeerTCP = c["peer"]
		p.disconnect_from_host()
	_tcp_clients.clear()
	for ws in _ws_clients:
		ws.close()
	_ws_clients.clear()
	_udp_ok = false
	_tcp_ok = false
	_ws_ok = false


func get_status_summary() -> String:
	var parts: PackedStringArray = []
	if _udp_ok:
		parts.append("UDP:%d" % udp_port)
	if _tcp_ok:
		parts.append("TCP:%d" % tcp_port)
	if _ws_ok:
		parts.append("WS:%d" % ws_port)
	if parts.is_empty():
		return "Bridge Offline"
	return "Listening (%s) | %s" % [", ".join(parts), _last_packet_info]


func _process(_delta: float) -> void:
	_poll_udp()
	_poll_tcp()
	_poll_ws()


func _poll_udp() -> void:
	if not _udp_ok:
		return
	_udp_server.poll()
	while _udp_server.is_connection_available():
		var peer := _udp_server.take_connection()
		var pkt := peer.get_packet()
		if pkt.size() > 0:
			var text := pkt.get_string_from_utf8().strip_edges()
			var response := _handle_json_message(text, "UDP")
			if not response.is_empty():
				peer.put_packet(response.to_utf8_buffer())


func _poll_tcp() -> void:
	if not _tcp_ok:
		return
	while _tcp_server.is_connection_available():
		var peer := _tcp_server.take_connection()
		peer.set_no_delay(true)
		_tcp_clients.append({ "peer": peer, "buffer": "" })
		_last_packet_info = "TCP client connected"
		_emit_status()

	for i in range(_tcp_clients.size() - 1, -1, -1):
		var entry: Dictionary = _tcp_clients[i]
		var peer: StreamPeerTCP = entry["peer"]
		peer.poll()
		var st := peer.get_status()
		if st == StreamPeerTCP.STATUS_NONE or st == StreamPeerTCP.STATUS_ERROR:
			_tcp_clients.remove_at(i)
			continue
		if st != StreamPeerTCP.STATUS_CONNECTED:
			continue

		var avail := peer.get_available_bytes()
		if avail > 0:
			var chunk := peer.get_utf8_string(avail)
			entry["buffer"] = str(entry["buffer"]) + chunk
			_extract_tcp_json_messages(entry)


func _extract_tcp_json_messages(entry: Dictionary) -> void:
	var peer: StreamPeerTCP = entry["peer"]
	var buf: String = str(entry["buffer"])

	# Handle newline-delimited JSON first
	while buf.contains("\n"):
		var idx := buf.find("\n")
		var line := buf.substr(0, idx).strip_edges()
		buf = buf.substr(idx + 1)
		if not line.is_empty():
			var resp := _handle_json_message(line, "TCP")
			if not resp.is_empty():
				peer.put_data((resp + "\n").to_utf8_buffer())

	# Also support single-object JSON without trailing newline (e.g., GSPro Open Connect)
	var trimmed := buf.strip_edges()
	if trimmed.begins_with("{") and trimmed.ends_with("}"):
		var parsed = JSON.parse_string(trimmed)
		if typeof(parsed) == TYPE_DICTIONARY:
			buf = ""
			var resp := _handle_json_message(trimmed, "TCP")
			if not resp.is_empty():
				peer.put_data((resp + "\n").to_utf8_buffer())

	entry["buffer"] = buf


func _poll_ws() -> void:
	if not _ws_ok:
		return
	while _ws_tcp_server.is_connection_available():
		var tcp_peer := _ws_tcp_server.take_connection()
		var ws := WebSocketPeer.new()
		if ws.accept_stream(tcp_peer) == OK:
			_ws_clients.append(ws)
			_last_packet_info = "WebSocket client connected"
			_emit_status()

	for i in range(_ws_clients.size() - 1, -1, -1):
		var ws: WebSocketPeer = _ws_clients[i]
		ws.poll()
		var st := ws.get_ready_state()
		if st == WebSocketPeer.STATE_CLOSED:
			_ws_clients.remove_at(i)
			continue
		if st != WebSocketPeer.STATE_OPEN:
			continue

		while ws.get_available_packet_count() > 0:
			var pkt := ws.get_packet()
			var text := pkt.get_string_from_utf8().strip_edges()
			var resp := _handle_json_message(text, "WebSocket")
			if not resp.is_empty():
				ws.send_text(resp)


func _handle_json_message(raw_text: String, source: String) -> String:
	var parsed = JSON.parse_string(raw_text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("OptiShotBridge (%s): Ignoring invalid JSON payload" % source)
		return JSON.stringify({ "status": "error", "message": "Invalid JSON object" })

	var data: Dictionary = parsed

	# Allow status/ping queries from external OptiShot app without triggering a shot
	if str(data.get("type", "")).to_lower() in ["ping", "status", "heartbeat"]:
		return JSON.stringify({ "status": "ok", "state": game_state_snapshot })

	# GSPro heartbeat support
	if data.has("ShotDataOptions") and typeof(data["ShotDataOptions"]) == TYPE_DICTIONARY:
		var opts: Dictionary = data["ShotDataOptions"]
		if bool(opts.get("IsHeartBeat", false)):
			return JSON.stringify({ "Code": 200, "Message": "Ready", "Player": game_state_snapshot })

	_last_packet_info = "Last shot via %s" % source
	_emit_status()
	emit_signal("shot_packet_received", data, source)

	return JSON.stringify({
		"status": "ok",
		"received_via": source,
		"state": game_state_snapshot,
	})


func _emit_status() -> void:
	emit_signal("status_changed", get_status_summary())
