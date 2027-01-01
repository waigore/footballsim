class_name LeagueViewPageBuilders
extends RefCounted


static func table(screen: Object) -> Dictionary:
	var ctx := LeagueViewBuilders.context(screen)
	return LeagueTableViewBuilder.build(screen, ctx["state"], ctx["rules"])


static func calendar(screen: Object) -> Dictionary:
	var ctx := LeagueViewBuilders.context(screen)
	var state: Dictionary = ctx["state"]
	var season: LeagueSeason = ctx["season"]
	var calendar := LeagueCalendarViewBuilder.build(screen, state, season)
	calendar["can_advance"] = LeagueCalendarView.can_advance(state,
		str(screen.state.day), season)
	calendar["advance_target"] = str(screen.state.advance_target)
	calendar["advance_notice"] = str(screen.state.advance_notice)
	calendar["advance"] = LeagueBusy.advance_state(screen)
	return calendar


static func report(screen: Object) -> Dictionary:
	var ctx := LeagueViewBuilders.context(screen)
	return LeagueReportView.build(screen, ctx["state"])


static func podium(screen: Object) -> Dictionary:
	var ctx := LeagueViewBuilders.context(screen)
	return LeaguePodiumView.build(screen, ctx["state"], ctx["rules"])


static func system(screen: Object) -> Dictionary:
	return LeagueSystemActions.view(screen)


static func stats(screen: Object) -> Dictionary:
	var ctx := LeagueViewBuilders.context(screen)
	return LeagueStatsView.build(screen, ctx["state"])


static func setup(screen: Object) -> Dictionary:
	var ctx := LeagueViewBuilders.context(screen)
	return LeagueSetupView.build(screen, ctx["state"], ctx["season"])


static func interest(screen: Object) -> Dictionary:
	var ctx := LeagueViewBuilders.context(screen)
	return LeagueInterestView.build(screen, ctx["state"], ctx["season"])


static func interest_news(screen: Object) -> Dictionary:
	var ctx := LeagueViewBuilders.context(screen)
	return LeagueInterestNewsView.build(screen, ctx["state"], ctx["season"])


static func news_hub(screen: Object) -> Dictionary:
	var ctx := LeagueViewBuilders.context(screen)
	return LeagueNewsHubView.build(screen, ctx["state"], ctx["season"])


static func news_article(screen: Object) -> Dictionary:
	var ctx := LeagueViewBuilders.context(screen)
	return LeagueNewsArticleView.build(screen, ctx["state"], ctx["season"])


static func player_interest(screen: Object) -> Dictionary:
	var ctx := LeagueViewBuilders.context(screen)
	return LeaguePlayerInterestView.build(screen, ctx["state"], ctx["season"])


static func player_brief(screen: Object) -> Dictionary:
	var ctx := LeagueViewBuilders.context(screen)
	return LeaguePlayerBriefView.build(screen, ctx["season"])


static func cups(screen: Object) -> Dictionary:
	var ctx := LeagueViewBuilders.context(screen)
	return {"cups": LeagueCupView.cups(screen.season),
		"preseason": LeagueFriendlyView.preseason(screen.season),
		"touch": bool(screen.touch),
		"name": str((ctx["state"] as Dictionary).get("name", ""))}


static func friendly(screen: Object) -> Dictionary:
	return LeagueFriendlyView.build(screen.season, str(screen.state.cup_focus),
		bool(screen.touch))


static func cup(screen: Object) -> Dictionary:
	return LeagueCupView.cup(screen.season, str(screen.state.cup_focus),
		str(screen.state.cups_round))


static func cup_draw(screen: Object) -> Dictionary:
	var drawn := LeagueCupView.draw(screen.season, str(screen.state.cup_focus),
		str(screen.state.cups_round))
	drawn["shown"] = int((screen.state.draw_state as Dictionary).get("shown", 0))
	drawn["touch"] = bool(screen.touch)
	return drawn
