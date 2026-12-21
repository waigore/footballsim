extends GdToolsTest


var game = null
var host: DebugHost = null


func before_all() -> void:
	game = Node2D.new()
	game.set_script(load("res://scripts/main.gd"))
	add_child(game)
	host = DebugHost.mount(game, PackedStringArray(["--debug"]), false)
	host.store = DebugIncidentStore.new("user://debug_flow_test")
	host.flow.store = host.store
	game.debug = host


func after_all() -> void:
	if host.flow.is_open():
		host.flow.close()
	get_tree().paused = false
	var path := ProjectSettings.globalize_path("user://debug_flow_test")
	if DirAccess.dir_exists_absolute(path):
		OS.move_to_trash(path)
	if is_instance_valid(game):
		game.queue_free()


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
