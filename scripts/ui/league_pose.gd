class_name LeaguePose
extends RefCounted


const METADATA := {
	LeagueScreen.MODE_HUB: {"reading": "hub", "primary": true, "build": "hub"},
	LeagueScreen.MODE_WIZARD: {"primary": true, "cue": true, "build": "wizard"},
	"setup": {"primary": true, "build": "setup"},
	LeagueModes.MODE_PLACE: {"primary": true, "build": "place"},
	LeagueScreen.MODE_LOAD: {"build": "load"},
	LeagueScreen.MODE_TABLE: {"reading": "table", "primary": true, "build": "table"},
	LeagueScreen.MODE_CALENDAR: {"reading": "calendar", "primary": true, "build": "calendar"},
	LeagueScreen.MODE_REPORT: {"reading": "hub", "primary": true, "build": "report"},
	LeagueScreen.MODE_PODIUM: {"reading": "stats", "build": "podium"},
	LeagueScreen.MODE_SYSTEM: {"reading": "system", "build": "system"},
	LeagueScreen.MODE_STATS: {"reading": "stats", "build": "stats"},
	LeagueScreen.MODE_INTEREST: {"reading": "interest", "build": "interest"},
	LeagueScreen.MODE_PULSE: {"reading": "pulse", "build": "pulse"},
	"interest_news": {"reading": "interest", "primary": true,
		"build": "interest_news"},
	LeagueScreen.MODE_PLAYER_INTEREST: {"reading": "player_interest", "build": "player_interest"},
	LeagueScreen.MODE_PLAYER_BRIEF: {"reading": "player_interest", "build": "player_brief"},
	LeagueScreen.MODE_EUROPE: {"reading": "europe", "cue": true, "build": "europe_hub"},
	LeagueScreen.MODE_EUROPE_STAGE: {"reading": "europe", "build": "europe_stage"},
	LeagueScreen.MODE_EUROPE_DRAW: {"reading": "europe", "build": "europe_draw"},
	LeagueScreen.MODE_CONMEBOL: {"reading": "conmebol", "build": "conmebol_hub"},
	LeagueScreen.MODE_CONMEBOL_STAGE: {"reading": "conmebol", "build": "conmebol_stage"},
	LeagueScreen.MODE_AFC: {"reading": "afc", "build": "afc_hub"},
	LeagueScreen.MODE_AFC_STAGE: {"reading": "afc", "build": "afc_stage"},
	LeagueScreen.MODE_CUPS: {"reading": "cups", "build": "cups"},
	LeagueScreen.MODE_CUP: {"reading": "cups", "build": "cup"},
	LeagueScreen.MODE_BRACKET: {"reading": "cups", "build": "cup"},
	LeagueScreen.MODE_CUP_DRAW: {"reading": "cups", "build": "cup_draw"},
	LeagueScreen.MODE_FRIENDLY: {"reading": "cups", "build": "friendly"},
	LeagueScreen.MODE_TRANSFERS: {"reading": "transfers", "build": "market_hub"},
	LeagueScreen.MODE_DEAL: {"reading": "transfers", "build": "market_deal"},
	LeagueScreen.MODE_WAR: {"reading": "transfers", "build": "market_war"},
	LeagueScreen.MODE_NEWS: {"reading": "transfers", "build": "market_news"},
	LeagueScreen.MODE_NEWS_HUB: {"reading": "news_hub", "primary": true, "build": "news_hub"},
	LeagueScreen.MODE_NEWS_ARTICLE: {"reading": "news_hub", "build": "news_article"},
	LeagueScreen.MODE_NETWORKS: {"reading": "transfers", "build": "networks"},
	LeagueScreen.MODE_JOBS: {"reading": "jobs", "build": "jobs"},
	LeagueScreen.MODE_JOB: {"reading": "jobs", "build": "job"},
	LeagueScreen.MODE_JOB_PICK: {"reading": "jobs", "build": "job_pick"},
	LeagueScreen.MODE_RULES: {"cue": true, "build": "rules"},
	LeagueModes.MODE_DETAIL: {"build": "detail"},
}

var mode := ""
var sheet: RefCounted = null
var layout := Callable()
var chrome := Callable()
var layer := Callable()


static func reading_of(mode_in: String) -> String:
	return str(_meta(mode_in).get("reading", ""))


static func primary_of(mode_in: String) -> bool:
	return bool(_meta(mode_in).get("primary", false))


static func cue_of(mode_in: String) -> bool:
	return bool(_meta(mode_in).get("cue", false))


static func build_of(mode_in: String) -> String:
	return str(_meta(mode_in).get("build", ""))


static func _meta(mode_in: String) -> Dictionary:
	return METADATA.get(mode_in, {}) as Dictionary


func _init(sheet_in: RefCounted, mode_in: String, layout_name: String, chrome_name: String,
		layer_name: String) -> void:
	sheet = sheet_in
	mode = mode_in
	layout = Callable(sheet_in, layout_name)
	chrome = Callable(sheet_in, chrome_name)
	if layer_name != "":
		layer = Callable(sheet_in, layer_name)


func layout_items(vp: Vector2, view: Dictionary) -> Array:
	return layout.call(vp, view) as Array


func paint_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		hints: DateHints) -> void:
	chrome.call(c, vp, fonts, view, hints)


func layer_control() -> Control:
	if layer.is_valid():
		return layer.call() as Control
	var strip: Variant = sheet.get("strip")
	return strip as Control if strip is Control else null


func reading() -> String:
	return reading_of(mode)


func primary() -> bool:
	return primary_of(mode)


func cue() -> bool:
	return cue_of(mode)