class_name TestShellHost
extends Node2D


var menus: MenuHost = null
var fixture: FixtureSheet = null
var wiki_host: WikiHost = null
var selector = null
var sel_layer: CanvasLayer = null
var hud_layer: CanvasLayer = null
var prematch = null
var engine = null

var hud_scale := 1.0
var chrome_scale := 1.0
var touch := false
var paused := false
var select_open := false
var select_from_menu := false
var match_started := false
var fixture_arg_given := false
var result_recorded := false
var result_hold := false
var fast_mode := true
var in_highlight := false
var highlight_until := -1.0

var home_id := "ENG-MUN1"
var away_id := "ENG-MCI1"
var seeded := 1000
var match_rules := {}


func _ready() -> void:
	hud_layer = CanvasLayer.new()
	add_child(hud_layer)
	wiki_host = WikiHost.new(self)
	wiki_host.build()
	fixture = FixtureSheet.new(self)
	fixture.build()
	menus = MenuHost.new()
	menus.attach(self)


func open_select(from_menu: bool = false) -> void:
	fixture.open(from_menu)


func _close_select() -> void:
	fixture.close()


func _on_fixture_confirmed(home: String, away: String) -> void:
	fixture.confirm(home, away)


func new_match(_seed: int, _sides: Dictionary = {}) -> void:
	pass


func _input(event: InputEvent) -> void:
	if wiki_host != null and wiki_host.is_open():
		wiki_host.handle_input(event)
		return
	if menus != null:
		menus.handle_input(event, event.position if event is InputEventMouse else Vector2.ZERO)
