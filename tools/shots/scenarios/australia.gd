extends RefCounted

## Australia shot scenarios: one inner class per theme. `run.gd --theme <id>`
## instantiates `<id>` and awaits `_initialize`.


class australia_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for issues #2260 / #2261: the A-League on its own cycle —
	## wizard floor, hub, ladder bands, RULES ladder, Australia Cup with its neutral
	## final, transfers, the FINALS door and sheet, the Premiers/Champions podium with
	## Asian places, and the encyclopedia visa, roster and salary-cap rules.

	const SEED := 2257

	func _initialize() -> void:
		DisplayServer.window_set_size(Vector2i(1600, 900))
		boot()
		await _frames(4)
		await _wizard()
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("Australia Evidence", "generated", "fixture_days", SEED,
			["ALM"], true, ["Australia"], true)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		_mark_where("ALM", "matchday <= 10")
		season.record.standings.recompute()
		league.show_season(season)
		var screen: LeagueScreen = league.screen
		await _frames(6)
		print("HUB competitions=%s" % str(season.save.competition_ids()))
		await _shot("australia_hub", 4)
		await _table(screen, season, "australia_table")
		screen.click("rules:open")
		await _frames(3)
		var described: Dictionary = CompetitionProjectionRules.describe(season, "ALM")
		print("RULES chain=%s notes=%s" % [str(described.get("tiebreakers", [])),
			str(described.get("notes", []))])
		await _shot("australia_rules", 4)
		await _back(screen, 2)
		await _cups(screen, season)
		print("WINDOWS day=%s AUS=%s" % [season.save.current_date(),
			str(MarketWindows.state(season.save.current_date(), "AUS"))])
		screen.click("nav:transfers")
		await _frames(4)
		await _shot("australia_transfers", 4)
		var summer := season.save.current_date()
		season.save.set_date("2027-01-20")
		screen.refresh()
		await _frames(3)
		print("WINDOWS day=2027-01-20 AUS=%s" % str(MarketWindows.state("2027-01-20", "AUS")))
		await _shot("australia_transfers_winter", 4)
		season.save.set_date(summer)
		await _back(screen, 1)
		await _finals(league, season)
		await _encyclopedia(season)
		print("EXIT season=", season.save.slug)
		var slug := season.save.slug
		league.close()
		await _frames(2)
		season.close()
		LeagueSaveCatalog.remove(slug)
		quit()

	func _table(screen: LeagueScreen, season: LeagueSeason, shot: String) -> void:
		screen.click("table")
		await _frames(3)
		screen.click("tbl:league:ALM")
		await _frames(3)
		var rules := season.save.rules_for("ALM")
		print("TABLE bands=%s labels=%s" % [str(LeagueTableChrome.bands_for(rules)),
			str(LeagueTableChrome.labels_for(LeagueTableChrome.bands_for(rules), true))])
		await _shot(shot, 4)

	func _cups(screen: LeagueScreen, season: LeagueSeason) -> void:
		screen.click("nav:cups")
		await _frames(4)
		print("CUPS %s" % str(LeagueCupActive.ids(season.save)))
		await _shot("australia_cups", 4)
		screen.click("cup:AUC")
		await _frames(4)
		var rounds := LeagueCup.rounds("AUC")
		var last := str((rounds[rounds.size() - 1] as Dictionary).get("id", "")) \
			if not rounds.is_empty() else ""
		print("AUC rounds=%d final=%s venue=%s" % [rounds.size(), last,
			CupHosting.venue_for("AUC", last)])
		screen.click("cupbracket:AUC:%s" % last)
		await _frames(3)
		await _shot("australia_cup_final", 4)
		await _back(screen, 2)

	func _finals(league: LeagueHost, season: LeagueSeason) -> void:
		_mark_where("ALM", "1 = 1")
		season.record.standings.recompute()
		print("FINALS installed=%s" % str(LeagueSplits.maybe_apply_for(season, "ALM")))
		var played := 0
		for _guard in range(12):
			var fx := PLDatabase.row("SELECT id FROM league_fixture WHERE competition_id = 'ALM' "
				+ "AND stage LIKE 'FINALS_%' AND status <> 'played' ORDER BY kickoff, id LIMIT 1;")
			if fx.is_empty():
				break
			season.watching_fixture = str(fx["id"])
			LeagueSeasonWatch.settle_as_auto(season, str(fx["id"]))
			played += 1
		season.watching_fixture = ""
		print("FINALS played=%d honours=%s" % [played,
			str(LeagueFinalsSeries.honours(season.save, "ALM"))])
		league.show_season(season)
		var screen: LeagueScreen = league.screen
		await _frames(6)
		await _table(screen, season, "australia_table_finals_door")
		screen.click("cupbracket:ALM")
		await _frames(4)
		await _shot("australia_finals_sheet", 4)
		await _back(screen, 2)
		await _touch(true)
		await _table(screen, season, "australia_phone_table")
		await _back(screen, 2)
		await _touch(false)
		for row in PLDatabase.rows("SELECT DISTINCT competition_id FROM league_fixture "
				+ "WHERE status <> 'played';"):
			_mark_where(str(row["competition_id"]), "1 = 1")
		season.record.standings.recompute()
		season.save.set_status("complete")
		season.save.reload()
		league.show_season(season, true)
		await _frames(8)
		var summary := season.summary()
		print("PODIUM premiers=%s champions=%s asia=%s" % [str(summary.get("premiers", {})),
			str(summary.get("champions", {})), str(summary.get("asia", []))])
		await _shot("australia_podium", 6)
		await _touch(true)
		await _shot("australia_phone_podium", 6)
		await _touch(false)

	func _encyclopedia(season: LeagueSeason) -> void:
		var club := str(season.record.standings.table("ALM")[0]["club_id"])
		scene.wiki_host.open_page_over_league(WikiModel.LEAGUE, "ALM")
		await _frames(5)
		_scroll_to("PREMIERS AND CHAMPIONS", 60.0)
		await _frames(3)
		print("HONOURS league=%s" % str(WikiFinalsHonours.league_blocks("ALM")))
		await _shot("australia_wiki_league", 4)
		var champions := str(PLDatabase.row("SELECT winner_club_id FROM cup_tie WHERE "
			+ "competition_id = 'ALM' AND round_id = 'FINALS_GF';").get("winner_club_id", club))
		scene.wiki_host.open_page_over_league(WikiModel.TEAM, champions)
		await _frames(5)
		_scroll_to("HONOURS", 60.0)
		await _frames(3)
		await _shot("australia_wiki_club_honours", 4)
		scene.wiki_host.open_page_over_league(WikiModel.TEAM, club)
		await _frames(5)
		var registration := WikiRegistration.summary(club)
		print("REGISTRATION %s" % str(registration))
		_scroll_to("REGISTRATION", 60.0)
		await _frames(3)
		await _shot("australia_wiki_team", 4)
		scene.wiki_host.open_page_over_league(WikiModel.PLAYER, str(registration.get("marquee", "")))
		await _frames(5)
		_scroll_to("CONTRACT", 60.0)
		await _frames(3)
		await _shot("australia_wiki_player", 4)

	func _scroll_to(section: String, offset: float) -> void:
		var screen = scene.wiki_host.screen
		if screen == null or screen.body == null:
			return
		screen.body.touch = screen.touch
		for row in screen.body.rows():
			if str(row.get("k", "")) != "section" or str(row.get("text", "")) != section:
				continue
			var rect: Rect2 = row.get("rect", Rect2())
			screen.body.scroll_to(maxf(rect.position.y - offset, 0.0))
			break

	func _touch(on: bool) -> void:
		var vp: Vector2 = scene.get_viewport().get_visible_rect().size
		scene.touch = on
		scene.dev.ui_scale = maxf(vp.y / 411.0, 1.0) if on else 0.0
		scene._sync_overlay_scale()
		await _frames(2)
		var league: LeagueHost = scene.menus.league
		if league.screen != null and league.screen.is_open():
			league.sync(Transform2D.IDENTITY.scaled(Vector2(scene.chrome_scale, scene.chrome_scale)),
				scene.chrome_scale, scene.touch)
			league.screen.refresh()
		await _frames(2)

	func _back(screen: LeagueScreen, times: int) -> void:
		for _i in range(times):
			screen.click("back")
			LeagueBusy.tick(screen)
			await _frames(2)

	func _mark_where(competition_id: String, where: String) -> void:
		for row in PLDatabase.rows("SELECT id, home_club_id FROM league_fixture "
				+ "WHERE competition_id = ? AND " + where + " AND status <> 'played' "
				+ "AND stage NOT LIKE 'FINALS_%' ORDER BY id;", [competition_id]):
			var key := abs(hash(str(row["id"]) + str(row.get("home_club_id", ""))))
			PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = ?, "
				+ "away_goals = ? WHERE id = ?;", [key % 4, (key % 5) % 3, str(row["id"])])

	func _wizard() -> void:
		var league: LeagueHost = scene.menus.league
		league.open_wizard()
		await _frames(4)
		var screen: LeagueScreen = league.screen
		for country in LeagueWizardActions.floors_of(screen).keys():
			if str(country) != "Australia":
				LeagueWizardActions.set_floor(screen, str(country), "")
		LeagueWizardActions.set_floor(screen, "Australia", "ALM")
		LeagueWizardActions.open_floor(screen, "Australia")
		await _frames(3)
		for item in screen.buttons:
			if str(item.get("id", "")) != "wfloor:Australia":
				continue
			var rect: Rect2 = item["rect"]
			screen.body.scroll_to(maxf(rect.position.y - 180.0, 0.0))
			break
		await _frames(3)
		print("WIZARD floors=%s" % str(LeagueWizardActions.competitions_of(screen)))
		await _shot("australia_wizard", 4)
		league.close()
		await _frames(3)
