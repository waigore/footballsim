class_name CustomCompetitionLeagueRules
extends RefCounted


const MAX_CLUBS := 40
const MAX_GROUPS := 8
const REST_DAYS := 3
const MAX_MATCHDAYS := 80
const MAX_MEETINGS := 4
const MAX_SEASON_DAYS := 366
const COUNT_KEYS := ["promotion_places", "promotion_playoff_places", "relegation_places",
	"relegation_playoff_places", "playout_places", "permanence_places", "floor_places",
	"europe_playoff_places", "ucl_places", "uel_places", "uecl_places"]
const FLAG_KEYS := ["closed", "h2h_tiebreak", "h2h_both_legs", "gd_gf_before_h2h",
	"wins_before_gd", "fill_to_matchdays"]
const TIEBREAKS := ["points", "gd", "gf", "wins", "h2h_points", "h2h_gd", "h2h_gf",
	"h2h_away_games", "fair_play",
	"away_gf", "away_gd", "away_goals_rate", "home_gd", "home_goals_rate", "lots", "club_name",
	"name"]
const SPLIT_POINTS := ["full", "halved"]


static func validate(rules: Dictionary, ctx: Dictionary) -> Array:
	var errors: Array = []
	var clubs := int(rules.get("clubs", 0))
	var matchdays := int(rules.get("matchdays", 0))
	if not CustomClubSchema.whole_in(rules.get("clubs"), 2, MAX_CLUBS):
		errors.append("rules.clubs: must be 2 to %d" % MAX_CLUBS)
		return errors
	if not CustomClubSchema.whole_in(rules.get("matchdays"), 1, MAX_MATCHDAYS):
		errors.append("rules.matchdays: must be 1 to %d" % MAX_MATCHDAYS)
		return errors
	errors.append_array(_points(rules))
	errors.append_array(_counts(rules, clubs))
	errors.append_array(_flags(rules))
	errors.append_array(_choices(rules, ctx))
	errors.append_array(_shape(rules, clubs, matchdays))
	errors.append_array(_tiebreaks(rules.get("tiebreak_order", [])))
	errors.append_array(_periods(str(rules.get("period_rounds", "")), matchdays))
	errors.append_array(CustomCompetitionCupRules.bench(rules.get("bench")))
	errors.append_array(calendar(rules))
	return errors


static func _points(rules: Dictionary) -> Array:
	var errors: Array = []
	if not CustomClubSchema.whole_in(rules.get("win_points"), 1, 5):
		errors.append("rules.win_points: must be 1 to 5")
	elif not CustomClubSchema.whole_in(rules.get("draw_points"), 0, int(rules["win_points"])):
		errors.append("rules.draw_points: must be 0 to the points for a win")
	var bias: Variant = rules.get("weekend_bias", 0.85)
	if not (bias is float or bias is int) or float(bias) < 0.0 or float(bias) > 1.0:
		errors.append("rules.weekend_bias: must be a number from 0.0 to 1.0")
	return errors


static func _counts(rules: Dictionary, clubs: int) -> Array:
	var errors: Array = []
	for key in COUNT_KEYS:
		if rules.has(key) and not CustomClubSchema.whole_in(rules[key], 0, clubs):
			errors.append("rules.%s: must be 0 to %d" % [key, clubs])
	if not errors.is_empty():
		return errors
	var top := int(rules.get("promotion_places", 0)) + int(rules.get("promotion_playoff_places", 0))
	var bottom := int(rules.get("relegation_places", 0)) \
		+ int(rules.get("relegation_playoff_places", 0)) + int(rules.get("playout_places", 0))
	if top + bottom > clubs:
		errors.append("rules.relegation_places: %d up and %d down do not fit %d clubs"
			% [top, bottom, clubs])
	if rules.has("promedio_years") and not CustomClubSchema.whole_in(rules["promedio_years"], 0, 5):
		errors.append("rules.promedio_years: must be 0 to 5")
	if rules.has("annual_matchdays") \
			and not CustomClubSchema.whole_in(rules["annual_matchdays"], 0, MAX_MATCHDAYS):
		errors.append("rules.annual_matchdays: must be 0 to %d" % MAX_MATCHDAYS)
	return errors


static func _flags(rules: Dictionary) -> Array:
	var errors: Array = []
	for key in FLAG_KEYS:
		if rules.has(key) and not rules[key] is bool:
			errors.append("rules.%s: must be true or false" % key)
	return errors


static func _choices(rules: Dictionary, ctx: Dictionary) -> Array:
	var errors: Array = []
	var cat: Dictionary = ctx.get("catalogue", {})
	var formats := CustomCompetitionCatalogue.values_of(cat, "playoff_format")
	if not formats.has(str(rules.get("playoff_format", ""))):
		errors.append("rules.playoff_format: must be empty or one of %s"
			% ", ".join(formats.slice(1)))
	var cycles := cycles(cat)
	if not cycles.has(str(rules.get("cycle", ""))):
		errors.append("rules.cycle: must be empty or one of %s" % ", ".join(cycles.slice(1)))
	if rules.has("split_points") and not SPLIT_POINTS.has(str(rules["split_points"])):
		errors.append("rules.split_points: must be one of %s" % ", ".join(SPLIT_POINTS))
	return errors


static func cycles(cat: Dictionary) -> Array:
	var out := CustomCompetitionCatalogue.values_of(cat, "cycle")
	for region in LeagueRegions.regions():
		var cycle := str((region as Dictionary).get("cycle", ""))
		if not out.has(cycle):
			out.append(cycle)
	return out


static func _shape(rules: Dictionary, clubs: int, matchdays: int) -> Array:
	var errors: Array = []
	if not CustomClubSchema.whole_in(rules.get("groups", 1), 1, MAX_GROUPS):
		return ["rules.groups: must be 1 to %d groups of rules.clubs each" % MAX_GROUPS]
	var zones := int(rules.get("zones", 0)) if rules.get("zones", 0) is int \
		or rules.get("zones", 0) is float else -1
	if zones != 0 and (zones < 2 or zones > 4 or zones * int(rules.get("zone_size", 0)) != clubs):
		return ["rules.zones: must be 0, or 2 to 4 zones whose zone_size adds up to %d" % clubs]
	errors.append_array(_split(rules, clubs, matchdays))
	errors.append_array(_finals(rules.get("finals"), clubs))
	if not errors.is_empty() or zones != 0 or bool(rules.get("fill_to_matchdays", false)):
		return errors
	var per := clubs - 1 if clubs % 2 == 0 else clubs
	var played := int(rules.get("split_after", matchdays))
	var label := "split_after" if rules.has("split_after") else "matchdays"
	if played < per or played > per * MAX_MEETINGS:
		errors.append("rules.%s: %d must cover 1 to %d round-robins of %d rounds"
			% [label, played, MAX_MEETINGS, per])
	return errors


static func _split(rules: Dictionary, clubs: int, matchdays: int) -> Array:
	if not rules.has("split_after"):
		return []
	if not CustomClubSchema.whole_in(rules["split_after"], 1, matchdays - 1):
		return ["rules.split_after: must be 1 to %d" % (matchdays - 1)]
	var bands: Variant = rules.get("split_bands", [])
	if bands is Array and not (bands as Array).is_empty():
		var total := 0
		for band in bands:
			if not CustomClubSchema.whole_in(band, 2, clubs):
				return ["rules.split_bands: every band needs at least 2 clubs"]
			total += int(band)
		if total != clubs or (bands as Array).size() > 3:
			return ["rules.split_bands: 2 or 3 bands must add up to %d clubs" % clubs]
		return []
	var size: Variant = rules.get("split_size", clubs / 2)
	if not CustomClubSchema.whole_in(size, 2, clubs - 2) or clubs % int(size) != 0:
		return ["rules.split_size: must divide %d clubs into bands of at least 2" % clubs]
	return []


static func _finals(raw: Variant, clubs: int) -> Array:
	if raw == null:
		return []
	if not raw is Dictionary:
		return ["rules.finals: must be an object"]
	var block: Dictionary = raw
	if not CustomClubSchema.whole_in(block.get("qualifiers"), 2, clubs):
		return ["rules.finals.qualifiers: must be 2 to %d" % clubs]
	for key in ["extra_time", "away_goals"]:
		if block.has(key) and not block[key] is bool:
			return ["rules.finals.%s: must be true or false" % key]
	return []


static func _tiebreaks(raw: Variant) -> Array:
	if not raw is Array:
		return ["rules.tiebreak_order: must be a list"]
	var order: Array = raw
	if order.is_empty():
		return []
	if str(order[0]) != "points":
		return ["rules.tiebreak_order: must start with points"]
	var seen := {}
	for token in order:
		if not TIEBREAKS.has(str(token)) or seen.has(str(token)):
			return ["rules.tiebreak_order: %s is unknown or repeated" % str(token)]
		seen[str(token)] = true
	return []


static func _periods(text: String, matchdays: int) -> Array:
	if text == "":
		return []
	var expect := 1
	for span in text.split(","):
		var parts := span.split("-")
		if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int() \
				or int(parts[0]) != expect or int(parts[1]) < int(parts[0]):
			return ["rules.period_rounds: write back-to-back spans like 1-9,10-19"]
		expect = int(parts[1]) + 1
	if expect - 1 != matchdays:
		return ["rules.period_rounds: the spans must end on matchday %d" % matchdays]
	return []


static func calendar(rules: Dictionary) -> Array:
	var start := str(rules.get("season_start", ""))
	var end := str(rules.get("season_end", ""))
	if not CustomClubSchema.date_ok(start):
		return ["rules.season_start: must be a real date written YYYY-MM-DD"]
	if not CustomClubSchema.date_ok(end):
		return ["rules.season_end: must be a real date written YYYY-MM-DD"]
	var span := days(start, end)
	if span < 0 or span > MAX_SEASON_DAYS:
		return ["rules.season_end: must fall 0 to %d days after season_start" % MAX_SEASON_DAYS]
	var rest := 0
	if rules.has("winter_break"):
		var gap: Variant = rules["winter_break"]
		var from := str((gap as Dictionary).get("from", "")) if gap is Dictionary else ""
		var to := str((gap as Dictionary).get("to", "")) if gap is Dictionary else ""
		if not CustomClubSchema.date_ok(from) or not CustomClubSchema.date_ok(to) \
				or from < start or to > end or to <= from:
			return ["rules.winter_break: from and to must be dates inside the season, in order"]
		rest = days(from, to)
	if not rules.has("matchdays"):
		return []
	var slots := (span - rest) / REST_DAYS + 1
	if not CustomClubSchema.whole_in(rules.get("midweek_matchdays", 0), 0,
			int(rules["matchdays"])):
		return ["rules.midweek_matchdays: must be 0 to %d" % int(rules["matchdays"])]
	if int(rules["matchdays"]) > slots:
		return ["rules.matchdays: %d matchdays do not fit this season window (at most %d with "
			% [int(rules["matchdays"]), slots] + "%d days between matchdays)" % REST_DAYS]
	return []


static func total(rules: Dictionary) -> int:
	return int(rules.get("clubs", 0)) * maxi(int(rules.get("groups", 1)), 1)


static func days(from: String, to: String) -> int:
	var a := Time.get_unix_time_from_datetime_string(from + "T00:00:00")
	var b := Time.get_unix_time_from_datetime_string(to + "T00:00:00")
	return int(round((b - a) / 86400.0))
