extends RefCounted

## market shot scenarios: the former per-theme drivers, one inner class
## each. `run.gd --theme <id>` instantiates `<id>` and awaits `_initialize`.


class deal_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the deal engine (#444): the player page's TRANSFER block
	## after one domestic move has been signed, at the desktop design space and at a
	## handset pose.
	##
	##   godot --path . --script res://tools/shots/run.gd -- --theme=deal_shots -- \
	##     --design=1600x900 --scale=1 --touch=0
	##   godot --path . --script res://tools/shots/run.gd -- --theme=deal_shots -- \
	##     --design=913x411 --scale=2 --touch=1


	const SEED := 4441
	const DATE := "2026-08-20"


	var design := Vector2i(1600, 900)
	var scale := 1
	var touch := false
	var tag := "desktop"

	func _initialize() -> void:
		_parse_args()
		tag = "phone" if touch else "desktop"
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = design * scale
		DisplayServer.window_set_size(design * scale)
		boot()
		await _frames(3)
		var season := LeagueSeason.create("Deal Evidence", "generated", "fixture_days", SEED,
			["PL"], false)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		var from := str(PLDatabase.row(
			"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 1;").get("id", ""))
		var to := str(PLDatabase.row(
			"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 1 OFFSET 1;").get(
			"id", ""))
		var player := str(PLDatabase.row(
			"SELECT id FROM player WHERE club_id = ? ORDER BY ovr DESC LIMIT 1;", [from]).get(
			"id", ""))
		var wage := int(MarketDealRecords.active_contract(player).get("wage", 5000))
		var terms := {"fee": 24_000_000, "wage": wage, "years": 4, "agent_fee": 1_200_000}
		var deal := MarketDeals.propose(season.save, from, to, player, terms, DATE)
		var agreed := MarketDeals.agree(str(deal.get("deal", "")), DATE)
		var done := MarketDeals.seal(str(deal.get("deal", "")), DATE)
		print("EXIT deal=", str(agreed.get("state", "")), " -> ", str(done.get("state", "")),
			" reason=", str(done.get("reason", "")))
		scene.menus.close()
		await _frames(3)
		scene.wiki_host.open_page(WikiModel.PLAYER, player)
		await _frames(5)
		var screen = scene.wiki_host.screen
		if screen != null and screen.body != null:
			screen.body.scroll_to(0.0)
			await _frames(2)
			for row in screen.body.rows():
				if str(row.get("k", "")) != "section" or str(row.get("text", "")) != "TRANSFER":
					continue
				var rect: Rect2 = row.get("rect", Rect2())
				screen.body.scroll_to(maxf(rect.position.y - 120.0, 0.0))
				break
			await _frames(3)
		await _shot("market_deals_%s" % tag)
		var slug := season.save.slug
		season.close()
		LeagueSaveCatalog.remove(slug)
		quit()

	func _parse_args() -> void:
		for raw: String in OS.get_cmdline_user_args():
			if raw.begins_with("--design="):
				var parts := raw.substr(9).split("x")
				design = Vector2i(int(parts[0]), int(parts[1]))
			elif raw.begins_with("--scale="):
				scale = maxi(int(raw.substr(8)), 1)
			elif raw == "--touch=1":
				touch = true

class finance_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the club page's finances block (#442): cash, the wage
	## bill against its budget, FFP headroom and the ledger tail, at the desktop
	## design space and at a handset pose.
	##
	##   xvfb-run -a godot --path . --script res://tools/shots/run.gd -- --theme=finance_shots -- \
	##     --design=1600x900 --scale=1 --touch=0
	##   xvfb-run -a godot --path . --script res://tools/shots/run.gd -- --theme=finance_shots -- \
	##     --design=913x411 --scale=2 --touch=1


	const SEED := 4421


	var design := Vector2i(1600, 900)
	var scale := 1
	var touch := false
	var tag := "desktop"
	var currency := "GBP"
	var restored := ""

	func _initialize() -> void:
		_parse_args()
		tag = "phone" if touch else "desktop"
		if currency != "GBP":
			tag = "%s_%s" % [tag, currency.to_lower()]
		Prefs._currency_cache = ""
		restored = Prefs.load_currency()
		Prefs.save_currency(currency)
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = design * scale
		DisplayServer.window_set_size(design * scale)
		boot()
		await _frames(3)
		var season := LeagueSeason.create("Finance Evidence", "generated", "fixture_days", SEED,
			["PL"], false)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		var club_id := str(PLDatabase.row(
			"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY name LIMIT 1;").get("id", ""))
		MarketFinanceFlows.month(season.save.current_date())
		MarketFinance.post_amortisation(club_id, season.save.current_date(), 40000000, 4, "")
		scene.menus.close()
		await _frames(3)
		scene.wiki_host.open_page(WikiModel.TEAM, club_id)
		await _frames(5)
		var screen = scene.wiki_host.screen
		if screen != null and screen.body != null:
			screen.body.scroll_to(0.0)
			for row in screen.body.rows():
				if str(row.get("k", "")) != "section" or str(row.get("text", "")) != "FINANCES":
					continue
				var rect: Rect2 = row.get("rect", Rect2())
				screen.body.scroll_to(maxf(rect.position.y - 120.0, 0.0))
				break
			await _frames(3)
		await _shot("market_finances_%s" % tag)
		print("EXIT ", tag, " club=", club_id, " cash=", MarketFinance.cash(club_id),
			" wage=", MarketFinance.annual_wages(club_id),
			" budget=", MarketFinance.wage_budget(club_id),
			" ffp=", MarketFinance.ffp_headroom(club_id))
		var slug := season.save.slug
		season.close()
		LeagueSaveCatalog.remove(slug)
		Prefs._currency_cache = ""
		Prefs.save_currency(restored if restored != "" else "GBP")
		quit()

	func _parse_args() -> void:
		for raw: String in OS.get_cmdline_user_args():
			if raw.begins_with("--design="):
				var parts := raw.substr(9).split("x")
				design = Vector2i(int(parts[0]), int(parts[1]))
			elif raw.begins_with("--scale="):
				scale = int(raw.substr(8))
			elif raw == "--touch=1":
				touch = true
			elif raw.begins_with("--currency="):
				currency = raw.substr(11).to_upper()

class ffp_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the club page's FFP headroom after #449: the FINANCES
	## block's rolling three-year headroom, at the desktop design space and a pose.
	##
	##   godot --path . --script res://tools/shots/run.gd -- --theme=ffp_shots --design=1600x900 --scale=1 --touch=0
	##   godot --path . --script res://tools/shots/run.gd -- --theme=ffp_shots --design=913x411 --scale=2 --touch=1


	const SEED := 4491


	var design := Vector2i(1600, 900)
	var scale := 1
	var touch := false
	var tag := "desktop"

	func _initialize() -> void:
		_parse_args()
		tag = "phone" if touch else "desktop"
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = design * scale
		DisplayServer.window_set_size(design * scale)
		boot()
		await _frames(3)
		var season := LeagueSeason.create("FFP Evidence", "generated", "fixture_days", SEED,
			["PL"], false)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		var club_id := str(PLDatabase.row(
			"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 1;").get("id", ""))
		for i in range(3):
			var date := FixtureCalendar.add_years(season.save.current_date(), i)
			MarketFinance.post(club_id, date, MarketFinance.KIND_COMMERCIAL,
				MarketFinance.revenue_base(club_id), "commercial")
			MarketFinance.post(club_id, date, MarketFinance.KIND_WAGE,
				-MarketFinance.annual_wages(club_id), "squad")
			MarketFinance.post_amortisation(club_id, date, 40000000, 4, "")
		PLRepository.shared().invalidate()
		scene.menus.close()
		await _frames(3)
		scene.wiki_host.open_page(WikiModel.TEAM, club_id)
		await _frames(5)
		_scroll_to("FINANCES", 120.0)
		await _frames(3)
		await _shot("market_ffp_%s" % tag)
		var measured := MarketFFPMeasure.measure(club_id)
		print("EXIT ", tag, " club=", club_id, " headroom=", MarketFFPMeasure.headroom(club_id),
			" sheet=", MarketFinance.ffp_headroom(club_id), " measure=", JSON.stringify(measured))
		var slug := season.save.slug
		season.close()
		LeagueSaveCatalog.remove(slug)
		quit()

	func _scroll_to(section: String, offset: float) -> void:
		var screen = scene.wiki_host.screen
		if screen == null or screen.body == null:
			return
		for row in screen.body.rows():
			if str(row.get("k", "")) != "section" or str(row.get("text", "")) != section:
				continue
			var rect: Rect2 = row.get("rect", Rect2())
			screen.body.scroll_to(maxf(rect.position.y - offset, 0.0))
			break

	func _parse_args() -> void:
		for raw: String in OS.get_cmdline_user_args():
			if raw.begins_with("--design="):
				var parts := raw.substr(9).split("x")
				design = Vector2i(int(parts[0]), int(parts[1]))
			elif raw.begins_with("--scale="):
				scale = int(raw.substr(8))
			elif raw == "--touch=1":
				touch = true

class ffp_sanctions_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for issue #775: FFP sanctions spell-out. Boots the real game,
	## builds a generated season, forces a club into breach and settles its points,
	## then shoots the transfer hub (affected screen: league-hub) and the club page's
	## FINANCES block with EMBARGO, PENDING and CLEAR PENDING (encyclopedia).
	##
	##   xvfb-run -a godot --path . --script res://tools/shots/run.gd -- --theme=ffp_sanctions_shots


	const SEED := 7751


	func _initialize() -> void:
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = Vector2i(1600, 900)
		DisplayServer.window_set_size(Vector2i(1600, 900))
		boot()
		await _frames(3)
		var season := LeagueSeason.create("FFP Sanction Evidence", "generated", "fixture_days", SEED,
			["PL"], false)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		var club_id := str(PLDatabase.row(
			"SELECT id FROM club WHERE competition_id = 'PL' AND stub = 0 ORDER BY id LIMIT 1;").get(
				"id", ""))
		scene.menus.league.show_season(season)
		await _frames(4)
		await _shot("issue-775-league-hub")
		season.save.set_season(1, "2027-28")
		PLDatabase.execute("DELETE FROM club_ledger WHERE club_id = ?;", [club_id])
		PLDatabase.execute(
			"INSERT INTO club_ledger (season_index, date, club_id, kind, amount, counterparty) "
			+ "VALUES (1, '2026-08-15', ?, 'amortisation', 200000000, 'breach');", [club_id])
		MarketFFPSanctions.settle(season.save, "2027-06-01")
		PLRepository.shared().invalidate()
		scene.wiki_host.open_page_over_league(WikiModel.TEAM, club_id)
		await _frames(5)
		_scroll_to("FINANCES", 120.0)
		await _frames(3)
		await _shot("issue-775-team-finances")
		print("EXIT club=", club_id, " embargo=", MarketFFPMeasure.embargoed(club_id),
			" pending=", MarketFFPSanctions.pending_points(club_id),
			" headroom=", MarketFFPMeasure.headroom(club_id))
		var slug := season.save.slug
		season.close()
		LeagueSaveCatalog.remove(slug)
		quit()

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

class loan_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the loan block (#445): the player page's LOAN section on
	## a signed loan at the desktop design space and at a handset pose.
	##
	##   godot --path . --script res://tools/shots/run.gd -- --theme=loan_shots --design=1600x900 --scale=1 --touch=0
	##   godot --path . --script res://tools/shots/run.gd -- --theme=loan_shots --design=913x411 --scale=2 --touch=1


	const SEED := 4451
	const DATE := "2026-08-20"


	var design := Vector2i(1600, 900)
	var scale := 1
	var touch := false
	var tag := "desktop"

	func _initialize() -> void:
		_parse_args()
		tag = "phone" if touch else "desktop"
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = design * scale
		DisplayServer.window_set_size(design * scale)
		boot()
		await _frames(3)
		var season := LeagueSeason.create("Loan Evidence", "generated", "fixture_days", SEED,
			["PL"], false)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		var parent := str(PLDatabase.row(
			"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 1;").get("id", ""))
		var loanee := str(PLDatabase.row(
			"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 1 OFFSET 1;").get(
			"id", ""))
		var player := str(PLDatabase.row(
			"SELECT id FROM player WHERE club_id = ? ORDER BY ovr DESC LIMIT 1;", [parent]).get(
			"id", ""))
		var wage := int(MarketDealRecords.active_contract(player).get("wage", 5000))
		var proposed := MarketLoans.propose(season.save, parent, loanee, player, {
			"wage": wage, "wage_loanee": wage / 2, "start_date": DATE, "end_date": "2027-05-31",
			"option_kind": "obligation", "buy_fee": 24_000_000,
			"trigger_kind": "appearances_n", "trigger_value": "20"}, DATE)
		var sealed := MarketLoans.seal(str(proposed.get("loan", "")), DATE)
		print("EXIT loan=", str(sealed.get("state", "")), " player=", player)
		scene.menus.close()
		await _frames(3)
		scene.wiki_host.open_page(WikiModel.PLAYER, player)
		await _frames(5)
		var screen = scene.wiki_host.screen
		if screen != null and screen.body != null:
			screen.body.scroll_to(0.0)
			await _frames(2)
			for row in screen.body.rows():
				if str(row.get("k", "")) != "section" or str(row.get("text", "")) != "LOAN":
					continue
				var rect: Rect2 = row.get("rect", Rect2())
				screen.body.scroll_to(maxf(rect.position.y - 120.0, 0.0))
				break
			await _frames(3)
		await _shot("market_loans_%s" % tag)
		var slug := season.save.slug
		season.close()
		LeagueSaveCatalog.remove(slug)
		quit()

	func _parse_args() -> void:
		for raw: String in OS.get_cmdline_user_args():
			if raw.begins_with("--design="):
				var parts := raw.substr(9).split("x")
				design = Vector2i(int(parts[0]), int(parts[1]))
			elif raw.begins_with("--scale="):
				scale = maxi(int(raw.substr(8)), 1)
			elif raw == "--touch=1":
				touch = true

class market_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the season rollover (#440): the finished season's podium
	## with NEW SEASON, and the hub that door opens on season two.
	##
	## The window is sized to the design space times the scale, with the stretch mode
	## switched off before the scene boots — a plain `--resolution` is mapped onto the
	## project's base viewport. Run on a display; a headless run has no frame.
	##
	##   xvfb-run -a godot --path . --script res://tools/shots/run.gd -- --theme=market_shots -- \
	##     --design=1600x900 --scale=1 --touch=0
	##   xvfb-run -a godot --path . --script res://tools/shots/run.gd -- --theme=market_shots -- \
	##     --design=913x411 --scale=2 --touch=1


	const SEED := 4401


	var design := Vector2i(1600, 900)
	var scale := 1
	var touch := false
	var tag := "desktop"

	func _initialize() -> void:
		_parse_args()
		tag = "phone" if touch else "desktop"
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = design * scale
		DisplayServer.window_set_size(design * scale)
		boot()
		await _frames(3)
		var league: LeagueHost = scene.menus.league
		var season := LeagueSeason.create("Rollover Evidence", "generated", "fixture_days", SEED,
			["PL"], true)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		_finish(season)
		league.show_season(season, true)
		_pose(league)
		await _shot("season_rollover_podium_%s" % tag)
		var before := "%s %s" % [season.save.season_label(), season.save.current_date()]
		league.screen.click("season:new")
		_pose(league)
		await _frames(8)
		await _shot("season_rollover_hub_%s" % tag)
		print("EXIT ", tag, " from=", before, " label=", season.save.season_label(),
			" index=", season.save.season_index(), " date=", season.save.current_date(),
			" unplayed=", season.record.fixtures.unplayed())
		var slug := season.save.slug
		season.close()
		LeagueSaveCatalog.remove(slug)
		quit()

	func _parse_args() -> void:
		for raw: String in OS.get_cmdline_user_args():
			if raw.begins_with("--design="):
				var parts := raw.substr("--design=".length()).split("x")
				if parts.size() == 2:
					design = Vector2i(int(parts[0]), int(parts[1]))
			elif raw.begins_with("--scale="):
				scale = maxi(int(raw.substr("--scale=".length())), 1)
			elif raw.begins_with("--touch="):
				touch = int(raw.substr("--touch=".length())) != 0

	func _pose(league: LeagueHost) -> void:
		var factor := float(scale)
		scene.chrome_scale = factor
		league.layer.transform = Transform2D.IDENTITY.scaled(Vector2(factor, factor))
		league.screen.ui_scale = factor
		league.screen.touch = touch
		league.screen.refresh()

	func _finish(season: LeagueSeason) -> void:
		for row in PLDatabase.rows("SELECT id, home_club_id, away_club_id FROM league_fixture;"):
			var home := str(row["home_club_id"])
			var away := str(row["away_club_id"])
			var hg := 3 if home < away else 1
			var ag := 1 if home < away else 3
			PLDatabase.execute(
				"UPDATE league_fixture SET status = 'played', home_goals = ?, away_goals = ? "
				+ "WHERE id = ?;", [hg, ag, str(row["id"])])
		season.record.standings.recompute()
		season.save.set_status("complete")
		season.save.reload()
		SeasonSettle.apply(season)

class market_history_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for #454: a moved player's CAREER BY CLUB and TRANSFER
	## HISTORY blocks, and the former club's TRANSFERS spell.
	##
	##   godot --path . --script res://tools/shots/run.gd -- --theme=market_history_shots -- \
	##     --design=1600x900 --scale=1 --touch=0
	##   godot --path . --script res://tools/shots/run.gd -- --theme=market_history_shots -- \
	##     --design=913x411 --scale=2 --touch=1


	const SEED := 4541
	const DATE := "2026-08-20"


	var design := Vector2i(1600, 900)
	var scale := 1
	var touch := false
	var tag := "desktop"

	func _initialize() -> void:
		_parse_args()
		tag = "phone" if touch else "desktop"
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = design * scale
		DisplayServer.window_set_size(design * scale)
		boot()
		await _frames(3)
		var season := LeagueSeason.create("History Evidence", "generated", "fixture_days", SEED,
			["PL"], false)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		scene.menus.close()
		var first := _club_in("PL", 0)
		var middle := _club_in("PL", 1)
		var youth := _club_in("PL", 5)
		var player := _player_at(first)
		var birth := str(PLDatabase.row("SELECT date_of_birth FROM player WHERE id = ?;",
			[player]).get("date_of_birth", ""))
		PLDatabase.execute("DELETE FROM player_history WHERE player_id = ?;", [player])
		PLDatabase.execute(
			"INSERT INTO player_history (player_id, season_index, club_id, competition_id, kind, "
			+ "from_date, to_date) VALUES (?, 0, ?, 'PL', 'spell', ?, ?);",
			[player, youth, _aged(birth, 13), _aged(birth, 17)])
		season.record.report.add_player_line(player, first,
			{"apps": 18, "goals": 7, "assists": 3, "yellow": 2, "red": 0})
		var opened := MarketDeals.propose(season.save, first, middle, player,
			_deal_terms(player), DATE)
		var done := MarketDeals.force(str(opened.get("deal", "")), DATE)
		print("EXIT move=", str(done.get("state", "")), " player=", player,
			" from=", first, " to=", middle)
		season.record.report.add_player_line(player, middle,
			{"apps": 4, "goals": 2, "assists": 1, "yellow": 0, "red": 0})
		scene.wiki_host.open_page(WikiModel.PLAYER, player)
		await _frames(5)
		await _scroll_to("CAREER BY CLUB")
		await _shot("market_history_player_%s" % tag)
		await _scroll_to("TRANSFER HISTORY")
		await _shot("market_history_history_%s" % tag)
		scene.wiki_host.open_page(WikiModel.TEAM, first)
		await _frames(5)
		await _scroll_to("TRANSFERS")
		await _shot("market_history_club_%s" % tag)
		var slug := season.save.slug
		season.close()
		LeagueSaveCatalog.remove(slug)
		quit()

	func _scroll_to(section: String) -> void:
		await _frames(2)
		var screen = scene.wiki_host.screen
		if screen == null or screen.body == null:
			return
		screen.body.scroll_to(0.0)
		await _frames(1)
		for row in screen.body.rows():
			if str(row.get("k", "")) != "section" or str(row.get("text", "")) != section:
				continue
			var rect: Rect2 = row.get("rect", Rect2())
			screen.body.scroll_to(maxf(rect.position.y - 120.0, 0.0))
			break
		await _frames(2)

	func _deal_terms(player_id: String) -> Dictionary:
		var contract := MarketDealRecords.active_contract(player_id)
		return {"fee": 5_000_000, "wage": int(contract.get("wage", 5000)), "years": 3,
			"agent_fee": 0, "signing_bonus": 0, "sell_on": 0.0}

	func _club_in(competition_id: String, index: int) -> String:
		var rows := PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = ? ORDER BY id;", [competition_id])
		if rows.is_empty():
			return ""
		return str(rows[clampi(index, 0, rows.size() - 1)]["id"])

	func _player_at(club_id: String) -> String:
		return str(PLDatabase.row(
			"SELECT id FROM player WHERE club_id = ? ORDER BY ovr DESC, id LIMIT 1;",
			[club_id]).get("id", ""))

	func _aged(birth: String, years: int) -> String:
		return FixtureCalendar.add_years(birth, years)

	func _parse_args() -> void:
		for raw: String in OS.get_cmdline_user_args():
			if raw.begins_with("--design="):
				var parts := raw.substr(9).split("x")
				design = Vector2i(int(parts[0]), int(parts[1]))
			elif raw.begins_with("--scale="):
				scale = maxi(int(raw.substr(8)), 1)
			elif raw == "--touch=1":
				touch = true

class market_terms_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the transfer inspector extras (#446) and clearance (#447):
	## a player page's TRANSFER block after a second sale with agent, bonus, sell-on
	## and solidarity, and a cross-association deal paused in clearance.
	##
	##   godot --path . --script res://tools/shots/run.gd -- --theme=market_terms_shots -- \
	##     --design=1600x900 --scale=1 --touch=0
	##   godot --path . --script res://tools/shots/run.gd -- --theme=market_terms_shots -- \
	##     --design=913x411 --scale=2 --touch=1


	const SEED := 4461
	const DATE := "2026-08-20"


	var design := Vector2i(1600, 900)
	var scale := 1
	var touch := false
	var tag := "desktop"

	func _initialize() -> void:
		_parse_args()
		tag = "phone" if touch else "desktop"
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = design * scale
		DisplayServer.window_set_size(design * scale)
		boot()
		await _frames(3)
		var season := LeagueSeason.create("Terms Evidence", "generated", "fixture_days", SEED,
			["PL"], false)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		scene.menus.close()
		await _show_terms(season)
		await _clearance(season)
		var slug := season.save.slug
		season.close()
		LeagueSaveCatalog.remove(slug)
		quit()

	func _show_terms(season: LeagueSeason) -> void:
		var first := _club_in("PL", 0)
		var middle := _club_in("PL", 1)
		var last := _club_in("PL", 2)
		var youth := _club_in("PL", 5)
		var player := _player_at(first)
		var birth := str(PLDatabase.row("SELECT date_of_birth FROM player WHERE id = ?;",
			[player]).get("date_of_birth", ""))
		PLDatabase.execute("DELETE FROM player_history WHERE player_id = ?;", [player])
		PLDatabase.execute(
			"INSERT INTO player_history (player_id, season_index, club_id, competition_id, kind, "
			+ "from_date, to_date) VALUES (?, 0, ?, 'PL', 'spell', ?, ?);",
			[player, youth, _aged(birth, 13), _aged(birth, 17)])
		var sold := _seal(season, first, middle, player, _deal_terms(player, {"fee": 2_000_000,
			"sell_on": 0.1}))
		print("EXIT terms first=", str(sold.get("state", "")))
		var second := _seal(season, middle, last, player, _deal_terms(player, {"fee": 8_000_000,
			"agent_fee": 800_000, "signing_bonus": 500_000}))
		print("EXIT terms second=", str(second.get("state", "")))
		scene.wiki_host.open_page(WikiModel.PLAYER, player)
		await _frames(5)
		_scroll_to_transfer()
		await _shot("market_terms_%s" % tag)

	func _clearance(season: LeagueSeason) -> void:
		var from := _club_in("LL", 0)
		var to := _club_in("PL", 0)
		var player := _player_at(from)
		var deal := MarketDeals.propose(season.save, from, to, player, _deal_terms(player), DATE)
		var agreed := MarketDeals.agree(str(deal.get("deal", "")), DATE)
		print("EXIT clearance=", str(agreed.get("state", "")), " clears=", str(agreed.get("clears_on", "")))
		scene.wiki_host.open_page(WikiModel.PLAYER, player)
		await _frames(5)
		_scroll_to_transfer()
		await _shot("market_clearance_%s" % tag)

	func _scroll_to_transfer() -> void:
		var screen = scene.wiki_host.screen
		if screen == null or screen.body == null:
			return
		screen.body.scroll_to(0.0)
		for row in screen.body.rows():
			if str(row.get("k", "")) != "section" or str(row.get("text", "")) != "TRANSFER":
				continue
			var rect: Rect2 = row.get("rect", Rect2())
			screen.body.scroll_to(maxf(rect.position.y - 120.0, 0.0))
			break

	func _deal_terms(player_id: String, overrides: Dictionary = {}) -> Dictionary:
		var contract := MarketDealRecords.active_contract(player_id)
		var terms := {
			"fee": 500_000, "wage": int(contract.get("wage", 5000)), "years": 4,
			"agent_fee": 0, "signing_bonus": 0, "sell_on": 0.0,
		}
		for key in overrides:
			terms[key] = overrides[key]
		return terms

	func _seal(season: LeagueSeason, from: String, to: String, player: String,
			terms: Dictionary) -> Dictionary:
		var deal := MarketDeals.propose(season.save, from, to, player, terms, DATE)
		MarketDeals.agree(str(deal.get("deal", "")), DATE)
		return MarketDeals.seal(str(deal.get("deal", "")), DATE)

	func _club_in(competition_id: String, index: int) -> String:
		var rows := PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = ? ORDER BY id;", [competition_id])
		if rows.is_empty():
			return ""
		return str(rows[clampi(index, 0, rows.size() - 1)]["id"])

	func _player_at(club_id: String) -> String:
		return str(PLDatabase.row(
			"SELECT id FROM player WHERE club_id = ? ORDER BY ovr DESC, id LIMIT 1;",
			[club_id]).get("id", ""))

	func _aged(birth: String, years: int) -> String:
		return FixtureCalendar.add_years(birth, years)

	func _parse_args() -> void:
		for raw: String in OS.get_cmdline_user_args():
			if raw.begins_with("--design="):
				var parts := raw.substr(9).split("x")
				design = Vector2i(int(parts[0]), int(parts[1]))
			elif raw.begins_with("--scale="):
				scale = maxi(int(raw.substr(8)), 1)
			elif raw == "--touch=1":
				touch = true

class market_ui_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the market surfaces (#452, #453): the transfer hub, a
	## deal inspector, the news sheet and the club page's squad list. Boots the real
	## game scene on a display and writes PNGs into `res://shots/`.
	##
	##   godot --path . --script res://tools/shots/run.gd -- --theme=market_ui_shots --design=1600x900 --scale=1
	##   godot --path . --script res://tools/shots/run.gd -- --theme=market_ui_shots --design=913x411 --scale=2 --touch=1


	const SEED := 7453
	const DATE := "2026-08-20"
	const CLOSED := "2026-12-20"


	var design := Vector2i(1600, 900)
	var scale := 1
	var touch := false
	var tag := "desktop"

	func _initialize() -> void:
		_parse_args()
		tag = "phone" if touch else "desktop"
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = design * scale
		DisplayServer.window_set_size(design * scale)
		boot()
		await _frames(3)
		var season := LeagueSeason.create("Market UI Evidence", "generated", "fixture_days", SEED,
			["PL"], false)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		var clubs: Array = []
		for row in PLDatabase.rows("SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id;"):
			clubs.append(str(row["id"]))
		var deal_ids: Array = []
		for i in range(8):
			var from := str(clubs[i % clubs.size()])
			var to := str(clubs[(i + 1) % clubs.size()])
			var player := str(PLDatabase.row(
				"SELECT id FROM player WHERE club_id = ? ORDER BY ovr DESC LIMIT 1;",
				[from]).get("id", ""))
			if player == "":
				continue
			var wage := int(MarketDealRecords.active_contract(player).get("wage", 5000))
			var terms := {"fee": 5_000_000 + i * 500_000, "wage": wage, "years": 3,
				"agent_fee": 0, "signing_bonus": 0, "sell_on": 0.0}
			var deal := str(MarketDeals.propose(season.save, from, to, player, terms, DATE).get("deal", ""))
			if deal == "":
				continue
			MarketDeals.negotiate(deal, DATE)
			deal_ids.append(deal)
			if i == 0:
				MarketDeals.block(deal, DATE, "evidence veto")
			elif i == 3:
				MarketDeals.force(deal, DATE)
			else:
				MarketDeals.agree(deal, DATE)
				MarketDeals.seal(deal, DATE)
		var doomed_from := str(clubs[5 % clubs.size()])
		var doomed_player := str(PLDatabase.row(
			"SELECT id FROM player WHERE club_id = ? ORDER BY ovr DESC LIMIT 1;",
			[doomed_from]).get("id", ""))
		if doomed_player != "":
			var doomed := str(MarketDeals.propose(season.save, doomed_from, str(clubs[0]), doomed_player,
				{"fee": 6_000_000,
					"wage": int(MarketDealRecords.active_contract(doomed_player).get("wage", 5000)),
					"years": 2, "agent_fee": 0, "signing_bonus": 0, "sell_on": 0.0},
				CLOSED).get("deal", ""))
			MarketDeals.agree(doomed, CLOSED)
		PLDatabase.execute("UPDATE club_finance SET cash = 200000000 WHERE club_id LIKE 'ENG-%';")
		MarketSandbox.fund_wage_room()
		var loan_parent := str(clubs[0])
		var loan_loanee := str(clubs[1])
		var loan_player := str(PLDatabase.row(
			"SELECT id FROM player WHERE club_id = ? ORDER BY ovr DESC LIMIT 1;",
			[loan_parent]).get("id", ""))
		if loan_player != "":
			var loan_wage := int(MarketDealRecords.active_contract(loan_player).get("wage", 5000))
			var loan := MarketLoans.propose(season.save, loan_parent, loan_loanee, loan_player,
				{"wage": loan_wage, "wage_loanee": loan_wage / 2, "start_date": DATE,
					"end_date": "2027-05-31", "fee": 0, "option_kind": "option",
					"buy_fee": 2_000_000, "trigger_kind": ""}, DATE)
			MarketLoans.seal(str(loan.get("loan", "")), DATE)
		var league: LeagueHost = scene.menus.league
		league.show_season(season)
		await _frames(4)
		league.screen.touch = touch
		await _shot("market_league_hub_%s" % tag)
		league.screen.click("nav:transfers")
		await _frames(4)
		print("POSE hub mode=", league.screen.mode)
		await _shot("market_hub_%s" % tag)
		var signed := ""
		for item in league.screen.buttons:
			var id := str(item["id"])
			if id.begins_with("deal:") and signed == "":
				signed = id
		if signed == "" and not deal_ids.is_empty():
			signed = "deal:" + str(deal_ids[deal_ids.size() - 1])
		print("DEBUG buttons=", league.screen.buttons.size(), " signed=", signed)
		if signed != "":
			LeagueDoors.press(league.screen, signed)
			await _frames(4)
			print("POSE deal mode=", league.screen.mode)
			await _shot("market_deal_%s" % tag)
			LeagueDoors.press(league.screen, "back")
			await _frames(3)
		LeagueDoors.press(league.screen, "transfer:news")
		await _frames(4)
		print("POSE news mode=", league.screen.mode)
		await _shot("market_news_%s" % tag)
		LeagueDoors.press(league.screen, "back")
		await _frames(3)
		var club_id := str(clubs[0])
		league.close()
		scene.menus.close()
		await _frames(3)
		scene.wiki_host.open_page(WikiModel.TEAM, club_id)
		await _frames(5)
		var screen = scene.wiki_host.screen
		if screen != null and screen.body != null:
			screen.body.scroll_to(0.0)
			for row in screen.body.rows():
				if str(row.get("k", "")) != "section" or str(row.get("text", "")) != "SQUAD LIST":
					continue
				var rect: Rect2 = row.get("rect", Rect2())
				screen.body.scroll_to(maxf(rect.position.y - 120.0, 0.0))
				break
			await _frames(3)
		await _shot("market_squad_%s" % tag)
		print("EXIT tag=", tag, " club=", club_id, " deals=", deal_ids.size(),
			" news=", MarketNews.count(season.save.season_index()))
		var slug := season.save.slug
		season.close()
		LeagueSaveCatalog.remove(slug)
		quit()

	func _parse_args() -> void:
		for raw: String in OS.get_cmdline_user_args():
			if raw.begins_with("--design="):
				var parts := raw.substr(9).split("x")
				design = Vector2i(int(parts[0]), int(parts[1]))
			elif raw.begins_with("--scale="):
				scale = maxi(int(raw.substr(8)), 1)
			elif raw == "--touch=1":
				touch = true

class market_value_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the market AI (#450): the player page's VALUE block, the
	## same estimate the AI bids from, at the desktop design space and a handset pose.
	##
	##   godot --path . --script res://tools/shots/run.gd -- --theme=market_value_shots -- \
	##     --design=1600x900 --scale=1 --touch=0
	##   godot --path . --script res://tools/shots/run.gd -- --theme=market_value_shots -- \
	##     --design=913x411 --scale=2 --touch=1


	const SEED := 4502


	var design := Vector2i(1600, 900)
	var scale := 1
	var touch := false
	var tag := "desktop"

	func _initialize() -> void:
		_parse_args()
		tag = "phone" if touch else "desktop"
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = design * scale
		DisplayServer.window_set_size(design * scale)
		boot()
		await _frames(3)
		var season := LeagueSeason.create("Value Evidence", "generated", "fixture_days", SEED,
			["PL"], false)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		var player := str(PLDatabase.row(
			"SELECT id FROM player WHERE club_id IN "
			+ "(SELECT id FROM club WHERE competition_id = 'PL') ORDER BY ovr DESC LIMIT 1;").get(
			"id", ""))
		var data := PLRepository.shared().player(player)
		var pot := DevelopmentView.potential(player, int(data.get("ovr", 0)))
		var worth := MarketValuation.value(data, MarketContracts.of_player(player),
			season.save.current_date(), pot)
		print("EXIT player=", player, " value=", MarketCurrency.format(worth))
		scene.menus.close()
		await _frames(3)
		scene.wiki_host.open_page(WikiModel.PLAYER, player)
		await _frames(5)
		var screen = scene.wiki_host.screen
		if screen != null and screen.body != null:
			screen.body.scroll_to(0.0)
			await _frames(2)
			for row in screen.body.rows():
				if str(row.get("k", "")) != "section" or str(row.get("text", "")) != "VALUE":
					continue
				var rect: Rect2 = row.get("rect", Rect2())
				screen.body.scroll_to(maxf(rect.position.y - 120.0, 0.0))
				break
			await _frames(3)
		await _shot("market_value_%s" % tag)
		var slug := season.save.slug
		season.close()
		LeagueSaveCatalog.remove(slug)
		quit()

	func _parse_args() -> void:
		for raw: String in OS.get_cmdline_user_args():
			if raw.begins_with("--design="):
				var parts := raw.substr(9).split("x")
				design = Vector2i(int(parts[0]), int(parts[1]))
			elif raw.begins_with("--scale="):
				scale = maxi(int(raw.substr(8)), 1)
			elif raw.begins_with("--touch="):
				touch = str(raw.substr(8)) == "1"

class negotiation_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for #2768: the TRANSFER NEGOTIATIONS sheet, its inline action
	## strip with a confirm, the deal inspector's inline verbs, the transfer hub's loan
	## verb strip and the same negotiation sheet at handset width.
	##
	## Writes `res://shots/negotiation_*.png` and prints each pose's door ids plus the
	## bubble and action strip rects, so the evidence page carries numbers as well as pixels.
	##
	##   godot --path . --resolution 1600x900 --script res://tools/shots/run.gd -- --theme=negotiation_shots


	const SEED := 1309
	const FEE := 24_000_000


	var league: LeagueHost = null
	var season: LeagueSeason = null
	var war_id := ""

	func _initialize() -> void:
		boot()
		await _frames(3)
		league = scene.menus.league
		season = LeagueSeason.create("Negotiation Evidence", "generated", "fixture_days", SEED,
			["PL"], false)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		scene.menus.close()
		league.show_season(season)
		await _frames(3)
		var clubs := _clubs()
		var seller := str(clubs[0])
		var player := _top_player(seller)
		var day := season.save.current_date()
		war_id = str(MarketWars.open(season.save, str(clubs[1]), player, _terms(player, 6_000_000),
			day).get("war", ""))
		for i in range(2, 5):
			MarketWars.join(war_id, str(clubs[i]), _terms(player, 6_000_000 + i * 2_000_000), day)
		var loan_id := _loan(str(clubs[7]), str(clubs[8]), day)
		LeagueDoors.go(league.screen, LeagueScreen.MODE_TRANSFERS)
		league.screen.refresh()
		_scroll_to("ON LOAN", 150.0)
		await _shot_with("negotiation_hub", func() -> void: _report("hub"), 6)
		if loan_id != "":
			LeagueMarketDoors.press(league.screen, "loan:pick:" + loan_id)
			_scroll_to("ON LOAN", 150.0)
			await _shot_with("negotiation_hub_loan", func() -> void: _report("hub_loan"), 6)
			scene.dev.ui_scale = scene.get_viewport_rect().size.y / 411.0
			scene._sync_overlay_scale()
			league.screen.refresh()
			_scroll_to("ON LOAN", 80.0)
			await _shot_with("negotiation_hub_loan_phone",
				func() -> void: _report("hub_loan_phone"), 6)
			scene.dev.ui_scale = 0.0
			scene._sync_overlay_scale()
			league.screen.refresh()
			PLDatabase.execute("UPDATE club_finance SET cash = 0 WHERE club_id = ?;",
				[str(clubs[8])])
			LeagueMarketDoors.god(league.screen, "exercise:" + loan_id)
			_scroll_to("ON LOAN", 150.0)
			await _shot_with("negotiation_hub_refused", func() -> void:
				_report("hub_refused"), 6)
			league.screen.body.scroll_to(0.0)
		LeagueMarketDoors.open_war(league.screen, war_id)
		await _shot_with("negotiation_desktop", func() -> void: _report("desktop"), 6)
		var leads := _bubbles()
		if not leads.is_empty():
			LeagueMarketDoors.press(league.screen, "war:pick:" + str(leads[0]))
			await _shot_with("negotiation_selected", func() -> void: _report("selected"), 6)
			LeagueMarketDoors.press(league.screen, MarketMenu.ACT + "forcewar")
			await _shot_with("negotiation_confirm", func() -> void: _report("confirm"), 6)
			league.screen.market_confirm.cancel(league.screen)
		await _frames(2)
		var deal := _deal(str(clubs[5]), str(clubs[6]))
		if deal != "":
			LeagueMarketDoors.open_deal(league.screen, deal)
			await _shot_with("negotiation_deal", func() -> void: _report("deal"), 6)
			scene.dev.ui_scale = scene.get_viewport_rect().size.y / 411.0
			scene._sync_overlay_scale()
			league.screen.refresh()
			_scroll_to_action()
			await _shot_with("negotiation_deal_phone", func() -> void: _report("deal_phone"), 6)
			scene.dev.ui_scale = 0.0
			scene._sync_overlay_scale()
			MarketDealRecords.set_state(deal, MarketDealRecords.FAILED, day,
				MarketDealRules.CONSENT)
			league.screen.refresh()
			league.screen.body.scroll_to(0.0)
			await _shot_with("negotiation_deal_failed",
				func() -> void: _report("deal_failed"), 6)
		LeagueMarketDoors.open_war(league.screen, war_id)
		scene.dev.ui_scale = scene.get_viewport_rect().size.y / 411.0
		scene._sync_overlay_scale()
		league.screen.refresh()
		_scroll_to_war_action()
		await _shot_with("negotiation_phone", func() -> void: _report("phone"), 6)
		scene.dev.ui_scale = 0.0
		scene._sync_overlay_scale()
		var slug := season.save.slug
		season.close()
		LeagueSaveCatalog.remove(slug)
		print("EXIT war=", war_id)
		quit()


	func _clubs() -> Array:
		var out: Array = []
		for row in PLDatabase.rows("SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id;"):
			out.append(str(row["id"]))
		return out


	func _top_player(club_id: String) -> String:
		return str(PLDatabase.row(
			"SELECT id FROM player WHERE club_id = ? ORDER BY ovr DESC, id LIMIT 1;",
			[club_id]).get("id", ""))


	func _terms(player_id: String, fee: int) -> Dictionary:
		var wage := int(MarketDealRecords.active_contract(player_id).get("wage", 5000))
		return {"fee": fee, "wage": wage, "years": 3, "agent_fee": 0, "signing_bonus": 0,
			"sell_on": 0.0, "kind": MarketDeals.PERMANENT}


	func _deal(from: String, to: String) -> String:
		var player := _top_player(from)
		if player == "":
			return ""
		var terms := _terms(player, FEE)
		var proposed := MarketDeals.propose(season.save, from, to, player, terms,
			season.save.current_date())
		return str(proposed.get("deal", ""))


	func _loan(parent: String, loanee: String, day: String) -> String:
		var player := _top_player(parent)
		if player == "":
			return ""
		var wage := int(MarketDealRecords.active_contract(player).get("wage", 5000))
		var terms := {"wage": wage, "wage_loanee": wage / 2, "start_date": day,
			"end_date": "2027-05-31", "fee": 0, "option_kind": "option",
			"buy_fee": 2_000_000, "trigger_kind": "", "trigger_value": ""}
		var proposed := MarketLoans.propose(season.save, parent, loanee, player, terms, day)
		var sealed := MarketLoans.seal(str(proposed.get("loan", "")), day)
		if not bool(sealed.get("ok", false)):
			print("LOAN failed reason=", str(sealed.get("reason", "")))
			return ""
		return str(sealed.get("loan", ""))


	func _scroll_to(label: String, margin: float) -> void:
		var sheet := LeagueTransferSheet.new()
		for item in sheet.layout(league.screen.design_vp(), LeagueView.build(league.screen)):
			if str((item as Dictionary).get("kind", "")) == "caption" \
					and str((item as Dictionary).get("label", "")) == label:
				var rect: Rect2 = item["rect"]
				league.screen.body.scroll_to(maxf(rect.position.y - margin, 0.0))
				return


	func _scroll_to_action() -> void:
		var lowest := 999999.0
		for item in LeagueDealSheet.new().layout(league.screen.design_vp(),
				LeagueView.build(league.screen)):
			if str((item as Dictionary).get("id", "")).begins_with(MarketMenu.ACT):
				lowest = minf(lowest, (item["rect"] as Rect2).position.y)
		if lowest < 999999.0:
			league.screen.body.scroll_to(maxf(lowest - 220.0, 0.0))


	func _scroll_to_war_action() -> void:
		var lowest := 999999.0
		for item in LeagueWarSheet.new().layout(league.screen.design_vp(),
				LeagueView.build(league.screen)):
			if str((item as Dictionary).get("id", "")).begins_with(MarketMenu.ACT):
				lowest = minf(lowest, (item["rect"] as Rect2).position.y)
		if lowest < 999999.0:
			league.screen.body.scroll_to(maxf(lowest - 190.0, 0.0))


	func _bubbles() -> Array:
		var out: Array = []
		for item in league.screen.sheets.war.layout(league.screen.design_vp(),
				LeagueView.build(league.screen)):
			if str(item.get("kind", "")) == "bubble":
				out.append(str((item.get("row", {}) as Dictionary).get("id", "")))
		return out


	func _report(pose: String) -> void:
		var screen := league.screen
		var vp: Vector2 = screen.design_vp()
		var view: Dictionary = LeagueView.build(screen)
		var items: Array = []
		if screen.mode == LeagueScreen.MODE_WAR:
			items = LeagueWarSheet.new().layout(vp, view)
		elif screen.mode == LeagueScreen.MODE_DEAL:
			items = LeagueDealSheet.new().layout(vp, view)
		elif screen.mode == LeagueScreen.MODE_TRANSFERS:
			items = LeagueTransferSheet.new().layout(vp, view)
		var bubbles := 0
		var lines: Array = []
		var strip: Array = []
		for item in items:
			var entry: Dictionary = item
			var id := str(entry.get("id", ""))
			if str(entry.get("kind", "")) == "bubble":
				bubbles += 1
			if str(entry.get("kind", "")) == "note":
				var label := str(entry.get("label", ""))
				if label.begins_with("SELECT ") or label.begins_with("SELECTED") \
						or label.begins_with("NOT DONE") or label in [
							"STEP IN ON THIS DEAL", "REWRITE TERMS TO RE-OPEN THIS DEAL",
							"WINDOW SHUT · TERMS CANNOT CHANGE",
							"LOAN BACK NEEDS A PERMANENT SALE",
							"RECALL ONLY · NO OPTION TO BUY",
							"COMPULSORY BUY · CANNOT BE RECALLED"]:
					lines.append(label)
			if id.begins_with(MarketMenu.ACT):
				strip.append("%s%s" % [id.substr(MarketMenu.ACT.length()),
					" (off)" if bool(entry.get("disabled", false)) else ""])
		print("POSE %s vp=%dx%d mode=%s bubbles=%d line=%s strip=[%s]" % [pose,
			int(vp.x), int(vp.y), str(screen.mode), bubbles,
			" | ".join(PackedStringArray(lines)), ", ".join(PackedStringArray(strip))])
		print("CONFIRM open=%s verb=%s rest=%s" % [str(screen.market_confirm.is_open()),
			screen.market_confirm.verb, screen.market_confirm.rest])


class registration_shots extends "res://tools/shots/scenario.gd":

	## Evidence capture for the club page's registration block (#448): the SQUAD
	## list's LIST flag, the REGISTRATION slots/homegrown block and an ineligible
	## permit flag, at the desktop design space and at a handset pose.
	##
	##   godot --path . --script res://tools/shots/run.gd -- --theme=registration_shots -- \
	##     --design=1600x900 --scale=1 --touch=0
	##   godot --path . --script res://tools/shots/run.gd -- --theme=registration_shots -- \
	##     --design=913x411 --scale=2 --touch=1


	const SEED := 4481


	var design := Vector2i(1600, 900)
	var scale := 1
	var touch := false
	var tag := "desktop"

	func _initialize() -> void:
		_parse_args()
		tag = "phone" if touch else "desktop"
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = design * scale
		DisplayServer.window_set_size(design * scale)
		boot()
		await _frames(3)
		var season := LeagueSeason.create("Registration Evidence", "generated", "fixture_days", SEED,
			["PL"], false)
		if season == null:
			print("EXIT could not create a season")
			quit()
			return
		var club_id := str(PLDatabase.row(
			"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 1;").get("id", ""))
		_inject_ineligible(club_id)
		scene.menus.close()
		await _frames(3)
		scene.wiki_host.open_page(WikiModel.TEAM, club_id)
		await _frames(5)
		_scroll_to("SQUAD", 60.0)
		await _frames(3)
		await _shot("market_registration_squad_%s" % tag)
		_scroll_to("REGISTRATION", 220.0)
		await _frames(3)
		await _shot("market_registration_block_%s" % tag)
		var counts := MarketRegistration.tally(club_id, "PL")
		print("EXIT ", tag, " club=", club_id, " counts=", JSON.stringify(counts),
			" state=", MarketRegistration.state_of(club_id, "PL"))
		var slug := season.save.slug
		season.close()
		LeagueSaveCatalog.remove(slug)
		quit()

	func _inject_ineligible(club_id: String) -> void:
		var weak := str(PLDatabase.row(
			"SELECT id FROM player WHERE club_id <> ? AND club_id <> '' "
			+ "AND nationality IN ('Brazil', 'Argentina', 'Senegal', 'Morocco', 'Japan', "
			+ "'South Korea', 'Nigeria', 'Ghana', 'Colombia', 'Mexico', 'USA', 'Uruguay') "
			+ "ORDER BY ovr LIMIT 1;", [club_id]).get("id", ""))
		if weak == "":
			return
		PLDatabase.execute("UPDATE player SET club_id = ?, homegrown_club_id = '' WHERE id = ?;",
			[club_id, weak])
		MarketRegistrationGate.register(weak, club_id, "PL", "permanent", "",
			LeagueSave.current.season_index(), "2026-08-20")
		PLRepository.shared().invalidate()

	func _parse_args() -> void:
		for raw: String in OS.get_cmdline_user_args():
			if raw.begins_with("--design="):
				var parts := raw.substr(9).split("x")
				design = Vector2i(int(parts[0]), int(parts[1]))
			elif raw.begins_with("--scale="):
				scale = int(raw.substr(8))
			elif raw == "--touch=1":
				touch = true

	func _scroll_to(section: String, offset: float) -> void:
		var screen = scene.wiki_host.screen
		if screen == null or screen.body == null:
			return
		for row in screen.body.rows():
			if str(row.get("k", "")) != "section" or str(row.get("text", "")) != section:
				continue
			var rect: Rect2 = row.get("rect", Rect2())
			screen.body.scroll_to(maxf(rect.position.y - offset, 0.0))
			break
