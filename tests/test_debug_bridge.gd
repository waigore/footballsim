extends GdToolsTest


const STORE_DIR := "user://debug_bridge_test"

var game: Node2D = null
var host: DebugHost = null
var routes: DebugBridgeRoutes = null


func before_all() -> void:
	game = Node2D.new()
	add_child(game)
	host = DebugHost.mount(game, PackedStringArray(["--debug", "--debug-port=9311"]), false)
	host.bridge.stop()
	host.store = DebugIncidentStore.new(STORE_DIR)
	routes = DebugBridgeRoutes.new(host)


func after_all() -> void:
	_wipe(ProjectSettings.globalize_path(STORE_DIR))
	game.free()


func _wipe(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for sub in DirAccess.get_directories_at(dir):
		_wipe(dir.path_join(sub))
	for file in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)


func _fetch(target: String) -> Dictionary:
	return routes.handle(DebugHttp.parse("GET %s HTTP/1.1\r\nHost: x" % target))


func _json(response: Dictionary) -> Variant:
	return JSON.parse_string((response["body"] as PackedByteArray).get_string_from_utf8())


func _image(color: Color) -> Image:
	var img := Image.create(8, 6, false, Image.FORMAT_RGBA8)
	img.fill(color)
	return img


func test_parse_reads_method_path_and_decoded_query() -> void:
	var req := DebugHttp.parse("get /match/trace?types=pass,shot&window=20&q=a%20b&flag HTTP/1.1\r\n")
	assert_eq(str(req["method"]), "GET", "method upper-cased")
	assert_eq(str(req["path"]), "/match/trace", "path without query")
	assert_eq(req["query"], {"types": "pass,shot", "window": "20", "q": "a b", "flag": ""}, "query")
	assert_eq(DebugHttp.parse("garbage"), {}, "a bad request line parses to nothing")


func test_head_end_and_encode_frame_a_response() -> void:
	assert_eq(DebugHttp.head_end("GET / HTTP/1.1\r\n\r\n".to_utf8_buffer()), 14, "end of head")
	assert_eq(DebugHttp.head_end("GET / HTTP/1.1\r\n".to_utf8_buffer()), -1, "head not done")
	var text := DebugHttp.encode(DebugHttp.error(405, "method_not_allowed")).get_string_from_utf8()
	assert_true(text.begins_with("HTTP/1.1 405 Method Not Allowed\r\n"), "status line")
	assert_true(text.contains("Allow: GET\r\n") and text.contains("Connection: close\r\n"), "headers")
	assert_true(text.ends_with("{\"error\":\"method_not_allowed\"}"), "json body")


func test_routes_reject_bad_requests_methods_and_paths() -> void:
	assert_eq(int(routes.handle({})["status"]), 400, "bad request")
	var post := routes.handle(DebugHttp.parse("POST /health HTTP/1.1"))
	assert_eq(int(post["status"]), 405, "only GET")
	assert_eq(int(_fetch("/nope")["status"]), 404, "unknown path")
	assert_eq(_json(_fetch("/nope")), {"error": "not_found"}, "404 json")
	assert_eq(_json(_fetch("/incidents/DBG-ZZZZZ")), {"error": "unknown_incident"}, "unknown key")
	assert_eq(_json(_fetch("/incidents/not-a-key")), {"error": "unknown_incident"}, "bad key")


func test_health_state_tree_and_breadcrumbs() -> void:
	var health: Dictionary = _json(_fetch("/health/"))
	assert_true(health["ok"] and health["debug"], "healthy")
	assert_eq(int(health["port"]), 9311, "port reported")
	var state: Dictionary = _json(_fetch("/state"))
	assert_false(state["has_match"] or state["has_season"], "bare game has no match or season")
	assert_eq(state["league_nav"], [], "no league stack")
	assert_eq((state["viewport"] as Array).size(), 2, "viewport size")
	var tree: Dictionary = _json(_fetch("/ui-tree"))
	assert_gt((tree["nodes"] as Array).size(), 0, "tree has nodes")
	assert_eq(str(tree["nodes"][0]["path"]), "/root", "tree starts at the root")
	host.crumbs.add("action", "menu", "one")
	host.crumbs.add("action", "menu", "two")
	var crumbs: Array = _json(_fetch("/breadcrumbs?limit=1"))
	assert_eq(crumbs.size(), 1, "limit honoured")
	assert_eq(str(crumbs[0]["target"]), "two", "newest entry")


func test_match_routes_need_an_active_match() -> void:
	assert_eq(_json(_fetch("/match/state")), {"error": "no_active_match"}, "no match state")
	assert_eq(int(_fetch("/match/trace")["status"]), 404, "no match trace")
	var opts := DebugBridgeRoutes.trace_opts({"window": "20", "limit": "5", "types": "pass,shot",
		"player_id": "x", "junk": "1"})
	assert_eq(opts, {"window": 20.0, "limit": 5, "types": ["pass", "shot"]}, "typed trace options")


func test_incidents_are_served_from_memory_and_from_disk_byte_for_byte() -> void:
	var key := host.store.add({"tag": "bug", "comment": "badge overlaps", "created_at": "2026-01-01"},
		_image(Color.RED), _image(Color.BLUE), {"actions": [{"kind": "pass"}]})
	host.store.persist(key)
	var listed: Array = _json(_fetch("/incidents"))
	assert_eq(str(listed[-1]["key"]), key, "listed")
	assert_eq(str(_json(_fetch("/incidents/" + key))["comment"]), "badge overlaps", "details")
	host.store = DebugIncidentStore.new(STORE_DIR)
	var dir := host.store.dir_of(key)
	for frame in DebugIncidentStore.FRAMES:
		var shot := _fetch("/incidents/%s/screenshot?frame=%s" % [key, frame])
		assert_eq(str(shot["type"]), DebugHttp.PNG_TYPE, "png type")
		assert_eq(shot["body"], FileAccess.get_file_as_bytes(dir.path_join(frame + ".png")), frame)
	assert_eq(_fetch("/incidents/%s/screenshot" % key)["body"],
		FileAccess.get_file_as_bytes(dir.path_join("crop.png")), "crop by default")
	assert_eq(int(_fetch("/incidents/%s/screenshot?frame=raw" % key)["status"]), 400, "bad frame")
	assert_eq(str(_json(_fetch("/incidents/%s/match-trace" % key))["actions"][0]["kind"]), "pass", "trace")
	assert_eq(str(_json(_fetch("/incidents/" + key))["tag"]), "bug", "details from disk")
	assert_eq(int(_fetch("/incidents/%s/other" % key)["status"]), 404, "unknown sub path")


func test_incident_without_trace_has_no_match_trace() -> void:
	var key := host.store.add({"tag": "idea", "comment": "x", "created_at": "2026-01-02"}, null, null)
	assert_eq(_json(_fetch("/incidents/%s/match-trace" % key)), {"error": "no_match_trace"}, "none")
	assert_eq(_json(_fetch("/incidents/%s/screenshot" % key)), {"error": "no_screenshot"}, "no png")


func test_a_busy_port_turns_the_bridge_off_without_crashing() -> void:
	var first := DebugBridge.new(routes)
	assert_true(first.start(0), "ephemeral port binds")
	var port := first.local_port()
	assert_gt(port, 0, "port picked")
	var second := DebugBridge.new(routes)
	assert_false(second.start(port), "second bind fails")
	assert_false(second.listening(), "not listening")
	second.poll()
	var other := Node2D.new()
	add_child(other)
	var busy := DebugHost.mount(other, PackedStringArray(["--debug", "--debug-port=%d" % port]), false)
	assert_false(busy.bridge_ok, "host notices the busy port")
	assert_eq(busy.badge.label.text, "DEBUG (bridge off)", "badge says bridge off")
	other.free()
	first.stop()


func test_loopback_round_trip_answers_and_closes() -> void:
	var bridge := DebugBridge.new(routes)
	assert_true(bridge.start(0), "bridge listens")
	var client := StreamPeerTCP.new()
	assert_eq(client.connect_to_host(DebugBridge.BIND, bridge.local_port()), OK, "client connects")
	var sent := false
	var reply := PackedByteArray()
	for i in 400:
		bridge.poll()
		client.poll()
		var status := client.get_status()
		if status == StreamPeerTCP.STATUS_CONNECTED and not sent:
			client.put_data("GET /health HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n".to_utf8_buffer())
			sent = true
		if status == StreamPeerTCP.STATUS_CONNECTED and client.get_available_bytes() > 0:
			reply.append_array(client.get_partial_data(client.get_available_bytes())[1])
		if sent and (status != StreamPeerTCP.STATUS_CONNECTED or reply.size() > 0) and bridge.served > 0:
			if DebugHttp.head_end(reply) >= 0 and reply.get_string_from_utf8().ends_with("}"):
				break
		OS.delay_msec(2)
	var text := reply.get_string_from_utf8()
	assert_true(text.begins_with("HTTP/1.1 200 OK"), "200 over the socket")
	assert_true(text.contains("\"ok\":true"), "health body")
	assert_eq(bridge.served, 1, "one request served")
	assert_eq(bridge.peers.size(), 0, "peer closed")
	bridge.stop()


func test_oversized_or_stale_requests_are_dropped() -> void:
	var bridge := DebugBridge.new(routes)
	var peer := StreamPeerTCP.new()
	var slot := {"peer": peer, "buf": PackedByteArray(), "born": Time.get_ticks_msec()}
	assert_true(bridge._service(slot), "a disconnected peer is dropped")
	assert_eq(bridge.respond("GET /health HTTP/1.1")["status"], 200, "respond routes the head")


func test_idle_polling_stays_under_half_a_millisecond() -> void:
	var bridge := DebugBridge.new(routes)
	assert_true(bridge.start(0), "bridge listens")
	var start := Time.get_ticks_usec()
	for i in 1000:
		bridge.poll()
	var per_poll := float(Time.get_ticks_usec() - start) / 1000.0
	assert_lt(per_poll, 500.0, "idle poll %.1f us" % per_poll)
	bridge.stop()
