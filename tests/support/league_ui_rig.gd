class_name TestLeagueUiRig
extends RefCounted


var t: GdToolsTest
var tag := ""
var SAVE_DIR := ""
var CACHE_DIR := ""
var PREFS := ""
const SEED := 58
const HUB_SLUG := "ui-hub"
const TEAM := "team"
const MODE_HUB := LeagueModes.MODE_HUB
const MODE_TABLE := LeagueModes.MODE_TABLE
const MODE_PODIUM := LeagueModes.MODE_PODIUM
const MODE_REPORT := LeagueModes.MODE_REPORT

var game = null
var open_ready := false


func _init(test: GdToolsTest, scratch: String = "issue58") -> void:
	t = test
	tag = scratch



func season() -> LeagueSeason:
	return LeagueSeason.active


func reopen(slug: String) -> LeagueSeason:
	return LeagueSeason.open(slug)


func default_zone(position: int) -> String:
	return LeagueRules.zone(position, LeagueRules.defaults())


func setup() -> void:
	SAVE_DIR = TestScratch.dir("saves_test_ui_" + tag)
	CACHE_DIR = TestScratch.dir("cache_test_ui_" + tag)
	PREFS = TestScratch.file("test_league_ui_%s.cfg" % tag)
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := LeagueSeason.create("_ui_pristine", "generated", "", SEED)
	t.assert_not_null(built, "the league UI pristine was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	var hub := TestSeasonMint.restore(SAVE_DIR, HUB_SLUG, TestSeasonMint.PRISTINE)
	t.assert_not_null(hub, "the league UI hub save was not minted")
	hub.close()
	open_ready = true
	game = Node2D.new()
	game.set_script(load("res://scripts/main.gd"))
	t.add_child(game)
	game.menus.shell.prefs_path = PREFS
	game.menus.open_menu()

func teardown() -> void:
	if game != null:
		if game.menus.league != null:
			game.menus.league.close()
			game.menus.league.detach_season()
		game.queue_free()
		await t.get_tree().process_frame
	LeagueSeason.active = null
	LeagueSaveBoot.close()
	open_ready = false
	clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()

func vp() -> Vector2:
	return game.menus.shell.design_vp()

func door(id: String) -> Rect2:
	for b in MenuLayout.door_rects(vp(), bool(game.menus.shell.has_match), bool(game.menus.shell.has_season)):
		if str(b["id"]) == id:
			return b["rect"]
	return Rect2()

func press(p: Vector2) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = p * game.menus.shell.ui_scale
	game._input(down)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = p * game.menus.shell.ui_scale
	game._input(up)
	LeagueBusy.tick(screen())
	LeagueBusy.run_to_end(screen())

func key(code: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	game._input(ev)
	LeagueBusy.tick(screen())
	LeagueBusy.run_to_end(screen())

func screen():
	return game.menus.league.screen


func create_season_now() -> void:
	press_id("create")
	if screen().overwrite.is_open():
		screen().click("overwrite_yes")
		LeagueBusy.tick(screen())
		LeagueBusy.run_to_end(screen())
	if screen().mode == "setup":
		press_id("setup:skip")


func press_id(id: String) -> void:
	for item in screen().buttons:
		if str(item["id"]) == id:
			press((item["rect"] as Rect2).get_center())
			if TestBriefing.is_open(game):
				t.assert_true(TestBriefing.kick(game), "the briefing's CONTINUE did not start the match")
			return
	if PANEL_DOORS.has(id):
		press_panel_row(str(PANEL_DOORS[id]))
		return
	t.assert_true(false, "no button %s on screen %s" % [id, screen().mode])


const PANEL_DOORS := {
	"system": "nav:system", "table": "nav:table", "calendar": "nav:calendar",
	"stats": "nav:stats", "interest": "nav:interest", "podium": "stats:podium",
}

func press_panel_row(id: String) -> void:
	var panel: LeaguePanel = screen().panel
	panel.open()
	panel.settle()
	screen().refresh()
	if id.begins_with("nav:"):
		var list: Array = panel.items()
		for i in range(list.size()):
			if str(list[i]["id"]) == id:
				press(panel.item_rect(screen().design_vp(), i).get_center())
				panel.settle()
				return

	for item in screen().buttons:
		if str(item["id"]) == id:
			press((item["rect"] as Rect2).get_center())
			panel.settle()
			return
	t.assert_true(false, "no panel door %s" % id)


func leave_season() -> void:
	for item in screen().buttons:
		if str(item["id"]) == "menu":
			press((item["rect"] as Rect2).get_center())
			return
	press_id("system")
	press_id("sys:menu")


func open_new_league() -> void:
	press(door("new_league").get_center())
	if game.menus.shell.screen == AppShell.SCREEN_CONFIRM:
		press(game.menus.shell.confirm.rect_for("confirm").get_center())


func league_plan() -> Array:
	var out: Array = []
	for fx in screen().current_view().get("plan", []):
		var row: Dictionary = fx
		var stage := str(row.get("stage", ""))
		if stage == "" or LeagueUefa.is_continental(str(row.get("competition_id", ""))):
			out.append(row)
	return out


func watched(fixture_id: String) -> int:
	for fx in screen().current_view().get("plan", []):
		if str((fx as Dictionary).get("id", "")) == fixture_id:
			return int((fx as Dictionary).get("watched", 0))
	return -1


func open_scroll_hub() -> void:
	attach_hub("Scroll Hub")

func phone_scale() -> void:


	var height: float = screen().size.y
	screen().ui_scale = maxf(height / 411.0, 1.0)
	screen().refresh()
	t.assert_almost_eq(screen().design_vp().y, minf(height, 411.0), 1.0, "the design space did not shrink")

func drag(from: Vector2, to: Vector2, steps: int = 4) -> void:
	var host = game.menus.league
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	host.handle_input(down, from)
	var p := from
	for i in range(1, steps + 1):
		p = from.lerp(to, float(i) / float(steps))
		var motion := InputEventMouseMotion.new()
		motion.position = p
		host.handle_input(motion, p)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	host.handle_input(up, p)

func open_hub() -> void:
	attach_hub("Load Hub")


func attach_hub(name: String) -> void:
	t.assert_true(open_ready, "the league UI pristine was never minted")
	var previous: LeagueSeason = LeagueSeason.active
	var slug := LeagueSaveCatalog.slugify(name)
	var season := TestSeasonMint.restore(SAVE_DIR, slug, TestSeasonMint.PRISTINE, previous)
	t.assert_not_null(season, "could not restore %s: %s" % [name, LeagueSaveErrors.last])
	season.save.put_meta("name", name.strip_edges())
	game.menus.league.show_season(season)
	t.assert_eq(screen().mode, LeagueModes.MODE_HUB, "could not open a season to scroll")


func matchday_hub() -> Array:
	attach_hub("Matchday Hub")
	var plan: Array = league_plan()
	var guard := 0
	while plan.is_empty() and guard < 30:
		if screen().mode != LeagueModes.MODE_HUB:
			press_id("back")
		press_id("continue")
		plan = league_plan()
		guard += 1
	t.assert_gte(plan.size(), 1, "the hub never reached a matchday")
	return plan

func clean() -> void:
	for folder in [SAVE_DIR, CACHE_DIR]:
		TestScratch.clear(folder)
	if FileAccess.file_exists(PREFS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS))
