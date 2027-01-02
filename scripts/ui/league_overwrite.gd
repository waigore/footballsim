class_name LeagueOverwrite
extends RefCounted

const ACTION_AUTHORITY := {
	"copy": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"create": {"category": "god", "scope": "world", "sim_entry": ["LeagueSeasonBoot.begin_create"], "god_coupled": false},
	"overwrite_no": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"overwrite_yes:copy": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"overwrite_yes:create": {"category": "god", "scope": "world", "sim_entry": ["LeagueSeasonBoot.begin_create"], "god_coupled": false},
}



const CREATE := "create"
const COPY := "copy"


var mode := ""
var name := ""
var slugs: Array = []

var _sheet: ConfirmSheet = null
var _screen = null
var _vp := Vector2.ZERO


func is_open() -> bool:
	return mode != ""


func ask(next_mode: String, next_name: String, taken: Array, host: Object = null) -> void:
	mode = next_mode
	name = next_name.strip_edges()
	slugs = taken.duplicate()
	if host != null:
		_screen = host
	_show()


func _open_sheet() -> ConfirmSheet:
	if _sheet != null:
		return _sheet
	var host := _screen as Control
	if host == null:
		return null
	_sheet = ConfirmSheet.new()
	_sheet.name = "OverwriteConfirm"
	host.add_child(_sheet)
	_sheet.confirmed.connect(_answer)
	_sheet.cancelled.connect(_cancel)
	return _sheet


func clear() -> void:
	mode = ""
	name = ""
	slugs = []
	_vp = Vector2.ZERO
	if _sheet != null:
		_sheet.close()


func answer(screen: Object) -> void:
	var kind := mode
	var drop := slugs.duplicate()
	clear()
	if kind == CREATE:
		LeagueSaveDoors.create_over(screen, drop)
	elif kind == COPY:
		LeagueSystemActions.save_as_over(screen, drop)


func cancel(screen: Object) -> void:
	clear()
	screen.refresh()


func hit(p: Vector2) -> String:
	if _sheet == null:
		return ""
	match _sheet.button_at(p):
		"confirm":
			return "overwrite_yes"
		"cancel":
			return "overwrite_no"
	return ""


func sync() -> void:
	if not is_open() or _sheet == null or _screen == null:
		return
	var vp: Vector2 = _screen.design_vp()
	if vp == _vp:
		return
	_show()


func rect_for(id: String) -> Rect2:
	if _sheet == null:
		return Rect2()
	return _sheet.rect_for("confirm" if id == "yes" else "cancel")


static func describe(rows: Array) -> String:
	var lines: Array = []
	for row in rows:
		var label := str(row.get("name", row.get("slug", "")))
		var dated := FixtureCalendar.day_label(str(row.get("current_date", "")))
		var status := LeagueLoadSheet.status_label(str(row.get("status", "")))
		lines.append("%s · %s · %s" % [label, dated, status] if dated != "" \
			else "%s · %s" % [label, status])
	var head := "\n".join(PackedStringArray(lines))
	return "%s\nis replaced by this one." % head


func _rows() -> Array:
	var out: Array = []
	for row in LeagueSaveCatalog.list():
		if slugs.has(str(row.get("slug", ""))):
			out.append(row)
	return out


func _show() -> void:
	if _screen == null:
		return
	var sheet := _open_sheet()
	if sheet == null:
		return
	_vp = _screen.design_vp()
	sheet.open("OVERWRITE SAVE?", describe(_rows()), "OVERWRITE", "CANCEL",
		_vp, _screen.touch)
	sheet.move_to_front()


func _answer() -> void:
	if _screen != null:
		answer(_screen)


func _cancel() -> void:
	if _screen != null:
		cancel(_screen)
