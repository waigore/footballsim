class_name SeasonStart
extends RefCounted


const EUROPE := "europe"
const SOUTH_AMERICA := "south_america"

const EUROPE_EPOCH := "2026-07-01"
const SOUTH_AMERICA_EPOCH := "2026-01-01"

const TOKEN_EUROPE := "EUROPE"
const TOKEN_SOUTH_AMERICA := "SOUTH AMERICA"
const TOKEN_AUS := "AUS"
const TOKEN_JPN := "JPN"
const TOKEN_KOR := "KOR"
const TOKEN_NORDICS := "NORDICS"
const TOKEN_ORDER := [TOKEN_EUROPE, TOKEN_SOUTH_AMERICA, TOKEN_AUS, TOKEN_JPN, TOKEN_KOR,
	TOKEN_NORDICS]

static var _note_cache := {}


static func south_american(competition_id: String) -> bool:
	return SeasonHemisphere.of(competition_id) == SeasonHemisphere.SOUTH_AMERICA


static func epoch(start: String) -> String:
	return SOUTH_AMERICA_EPOCH if start == SOUTH_AMERICA else EUROPE_EPOCH


static func valid(start: String) -> bool:
	return start == EUROPE or start == SOUTH_AMERICA


static func normalize_start(start: String) -> String:
	return start if valid(start) else EUROPE


static func default_start(calendar_year_tiers: int, split_year_tiers: int) -> String:
	return SOUTH_AMERICA if calendar_year_tiers > split_year_tiers else EUROPE


static func classify(start: String, competition_id: String) -> Dictionary:
	var row := PLRepository.shared().competition(competition_id)
	var raw: Variant = row.get("rules", {})
	var rules: Dictionary = raw if raw is Dictionary else {}
	return classify_rules(rules, start)


static func classify_rules(rules: Dictionary, start: String) -> Dictionary:
	var span := base_span(rules)
	var base_start := str(span[0])
	var base_end := str(span[1])
	var want := normalize_start(start)
	var edge := epoch(want)
	if base_start == "" or base_end == "":
		return {"mode": "opening", "years": 0, "epoch": edge, "start": "", "end": ""}
	if base_start <= edge and edge <= base_end:
		return {"mode": "midseason", "years": 0, "epoch": edge, "start": base_start,
			"end": base_end}
	if base_start > edge:
		var prev_start := FixtureCalendar.add_years(base_start, -1)
		var prev_end := FixtureCalendar.add_years(base_end, -1)
		if prev_start <= edge and edge <= prev_end:
			return {"mode": "midseason", "years": -1, "epoch": edge, "start": prev_start,
				"end": prev_end}
	var years := int(edge.left(4)) - int(base_start.left(4))
	if years < 0:
		years = 0
	var guard := 0
	while FixtureCalendar.add_years(base_start, years) < edge and guard < 8:
		years += 1
		guard += 1
	return {"mode": "opening", "years": years, "epoch": edge,
		"start": FixtureCalendar.add_years(base_start, years),
		"end": FixtureCalendar.add_years(base_end, years)}


static func base_span(rules: Dictionary) -> Array:
	var dates: Array = []
	collect_dates(rules, dates)
	if dates.is_empty():
		return ["", ""]
	dates.sort()
	return [str(dates[0]), str(dates[dates.size() - 1])]


static func collect_dates(value: Variant, out: Array) -> void:
	if value is Dictionary:
		var table: Dictionary = value
		for key in table.keys():
			collect_dates(table[key], out)
	elif value is Array:
		for item in (value as Array):
			collect_dates(item, out)
	elif is_date(value):
		out.append(str(value))


static func is_date(value: Variant) -> bool:
	if not (value is String):
		return false
	var text: String = value
	if text.length() != 10:
		return false
	if text[4] != "-" or text[7] != "-":
		return false
	for index in [0, 1, 2, 3, 5, 6, 8, 9]:
		var code := text.unicode_at(index)
		if code < 48 or code > 57:
			return false
	return true


static func shift_rules(rules: Dictionary, years: int) -> Dictionary:
	if years == 0:
		return rules.duplicate(true)
	return shift_node(rules, years) as Dictionary


static func shift_node(value: Variant, years: int) -> Variant:
	if value is Dictionary:
		var out := {}
		var table: Dictionary = value
		for key in table.keys():
			out[key] = shift_node(table[key], years)
		return out
	if value is Array:
		var out: Array = []
		for item in (value as Array):
			out.append(shift_node(item, years))
		return out
	if is_date(value):
		return FixtureCalendar.add_years(str(value), years)
	return value


static func apply_epoch(rules: Dictionary, _competition_id: String, start: String) -> Dictionary:
	if not valid(start):
		return {"mode": "opening", "years": 0, "epoch": "", "start": str(rules.get("season_start", "")),
			"end": str(rules.get("season_end", ""))}
	var info := classify_rules(rules, start)
	var years := int(info["years"])
	if years != 0:
		var shifted := shift_rules(rules, years)
		rules.clear()
		rules.merge(shifted, true)
	return info


static func region_token(competition_id: String) -> String:
	var row := PLRepository.shared().competition(competition_id)
	var country := str(row.get("country", ""))
	if country == "":
		country = LeagueTiers.country_of(competition_id)
	if country == "Japan":
		return TOKEN_JPN
	var cycle := SeasonHemisphere.of(competition_id)
	if cycle == SeasonHemisphere.SOUTH_AMERICA:
		return TOKEN_SOUTH_AMERICA
	if cycle == SeasonHemisphere.KOREA:
		return TOKEN_KOR
	if cycle == SeasonHemisphere.NORWAY or cycle == SeasonHemisphere.SWEDEN:
		return TOKEN_NORDICS
	if cycle == SeasonHemisphere.AUSTRALIA:
		return TOKEN_AUS
	return TOKEN_EUROPE


static func midseason_note(start: String, competitions: Array) -> String:
	if not valid(start) or competitions.is_empty():
		return ""
	var ids: Array = []
	for raw in competitions:
		var cid := str(raw)
		if cid != "" and not ids.has(cid):
			ids.append(cid)
	ids.sort()
	var key := "%s|%s|%d" % [start, ",".join(PackedStringArray(ids)), PLDatabase.db_epoch]
	if _note_cache.has(key):
		return str(_note_cache[key])
	var token_labels := {}
	var token_order: Array = []
	for cid in ids:
		var info := classify(start, str(cid))
		if str(info.get("mode", "")) != "midseason":
			continue
		var token := region_token(str(cid))
		if token == "":
			continue
		var label := _note_label(info)
		if label == "":
			continue
		if not token_labels.has(token):
			token_labels[token] = label
			token_order.append(token)
	token_order.sort_custom(func(a: String, b: String) -> bool:
		return TOKEN_ORDER.find(a) < TOKEN_ORDER.find(b)
	)
	var labels: Array = []
	var groups := {}
	var group_order: Array = []
	for raw in token_order:
		var token := str(raw)
		var label := str(token_labels.get(token, ""))
		if not groups.has(label):
			groups[label] = []
			group_order.append(label)
		(groups[label] as Array).append(token)
	for raw in group_order:
		var label := str(raw)
		var tokens: Array = groups[label]
		var noun := "LANDS" if tokens.size() == 1 else "LAND"
		labels.append("%s %s MID-SEASON (%s)" % [" / ".join(PackedStringArray(tokens)),
			noun, label])
	var note := " · ".join(PackedStringArray(labels))
	_note_cache[key] = note
	return note


static func _note_label(info: Dictionary) -> String:
	var aligned := str(info.get("start", ""))
	if aligned.length() < 4:
		return ""
	var year := int(aligned.left(4))
	if int(info.get("years", 0)) == 0:
		return "%d" % year
	return "%d–%02d" % [year, (year + 1) % 100]
