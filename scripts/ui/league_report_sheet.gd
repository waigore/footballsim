class_name LeagueReportSheet
extends RefCounted


const HEADER := 58.0

const PLAY_W := 44.0
const PLAY_H := ReportChrome.PLAY_H
const GUTTER := 16.0

const COMPACT_H := LeagueReportCompact.COMPACT_H
const MIN_COL := LeagueReportCompact.MIN_COL
const GRID_EDGE := LeagueReportCompact.GRID_EDGE
const NAME_INSET := LeagueReportCompact.NAME_INSET

const ALL_CHIP := LeagueReportFilters.ALL_CHIP
const INTEREST_CHIP := LeagueReportFilters.INTEREST_CHIP

static func caption_y(story_h: float = 0.0, shift: float = 0.0,
		head_role: StringName = ReportChrome.HEAD_SIZE) -> float:
	return ReportChrome.caption_y(head_role) + shift + MatchStoryBlock.caption_shift(story_h)


static func events_top(story_h: float = 0.0, shift: float = 0.0,
		head_role: StringName = ReportChrome.HEAD_SIZE) -> float:
	return ReportChrome.events_top(head_role) + shift + MatchStoryBlock.caption_shift(story_h)


static func _touch_top(vp: Vector2, touch: bool) -> float:
	return maxf(HEADER, SearchBand.field_over_band(vp).end.y) if touch else HEADER


static func row_h() -> float:
	return ChromeRhythm.pitch(ReportChrome.ROW_H, UiTheme.bold(), ReportChrome.RESULT_SIZE)


static func clip_h() -> float:
	return ChromeRhythm.stack_pitch(ReportChrome.CLIP_H, ChromeRhythm.ROW_PAD, UiTheme.bold(),
		ReportChrome.RESULT_SIZE, ResultEventList.COMMENT_SIZE)

var hints := DateHints.new()

var names := InterestNames.new()

var board := ReportBoard.new()

var strip := board.strip


static func columns(vp: Vector2) -> Dictionary:
	var w := (vp.x - 48.0 - GUTTER) * 0.5
	return {"home_x": 24.0, "away_x": 24.0 + w + GUTTER, "w": maxf(w, 120.0)}


static func compact_bands(rect: Rect2) -> Dictionary:
	return LeaguePlanRows.band(rect)


static func compact_cells(rect: Rect2, fixture: Dictionary, bold: Font) -> Dictionary:
	return LeagueReportCompact.cells(rect, fixture, bold, LeaguePlanRows.frame_lead(),
		LeaguePlanRows.chip_trail())


func layout(vp: Vector2, view: Dictionary) -> Array:
	var items: Array = []

	board.view = view
	var touch := bool(view.get("touch", false))
	var roundup: Array = view.get("roundup", [])
	var flags := LeagueReportFilters.flags(view, roundup)
	items.append(LeagueExtra.back_item(touch))
	if not roundup.is_empty():
		items.append({"id": "continue", "kind": "button", "label": "CONTINUE", "primary": true,
			"pinned": true, "rect": LeagueExtra.primary_rect(vp, 140.0, touch)})
	var filter_top := _touch_top(vp, touch)
	var y: float = filter_top + (70.0 if filter_top == HEADER else 12.0)
	var chips := LeagueReportFilters.chips(vp, flags, touch, filter_top)
	if not chips.is_empty():
		var strip_h: float = LeagueReportFilters.strip_height(touch)
		items.append({"id": "", "kind": "band", "pinned": true,
			"rect": Rect2(0.0, filter_top, vp.x, strip_h)})
		items.append_array(chips)
		y = filter_top + strip_h + 14.0
	var stories: Dictionary = view.get("storylines", {})
	if not stories.is_empty():
		var heads := HeadlineStrip.layout(vp, stories, y, touch, false,
			LeagueInterestMark.set_of(view.get("interests", [])))
		items.append_array(heads.get("items", []))
		y = float(heads.get("next_y", y))
	var rows := LeagueReportFilters.shown(roundup, flags)
	y = LeagueReportCompact.append_rows(items, rows, flags, vp, touch, y)
	if rows.is_empty() and not roundup.is_empty():
		items.append({"id": "", "kind": "note", "label": "No results match these filters.",
			"rect": Rect2(24.0, y, vp.x - 48.0, 24.0)})
	if not roundup.is_empty():
		board.settle(items, vp)
		return items
	var report := {"fixture": view.get("fixture", {}), "events": view.get("events", [])}
	var plan := _numbered(report, view)
	var clips: Dictionary = plan["clips"]
	var numbered: Array = plan["numbered"]


	var head_plan := ReportChrome.head_plan(view.get("fixture", {}), vp.x, UiTheme.bold())
	var head_role := StringName(head_plan["role"])
	var head_px := float(head_plan["px"])
	var head_shift := 0.0
	if touch:
		var flag_box: Vector2 = EntityLabel.heading_flag_size(head_px)
		var head_top: float = EntityLabel.heading_flag_y(ReportChrome.head_y(),
			UiTheme.bold(), head_px, flag_box.y)
		head_shift = maxf(0.0,
			SearchBand.field_over_band(vp).end.y + 10.0 - head_top)
	view["head_shift"] = head_shift
	var story: Dictionary = view.get("match_story", {})
	var story_h := MatchStoryBlock.content_height(vp, story)
	view["story_height"] = story_h
	var story_block := MatchStoryBlock.layout(vp, story,
		MatchStoryBlock.top_y(head_shift, head_role))
	if not (story_block.get("item", {}) as Dictionary).is_empty():
		items.append(story_block["item"])
	var places := columns(vp)
	var top := events_top(story_h, head_shift, head_role)
	if bool(view.get("summary_only", false)) and str(view.get("summary_note", "")) != "":
		items.append(_summary_note_item(view, vp, top))
	var cursors := {"home": top, "away": top}
	var row_h := row_h()
	var clip_h := clip_h()
	for item in numbered:
		var e: Dictionary = item["event"]
		var side := LeagueRoundup.side_of(report["fixture"], e)
		var clip: Dictionary = clips.get(int(item["goal"]), {}) if int(item["goal"]) >= 0 else {}
		var h := clip_h if not clip.is_empty() else row_h
		var x := float(places["home_x"]) if side == "home" else float(places["away_x"])
		var line := Rect2(x, float(cursors[side]), float(places["w"]), h)
		var pid := str(e.get("player_id", ""))
		items.append({"id": EntityLabel.player_door(pid), "kind": "event",
			"event": e, "side": side, "clip": clip, "rect": line})
		if not clip.is_empty():
			items.append({"id": "goal:%d" % int(item["goal"]), "kind": "play", "clip": clip,
				"loading": bool(view.get("clip_loading", false)),
				"rect": ReportChrome.play_rect(line)})
		cursors[side] = float(cursors[side]) + h + 1.0
	board.settle(items, vp)
	return items


func report_layer() -> Control:
	return board


static func _summary_note_item(view: Dictionary, vp: Vector2, top: float) -> Dictionary:
	var note := str(view.get("summary_note", ""))
	var width := maxf(vp.x - 48.0, 1.0)
	var lines: Array = MatchStoryBlock.wrap_lines(note, width)
	var height := float(maxi(lines.size(), 1)) * MatchStoryBlock.line_height()
	return {"id": "", "kind": "summary", "label": note,
		"rect": Rect2(24.0, top, width, height)}


static func _numbered(report: Dictionary, view: Dictionary) -> Dictionary:
	var clips := {}
	for row in view.get("highlights", []):
		clips[int(row.get("goal_index", -1))] = row
	var numbered: Array = []
	var goal := 0
	var fx: Dictionary = view.get("fixture", {})
	for e in LeagueRoundup.lines(report):
		var ordinal := -1
		if LeagueRoundup.is_goal(e):
			ordinal = goal
			goal += 1
		numbered.append({"event": e, "goal": ordinal, "fx": fx})
	return {"clips": clips, "numbered": numbered}


# gd-tools: no cover start

func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		_hints: DateHints) -> void:
	var roundup: Array = view.get("roundup", [])
	var date := str(view.get("day", ""))
	var kicker := "MATCH REPORT"
	var caption := ""
	var right := 0.0
	if not roundup.is_empty():
		kicker = "RESULTS"
		caption = LeagueReportView.day_caption(date, str(view.get("day_end", date)))

		right = LeagueExtra.primary_rect(vp, 140.0,
			bool(view.get("touch", false))).size.x + 12.0
	else:
		caption = str(view.get("summary_caption", ""))
	LeagueExtra.header(c, vp, fonts, kicker, caption, right, true,
		bool(view.get("touch", false)))

# gd-tools: no cover end
