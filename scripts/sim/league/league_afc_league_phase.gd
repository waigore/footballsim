class_name LeagueAfcLeaguePhase
extends RefCounted


const ADVANCE := 8


static func spec() -> Dictionary:
	var data: Variant = LeagueAfc.rules(LeagueAfc.ELITE).get("league_stage", {})
	return data if data is Dictionary else {}


static func composition() -> Dictionary:
	var direct: Array = []
	for club in LeagueAfc.entrants(LeagueAfc.ELITE, LeagueAfc.LEAGUE_STAGE):
		direct.append(str(club))
	var winners := LeagueTieStore.winners(LeagueAfc.ELITE, LeagueAfc.PRELIM)
	var clubs := LeagueCupDraw.unique(direct + winners)
	return {"clubs": clubs, "direct": direct, "winners": winners,
		"need": int(spec().get("clubs", 32))}


static func seeds(save: LeagueSave, zone: String) -> Array:
	var built := composition()
	return LeagueAfcSeeds.league_seeds(LeagueAfcSeeds.in_zone(built["direct"], zone),
		LeagueAfc.holder(save, LeagueAfc.ELITE), LeagueAfcSeeds.in_zone(built["winners"], zone))


static func pots(save: LeagueSave, zone: String) -> Array:
	return LeagueAfcSeeds.pots(seeds(save, zone), int(spec().get("pots", 4)))


static func draw(season: LeagueSeason) -> bool:
	if season == null or season.save == null:
		return false
	var built := composition()
	if (built["clubs"] as Array).size() != int(built["need"]):
		return false
	var per_zone := int(spec().get("zone_clubs", 16))
	var rows: Array = []
	for zone in LeagueAfc.ZONES:
		var zone_pots := pots(season.save, str(zone))
		var count := 0
		for pot in zone_pots:
			count += (pot as Array).size()
		if count != per_zone:
			return false
		var assoc := LeagueAfcSeeds.associations(seeds(season.save, str(zone)))
		var rng := LeagueAfcSeeds.rng_for(season.save, "afc-ls|" + str(zone))
		var days := LeagueAfcSwiss.schedule(zone_pots, assoc, rng)
		if days.is_empty():
			return false
		rows.append_array(_rows(str(zone), days, season.save.season_index()))
	_install(rows)
	LeagueTieStore.QuietCache.note_stage(LeagueAfc.ELITE, LeagueAfc.LEAGUE_STAGE)
	season.save.set_status("in_progress")
	return true


static func _rows(zone: String, days: Array, season_index: int) -> Array:
	var dates := matchdays(zone)
	var out: Array = []
	for d in range(days.size()):
		var date := str(dates[mini(d, dates.size() - 1)]) if not dates.is_empty() else ""
		var day: Array = days[d]
		for slot in range(day.size()):
			var pair: Dictionary = day[slot]
			out.append(["afc-%s-%s-%s-%02d-%02d" % [LeagueAfc.ELITE, LeagueAfc.LEAGUE_STAGE,
				zone.left(1), d + 1, slot], LeagueAfc.ELITE, d + 1, date,
				FixtureCalendar.KICKOFF_TIMES[slot % FixtureCalendar.KICKOFF_TIMES.size()],
				str(pair["home"]), str(pair["away"]), "pending", 0, 0,
				LeagueAfc.LEAGUE_STAGE, 0, season_index])
	return out


static func matchdays(zone: String) -> Array:
	var table: Variant = spec().get("matchdays", {})
	if table is Dictionary and (table as Dictionary).get(zone, []) is Array:
		return (table as Dictionary).get(zone, [])
	return table if table is Array else []


static func _install(rows: Array) -> void:
	PLDatabase.execute("DELETE FROM league_fixture WHERE competition_id = ? AND stage = ?;",
		[LeagueAfc.ELITE, LeagueAfc.LEAGUE_STAGE])
	PLDatabase.insert_many("league_fixture",
		["id", "competition_id", "matchday", "kickoff", "kickoff_time", "home_club_id",
		"away_club_id", "status", "watched", "suggested", "stage", "leg", "season_index"],
		rows, "REPLACE")
	LeagueInterest.note_install()
	FixtureScheduler.settle(LeagueSave.current)


static func clubs(zone: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT home_club_id AS c FROM league_fixture WHERE competition_id = ? AND stage = ? "
			+ "UNION SELECT away_club_id FROM league_fixture WHERE competition_id = ? "
			+ "AND stage = ? ORDER BY c;",
			[LeagueAfc.ELITE, LeagueAfc.LEAGUE_STAGE, LeagueAfc.ELITE, LeagueAfc.LEAGUE_STAGE]):
		out.append(str(row["c"]))
	return LeagueAfcSeeds.in_zone(out, zone)


static func table(zone: String) -> Array:
	return LeagueAfcTable.league(LeagueAfc.ELITE, LeagueAfc.LEAGUE_STAGE, clubs(zone))


static func qualifiers(zone: String) -> Array:
	var out: Array = []
	var rows := table(zone)
	for i in range(mini(int(spec().get("advance", ADVANCE)), rows.size())):
		out.append(str((rows[i] as Dictionary)["club_id"]))
	return out
