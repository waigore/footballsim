class_name DebugBridge
extends RefCounted


const BIND := "127.0.0.1"
const ACCEPT_PER_POLL := 4
const MAX_PEERS := 8
const TIMEOUT_MS := 2000

var routes: DebugBridgeRoutes = null
var server: TCPServer = null
var peers: Array = []
var served := 0


func _init(bridge_routes: DebugBridgeRoutes) -> void:
	routes = bridge_routes


func start(port: int) -> bool:
	stop()
	server = TCPServer.new()
	var err := server.listen(port, BIND)
	if err != OK:
		push_warning("debug bridge: %s:%d unavailable (%s)" % [BIND, port, error_string(err)])
		server = null
		return false
	return true


func listening() -> bool:
	return server != null and server.is_listening()


func local_port() -> int:
	return server.get_local_port() if listening() else 0


func stop() -> void:
	for slot in peers:
		(slot["peer"] as StreamPeerTCP).disconnect_from_host()
	peers.clear()
	if server != null:
		server.stop()
	server = null


func poll() -> void:
	if not listening():
		return
	var taken := 0
	while taken < ACCEPT_PER_POLL and peers.size() < MAX_PEERS and server.is_connection_available():
		peers.append({"peer": server.take_connection(), "buf": PackedByteArray(),
			"born": Time.get_ticks_msec()})
		taken += 1
	if peers.is_empty():
		return
	var keep: Array = []
	for slot in peers:
		if not _service(slot):
			keep.append(slot)
	peers = keep


func _service(slot: Dictionary) -> bool:
	var peer: StreamPeerTCP = slot["peer"]
	peer.poll()
	if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return true
	if Time.get_ticks_msec() - int(slot["born"]) > TIMEOUT_MS:
		peer.disconnect_from_host()
		return true
	var buf: PackedByteArray = slot["buf"]
	var waiting := peer.get_available_bytes()
	if waiting > 0:
		var got: Array = peer.get_partial_data(waiting)
		if int(got[0]) == OK:
			buf.append_array(got[1])
			slot["buf"] = buf
	var end := DebugHttp.head_end(buf)
	if end < 0 and buf.size() <= DebugHttp.MAX_HEAD:
		return false
	var response := DebugHttp.error(413, "request_too_large") if end < 0 \
		else respond(buf.slice(0, end).get_string_from_utf8())
	peer.put_data(DebugHttp.encode(response))
	peer.disconnect_from_host()
	served += 1
	return true


func respond(head: String) -> Dictionary:
	return routes.handle(DebugHttp.parse(head))
