class_name LeagueStatsPlayersSpec
extends RefCounted


const WIDE_MIN := 900.0
const DEFAULT_CATEGORY := "season_leaders"
const PRESEASON_CATEGORY := "squad_talent"
const CATEGORIES := ["season_leaders", "form_rating", "market_value", "squad_talent",
	"career"]
const CATEGORY_LABELS := {
	"season_leaders": "SEASON LEADERS", "form_rating": "FORM & RATING",
	"market_value": "MARKET & VALUE", "squad_talent": "SQUAD & TALENT",
	"career": "CAREER",
}
const SUBS := {
	"season_leaders": ["goals", "assists", "contributions", "clean_sheets", "cards"],
	"form_rating": [],
	"market_value": ["value", "wage"],
	"squad_talent": ["rated", "youngsters", "risers", "fallers"],
	"career": ["goals", "assists", "contributions", "apps", "clean_sheets"],
}
const DEFAULT_SUBS := {
	"season_leaders": "goals", "market_value": "value", "squad_talent": "rated",
	"career": "goals",
}
const SUB_LABELS := {
	"goals": "GOALS", "assists": "ASSISTS", "contributions": "G + A",
	"clean_sheets": "CLEAN SHEETS", "cards": "DISCIPLINE", "value": "MOST VALUABLE",
	"wage": "HIGHEST PAID", "rated": "TOP RATED", "youngsters": "WONDERKIDS (U21)",
	"risers": "RISERS", "fallers": "FALLERS", "apps": "APPS",
}


static func col(id: String, label: String, kind: String = "stat",
		sort: String = "desc") -> Dictionary:
	return {"id": id, "label": label, "kind": kind, "sort": sort}


static func _rank() -> Dictionary:
	return col("rank", "#", "rank", "")


static func _entity() -> Dictionary:
	return col("entity", "PLAYER", "entity", "")


static func _pos() -> Dictionary:
	return col("pos", "POS", "text", "")


static func is_category(cat: String) -> bool:
	return CATEGORIES.has(cat)


static func subs_for(cat: String) -> Array:
	return SUBS.get(cat, [])


static func default_sub(cat: String) -> String:
	return str(DEFAULT_SUBS.get(cat, ""))


static func columns(cat: String, sub: String) -> Dictionary:
	var rank := _rank()
	var ent := _entity()
	var pos := _pos()
	if cat == "season_leaders":
		if sub == "clean_sheets":
			return {"wide": [rank, ent, col("apps", "APPS"), col("clean", "CS"),
				col("ga", "GA", "stat", "asc")],
				"mid": [rank, ent, col("apps", "APPS"), col("clean", "CS"),
					col("ga", "GA", "stat", "asc")],
				"narrow": [rank, ent, col("apps", "APPS"), col("clean", "CS")]}
		if sub == "cards":
			return {"wide": [rank, ent, pos, col("apps", "APPS"), col("yellow", "YEL"),
				col("red", "RED"), col("cards", "TOT")],
				"mid": [rank, ent, pos, col("apps", "APPS"), col("yellow", "YEL"),
					col("red", "RED"), col("cards", "TOT")],
				"narrow": [rank, ent, col("yellow", "YEL"), col("red", "RED"),
					col("cards", "TOT")]}
		return {"wide": [rank, ent, pos, col("apps", "APPS"), col("goals", "G"),
			col("assists", "A"), col("contrib", "G+A")],
			"mid": [rank, ent, pos, col("apps", "APPS"), col("goals", "G"),
				col("assists", "A"), col("contrib", "G+A")],
			"narrow": [rank, ent, col("goals", "G"), col("assists", "A"),
				col("contrib", "G+A")]}
	if cat == "form_rating":
		return {"wide": [rank, ent, pos, col("age", "AGE"), col("apps", "APPS"),
			col("contrib", "G+A"), col("rating", "RTG")],
			"mid": [rank, ent, pos, col("apps", "APPS"), col("rating", "RTG")],
			"narrow": [rank, ent, col("apps", "APPS"), col("rating", "RTG")]}
	if cat == "market_value":
		var swap := col("wage", "WAGE/WK") if sub == "wage" else col("value", "VALUE")
		return {"wide": [rank, ent, pos, col("age", "AGE"), col("ovr", "OVR"),
			col("value", "VALUE"), col("wage", "WAGE/WK"), col("contract", "CONTRACT", "text", "")],
			"mid": [rank, ent, pos, col("age", "AGE"), col("ovr", "OVR"),
				col("value", "VALUE"), col("wage", "WAGE/WK")],
			"narrow": [rank, ent, col("ovr", "OVR"), swap]}
	if cat == "squad_talent":
		if sub == "youngsters":
			return {"wide": [rank, ent, pos, col("age", "AGE"), col("ovr", "OVR"),
				col("value", "VALUE")],
				"mid": [rank, ent, col("age", "AGE"), col("ovr", "OVR")],
				"narrow": [rank, ent, col("age", "AGE"), col("ovr", "OVR")]}
		if sub == "risers" or sub == "fallers":
			return {"wide": [rank, ent, pos, col("age", "AGE"), col("ovr", "OVR"),
				col("delta", "Δ OVR")],
				"mid": [rank, ent, col("ovr", "OVR"), col("delta", "Δ OVR")],
				"narrow": [rank, ent, col("ovr", "OVR"), col("delta", "Δ OVR")]}
		return {"wide": [rank, ent, pos, col("age", "AGE"), col("ovr", "OVR"),
			col("recent", "FORM"), col("value", "VALUE")],
			"mid": [rank, ent, col("ovr", "OVR"), col("value", "VALUE")],
			"narrow": [rank, ent, col("ovr", "OVR"), col("value", "VALUE")]}
	if sub == "clean_sheets":
		return {"wide": [rank, ent, col("age", "AGE"), col("apps", "APPS"),
			col("clean", "CS")],
			"mid": [rank, ent, col("apps", "APPS"), col("clean", "CS")],
			"narrow": [rank, ent, col("apps", "APPS"), col("clean", "CS")]}
	var career_wide := [rank, ent, pos, col("age", "AGE"), col("apps", "APPS"),
		col("goals", "G"), col("assists", "A"), col("contrib", "G+A")]
	if sub == "assists":
		return {"wide": career_wide,
			"mid": [rank, ent, col("apps", "APPS"), col("assists", "A"),
				col("contrib", "G+A")],
			"narrow": [rank, ent, col("apps", "APPS"), col("assists", "A"),
				col("contrib", "G+A")]}
	if sub == "contributions":
		return {"wide": career_wide, "mid": [rank, ent, col("apps", "APPS"),
			col("contrib", "G+A")], "narrow": [rank, ent, col("apps", "APPS"),
			col("contrib", "G+A")]}
	if sub == "apps":
		return {"wide": career_wide, "mid": [rank, ent, col("apps", "APPS")],
			"narrow": [rank, ent, col("apps", "APPS")]}
	return {"wide": career_wide,
		"mid": [rank, ent, col("apps", "APPS"), col("goals", "G"),
			col("contrib", "G+A")],
		"narrow": [rank, ent, col("apps", "APPS"), col("goals", "G"),
			col("contrib", "G+A")]}


static func default_col(cat: String, sub: String) -> String:
	if cat == "season_leaders":
		return {"goals": "goals", "assists": "assists", "contributions": "contrib",
			"clean_sheets": "clean", "cards": "cards"}.get(sub, "goals")
	if cat == "form_rating":
		return "rating"
	if cat == "market_value":
		return "wage" if sub == "wage" else "value"
	if cat == "squad_talent":
		if sub == "risers" or sub == "fallers":
			return "delta"
		return "ovr"
	if cat == "career":
		return {"goals": "goals", "assists": "assists", "contributions": "contrib",
			"apps": "apps", "clean_sheets": "clean"}.get(sub, "goals")
	return "goals"


static func first_dir(cols: Array, id: String) -> bool:
	for raw in cols:
		var col: Dictionary = raw
		if str(col.get("id", "")) == id:
			return str(col.get("sort", "desc")) != "asc"
	return true
