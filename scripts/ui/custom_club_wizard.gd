class_name CustomClubWizard
extends Control

const EDGE := 24.0
const ROW_H := 44.0
const GAP := 8.0
const WIDE := 960.0
const PANE_W := 300.0
const RAIL_MIN := 104.0
const STRIP_H := 88.0
const FORM_MAX := 680.0
const NARROW_H := 560.0
const PANE_MIN_H := 312.0
const PANE_KITS_MIN_H := 354.0
const PANE_STATUS_H := 48.0
const SHEET_MIN_H := 82.0

var save_text := "SAVE CLUB"
var strip_h := STRIP_H
var draft: CustomClubDraft = null
var touch := false
var rail_scroll := 0.0
var form: CustomClubForm = null
var rail: Array = []

var _back: CompactDoorButton = null
var _save: CompactDoorButton = null
var _prev: CompactDoorButton = null
var _next: CompactDoorButton = null
var _title: Label = null
var _status: Label = null
var _rail_box: Control = null
var _pane: Panel = null
var _sheet: Panel = null
var _crest: CustomClubCrest = null
var _home: CustomClubKit = null
var _keeper: CustomClubKit = null
var _aways: Array = []
var _away_caps: Array = []
var _closed := true
var _hover := ""


func _init() -> void:
	name = "ClubWizard"
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	_back = _door("‹  BACK", "Back")
	_save = _door(save_text, "Save")
	_prev = _door("‹  PREV STEP", "Prev")
	_next = _door("NEXT STEP  ›", "Next")
	_title = _label(self, "Title", 20)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rail_box = Control.new()
	_rail_box.name = "Rail"
	_rail_box.clip_contents = true
	_rail_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rail_box)
	_sheet = _panel("Sheet")
	form = CustomClubForm.new()
	add_child(form)
	_pane = _panel("Preview")
	_status = _label(_pane, "Status", 13)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_build_pane()
	visible = false


func _build_pane() -> void:
	_crest = CustomClubCrest.new()
	_crest.name = "Crest"
	_pane.add_child(_crest)
	_home = CustomClubKit.new()
	_home.name = "HomeKit"
	_pane.add_child(_home)
	_keeper = CustomClubKit.new()
	_keeper.name = "KeeperKit"
	_pane.add_child(_keeper)
	for cap in [["HomeCap", "HOME KIT"], ["KeeperCap", "GK KIT"]]:
		var caption := _label(_pane, str(cap[0]), 11)
		caption.text = str(cap[1])
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	for i in range(CustomClubAwayKits.MAX):
		var away := CustomClubKit.new()
		away.name = "AwayKit%d" % (i + 1)
		away.visible = false
		_pane.add_child(away)
		_aways.append(away)
		var cap := _label(_pane, "AwayCap%d" % (i + 1), 11)
		cap.text = "AWAY %d" % (i + 1)
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cap.add_theme_color_override("font_color", UiTheme.color(&"dim"))
		cap.visible = false
		_away_caps.append(cap)


func _build_rail(count: int) -> void:
	if rail.size() == count:
		return
	for seg in rail:
		_rail_box.remove_child(seg)
		(seg as Node).queue_free()
	rail.clear()
	for i in range(count):
		var seg := SegmentButton.new()
		seg.name = "Step%d" % (i + 1)
		_rail_box.add_child(seg)
		rail.append(seg)


func _door(text: String, node_name: String) -> CompactDoorButton:
	var door := CompactDoorButton.new()
	door.name = node_name
	door.setup(text)
	door.add_theme_font_size_override("font_size", 13)
	add_child(door)
	return door


func _panel(node_name: String) -> Panel:
	var panel := Panel.new()
	panel.name = node_name
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := UiTheme.box(&"Panel", &"panel")
	if box != null:
		panel.add_theme_stylebox_override("panel", box)
	add_child(panel)
	return panel


func _label(parent: Node, node_name: String, px: int) -> Label:
	var label := Label.new()
	label.name = node_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_size_override("font_size", px)
	parent.add_child(label)
	return label


func open(next: CustomClubDraft, is_touch: bool, viewport: Vector2) -> void:
	draft = next
	touch = is_touch
	_closed = false
	visible = true
	form.scroll = 0.0
	refresh(viewport)


func close() -> void:
	_closed = true
	visible = false


func is_open() -> bool:
	return not _closed


func refresh(viewport: Vector2 = Vector2.ZERO) -> void:
	if draft == null:
		return
	var names := draft.steps()
	_build_rail(names.size())
	var count: int = draft.check()["errors"].size()
	_save.disabled = count > 0
	_save.modulate.a = 1.0 if count == 0 else 0.45
	_prev.disabled = draft.step == 0
	_next.disabled = draft.step == names.size() - 1
	for i in range(rail.size()):
		var issues: int = draft.errors_for(i).size() if i < rail.size() - 1 else 0
		(rail[i] as SegmentButton).setup("%d %s%s" % [i + 1, names[i],
			" !" if issues > 0 else ""], i == draft.step)
	_status.text = "OK — ready to save" if count == 0 else "%d to fix before saving" % count
	_status.add_theme_color_override("font_color", UiTheme.color(&"live" if count == 0
		else &"danger"))
	_paint_pane()
	form.show_rows(_rows())
	settle(viewport)


func _rows() -> Array:
	return CustomClubSteps.rows(draft)


func _title_text(names: Array) -> String:
	return "%s  ·  STEP %d/%d" % [draft.title(), draft.step + 1, names.size()]


func _paint_pane() -> void:
	_crest.show_club(draft.club)
	var colours: Dictionary = draft.club.get("colours", {})
	var primary := Color.from_string(str(colours.get("primary", "")), Color("#c8102e"))
	var shorts := Color.from_string(str(colours.get("shorts", "")), Color.WHITE)
	var keeper := Color.from_string(str(colours.get("gk", "")), Color("#1f7a4c"))
	_home.show_kit(primary, shorts, str(colours.get("pattern", "solid")))
	_keeper.show_kit(keeper, Kits.ink(keeper))
	var kits := CustomClubAwayKits.list(colours)
	for i in range(_aways.size()):
		var node := _aways[i] as CustomClubKit
		var cap := _away_caps[i] as Label
		node.visible = i < kits.size()
		cap.visible = node.visible
		if not node.visible:
			continue
		var kit: Dictionary = kits[i]
		node.show_kit(Color.from_string(str(kit["shirt"]), primary),
			Color.from_string(str(kit["shorts"]), shorts), str(kit["pattern"]))


func wide_layout() -> bool:
	return size.x >= WIDE


func settle(viewport: Vector2 = Vector2.ZERO) -> void:
	var vp: Vector2 = viewport if viewport.x > 0.0 and viewport.y > 0.0 else get_viewport_rect().size
	size = vp
	position = Vector2.ZERO
	var narrow: bool = vp.x < NARROW_H
	_back.set_compact(narrow)
	_save.set_compact(narrow)
	_back.add_theme_font_size_override("font_size", 12 if narrow else 13)
	_save.add_theme_font_size_override("font_size", 12 if narrow else 13)
	var top_w: float = maxf(44.0 if narrow else 116.0, _back.get_combined_minimum_size().x)
	var save_w: float = maxf(44.0 if narrow else 150.0, _save.get_combined_minimum_size().x)
	_place(_back, Vector2(EDGE, 12.0), Vector2(top_w, ROW_H))
	_place(_save, Vector2(vp.x - EDGE - save_w, 12.0), Vector2(save_w, ROW_H))
	_title.add_theme_font_size_override("font_size", 12 if narrow else 20)
	_title.text = _title_text(draft.steps())
	_place(_title, Vector2(EDGE + top_w + GAP, 12.0), Vector2(maxf(vp.x - 2.0 * EDGE - top_w
		- save_w - 2.0 * GAP, 1.0), ROW_H))
	var rail_y := 12.0 + ROW_H + GAP
	_place(_rail_box, Vector2(EDGE, rail_y), Vector2(vp.x - 2.0 * EDGE, ROW_H))
	_lay_rail()
	var foot_y: float = ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp)) - 12.0 - ROW_H
	var nav_w: float = minf(140.0 if narrow else 170.0, maxf((vp.x - 2.0 * EDGE - GAP) * 0.5, 1.0))
	_place(_prev, Vector2(EDGE, foot_y), Vector2(nav_w, ROW_H))
	_place(_next, Vector2(vp.x - EDGE - nav_w, foot_y), Vector2(nav_w, ROW_H))
	var top := rail_y + ROW_H + 12.0
	var bottom := foot_y - 12.0
	strip_h = _strip_height(vp.x - 2.0 * EDGE)
	_lay_content(vp, top, bottom)


func _lay_content(vp: Vector2, top: float, bottom: float) -> void:
	var wide := wide_layout()
	var pad := 12.0 if wide else 8.0
	var avail := vp.x - 2.0 * EDGE
	var sheet_top := top
	if wide and bottom - top >= _pane_min_h():
		_pane.visible = true
		var pane_x := vp.x - EDGE - PANE_W
		_place(_pane, Vector2(pane_x, top), Vector2(PANE_W, maxf(bottom - top, 1.0)))
		avail = pane_x - 2.0 * EDGE
		_lay_pane(true)
	else:
		_pane.visible = false
		if not wide:
			var strip := _strip_shown() and bottom - top - strip_h - 12.0 >= SHEET_MIN_H
			_pane.visible = strip
			_place(_pane, Vector2(EDGE, top), Vector2(vp.x - 2.0 * EDGE, strip_h))
			_lay_pane(false)
			if strip:
				sheet_top = top + strip_h + 12.0
	var sheet_w := minf(avail, FORM_MAX + 2.0 * pad)
	var sheet_x := EDGE + (avail - sheet_w) * 0.5
	var sheet_h := maxf(bottom - sheet_top, 1.0)
	_place(_sheet, Vector2(sheet_x, sheet_top), Vector2(sheet_w, sheet_h))
	_place(form, Vector2(sheet_x + pad, sheet_top + pad),
		Vector2(maxf(sheet_w - 2.0 * pad, 1.0), maxf(sheet_h - 2.0 * pad, 1.0)))
	form.settle()


func _strip_shown() -> bool:
	return draft != null and draft.step <= 1


func _pane_min_h() -> float:
	if draft == null:
		return PANE_MIN_H
	var kits := CustomClubAwayKits.list(draft.club.get("colours", {}))
	return PANE_KITS_MIN_H if not kits.is_empty() else PANE_MIN_H


func _strip_height(width: float) -> float:
	if width >= 540.0 or draft == null:
		return STRIP_H
	return 104.0 if not CustomClubAwayKits.list(draft.club.get("colours", {})).is_empty() else STRIP_H


func _lay_pane(wide: bool) -> void:
	if not wide:
		_lay_strip()
		return
	(_pane.get_node("HomeCap") as Control).visible = true
	(_pane.get_node("KeeperCap") as Control).visible = true
	_place(_crest, Vector2((PANE_W - 96.0) * 0.5, 12.0), Vector2(96.0, 108.0))
	_place(_home, Vector2(50.0, 132.0), Vector2(88.0, 88.0))
	_place(_keeper, Vector2(162.0, 132.0), Vector2(88.0, 88.0))
	_place(_pane.get_node("HomeCap") as Control, Vector2(50.0, 220.0), Vector2(88.0, 18.0))
	_place(_pane.get_node("KeeperCap") as Control, Vector2(162.0, 220.0), Vector2(88.0, 18.0))
	var kits := CustomClubAwayKits.list(draft.club.get("colours", {}))
	var total := 76.0 * kits.size() + 8.0 * maxf(kits.size() - 1, 0)
	var start_x := (PANE_W - total) * 0.5
	for i in range(CustomClubAwayKits.MAX):
		var kit := _aways[i] as CustomClubKit
		var cap := _away_caps[i] as Label
		kit.visible = i < kits.size()
		cap.visible = i < kits.size()
		if i >= kits.size():
			continue
		var x := start_x + float(i) * 84.0
		_place(kit, Vector2(x, 250.0), Vector2(76.0, 76.0))
		_place(cap, Vector2(x, 326.0), Vector2(76.0, 16.0))
	var status_y := 354.0 if kits.size() > 0 else 250.0
	_status.visible = _pane.size.y >= status_y + PANE_STATUS_H
	if _status.visible:
		_place(_status, Vector2(12.0, status_y), Vector2(PANE_W - 24.0, PANE_STATUS_H))


func _lay_strip() -> void:
	(_pane.get_node("HomeCap") as Control).visible = false
	(_pane.get_node("KeeperCap") as Control).visible = false
	_status.visible = true
	var w := _pane.size.x
	var h := _pane.size.y
	var kits := CustomClubAwayKits.list(draft.club.get("colours", {}))
	var items: Array = [_crest, _home, _keeper]
	for i in range(CustomClubAwayKits.MAX):
		var kit := _aways[i] as CustomClubKit
		var cap := _away_caps[i] as Label
		kit.visible = i < kits.size()
		cap.visible = false
		if kit.visible:
			items.append(kit)
	if w >= 540.0 or kits.is_empty():
		var status_w := minf(maxf(w * 0.3, 104.0), 176.0)
		var left_w := maxf(w - 36.0 - status_w, 1.0)
		var gap := 6.0 if items.size() > 3 else 8.0
		var item_w := minf(56.0, (left_w - gap * float(items.size() - 1)) / float(items.size()))
		var x := 12.0
		for raw in items:
			_place(raw as Control, Vector2(x, (h - 64.0) * 0.5), Vector2(item_w, 64.0))
			x += item_w + gap
		_place(_status, Vector2(w - 12.0 - status_w, 12.0), Vector2(status_w, maxf(h - 24.0, 1.0)))
		return
	var gap := 4.0
	var item_w := minf(56.0, (w - 16.0 - gap * float(items.size() - 1))
		/ float(items.size()))
	var total := item_w * float(items.size()) + gap * float(items.size() - 1)
	var x := (w - total) * 0.5
	for raw in items:
		_place(raw as Control, Vector2(x, 8.0), Vector2(item_w, 58.0))
		x += item_w + gap
	_place(_status, Vector2(12.0, 72.0), Vector2(w - 24.0, 24.0))


func _lay_rail() -> void:
	var avail := _rail_box.size.x
	var count := float(rail.size())
	var each := maxf((avail - GAP * (count - 1.0)) / count, RAIL_MIN)
	var total := each * count + GAP * (count - 1.0)
	var at: float = float(draft.step) if draft != null else 0.0
	var want := at * (each + GAP) - (avail - each) * 0.5
	rail_scroll = clampf(want, 0.0, maxf(total - avail, 0.0))
	for i in range(rail.size()):
		_place(rail[i] as Control, Vector2(float(i) * (each + GAP) - rail_scroll, 0.0),
			Vector2(each, ROW_H))


static func _place(node: Control, at: Vector2, extent: Vector2) -> void:
	node.position = at
	node.size = extent


func button_at(p: Vector2) -> String:
	if _closed:
		return ""
	for pair in [[_back, "back"], [_save, "save"], [_prev, "prev"], [_next, "next"]]:
		var door := pair[0] as DoorButton
		if not door.disabled and door.get_global_rect().has_point(p):
			return str(pair[1])
	if _rail_box.get_global_rect().has_point(p):
		for i in range(rail.size()):
			if (rail[i] as Control).get_global_rect().has_point(p):
				return "step:%d" % i
		return ""
	return form.button_at(p)


func all_doors() -> Array:
	var out: Array = []
	for pair in [[_back, "back"], [_save, "save"], [_prev, "prev"], [_next, "next"]]:
		if not (pair[0] as DoorButton).disabled:
			out.append({"id": str(pair[1]), "node": pair[0]})
	for i in range(rail.size()):
		if _rail_box.get_global_rect().encloses((rail[i] as Control).get_global_rect()):
			out.append({"id": "step:%d" % i, "node": rail[i]})
	out.append_array(form.visible_doors())
	return out


func set_mouse(p: Vector2) -> void:
	var next := button_at(p)
	if next == _hover:
		return
	_hover = next
	_back.set_hover(next == "back")
	_save.set_hover(next == "save")
	_prev.set_hover(next == "prev")
	_next.set_hover(next == "next")
	for i in range(rail.size()):
		(rail[i] as SegmentButton).set_hover(next == "step:%d" % i)
	form.set_mouse(p)
