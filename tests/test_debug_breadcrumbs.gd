extends GdToolsTest


const STORE_DIR := "user://debug_flow_test"

var game = null
var host: DebugHost = null


func before_all() -> void:
	game = Node2D.new()
	game.set_script(load("res://scripts/main.gd"))
	add_child(game)
	host = DebugHost.mount(game, PackedStringArray(["--debug"]), false)
	host.store = DebugIncidentStore.new(STORE_DIR)
	host.flow.store = host.store
	game.debug = host


func after_all() -> void:
	if host.flow.is_open():
		host.flow.close()
	get_tree().paused = false
	var path := ProjectSettings.globalize_path(STORE_DIR)
	if DirAccess.dir_exists_absolute(path):
		OS.move_to_trash(path)
	if is_instance_valid(game):
		game.queue_free()


func _send(ev: InputEvent) -> void:
	host._input(ev)
	game._input(ev)


func _tap(point: Vector2) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = point
	_send(down)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = point
	_send(up)


func _key(code: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	_send(ev)


func _kick_point() -> Vector2:
	var vp: Vector2 = game.prematch.screen.design_vp()
	for item in game.prematch.screen.layout(vp)["buttons"]:
		if str(item["id"]) == "kick":
			return (item["rect"] as Rect2).get_center() * game.chrome_scale
	return Vector2(-1, -1)


func _since(seq: int) -> Array:
	var out: Array = []
	for e in host.crumbs.snapshot():
		if int(e["seq"]) > seq:
			out.append(e)
	return out


func _targets(entries: Array) -> Array:
	var out: Array = []
	for e in entries:
		out.append("%s|%s" % [e["kind"], e["target"]])
	return out


func test_the_ring_buffer_caps_and_drops_the_oldest_first() -> void:
	var ring := DebugBreadcrumbs.new(5)
	for i in range(8):
		ring.add("action", "match", "t%d" % i)
	var kept := ring.snapshot()
	assert_eq(kept.size(), 5, "capped at capacity")
	assert_eq(str(kept[0]["target"]), "t3", "oldest three dropped")
	assert_eq(str(kept[4]["target"]), "t7", "newest kept last")
	assert_eq(ring.snapshot(2).size(), 2, "limit returns the newest")
	assert_eq(str(ring.snapshot(2)[0]["target"]), "t6", "limited snapshot stays in time order")
	assert_eq(int(ring.last()["seq"]), 8, "sequence keeps counting")
	assert_eq(str(ring.add("bogus", "x", "y")["kind"]), "action", "unknown kinds become actions")


func test_the_default_buffer_holds_five_hundred() -> void:
	var ring := DebugBreadcrumbs.new()
	for i in range(520):
		ring.add("key", "match", str(i))
	assert_eq(ring.snapshot().size(), 500, "500 entries")
	assert_eq(str(ring.snapshot()[0]["target"]), "20", "first 20 dropped")
	assert_true(DebugBreadcrumbs.new().snapshot().is_empty(), "a new buffer is empty")


func test_navigation_leaves_an_ordered_trail() -> void:
	game.menus.open_menu()
	host._process(0.0)
	var start: int = host.crumbs.seq
	game.menus.open_league_menu()
	host._process(0.0)
	game.wiki_host.open_team("ENG-MUN1")
	host._process(0.0)
	game.wiki_host.close()
	host._process(0.0)
	game.menus.open_menu()
	host._process(0.0)
	game._on_fixture_confirmed("ENG-MUN1", "ENG-MCI1")
	host._process(0.0)
	_tap(_kick_point())
	host._process(0.0)
	game.paused = true
	_key(KEY_SPACE)
	var trail := _targets(_since(start))
	var want := ["screen|league:wizard", "page|wiki:team:ENG-MUN1", "screen|wiki",
		"page|wiki:closed", "screen|shell:menu", "screen|prematch", "action|prematch:kick",
		"screen|match", "key|Space"]
	var at := 0
	for item in trail:
		if at < want.size() and str(item).contains(want[at]):
			at += 1
	assert_eq(at, want.size(), "trail out of order or missing steps: %s" % str(trail))
	var last: Dictionary = host.crumbs.last()
	assert_eq(str(last["screen"]), "match", "the key press happened on the match screen")
	assert_true(int(last["t_ms"]) > 0 and str(last["wall"]) != "", "entries carry both clocks")


func test_hud_doors_and_players_resolve_to_readable_targets() -> void:
	if not TestBriefing.is_open(game) and DebugScreens.current(game) != "match":
		game._on_fixture_confirmed("ENG-MUN1", "ENG-MCI1")
		TestBriefing.kick(game)
	game.paused = true
	var door := Rect2()
	for b in game.hud.buttons:
		if str(b["id"]) == "pause":
			door = b["rect"]
	assert_ne(door, Rect2(), "the pause door exists")
	_tap(door.get_center() * game.hud_scale)
	assert_eq(str(host.crumbs.last()["target"]), "hud:pause", "HUD door named")
	var p = game.engine.players[3]
	var screen_pos: Vector2 = game.get_viewport().get_canvas_transform() * p.pos
	assert_eq(DebugScreens.target_at(game, screen_pos), "player:%d" % p.id, "player named")


func test_match_lifecycle_and_interest_toggles_are_recorded() -> void:
	host.feed.follow_engine()
	var start: int = host.crumbs.seq
	host.feed._on_event({"type": "goal", "minute": 12, "team": 0, "player": "A"})
	host.feed._on_event({"type": "pass", "minute": 12})
	game.wiki_host.screen.interest_toggled.emit("ENG-ARS1")
	var trail := _targets(_since(start))
	assert_eq(trail, ["match|goal", "god_action|interest:club:ENG-ARS1"],
		"goal and interest recorded, routine events skipped")


func test_the_trail_follows_a_restarted_engine() -> void:
	var before: Object = game.engine
	game.new_match(1234)
	assert_ne(game.engine, before, "a fresh engine")
	host._process(0.0)
	assert_eq(host.feed.engine, game.engine, "the feed rebinds to the new engine")
	assert_true(game.engine.event_fired.is_connected(host.feed._on_event), "hooked")
	assert_false(before.event_fired.is_connected(host.feed._on_event), "old engine released")
	assert_eq(host.trace.engine, game.engine, "the match trace follows the new engine")
	assert_true(game.engine.trace_enabled, "tracing is on for the live engine")
	assert_false(before.trace_enabled, "the old engine stops tracing")


func test_unknown_points_fall_back_to_controls_or_coordinates() -> void:
	game.menus.open_menu()
	var label := DebugScreens.target_at(game, Vector2(3, 3))
	assert_false(label.is_empty(), "something readable comes back")
	var bare := Node2D.new()
	assert_eq(DebugScreens.current(bare), "match", "a bare host reads as the match screen")
	assert_eq(DebugScreens.target_at(bare, Vector2(5, 7)), "(5,7)", "no controls: coordinates")
	assert_eq(DebugUiTree.describe(null), "", "null describes as empty")
	bare.free()


func test_recording_never_changes_the_match() -> void:
	var engine_script: Script = game.engine.get_script()
	var plain: Object = engine_script.new(77, "ENG-MUN1", "ENG-MCI1", CommentaryRender.render)
	var watched: Object = engine_script.new(77, "ENG-MUN1", "ENG-MCI1", CommentaryRender.render)
	var feed := DebugBreadcrumbFeed.new(Node2D.new(), DebugBreadcrumbs.new())
	feed.engine = watched
	watched.event_fired.connect(feed._on_event)
	for i in range(3600):
		plain.tick()
		watched.tick()
	assert_eq(watched.score, plain.score, "same score")
	assert_eq(watched.events.size(), plain.events.size(), "same events")
	assert_eq(watched.rng.state, plain.rng.state, "same RNG state")
	assert_eq(watched.ball.pos, plain.ball.pos, "same ball position")
	feed.game.free()


func _f1() -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = KEY_F1
	ev.pressed = true
	return ev


func _to_match() -> void:
	if DebugScreens.current(game) != "match":
		game._on_fixture_confirmed("ENG-MUN1", "ENG-MCI1")
		TestBriefing.kick(game)
	host._process(0.0)


func test_f1_freezes_without_touching_paused_and_escape_leaves_no_incident() -> void:
	game.menus.open_menu()
	assert_true(InputMap.has_action(DebugMode.CAPTURE_ACTION), "F1 action registered")
	var before := host.store.incidents.size()
	var was_paused: bool = game.paused
	host._input(_f1())
	assert_true(host.is_frozen(), "capture open")
	assert_true(get_tree().paused, "the tree is frozen")
	assert_eq(game.paused, was_paused, "game.paused untouched")
	host._input(_f1())
	assert_true(host.is_frozen(), "the host ignores input while capture owns it")
	host.back()
	assert_false(host.is_frozen(), "back cancels")
	assert_false(get_tree().paused, "the freeze is lifted")
	assert_eq(host.store.incidents.size(), before, "no incident")
	host.flow.back()
	host.flow.close()


func test_back_press_routes_to_capture_while_frozen() -> void:
	host.flow.open()
	game.back_press()
	assert_false(host.is_frozen(), "Android Back cancels capture instead of opening Quit")


func test_a_menu_incident_carries_ui_and_breadcrumbs() -> void:
	game.menus.open_menu()
	host._process(0.0)
	host.flow.open()
	host.flow.submit(Rect2(0, 0, 400, 300), "bug", "Menu clipped")
	var key: String = host.flow.last_key
	assert_eq(host.flow.overlay.stage, "key", "key dialog shown")
	var inc: Dictionary = host.store.get_incident(key)
	assert_eq(str(inc["screen"]), "shell:menu", "screen")
	assert_eq(str(inc["comment"]), "Menu clipped", "comment")
	assert_false((inc["affected_ui"] as Array).is_empty(), "affected UI")
	assert_false((inc["breadcrumbs"] as Array).is_empty(), "breadcrumbs")
	assert_false(inc.has("affected_pitch"), "no pitch off the match")
	assert_eq(str(inc["files"]["match_trace"]), "", "no trace off the match")
	host.flow.close()
	assert_false(get_tree().paused, "unfrozen")


func test_a_match_incident_adds_pitch_hud_and_trace() -> void:
	_to_match()
	game.paused = false
	for i in range(120):
		game.engine.tick()
	host.flow.open()
	var tick: int = game.engine.sim_tick
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(game.engine.sim_tick, tick, "the sim did not advance while frozen")
	assert_false(game.paused, "game.paused untouched")
	var p = game.engine.players[4]
	var at: Vector2 = game.get_viewport().get_canvas_transform() * p.pos
	var rect := Rect2(at - Vector2(30, 30), Vector2(60, 60))
	assert_true(host.flow.describe(rect).contains("player"), "readout names players")
	host.flow.submit(rect, "bug", "Run looked wrong")
	var key: String = host.flow.last_key
	var inc: Dictionary = host.store.get_incident(key)
	assert_eq(str(inc["screen"]), "match", "match screen")
	var ids: Array = []
	for row in inc["affected_pitch"]["players"]:
		ids.append(int(row["id"]))
	assert_true(ids.has(int(p.id)), "the player under the box is listed")
	assert_true(inc["affected_hud"].has("regions"), "HUD regions")
	assert_eq(int(inc["match_summary"]["seed"]), int(game.engine.seed_value), "summary")
	var trace: Dictionary = host.store.trace_of(key)
	assert_false((trace["actions"] as Array).is_empty(), "trace actions")
	assert_false((trace["frames"] as Array).is_empty(), "trace frames")
	assert_eq((trace["snapshot_at_capture"]["players"] as Array).size(), game.engine.players.size(),
		"snapshot")
	assert_false(bool(DebugMatchProbe.replay_info(game)["active"]), "no replay")
	host.flow.close()
	host.store.persist(key)
	assert_true(FileAccess.file_exists(host.store.dir_of(key).path_join("match_trace.json")), "on disk")


func _route(target: String) -> Dictionary:
	var res := DebugBridgeRoutes.new(host).handle(DebugHttp.parse("GET %s HTTP/1.1" % target))
	assert_eq(int(res["status"]), 200, target)
	return JSON.parse_string((res["body"] as PackedByteArray).get_string_from_utf8())


func test_bridge_routes_follow_the_live_screen_and_match() -> void:
	game.menus.open_menu()
	host._process(0.0)
	assert_eq(str(_route("/state")["screen"]), "shell:menu", "menu state")
	var paths: Array = []
	for node in _route("/ui-tree")["nodes"]:
		paths.append(str(node["path"]))
	assert_true(paths.has(str(game.get_path())), "the game is in the tree")
	_to_match()
	for i in range(120):
		game.engine.tick()
	var state: Dictionary = _route("/state")
	assert_eq(str(state["screen"]), "match", "match state")
	assert_true(state["has_match"], "has a match")
	var live: Dictionary = _route("/match/state")
	assert_eq((live["players"] as Array).size(), game.engine.players.size(), "every player")
	assert_eq(int(live["seed"]), int(game.engine.seed_value), "seed")
	var trace: Dictionary = _route("/match/trace?window=60&include=roster,actions,timeline&limit=5")
	assert_lte((trace["actions"] as Array).size(), 5, "limit")
	assert_false(trace["roster"].is_empty(), "roster")
	assert_eq((trace["timeline"] as Array).size(), (trace["actions"] as Array).size(), "timeline")
