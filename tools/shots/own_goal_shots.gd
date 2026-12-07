extends SceneTree

## Evidence capture for issue #936: an auto fixture marks its own goals.
##
## Settles a generated season, prints how many goals and own goals the save
## holds, and — for the first marked fixture — prints the report's `(OG)` line
## and the tagged defender's player match-by-match row. Also runs the
## match-report oracle over the settled save so the run proves the mark is
## lawful.
##
##   godot --headless --path . --script res://tools/shots/own_goal_shots.gd

const SEED := 9001
const DAYS := 6

func _init() -> void:
	MatchReportConstraints.assert_on_breach = false
	var built := LeagueSeason.create("Own Goal Evidence", "generated", "fixture_days", SEED,
		["PL"], false)
	if built == null:
		print("EXIT could not create a season")
		quit(1)
		return
	for i in range(DAYS):
		built.advance()
	var goals := 0
	var own := 0
	var shown := ""
	for fx in built.record.fixtures.all():
		if str(fx.get("status", "")) != "played":
			continue
		for e in built.record.report.events(str(fx["id"])):
			if str(e.get("kind", "")) != "goal":
				continue
			goals += 1
			if int(e.get("own_goal", 0)) == 1:
				own += 1
				if shown == "":
					shown = str(fx["id"])
	print("EVIDENCE goals=%d own=%d" % [goals, own])
	if shown != "":
		_report(built, shown)
	var report := MatchReportConstraints.scan("report")
	var clips := MatchReportConstraints.scan("clips")
	print("ORACLE report_ok=%s clips_ok=%s" % [str(report.get("ok", false)),
		str(clips.get("ok", false))])
	if not bool(report.get("ok", false)):
		print("REPORT BREACHES ", JSON.stringify(report.get("breaches")))
	if not bool(clips.get("ok", false)):
		print("CLIP BREACHES ", JSON.stringify(clips.get("breaches")))
	built.close()
	quit(0)

func _report(season: LeagueSeason, fixture_id: String) -> void:
	var report := season.report(fixture_id)
	for row in LeagueRoundup.sides(report).values():
		for e in row:
			print("LINE %s" % LeagueRoundup.line(e))
	for e in season.record.report.events(fixture_id):
		if int(e.get("own_goal", 0)) != 1:
			continue
		var player_id := str(e.get("player_id", ""))
		var player := PLRepository.shared().player(player_id)
		var club_id := str(player.get("club_id", ""))
		if club_id == "":
			continue
		print("PLAYER %s" % str(player.get("name", "")))
		for fx in LeagueLedger.player_events(player_id, club_id, 10):
			if str(fx["fixture_id"]) != fixture_id:
				continue
			print("PART %s" % WikiPlayerLog.parts(fx["events"]))
			break
		break
