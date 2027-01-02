class_name PreMatchModel
extends RefCounted


const FORM_LEN := 5


static func build(home_id: String, away_id: String, fixture: Dictionary,
		season: LeagueSeason) -> Dictionary:
	var home := TeamData.get_team(home_id)
	var away := TeamData.get_team(away_id)
	if home.is_empty() or away.is_empty():
		return {}
	var live := season != null and season.save != null
	var billing := MatchBilling.new()
	billing.bind_fixture(home_id, fixture, away_id)
	var competition_id := str(fixture.get("competition_id", ""))
	var stage := str(fixture.get("stage", ""))
	var home_choice := LineupSelection.choose(home, competition_id, stage)
	var away_choice := LineupSelection.choose(away, competition_id, stage)
	var home_xi: Array = home_choice.get("xi", [])
	var away_xi: Array = away_choice.get("xi", [])
	var home_formation := str(home_choice.get("chosen", home.get("formation", "")))
	var away_formation := str(away_choice.get("chosen", away.get("formation", "")))
	var home_preferred := _preferred(home)
	var away_preferred := _preferred(away)
	var home_stand_in := _stand_in(home_xi)
	var away_stand_in := _stand_in(away_xi)
	var home_absences := _absences(home_id, competition_id, stage) if live else []
	var away_absences := _absences(away_id, competition_id, stage) if live else []
	var home_tired := _tired(home_xi) if live else []
	var away_tired := _tired(away_xi) if live else []
	var narrative := MatchNarrativeContext.build(home_id, away_id, fixture, season, {
		"home_xi": home_xi, "away_xi": away_xi,
		"home_absences": home_absences, "away_absences": away_absences,
		"home_stand_in": home_stand_in, "away_stand_in": away_stand_in,
	})
	var table := _positions(season, narrative) if live else {}
	var home_pos := int(table.get(home_id, 0))
	var away_pos := int(table.get(away_id, 0))
	var home_form := _form(season, home_id) if live else ""
	var away_form := _form(season, away_id) if live else ""
	var copies := _copy(home_id, away_id, home, away, fixture, billing, narrative,
		home_pos, away_pos, home_form, away_form)
	var date := str(fixture.get("kickoff", ""))
	var watch_id := str(season.watching_fixture) if season != null else ""
	var view := {
		"home": home, "away": away,
		"home_xi": home_xi, "away_xi": away_xi,
		"home_formation": home_formation, "away_formation": away_formation,
		"home_preferred": home_preferred, "away_preferred": away_preferred,
		"home_stand_in": home_stand_in, "away_stand_in": away_stand_in,
		"home_captain": _captain(home_xi), "away_captain": _captain(away_xi),
		"home_short": MatchFloor.is_short(home_xi.size()),
		"away_short": MatchFloor.is_short(away_xi.size()),
		"home_short_label": _short_label(home_xi),
		"away_short_label": _short_label(away_xi),
		"floor_notice": _joined([_floor_notice(home, away, home_xi.size(), away_xi.size()),
			cap_notice(competition_id, home, away, home_xi, away_xi, stage)]),
		"home_absences": home_absences,
		"away_absences": away_absences,
		"home_tired": home_tired,
		"away_tired": away_tired,
		"home_quote": copies["home_quote"],
		"away_quote": copies["away_quote"],
		"news": copies["news"],
		"home_form": home_form, "away_form": away_form,
		"home_position": home_pos, "away_position": away_pos,
		"caption": billing.caption(),
		"competition": billing.chrome_name(),
		"round": billing.round_prose(),
		"friendly": billing.friendly,
		"matchday": billing.matchday,
		"date_label": FixtureCalendar.day_label(date) if date != "" else "",
		"time": str(fixture.get("kickoff_time", "")),
		"kick": "CONTINUE" if live and not fixture.is_empty() else "KICK OFF",
		"skip": watch_id != "" and str(fixture.get("id", "")) == watch_id,
		"back": "BACK",
		"narrative": narrative,
	}
	if live and season.record != null:
		view["followed_clubs"] = _followed_clubs(season)
		view["starred_players"] = _starred_players(season)
	return view


static func _followed_clubs(season: LeagueSeason) -> Array:
	if season.record.interest == null:
		return []
	return season.record.interest.interests()


static func _starred_players(season: LeagueSeason) -> Array:
	if season.record.player_interest == null:
		return []
	return season.record.player_interest.list()


static func _copy(home_id: String, away_id: String, home: Dictionary, away: Dictionary,
		fixture: Dictionary, billing: MatchBilling, narrative: Dictionary,
		home_pos: int, away_pos: int, home_form: String, away_form: String) -> Dictionary:
	var seed := _seed(home_id, away_id, fixture)
	var home_pressure: Dictionary = (narrative.get("pressure", {}) as Dictionary).get(
		"home", {})
	var away_pressure: Dictionary = (narrative.get("pressure", {}) as Dictionary).get(
		"away", {})
	var home_streak: Dictionary = (narrative.get("streaks", {}) as Dictionary).get(
		"home", {})
	var away_streak: Dictionary = (narrative.get("streaks", {}) as Dictionary).get(
		"away", {})
	var knockout := bool(narrative.get("knockout", false))
	var title_race := home_pos > 0 and away_pos > 0 and home_pos <= 4 and away_pos <= 4
	var ctx := {
		"derby": PreMatchCopy.derby(home_id, away_id),
		"matchday": billing.matchday,
		"home_position": home_pos,
		"away_position": away_pos,
		"friendly": billing.friendly,
		"competition": billing.full_name,
		"round": billing.round_prose(),
		"venue": MatchVenue.name_of(fixture, home_id),
		"storyline_tag": str(narrative.get("news_tag", "")),
		"storyline_detail": str(narrative.get("news_detail", "")),
		"giant_killing": narrative.get("giant_killing", {}),
	}
	var home_ctx := ctx.duplicate(true)
	home_ctx["form"] = home_form
	home_ctx["position"] = home_pos
	home_ctx["knockout"] = knockout
	home_ctx["pressure"] = _under_pressure(home_pressure)
	home_ctx["unbeaten"] = _unbeaten_run(home_streak)
	home_ctx["title_race"] = title_race
	var away_ctx := ctx.duplicate(true)
	away_ctx["form"] = away_form
	away_ctx["position"] = away_pos
	away_ctx["knockout"] = knockout
	away_ctx["pressure"] = _under_pressure(away_pressure)
	away_ctx["unbeaten"] = _unbeaten_run(away_streak)
	away_ctx["title_race"] = title_race
	return {
		"home_quote": PreMatchCopy.quote(seed, home, away, home_ctx),
		"away_quote": PreMatchCopy.quote(seed + 17, away, home, away_ctx),
		"news": PreMatchCopy.news(seed, home, away, ctx),
	}


static func _preferred(team: Dictionary) -> String:
	var preferred := str(team.get("preferred_formation", ""))
	if preferred != "" and TeamData.is_catalogue(preferred):
		return preferred
	return str(team.get("formation", ""))


static func _tired(xi: Array) -> Array:
	var out: Array = []
	if not SeasonCondition.enabled():
		return out
	for raw in xi:
		var p: Dictionary = raw
		var id := str(p.get("id", ""))
		if id == "":
			continue
		if SeasonCondition.read(id) < SeasonCondition.BAND_GOOD:
			out.append({"id": id, "name": str(p.get("name", "")),
				"band": SeasonCondition.band(SeasonCondition.read(id))})
	return out


static func _absences(club_id: String, competition_id: String, stage: String) -> Array:
	var out := SeasonAvailability.absences(club_id, competition_id)
	var seen := {}
	for row in out:
		seen[str((row as Dictionary).get("player_id", ""))] = true
	for row in CupTied.out_rows(club_id, competition_id, stage):
		if seen.has(str(row.get("player_id", ""))):
			continue
		out.append(row)
	return out


static func _short_label(xi: Array) -> String:
	var bodies := xi.size()
	if bodies >= MatchFloor.MIN_PLAYERS and bodies < 11:
		return "SHORT · %d/11" % bodies
	return ""


static func _joined(lines: Array) -> String:
	return " · ".join(PackedStringArray(lines.filter(func(line) -> bool: return str(line) != "")))


static func cap_notice(competition_id: String, home: Dictionary, away: Dictionary,
		home_xi: Array, away_xi: Array, stage := "") -> String:
	if MarketKorea.CAPS.has(competition_id):
		return korea_notice(competition_id, stage, "%s start %d, %s start %d." % [
			str(home.get("name", "")), MarketKorea.foreigners(home_xi),
			str(away.get("name", "")), MarketKorea.foreigners(away_xi)])
	if competition_id == MarketKorea.CUP:
		return _korea_cup_notice(home, away, home_xi, away_xi)
	if MarketSweden.min_pct(competition_id) >= 0:
		return _sweden_notice(competition_id, home, away, home_xi, away_xi)
	if not MarketJapan.applies(competition_id):
		return ""
	return "Foreign cap %d per matchday squad, Partner Nations exempt — %s start %d, %s start %d." % [
		MarketJapan.cap(competition_id), str(home.get("name", "")),
		MarketJapan.foreign_count(home_xi), str(away.get("name", "")),
		MarketJapan.foreign_count(away_xi)]


static func _sweden_notice(competition_id: String, home: Dictionary, away: Dictionary,
		home_xi: Array, away_xi: Array) -> String:
	var counts: Array = []
	for pair in [[home, home_xi], [away, away_xi]]:
		var team: Dictionary = pair[0]
		var club_id := str(team.get("id", ""))
		if not MarketSweden.applies(competition_id, club_id):
			continue
		var non_homegrown := MarketSweden.non_homegrown_ids(club_id)
		var start := 0
		for raw in pair[1]:
			if raw is Dictionary and non_homegrown.has(str((raw as Dictionary).get("id", ""))):
				start += 1
		counts.append("%s start %d" % [str(team.get("name", "")), start])
	if counts.is_empty():
		return ""
	return "SvFF matchday rule: at least %d%% homegrown, max %d non-homegrown — %s." % [
		MarketSweden.min_pct(competition_id), MarketSweden.non_homegrown_cap(competition_id),
		", ".join(PackedStringArray(counts))]


static func korea_notice(competition_id: String, stage: String, counts: String) -> String:
	var cap := MarketKorea.sheet_cap(competition_id, stage)
	if stage == MarketKorea.CROSS_STAGE:
		return "Promotion-relegation foreign cap %d for both sides — %s" % [cap, counts]
	return "Foreign cap %d per matchday squad, foreign goalkeepers count — %s" % [cap, counts]


static func _korea_cup_notice(home: Dictionary, away: Dictionary, home_xi: Array,
		away_xi: Array) -> String:
	var home_cap := MarketKorea.cup_cap(str(home.get("id", "")))
	var away_cap := MarketKorea.cup_cap(str(away.get("id", "")))
	if home_cap < 0 and away_cap < 0:
		return ""
	return "Korea Cup foreign cap follows each club's league — %s, %s." % [
		_korea_cup_side(home, home_cap, home_xi), _korea_cup_side(away, away_cap, away_xi)]


static func _korea_cup_side(team: Dictionary, cap: int, xi: Array) -> String:
	var label := "max %d" % cap if cap >= 0 else "no cap"
	return "%s %s · %d start" % [str(team.get("name", "")), label,
		MarketKorea.foreigners(xi)]


static func _floor_notice(home: Dictionary, away: Dictionary, home_size: int,
		away_size: int) -> String:
	if not MatchFloor.any_short(home_size, away_size):
		return ""
	if MatchFloor.both_short(home_size, away_size):
		return "BOTH SIDES SHORT — this fixture will be void, no points."
	var short_club := str(home.get("name", "")) if MatchFloor.is_short(home_size) \
		else str(away.get("name", ""))
	return "%s cannot field seven — the fixture is a forfeit." % short_club


static func _stand_in(xi: Array) -> String:
	var picked: Variant = KeeperNomination.pick(xi)
	if picked == null or KeeperNomination.is_keeper(picked):
		return ""
	return str((picked as Dictionary).get("name", ""))


static func _captain(xi: Array) -> String:
	var best := ""
	var best_ovr := -1
	for p in xi:
		if int(p.get("ovr", 0)) > best_ovr:
			best_ovr = int(p.get("ovr", 0))
			best = str(p.get("id", ""))
	return best


static func _positions(season: LeagueSeason, narrative: Dictionary = {}) -> Dictionary:
	var out := {}
	var snap: Dictionary = (narrative.get("table", {}) as Dictionary).get("by_club", {})
	if not snap.is_empty():
		for club in snap.keys():
			out[str(club)] = int((snap[club] as Dictionary).get("position", 0))
		return out
	if season == null or season.record == null:
		return out
	for row in season.record.standings.table():
		out[str(row["club_id"])] = int(row["position"])
	return out


static func _under_pressure(info: Dictionary) -> bool:
	return MatchNarrativeLines.PRESSURE_BANDS.has(str(info.get("band", "")))


static func _unbeaten_run(streak: Dictionary) -> int:
	if str(streak.get("kind", "")) == "unbeaten":
		return int(streak.get("run", 0))
	return 0


static func _form(season: LeagueSeason, club_id: String) -> String:
	if season == null or season.record == null:
		return ""
	var rows := season.record.fixtures.recent(club_id, FORM_LEN)
	var out := ""
	for i in range(rows.size() - 1, -1, -1):
		var fx: Dictionary = rows[i]
		var home := str(fx["home_club_id"]) == club_id
		var mine := int(fx["home_goals"]) if home else int(fx["away_goals"])
		var theirs := int(fx["away_goals"]) if home else int(fx["home_goals"])
		out += "W" if mine > theirs else ("D" if mine == theirs else "L")
	return out


static func _seed(home_id: String, away_id: String, fixture: Dictionary) -> int:
	var text := str(fixture.get("id", "")) if not fixture.is_empty() else home_id + "v" + away_id
	var h := 17
	for i in range(text.length()):
		h = int((h * 31 + text.unicode_at(i)) % 2147483647)
	return h
