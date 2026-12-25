class_name CustomCompetitionDefaults
extends RefCounted


const NAME := "New Competition"
const COUNTRY := "England"
const ACCENT := "#1f7a4c"
const STATURE := "modest"
const LEAGUE_CLUBS := 8
const CUP_CLUBS := 8
const SEASON_START := "2026-08-08"
const SEASON_END := "2027-05-22"
const BENCH := {"named": 9, "changes": 5, "stoppages": 3, "et_extra_sub": true,
	"et_extra_opportunity": true}
const CUP_ROUNDS := [
	{"id": "R64", "name": "Round of 64", "date": "2026-08-22"},
	{"id": "R32", "name": "Round of 32", "date": "2026-09-05"},
	{"id": "R16", "name": "Round of 16", "date": "2026-09-19"},
	{"id": "QF", "name": "Quarter-finals", "date": "2026-10-03"},
	{"id": "SF", "name": "Semi-finals", "date": "2027-02-06"},
	{"id": "F", "name": "Final", "date": "2027-05-15"},
]


static func blank(kind: String, seed: int = 0, country: String = COUNTRY,
		id: String = "") -> Dictionary:
	var comp := shell(kind, NAME, country, id)
	var count := LEAGUE_CLUBS if kind == "league" else (2 if kind == "supercup" else CUP_CLUBS)
	var nation := nation_of(country)
	for i in range(count):
		var club := inline_club(STATURE, seed + i, nation, "%s Club %d" % [NAME, i + 1])
		(comp["participants"] as Array).append({"kind": "inline_club", "club": club})
	match kind:
		"league":
			comp["rules"] = league_rules(count)
		"cup":
			comp["rules"] = cup_rules(count)
		_:
			comp["rules"] = supercup_rules()
	if kind != "league":
		comp["entrant_sources"] = [{"round": str((comp["rules"]["rounds"] as Array)[0]["id"]),
			"kind": "explicit_clubs", "clubs": (comp["participants"] as Array).map(
				func(slot): return CustomCompetitionParticipants.ref_of(slot))}]
	return comp


static func shell(kind: String, name: String, country: String, id: String = "") -> Dictionary:
	return {
		"format": CustomCompetitionSchema.FORMAT,
		"version": CustomCompetitionSchema.VERSION,
		"id": id if id != "" else CustomClubSchema.new_uuid(),
		"kind": kind,
		"identity": {"name": name, "short": name.substr(0, 18), "code": code_of(name),
			"country": country, "region": LeagueRegions.region_id(country), "accent": ACCENT},
		"link": {"mode": "standalone"},
		"rules": {},
		"entrant_sources": [],
		"participants": [],
	}


static func league_rules(clubs: int) -> Dictionary:
	var rounds := clubs - 1 if clubs % 2 == 0 else clubs
	return {"clubs": clubs, "matchdays": rounds * 2, "win_points": 3, "draw_points": 1,
		"season_start": SEASON_START, "season_end": SEASON_END, "midweek_matchdays": 0,
		"tiebreak_order": ["points", "gd", "gf"], "bench": BENCH.duplicate()}


static func cup_rules(clubs: int) -> Dictionary:
	var rounds: Array = []
	var ties := clubs / 2
	for template in CUP_ROUNDS.slice(CUP_ROUNDS.size() - _depth(clubs)):
		var row: Dictionary = (template as Dictionary).duplicate()
		row.merge({"legs": 1, "host": "neutral" if ties == 1 else "draw", "extra_time": true,
			"ties": ties})
		rounds.append(row)
		ties = maxi(ties / 2, 1)
	return {"kind": "cup", "season_start": SEASON_START, "season_end": SEASON_END,
		"bench": BENCH.duplicate(), "europe": {}, "rounds": rounds,
		"entrants": {str((rounds[0] as Dictionary)["id"]): clubs}}


static func supercup_rules() -> Dictionary:
	return {"kind": "supercup", "season_start": SEASON_START, "season_end": SEASON_START,
		"bench": BENCH.duplicate(), "europe": {}, "entrants": {"F": 2},
		"rounds": [{"id": "F", "name": "Final", "date": SEASON_START, "legs": 1,
			"host": "neutral", "extra_time": false, "ties": 1}]}


static func _depth(clubs: int) -> int:
	var depth := 0
	var left := clubs
	while left > 1:
		left /= 2
		depth += 1
	return mini(depth, CUP_ROUNDS.size())


static func inline_club(stature: String, seed: int, nation: String = CustomClubDefaults.NATION,
		name: String = "") -> Dictionary:
	var label := name if name != "" else "Club %d" % (absi(seed) % 1000)
	return CustomClubDefaults.build(label, stature, nation, seed,
		uuid_from("%s|%s|%s|%d" % [label, stature, nation, seed]))


static func nation_of(country: String) -> String:
	var code := MarketNationalities.code_of(country)
	return code if CustomClubSchema.nation_ok(code) else CustomClubDefaults.NATION


static func code_of(text: String) -> String:
	var compact := RegEx.create_from_string("[^A-Z0-9]").sub(text.to_upper(), "", true)
	return (compact + "XX").substr(0, clampi(compact.length(), 2, 5))


static func uuid_from(text: String) -> String:
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(text.to_utf8_buffer())
	return CustomClubSchema.uuid_of(hashing.finish())
