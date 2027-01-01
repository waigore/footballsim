class_name LeagueFieldFocus
extends RefCounted


const WIZARD := "wizard"
const SYSTEM := "system"
const INTEREST := "interest"
const PLAYER_INTEREST := "player_interest"
const JOB_FILTER := "job_filter"
const NEWS_PICK := "news_pick"
const SEARCH := "search"


var kind := ""


static func kind_of(id: String) -> String:
	if id == "name":
		return WIZARD
	if id == "sys:name":
		return SYSTEM
	if id == "interest:search":
		return INTEREST
	if id == "player_interest:search":
		return PLAYER_INTEREST
	if id == "jobpick:filter":
		return JOB_FILTER
	if id == "news:pick:query":
		return NEWS_PICK
	return ""


static func press(screen, want: String) -> void:
	var rect: Rect2 = field_rect(screen, want)
	if rect.size.y <= 0.0:
		return
	screen.focus.take(want, rect, field_text(screen, want), float(screen.ui_scale))


static func field_text(screen, want: String) -> String:
	if want == WIZARD:
		return str(screen.state.wizard.get("name", ""))
	if want == SYSTEM:
		return str(screen.state.sys.get("name", ""))
	if want == JOB_FILTER:
		return str(screen.state.job_query)
	if want == NEWS_PICK:
		var filter: Dictionary = screen.state.news_filter
		return str(filter.get("query", ""))
	if want == PLAYER_INTEREST:
		return str(screen.state.player_interest_query)
	return str(screen.state.interest_query)


func take(want: String, rect: Rect2, text: String, scale: float = 1.0) -> void:
	if want == kind and SoftKeyboard.shown():
		return
	kind = want
	SoftKeyboard.show_field(text, SoftKeyboard.frame_of(rect, scale), LeagueTextField.MAX_CHARS)


func blur() -> void:
	if kind == "":
		return
	kind = ""
	SoftKeyboard.hide()


func owns(id: String) -> bool:
	return kind != "" and kind_of(id) == kind


func sync(screen) -> void:
	if kind == "":
		return
	if field_rect(screen, kind).size.y > 0.0:
		return
	blur()


static func field_rect(screen, want: String) -> Rect2:
	var vp: Vector2 = screen.design_vp()
	if want == WIZARD and str(screen.mode) == LeagueScreen.MODE_WIZARD:
		return _find(screen.sheets.start.wizard_layout(vp, screen.current_view()), "name")
	if want == SYSTEM and str(screen.mode) == LeagueScreen.MODE_SYSTEM:
		return _find(screen.sheets.system.layout(vp, screen.current_view()), "sys:name")
	if want == INTEREST and str(screen.mode) == LeagueScreen.MODE_INTEREST:
		return _find(screen.sheets.interest.layout(vp, screen.current_view()), "interest:search")
	if want == PLAYER_INTEREST \
			and str(screen.mode) == LeagueScreen.MODE_PLAYER_INTEREST:
		return _find(screen.sheets.player_interest.layout(vp, screen.current_view()),
			"player_interest:search")
	if want == JOB_FILTER and str(screen.mode) == LeagueScreen.MODE_JOB_PICK:
		return _find(screen.sheets.job_pick.layout(vp, screen.current_view()), "jobpick:filter")
	if want == NEWS_PICK and str(screen.mode) == LeagueScreen.MODE_NEWS_HUB:
		return _find(screen.sheets.news_hub.layout(vp, screen.current_view()), "news:pick:query")
	return Rect2()

static func _find(items: Array, id: String) -> Rect2:
	for item in items:
		if str(item.get("id", "")) == id:
			return item["rect"]
	return Rect2()
