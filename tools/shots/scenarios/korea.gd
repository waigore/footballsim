extends RefCounted

## South Korea shot scenarios: one inner class per theme. `run.gd --theme <id>`
## instantiates `<id>` and awaits `_initialize`.


class korea_shots extends "res://tools/shots/scenarios/japan.gd".japan_shots:

	## Evidence capture for issue #2289: K League 1 and 2 on the calendar-year cycle —
	## wizard floor, hub, both tables (Asian bands, Final A / Final B divider before and
	## after the matchday-33 split), RULES (goals scored first, split, play-offs), the
	## Korea Cup, transfers in both windows, the pre-match foreign cap, the encyclopedia
	## registration and the podium with Asian places and both play-off rounds. Shares
	## the table, rules, cup and touch helpers of the Japan scenario.

	const KOREA_SEED := 2285

	func _initialize() -> void:
		DisplayServer.window_set_size(Vector2i(1600, 900))
		boot()
		await _frames(4)
		await _wizard()
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("Korea Evidence", "generated", "fixture_days",
			KOREA_SEED, ["KL1", "KL2"], true, ["South Korea"], true)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		_mark_where("KL1", "matchday <= 12")
		_mark_where("KL2", "matchday <= 12")
		_play_cup_round(season, "KORC")
		season.record.standings.recompute()
		league.show_season(season)
		var screen: LeagueScreen = league.screen
		await _frames(6)
		print("HUB competitions=%s season=%s" % [str(season.save.competition_ids()),
			season.save.season_label()])
		await _shot("korea_hub", 4)
		await _table(screen, season, "KL1", "korea_table_kl1")
		await _rules(screen, season, "KL1", "korea_rules_kl1")
		await _table(screen, season, "KL2", "korea_table_kl2")
		await _rules(screen, season, "KL2", "korea_rules_kl2")
		await _touch(true)
		await _table(screen, season, "KL1", "korea_phone_table_kl1")
		await _touch(false)
		await _back(screen, 1)
		await _korea_cup(screen, season)
		await _korea_windows(screen, season)
		await _korea_wiki(season)
		await _korea_prematch(league, season)
		await _split(league, season)
		await _korea_podium(league, season)
		print("EXIT season=", season.save.slug)
		var slug := season.save.slug
		league.close()
		await _frames(2)
		season.close()
		LeagueSaveCatalog.remove(slug)
		quit()

	func _korea_cup(screen: LeagueScreen, season: LeagueSeason) -> void:
		screen.click("nav:cups")
		await _frames(4)
		await _shot("korea_cups", 4)
		screen.click("cup:KORC")
		await _frames(4)
		var ids: Array = LeagueCup.rounds("KORC").map(
			func(row: Dictionary) -> String: return str(row.get("id", "")))
		print("CUP KORC rounds=%s" % str(ids))
		await _shot("korea_cup", 4)
		screen.click("cupbracket:KORC:%s" % str(ids[0]))
		await _frames(3)
		await _shot("korea_bracket", 4)
		await _back(screen, 2)
		screen.click("nav:cups")
		await _frames(3)
		await _touch(true)
		await _shot("korea_phone_cups", 4)
		await _touch(false)
		await _back(screen, 1)

	func _korea_windows(screen: LeagueScreen, season: LeagueSeason) -> void:
		var today := season.save.current_date()
		for day in ["2026-03-10", "2026-07-01"]:
			season.save.set_date(day)
			screen.click("nav:transfers")
			await _frames(4)
			print("WINDOWS day=%s KOR=%s" % [day, str(MarketWindows.state(day, "KOR"))])
			for item in screen.body.content:
				if str((item as Dictionary).get("id", "")) == "transfer:window:KOR":
					var rect: Rect2 = (item as Dictionary)["rect"]
					screen.body.scroll_to(maxf(rect.position.y - 300.0, 0.0))
			await _frames(3)
			await _shot("korea_transfers_" + day.substr(5, 2), 4)
			await _back(screen, 1)
		season.save.set_date(today)

	func _korea_wiki(season: LeagueSeason) -> void:
		var club := str(season.record.standings.table("KL1")[0]["club_id"])
		scene.wiki_host.open_page_over_league(WikiModel.TEAM, club)
		await _frames(5)
		print("REGISTRATION %s" % str(WikiRegistration.summary(club)))
		_scroll_to("REGISTRATION", 60.0)
		await _frames(3)
		await _shot("korea_wiki_team", 4)
		scene.wiki_host.close()
		await _frames(3)

	func _korea_prematch(league: LeagueHost, season: LeagueSeason) -> void:
		var fixture := PLDatabase.row("SELECT * FROM league_fixture WHERE competition_id = 'KL2' "
			+ "AND status <> 'played' ORDER BY kickoff, id LIMIT 1;")
		var today := season.save.current_date()
		season.save.set_date(str(fixture["kickoff"]))
		league.show_season(season)
		await _frames(2)
		var view := PreMatchModel.build(str(fixture["home_club_id"]),
			str(fixture["away_club_id"]), fixture, season)
		print("PREMATCH notice=%s" % str(view.get("floor_notice", "")))
		scene.prematch.ask(view, Callable(), Callable())
		await _frames(6)
		if scene.prematch.screen != null:
			scene.prematch.screen.settle()
		await _frames(3)
		await _shot("korea_prematch", 4)
		scene.prematch.close()
		await _frames(2)
		season.save.set_date(today)

	func _split(league: LeagueHost, season: LeagueSeason) -> void:
		_mark_where("KL1", "matchday <= 33")
		season.record.standings.recompute()
		print("SPLIT installed=%s lock=%s" % [str(LeagueSplits.maybe_apply_for(season, "KL1")),
			str(TwoBandSplit.locked(season.save, "KL1"))])
		season.record.standings.recompute()
		league.show_season(season)
		var screen: LeagueScreen = league.screen
		await _frames(6)
		await _table(screen, season, "KL1", "korea_table_kl1_split")
		await _touch(true)
		await _table(screen, season, "KL1", "korea_phone_table_kl1_split")
		await _touch(false)
		await _back(screen, 1)

	func _korea_podium(league: LeagueHost, season: LeagueSeason) -> void:
		_crown(season, "KORC")
		print("CROWN KORC winner=%s" % LeagueCupState.winner("KORC"))
		for row in PLDatabase.rows("SELECT DISTINCT competition_id FROM league_fixture "
				+ "WHERE status <> 'played';"):
			_mark_where(str(row["competition_id"]), "1 = 1")
		season.record.standings.recompute()
		season.save.set_status("complete")
		season.save.reload()
		league.show_season(season, true)
		await _frames(8)
		var summary := season.summary()
		print("PODIUM asia=%s playoff=%s" % [str(summary.get("asia", [])),
			str((summary.get("playoffs", {}) as Dictionary).get("KL2", {}))])
		await _shot("korea_podium", 6)
		var screen: LeagueScreen = league.screen
		screen.body.scroll_to(screen.body.max_scroll())
		await _frames(3)
		await _shot("korea_podium_playoff", 6)
		await _touch(true)
		await _shot("korea_phone_podium", 6)
		await _touch(false)

	func _wizard() -> void:
		var league: LeagueHost = scene.menus.league
		league.open_wizard()
		await _frames(4)
		var screen: LeagueScreen = league.screen
		for country in LeagueWizardActions.floors_of(screen).keys():
			LeagueWizardActions.set_floor(screen, str(country),
				"KL2" if str(country) == "South Korea" else "")
		LeagueWizardActions.open_floor(screen, "South Korea")
		await _frames(3)
		for item in screen.buttons:
			if str(item.get("id", "")) == "wfloor:South Korea":
				screen.body.scroll_to(maxf((item["rect"] as Rect2).position.y - 180.0, 0.0))
		await _frames(3)
		print("WIZARD floors=%s" % str(LeagueWizardActions.competitions_of(screen)))
		await _shot("korea_wizard", 4)
		league.close()
		await _frames(3)
