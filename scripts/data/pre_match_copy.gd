class_name PreMatchCopy
extends RefCounted


const DERBY_LINES := [
	"There is no friendly in this one. Our people expect us first to every ball.",
	"Form goes out of the window in a derby. We will need character, not just quality.",
	"These are the games you remember as a player. Nobody has to be motivated today.",
]

const FORM_GOOD_LINES := [
	"We have won {wins} of our last five. Belief is easy to talk about; we have it.",
	"The run is not luck. The players have earned the right to be confident.",
	"Winning becomes a habit. We want to keep it that way this afternoon.",
]

const FORM_POOR_LINES := [
	"Results have not come, but the work has. Today is a chance to answer with a performance.",
	"We are not hiding from the table. We are here to change it.",
	"One good afternoon can turn a season. We intend to have one.",
]

const PRESSURE_LINES := [
	"{place} is not where this club belongs, and the players know it.",
	"Everyone can read a table. Our job is to make the next game count.",
	"We carry the expectation of this club. That is a privilege, not a burden.",
]

const PLAIN_LINES := [
	"We respect {opponent}, but we have come here to win the game.",
	"They are a good side. So are we. Let us see who is better today.",
	"The plan is simple: be compact, be brave, take our chances.",
]

const KNOCKOUT_LINES := [
	"The tie is not over. We want the next leg to be ours.",
	"Cup football is about surviving the night. We intend to be in the next round.",
	"Ninety minutes decide this tie. We have prepared for the moment.",
]

const TITLE_LINES := [
	"These are the games that decide where the trophy ends up.",
	"Both clubs know what is at stake. We have to be the better side today.",
	"Nobody needs extra motivation for a top-of-the-table meeting.",
]

const UNBEATEN_LINES := [
	"The unbeaten run is a credit to the group. We want to add another week.",
	"We are not thinking about records. We are thinking about the next three points.",
	"Consistency is the hardest thing in football. The players keep finding it.",
]

const SEAT_PRESSURE_LINES := [
	"The board expects progress, and results are the only language that counts.",
	"We know the pressure comes with this club. Today is a chance to answer it.",
	"Nobody at this club is hiding from the table. We are here to change it.",
]


const FRIENDLY_LINES := [
	"A good run-out for both squads. We want the habits right before the season.",
	"No points at stake, but the standards are the same. That is why we play it.",
	"These games are for sharpness and for the people who came to watch.",
]

const NEWS_TITLE_TOP := "TITLE RACE"
const NEWS_TITLE_DERBY := "DERBY DAY"
const NEWS_TITLE_BOTTOM := "SURVIVAL WATCH"
const NEWS_TITLE_PLAIN := "MATCHDAY BRIEFING"
const NEWS_TITLE_FRIENDLY := "FRIENDLY"
const NEWS_TITLE_CUP := "CUP CLASH"
const NEWS_TITLE_PRESSURE := "PRESSURE GAME"
const NEWS_TITLE_STREAK := "FORM WATCH"
const NEWS_TITLE_GIANT_KILLING := "GIANT-KILLING"


static func derby(a: String, b: String) -> bool:
	return MatchStorylines.is_derby(a, b)


static func quote(seed: int, team: Dictionary, opponent: Dictionary, ctx: Dictionary) -> Dictionary:
	var manager := JobPersona.name_for_club(str(team.get("id", ""))).to_upper()
	var wins := str(ctx.get("form", "")).count("W")
	var line := ""
	if bool(ctx.get("friendly", false)):
		line = _pick(FRIENDLY_LINES, seed, 17)
	elif bool(ctx.get("knockout", false)):
		line = _pick(KNOCKOUT_LINES, seed, 19)
	elif bool(ctx.get("derby", false)):
		line = _pick(DERBY_LINES, seed, 3)
	elif bool(ctx.get("title_race", false)):
		line = _pick(TITLE_LINES, seed, 23)
	elif bool(ctx.get("pressure", false)):
		line = _pick(SEAT_PRESSURE_LINES, seed, 29)
	elif wins >= 3:
		line = _pick(FORM_GOOD_LINES, seed, 5).replace("{wins}", str(wins))
	elif int(ctx.get("unbeaten", 0)) >= 5:
		line = _pick(UNBEATEN_LINES, seed, 31)
	elif wins <= 1:
		line = _pick(FORM_POOR_LINES, seed, 7)
	elif int(ctx.get("position", 0)) > 0 and int(ctx.get("position", 0)) >= 12:
		line = _pick(PRESSURE_LINES, seed, 11).replace("{place}", place(int(ctx["position"])))
	else:
		line = _pick(PLAIN_LINES, seed, 13).replace("{opponent}", str(opponent.get("name", "")))
	return {"by": manager, "line": line}


static func news(seed: int, home: Dictionary, away: Dictionary, ctx: Dictionary) -> Dictionary:
	var title := NEWS_TITLE_PLAIN
	var line := ""
	var league := not bool(ctx.get("friendly", false))
	var round := str(ctx.get("round", ""))
	var venue := str(ctx.get("venue", ""))
	if venue == "":
		venue = str(home.get("stadium", ""))
	var derby := bool(ctx.get("derby", false))
	var tag := str(ctx.get("storyline_tag", ""))
	var detail := str(ctx.get("storyline_detail", ""))
	if tag == "":
		if derby:
			tag = "DERBY"
		elif not league:
			tag = "FRIENDLY"
		elif int(ctx.get("home_position", 0)) > 0 and int(ctx.get("home_position", 0)) <= 4 \
				and int(ctx.get("away_position", 0)) > 0 and int(ctx.get("away_position", 0)) <= 4:
			tag = "TITLE RACE"
		elif int(ctx.get("home_position", 0)) >= 16 or int(ctx.get("away_position", 0)) >= 16:
			tag = "RELEGATION"
	if tag == "DERBY" and league:
		title = NEWS_TITLE_DERBY
		line = "%s host %s at %s. Bragging rights, and three points that matter more than usual." % [
			str(home.get("name", "")), str(away.get("name", "")), venue]
	elif tag == "DERBY":
		title = NEWS_TITLE_DERBY
		line = "%s host %s at %s. Bragging rights are the whole prize in a friendly." % [
			str(home.get("name", "")), str(away.get("name", "")), venue]
	elif tag == "GIANT-KILLING":
		title = NEWS_TITLE_GIANT_KILLING
		var gk_raw: Variant = ctx.get("giant_killing", {})
		var gk: Dictionary = gk_raw if gk_raw is Dictionary else {}
		line = MatchStoryCopy.briefing_giant_killing(gk, venue, round, detail)
	elif tag == "KNOCKOUT":
		title = NEWS_TITLE_CUP
		line = "%s welcome %s to %s" % [
			str(home.get("name", "")), str(away.get("name", "")), venue]
		if round != "":
			line += " for the %s" % round
		line += "."
		if detail != "":
			line += " " + detail
	elif tag == "HOT SEAT" or tag == "STREAK":
		title = NEWS_TITLE_PRESSURE if tag == "HOT SEAT" else NEWS_TITLE_STREAK
		line = detail
		if line == "":
			line = "%s welcome %s to %s for matchday %d in the %s." % [
				str(home.get("name", "")), str(away.get("name", "")), venue,
				int(ctx.get("matchday", 1)),
				str(ctx.get("competition", "")) if str(ctx.get("competition", "")) != "" else "league"]
	elif league and round != "":
		line = "%s welcome %s to %s for the %s." % [
			str(home.get("name", "")), str(away.get("name", "")), venue, round]
	elif tag == "TITLE RACE" or tag == "TOP-4 CLASH":
		title = NEWS_TITLE_TOP
		line = "%s (%s) meet %s (%s) at %s — a top-four six-pointer on matchday %d." % [
			str(home.get("name", "")), place(int(ctx["home_position"])), str(away.get("name", "")),
			place(int(ctx["away_position"])), venue, int(ctx.get("matchday", 1))]
	elif tag == "RELEGATION":
		title = NEWS_TITLE_BOTTOM
		line = "Both sides need the points at %s. %s sit %s, %s %s." % [
			venue, str(home.get("name", "")), place(int(ctx.get("home_position", 0))),
			str(away.get("name", "")), place(int(ctx.get("away_position", 0)))]
	elif league:
		line = "%s welcome %s to %s for matchday %d in the %s." % [
			str(home.get("name", "")), str(away.get("name", "")), venue,
			int(ctx.get("matchday", 1)),
			str(ctx.get("competition", "")) if str(ctx.get("competition", "")) != "" else "league"]
	else:
		title = NEWS_TITLE_FRIENDLY
		line = "%s welcome %s to %s for a friendly: no table, no points, just the game." % [
			str(home.get("name", "")), str(away.get("name", "")), venue]
	return {"title": title, "line": line}


static func place(n: int) -> String:
	if n <= 0:
		return ""
	var suffix := "th"
	var last_two := n % 100
	if last_two < 11 or last_two > 13:
		match n % 10:
			1:
				suffix = "st"
			2:
				suffix = "nd"
			3:
				suffix = "rd"
	return "%d%s" % [n, suffix]

static func _pick(lines: Array, seed: int, salt: int) -> String:
	var index := absi(seed + salt * 7919) % lines.size()
	return str(lines[index])
