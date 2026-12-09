class_name LeaguePose
extends RefCounted


const METADATA := {
	LeagueScreen.MODE_HUB: {"reading": "hub", "primary": true},
	LeagueScreen.MODE_WIZARD: {"primary": true, "cue": true},
	LeagueScreen.MODE_LOAD: {},
	LeagueScreen.MODE_TABLE: {"reading": "table", "primary": true},
	LeagueScreen.MODE_CALENDAR: {"reading": "calendar", "primary": true},
	LeagueScreen.MODE_REPORT: {"reading": "hub", "primary": true},
	LeagueScreen.MODE_PODIUM: {"reading": "stats"},
	LeagueScreen.MODE_SYSTEM: {"reading": "system"},
	LeagueScreen.MODE_STATS: {"reading": "stats"},
	LeagueScreen.MODE_INTEREST: {"reading": "interest"},
	LeagueScreen.MODE_PLAYER_INTEREST: {"reading": "player_interest"},
	LeagueScreen.MODE_PLAYER_BRIEF: {"reading": "player_interest"},
	LeagueScreen.MODE_EUROPE: {"reading": "europe", "cue": true},
	LeagueScreen.MODE_EUROPE_STAGE: {"reading": "europe"},
	LeagueScreen.MODE_EUROPE_DRAW: {"reading": "europe"},
	LeagueScreen.MODE_CONMEBOL: {"reading": "conmebol"},
	LeagueScreen.MODE_CONMEBOL_STAGE: {"reading": "conmebol"},
	LeagueScreen.MODE_CUPS: {"reading": "cups"},
	LeagueScreen.MODE_CUP: {"reading": "cups"},
	LeagueScreen.MODE_BRACKET: {"reading": "cups"},
	LeagueScreen.MODE_CUP_DRAW: {"reading": "cups"},
	LeagueScreen.MODE_TRANSFERS: {"reading": "transfers"},
	LeagueScreen.MODE_DEAL: {"reading": "transfers"},
	LeagueScreen.MODE_WAR: {"reading": "transfers"},
	LeagueScreen.MODE_NEWS: {"reading": "transfers"},
	LeagueScreen.MODE_JOBS: {"reading": "jobs"},
	LeagueScreen.MODE_JOB: {"reading": "jobs"},
	LeagueScreen.MODE_JOB_PICK: {"reading": "jobs"},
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
