extends SceneTree

## Evidence capture for the calendar's mixed-competition day marks (#1049).
##
## Boots the real game, opens a generated Premier League season with the English
## cups and UEFA on, picks the first day that carries more than one competition
## and prints every day mark and the month-line legend before saving the frame.
## Run once per window size under review:
##
##   xvfb-run -a -s "-screen 0 1600x900x24" godot --path . \
##     --rendering-driver opengl3 --resolution 1600x900 \
##     --script res://tools/calendar_marks_shots.gd

const SEED := 1049

var scene = null

var league: LeagueHost = null

var screen: LeagueScreen = null


func _initialize() -> void:
	scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await _frames(3)
	scene.menus.close()
	await _frames(2)
	league = scene.menus.league
	var season := LeagueSeason.create("Calendar Marks Evidence", "generated", "fixture_days",
		SEED, ["PL"], true, ["England"], true)
	if season == null:
		print("SKIP no season")
		quit()
		return
	league.show_season(season)
	await _frames(3)
	LeagueDoors.open_calendar(league.screen)
	await _frames(4)
	screen = league.screen
	_open_mixed(screen)
	await _frames(4)
	_report()
	await _shot()
	league.close()
	await _frames(2)
	print("EXIT")
	quit()


func _open_mixed(s) -> void:
	var keys: Array = s.state.days_cache.keys()
	keys.sort()
	for date in keys:
		var by: Dictionary = (s.state.days_cache[date] as Dictionary).get("by_league", {})
		if by.size() > 1 and not LeagueCalendarBoard._cup_only(by):
			s.state.month = str(date).substr(0, 7)
			LeagueCalendar.pick(s, str(date))
			return
	print("SKIP no mixed day")


func _report() -> void:
	var vp: Vector2 = screen.design_vp()
	var view: Dictionary = LeagueView.build(screen)
	var fonts: Dictionary = UiChrome.fonts()
	var legend: Dictionary = LeagueCalendarView.legend_rect(vp, view, fonts)
	print("POSE vp=%s touch=%s month=%s day=%s" % [str(vp), str(screen.touch),
		str(view.get("month", "")), str(view.get("day", ""))])
	print("LEGEND %s" % str(legend.get("text", "(none)")))
	var board := screen.book.calendar.board
	for cell in board._cells:
		if not (cell["panel"] as Panel).visible:
			continue
		var text := ""
		for mark in (cell["marks"] as Array):
			if (mark as Label).visible:
				text += (mark as Label).text + " | "
		var count := cell["count"] as Label
		print("MARK day=%s count=%s marks=%s" % [(cell["day"] as Label).text,
			count.text if count.visible else "-", text.strip_edges()])


func _frames(count: int) -> void:
	for i in range(count):
		await process_frame


func _shot() -> void:
	await _frames(4)
	RenderingServer.force_draw(false)
	var tex: ViewportTexture = scene.get_viewport().get_texture()
	if tex == null:
		print("SHOT skipped (no renderer)")
		return
	var img: Image = tex.get_image()
	if img == null:
		print("SHOT skipped (no image)")
		return
	img.save_png("res://shots/calendar_marks_%dx%d.png" % [img.get_width(), img.get_height()])
	print("SHOT shots/calendar_marks_%dx%d.png %s" % [img.get_width(), img.get_height(),
		str(img.get_size())])
