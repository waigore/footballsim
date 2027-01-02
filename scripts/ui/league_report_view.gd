class_name LeagueReportView
extends RefCounted


const SUMMARY_NOTE := (
	"Summary-only result (Fast Sim) — no match events or goal clips recorded. "
	+ "Follow a club or mark Watch to run future fixtures in Full detail."
)


static func build(screen: Object, state: Dictionary) -> Dictionary:
	if not (screen.state.roundup as Array).is_empty():
		return _roundup(screen, state)
	return _card(screen, state)


static func _roundup(screen: Object, state: Dictionary) -> Dictionary:
	var stories := MatchStorylines.roundup(screen.state.roundup)
	var doors := LeagueCompDoors.doors(screen)
	var reports: Array = []
	var first: Dictionary = screen.state.roundup[0]
	var day := str(first["fixture"]["kickoff"]) if first.has("fixture") else ""
	var last := day
	for raw in screen.state.roundup:
		var report: Dictionary = (raw as Dictionary).duplicate(true)
		var fx: Dictionary = report.get("fixture", {})
		fx["comp_door"] = str(doors.get(str(fx.get("competition_id", "")), ""))
		var kick := str(fx.get("kickoff", ""))
		if kick > last:
			last = kick
		var entry: Dictionary = (stories.get("entries", {}) as Dictionary).get(
			str(fx.get("id", "")), {})
		fx["storyline_cue"] = ""
		fx["storyline_cue_compact"] = ""
		if not entry.is_empty():
			fx["storyline_tag"] = str(entry.get("tag", ""))
			fx["storyline_hook"] = str(entry.get("hook", ""))
			fx["storyline_cue"] = MatchStoryCopy.row_cue(entry, false)
			fx["storyline_cue_compact"] = MatchStoryCopy.row_cue(entry, true)
		report["fixture"] = fx
		reports.append(report)
	return {"roundup": reports, "storylines": stories,
		"interests": state.get("interests", []),
		"player_interests": state.get("player_interests", []),
		"filters": screen.state.report_filter, "day": day, "day_end": last,
		"touch": bool(screen.touch)}


static func day_caption(day: String, day_end: String) -> String:
	var first := FixtureCalendar.day_label(day)
	var last := FixtureCalendar.day_label(day_end)
	if first == "" or last == "" or last == first:
		return first
	var a := first.split("/")
	var b := last.split("/")
	if a.size() == 3 and b.size() == 3 and a[1] == b[1] and a[2] == b[2]:
		return "%s–%s %s %s" % [a[0], b[0], b[1], b[2]]
	return "%s – %s" % [first, last]


static func _card(screen: Object, state: Dictionary) -> Dictionary:
	var card: Dictionary = screen.state.report
	var fx: Dictionary = card.get("fixture", {})
	var events: Array = card.get("events", [])
	var summary := int(fx.get("summary_only", 0)) == 1
	var story := {} if summary else MatchStorylines.story(fx, events)
	var caption := ""
	var note := ""
	if summary:
		caption = str(card.get("summary_caption", ""))
		if caption == "":
			caption = LeagueSeasonReport.SUMMARY_CATCHUP
		note = SUMMARY_NOTE
	return {
		"fixture": fx, "events": [] if summary else events,
		"highlights": [] if summary else card.get("highlights", []),
		"day": str(fx.get("kickoff", "")),
		"match_story": story,
		"interests": state.get("interests", []),
		"player_interests": state.get("player_interests", []),
		"touch": bool(screen.touch),
		"clip_loading": bool(screen.clip_loading),
		"summary_only": summary,
		"summary_caption": caption,
		"summary_note": note,
	}
