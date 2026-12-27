class_name DebugHost
extends Node


const BADGE_LAYER := 119

var game: Node = null
var port := DebugMode.DEFAULT_PORT
var bridge_ok := true
var chrome: CanvasLayer = null
var badge: DebugBadge = null
var crumbs: DebugBreadcrumbs = null
var feed: DebugBreadcrumbFeed = null
var trace: DebugMatchTrace = null
var store: DebugIncidentStore = null
var flow: DebugCaptureFlow = null
var pill: DebugPill = null
var bridge: DebugBridge = null


static func mount(host: Node, args: PackedStringArray = OS.get_cmdline_user_args(),
		feature: bool = OS.has_feature(DebugMode.FEATURE)) -> DebugHost:
	if not DebugMode.enabled(args, feature):
		return null
	var node := DebugHost.new()
	node.name = "DebugHost"
	node.process_mode = Node.PROCESS_MODE_ALWAYS
	node.game = host
	node.port = DebugMode.port(args)
	host.add_child(node)
	return node


func _ready() -> void:
	chrome = CanvasLayer.new()
	chrome.name = "DebugChrome"
	chrome.layer = BADGE_LAYER
	add_child(chrome)
	bridge = DebugBridge.new(DebugBridgeRoutes.new(self))
	bridge_ok = bridge.start(port)
	badge = DebugBadge.new()
	chrome.add_child(badge)
	badge.show_status(port, bridge_ok)
	badge.apply_safe(_vp_size())
	if not get_viewport().size_changed.is_connected(_on_viewport_size):
		get_viewport().size_changed.connect(_on_viewport_size)
	crumbs = DebugBreadcrumbs.new()
	feed = DebugBreadcrumbFeed.new(game, crumbs)
	feed.bind()
	feed.poll()
	trace = DebugMatchTrace.new()
	trace.follow(game.get("engine"))
	DebugMode.ensure_capture_action()
	store = DebugIncidentStore.new()
	flow = DebugCaptureFlow.new(self, store)
	flow.opened.connect(_sync_capture_badge)
	flow.finished.connect(_on_capture_finished)
	add_child(flow)
	if DisplayCaps.touch():
		add_pill()


func _vp_size() -> Vector2:
	return get_viewport().get_visible_rect().size


func _on_viewport_size() -> void:
	var vp := _vp_size()
	if badge != null:
		badge.apply_safe(vp)
	if pill != null:
		pill.place(vp)
	_sync_capture_badge()


func add_pill() -> void:
	pill = DebugPill.new()
	chrome.add_child(pill)
	pill.place(_vp_size())
	pill.tapped.connect(_open_capture)


func _open_capture() -> void:
	if flow != null:
		flow.open()


func _on_capture_finished(_key: String) -> void:
	_sync_capture_badge()


func _sync_capture_badge() -> void:
	if badge == null:
		return
	if flow == null or not flow.is_open() or flow.overlay == null:
		badge.visible = true
		return
	var vp := _vp_size()
	badge.apply_safe(vp)
	var shown := flow.overlay.banner_rect(vp)
	badge.visible = not shown.intersects(badge.rect_for(vp))


func _process(_delta: float) -> void:
	feed.poll()
	trace.follow(game.get("engine"))
	bridge.poll()
	_sync_capture_badge()


func _exit_tree() -> void:
	if trace != null:
		trace.release()
	if bridge != null:
		bridge.stop()


func _input(event: InputEvent) -> void:
	if flow.is_open():
		return
	if event.is_action_pressed(DebugMode.CAPTURE_ACTION):
		get_viewport().set_input_as_handled()
		_open_capture()
		return
	if pill != null and pill.owns(event):
		return
	feed.on_input(event)


func blocks_scene_input(event: InputEvent) -> bool:
	if flow != null and flow.is_open():
		return event is InputEventMouse or event is InputEventKey \
			or event is InputEventScreenTouch or event is InputEventScreenDrag
	return pill != null and pill.owns(event)


func is_frozen() -> bool:
	return flow != null and flow.is_open()


func back() -> void:
	flow.back()


func status_text() -> String:
	return DebugBadge.text_for(port, bridge_ok)
