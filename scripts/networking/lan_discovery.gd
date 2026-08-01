class_name LanDiscovery
extends Node
## UDP request/reply discovery. Searchers bind an ephemeral port, query several
## local-only routes (remembered host, subnet broadcast, multicast, global
## broadcast, and loopback), and trust the reply packet's source address as the
## reachable host IP.

signal servers_updated(servers: Array)
signal search_error(message: String)

const DISCOVERY_PORT := 27841
const PROTOCOL_MAGIC := "paintball_party_lan_v1"
const MULTICAST_ADDRESS := "239.255.42.99"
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
var _search_targets: PackedStringArray = PackedStringArray()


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
	_join_host_multicast_groups()
	return OK


func update_broadcast(payload: Dictionary) -> void:
	_host_payload = payload.duplicate(true)


func stop_broadcast() -> void:
	if _host_socket != null:
		_host_socket.close()
	_host_socket = null
	_host_payload.clear()


func start_search(preferred_hosts: PackedStringArray = PackedStringArray()) -> Error:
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
	_search_targets = build_search_targets(IP.get_local_addresses(), preferred_hosts)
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
	_search_targets.clear()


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
	for target in _search_targets:
		if _search_socket.set_dest_address(target, DISCOVERY_PORT) == OK:
			_search_socket.put_packet(packet)


func _join_host_multicast_groups() -> void:
	if _host_socket == null:
		return
	for interface_variant in IP.get_local_interfaces():
		if not interface_variant is Dictionary:
			continue
		var interface := interface_variant as Dictionary
		var interface_name := str(interface.get("name", ""))
		var addresses_variant: Variant = interface.get("addresses", PackedStringArray())
		if interface_name.is_empty() or not _has_usable_private_ipv4(addresses_variant):
			continue
		# Multicast is an additional route. A driver may reject group membership;
		# directed/global broadcast and remembered-host unicast remain available.
		_host_socket.join_multicast_group(MULTICAST_ADDRESS, interface_name)


static func build_search_targets(
		local_addresses: PackedStringArray,
		preferred_hosts: PackedStringArray = PackedStringArray()
	) -> PackedStringArray:
	var targets := PackedStringArray()
	for raw_host in preferred_hosts:
		var host := str(raw_host).strip_edges()
		if host.to_lower() == "localhost":
			host = "127.0.0.1"
		if _is_ipv4(host) and host != "0.0.0.0" and not targets.has(host):
			targets.append(host)
	for raw_address in local_addresses:
		var broadcast := _private_subnet_broadcast(str(raw_address))
		if not broadcast.is_empty() and not targets.has(broadcast):
			targets.append(broadcast)
	for general_target in [MULTICAST_ADDRESS, "255.255.255.255", "127.0.0.1"]:
		if not targets.has(general_target):
			targets.append(general_target)
	return targets


static func _private_subnet_broadcast(address: String) -> String:
	if not _is_ipv4(address):
		return ""
	var octets := address.split(".", false)
	var first := int(octets[0])
	var second := int(octets[1])
	var is_private := first == 10 \
		or first == 192 and second == 168 \
		or first == 172 and second >= 16 and second <= 31
	if not is_private:
		return ""
	# /24 is by far the most common home-LAN layout. The limited broadcast and
	# multicast targets above still cover networks with a different prefix.
	return "%s.%s.%s.255" % [octets[0], octets[1], octets[2]]


static func _has_usable_private_ipv4(addresses_variant: Variant) -> bool:
	if not addresses_variant is PackedStringArray and not addresses_variant is Array:
		return false
	for raw_address in addresses_variant:
		if not _private_subnet_broadcast(str(raw_address)).is_empty():
			return true
	return false


static func _is_ipv4(address: String) -> bool:
	if address.is_empty() or address.contains(":") or not address.is_valid_ip_address():
		return false
	var octets := address.split(".", false)
	if octets.size() != 4:
		return false
	for octet in octets:
		if not str(octet).is_valid_int() or int(octet) < 0 or int(octet) > 255:
			return false
	return true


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
