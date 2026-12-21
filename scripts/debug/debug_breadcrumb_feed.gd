class_name DebugBreadcrumbFeed
extends RefCounted


const MATCH_EVENTS := ["kickoff", "half_time", "full_time", "goal", "card", "substitution",
	"injury", "extra_time", "extra_time_start", "extra_time_second", "extra_time_break",
	"shootout_start", "shootout_end", "abandoned"]

var game: Node = null
var crumbs: DebugBreadcrumbs = null
var engine: Object = null
var last_screen := ""


func _init(host_game: Node, trail: DebugBreadcrumbs) -> void:
	game = host_game
	crumbs = trail


func screen() -> String:
	return DebugScreens.current(game)


func record(kind: String, target: String, detail: Variant = null) -> Dictionary:
	return crumbs.add(kind, screen(), target, detail)


func bind() -> void:
	var menus = game.get("menus")
	if menus != null:
		if menus.shell != null:
			_hook(menus.shell.state.changed, _on_shell)
		if menus.league != null and menus.league.screen != null:
			_hook(menus.league.screen.state.changed, _on_league)
	var wiki = game.get("wiki_host")
	if wiki != null and wiki.screen != null:
		_hook(wiki.screen.state.changed, _on_wiki)
		_hook(wiki.screen.interest_toggled, _on_interest)
		_hook(wiki.screen.player_interest_toggled, _on_player_interest)
	for bus in _buses():
		_hook(bus.selection_changed, _on_selection)
	follow_engine()


func poll() -> void:
	follow_engine()
	var now := screen()
	if now == last_screen:
		return
	last_screen = now
	crumbs.add("screen", now, now)


func follow_engine() -> void:
	var current: Object = game.get("engine")
	if current == engine:
		return
	if engine != null and is_instance_valid(engine) and engine.event_fired.is_connected(_on_event):
		engine.event_fired.disconnect(_on_event)
	engine = current
	if engine != null:
		engine.event_fired.connect(_on_event)


func on_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		record("key", OS.get_keycode_string((event as InputEventKey).get_keycode_with_modifiers()))
	elif event is InputEventMouseButton and event.pressed \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		record("action", DebugScreens.target_at(game, (event as InputEventMouseButton).position))


func _buses() -> Array:
	var out: Array = []
	var menus = game.get("menus")
	if menus != null and menus.bus != null:
		out.append(menus.bus)
	if menus != null and menus.league != null and menus.league.bus != null:
		out.append(menus.league.bus)
	var wiki = game.get("wiki_host")
	if wiki != null and wiki.bus != null:
		out.append(wiki.bus)
	return out


func _hook(sig: Signal, handler: Callable) -> void:
	if not sig.is_connected(handler):
		sig.connect(handler)


func _on_shell(scope: String) -> void:
	if scope == "screen":
		record("screen", "shell:%s" % str(game.menus.shell.state.screen))


func _on_league(scope: String) -> void:
	if scope == "mode":
		record("page", "league:%s" % str(game.menus.league.screen.state.mode))


func _on_wiki(scope: String) -> void:
	if scope != "page":
		return
	var at: Dictionary = game.wiki_host.screen.state.current()
	if at.is_empty():
		record("page", "wiki:closed")
		return
	record("page", "wiki:%s:%s" % [str(at.get("page", "")), str(at.get("id", ""))])


func _on_interest(club_id: String) -> void:
	record("god_action", "interest:club:%s" % club_id)


func _on_player_interest(player_id: String) -> void:
	record("god_action", "interest:player:%s" % player_id)


func _on_selection(kind: String, id: String) -> void:
	record("action", "select:%s:%s" % [kind, id])


func _on_event(e: Dictionary) -> void:
	var kind := str(e.get("type", ""))
	if not MATCH_EVENTS.has(kind):
		return
	var detail := {"minute": e.get("minute", 0), "team": e.get("team", -1),
		"player": str(e.get("player", ""))}
	if engine != null:
		detail["score"] = (engine.score as Array).duplicate()
	record("match", kind, detail)
