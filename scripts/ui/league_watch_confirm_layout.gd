class_name LeagueWatchConfirmLayout
extends Control

const WIDE := LeagueWatchConfirmView.WIDE
const EDGE := LeagueWatchConfirmView.EDGE
const PAD_TOP := LeagueWatchConfirmView.PAD_TOP
const PAD_BOTTOM := LeagueWatchConfirmView.PAD_BOTTOM
const ACCENT_H := LeagueWatchConfirmView.ACCENT_H
const GAP := LeagueWatchConfirmView.GAP
const ROW_H := LeagueWatchConfirmView.ROW_H
const ROW_GAP := LeagueWatchConfirmView.ROW_GAP
const DOOR_H := LeagueWatchConfirmView.DOOR_H
const TITLE_H := LeagueWatchConfirmView.TITLE_H
const BODY_H := LeagueWatchConfirmView.BODY_H
const HINT_H := LeagueWatchConfirmView.HINT_H
const TITLE_SIZE := LeagueWatchConfirmView.TITLE_SIZE
const BODY_SIZE := LeagueWatchConfirmView.BODY_SIZE
const HINT_SIZE := LeagueWatchConfirmView.HINT_SIZE
const TITLE_ROLE := LeagueWatchConfirmView.TITLE_ROLE
const BODY_ROLE := LeagueWatchConfirmView.BODY_ROLE
const HINT_ROLE := LeagueWatchConfirmView.HINT_ROLE
const OPTION_MAX := LeagueWatchConfirmView.OPTION_MAX
const TITLE_TEXT := LeagueWatchConfirmView.TITLE_TEXT
const CONFIRM_TEXT := LeagueWatchConfirmView.CONFIRM_TEXT
const CANCEL_TEXT := LeagueWatchConfirmView.CANCEL_TEXT
const HINT_DESKTOP := LeagueWatchConfirmView.HINT_DESKTOP
const HINT_TOUCH := LeagueWatchConfirmView.HINT_TOUCH

var open := false
var fixture_id := ""
var fixture_label := ""
var match_only := true
var chosen := {}
var focus := 0
var _hover := ""

var _screen = null
var _sides: Array = []
var _vp := Vector2.ZERO
var _scrim: ColorRect = null
var _center: CenterContainer = null
var _panel: PanelContainer = null
var _title_label: Label = null
var _body_label: Label = null
var _option_box: VBoxContainer = null
var _options: Array = []
var _ok: DoorButton = null
var _no: DoorButton = null
var _hint_label: Label = null


func _option_ids() -> Array:
	var ids: Array = ["match"]
	for side in _sides:
		ids.append(str((side as Dictionary).get("id", "")))
	return ids


func _paint() -> void:
	var ids := _option_ids()
	for i in range(_options.size()):
		var option := _options[i] as TickButton
		if i >= ids.size():
			option.visible = false
			continue
		option.visible = true
		if ids[i] == "match":
			option.setup("THIS MATCH ONLY", match_only)
			continue
		var cid := str(ids[i])
		var abbr := cid
		for entry in _sides:
			if str((entry as Dictionary).get("id", "")) == cid:
				abbr = str((entry as Dictionary).get("abbr", cid))
				break
		option.setup("ALL FOR %s" % abbr, bool(chosen.get(cid, false)))
	_title_label.text = TITLE_TEXT
	_title_label.add_theme_font_size_override("font_size",
		ChromeDensity.read_size(TITLE_SIZE))
	_body_label.text = LeagueWatchConfirmView.body(fixture_label, _sides, chosen)
	_body_label.add_theme_font_size_override("font_size",
		ChromeDensity.read_size(BODY_SIZE))
	_hint_label.text = LeagueWatchConfirmView.hint(_screen != null and bool(_screen.touch))
	_hint_label.add_theme_font_size_override("font_size",
		ChromeDensity.read_size(HINT_SIZE))
	_sync_focus()
	if _vp.x > 0.0:
		_fit(minf(WIDE, maxf(_vp.x - 2.0 * EDGE, 1.0)))
		_sort(self)


func _sync_focus() -> void:
	var ids := _option_ids()
	var total := ids.size()
	focus = clampi(focus, 0, total + 1)
	for i in range(_options.size()):
		var hovered := false
		if i < total:
			var hover_id := "watch:match" if ids[i] == "match" \
				else "watch:club:" + str(ids[i])
			hovered = _hover == hover_id
		(_options[i] as TickButton).set_hover(i < total and (focus == i or hovered))
	_ok.set_focused(focus == total)
	_no.set_focused(focus == total + 1)
	_ok.set_hover(_hover == "watch:confirm")
	_no.set_hover(_hover == "watch:cancel")


func _settle() -> void:
	if _screen == null:
		return
	_vp = _screen.design_vp()
	_ok.custom_minimum_size = Vector2(0.0, DOOR_H)
	_no.custom_minimum_size = Vector2(0.0, DOOR_H)
	_fit(minf(WIDE, maxf(_vp.x - 2.0 * EDGE, 1.0)))
	size = _vp
	position = Vector2.ZERO
	_scrim.position = Vector2.ZERO
	_scrim.size = _vp
	_center.position = Vector2.ZERO
	_center.size = _vp
	_sort(self)


func _fit(wide: float) -> void:
	var inner: float = maxf(wide - 2.0 * EDGE, 1.0)
	var title_h: float = maxf(TITLE_H,
		LeagueWatchConfirmView.text_height(_title_label.text, TITLE_ROLE, TITLE_SIZE, inner))
	var body_h: float = maxf(BODY_H,
		LeagueWatchConfirmView.text_height(_body_label.text, BODY_ROLE, BODY_SIZE, inner))
	var hint_h: float = maxf(HINT_H,
		LeagueWatchConfirmView.text_height(_hint_label.text, HINT_ROLE, HINT_SIZE, inner))
	_title_label.custom_minimum_size = Vector2(inner, title_h)
	_body_label.custom_minimum_size = Vector2(inner, body_h)
	_hint_label.custom_minimum_size = Vector2(inner, hint_h)
	_title_label.size.x = inner
	_body_label.size.x = inner
	_hint_label.size.x = inner
	var count := _option_ids().size()
	var height: float = ACCENT_H + PAD_TOP + PAD_BOTTOM + title_h + body_h + hint_h + DOOR_H \
		+ float(count) * ROW_H + float(maxi(count - 1, 0)) * ROW_GAP + float(4 * GAP)
	_panel.custom_minimum_size = Vector2(wide, height)
	_title_label.update_minimum_size()
	_body_label.update_minimum_size()
	_hint_label.update_minimum_size()
	_panel.update_minimum_size()
	_center.update_minimum_size()


static func _sort(node: Node) -> void:
	if node is Container:
		(node as Container).notification(Container.NOTIFICATION_SORT_CHILDREN)
	for child in node.get_children():
		_sort(child)
