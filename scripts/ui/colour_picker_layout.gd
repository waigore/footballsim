class_name ColourPickerLayout
extends RefCounted

const ROW_H := 44.0
const GAP := 8.0
const PAD := 8.0
const SV_H := 120.0
const HUE_H := 44.0
const SWATCH_H := 44.0
const SW_GAP := 4.0
const VAL_H := 44.0
const SV_W := 32
const SV_TEX_H := 32

var view = null


func _init(host: Control) -> void:
	view = host


static func panel_height(narrow_form: bool) -> float:
	var rows := 4 if narrow_form else 2
	var grid := float(rows) * SWATCH_H + SW_GAP * float(rows - 1)
	return PAD + SV_H + 6.0 + HUE_H + 6.0 + grid + 6.0 + VAL_H + PAD


static func row_height(row: Dictionary, narrow_form: bool) -> float:
	if not bool(row.get("expanded", false)):
		return ROW_H
	return ROW_H + GAP + panel_height(narrow_form)


static func cols(narrow_form: bool) -> int:
	return 4 if narrow_form else 8


static func rows(cols_count: int) -> int:
	return 4 if cols_count == 4 else 2


func settle(wide: float) -> void:
	if view._trigger == null:
		return
	view._trigger.position = Vector2.ZERO
	view._trigger.size = Vector2(wide, ROW_H)
	view._trigger_swatch.position = Vector2(10.0, 8.0)
	view._trigger_swatch.size = Vector2(28.0, 28.0)
	view._trigger_hex.position = Vector2(46.0, 0.0)
	view._trigger_hex.size = Vector2(maxf(wide - 118.0, 1.0), ROW_H)
	view._trigger_pick.position = Vector2(maxf(wide - 70.0, 0.0), 0.0)
	view._trigger_pick.size = Vector2(62.0, ROW_H)
	if view._card == null:
		return
	var card_y := ROW_H + GAP
	var narrow_form := bool(view.form.call("narrow"))
	view._cols = cols(narrow_form)
	view._rows = rows(view._cols)
	var inner_x := PAD
	var inner_w := maxf(wide - 2.0 * PAD, 1.0)
	var y := PAD
	view._card.position = Vector2(0.0, card_y)
	view._card.size = Vector2(wide, panel_height(narrow_form))
	_put(view._sv, Vector2(inner_x, y), Vector2(inner_w, SV_H))
	y += SV_H + 6.0
	view._hue_tex_rect = Rect2(inner_x, y, inner_w, HUE_H)
	_put(view._hue_tex, Vector2(inner_x, y + 14.0), Vector2(inner_w, 16.0))
	y += HUE_H + 6.0
	var swatch_w := maxf((inner_w - SW_GAP * float(view._cols - 1))
		/ float(view._cols), 1.0)
	for i in range(view._swatch_nodes.size()):
		_put(view._swatch_nodes[i] as Control, Vector2(inner_x + float(i % view._cols)
			* (swatch_w + SW_GAP), y + float(int(i / view._cols)) * (SWATCH_H + SW_GAP)),
			Vector2(swatch_w, SWATCH_H))
	y += float(view._rows) * SWATCH_H + float(view._rows - 1) * SW_GAP + 6.0
	var done_w := 96.0
	_put(view._done, Vector2(inner_x + inner_w - done_w, y), Vector2(done_w, VAL_H))
	_put(view._live, Vector2(inner_x, y + 6.0), Vector2(32.0, 32.0))
	_put(view._hex_panel, Vector2(inner_x + 40.0, y), Vector2(maxf(inner_w - 144.0, 1.0),
		VAL_H))
	_put(view._hex_label, Vector2.ZERO, Vector2(view._hex_panel.size.x, VAL_H))
	sync_markers()


func sync_markers() -> void:
	if view._sv == null:
		return
	if view._sv.size.x > 0.0 and view._sv.size.y > 0.0:
		view._sv_marker.position = view._sv.position + Vector2(view.sat * view._sv.size.x - 6.0,
			(1.0 - view.val) * view._sv.size.y - 6.0)
		view._sv_marker.size = Vector2(12.0, 12.0)
	view._hue_marker.position = Vector2(view._hue_tex_rect.position.x + view.hue
		* maxf(view._hue_tex_rect.size.x - 8.0, 0.0), view._hue_tex_rect.position.y + 10.0)
	view._hue_marker.size = Vector2(8.0, 24.0)


static func _put(node: Control, at: Vector2, extent: Vector2) -> void:
	if node == null:
		return
	node.position = at
	node.size = extent
