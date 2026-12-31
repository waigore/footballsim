class_name NewsCopyPlayer
extends RefCounted


const ABSENCE_KINDS := ["injury", "suspension"]
const PROMOTION_KINDS := ["youth_promotion"]

const GENERIC := [
	"The player update has been recorded in the club's official files with the confirmed details.",
	"The saved news record keeps the player, club and event together for later review.",
	"The club will now look ahead to its next fixture with the squad picture updated.",
]

const FAMILIES := {
	"absence": {
		"heads": [
			"{player} HIT BY {setback} SETBACK",
			"{player} SIDELINED BY {setback}",
			"{club} HANDED {setback} BLOW FOR {player}",
			"{player} FACES SPELL OUT WITH {setback}",
			"{club} ISSUE UPDATE ON {player}",
		],
		"decks": [
			"{player} will miss time for {club} with {setback} concerns, confirmed in the latest club bulletin.",
			"{club} have confirmed that {player} is set for a spell out due to {setback}.",
			"{player} is leaving {club} short after the club confirmed {setback} trouble.",
			"The latest team update places {player} on the sideline with {setback}.",
		],
		"paras": [
			[
				"{club} have confirmed that {player} is set for a spell out with {setback}, with the news arriving in the latest club update.",
				"{player} is facing time away from the {club} squad after the club recorded {setback}.",
				"The latest team update from {club} centres on {player} and {setback}.",
			],
			[
				"The record shows {grade} concerns and an estimated {days} days out, with a return date of {due}.",
				"The player will serve {matches} matches out and the club's record notes the reason as {reason}.",
				"The club has logged the absence with {days} days and {matches} matches recorded in the file.",
				"The club has logged the absence on the medical and squad file for {player}.",
			],
			[
				"The club will now plan without {player} and will monitor the situation ahead of the next fixture.",
				"{club} will look to cover the gap in the squad while {player} works toward a return.",
				"The outlook will become clearer as {club} provides its next update on the squad.",
			],
		],
		"shorts": [
			["A fresh squad availability update has been added to the club's record."],
			["The club's medical and squad file now carries the latest absence note."],
			["The club will look to cover the absence in its next fixture plans."],
		],
	},
	"mark": {
		"heads": [
			"{player} REACHES {event} MILESTONE",
			"{club} CELEBRATE {event} MILESTONE",
			"{player} MAKES {event} MARK FOR {club}",
			"{club} UPDATE AFTER {event} MILESTONE",
			"{club} RECORD {event} IN LATEST UPDATE",
		],
		"decks": [
			"{player} has reached a new mark at {club} with {event} now recorded.",
			"{club} are celebrating after {event} was added to the club's record.",
			"{player} has earned fresh recognition at {club} for {event}.",
			"The latest milestone update from {club} highlights {event}.",
			"{club} have logged {event} as the latest achievement for the player.",
		],
		"paras": [
			[
				"{club} have marked a fresh milestone after {player} delivered {event}, with the achievement now part of the club's record.",
				"{player} has hit {event} at {club}, adding a bright moment to the season.",
				"The latest milestone at {club} is {event}, recorded in the club's official files.",
				"The latest achievement recorded at {club} is {event}.",
			],
			[
				"The record sets the milestone value at {value} and notes the achievement under {comp}.",
				"The club's record shows {event} as the achievement, with the details now held in the official file.",
				"The achievement covers {event}, and the club's staff will now look to build on the moment.",
			],
			[
				"The player will look to carry the form forward as {club} turns to its next fixtures.",
				"Supporters at {club} will hope the milestone is a sign of more to come.",
				"The club will now return to its schedule with the achievement added to the record.",
			],
		],
		"shorts": [
			["A fresh player achievement has been added to the club's official record."],
			["The club's milestone file now carries the latest achievement entry."],
			["The club will return to its next fixture with the achievement on record."],
		],
	},
	"promotion": {
		"heads": [
			"{club} ACADEMY PROMOTE {player}",
			"{player} PROMOTED BY {club}",
			"{club} HAND {player} YOUTH PROMOTION",
			"{player} TAKES ACADEMY STEP AT {club}",
			"{club} PROMOTE {player} TO FIRST TEAM",
			"{club} CONFIRM YOUTH PROMOTION FOR {player}",
		],
		"decks": [
			"{player} has been promoted by {club}, with the academy graduate now in the first-team picture.",
			"{club} have confirmed the promotion of {player} from the academy.",
			"{player} is moving up at {club} after the club confirmed a youth promotion.",
			"The academy path has opened for {player} with {club} confirming the promotion.",
			"A fresh youth promotion has been confirmed at {club}, with {player} moving up.",
		],
		"paras": [
			[
				"{club} have promoted {player} from the academy, with the move now recorded in the club's official files.",
				"{player} has taken the next step at {club} after the club confirmed a youth promotion.",
				"The latest youth promotion at {club} centres on {player}, now moving up through the club.",
			],
			[
				"The club's record notes {event} for {player}, with the academy graduate now part of the senior setup.",
				"The promotion is recorded under {event}, and the club's staff will now look to build on the moment.",
				"The file logs {event} for {player}, with the club now preparing the next step.",
			],
			[
				"The player will look to carry the step up forward as {club} turns to its next fixtures.",
				"Supporters at {club} will hope the promotion is a sign of more to come.",
				"The club will now return to its schedule with the promotion added to the record.",
			],
		],
		"shorts": [
			["A fresh youth promotion has been added to the club's official record."],
			["The club's academy file now carries the latest promotion entry."],
			["The club will return to its next fixture with the promotion on record."],
		],
	},
}


static func family_of(kind: String) -> String:
	if ABSENCE_KINDS.has(kind):
		return "absence"
	if PROMOTION_KINDS.has(kind):
		return "promotion"
	return "mark"


static func slots(facts: Dictionary, kind: String) -> Dictionary:
	var key := NewsCopyText.clean(kind).to_lower()
	var event := NewsCopyText.clean(facts.get("milestone_label", "")).to_lower()
	if event == "" and key == "youth_promotion":
		event = "youth promotion"
	if event == "":
		event = key.replace("_", " ") if key != "" else "club update"
	var days := int(facts.get("days", 0))
	var matches := int(facts.get("matches", 0))
	var value := int(facts.get("milestone_value", 0))
	return {
		"player": NewsCopyText.clean(facts.get("player_name", "")),
		"club": NewsCopyText.clean(facts.get("club_name", "")),
		"setback": "injury" if key == "injury" else "suspension",
		"event": event,
		"grade": NewsCopyText.clean(facts.get("grade", "")).to_lower(),
		"days": str(days) if days > 0 else "",
		"due": FixtureCalendar.day_label(NewsCopyText.clean(facts.get("due_on", ""))),
		"matches": str(matches) if matches > 0 else "",
		"reason": NewsCopyText.reason_for(facts, key),
		"value": str(value) if value > 0 else "",
		"comp": NewsCopyText.clean(facts.get("competition_name", "")),
	}


static func compose(rng: RandomNumberGenerator, article: Dictionary, facts: Dictionary) -> Dictionary:
	var kind := NewsCopyText.clean(article.get("kind", "")).to_lower()
	var table: Dictionary = FAMILIES[family_of(kind)]
	var data := slots(facts, kind)
	var headline := NewsCopyText.choose_headline(rng, table["heads"], data)
	var deck := NewsCopyText.choose_deck(rng, table["decks"], data)
	var body: Array = []
	var paras: Array = table["paras"]
	var shorts: Array = table["shorts"]
	for role in range(3):
		body.append(NewsCopyText.paragraph(rng, paras[role], shorts[role], GENERIC[role], data))
	return {"headline": headline, "deck": deck, "body": body}
