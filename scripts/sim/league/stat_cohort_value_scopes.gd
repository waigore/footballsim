class_name StatCohortValueScopes
extends RefCounted

const ID_VALUES := "C-STAT-03"


static func values(ctx: Dictionary) -> Array:
	var found: Array = []
	var fault := str(ctx.get("bad_metric", ""))
	if fault != "":
		found.append(ConstraintDomain.breach(ID_VALUES,
			"%s disagrees with its accessor" % fault))
	var index := StatCohortIndex.shared()
	if not index.available():
		return found
	var scope_id := _first(index, "league")
	var clubs := index.leaderboard("club.capacity", "league", scope_id)
	if clubs.is_empty():
		return found
	var club_id := str((clubs[0] as Dictionary).get("id", ""))
	_club_checks(found, index, club_id)
	_club_extra_checks(found, index, club_id)
	_player_checks(found, index, scope_id)
	return found


static func _club_checks(found: Array, index: StatCohortIndex, club_id: String) -> void:
	var club_row := PLDatabase.row(
		"SELECT capacity, style_possession FROM club WHERE id = ?;", [club_id])
	var cap := index.reading("club.capacity", club_id, "league")
	_same(found, "club.capacity", float(cap.get("value", -1.0)),
		float(club_row.get("capacity", -2)))
	if club_row.get("style_possession", null) != null:
		var style := index.reading("club.style_possession", club_id, "league")
		_same(found, "club.style_possession", float(style.get("value", -1.0)),
			float(club_row.get("style_possession", -2)))
	if PLDatabase.table_exists("club_finance"):
		var cash := index.reading("club.cash", club_id, "league")
		if not cash.is_empty():
			_same(found, "club.cash", float(cash.get("value", -1.0)),
				float(MarketFinance.cash(club_id)))
			var budget := index.reading("club.wage_budget", club_id, "league")
			_same(found, "club.wage_budget", float(budget.get("value", -1.0)),
				float(MarketFinance.wage_budget(club_id)))
		var wages := index.reading("club.wage_bill", club_id, "league")
		if not wages.is_empty():
			_same(found, "club.wage_bill", float(wages.get("value", -1.0)),
				float(MarketFinance.annual_wages(club_id)))
	if PLDatabase.table_exists("club_ledger"):
		var ffp := index.reading("club.ffp_headroom", club_id, "league")
		if not ffp.is_empty():
			_same(found, "club.ffp_headroom", float(ffp.get("value", -1.0)),
				float(MarketFFPMeasure.headroom(club_id)))
	if PLDatabase.table_exists("club_academy"):
		var grades := DevelopmentView.grades(club_id)
		if not grades.is_empty():
			var fac := index.reading("club.academy_facilities", club_id, "league")
			_same(found, "club.academy_facilities", float(fac.get("value", -1.0)),
				float(grades.get("facilities", -2)))
	var save := LeagueSave.current
	if save != null and str(save.meta.get("uefa", "off")) == "on":
		var five := LeagueUefaCoefficients.club_five_year(save, save.season_index())
		if five.has(club_id):
			var uefa := index.reading("club.uefa_five_year", club_id, "continent")
			_same(found, "club.uefa_five_year", float(uefa.get("value", -1.0)),
				float(five[club_id]))
			var assoc_five := LeagueUefaCoefficients.five_year(save, save.season_index())
			var iso := LeagueUefa.association_of(club_id)
			if assoc_five.has(iso):
				var assoc := index.reading("club.uefa_association", club_id, "continent")
				_same(found, "club.uefa_association", float(assoc.get("value", -1.0)),
					float(assoc_five[iso]))
				var seeding := index.reading("club.uefa_seeding", club_id, "continent")
				_same(found, "club.uefa_seeding", float(seeding.get("value", -1.0)),
					LeagueUefaCoefficients.seeding_value(float(five[club_id]),
						float(assoc_five[iso])))
	var table := LeagueLedger.club_record(club_id)
	if not table.is_empty():
		var position := index.reading("club.season_position", club_id, "league")
		_same(found, "club.season_position", float(position.get("value", -1.0)),
			float(table.get("position", -2)))
		var points := index.reading("club.season_points", club_id, "league")
		_same(found, "club.season_points", float(points.get("value", -1.0)),
			float(table.get("points", -2)))
		var gd := index.reading("club.season_gd", club_id, "league")
		_same(found, "club.season_gd", float(gd.get("value", -1.0)),
			float(table.get("gf", 0)) - float(table.get("ga", 0)))


static func _player_checks(found: Array, index: StatCohortIndex, scope_id: String) -> void:
	var players := index.leaderboard("player.overall", "league", scope_id)
	if players.is_empty():
		return
	var pid := str((players[0] as Dictionary).get("id", ""))
	var prow := PLDatabase.row("SELECT ovr, pac FROM player WHERE id = ?;", [pid])
	var overall := index.reading("player.overall", pid, "league")
	_same(found, "player.overall", float(overall.get("value", -1.0)),
		float(prow.get("ovr", -2)))
	var pac := index.reading("player.pac", pid, "league")
	_same(found, "player.pac", float(pac.get("value", -1.0)),
		float(prow.get("pac", -2)))
	var detail := PLDatabase.row(
		"SELECT json_extract(subs, '$.\"crossing\"') AS crossing FROM player WHERE id = ?;",
		[pid])
	if detail.get("crossing", null) != null:
		var attr := index.reading("player.crossing", pid, "league")
		_same(found, "player.crossing", float(attr.get("value", -1.0)),
			float(detail["crossing"]))
	var save := LeagueSave.current
	var date := save.current_date() if save != null else ""
	var player := PLRepository.shared().player(pid)
	var active := MarketContracts.active_of_player(pid)
	var pot := DevelopmentView.potential(pid, int(player.get("ovr", 0)))
	var market := index.reading("player.market_value", pid, "league")
	if not market.is_empty():
		var worth := float(MarketValuation.value(player, active, date, pot))
		_same(found, "player.market_value", float(market.get("value", -1.0)), worth)
		var ask := index.reading("player.wage_ask", pid, "league")
		if not ask.is_empty():
			var wage := int(active.get("wage", 0))
			var base := float(MarketValuation.base_value(player, active, date))
			_same(found, "player.wage_ask", float(ask.get("value", -1.0)),
				float(MarketValuation.weekly_wage(int(base), wage)))
	if not active.is_empty():
		var wage_reading := index.reading("player.wage", pid, "league")
		if not wage_reading.is_empty():
			_same(found, "player.wage", float(wage_reading.get("value", -1.0)),
				float(active.get("wage", -2)))
	var form := PlayerForm.average(pid)
	if form >= 0.0:
		var form_reading := index.reading("player.form", pid, "league")
		if not form_reading.is_empty():
			_same(found, "player.form", float(form_reading.get("value", -1.0)), form)
	if save != null:
		var apps := index.reading("player.season_apps", pid, "league")
		if not apps.is_empty():
			var row := PLDatabase.row(
				"SELECT COALESCE(SUM(apps), 0) AS apps FROM league_player_stat "
				+ "WHERE player_id = ? AND season_index = ?;", [pid, save.season_index()])
			_same(found, "player.season_apps", float(apps.get("value", -1.0)),
				float(row.get("apps", 0)))
		var career := index.reading("player.career_apps", pid, "league")
		if not career.is_empty():
			var line: Dictionary = player.get("career", {})
			if not line.is_empty():
				_same(found, "player.career_apps", float(career.get("value", -1.0)),
					float(line.get("matches", line.get("apps", 0))))
	_player_extra_checks(found, index, pid)


static func _club_extra_checks(found: Array, index: StatCohortIndex, club_id: String) -> void:
	var save := LeagueSave.current
	var season_index := save.season_index() if save != null else 0
	if PLDatabase.table_exists("club_finance") and PLDatabase.table_exists("club_ledger"):
		var flow := PLDatabase.row(
			"SELECT COALESCE(SUM(CASE WHEN amount < 0 THEN -amount ELSE 0 END), 0) AS spend, "
			+ "COALESCE(SUM(CASE WHEN amount > 0 THEN amount ELSE 0 END), 0) AS income "
			+ "FROM club_ledger WHERE kind = 'fee' AND season_index = ? AND club_id = ?;",
			[season_index, club_id])
		var spend := index.reading("club.transfer_spend", club_id, "league")
		if not spend.is_empty():
			_same(found, "club.transfer_spend", float(spend.get("value", -1.0)),
				float(flow.get("spend", 0)))
			var income := index.reading("club.transfer_income", club_id, "league")
			_same(found, "club.transfer_income", float(income.get("value", -1.0)),
				float(flow.get("income", 0)))
			var net := index.reading("club.net_spend", club_id, "league")
			_same(found, "club.net_spend", float(net.get("value", -1.0)),
				float(flow.get("spend", 0)) - float(flow.get("income", 0)))
	if PLDatabase.table_exists("league_fixture"):
		var comp := str((StatCohortReads.eligible_clubs().get(club_id, {}) as Dictionary)
			.get("competition_id", ""))
		var clean := 0
		var win := 0
		var unbeaten := 0
		for raw in PLDatabase.rows(
				"SELECT home_club_id, away_club_id, home_goals, away_goals FROM league_fixture "
				+ "WHERE status = 'played' AND result_kind = '' AND competition_id = ? "
				+ "ORDER BY kickoff, kickoff_time, id;", [comp]):
			var row: Dictionary = raw
			var home := str(row.get("home_club_id", ""))
			var away := str(row.get("away_club_id", ""))
			var goals_for := 0
			var goals_against := 0
			if home == club_id:
				goals_for = int(row.get("home_goals", 0))
				goals_against = int(row.get("away_goals", 0))
			elif away == club_id:
				goals_for = int(row.get("away_goals", 0))
				goals_against = int(row.get("home_goals", 0))
			else:
				continue
			if goals_against == 0:
				clean += 1
			win = win + 1 if goals_for > goals_against else 0
			unbeaten = unbeaten + 1 if goals_for >= goals_against else 0
		var sheets := index.reading("club.clean_sheets", club_id, "league")
		if not sheets.is_empty():
			_same(found, "club.clean_sheets", float(sheets.get("value", -1.0)), float(clean))
		var win_reading := index.reading("club.win_streak", club_id, "league")
		if not win_reading.is_empty():
			_same(found, "club.win_streak", float(win_reading.get("value", -1.0)), float(win))
		var unbeaten_reading := index.reading("club.unbeaten_streak", club_id, "league")
		if not unbeaten_reading.is_empty():
			_same(found, "club.unbeaten_streak",
				float(unbeaten_reading.get("value", -1.0)), float(unbeaten))
	if PLDatabase.table_exists("player_contract"):
		var table_row: Dictionary = StatCohortReads.season_table().get(club_id, {})
		var delta := index.reading("club.wage_vs_position", club_id, "league")
		var played := float(table_row.get("played", 0.0))
		if played <= 0.0:
			if not delta.is_empty():
				_same(found, "club.wage_vs_position", 1.0, 0.0)
		elif not delta.is_empty() and float(table_row.get("position", 0.0)) > 0.0:
			var clubs := StatCohortReads.eligible_clubs()
			var bills := StatCohortReads.club_wage_bill()
			var own_comp := str((clubs.get(club_id, {}) as Dictionary).get("competition_id", ""))
			var own_bill := float(bills.get(club_id, 0.0))
			var better := 0
			for raw in clubs.keys():
				var other := str(raw)
				if str((clubs[raw] as Dictionary).get("competition_id", "")) == own_comp \
						and float(bills.get(other, 0.0)) > own_bill:
					better += 1
			_same(found, "club.wage_vs_position", float(delta.get("value", -1.0)),
				float(better + 1) - float(table_row.get("position", 0.0)))


static func _player_extra_checks(found: Array, index: StatCohortIndex, pid: String) -> void:
	var save := LeagueSave.current
	if save == null:
		return
	var live := PLDatabase.row(
		"SELECT COALESCE(SUM(goals + assists), 0) AS gc FROM league_player_stat "
		+ "WHERE player_id = ? AND season_index = ?;", [pid, save.season_index()])
	var season := index.reading("player.season_goal_contributions", pid, "league")
	if not season.is_empty():
		_same(found, "player.season_goal_contributions",
			float(season.get("value", -1.0)), float(live.get("gc", 0)))
	var career := PLDatabase.row(
		"SELECT COALESCE(SUM(goals + assists), 0) AS gc FROM ("
		+ "SELECT goals, assists FROM league_player_stat WHERE player_id = ? "
		+ "UNION ALL SELECT goals, assists FROM player_season_archive WHERE player_id = ?);",
		[pid, pid])
	var total := index.reading("player.career_goal_contributions", pid, "league")
	if not total.is_empty():
		_same(found, "player.career_goal_contributions",
			float(total.get("value", -1.0)), float(career.get("gc", 0)))
	var change := index.reading("player.ovr_change", pid, "league")
	if not change.is_empty():
		var current := float(PLDatabase.row(
			"SELECT ovr FROM player WHERE id = ?;", [pid]).get("ovr", 0))
		_same(found, "player.ovr_change", float(change.get("value", -1.0)),
			current - _baseline_ovr(pid))
	var keeper := str(PLDatabase.row(
		"SELECT s.player_id FROM league_player_stat s JOIN player p ON p.id = s.player_id "
		+ "WHERE s.season_index = ? AND s.apps > 0 "
		+ "AND (p.role = 'GK' OR p.pos = 'GK') ORDER BY s.player_id LIMIT 1;",
		[save.season_index()]).get("player_id", ""))
	if keeper == "":
		return
	var keeper_season := PLDatabase.row(
		"SELECT COALESCE(SUM(clean_sheets), 0) AS clean FROM league_player_stat "
		+ "WHERE player_id = ? AND season_index = ?;", [keeper, save.season_index()])
	var keeper_reading := index.reading("player.season_clean_sheets", keeper, "league")
	if not keeper_reading.is_empty():
		_same(found, "player.season_clean_sheets",
			float(keeper_reading.get("value", -1.0)), float(keeper_season.get("clean", 0)))
	var keeper_career := PLDatabase.row(
		"SELECT COALESCE(SUM(clean_sheets), 0) AS clean FROM ("
		+ "SELECT clean_sheets FROM league_player_stat WHERE player_id = ? "
		+ "UNION ALL SELECT clean_sheets FROM player_season_archive WHERE player_id = ?);",
		[keeper, keeper])
	var keeper_total := index.reading("player.career_clean_sheets", keeper, "league")
	if not keeper_total.is_empty():
		_same(found, "player.career_clean_sheets",
			float(keeper_total.get("value", -1.0)), float(keeper_career.get("clean", 0)))


static func _baseline_ovr(pid: String) -> float:
	var month := _season_start_month()
	if PLDatabase.table_exists("player_development_history"):
		var row := PLDatabase.row(
			"SELECT ovr FROM player_development_history "
			+ "WHERE player_id = ? AND month_key <= ? ORDER BY month_key DESC LIMIT 1;",
			[pid, month])
		if row.is_empty():
			row = PLDatabase.row(
				"SELECT ovr FROM player_development_history WHERE player_id = ? "
				+ "ORDER BY month_key ASC LIMIT 1;", [pid])
		if not row.is_empty():
			return float(row.get("ovr", 0))
	return float(PLDatabase.row(
		"SELECT base_ovr FROM player_development WHERE player_id = ?;",
		[pid]).get("base_ovr", 0))


static func _season_start_month() -> String:
	var save := LeagueSave.current
	if save != null and PLDatabase.table_exists("league_fixture"):
		var row := PLDatabase.row("SELECT MIN(kickoff) AS first FROM league_fixture;")
		if row.get("first", null) != null and str(row.get("first", "")) != "":
			return str(row["first"]).substr(0, 7)
	if save != null:
		var opened := str(save.meta.get("opening_date", ""))
		if opened.length() >= 7:
			return opened.substr(0, 7)
		var today := str(save.current_date())
		if today.length() >= 7:
			return today.substr(0, 7)
	return ""


static func _same(found: Array, label: String, actual: float, expected: float) -> void:
	if absf(actual - expected) > 0.001:
		found.append(ConstraintDomain.breach(ID_VALUES,
			"%s reads %s but the accessor gives %s" % [label, str(actual), str(expected)]))


static func _first(index: StatCohortIndex, scope: String) -> String:
	var ids: Array = index.scope_ids(scope)
	return str(ids[0]) if not ids.is_empty() else ""
