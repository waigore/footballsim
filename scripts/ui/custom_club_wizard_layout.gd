class_name CustomClubWizardLayout
extends RefCounted

const EDGE := 24.0
const ROW_H := 44.0
const GAP := 8.0
const WIDE := 960.0
const PANE_W := 300.0
const RAIL_MIN := 104.0
const FORM_MAX := 680.0
const NARROW_H := 560.0
const PANE_MIN_H := 312.0
const PANE_KITS_MIN_H := 354.0
const PANE_STATUS_H := 48.0
const SHEET_MIN_H := 82.0

var view = null


func _init(host: Control) -> void:
	view = host


func settle(viewport: Vector2 = Vector2.ZERO) -> void:
	var vp: Vector2 = viewport if viewport.x > 0.0 and viewport.y > 0.0 else view.get_viewport_rect().size
	view.size = vp
	view.position = Vector2.ZERO
	var wide_now := vp.x >= WIDE
	if view._is_squad_step() and wide_now != view._squad_wide:
		view._squad_wide = wide_now
		view._refresh_squad(wide_now)
	var narrow: bool = vp.x < NARROW_H
	view._back.set_compact(narrow)
	view._save.set_compact(narrow)
	var nav_role: StringName = &"meta" if narrow else &"body"
	UiTypography.apply(view._back, nav_role)
	UiTypography.apply(view._save, nav_role)
	var top_w: float = maxf(44.0 if narrow else 116.0, view._back.get_combined_minimum_size().x)
	var save_w: float = maxf(44.0 if narrow else 150.0, view._save.get_combined_minimum_size().x)
	place(view._back, Vector2(EDGE, 12.0), Vector2(top_w, ROW_H))
	place(view._save, Vector2(vp.x - EDGE - save_w, 12.0), Vector2(save_w, ROW_H))
	var title_role: StringName = &"meta" if narrow else &"section"
	UiTypography.apply(view._title, title_role)
	view._title.text = view._title_text(view.draft.steps())
	place(view._title, Vector2(EDGE + top_w + GAP, 12.0), Vector2(maxf(vp.x - 2.0 * EDGE - top_w
		- save_w - 2.0 * GAP, 1.0), ROW_H))
	var rail_y := 12.0 + ROW_H + GAP
	place(view._rail_box, Vector2(EDGE, rail_y), Vector2(vp.x - 2.0 * EDGE, ROW_H))
	_lay_rail()
	var foot_y: float = ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp)) - 12.0 - ROW_H
	var nav_w: float = minf(140.0 if narrow else 170.0, maxf((vp.x - 2.0 * EDGE - GAP) * 0.5, 1.0))
	place(view._prev, Vector2(EDGE, foot_y), Vector2(nav_w, ROW_H))
	place(view._next, Vector2(vp.x - EDGE - nav_w, foot_y), Vector2(nav_w, ROW_H))
	var top := rail_y + ROW_H + 12.0; var bottom := foot_y - 12.0
	view.strip_h = view._strip_height(vp.x - 2.0 * EDGE)
	_lay_content(vp, top, bottom)
	var nation_form: CustomClubForm = view.form
	if view._is_squad_step() and view.draft.player >= 0 and view.inspector_form.visible:
		nation_form = view.inspector_form
	view.nation_picker.settle(view.draft, nation_form, vp, view.touch)


func _lay_content(vp: Vector2, top: float, bottom: float) -> void:
	var wide: bool = view.wide_layout()
	var squad: bool = view._is_squad_step()
	var pad := 12.0 if wide else 8.0
	var avail := vp.x - 2.0 * EDGE
	var sheet_top := top
	var kits := CustomClubAwayKits.list(view.draft.club.get("colours", {})) if view.draft != null else []
	var pane_min: float = PANE_KITS_MIN_H if not kits.is_empty() else PANE_MIN_H
	if wide and squad:
		view._pane.visible = true
		view._lay_pane(true)
		var pane_w := clampf((vp.x - 2.0 * EDGE - 16.0) * 0.38, 360.0, 460.0)
		var sw := minf(maxf(vp.x - 2.0 * EDGE - 16.0 - pane_w, 1.0), 860.0)
		var x0 := EDGE + (vp.x - 2.0 * EDGE - sw - 16.0 - pane_w) * 0.5
		var h := maxf(bottom - top, 1.0)
		place(view._sheet, Vector2(x0, top), Vector2(sw, h))
		place(view._pane, Vector2(x0 + sw + 16.0, top), Vector2(pane_w, h))
		place(view.form, Vector2(x0 + 12.0, top + 12.0),
			Vector2(maxf(sw - 24.0, 1.0), maxf(h - 24.0, 1.0)))
		place(view.inspector_form, Vector2(x0 + sw + 28.0, top + 12.0),
			Vector2(maxf(pane_w - 24.0, 1.0), maxf(h - 24.0, 1.0)))
		for target in [view.form, view.inspector_form]:
			target.visible = true
			target.settle()
		return
	if wide and bottom - top >= pane_min:
		view._pane.visible = true
		var pane_x := vp.x - EDGE - PANE_W
		place(view._pane, Vector2(pane_x, top), Vector2(PANE_W, maxf(bottom - top, 1.0)))
		avail = pane_x - 2.0 * EDGE
		view._lay_pane(true)
	else:
		view._pane.visible = false
		if not wide:
			var strip: bool = view._strip_shown() and bottom - top - view.strip_h - 12.0 >= SHEET_MIN_H
			view._pane.visible = strip
			place(view._pane, Vector2(EDGE, top), Vector2(vp.x - 2.0 * EDGE, view.strip_h))
			view._lay_pane(false)
			if strip:
				sheet_top = top + view.strip_h + 12.0
	var sheet_w := minf(avail, FORM_MAX + 2.0 * pad); var sheet_x := EDGE + (avail - sheet_w) * 0.5
	var sheet_h := maxf(bottom - sheet_top, 1.0)
	place(view._sheet, Vector2(sheet_x, sheet_top), Vector2(sheet_w, sheet_h))
	place(view.form, Vector2(sheet_x + pad, sheet_top + pad),
		Vector2(maxf(sheet_w - 2.0 * pad, 1.0), maxf(sheet_h - 2.0 * pad, 1.0)))
	if squad:
		for target in [view.form, view.inspector_form]:
			place(target, Vector2(sheet_x + pad, sheet_top + pad),
				Vector2(maxf(sheet_w - 2.0 * pad, 1.0), maxf(sheet_h - 2.0 * pad, 1.0)))
			target.settle()
		view.form.visible = view.draft.player < 0
		view.inspector_form.visible = view.draft.player >= 0
		return
	view.form.visible = true
	view.inspector_form.visible = false
	view.form.settle()


func strip_shown() -> bool:
	return view.draft != null and view.draft.step <= 1


func strip_height(width: float) -> float:
	return CustomClubPreviewPane.strip_height(width, view.draft.club.get("colours", {}))


func paint_pane() -> void:
	view._pane.paint(view.draft.club)


func lay_pane(wide: bool) -> void:
	var kits := CustomClubAwayKits.list(view.draft.club.get("colours", {}))
	view._pane.lay(wide, view._is_squad_step(), kits)
	if wide and not view._is_squad_step():
		view._pane.status.visible = view._pane.size.y >= (354.0 if kits.size() > 0 else 250.0) + PANE_STATUS_H


func _lay_rail() -> void:
	var avail: float = view._rail_box.size.x
	var count: float = float(view.rail.size())
	var each: float = maxf((avail - GAP * (count - 1.0)) / count, RAIL_MIN)
	var total: float = each * count + GAP * (count - 1.0)
	var at: float = float(view.draft.step) if view.draft != null else 0.0
	var want: float = at * (each + GAP) - (avail - each) * 0.5
	view.rail_scroll = clampf(want, 0.0, maxf(total - avail, 0.0))
	for i in range(view.rail.size()):
		place(view.rail[i] as Control, Vector2(float(i) * (each + GAP) - view.rail_scroll, 0.0),
			Vector2(each, ROW_H))


static func place(node: Control, at: Vector2, extent: Vector2) -> void:
	node.position = at
	node.size = extent
