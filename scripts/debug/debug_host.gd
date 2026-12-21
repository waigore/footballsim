class_name DebugHost
extends Node


const BADGE_LAYER := 119

var game: Node = null
var port := DebugMode.DEFAULT_PORT
var bridge_ok := true
var chrome: CanvasLayer = null
var badge: DebugBadge = null
var breadcrumbs: DebugBreadcrumbs = null
var sources: DebugBreadcrumbSources = null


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
	_build_chrome()
	if breadcrumbs == null:
		breadcrumbs = DebugBreadcrumbs.new()
	if sources == null:
		sources = DebugBreadcrumbSources.new(self, breadcrumbs, game)
	sources.bind_world()


func _build_chrome() -> void:
	chrome = CanvasLayer.new()
	chrome.name = "DebugChrome"
	chrome.layer = BADGE_LAYER
	add_child(chrome)
	badge = DebugBadge.new()
	chrome.add_child(badge)
	badge.show_status(port, bridge_ok)


func observe_input(event: InputEvent) -> void:
	if sources != null:
		sources.observe_input(event)


func bind_match(engine: Object, started: bool = false) -> void:
	if sources != null:
		sources.bind_match(engine, started)


func status_text() -> String:
	return DebugBadge.text_for(port, bridge_ok)
