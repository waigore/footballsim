class_name DebugBridgeRoutes
extends RefCounted


const VERSION_SETTING := "application/config/version"
const ROUTES := {"/health": "health", "/state": "state", "/ui-tree": "ui_tree",
	"/breadcrumbs": "breadcrumbs", "/incidents": "incidents", "/match/state": "match_state",
	"/match/trace": "match_trace"}
const TRACE_FLOATS := ["window", "since_clock", "until_clock"]
const TRACE_INTS := ["since_tick", "until_tick", "player_id", "limit"]
const TRACE_LISTS := ["types", "include"]

var host: DebugHost = null


func _init(owner_host: DebugHost) -> void:
	host = owner_host


func handle(req: Dictionary) -> Dictionary:
	if req.is_empty():
		return DebugHttp.error(400, "bad_request")
	if str(req["method"]) != "GET":
		return DebugHttp.error(405, "method_not_allowed")
	var path := str(req["path"])
	if path.length() > 1:
		path = path.trim_suffix("/")
	var query: Dictionary = req.get("query", {})
	if ROUTES.has(path):
		return call(ROUTES[path], query)
	if path.begins_with("/incidents/"):
		return incident(path.trim_prefix("/incidents/").split("/"), query)
	return DebugHttp.error(404, "not_found")


func health(_query: Dictionary) -> Dictionary:
	return DebugHttp.json(200, {"ok": true, "debug": true, "port": host.port,
		"version": str(ProjectSettings.get_setting(VERSION_SETTING, "dev"))})


func state(_query: Dictionary) -> Dictionary:
	var game: Node = host.game
	var vp := host.get_viewport().get_visible_rect().size
	return DebugHttp.json(200, {"screen": DebugScreens.current(game),
		"league_nav": league_nav(game), "wiki_nav": wiki_nav(game),
		"has_match": game.get("engine") != null, "has_season": has_season(game),
		"paused": game.get("paused") == true, "frozen": host.is_frozen(), "viewport": [vp.x, vp.y]})


static func league_nav(game: Node) -> Array:
	var menus: Variant = game.get("menus")
	if menus == null or menus.league == null or menus.league.screen == null:
		return []
	var screen: LeagueScreen = menus.league.screen
	var out: Array = []
	for entry in screen.nav.entries:
		out.append(str((entry as Dictionary).get("mode", "")))
	out.append(str(screen.mode))
	return out


static func wiki_nav(game: Node) -> Array:
	var wiki: Variant = game.get("wiki_host")
	if wiki == null or wiki.screen == null or not wiki.is_open():
		return []
	return (wiki.screen.nav.entries as Array).duplicate(true)


static func has_season(game: Node) -> bool:
	var menus: Variant = game.get("menus")
	return menus != null and menus.league != null and menus.league.season != null


func ui_tree(_query: Dictionary) -> Dictionary:
	return DebugHttp.json(200, {"screen": DebugScreens.current(host.game),
		"nodes": DebugUiTree.tree(host.get_tree().root)})


func breadcrumbs(query: Dictionary) -> Dictionary:
	return DebugHttp.json(200, host.crumbs.snapshot(int(query.get("limit", "-1"))))


func incidents(_query: Dictionary) -> Dictionary:
	return DebugHttp.json(200, host.store.list())


func incident(parts: PackedStringArray, query: Dictionary) -> Dictionary:
	var key := parts[0]
	var found: Dictionary = host.store.get_incident(key) if DebugIncidentStore.valid_key(key) else {}
	if found.is_empty() or parts.size() > 2:
		return DebugHttp.error(404, "unknown_incident" if found.is_empty() else "not_found")
	if parts.size() == 1:
		return DebugHttp.json(200, found)
	if parts[1] == "screenshot":
		var frame := str(query.get("frame", "crop"))
		if not DebugIncidentStore.FRAMES.has(frame):
			return DebugHttp.error(400, "bad_frame")
		var bytes := host.store.png(key, frame)
		return DebugHttp.png(bytes) if not bytes.is_empty() else DebugHttp.error(404, "no_screenshot")
	if parts[1] == "match-trace":
		var trace := host.store.trace_of(key)
		return DebugHttp.json(200, trace) if not trace.is_empty() else DebugHttp.error(404, "no_match_trace")
	return DebugHttp.error(404, "not_found")


func match_state(_query: Dictionary) -> Dictionary:
	if not DebugMatchProbe.active(host.game):
		return DebugHttp.error(404, "no_active_match")
	return DebugHttp.json(200, DebugMatchProbe.snapshot(host.game))


func match_trace(query: Dictionary) -> Dictionary:
	if not DebugMatchProbe.active(host.game):
		return DebugHttp.error(404, "no_active_match")
	var opts := trace_opts(query)
	if not opts.has("until_clock"):
		opts["until_clock"] = DebugMatchProbe.live_clock(host.game)
	return DebugHttp.json(200, host.trace.query(opts))


static func trace_opts(query: Dictionary) -> Dictionary:
	var out := {}
	for key in query:
		var raw := str(query[key])
		if TRACE_FLOATS.has(key) and raw.is_valid_float():
			out[key] = raw.to_float()
		elif TRACE_INTS.has(key) and raw.is_valid_int():
			out[key] = raw.to_int()
		elif TRACE_LISTS.has(key):
			out[key] = Array(raw.split(",", false))
	return out
