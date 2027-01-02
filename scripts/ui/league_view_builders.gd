class_name LeagueViewBuilders
extends RefCounted


static var BUILDERS := {
	"hub": Callable(LeagueViewBuilders, "hub"),
	"wizard": Callable(LeagueViewBuilders, "wizard"),
	"setup": Callable(LeagueViewPageBuilders, "setup"),
	"place": Callable(LeaguePlaceView, "build"),
	"load": Callable(LeagueViewBuilders, "load"),
	"table": Callable(LeagueViewPageBuilders, "table"),
	"detail": Callable(LeagueDetailView, "build"),
	"calendar": Callable(LeagueViewPageBuilders, "calendar"),
	"report": Callable(LeagueViewPageBuilders, "report"),
	"podium": Callable(LeagueViewPageBuilders, "podium"),
	"system": Callable(LeagueViewPageBuilders, "system"),
	"stats": Callable(LeagueViewPageBuilders, "stats"),
	"interest": Callable(LeagueViewPageBuilders, "interest"),
	"interest_news": Callable(LeagueViewPageBuilders, "interest_news"),
	"pulse": Callable(LeaguePulseView, "page"),
	"player_interest": Callable(LeagueViewPageBuilders, "player_interest"),
	"player_brief": Callable(LeagueViewPageBuilders, "player_brief"),
	"cups": Callable(LeagueViewPageBuilders, "cups"),
	"friendly": Callable(LeagueViewPageBuilders, "friendly"),
	"cup": Callable(LeagueViewPageBuilders, "cup"),
	"cup_draw": Callable(LeagueViewPageBuilders, "cup_draw"),
	"market_hub": Callable(LeagueViewClubBuilders, "market_hub"),
	"market_deal": Callable(LeagueViewClubBuilders, "market_deal"),
	"market_war": Callable(LeagueViewClubBuilders, "market_war"),
	"market_news": Callable(LeagueViewClubBuilders, "market_news"),
	"news_hub": Callable(LeagueViewPageBuilders, "news_hub"),
	"news_article": Callable(LeagueViewPageBuilders, "news_article"),
	"networks": Callable(LeagueViewClubBuilders, "market_networks"),
	"jobs": Callable(LeagueViewClubBuilders, "jobs"),
	"job": Callable(LeagueViewClubBuilders, "job"),
	"job_pick": Callable(LeagueViewClubBuilders, "job_pick"),
	"europe_hub": Callable(LeagueViewClubBuilders, "europe_hub"),
	"europe_stage": Callable(LeagueViewClubBuilders, "europe_stage"),
	"europe_draw": Callable(LeagueViewClubBuilders, "europe_draw"),
	"conmebol_hub": Callable(LeagueViewClubBuilders, "conmebol_hub"),
	"conmebol_stage": Callable(LeagueViewClubBuilders, "conmebol_stage"),
	"afc_hub": Callable(LeagueViewClubBuilders, "afc_hub"),
	"afc_stage": Callable(LeagueViewClubBuilders, "afc_stage"),
	"rules": Callable(LeagueViewBuilders, "rules"),
}


static func context(screen: Object) -> Dictionary:
	var season: LeagueSeason = screen.season
	var rules: Dictionary = season.rules if season != null else LeagueRules.defaults()
	var state: Dictionary = season.state() if season != null else {"rules": rules}
	return {"season": season, "rules": rules, "state": state}


static func hub(screen: Object) -> Dictionary:
	var ctx := context(screen)
	var season: LeagueSeason = ctx["season"]
	var state: Dictionary = ctx["state"]
	var view: Dictionary = state.duplicate()
	view["touch"] = bool(screen.touch)
	if season != null:
		var date := str(state.get("date", ""))
		var stories := MatchStorylines.day(date)
		var plan: Array = season.plan()
		var save: LeagueSave = season.save
		var marks := LeagueInterestMark.set_of(state.get("interests", []))
		var full_rows: Array = []
		var fast_rows: Array = []
		for item in plan:
			var fx: Dictionary = item
			var entry: Dictionary = (stories.get("entries", {}) as Dictionary).get(
				str(fx.get("id", "")), {})
			fx["storyline_cue"] = ""
			fx["storyline_cue_compact"] = ""
			if not entry.is_empty():
				fx["storyline_tag"] = str(entry.get("tag", ""))
				fx["storyline_hook"] = str(entry.get("hook", ""))
				fx["storyline_cue"] = MatchStoryCopy.row_cue(entry, false)
				fx["storyline_cue_compact"] = MatchStoryCopy.row_cue(entry, true)
			var detail := save.detail_of(str(fx.get("competition_id", ""))) \
				if save != null else "full"
			var auto_full: bool = detail == "fast" and (int(fx.get("watched", 0)) == 1 \
				or LeagueInterestMark.follows(marks, fx))
			fx["detail"] = detail
			fx["auto_full"] = auto_full
			if detail != "fast" or auto_full:
				full_rows.append(fx)
			else:
				fast_rows.append(fx)
		view["plan"] = full_rows + fast_rows
		view["storylines"] = stories
		view["can_suggest"] = bool(stories.get("has_suggestions", false))
		view["settling"] = season.finishing
		var club_notice := CustomClubLoadCheck.drift_notice(
			CustomClubLoadCheck.drift_for(season.save))
		var comp_notice := CustomCompetitionLoadCheck.drift_notice(
			CustomCompetitionLoadCheck.drift_for(season.save))
		view["drift_notice"] = club_notice if comp_notice == "" else (
			comp_notice if club_notice == "" else club_notice + " " + comp_notice)
		if str(screen.get_meta("suggest_date", "")) != date:
			screen.set_meta("suggest_notice", "")
			screen.set_meta("suggest_date", date)
		view["suggest_notice"] = str(screen.get_meta("suggest_notice", ""))
	else:
		view["plan"] = []
		view["storylines"] = {}
	LeagueHubFilters.sync(screen.state, str(state.get("date", "")))
	view["filters"] = screen.state.hub_filter
	view["scope"] = str(screen.state.get_meta("hub_scope", ""))
	view["hub_scroll"] = float(screen.state.hub_scroll)
	var doors := LeagueCompDoors.doors(screen)
	for raw in view.get("plan", []):
		var fx: Dictionary = raw
		fx["comp_door"] = str(doors.get(str(fx.get("competition_id", "")), ""))
	return view


static func wizard(screen: Object) -> Dictionary:
	var job = screen.get("busy_job")
	var step := str((job as LeagueBusyJob).label) if job is LeagueBusyJob else ""
	screen.state.wizard["busy_step"] = step
	var wiz: Dictionary = screen.state.wizard.duplicate()
	wiz["busy_step"] = step
	wiz["focus"] = str(screen.focus.kind)
	wiz["touch"] = bool(screen.touch)
	wiz["cup_countries"] = LeagueWizardActions.cup_countries(screen)
	wiz["cups_on"] = LeagueWizardActions.cups_on(screen)
	wiz["custom_rows"] = LeagueWizardCustom.rows(wiz)
	wiz["custom_warnings"] = LeagueWizardCustom.warnings(wiz)
	wiz["custom_selected"] = LeagueWizardCustom.selected_ids(wiz)
	wiz["custom_club_count"] = int(wiz.get("custom_club_count", 0))
	var placements: Variant = wiz.get("placements", [])
	wiz["placement_count"] = (placements as Array).size() if placements is Array else 0
	return wiz


static func load(screen: Object) -> Dictionary:
	return {"saves": screen.state.saves, "touch": bool(screen.touch),
		"error": str(screen.state.load_error)}


static func rules(screen: Object) -> Dictionary:
	return screen.sheets.rules.view(screen)
