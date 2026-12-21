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


static func mount(host: Node, args: PackedStringArray = OS.get_cmdline_user_args(),
		feature: bool = OS.has_feature(DebugMode.FEATURE)) -> DebugHost:
	if not DebugMode.enabled(args, feature):
		return null
	var node := DebugHost.new()
	node.name = "DebugHost"
	node.game = host
	node.port = DebugMode.port(args)
	host.add_child(node)
	return node


func _ready() -> void:
	chrome = CanvasLayer.new()
	chrome.name = "DebugChrome"
	chrome.layer = BADGE_LAYER
	add_child(chrome)
	badge = DebugBadge.new()
	chrome.add_child(badge)
	badge.show_status(port, bridge_ok)
	crumbs = DebugBreadcrumbs.new()
	feed = DebugBreadcrumbFeed.new(game, crumbs)
	feed.bind()
	feed.poll()
	trace = DebugMatchTrace.new()
	trace.follow(game.get("engine"))


func _process(_delta: float) -> void:
	feed.poll()
	trace.follow(game.get("engine"))


func _exit_tree() -> void:
	if trace != null:
		trace.release()


func _input(event: InputEvent) -> void:
	feed.on_input(event)


func status_text() -> String:
	return DebugBadge.text_for(port, bridge_ok)
