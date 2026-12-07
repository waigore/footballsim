extends "res://tools/shots/harness.gd"

## Evidence capture for the calendar's weekday row over the filter chips (#901).
##
## Boots the real game, opens a generated season that runs the three European
## cups, opens the calendar and prints the chip row against every weekday
## letter before saving the frame. Run once per window size under review:
##
##   godot --path . --resolution 1600x900 --script res://tools/shots/calendar_chips_shots.gd
##   godot --path . --resolution 2560x1440 --script res://tools/shots/calendar_chips_shots.gd

const SEED := 9010

var league: LeagueHost = null

var screen: LeagueScreen = null

func _initialize() -> void:
	boot()
	await _frames(3)
	scene.menus.close()
	await _frames(2)
	league = scene.menus.league
	var season := LeagueSeason.create("Calendar Chips Evidence", "generated", "fixture_days",
		SEED, ["PL"], true, [], true)
	if season == null:
		print("SKIP no season")
		quit()
		return
	league.show_season(season)
	await _frames(3)
	LeagueDoors.open_calendar(league.screen)
	await _frames(4)
	screen = league.screen
	_report()
	await _shot_named("calendar_chips", func(img: Image) -> String: return "%s_%dx%d" % ["calendar_chips", img.get_width(), img.get_height()], 4)
	league.close()
	await _frames(2)
	print("EXIT")
	quit()

func _report() -> void:
	var vp: Vector2 = screen.design_vp()
	var view: Dictionary = LeagueView.build(screen)
	var board := screen.book.calendar.board
	var cells: Array = board._cells
	var first := Rect2()
	if not cells.is_empty():
		var panel := (cells[0] as Dictionary)["panel"] as Panel
		first = Rect2(panel.global_position, panel.size)
	print("POSE vp=%s touch=%s month=%s filters=%d first_cell=%s" % [str(vp),
		str(screen.touch), str(view.get("month", "")),
		(view.get("filters", []) as Array).size(), str(first)])
	for chip in LeagueCalendarView.chip_rects(vp, view):
		print("CHIP %s %s" % [str(chip["label"]), str(chip["rect"])])
	for i in range(7):
		var label := board._weekdays[i] as Label
		print("WEEKDAY %s ink=%s baseline=%.1f" % [label.text,
			str(Rect2(label.global_position, label.size)), label.position.y + label.size.y * 0.5])
