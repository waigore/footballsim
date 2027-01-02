class_name LeagueStatsClubsSpec
extends RefCounted


const WIDE_MIN := 900.0
const WIDE_TABLE := 960.0
const DEFAULT_CATEGORY := "table_form"
const CATEGORIES := ["table_form", "attack_defense", "home_away", "streaks",
	"finances", "wage_position", "continental"]
const CATEGORY_LABELS := {
	"table_form": "TABLE & FORM", "attack_defense": "ATTACK & DEFENSE",
	"home_away": "HOME / AWAY", "streaks": "STREAKS",
	"finances": "FINANCES & TRANSFERS", "wage_position": "WAGE VS POSITION",
	"continental": "CONTINENTAL",
}
const SUBS := {
	"table_form": ["table", "form"],
	"attack_defense": ["attack", "defense"],
	"home_away": ["home", "away"],
	"streaks": ["current", "longest"],
	"finances": ["transfers", "finance"],
	"wage_position": [],
	"continental": ["uefa_five_year", "uefa_seeding", "uefa_association",
		"conmebol_rank", "afc_rank"],
}
const DEFAULT_SUBS := {
	"table_form": "table", "attack_defense": "attack", "home_away": "home",
	"streaks": "current", "finances": "transfers",
	"continental": "uefa_five_year",
}
const SUB_LABELS := {
	"table": "TABLE", "form": "FORM", "attack": "ATTACK", "defense": "DEFENSE",
	"home": "HOME", "away": "AWAY", "current": "CURRENT", "longest": "SEASON LONGEST",
	"transfers": "TRANSFERS", "finance": "FINANCES", "uefa_five_year": "UEFA 5-YR",
	"uefa_seeding": "UEFA SEEDING", "uefa_association": "UEFA ASSOC",
	"conmebol_rank": "CONMEBOL", "afc_rank": "AFC",
}
const UEFA_SUBS := ["uefa_five_year", "uefa_seeding", "uefa_association"]
const CAPTION := "LAST 5 · OLDEST FIRST"


static func col(id: String, label: String, kind: String = "stat",
		sort: String = "desc") -> Dictionary:
	return {"id": id, "label": label, "kind": kind, "sort": sort}


static func _rank() -> Dictionary:
	return col("rank", "#", "rank", "")


static func _entity() -> Dictionary:
	return col("entity", "CLUB", "entity", "")


static func _text(id: String, label: String) -> Dictionary:
	return col(id, label, "text", "")


static func _form() -> Dictionary:
	return col("form", "FORM", "form", "")


static func is_category(cat: String) -> bool:
	return CATEGORIES.has(cat)


static func subs_for(cat: String) -> Array:
	return SUBS.get(cat, [])


static func default_sub(cat: String) -> String:
	return str(DEFAULT_SUBS.get(cat, ""))


static func wide_min(cat: String) -> float:
	return WIDE_TABLE if cat == "table_form" else WIDE_MIN


static func columns(cat: String, sub: String) -> Dictionary:
	var rank := _rank()
	var ent := _entity()
	if cat == "table_form":
		var pts := col("fpts", "F-PTS") if sub == "form" else col("points", "PTS")
		return {"wide": [rank, ent, col("played", "P"),
			col("won", "W"), col("drawn", "D"), col("lost", "L"), col("gd", "GD"),
			col("points", "PTS"), col("ppg", "PPG"), col("clean", "CS"), _form()],
			"mid": [rank, ent, col("played", "P"), col("gd", "GD"), col("points", "PTS"),
				col("ppg", "PPG"), _form()],
			"narrow": [rank, ent, col("played", "P"), col("gd", "GD"), pts, _form()]}
	if cat == "attack_defense":
		return {"wide": [rank, ent, col("played", "P"), col("gf", "GF"),
			col("gf_rate", "GF/G"), col("ga", "GA", "stat", "asc"),
			col("ga_rate", "GA/G"), col("gd", "GD"), col("clean", "CS")],
			"mid": [rank, ent, col("played", "P"), col("gf", "GF"),
				col("ga", "GA", "stat", "asc"), col("gd", "GD"), col("clean", "CS")],
			"narrow": [rank, ent, col("played", "P"), col("gf", "GF"),
				col("ga", "GA", "stat", "asc"), col("clean", "CS")]}
	if cat == "home_away":
		return {"wide": [rank, ent, col("played", "P"), col("won", "W"),
			col("drawn", "D"), col("lost", "L"), col("gf", "GF"), col("ga", "GA"),
			col("gd", "GD"), col("points", "PTS")],
			"mid": [rank, ent, col("played", "P"), col("won", "W"),
				col("drawn", "D"), col("lost", "L"), col("gd", "GD"),
				col("points", "PTS")],
			"narrow": [rank, ent, col("played", "P"), _text("record", "W-D-L"),
				col("gd", "GD"), col("points", "PTS")]}
	if cat == "streaks":
		return {"wide": [rank, ent, col("win", "WIN STREAK"),
			col("unbeaten", "UNBEATEN"), col("clean", "CLEAN SHEETS"), _form()],
			"mid": [rank, ent, col("win", "WIN"), col("unbeaten", "UNBEATEN"),
				col("clean", "CS")],
			"narrow": [rank, ent, col("win", "WIN"), col("unbeaten", "UNB"),
				col("clean", "CS")]}
	if cat == "finances":
		if sub == "finance":
			return {"wide": [rank, ent, col("cash", "CASH"),
				col("wage_bill", "WAGE BILL"), col("budget", "BUDGET"),
				col("ffp", "FFP"), col("rep", "REP")],
				"mid": [rank, ent, col("cash", "CASH"), col("wage_bill", "WAGE BILL"),
					col("ffp", "FFP"), col("rep", "REP")],
				"narrow": [rank, ent, col("cash", "CASH"),
					col("wage_bill", "WAGE"), col("ffp", "FFP")]}
		return {"wide": [rank, ent, col("spend", "SPEND"), col("income", "INCOME"),
			col("net", "NET SPEND"), col("cash", "CASH")],
			"mid": [rank, ent, col("spend", "SPEND"), col("income", "INCOME"),
				col("net", "NET")],
			"narrow": [rank, ent, col("spend", "SPEND"), col("income", "INC"),
				col("net", "NET")]}
	if cat == "wage_position":
		return {"wide": [rank, ent, col("pos", "POS", "stat", "asc"),
			col("wage_rank", "WAGE RNK", "stat", "asc"), col("delta", "DELTA"),
			col("wage_bill", "WAGE BILL")],
			"mid": [rank, ent, col("pos", "POS", "stat", "asc"),
				col("wage_rank", "W-RNK", "stat", "asc"), col("delta", "DELTA"),
				col("wage_bill", "WAGE")],
			"narrow": [rank, ent, col("pos", "POS", "stat", "asc"),
				col("wage_rank", "W-RNK", "stat", "asc"), col("delta", "DELTA")]}
	var active := _active_label(sub)
	if UEFA_SUBS.has(sub):
		return {"wide": [rank, ent, col("five_year", "5-YR"),
			col("seeding", "SEEDING"), col("assoc", "ASSOC"), _text("pct", "PCT")],
			"mid": [rank, ent, col("five_year", "5-YR"),
				col("seeding", "SEEDING"), col("assoc", "ASSOC"), _text("pct", "PCT")],
			"narrow": [rank, ent, col(_active_id(sub), active), _text("pct", "PCT")]}
	return {"wide": [rank, ent, col("code", "RANK", "stat", "asc"),
		_text("country", "COUNTRY"), _text("pct", "PCT")],
		"mid": [rank, ent, col("code", "RANK", "stat", "asc"),
			_text("country", "COUNTRY"), _text("pct", "PCT")],
		"narrow": [rank, ent, col("code", "RANK", "stat", "asc"), _text("pct", "PCT")]}


static func _active_id(sub: String) -> String:
	match sub:
		"uefa_seeding":
			return "seeding"
		"uefa_association":
			return "assoc"
	return "five_year"


static func _active_label(sub: String) -> String:
	match sub:
		"uefa_seeding":
			return "SEEDING"
		"uefa_association":
			return "ASSOC"
	return "5-YR"


static func default_col(cat: String, sub: String) -> String:
	if cat == "table_form":
		return ""
	if cat == "attack_defense":
		return "ga" if sub == "defense" else "gf"
	if cat == "home_away":
		return "points"
	if cat == "streaks":
		return "win"
	if cat == "finances":
		return "cash" if sub == "finance" else "spend"
	if cat == "wage_position":
		return "delta"
	if UEFA_SUBS.has(sub):
		return _active_id(sub)
	return "code"


static func first_dir(cols: Array, id: String) -> bool:
	for raw in cols:
		var col: Dictionary = raw
		if str(col.get("id", "")) == id:
			return str(col.get("sort", "desc")) != "asc"
	return true
