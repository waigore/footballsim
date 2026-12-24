class_name CustomCompetitionCupEdits
extends RefCounted

const GS := CustomCompetitionCupRules.GROUP_ROUND
const GROUP_DEFAULT := {"groups": 2, "size": 4, "advance": 2}
const SOURCE_KINDS := ["all_of_league", "top_n_of_league", "tier_range", "explicit_clubs",
	"cup_winner", "stub_pool"]
const SOURCE_NAMES := {"all_of_league": "All of league", "top_n_of_league": "Top N",
	"tier_range": "Tier range", "explicit_clubs": "Named clubs", "cup_winner": "Cup winner",
	"stub_pool": "Stub pool"}


static func retie(rules: Dictionary) -> void:
	var entrants: Dictionary = rules.get("entrants", {}) if rules.get("entrants") is Dictionary \
		else {}
	for key in entrants.keys():
		if int(entrants[key]) <= 0:
			entrants.erase(key)
	var alive := 0
	for raw in rules.get("rounds", []):
		var row: Dictionary = raw
		var field := alive + int(entrants.get(str(row.get("id", "")), 0))
		if str(row.get("id", "")) == GS and rules.get("group_stage") is Dictionary:
			var block: Dictionary = rules["group_stage"]
			alive = int(block.get("groups", 0)) * int(block.get("advance", 0))
			continue
		row.erase("ties")
		if field >= 2 and field % 2 == 0:
			row["ties"] = field / 2
		alive = field / 2


static func set_flag(rules: Dictionary, index: int, key: String) -> void:
	var rounds: Array = rules.get("rounds", [])
	if index < 0 or index >= rounds.size():
		return
	var row: Dictionary = rounds[index]
	row[key] = not bool(row.get(key, false))


static func set_legs(rules: Dictionary, index: int, legs: int) -> void:
	var rounds: Array = rules.get("rounds", [])
	if index >= 0 and index < rounds.size():
		(rounds[index] as Dictionary)["legs"] = legs


static func first_knockout(rules: Dictionary) -> int:
	var rounds: Array = rules.get("rounds", [])
	return 1 if not rounds.is_empty() and str((rounds[0] as Dictionary).get("id", "")) == GS \
		else 0


static func add_round(rules: Dictionary, sources: Array) -> void:
	var rounds: Array = rules["rounds"]
	var at := first_knockout(rules)
	if rounds.size() >= CustomCompetitionCupRules.MAX_ROUNDS or at >= rounds.size():
		return
	var old: Dictionary = rounds[at]
	var entrants: Dictionary = rules["entrants"]
	var field := int(entrants.get(str(old["id"]), 0))
	var size := maxi(field, 2) * 2
	var id := "R%d" % size
	while _ids(rules).has(id):
		id += "X"
	rounds.insert(at, {"id": id, "name": "Round of %d" % size, "date": str(rules.get(
		"season_start", old.get("date", ""))), "legs": 1, "host": "draw", "extra_time": true})
	entrants.erase(str(old["id"]))
	entrants[id] = size
	_repoint(sources, str(old["id"]), id)
	retie(rules)


static func drop_round(rules: Dictionary, sources: Array) -> void:
	var rounds: Array = rules["rounds"]
	var at := first_knockout(rules)
	if rounds.size() - at <= 1:
		return
	var gone: Dictionary = rounds[at]
	var next: Dictionary = rounds[at + 1]
	var entrants: Dictionary = rules["entrants"]
	var field := int(entrants.get(str(gone["id"]), 0))
	entrants.erase(str(gone["id"]))
	entrants[str(next["id"])] = int(entrants.get(str(next["id"]), 0)) + field / 2
	rounds.remove_at(at)
	_repoint(sources, str(gone["id"]), str(next["id"]))
	retie(rules)


static func set_groups(rules: Dictionary, sources: Array, on: bool) -> void:
	var rounds: Array = rules["rounds"]
	var has := first_knockout(rules) == 1
	if on and not has:
		rules["group_stage"] = GROUP_DEFAULT.duplicate()
		rounds.insert(0, {"id": GS, "name": "Group stage", "legs": 0,
			"date": str((rounds[0] as Dictionary).get("date", rules.get("season_start", "")))})
		_repoint(sources, str((rounds[1] as Dictionary)["id"]), GS)
	elif not on and has:
		(rules["entrants"] as Dictionary).erase(GS)
		rules.erase("group_stage")
		rounds.remove_at(0)
		_repoint(sources, GS, str((rounds[0] as Dictionary)["id"]))
	balance(rules)


static func balance(rules: Dictionary) -> void:
	var rounds: Array = rules["rounds"]
	var entrants: Dictionary = rules["entrants"]
	var at := first_knockout(rules)
	if at >= rounds.size():
		return
	var need := 1
	for j in range(rounds.size() - 1, at, -1):
		need = maxi(2 * need - int(entrants.get(str((rounds[j] as Dictionary)["id"]), 0)), 1)
	var carried := 0
	if at == 1:
		var block: Dictionary = rules["group_stage"]
		entrants[GS] = int(block.get("groups", 0)) * int(block.get("size", 0))
		carried = int(block.get("groups", 0)) * int(block.get("advance", 0))
	entrants[str((rounds[at] as Dictionary)["id"])] = 2 * need - carried
	retie(rules)


static func set_supercup(rules: Dictionary, sources: Array, size: int) -> void:
	var start := str(rules.get("season_start", CustomCompetitionDefaults.SEASON_START))
	var final := {"id": "F", "name": "Final", "date": start, "legs": 1, "host": "neutral",
		"extra_time": false}
	var first := "F"
	if size == 4:
		first = "SF"
		rules["rounds"] = [{"id": "SF", "name": "Semi-finals", "date": start, "legs": 1,
			"host": "neutral", "extra_time": false}, final]
	else:
		rules["rounds"] = [final]
	rules["entrants"] = {first: size}
	for source in sources:
		(source as Dictionary)["round"] = first
	retie(rules)


static func _ids(rules: Dictionary) -> Array:
	return (rules.get("rounds", []) as Array).map(func(r): return str((r as Dictionary).get(
		"id", "")))


static func _repoint(sources: Array, from: String, to: String) -> void:
	for source in sources:
		if str((source as Dictionary).get("round", "")) == from:
			(source as Dictionary)["round"] = to


static func add_source(draft: CustomCompetitionDraft, round: String, kind: String) -> void:
	var cat: Dictionary = draft.ctx["catalogue"]
	var country := str(draft.read("identity/country"))
	var chain: Array = (cat["chains"] as Dictionary).get(country, [])
	var top := str(chain[0]) if not chain.is_empty() else ""
	var row := {"round": round, "kind": kind}
	match kind:
		"all_of_league":
			row["competitions"] = [top]
		"top_n_of_league":
			row.merge({"competition": top, "n": 1})
		"tier_range":
			row.merge({"country": country, "from": 1, "to": 1})
		"explicit_clubs":
			row["clubs"] = []
		"cup_winner":
			row.merge({"competition": _cup_of(cat, country, str(draft.club["id"])),
				"fallback": {"competition": top, "rank": 1}})
		"stub_pool":
			row.merge({"nation": CustomCompetitionDefaults.nation_of(country), "count": 1})
	(draft.club["entrant_sources"] as Array).append(row)


static func _cup_of(cat: Dictionary, country: String, own: String) -> String:
	for cid in cat["competitions"]:
		var row: Dictionary = cat["competitions"][cid]
		if str(row.get("kind", "")) == "cup" and str(row.get("country", "")) == country \
				and str(cid) != own:
			return str(cid)
	return ""


static func drop_source(draft: CustomCompetitionDraft, index: int) -> void:
	var sources: Array = draft.club.get("entrant_sources", [])
	if index >= 0 and index < sources.size():
		sources.remove_at(index)


static func auto_fill(draft: CustomCompetitionDraft) -> void:
	var keep: Array = []
	for slot in draft.club.get("participants", []):
		if str((slot as Dictionary).get("kind", "")) != "inline_club":
			keep.append(slot)
	draft.club["participants"] = keep
	draft.club["entrant_sources"] = CustomCompetitionSources.build(draft.club, draft.ctx,
		int(draft.ui["seed"]))
	draft.slot = -1
