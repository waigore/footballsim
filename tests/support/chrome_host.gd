class_name TestChromeHost
extends Node


var hud_scale := 1.0
var chrome_scale := 1.0
var token_scale := 1.0
var touch := false
var paused := false
var match_started := false
var fixture_arg_given := false
var seeded := 1000
var home_id := "ENG-MUN1"
var away_id := "ENG-MCI1"
var mode := "highlights"
var in_highlight := false
var highlight_until := -1.0
var speed := 1.0
var fast_mode := true
var select_open := false
var select_from_menu := false
var sel_layer: CanvasLayer = null
var selector = null
var hud = null
var hud_layer: CanvasLayer = null
var bar_layer: CanvasLayer = null
var actors = null
var camera = null
var dev: DevCapture = null
var view: MatchView = null
var menus: MenuHost = null
var wiki_host: WikiHost = null
var prematch: PreMatchHost = null


func build() -> void:
	view = MatchView.new(self)
	actors = Node2D.new()
	actors.set_script(load("res://scripts/view/actor_layer.gd"))
	add_child(actors)
	hud_layer = CanvasLayer.new()
	hud_layer.layer = 10
	add_child(hud_layer)
	hud = Control.new()
	hud.set_script(load("res://scripts/ui/hud.gd"))
	hud.game = self
	hud_layer.add_child(hud)
	dev = DevCapture.new()
	menus = MenuHost.new()
	menus.attach(self)
	bar_layer = CanvasLayer.new()
	add_child(bar_layer)
	var shell: AppShell = menus.shell
	shell.get_parent().remove_child(shell)
	bar_layer.add_child(shell)
	menus.shell = shell
	menus.shell.name = "Shell"
	wiki_host = WikiHost.new(self)
	wiki_host.build()
	prematch = PreMatchHost.mount(self)


func get_viewport_rect() -> Rect2:
	return get_viewport().get_visible_rect()


func _sync_overlay_scale() -> void:
	var scales: Dictionary = view.overlay_scale(hud_layer, dev)
	hud_scale = float(scales["hud"])
	touch = bool(scales["touch"])
	chrome_scale = float(scales["chrome"])
	token_scale = float(scales["token"])
	ChromeDensity.sync(chrome_scale, get_viewport())
	bar_layer.transform = Transform2D.IDENTITY.scaled(Vector2(chrome_scale, chrome_scale))
	if sel_layer != null:
		sel_layer.transform = bar_layer.transform
	menus.sync(bar_layer.transform, chrome_scale, touch)
	wiki_host.sync_scale()
	prematch.sync(bar_layer.transform, chrome_scale, touch)


func open_select(from_menu: bool = false) -> void:
	select_from_menu = from_menu
	select_open = true
	paused = true
	var sheet := FixtureSheet.new(self)
	sheet.build()
	sheet.open(from_menu)
	sel_layer = sheet.game.sel_layer
	selector = sheet.game.selector
	if selector == null:
		return
	selector.ui_scale = chrome_scale
	selector.touch = touch
	sel_layer.visible = true


func _input(event: InputEvent) -> void:
	if menus != null and event is InputEventMouseButton and event.pressed:
		menus.input.handle(event, event.position)


func _close_select() -> void:
	select_open = false
	if sel_layer != null:
		sel_layer.visible = false


func _on_fixture_confirmed(_home: String, _away: String) -> void:
	pass
