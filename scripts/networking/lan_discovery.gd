class_name LanDiscovery
extends Node
## UDP request/reply discovery. Searchers bind an ephemeral port, broadcast a
## query, and trust the reply packet's source address as the reachable host IP.

signal servers_updated(servers: Array)
signal search_error(message: String)

const DISCOVERY_PORT := 27841
const PROTOCOL_MAGIC := "paintball_party_lan_v1"
const QUERY_INTERVAL := 0.8
const SERVER_EXPIRY_MSEC := 2800
const MAX_PACKET_BYTES := 2048
const MAX_PACKETS_PER_FRAME := 32

var _host_socket: PacketPeerUDP = null
var _search_socket: PacketPeerUDP = null
var _host_payload: Dictionary = {}
var _known_servers: Dictionary = {}
var _query_elapsed: float = 0.0
var _search_nonce: String = ""


func _process(delta: float) -> void:
	if _host_socket != null:
		_poll_host_queries()
	if _search_socket != null:
		_query_elapsed += delta
		if _query_elapsed >= QUERY_INTERVAL:
			_query_elapsed = 0.0
			_send_query()
		_poll_search_replies()
		_expire_old_servers()


func start_broadcast(payload: Dictionary) -> Error:
	stop_broadcast()
	_host_payload = payload.duplicate(true)
	_host_socket = PacketPeerUDP.new()
	var bind_error := _host_socket.bind(DISCOVERY_PORT, "0.0.0.0")
	if bind_error != OK:
		_host_socket.close()
		_host_socket = null
		return bind_error
	return OK


func update_broadcast(payload: Dictionary) -> void:
	_host_payload = payload.duplicate(true)


func stop_broadcast() -> void:
	if _host_socket != null:
		_host_socket.close()
	_host_socket = null
	_host_payload.clear()


func start_search() -> Error:
	stop_search()
	_known_servers.clear()
	_search_socket = PacketPeerUDP.new()
	var bind_error := _search_socket.bind(0, "0.0.0.0")
	if bind_error != OK:
		_search_socket.close()
		_search_socket = null
		search_error.emit(
			"LAN search could not open a UDP socket (%s). Use Join by IP instead."
			% error_string(bind_error)
		)
		return bind_error
	_search_socket.set_broadcast_enabled(true)
	_search_nonce = "%d-%d" % [OS.get_process_id(), Time.get_ticks_msec()]
	_query_elapsed = 0.0
	servers_updated.emit([])
	_send_query()
	return OK


func stop_search() -> void:
	if _search_socket != null:
		_search_socket.close()
	_search_socket = null
	_known_servers.clear()
	_search_nonce = ""


func stop_all() -> void:
	stop_broadcast()
	stop_search()


func _send_query() -> void:
	if _search_socket == null:
		return
	var packet := JSON.stringify({
		"magic": PROTOCOL_MAGIC,
		"type": "query",
		"nonce": _search_nonce,
	}).to_utf8_buffer()
	if _search_socket.set_dest_address("255.255.255.255", DISCOVERY_PORT) == OK:
		_search_socket.put_packet(packet)
	# Windows does not always loop global broadcast packets back to local programs.
	# A second loopback query makes multi-window testing deterministic.
	if _search_socket.set_dest_address("127.0.0.1", DISCOVERY_PORT) == OK:
		_search_socket.put_packet(packet)


func _poll_host_queries() -> void:
	var packets_read := 0
	while _host_socket != null and _host_socket.get_available_packet_count() > 0 and packets_read < MAX_PACKETS_PER_FRAME:
		packets_read += 1
		var packet := _host_socket.get_packet()
		var sender_ip := _host_socket.get_packet_ip()
		var sender_port := _host_socket.get_packet_port()
		if packet.size() > MAX_PACKET_BYTES:
			continue
		var parsed: Variant = JSON.parse_string(packet.get_string_from_utf8())
		if not parsed is Dictionary:
			continue
		var request := parsed as Dictionary
		if str(request.get("magic", "")) != PROTOCOL_MAGIC or str(request.get("type", "")) != "query":
			continue
		var reply := _host_payload.duplicate(true)
		reply["magic"] = PROTOCOL_MAGIC
		reply["type"] = "reply"
		reply["nonce"] = str(request.get("nonce", ""))
		var encoded := JSON.stringify(reply).to_utf8_buffer()
		if encoded.size() > MAX_PACKET_BYTES:
			continue
		if _host_socket.set_dest_address(sender_ip, sender_port) == OK:
			_host_socket.put_packet(encoded)


func _poll_search_replies() -> void:
	var changed := false
	var packets_read := 0
	while _search_socket != null and _search_socket.get_available_packet_count() > 0 and packets_read < MAX_PACKETS_PER_FRAME:
		packets_read += 1
		var packet := _search_socket.get_packet()
		var sender_ip := _search_socket.get_packet_ip()
		if packet.size() > MAX_PACKET_BYTES:
			continue
		var parsed: Variant = JSON.parse_string(packet.get_string_from_utf8())
		if not parsed is Dictionary:
			continue
		var reply := parsed as Dictionary
		if str(reply.get("magic", "")) != PROTOCOL_MAGIC or str(reply.get("type", "")) != "reply":
			continue
		if str(reply.get("nonce", "")) != _search_nonce:
			continue
		var game_port := clampi(int(reply.get("port", 0)), 1, 65535)
		if int(reply.get("protocol", -1)) < 1:
			continue
		reply["ip"] = sender_ip
		reply["port"] = game_port
		reply["server_name"] = str(reply.get("server_name", "LAN Game")).left(32)
		reply["host_name"] = str(reply.get("host_name", "Host")).left(18)
		reply["last_seen_msec"] = Time.get_ticks_msec()
		var session_key := str(reply.get("session_id", "%s:%d" % [sender_ip, game_port]))
		_known_servers[session_key] = reply
		changed = true
	if changed:
		_emit_servers()


func _expire_old_servers() -> void:
	var now := Time.get_ticks_msec()
	var expired_keys: Array[String] = []
	for key in _known_servers:
		var entry := _known_servers[key] as Dictionary
		if now - int(entry.get("last_seen_msec", 0)) > SERVER_EXPIRY_MSEC:
			expired_keys.append(str(key))
	if expired_keys.is_empty():
		return
	for key in expired_keys:
		_known_servers.erase(key)
	_emit_servers()


func _emit_servers() -> void:
	var result: Array = []
	for entry in _known_servers.values():
		result.append((entry as Dictionary).duplicate(true))
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("server_name", "")) < str(b.get("server_name", ""))
	)
	servers_updated.emit(result)
