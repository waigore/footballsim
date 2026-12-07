class_name LeagueDoors
extends RefCounted


const PAGE := 0.9

const STEP := 120.0

const EDGE := 1.0e7


static func key(screen, code: int) -> bool:
	if LeagueBusy.busy(screen):
		return true
	if _typed(screen, code):
		return true
	if code == KEY_ESCAPE or code == KEY_BACKSPACE:
		if screen.mode == screen.MODE_WIZARD and LeagueWizardActions.floor_open(screen) != "":
			LeagueWizardActions.close_floor(screen)
			return true
		go_back(screen)
		return true
	if screen.mode == screen.MODE_WIZARD and LeagueWizardActions.floor_open(screen) != "":
		if _floor_key(screen, code):
			return true
	if screen.mode == screen.MODE_HUB and (code == KEY_ENTER or code == KEY_KP_ENTER):
		LeagueBusy.next(screen, LeagueBusy.CONTINUE,
			func() -> LeagueBusyJob: return LeagueSeasonDoors.continue_day(screen))
		return true
	var page: float = screen.body.size.y * PAGE if screen.body != null else 0.0
	match code:
		KEY_UP, KEY_W:
			screen.scroll_by(-STEP)
		KEY_DOWN, KEY_S:
			screen.scroll_by(STEP)
		KEY_PAGEUP:
			screen.scroll_by(-page)
		KEY_PAGEDOWN:
			screen.scroll_by(page)
		KEY_HOME:
			screen.scroll_by(-EDGE)
		KEY_END:
			screen.scroll_by(EDGE)
		_:
			return false
	return true


static func text_key(screen, code: int, unicode: int) -> bool:
	if unicode <= 0 or LeagueTextField.accepts(LeagueTextField.char_of(code)):
		return false
	return _typed(screen, 0, char(unicode))


static func _typed(screen, code: int, ch: String = "") -> bool:
	if screen.mode == screen.MODE_WIZARD:
		if _edit(screen.state.wizard, code, ch):
			screen.refresh()
			return true
	if screen.mode == screen.MODE_SYSTEM and LeagueSystemActions.type_name(screen, code, ch):
		return true

	if screen.mode == screen.MODE_INTEREST:
		return _type_query(screen, "interest_query", code, ch)

	if screen.mode == screen.MODE_JOB_PICK:
		return _type_query(screen, "job_query", code, ch)

	if screen.mode == screen.MODE_STATS:
		var typed_stats: Array = LeagueTextField.type_name(str(screen.state.stats_filter.get("team", "")), code)
		if bool(typed_stats[0]):
			screen.state.stats_filter["team"] = str(typed_stats[1])
			screen.refresh()
			return true
	if screen.mode != screen.MODE_REPORT or code < KEY_1 or code > KEY_9:
		return false
	var want := code - KEY_1
	if not LeagueGoalDoors.has_clip(screen, want):
		return false
	LeagueGoalDoors.play(screen, want)
	return true


static func _type_query(screen: Object, field: String, code: int, ch: String) -> bool:
	var query := str(screen.state.get(field))
	var typed: Array = LeagueTextField.type_char(query, ch) if ch != "" \
		else LeagueTextField.type_name(query, code)
	if not bool(typed[0]):
		return false
	screen.state.set(field, str(typed[1]).to_lower())
	screen.refresh()
	return true


static func _floor_key(screen: LeagueScreen, code: int) -> bool:
	var list := screen.pinned.list
	match code:
		KEY_UP, KEY_W:
			list.move_mark(-1)
		KEY_DOWN, KEY_S:
			list.move_mark(1)
		KEY_HOME:
			list.mark_first()
		KEY_END:
			list.mark_last()
		KEY_PAGEUP:
			list.scroll_by(-FloorList.SCROLL_STEP)
		KEY_PAGEDOWN:
			list.scroll_by(FloorList.SCROLL_STEP)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			LeagueWizardActions.set_floor(screen, LeagueWizardActions.floor_open(screen),
				LeagueWizardActions.floor_at(screen, list.mark))
		_:
			return false
	screen.refresh()
	return true


static func _edit(state: Dictionary, code: int, ch: String) -> bool:
	return LeagueTextField.type_char_into(state, ch) if ch != "" \
		else LeagueTextField.type_name_into(state, code)


static func press(screen, id: String) -> bool:
	if id == "":
		return false
	if LeagueBusy.busy(screen):
		return false
	if id == LeagueBusy.ADVANCE:
		LeagueSeasonDoors.advance_to_date(screen)
		return true
	if LeagueBusy.gated(id):
		_slow(screen, id)
		return true
	if LeagueFieldFocus.kind_of(id) != "":
		LeagueFieldFocus.press(screen, LeagueFieldFocus.kind_of(id))
		screen.refresh()
		return true
	screen.focus.blur()
	if id == "delete_yes":
		screen.delete.answer(screen)
		return true
	if id == "delete_no":
		screen.delete.cancel(screen)
		return true
	if _action(screen, id):
		return true
	return false


static func _action(screen: Object, id: String) -> bool:
	if LeagueStatsActions.press(screen, id):
		return true
	if LeagueEuropeActions.press(screen, id):
		return true
	if LeagueConmebolActions.press(screen, id):
		return true
	if LeagueReportActions.press(screen, id):
		return true
	if LeagueCupDoors.press(screen, id):
		return true
	if LeagueMarketDoors.press(screen, id):
		return true
	if LeagueJobDoors.press(screen, id):
		return true
	if LeagueGoalDoors.press(screen, id):
		return true
	if LeagueSeasonDoors.press(screen, id):
		return true
	if LeagueSaveDoors.press(screen, id):
		return true
	if LeagueWizardActions.press(screen, id):
		return true
	if LeagueSystemActions.press(screen, id):
		return true
	if LeaguePanelDoors.press(screen, id):
		return true
	if id.begins_with("club:"):
		screen.club_requested.emit(id.substr(5))
		return true
	if id.begins_with("player:"):
		screen.entity_requested.emit(WikiModel.PLAYER, id.substr(7))
		return true
	if id.begins_with("manager:"):
		screen.entity_requested.emit(WikiModel.MANAGER, id.substr(8))
		return true
	if id == "menu":
		screen.pages.close()
		return true
	if id == "table":
		open_table(screen)
		return true
	if id == "calendar":
		open_calendar(screen)
		return true
	if id == "podium":
		read_podium(screen)
		return true
	if id == "system":
		LeagueSystemActions.open(screen)
		return true
	return false


static func _slow(screen: LeagueScreen, id: String) -> void:
	screen.focus.blur()
	if id == LeagueBusy.BACK:
		go_back(screen)
		return
	if id == LeagueBusy.CREATE:
		LeagueBusy.next(screen, id, func() -> LeagueBusyJob: return LeagueSaveDoors.create(screen))
		return
	LeagueBusy.next(screen, id,
		func() -> LeagueBusyJob: return LeagueSeasonDoors.continue_day(screen))


static func go_back(screen: LeagueScreen) -> void:
	LeagueBusy.next(screen, LeagueBusy.BACK, func() -> void: back(screen))


static func back(screen) -> void:

	screen.focus.blur()


	if screen.delete_confirm_open():
		screen.delete.cancel(screen)
		return
	if screen.mode == screen.MODE_WIZARD:
		screen.pages.close()
		return
	if screen.mode == screen.MODE_LOAD:


		if str(screen.state.load_from) == "system" and not screen.nav.is_empty():
			LeagueNavStack.restore(screen, screen.nav.pop())
			return
		screen.pages.close()
		return
	if screen.season == null:
		screen.pages.close()
		return
	if screen.mode == screen.MODE_CUP_DRAW:
		LeagueCupDoors.leave_draw(screen)
	if screen.nav.is_empty():
		return
	LeagueNavStack.restore(screen, screen.nav.pop())


static func can_back(screen) -> bool:
	if screen.mode == screen.MODE_WIZARD or screen.mode == screen.MODE_LOAD:
		return true
	if screen.season == null:
		return true
	return not screen.nav.is_empty()


static func open_hub(screen) -> void:
	if screen.mode != screen.MODE_HUB:
		screen.pages.push_page()
	screen.mode = screen.MODE_HUB
	screen.refresh()


static func go(screen, next: String) -> void:
	if next != screen.mode:
		screen.pages.push_page()
	screen.mode = next


static func open_table(screen) -> void:
	go(screen, screen.MODE_TABLE)
	LeaguePanelDoors.attach_table(screen)
	screen.refresh()


static func open_calendar(screen) -> void:
	screen.state.advance_notice = ""
	go(screen, screen.MODE_CALENDAR)
	LeagueCalendar.open(screen)

static func read_podium(screen) -> void:
	go(screen, screen.MODE_PODIUM)
	screen.refresh()
