class_name CustomCompetitionCupRules
extends RefCounted


const HOSTS := ["draw", "lower", "lower_two", "higher", "champion", "neutral"]
const MAX_ROUNDS := 12
const GROUP_ROUND := "GS"
const CONTINENTAL_KEYS := ["afc", "byes", "semi_finals"]


static func validate(rules: Dictionary, kind: String, ctx: Dictionary = {}) -> Array:
	var errors: Array = []
	errors.append_array(CustomCompetitionLeagueRules.calendar(rules))
	errors.append_array(bench(rules.get("bench")))
	var europe: Variant = rules.get("europe", {})
	if not europe is Dictionary or not (europe as Dictionary).is_empty():
		errors.append("rules.europe: custom cups earn no continental places in version 1")
	for key in CONTINENTAL_KEYS:
		if rules.has(key):
			errors.append("rules.%s: not supported in a custom competition" % key)
	var cat: Dictionary = ctx.get("catalogue", {})
	if not CustomCompetitionLeagueRules.cycles(cat).has(str(rules.get("cycle", ""))):
		errors.append("rules.cycle: is not a known calendar cycle")
	var rounds: Variant = rules.get("rounds")
	if not rounds is Array or (rounds as Array).is_empty() \
			or (rounds as Array).size() > MAX_ROUNDS:
		errors.append("rules.rounds: need 1 to %d rounds" % MAX_ROUNDS)
		return errors
	if not rules.get("entrants") is Dictionary:
		errors.append("rules.entrants: missing")
		return errors
	for i in range((rounds as Array).size()):
		errors.append_array(_round(rounds[i], i, rules))
	if not errors.is_empty():
		return errors
	errors.append_array(_group(rules))
	if errors.is_empty():
		errors.append_array(arithmetic(rules))
	if errors.is_empty() and kind == "supercup":
		errors.append_array(_supercup(rules))
	return errors


static func _round(raw: Variant, index: int, rules: Dictionary) -> Array:
	var label := "rules.rounds[%d]" % index
	if not raw is Dictionary:
		return ["%s: must be an object" % label]
	var row: Dictionary = raw
	var errors: Array = []
	var id := str(row.get("id", ""))
	if id.strip_edges() == "":
		errors.append("%s.id: must not be empty" % label)
	for j in range(index):
		var earlier: Variant = (rules["rounds"] as Array)[j]
		if earlier is Dictionary and str((earlier as Dictionary).get("id", "")) == id:
			errors.append("%s.id: %s is used twice" % [label, id])
	if str(row.get("name", "")).strip_edges() == "":
		errors.append("%s.name: must not be empty" % label)
	var low := 0 if index == 0 and id == GROUP_ROUND else 1
	if not CustomClubSchema.whole_in(row.get("legs"), low, 2):
		errors.append("%s.legs: must be 1 or 2" % label)
	if row.has("host") and not HOSTS.has(str(row["host"])):
		errors.append("%s.host: must be one of %s" % [label, ", ".join(HOSTS)])
	for key in ["extra_time", "away_goals"]:
		if row.has(key) and not row[key] is bool:
			errors.append("%s.%s: must be true or false" % [label, key])
	if row.has("venue") and not row["venue"] is String:
		errors.append("%s.venue: must be text" % label)
	if row.has("ties") and not CustomClubSchema.whole_in(row["ties"], 1, 512):
		errors.append("%s.ties: must be 1 to 512" % label)
	errors.append_array(_dates(row, index, rules, label))
	return errors


static func _dates(row: Dictionary, index: int, rules: Dictionary, label: String) -> Array:
	var date := str(row.get("date", ""))
	if not CustomClubSchema.date_ok(date):
		return ["%s.date: must be a real date written YYYY-MM-DD" % label]
	if date < str(rules.get("season_start", "")) or date > str(rules.get("season_end", "")):
		return ["%s.date: %s falls outside the season" % [label, date]]
	if index > 0:
		var previous: Variant = (rules["rounds"] as Array)[index - 1]
		var before := str((previous as Dictionary).get("date", "")) if previous is Dictionary \
			else ""
		if date < before:
			return ["%s.date: comes before the previous round" % label]
	var second := str(row.get("second_leg", ""))
	if second != "" and (not CustomClubSchema.date_ok(second) or second < date
			or second > str(rules.get("season_end", ""))):
		return ["%s.second_leg: must be a date on or after the first leg, inside the season" % label]
	return []


static func _group(rules: Dictionary) -> Array:
	if not rules.has("group_stage"):
		return []
	var block: Variant = rules["group_stage"]
	var first: Dictionary = (rules["rounds"] as Array)[0]
	if not block is Dictionary or str(first.get("id", "")) != GROUP_ROUND \
			or int(first.get("legs", -1)) != 0:
		return ["rules.group_stage: needs an object and a first round with id GS and legs 0"]
	var groups: Variant = (block as Dictionary).get("groups")
	var size: Variant = (block as Dictionary).get("size")
	if not CustomClubSchema.whole_in(groups, 1, 16) or not CustomClubSchema.whole_in(size, 3, 6):
		return ["rules.group_stage: needs 1 to 16 groups of 3 to 6 clubs"]
	if not CustomClubSchema.whole_in((block as Dictionary).get("advance"), 1, int(size) - 1):
		return ["rules.group_stage.advance: must be 1 to %d" % (int(size) - 1)]
	return []


static func arithmetic(rules: Dictionary) -> Array:
	var entrants: Dictionary = rules["entrants"]
	var ids: Array = (rules["rounds"] as Array).map(func(r): return str((r as Dictionary)["id"]))
	for key in entrants:
		if not ids.has(str(key)):
			return ["rules.entrants.%s: is not a round" % str(key)]
		if not CustomClubSchema.whole_in(entrants[key], 1, 1024):
			return ["rules.entrants.%s: must be 1 to 1024" % str(key)]
	var alive := 0
	for i in range(ids.size()):
		var row: Dictionary = (rules["rounds"] as Array)[i]
		var field := alive + int(entrants.get(ids[i], 0))
		if i == 0 and ids[i] == GROUP_ROUND:
			var block: Dictionary = rules["group_stage"]
			if field != int(block["groups"]) * int(block["size"]):
				return ["rules.entrants.GS: %d clubs do not fill %d groups of %d" % [field,
					int(block["groups"]), int(block["size"])]]
			alive = int(block["groups"]) * int(block["advance"])
			continue
		if field < 2 or field % 2 != 0:
			return ["rules.rounds[%d]: %d clubs cannot be paired into ties" % [i, field]]
		if row.has("ties") and int(row["ties"]) * 2 != field:
			return ["rules.rounds[%d].ties: %d ties need %d clubs, but %d arrive" % [i,
				int(row["ties"]), int(row["ties"]) * 2, field]]
		alive = field / 2
	if alive != 1:
		return ["rules.rounds: the last round must be a single final (it leaves %d clubs)" % alive]
	return []


static func _supercup(rules: Dictionary) -> Array:
	var size := (rules["rounds"] as Array).size()
	var entrants: Dictionary = rules["entrants"]
	var two := size == 1 and int(entrants.get(str(rules["rounds"][0]["id"]), 0)) == 2
	var four := size == 2 and int(entrants.get(str(rules["rounds"][0]["id"]), 0)) == 4 \
		and entrants.size() == 1
	if not two and not four:
		return ["rules.rounds: a supercup is a 2-club final or a 4-club mini-tournament"]
	return []


static func bench(raw: Variant) -> Array:
	if raw == null:
		return []
	if not raw is Dictionary:
		return ["rules.bench: must be an object"]
	var block: Dictionary = raw
	var errors: Array = []
	var limits := {"named": 15, "changes": 6, "stoppages": 6}
	for key in limits:
		if block.has(key) and not CustomClubSchema.whole_in(block[key], 0, int(limits[key])):
			errors.append("rules.bench.%s: must be 0 to %d" % [key, int(limits[key])])
	for key in ["et_extra_sub", "et_extra_opportunity"]:
		if block.has(key) and not block[key] is bool:
			errors.append("rules.bench.%s: must be true or false" % key)
	return errors
