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


static func _same(found: Array, label: String, actual: float, expected: float) -> void:
	if absf(actual - expected) > 0.001:
		found.append(ConstraintDomain.breach(ID_VALUES,
			"%s reads %s but the accessor gives %s" % [label, str(actual), str(expected)]))


static func _first(index: StatCohortIndex, scope: String) -> String:
	var ids: Array = index.scope_ids(scope)
	return str(ids[0]) if not ids.is_empty() else ""
