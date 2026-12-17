class_name WorldPulseCopy
extends RefCounted


const BAND_LABELS := {
	"secure": "SECURE", "scrutiny": "SCRUTINY",
	"under_pressure": "UNDER PRESSURE", "on_the_brink": "ON THE BRINK",
}

const SEVERITY_LABELS := {
	"ffp_points_deduction": "FFP CRISIS", "ffp_embargo": "FFP CRISIS",
	"ffp_arrears": "FFP ARREARS", "unbeaten_run": "UNBEATEN RUN",
	"winless_run": "WINLESS RUN", "table_climb": "TABLE CLIMB",
	"table_plunge": "TABLE PLUNGE", "title_race": "TITLE RACE",
	"relegation_run_in": "RELEGATION SCRAP", "scoring_streak": "SCORING STREAK",
	"hot_form": "HOT FORM", "golden_boot": "GOLDEN BOOT LEAD",
	"assist_race": "ASSIST RACE LEAD", "tightrope": "1 YELLOW FROM BAN",
	"youngster_breakthrough": "YOUNGSTER BREAKTHROUGH",
	"vacancy": "VACANCY", "appointment": "NEW SEAT",
}

const FAMILY_LABELS := {"hot_seat": "HOT SEAT", "club": "CLUB", "player": "PLAYER"}

const CATEGORY_LABELS := {"all": "ALL", "hot_seat": "HOT SEAT", "clubs": "CLUBS",
	"players": "PLAYERS"}

const LENS_LABELS := {"world": "WORLD", "my_teams": "MY TEAMS"}

const NEWS_PHRASES := {
	"sack": "Sacked", "appoint": "Appointed", "poach": "Appointed",
	"promote": "Appointed", "retire": "Retired", "expire": "Left at contract end",
	"resign": "Resigned", "mutual": "Left by mutual consent",
	"review": "Left after review", "trophy": "Won a trophy",
}


static func safe_text(value: Variant) -> String:
	if value == null:
		return ""
	var text := str(value)
	return "" if text == "<null>" else text


static func band_label(token: String) -> String:
	return str(BAND_LABELS.get(token, token.replace("_", " ").to_upper()))


static func family_label(family: String) -> String:
	return str(FAMILY_LABELS.get(family, family.to_upper()))


static func severity_label(severity: String) -> String:
	return str(SEVERITY_LABELS.get(severity, severity.replace("_", " ").to_upper()))


static func category_label(category: String) -> String:
	return str(CATEGORY_LABELS.get(category, category.to_upper()))


static func lens_label(lens: String) -> String:
	return str(LENS_LABELS.get(lens, lens.to_upper()))


static func short_date(date: String) -> String:
	var text := safe_text(date)
	if text.length() < 10:
		var month := month_label(text)
		return month
	var month_index := int(text.substr(5, 2))
	if month_index < 1 or month_index > 12:
		return text.to_upper()
	return "%d %s" % [int(text.substr(8, 2)),
		FixtureCalendar.MONTHS[month_index - 1]]


static func month_label(month_key: String) -> String:
	var text := safe_text(month_key)
	if text.length() < 7:
		return text.to_upper()
	var month_index := int(text.substr(5, 2))
	if month_index < 1 or month_index > 12:
		return text.to_upper()
	return "%s %s" % [FixtureCalendar.MONTHS[month_index - 1], text.substr(0, 4)]


static func ordinal(value: int) -> String:
	if value <= 0:
		return "—"
	var suffix := "TH"
	var mod := value % 100
	if mod < 11 or mod > 13:
		match value % 10:
			1:
				suffix = "ST"
			2:
				suffix = "ND"
			3:
				suffix = "RD"
	return "%d%s" % [value, suffix]


static func position_label(position: int, target: int) -> String:
	var pos := ordinal(position) if position > 0 else "—"
	if target <= 0:
		return pos
	return "%s (TGT %s)" % [pos, ordinal(target)]


static func form_label(won: int, drawn: int, lost: int) -> String:
	return "%dW %dD %dL" % [won, drawn, lost]


static func watch_label(opponent: String, date: String, watching: bool) -> String:
	var verb := "WATCHING" if watching else "WATCH"
	return "%s · vs %s %s" % [verb, safe_text(opponent).to_upper(), short_date(date)]


static func footer_text(total: int, cap: int) -> String:
	return "SHOWING TOP %d OF %d ARCS · FILTER BY CATEGORY TO SEE MORE" % [
		mini(cap, total), total]


static func empty_view(lens: String, category: String, has_followed: bool,
		lens_total: int) -> Dictionary:
	if lens == "my_teams" and not has_followed:
		return {"text": "NO FOLLOWED TEAMS · FOLLOW CLUBS OR PLAYERS TO TRACK THEIR ARCS",
			"action": {"id": "pulse:teams", "label": "TEAMS OF INTEREST"}}
	if lens == "my_teams" and lens_total == 0:
		return {"text": "NO ARCS FOR YOUR TEAMS · SWITCH TO WORLD TO BROWSE ALL LEAGUES",
			"action": {"id": "pulse:lens:world", "label": "VIEW WORLD"}}
	if category != "all":
		return {"text": "NO %s ARCS RIGHT NOW" % category_label(category),
			"action": {"id": "pulse:cat:all", "label": "SHOW ALL"}}
	return {"text": "NO ARCS · THE WORLD IS QUIET", "action": {}}


static func result_text(club_goals: int, opp_goals: int, home: bool,
		opponent: String, position: int) -> String:
	var opp := safe_text(opponent).to_upper()
	var venue := "at home" if home else "away"
	var base := ""
	if club_goals > opp_goals:
		base = "Beat %s %d-%d" % [opp, club_goals, opp_goals]
	elif club_goals == opp_goals:
		base = "Drew %d-%d with %s %s" % [club_goals, opp_goals, opp, venue]
	else:
		base = "Lost %d-%d %s vs %s" % [club_goals, opp_goals, venue, opp]
	if position <= 0:
		return base
	return "%s; %s" % [base, ordinal(position)]


static func swing_text(club_goals: int, opp_goals: int, home: bool,
		opponent: String, position: int, up: bool) -> String:
	var opp := safe_text(opponent).to_upper()
	var base := ""
	if club_goals > opp_goals:
		base = "Beat %s %d-%d" % [opp, club_goals, opp_goals]
	elif club_goals == opp_goals:
		base = "Drew %d-%d with %s" % [club_goals, opp_goals, opp]
	else:
		base = "Lost %d-%d vs %s" % [club_goals, opp_goals, opp]
	if position <= 0:
		return base
	return "%s; %s %s" % [base, "up to" if up else "down to", ordinal(position)]


static func news_text(kind: String, manager_name: String, detail: String) -> String:
	var phrase := str(NEWS_PHRASES.get(kind, kind.replace("_", " ").capitalize()))
	var person := safe_text(manager_name).to_upper()
	var reason := safe_text(detail).strip_edges()
	if kind == "trophy" and reason != "":
		return "Won %s" % reason.to_upper()
	if reason != "" and kind != "trophy":
		return "%s %s (%s)" % [phrase, person, reason]
	return "%s %s" % [phrase, person]


static func yellow_text(count: int, opponent: String, minute: int) -> String:
	var suffix := "%d'" % minute if minute > 0 else ""
	return ("%s yellow vs %s %s" % [ordinal(count), safe_text(opponent).to_upper(),
		suffix]).strip_edges()


static func form_text(goals: int, assists: int, rating: float, result: String,
		opponent: String, club_goals: int, opp_goals: int) -> String:
	var opp := safe_text(opponent).to_upper()
	var score := "%d-%d" % [club_goals, opp_goals]
	if goals > 0:
		return "Scored %d in a %s %s vs %s" % [goals, score, result, opp]
	if assists > 0:
		return "Assisted %d in a %s %s vs %s" % [assists, score, result, opp]
	return "Rated %.1f in a %s %s vs %s" % [rating, score, result, opp]


static func breakthrough_text(previous: int, current: int, month_key: String) -> String:
	return "OVR %d → %d in %s" % [previous, current, month_label(month_key)]


static func penalty_text(points: int, applied: int, reason: String) -> String:
	var label := safe_text(reason).replace("_", " ").to_upper()
	if applied == 1:
		return "%d-point deduction applied%s" % [points, " (%s)" % label if label != "" else ""]
	return "%d-point FFP charge booked%s" % [points, " (%s)" % label if label != "" else ""]
