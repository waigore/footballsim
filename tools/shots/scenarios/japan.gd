extends RefCounted

## Japan shot scenarios: one inner class per theme. `run.gd --theme <id>`
## instantiates `<id>` and awaits `_initialize`.


class japan_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for issue #2284: J1 and J2 on the June rollover —
	## wizard floor, hub, both tables, J1 and J2 RULES (Asian bands, winter break,
	## play-off), the Emperor's and Levain Cups, transfers in both windows, the
	## J2 play-off on the podium, and the encyclopedia matchday foreign cap.

	const SEED := 2279

	func _initialize() -> void:
		DisplayServer.window_set_size(Vector2i(1600, 900))
		boot()
		await _frames(4)
		await _wizard()
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("Japan Evidence", "generated", "fixture_days", SEED,
			["J1L", "J2L"], true, ["Japan"], true)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		_mark_where("J1L", "matchday <= 12")
		_mark_where("J2L", "matchday <= 12")
		_play_cup_round(season, "EMPC")
		_play_cup_round(season, "LEVC")
		season.record.standings.recompute()
		league.show_season(season)
		var screen: LeagueScreen = league.screen
		await _frames(6)
		print("HUB competitions=%s" % str(season.save.competition_ids()))
		await _shot("japan_hub", 4)
		await _table(screen, season, "J1L", "japan_table_j1")
		await _rules(screen, season, "J1L", "japan_rules_j1")
		await _table(screen, season, "J2L", "japan_table_j2")
		await _rules(screen, season, "J2L", "japan_rules_j2")
		await _touch(true)
		await _table(screen, season, "J1L", "japan_phone_table_j1")
		await _touch(false)
		await _back(screen, 1)
		await _cups(screen, season)
		await _windows(screen, season)
		await _encyclopedia(season)
		await _prematch(league, season)
		await _finish(league, season)
		print("EXIT season=", season.save.slug)
		var slug := season.save.slug
		league.close()
		await _frames(2)
		season.close()
		LeagueSaveCatalog.remove(slug)
		quit()

	func _table(screen: LeagueScreen, season: LeagueSeason, competition_id: String,
			shot: String) -> void:
		if screen.mode != LeagueScreen.MODE_TABLE:
			screen.click("table")
			await _frames(3)
		screen.click("tbl:league:%s" % competition_id)
		await _frames(3)
		var rules := season.save.rules_for(competition_id)
		print("TABLE %s bands=%s labels=%s" % [competition_id,
			str(LeagueTableChrome.bands_for(rules)),
			str(LeagueTableChrome.labels_for(LeagueTableChrome.bands_for(rules), true))])
		await _shot(shot, 4)

	func _rules(screen: LeagueScreen, season: LeagueSeason, competition_id: String,
			shot: String) -> void:
		screen.click("rules:open")
		await _frames(3)
		var described: Dictionary = CompetitionProjectionRules.describe(season, competition_id)
		print("RULES %s chain=%s special=%s" % [competition_id,
			str(described.get("tiebreakers", [])), str(described.get("special", []))])
		await _shot(shot, 4)
		screen.body.scroll_to(screen.body.max_scroll())
		await _frames(3)
		await _shot(shot + "_notes", 4)
		await _back(screen, 1)

	func _cups(screen: LeagueScreen, season: LeagueSeason) -> void:
		screen.click("nav:cups")
		await _frames(4)
		print("CUPS %s" % str(LeagueCupActive.ids(season.save)))
		await _shot("japan_cups", 4)
		for cup in ["EMPC", "LEVC"]:
			screen.click("cup:%s" % cup)
			await _frames(4)
			var rounds := LeagueCup.rounds(cup)
			var ids: Array = []
			for row in rounds:
				ids.append(str((row as Dictionary).get("id", "")))
			print("CUP %s rounds=%s byes=%s" % [cup, str(ids),
				LeagueCupView.byes_line(season.save, cup)])
			await _shot("japan_cup_%s" % cup.to_lower(), 4)
			screen.click("cupbracket:%s:%s" % [cup, str(ids[0])])
			await _frames(3)
			await _shot("japan_bracket_%s" % cup.to_lower(), 4)
			await _back(screen, 2)
			screen.click("nav:cups")
			await _frames(3)
		await _touch(true)
		await _shot("japan_phone_cups", 4)
		await _touch(false)
		await _back(screen, 1)

	func _windows(screen: LeagueScreen, season: LeagueSeason) -> void:
		for day in ["2026-08-20", "2027-02-10"]:
			season.save.set_date(day)
			screen.click("nav:transfers")
			await _frames(4)
			print("WINDOWS day=%s JPN=%s" % [day, str(MarketWindows.state(day, "JPN"))])
			for window in MarketWindows.windows("2026-27", "JPN"):
				var row: Dictionary = window
				print("WINDOW JPN %s %s -> %s" % [str(row.get("id", "")),
					str(row.get("open", "")), str(row.get("close", ""))])
			for item in screen.buttons:
				var id := str(item.get("id", ""))
				if not id.begins_with("transfer:window:") or not (id.ends_with("JPN")
						or id.to_lower().ends_with("japan")):
					continue
				print("WINDOW ROW %s" % id)
				screen.body.scroll_to(maxf((item["rect"] as Rect2).position.y - 240.0, 0.0))
				break
			await _frames(3)
			await _shot("japan_transfers_%s" % day.substr(5, 2), 4)
			await _back(screen, 1)

	func _encyclopedia(season: LeagueSeason) -> void:
		var club := str(season.record.standings.table("J1L")[0]["club_id"])
		scene.wiki_host.open_page_over_league(WikiModel.TEAM, club)
		await _frames(5)
		print("REGISTRATION %s" % str(WikiRegistration.summary(club)))
		_scroll_to("REGISTRATION", 60.0)
		await _frames(3)
		await _shot("japan_wiki_team", 4)
		_scroll_to("SQUAD LIST", 60.0)
		await _frames(3)
		print("NATIONS %s" % str(WikiRegistration.nation_flags(club, "J1L")))
		await _shot("japan_wiki_squad_list", 4)
		scene.wiki_host.close()
		await _frames(3)

	func _prematch(league: LeagueHost, season: LeagueSeason) -> void:
		var fixture := PLDatabase.row("SELECT * FROM league_fixture WHERE competition_id = 'J1L' "
			+ "AND status <> 'played' ORDER BY kickoff, id LIMIT 1;")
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
		await _shot("japan_prematch", 4)
		scene.prematch.close()
		await _frames(2)

	func _finish(league: LeagueHost, season: LeagueSeason) -> void:
		for cup in ["EMPC", "LEVC"]:
			_crown(season, cup)
			print("CROWN %s winner=%s" % [cup, LeagueCupState.winner(cup)])
		for row in PLDatabase.rows("SELECT DISTINCT competition_id FROM league_fixture "
				+ "WHERE status <> 'played';"):
			_mark_where(str(row["competition_id"]), "1 = 1")
		season.record.standings.recompute()
		season.save.set_status("complete")
		season.save.reload()
		league.show_season(season, true)
		await _frames(8)
		var summary := season.summary()
		var playoffs: Variant = summary.get("playoffs", {})
		print("PODIUM playoff=%s" % str((playoffs as Dictionary).get("J2L", {})
			if playoffs is Dictionary else {}))
		await _shot("japan_podium", 6)
		var screen: LeagueScreen = league.screen
		screen.body.scroll_to(screen.body.max_scroll())
		await _frames(3)
		await _shot("japan_podium_playoff", 6)
		await _touch(true)
		screen.body.scroll_to(0.0)
		await _frames(3)
		await _shot("japan_phone_podium", 6)
		screen.body.scroll_to(screen.body.max_scroll())
		await _frames(3)
		await _shot("japan_phone_podium_end", 6)
		await _touch(false)

	func _crown(season: LeagueSeason, cup: String) -> void:
		for spec in LeagueCup.rounds(cup):
			var round_id := str((spec as Dictionary).get("id", ""))
			for _guard in range(30):
				if LeagueCupState.winner(cup) != "":
					return
				var fixtures := PLDatabase.rows("SELECT * FROM league_fixture "
					+ "WHERE competition_id = ? AND stage = ? AND status <> 'played' "
					+ "ORDER BY id, leg;", [cup, round_id])
				if fixtures.is_empty():
					if LeagueCup.round_complete(cup, round_id):
						break
					var pool: Array = LeagueCup.entrants(cup, round_id)
					if pool.size() < 2 or not LeagueCupState.draw_round(season, cup, round_id,
							pool):
						break
					continue
				for fx in fixtures:
					LeagueSeasonSim.fixture(season, fx)
				if LeagueCup.round_complete(cup, round_id):
					break

	func _play_cup_round(season: LeagueSeason, cup: String) -> void:
		var first := str((LeagueCup.rounds(cup)[0] as Dictionary).get("id", ""))
		for row in PLDatabase.rows("SELECT * FROM league_fixture WHERE competition_id = ? "
				+ "AND stage = ? AND status <> 'played' ORDER BY id, leg;", [cup, first]):
			LeagueSeasonSim.fixture(season, row)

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
				+ "ORDER BY id;", [competition_id]):
			var key := abs(hash(str(row["id"]) + str(row.get("home_club_id", ""))))
			PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = ?, "
				+ "away_goals = ? WHERE id = ?;", [key % 4, (key % 5) % 3, str(row["id"])])

	func _wizard() -> void:
		var league: LeagueHost = scene.menus.league
		league.open_wizard()
		await _frames(4)
		var screen: LeagueScreen = league.screen
		for country in LeagueWizardActions.floors_of(screen).keys():
			if str(country) != "Japan":
				LeagueWizardActions.set_floor(screen, str(country), "")
		LeagueWizardActions.set_floor(screen, "Japan", "J2L")
		LeagueWizardActions.open_floor(screen, "Japan")
		await _frames(3)
		for item in screen.buttons:
			if str(item.get("id", "")) != "wfloor:Japan":
				continue
			var rect: Rect2 = item["rect"]
			screen.body.scroll_to(maxf(rect.position.y - 180.0, 0.0))
			break
		await _frames(3)
		print("WIZARD floors=%s" % str(LeagueWizardActions.competitions_of(screen)))
		await _shot("japan_wizard", 4)
		league.close()
		await _frames(3)
