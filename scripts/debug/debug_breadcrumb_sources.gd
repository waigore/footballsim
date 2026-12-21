class_name DebugBreadcrumbSources
extends RefCounted


const LIFECYCLE_KINDS := [
	"kickoff", "half_time", "full_time", "extra_time", "extra_time_start",
	"extra_time_second", "extra_time_break", "et_break", "shootout_start",
	"shootout_end",
]

var host: Node = null
var breadcrumbs: DebugBreadcrumbs = null
var game: Node = null
var engine: Object = null
var _shell_state: Object = null
var _league_state: Object = null
var _league_screen: Object = null
var _wiki_state: Object = null


func _init(debug_host: Node, buffer: DebugBreadcrumbs, world: Node) -> void:
	host = debug_host
	breadcrumbs = buffer
	game = world


func bind_world() -> void:
	if game == null or not is_instance_valid(game):
		return
	bind_match(game.get("engine"), false)
	var menus = game.get("menus")
	if menus != null and is_instance_valid(menus):
		_bind_menus(menus)
	var wiki = game.get("wiki_host")
	if wiki != null and is_instance_valid(wiki):
		var wscreen = wiki.get("screen")
		if wscreen != null:
			_wiki_state = wscreen.get("state")
			_connect(_wiki_state, "changed", _on_wiki_changed)
		_connect(wiki.get("bus"), "selection_changed", _on_bus_selection)
	_record_initial()


func bind_match(engine_in: Object, started: bool = false) -> void:
	if engine != null and is_instance_valid(engine) and engine.has_signal("event_fired") \
			and engine.is_connected("event_fired", _on_match_event):
		engine.disconnect("event_fired", _on_match_event)
	engine = engine_in
	if engine != null and is_instance_valid(engine):
		_connect(engine, "event_fired", _on_match_event)
	if started and breadcrumbs != null:
		breadcrumbs.record("match", "match", "kickoff", _match_detail())


func observe_input(event: InputEvent) -> void:
	if breadcrumbs == null or event == null:
		return
	if event is InputEventKey:
		if not event.pressed or event.echo:
			return
		var label := DebugBreadcrumbs.shortcut_label(event.keycode)
		if label == "":
			return
		breadcrumbs.record("key", _current_screen(), label, "")
	elif event is InputEventMouseButton:
		if not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
			return
		var action := _pointer_action(event.position)
		if action.is_empty():
			return
		breadcrumbs.record(str(action["kind"]), _current_screen(), str(action["target"]), "")


func _bind_menus(menus: Object) -> void:
	var shell = menus.get("shell")
	if shell != null:
		_shell_state = shell.get("state")
		_connect(_shell_state, "changed", _on_shell_changed)
	var league = menus.get("league")
	if league != null:
		_league_screen = league.get("screen")
		if _league_screen != null:
			_league_state = _league_screen.get("state")
			_connect(_league_state, "changed", _on_league_changed)
			_connect(_league_screen, "visibility_changed", _on_league_visibility)
	_connect(menus.get("bus"), "selection_changed", _on_bus_selection)


func _connect(source: Variant, signal_name: String, handler: Callable) -> void:
	if source == null or not is_instance_valid(source):
		return
	if not source.has_signal(signal_name):
		return
	if source.is_connected(signal_name, handler):
		return
	source.connect(signal_name, handler)


func _record_initial() -> void:
	if breadcrumbs == null or _shell_state == null:
		return
	var screen := str(_shell_state.get("screen"))
	if screen != "":
		breadcrumbs.record("screen", "shell", screen, "initial")


func _on_shell_changed(scope: String) -> void:
	if breadcrumbs == null or _shell_state == null:
		return
	match scope:
		"screen":
			var next := str(_shell_state.get("screen"))
			if next == "":
				next = "closed"
			breadcrumbs.record("screen", "shell", next,
				"from %s" % str(_shell_state.get("prev_screen")))
		"volume":
			breadcrumbs.record("action", "shell", "volume", str(_shell_state.get("volume")))
		"hud":
			breadcrumbs.record("action", "shell", "hud", str(_shell_state.get("hud_visible")))
		"mode":
			breadcrumbs.record("action", "shell", "match_mode",
				str(_shell_state.get("match_mode")))
		"session":
			breadcrumbs.record("action", "shell", "session",
				"match=%s season=%s" % [str(_shell_state.get("has_match")),
					str(_shell_state.get("has_season"))])


func _on_league_changed(scope: String) -> void:
	if breadcrumbs == null or _league_state == null:
		return
	if _league_screen != null and not _flag(_league_screen.get("visible")):
		return
	if scope == "mode":
		breadcrumbs.record("page", "league", str(_league_state.get("mode")),
			_league_detail())
	elif scope == "stats" or scope == "report":
		var key := "stats_filter" if scope == "stats" else "report_filter"
		breadcrumbs.record("page", "league",
			"%s:%s" % [str(_league_state.get("mode")), scope],
			str(_league_state.get(key)))


func _on_league_visibility() -> void:
	if breadcrumbs == null or _league_screen == null:
		return
	var detail := str(_league_state.get("mode")) if _league_state != null else ""
	if _flag(_league_screen.get("visible")):
		breadcrumbs.record("screen", "league", "league", detail)
	else:
		breadcrumbs.record("screen", "league", "leave", detail)


func _on_wiki_changed(scope: String) -> void:
	if breadcrumbs == null or _wiki_state == null or scope != "page":
		return
	var target := "close"
	var detail := "depth=0"
	var stack_raw = _wiki_state.call("stack")
	var stack: Array = stack_raw if stack_raw is Array else []
	if not stack.is_empty():
		var current: Dictionary = _wiki_state.call("current")
		target = "%s:%s" % [str(current.get("page", "")), str(current.get("id", ""))]
		detail = "depth=%d" % stack.size()
	breadcrumbs.record("page", "wiki", target, detail)


func _on_bus_selection(kind: String, id: String) -> void:
	if breadcrumbs == null:
		return
	breadcrumbs.record("action", _current_screen(), "select:%s:%s" % [kind, id], "")


func _on_match_event(event: Dictionary) -> void:
	if breadcrumbs == null:
		return
	var kind := str(event.get("type", ""))
	if not LIFECYCLE_KINDS.has(kind):
		return
	var detail := ""
	if engine != null and is_instance_valid(engine):
		var score = engine.get("score")
		if score is Array and (score as Array).size() >= 2:
			detail = "score=%d-%d" % [int(score[0]), int(score[1])]
	breadcrumbs.record("match", "match", kind, detail)


func _pointer_action(pos: Vector2) -> Dictionary:
	if game == null or not is_instance_valid(game):
		return {}
	var scale := maxf(_number(game.get("chrome_scale"), 1.0), 0.001)
	var design := pos / scale
	var prematch = game.get("prematch")
	if _call_bool(prematch, "is_open"):
		var id := _button_at(prematch.get("screen"), design)
		return {"kind": "action", "target": id} if id != "" else {}
	var wiki = game.get("wiki_host")
	if _call_bool(wiki, "is_open"):
		var id := _button_at(wiki.get("screen"), design)
		return {"kind": "action", "target": id} if id != "" else {}
	if _flag(game.get("select_open")):
		var id := _button_at(game.get("selector"), design)
		return {"kind": "action", "target": id} if id != "" else {}
	var menus = game.get("menus")
	if menus != null and _call_bool(menus, "active"):
		var league = menus.get("league")
		if _call_bool(league, "is_open"):
			var lscreen = league.get("screen")
			var id := _button_at(lscreen, design)
			var god := _god_confirm(lscreen, id)
			if not god.is_empty():
				return god
			if id == "":
				return {}
			return {"kind": "god_action" if id.begins_with("god:") else "action",
				"target": id}
		var shell = menus.get("shell")
		if shell != null:
			var shell_point := pos / maxf(_number(shell.get("ui_scale"), 1.0), 0.001)
			var id := _button_at(shell, shell_point)
			return {"kind": "action", "target": id} if id != "" else {}
	var view = game.get("view")
	if view == null:
		return {}
	var id := str(view.call("button_at", pos))
	if id != "":
		return {"kind": "action", "target": id}
	var picked := int(view.call("pick", pos))
	if picked >= 0:
		return {"kind": "action", "target": "player:%d" % picked}
	return {}


func _god_confirm(screen: Variant, id: String) -> Dictionary:
	if screen == null or not is_instance_valid(screen):
		return {}
	var confirm = screen.get("market_confirm")
	if confirm == null or not _call_bool(confirm, "is_open"):
		return {}
	var verb := str(confirm.get("verb"))
	if verb == "":
		return {}
	if id == "market_no":
		return {"kind": "action", "target": "market:cancel"}
	if id == "market_yes":
		return {"kind": "god_action", "target": "market:%s" % verb}
	return {}


func _current_screen() -> String:
	if game == null or not is_instance_valid(game):
		return ""
	if _call_bool(game.get("prematch"), "is_open"):
		return "prematch"
	if _call_bool(game.get("wiki_host"), "is_open"):
		return "wiki"
	if _flag(game.get("select_open")):
		return "select"
	var menus = game.get("menus")
	if menus != null and _call_bool(menus, "active"):
		if _call_bool(menus.get("league"), "is_open"):
			return "league"
		var shell = menus.get("shell")
		if shell != null:
			var state = shell.get("state")
			if state != null:
				var screen := str(state.get("screen"))
				if screen != "":
					return "shell:" + screen
		return "menu"
	return "match"


func _button_at(target: Variant, point: Vector2) -> String:
	if target == null or not is_instance_valid(target):
		return ""
	if not target.has_method("button_at"):
		return ""
	return str(target.call("button_at", point))


func _call_bool(target: Variant, method: String) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	if not target.has_method(method):
		return false
	return target.call(method) == true


func _flag(value: Variant) -> bool:
	return value == true


func _number(value: Variant, fallback: float = 0.0) -> float:
	if value is float or value is int:
		return float(value)
	return fallback


func _match_detail() -> String:
	if engine == null or not is_instance_valid(engine):
		return ""
	var home := str(game.get("home_id")) if game != null and is_instance_valid(game) else ""
	var away := str(game.get("away_id")) if game != null and is_instance_valid(game) else ""
	return "seed=%s home=%s away=%s" % [str(engine.get("seed_value")), home, away]


func _league_detail() -> String:
	if _league_screen == null:
		return ""
	var nav = _league_screen.get("nav")
	if nav == null or not nav.has_method("depth"):
		return ""
	return "stack=%d" % int(nav.call("depth"))
