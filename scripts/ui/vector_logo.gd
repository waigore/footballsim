class_name VectorLogo
extends Control


var _spec: Dictionary = {}
var _custom_club: Dictionary = {}
var _mode := ""
var _last_size := Vector2.ZERO


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(56.0, 56.0)


func show_club(club_id: String, club: Dictionary = {}) -> void:
	_mode = "spec"
	_custom_club = {}
	_spec = LogoRegistry.club_spec(club_id, club)
	_last_size = Vector2.ZERO
	_rebuild()


func show_competition(comp_id: String, comp: Dictionary = {}) -> void:
	_mode = "spec"
	_custom_club = {}
	_spec = LogoRegistry.competition_spec(comp_id, comp)
	_last_size = Vector2.ZERO
	_rebuild()


func show_custom_club(club: Dictionary) -> void:
	_mode = "custom_club"
	_spec = {}
	_custom_club = club
	_last_size = Vector2.ZERO
	_rebuild()


func show_custom_competition(comp: Dictionary) -> void:
	_mode = "spec"
	_custom_club = {}
	var cid := str(comp.get("id", "custom_comp"))
	_spec = LogoFallback.competition_spec(cid, comp)
	_last_size = Vector2.ZERO
	_rebuild()


func show_spec(spec: Dictionary) -> void:
	_mode = "spec"
	_custom_club = {}
	_spec = spec
	_last_size = Vector2.ZERO
	_rebuild()


func clear() -> void:
	_mode = ""
	_spec = {}
	_custom_club = {}
	_last_size = Vector2.ZERO
	for child in get_children():
		remove_child(child)
		child.queue_free()


func current_spec() -> Dictionary:
	return _spec


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and size != _last_size:
		_rebuild()


func _rebuild() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	_last_size = size
	if _mode == "custom_club":
		_rebuild_custom_club()
		return
	if _mode == "spec":
		LogoRenderer.render_into(self, _spec, size)


func _rebuild_custom_club() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var crest := CustomClubCrest.new()
	crest.name = "CustomCrest"
	var side := minf(size.x, size.y)
	var w := side * 0.875
	crest.position = Vector2((size.x - w) * 0.5, (size.y - side) * 0.5)
	crest.size = Vector2(w, side)
	add_child(crest)
	crest.show_club(_custom_club)
