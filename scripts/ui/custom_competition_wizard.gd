class_name CustomCompetitionWizard
extends CustomClubWizard

const PHONE_STRIP := 64.0
const STATUS_H := 48.0
const TIGHT_W := 340.0

var _lines: Label = null


func _init() -> void:
	super()
	name = "CompetitionWizard"
	save_text = "SAVE COMPETITION"
	_save.setup(save_text)
	strip_h = PHONE_STRIP


func _build_pane() -> void:
	_lines = _label(_pane, "Structure", &"meta")
	_lines.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_lines.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lines.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_lines.clip_text = true


func _paint_pane() -> void:
	var accent := Color.from_string(str(draft.read("identity/accent")), UiTheme.color(&"gold"))
	_lines.add_theme_color_override("font_color", UiTheme.color(&"text"))
	_title.add_theme_color_override("font_color", accent.lightened(0.35))


func _rows() -> Array:
	return CustomCompetitionSteps.rows(draft as CustomCompetitionDraft)


func _is_squad_step() -> bool:
	return false


func _title_text(names: Array) -> String:
	if size.x < NARROW_H:
		var comp := draft as CustomCompetitionDraft
		if size.x < TIGHT_W:
			return comp.short_title()
		return "%s · %d/%d" % [comp.short_title(), comp.step + 1, names.size()]
	return super._title_text(names)


func _strip_shown() -> bool:
	return draft != null


func _strip_height(_width: float) -> float:
	return PHONE_STRIP


func _lay_pane(wide: bool) -> void:
	var comp := draft as CustomCompetitionDraft
	var inner := _pane.size - Vector2(24.0, 24.0)
	if wide:
		_lines.text = CustomCompetitionPreview.pane(comp)
		CustomClubWizardLayout.place(_lines, Vector2(12.0, 12.0),
			Vector2(inner.x, maxf(inner.y - STATUS_H - 8.0, 1.0)))
		CustomClubWizardLayout.place(_status, Vector2(12.0, _pane.size.y - 12.0 - STATUS_H),
			Vector2(inner.x, STATUS_H))
		return
	_lines.text = CustomCompetitionPreview.strip(comp)
	var status_w := minf(inner.x * 0.38, 160.0)
	CustomClubWizardLayout.place(_lines, Vector2(12.0, 6.0),
		Vector2(maxf(inner.x - status_w - 8.0, 1.0), _pane.size.y - 12.0))
	CustomClubWizardLayout.place(_status, Vector2(_pane.size.x - 12.0 - status_w, 6.0),
		Vector2(status_w, _pane.size.y - 12.0))
