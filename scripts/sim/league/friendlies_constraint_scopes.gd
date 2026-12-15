class_name FriendliesConstraintScopes
extends ConstraintDomain


const ID_DATE := "C-FRIEND-01"
const ID_BAND := "C-FRIEND-02"
const ID_EFFECTS := "C-FRIEND-03"
const ID_CARDS := "C-FRIEND-04"
const ID_FORMATS := "C-FRIEND-05"
const ID_PAIRING := "C-FRIEND-06"
const ID_CLASH := "C-FRIEND-07"
const ID_COVER := "C-FRIEND-08"


static func collect() -> Array:
	var found: Array = []
	found.append_array(_double_booked())
	found.append_array(_tie_band())
	found.append_array(_non_effects())
	found.append_array(_cup_formats())
	found.append_array(_pairing())
	found.append_array(_no_clash())
	found.append_array(_coverage())
	return found


static func _friendly_ids() -> Array:
	return Friendlies.competition_ids()


static func _friendly_fixtures() -> Array:
	var ids := _friendly_ids()
	if ids.is_empty():
		return []
	var marks := ConstraintCommon.marks(ids.size())
	var binds: Array = []
	for cid in ids:
		binds.append(str(cid))
	return PLDatabase.rows(
		"SELECT * FROM league_fixture WHERE competition_id IN (" + marks
		+ ") ORDER BY kickoff, id;", binds)


static func _double_booked() -> Array:
	var found: Array = []
	var seen := {}
	for raw in _friendly_fixtures():
		var fx: Dictionary = raw
		var date := str(fx.get("kickoff", ""))
		for key in ["home_club_id", "away_club_id"]:
			var club := str(fx.get(key, ""))
			var mark := "%s|%s" % [date, club]
			if seen.has(mark):
				found.append(breach(ID_DATE, "%s plays two friendly fixtures on %s"
					% [club, date]))
			seen[mark] = true
	return found


static func _active_leagues() -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT competition_id FROM save_competition WHERE active = 1 "
			+ "ORDER BY position, competition_id;"):
		out.append(str(row["competition_id"]))
	if not out.is_empty():
		return out
	var meta := PLDatabase.row("SELECT value FROM save_meta WHERE key = 'competitions';")
	for part in str(meta.get("value", "")).split(",", false):
		if part != "":
			out.append(part)
	if not out.is_empty():
		return out
	for row in PLDatabase.rows("SELECT id, rules FROM competition ORDER BY rowid;"):
		var parsed: Variant = JSON.parse_string(str(row.get("rules", "{}")))
		if parsed is Dictionary and str((parsed as Dictionary).get("kind", "league")) == "league":
			out.append(str(row["id"]))
	return out


static func _active_clubs() -> Array:
	var leagues := _active_leagues()
	if leagues.is_empty():
		return []
	var marks := ConstraintCommon.marks(leagues.size())
	var binds: Array = []
	for cid in leagues:
		binds.append(str(cid))
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE stub = 0 AND competition_id IN (" + marks
			+ ") ORDER BY id;", binds):
		out.append(str(row["id"]))
	return out


static func _tie_band() -> Array:
	var friendly := _friendly_fixtures()
	if friendly.is_empty():
		return []
	var counts := {}
	for raw in friendly:
		var fx: Dictionary = raw
		for key in ["home_club_id", "away_club_id"]:
			var club := str(fx.get(key, ""))
			counts[club] = int(counts.get(club, 0)) + 1
	var found: Array = []
	for club in _active_clubs():
		var n := int(counts.get(str(club), 0))
		if n < Friendlies.MIN_TIES or n > Friendlies.MAX_TIES:
			found.append(breach(ID_BAND, "%s plays %d pre-season ties, outside %d-%d"
				% [str(club), n, Friendlies.MIN_TIES, Friendlies.MAX_TIES]))
	return found


static func _non_effects() -> Array:
	var ids := _friendly_ids()
	if ids.is_empty():
		return []
	var found: Array = []
	var marks := ConstraintCommon.marks(ids.size())
	var binds: Array = []
	for cid in ids:
		binds.append(str(cid))
	for row in PLDatabase.rows(
			"SELECT DISTINCT competition_id FROM league_table WHERE competition_id IN ("
			+ marks + ") ORDER BY competition_id;", binds):
		found.append(breach(ID_EFFECTS, "%s wrote a league table"
			% str(row["competition_id"])))
	for row in PLDatabase.rows(
			"SELECT DISTINCT competition_id FROM league_player_stat WHERE competition_id IN ("
			+ marks + ") ORDER BY competition_id;", binds):
		found.append(breach(ID_EFFECTS, "%s wrote season player stats"
			% str(row["competition_id"])))
	for row in PLDatabase.rows(
			"SELECT COUNT(*) AS n FROM match_event e JOIN league_fixture f "
			+ "ON f.id = e.fixture_id WHERE e.kind = ? AND f.competition_id IN ("
			+ marks + ");", [CupTied.APPEARANCE] + binds):
		if int(row.get("n", 0)) > 0:
			found.append(breach(ID_EFFECTS, "friendlies wrote %d cup-tied appearances"
				% int(row["n"])))
	for row in PLDatabase.rows(
			"SELECT DISTINCT competition_id FROM league_discipline WHERE competition_id IN ("
			+ marks + ") ORDER BY competition_id;", binds):
		found.append(breach(ID_CARDS, "%s wrote a discipline row"
			% str(row["competition_id"])))
	for row in PLDatabase.rows(
			"SELECT competition_id, kind FROM league_absence WHERE competition_id IN ("
			+ marks + ") GROUP BY competition_id, kind;", binds):
		found.append(breach(ID_CARDS, "%s scoped a %s row to a friendly"
			% [str(row["competition_id"]), str(row["kind"])]))
	return found


static func _cup_formats() -> Array:
	var found: Array = []
	var ids := _friendly_ids()
	for cid in ids:
		var shape := Friendlies.format(str(cid))
		if shape == Friendlies.FORMAT_AUDI:
			found.append_array(_audi_breaches(str(cid)))
		elif shape == Friendlies.FORMAT_EMIRATES:
			found.append_array(_emirates_breaches(str(cid)))
		elif shape == Friendlies.FORMAT_ICC:
			found.append_array(_icc_breaches(str(cid)))
	return found


static func _club_known() -> Dictionary:
	var out := {}
	for row in PLDatabase.rows("SELECT id FROM club;"):
		out[str(row["id"])] = true
	return out


static func _audi_breaches(cid: String) -> Array:
	var found: Array = []
	var rules := Friendlies.rules(cid)
	var known := _club_known()
	var ties := PLDatabase.rows(
		"SELECT * FROM cup_tie WHERE competition_id = ? AND round_id = 'SF' ORDER BY tie_index;",
		[cid])
	if ties.size() != 2:
		found.append(breach(ID_FORMATS, "%s has %d semi-finals, not two" % [cid, ties.size()]))
		return found
	var clubs := {}
	for raw in ties:
		var tie: Dictionary = raw
		for key in ["home_club_id", "away_club_id"]:
			var club := str(tie.get(key, ""))
			if not known.has(club):
				found.append(breach(ID_FORMATS, "%s names unknown club %s" % [cid, club]))
			clubs[club] = true
	if clubs.size() != 4:
		found.append(breach(ID_FORMATS, "%s semi-finals hold %d clubs, not four"
			% [cid, clubs.size()]))
	if str(rules.get("host_venue", "")) == "":
		found.append(breach(ID_FORMATS, "%s names no host stadium" % cid))
	var fixtures := _comp_fixtures(cid)
	for raw in fixtures:
		var fx: Dictionary = raw
		if int(fx.get("extra_time", 0)) == 1:
			found.append(breach(ID_FORMATS, "%s played extra time" % str(fx["id"])))
		if str(fx.get("venue", "")) == "":
			found.append(breach(ID_FORMATS, "%s has no venue" % str(fx["id"])))
		if str(fx.get("status", "")) != "played":
			continue
		var hg := int(fx.get("home_goals", 0))
		var ag := int(fx.get("away_goals", 0))
		if hg == ag:
			var ph := int(fx.get("pens_home", -1))
			var pa := int(fx.get("pens_away", -1))
			if ph < 0 or pa < 0 or ph == pa:
				found.append(breach(ID_FORMATS, "%s level tie took no kicks" % str(fx["id"])))
	var finals := PLDatabase.rows(
		"SELECT * FROM cup_tie WHERE competition_id = ? AND round_id = 'F';", [cid])
	var thirds := PLDatabase.rows(
		"SELECT * FROM cup_tie WHERE competition_id = ? AND round_id = 'TP';", [cid])
	if finals.size() > 1 or thirds.size() > 1:
		found.append(breach(ID_FORMATS, "%s installed duplicate finals" % cid))
	if not finals.is_empty():
		var final_clubs := {}
		for raw in finals + thirds:
			var tie: Dictionary = raw
			final_clubs[str(tie["home_club_id"])] = true
			final_clubs[str(tie["away_club_id"])] = true
		if final_clubs.size() != 4:
			found.append(breach(ID_FORMATS,
				"%s finals day holds %d clubs, not four" % [cid, final_clubs.size()]))
	return found


static func _emirates_breaches(cid: String) -> Array:
	var found: Array = []
	var fixtures := _comp_fixtures(cid)
	if fixtures.size() != 4:
		found.append(breach(ID_FORMATS, "%s holds %d fixtures, not four" % [cid, fixtures.size()]))
		return found
	var counts := {}
	var venues := {}
	for raw in fixtures:
		var fx: Dictionary = raw
		for key in ["home_club_id", "away_club_id"]:
			var club := str(fx.get(key, ""))
			counts[club] = int(counts.get(club, 0)) + 1
		venues[str(fx.get("venue", ""))] = true
		if str(fx.get("venue", "")) == "":
			found.append(breach(ID_FORMATS, "%s has no venue" % str(fx["id"])))
		if int(fx.get("extra_time", 0)) == 1:
			found.append(breach(ID_FORMATS, "%s played extra time" % str(fx["id"])))
	if counts.size() != 4:
		found.append(breach(ID_FORMATS, "%s holds %d clubs, not four" % [cid, counts.size()]))
	for club in counts:
		if int(counts[club]) != 2:
			found.append(breach(ID_FORMATS, "%s plays %d games, not two"
				% [str(club), int(counts[club])]))
	return found


static func _icc_breaches(cid: String) -> Array:
	var found: Array = []
	var fixtures := _comp_fixtures(cid)
	var counts := {}
	var venues := {}
	for raw in fixtures:
		var fx: Dictionary = raw
		for key in ["home_club_id", "away_club_id"]:
			var club := str(fx.get(key, ""))
			counts[club] = int(counts.get(club, 0)) + 1
		var venue := str(fx.get("venue", ""))
		if venue == "":
			found.append(breach(ID_FORMATS, "%s has no neutral venue" % str(fx["id"])))
		venues[venue] = true
		if int(fx.get("extra_time", 0)) == 1:
			found.append(breach(ID_FORMATS, "%s played extra time" % str(fx["id"])))
		if str(fx.get("status", "")) == "played":
			var hg := int(fx.get("home_goals", 0))
			var ag := int(fx.get("away_goals", 0))
			if hg == ag:
				var ph := int(fx.get("pens_home", -1))
				var pa := int(fx.get("pens_away", -1))
				if ph < 0 or pa < 0 or ph == pa:
					found.append(breach(ID_FORMATS, "%s level tie took no kicks" % str(fx["id"])))
	if counts.size() < 6 or counts.size() > 8:
		found.append(breach(ID_FORMATS, "%s holds %d clubs, outside 6-8" % [cid, counts.size()]))
	for club in counts:
		if int(counts[club]) != 3:
			found.append(breach(ID_FORMATS, "%s plays %d games, not three"
				% [str(club), int(counts[club])]))
	if venues.size() < 2:
		found.append(breach(ID_FORMATS, "%s uses fewer than two venues" % cid))
	return found


static func _comp_fixtures(cid: String) -> Array:
	return PLDatabase.rows(
		"SELECT * FROM league_fixture WHERE competition_id = ? ORDER BY kickoff, id;", [cid])


static func _pairing() -> Array:
	var found: Array = []
	var oneoffs: Array = []
	for cid in _friendly_ids():
		if Friendlies.format(str(cid)) == Friendlies.FORMAT_ONEOFF:
			oneoffs.append_array(_comp_fixtures(str(cid)))
	if oneoffs.is_empty():
		return found
	var nations := {}
	var clubs := {}
	for cid in _active_leagues():
		var country := LeagueTiers.country_of(str(cid))
		if country != "":
			nations[country] = true
	var for_club := {}
	for row in PLDatabase.rows("SELECT id, competition_id FROM club WHERE stub = 0;"):
		for_club[str(row["id"])] = LeagueTiers.country_of(str(row["competition_id"]))
	clubs = for_club
	var multi := nations.size() > 1
	var cross := false
	for raw in oneoffs:
		var fx: Dictionary = raw
		if str(fx.get("venue", "")) == "":
			found.append(breach(ID_PAIRING, "%s has no neutral venue" % str(fx["id"])))
		var home := str(fx.get("home_club_id", ""))
		var away := str(fx.get("away_club_id", ""))
		var hn := str(clubs.get(home, ""))
		var an := str(clubs.get(away, ""))
		if hn != "" and an != "" and hn != an:
			cross = true
		if not multi and hn != "" and an != "" and hn != an:
			found.append(breach(ID_PAIRING, "%s paired two nations in a single-nation save"
				% str(fx["id"])))
	if multi and not cross:
		found.append(breach(ID_PAIRING, "no one-off friendly paired across nations"))
	return found


static func _no_clash() -> Array:
	var found: Array = []
	var supercup := {}
	for row in PLDatabase.rows(
			"SELECT DISTINCT f.kickoff, f.competition_id FROM league_fixture f "
			+ "WHERE f.status <> 'played' AND f.stage <> ?;", [TieReports.STAGE]):
		if LeagueCup.kind(str(row.get("competition_id", ""))) == "supercup":
			supercup[str(row["kickoff"])] = true
	var first_league := {}
	for row in PLDatabase.rows(
			"SELECT kickoff, home_club_id, away_club_id, competition_id FROM league_fixture "
			+ "WHERE stage <> ?;", [TieReports.STAGE]):
		var cid := str(row.get("competition_id", ""))
		if Friendlies.is_friendly(cid) or LeagueCup.kind(cid) != "league":
			continue
		var date := str(row["kickoff"])
		for key in ["home_club_id", "away_club_id"]:
			var club := str(row.get(key, ""))
			if not first_league.has(club) or date < str(first_league[club]):
				first_league[club] = date
	for raw in _friendly_fixtures():
		var fx: Dictionary = raw
		var date := str(fx.get("kickoff", ""))
		if supercup.has(date):
			found.append(breach(ID_CLASH, "%s clashes with a supercup date %s"
				% [str(fx["id"]), date]))
		for key in ["home_club_id", "away_club_id"]:
			var club := str(fx.get(key, ""))
			if first_league.has(club) and date >= str(first_league[club]):
				found.append(breach(ID_CLASH, "%s is not before matchweek one for %s"
					% [str(fx["id"]), club]))
	return found


static func _coverage() -> Array:
	var found: Array = []
	var hosted := {}
	var tours := {}
	for cid in _friendly_ids():
		var rules := Friendlies.rules(str(cid))
		if bool(rules.get("hosted", false)):
			hosted[str(rules.get("country", ""))] = true
		if bool(rules.get("tour", false)):
			var shape := str(rules.get("format", ""))
			tours[shape] = int(tours.get(shape, 0)) + 1
	for cid in _active_leagues():
		if LeagueTiers.tier_of(str(cid)) != 0:
			continue
		var country := LeagueTiers.country_of(str(cid))
		if country != "" and not hosted.has(country):
			found.append(breach(ID_COVER, "%s has no hosted friendly cup" % country))
	for shape in [Friendlies.FORMAT_AUDI, Friendlies.FORMAT_EMIRATES, Friendlies.FORMAT_ICC]:
		if int(tours.get(shape, 0)) != 1:
			found.append(breach(ID_COVER, "%d %s tour cups, not one"
				% [int(tours.get(shape, 0)), shape]))
	if tours.size() > 3:
		found.append(breach(ID_COVER, "found %d tour cup styles, not three" % tours.size()))
	return found
