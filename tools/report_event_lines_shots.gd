extends SceneTree

## Evidence capture for issue #902: a played fixture's match report draws one
## score line and two columns of line-only event rows, not one full result card
## per event. Boots the real game, builds a generated season, settles a fixture
## day, opens the report of the day's widest played fixture, then walks the
## settled strip and prints what it laid out (score label, line rects, inks,
## commentary) beside the desktop and phone shots. Writes a PNG per pose into
## `res://shots/`; run it on a display (or under `xvfb-run`).
##
##   godot --path . --resolution 1600x900 --script res://tools/report_event_lines_shots.gd

const SEED := 2026
const NAME := "Report Lines Evidence"

var scene = null
var league: LeagueHost = null
var held := ""

func _initialize() -> void:
	scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await _frames(3)
	league = scene.menus.league
	var season := LeagueSeason.create(NAME, "generated", "fixture_days", SEED)
	if season == null:
		print("EXIT could not create a season")
		quit()
		return
	season.advance()
	league.show_season(season)
	await _frames(3)
	held = _best_fixture(season)
	if held == "":
		print("EXIT no played fixture with two goals")
		quit()
		return
	league.screen.pages.show_report(held)
	await _frames(4)
	var stored: Dictionary = season.report(held)
	print("REPORT mode=", league.screen.mode, " fixture=", held,
		" score=", str(stored.get("score", [])), " events=", (stored.get("events", []) as Array).size(),
		" vp=", league.screen.design_vp())
	await _shot("issue-902-report-desktop")
	_scale_to(411.0)
	league.screen.refresh()
	await _frames(4)
	print("PHONE vp=", league.screen.design_vp())
	await _shot("issue-902-report-phone")
	print("EXIT ok")
	quit()

func _best_fixture(season) -> String:
	var best := ""
	var best_score := -1
	for fx in season.record.fixtures.all():
		var id := str(fx.get("id", ""))
		var report: Dictionary = season.report(id)
		if not bool(report.get("played", false)):
			continue
		var home := 0
		var away := 0
		for e in report.get("events", []):
			if not LeagueRoundup.is_goal(e):
				continue
			if str((e as Dictionary).get("club_id", "")) == str(fx.get("away_club_id", "")):
				away += 1
			else:
				home += 1
		if home + away < 2:
			continue
		var score := home + away
		if home > 0 and away > 0:
			score += 10
		if score > best_score:
			best_score = score
			best = id
	return best

func _buttons() -> String:
	var out: Array = []
	for item in league.screen.buttons:
		out.append(str(item.get("id", "")))
	return "[" + ", ".join(PackedStringArray(out)) + "]"

func _scale_to(design_h: float) -> void:
	scene.dev.ui_scale = scene.get_viewport_rect().size.y / design_h
	scene._sync_overlay_scale()

func _frames(count: int) -> void:
	for i in range(count):
		await process_frame

func _shot(name: String) -> void:
	await _frames(6)
	RenderingServer.force_draw(false)
	_report(name)
	var tex: ViewportTexture = scene.get_viewport().get_texture()
	if tex == null:
		print("SHOT %s skipped (no renderer)" % name)
		return
	var img: Image = tex.get_image()
	if img == null:
		print("SHOT %s skipped (no image)" % name)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	img.save_png(ProjectSettings.globalize_path("res://shots/%s.png" % name))
	print("SHOT %s %dx%d" % [name, img.get_width(), img.get_height()])

func _report(name: String) -> void:
	var board: Control = league.screen.book.report_layer()
	var strip := board.get_node("Results") as ResultEventList
	var score := board.get_node("Score") as Label
	var out: Array = ["vp=%s" % league.screen.design_vp()]
	out.append("score=%s visible=%s" % [score.text, str(score.visible)])
	var cards := 0
	for card in strip._cards:
		if (card as Control).visible:
			cards += 1
	out.append("result_cards=%d" % cards)
	var lines_pool: Variant = strip.get("_lines")
	var lines := 0
	if lines_pool is Array:
		for line in lines_pool:
			if not (line as Control).visible:
				continue
			lines += 1
			var node := line as ResultEventLine
			out.append("line %s %s %s rect=%s ink=%s" % [node.minute.text, str(node.mark.kind),
				node.detail.text, str((line as Control).get_rect()),
				str(node.detail.get_theme_color("font_color"))])
	out.append("lines=%d" % lines)
	var comments: Array = []
	var comment_pool: Variant = strip.get("_comments")
	if comment_pool is Array:
		for label in comment_pool:
			if (label as Control).visible:
				comments.append(str((label as Label).text))
	out.append("comments=%s" % str(comments))
	var kinds := {}
	for item in league.screen.body.content:
		var kind := str(item.get("kind", ""))
		kinds[kind] = int(kinds.get(kind, 0)) + 1
	out.append("kinds=%s" % str(kinds))
	var rows: Array = []
	for item in league.screen.body.content:
		var kind := str(item.get("kind", ""))
		if kind in ["event", "play"]:
			rows.append("%s %s room=%s" % [kind, str(item.get("rect")), str(item.get("room", "-"))])
	out.append("rows=%s" % str(rows))
	out.append("doors=%s" % _buttons())
	print("REPORT ", name, " ", " | ".join(PackedStringArray(out)))
