class_name NewsCopyManager
extends RefCounted


const CHANGE_KINDS := ["sack", "appoint", "poach", "resign", "mutual", "retire",
	"expire", "review", "block", "unblock", "promote"]

const GENERIC := [
	"The managerial update has been recorded in the club's official files with the confirmed details.",
	"The saved job news record keeps the manager, club and reason together for later review.",
	"The club will now look ahead to its next fixtures with the managerial picture updated.",
]

const FAMILIES := {
	"change": {
		"heads": [
			"{club} AND {manager} IN MANAGERIAL UPDATE",
			"{manager} AT CENTRE OF {club} CHANGE",
			"{club} CONFIRM MANAGERIAL MOVE",
			"{manager} NEWS ROCKS {club}",
			"{club} MAKE MANAGERIAL DECISION",
		],
		"decks": [
			"{club} have confirmed a managerial change involving {manager}.",
			"{manager} is at the centre of a fresh update at {club}.",
			"The latest managerial news from {club} centres on {manager}.",
			"A new chapter begins at {club} after a managerial update involving {manager}.",
		],
		"paras": [
			[
				"{club} have recorded a managerial change involving {manager}, with the latest move now confirmed.",
				"{manager} is the focus of the latest managerial decision at {club}.",
				"A fresh managerial update has arrived from {club} concerning {manager}.",
			],
			[
				"The club's records show the move carries a plain reason of {reason}, with the previous club listed as {from}.",
				"{manager} arrives with a background at {from}, and the recorded reason is {reason}.",
				"The update links {manager} with {club} and records the reason as {reason}.",
				"The club's file records {manager} in the latest managerial entry for {club}.",
			],
			[
				"The change sets a new direction at {club}, and the next fixtures will show how the squad responds.",
				"Supporters will watch the next team selection closely as {club} adjusts to the change.",
				"The club will now look to settle its coaching plans around {manager}.",
				"The club will now return to its schedule with the managerial file updated.",
			],
		],
		"shorts": [
			["A fresh managerial update has been added to the club's record."],
			["The club's job news file now carries the latest decision."],
			["The club will return to its next fixture with the managerial picture updated."],
		],
	},
	"award": {
		"heads": [
			"{manager} WINS {trophy}",
			"{club} CELEBRATE AS {manager} TAKES {trophy}",
			"{manager} LANDS {trophy} WITH {club}",
			"{club} HAIL {manager} AFTER {trophy} WIN",
			"{manager} ADDS {trophy} TO THE TROPHY CABINET",
		],
		"decks": [
			"{manager} has been awarded {trophy} after a standout run with {club}.",
			"{club} are celebrating after {manager} claimed {trophy}.",
			"{manager} has added {trophy} to the honours list at {club}.",
			"The latest recognition goes to {manager} of {club} for {trophy}.",
		],
		"paras": [
			[
				"{manager} has won {trophy} with {club}, marking a notable achievement in the season.",
				"{club} are celebrating a major award after {manager} collected {trophy}.",
				"A trophy has landed at {club}, where {manager} has been recognised with {trophy}.",
			],
			[
				"The award recognises the manager's work at {club} and adds a bright moment to the season's record.",
				"{trophy} caps a strong spell in charge at {club}, with the club's supporters now enjoying the recognition.",
				"The honour arrived after a run of results that put {manager} among the season's standout managers.",
			],
			[
				"The club will now look to build on the award as it turns to its next fixtures.",
				"Attention at {club} returns to the league and cup schedule with the trophy now on the honours list.",
				"The award adds to the club's story and raises expectations for the matches ahead.",
			],
		],
		"shorts": [
			["A major managerial award has been recorded in the club's honours file."],
			["The recognition adds a fresh honour to the club's season record."],
			["The club will now look ahead to its next fixtures after the award."],
		],
	},
}


static func family_of(kind: String) -> String:
	if kind == "trophy":
		return "award"
	return "change"


static func trophy_text(facts: Dictionary) -> String:
	var raw := NewsCopyText.clean(facts.get("detail_text", ""))
	if raw == "":
		raw = NewsCopyText.clean(facts.get("detail", ""))
	if raw != "" and raw.find("_") >= 0:
		raw = NewsCopyText.reason(raw)
	if raw == "":
		return "a major award"
	return raw


static func slots(facts: Dictionary, kind: String) -> Dictionary:
	var club := NewsCopyText.clean(facts.get("club_name", ""))
	if club == "":
		club = NewsCopyText.clean(facts.get("other_club_name", ""))
	return {
		"manager": NewsCopyText.clean(facts.get("manager_name", "")),
		"club": club,
		"from": NewsCopyText.clean(facts.get("from_club_name", "")),
		"reason": NewsCopyText.reason_for(facts, kind),
		"trophy": trophy_text(facts),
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
