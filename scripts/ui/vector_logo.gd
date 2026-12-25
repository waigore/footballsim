class_name VectorLogo
extends Control


const MIN_SUPERSAMPLE := 384.0
const MAX_SUPERSAMPLE := 512.0

var _spec: Dictionary = {}
var _custom_club: Dictionary = {}
var _mode := ""
var _last_size := Vector2.ZERO
var _viewport: SubViewport = null
var _stage: Control = null
var _display: TextureRect = null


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
	if _stage != null:
		for child in _stage.get_children():
			_stage.remove_child(child)
			child.queue_free()
	if _display != null:
		_display.visible = false


func current_spec() -> Dictionary:
	return _spec


func stage() -> Control:
	return _stage


func supersample_size(target: Vector2) -> Vector2i:
	var side := maxf(minf(target.x, target.y), 1.0)
	var factor := clampf(ceilf(MIN_SUPERSAMPLE / side), 2.0, 4.0)
	var scaled := target * factor
	var peak := maxf(scaled.x, scaled.y)
	if peak > MAX_SUPERSAMPLE:
		scaled *= MAX_SUPERSAMPLE / peak
	return Vector2i(maxi(int(round(scaled.x)), 16), maxi(int(round(scaled.y)), 16))


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and size != _last_size:
		_rebuild()


func _ensure_surface() -> void:
	if _viewport == null:
		_viewport = SubViewport.new()
		_viewport.name = "LogoViewport"
		_viewport.transparent_bg = true
		_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		_viewport.gui_disable_input = true
		add_child(_viewport)
		_stage = Control.new()
		_stage.name = "Stage"
		_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_viewport.add_child(_stage)
	if _display == null:
		_display = TextureRect.new()
		_display.name = "Display"
		_display.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_display.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_display.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_display.texture = _viewport.get_texture()
		add_child(_display)


func _rebuild() -> void:
	if size.x <= 0.0 or size.y <= 0.0 or _mode == "":
		return
	_last_size = size
	_ensure_surface()
	var ss := supersample_size(size)
	_viewport.size = ss
	var ss_vec := Vector2(float(ss.x), float(ss.y))
	_stage.size = ss_vec
	_display.position = Vector2.ZERO
	_display.size = size
	_display.visible = true
	if _mode == "custom_club":
		_rebuild_custom_club(ss_vec)
	elif _mode == "spec":
		LogoRenderer.render_into(_stage, _spec, ss_vec)
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _rebuild_custom_club(box: Vector2) -> void:
	for child in _stage.get_children():
		_stage.remove_child(child)
		child.queue_free()
	var crest := CustomClubCrest.new()
	crest.name = "CustomCrest"
	var base_side := minf(size.x, size.y)
	var base_w := base_side * 0.875
	var ratio := minf(box.x / maxf(size.x, 1.0), box.y / maxf(size.y, 1.0))
	crest.size = Vector2(base_w, base_side)
	crest.scale = Vector2(ratio, ratio)
	crest.position = Vector2((box.x - base_w * ratio) * 0.5, (box.y - base_side * ratio) * 0.5)
	_stage.add_child(crest)
	crest.show_club(_custom_club)
