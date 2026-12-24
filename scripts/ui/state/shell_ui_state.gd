class_name ShellUiState
extends RefCounted


signal changed(scope: String)

var screen := ""
var prev_screen := ""
var has_match := false
var has_season := false
var confirm_action := "quit"
var volume: float = Prefs.DEFAULT_BGM
var hud_visible: bool = Prefs.DEFAULT_HUD
var match_mode: String = Prefs.DEFAULT_MODE
var currency: String = Prefs.DEFAULT_CURRENCY
var prefs_path: String = Prefs.PATH


func open(next: String, prev: String = "") -> void:
	if screen == next and prev_screen == prev:
		return
	screen = next
	prev_screen = prev
	changed.emit("screen")


func set_has_match(value: bool) -> void:
	if has_match == value:
		return
	has_match = value
	changed.emit("session")


func set_has_season(value: bool) -> void:
	if has_season == value:
		return
	has_season = value
	changed.emit("session")


func set_volume(value: float) -> void:
	var next := Prefs.clamp_volume(value)
	if is_equal_approx(volume, next):
		return
	volume = next
	changed.emit("volume")


func set_hud(value: bool) -> void:
	if hud_visible == value:
		return
	hud_visible = value
	changed.emit("hud")


func set_mode(value: String) -> void:
	var next := Prefs.normalize_mode(value)
	if match_mode == next:
		return
	match_mode = next
	changed.emit("mode")


func set_currency(value: String) -> void:
	var next := Prefs.normalize_currency(value)
	if currency == next:
		return
	currency = next
	changed.emit("currency")
