class_name NewsCopyMatch
extends RefCounted


const RESULT_KINDS := ["match_result", "upset"]
const SPECIAL_KINDS := ["title_swing", "relegation_swing", "cup_final", "continental_round"]
const DRAW_KINDS := ["cup_draw"]

const GENERIC := [
	"The competition update has been recorded with the latest confirmed details from the fixture or draw.",
	"The saved competition record keeps the score, stage and key facts together for later review.",
	"Clubs and supporters will now look ahead to the next fixtures and the developing competition picture.",
]

const FAMILIES := {
	"result": {
		"heads": [
			"{home} AND {away} PLAY OUT {score} CLASH",
			"{home} TAKE {score} RESULT AGAINST {away}",
			"{away} AND {home} SERVE UP {score} CONTEST",
			"{comp} MATCH ENDS IN {score} RESULT",
			"{home} HOST {away} IN {comp} CLASH",
		],
		"decks": [
			"{home} and {away} produced a {score} result in a match that reshaped the latest round.",
			"{home} took on {away} in {comp}, with the match ending {score}.",
			"A {score} scoreline between {home} and {away} kept the crowd on edge from start to finish.",
			"{away} left with a {score} scoreline as {home} claimed the result.",
			"The match between {home} and {away} ended {score} in the latest round.",
		],
		"paras": [
			[
				"{home} and {away} met in {comp} and played out a {score} result that will be remembered for its intensity.",
				"The fixture between {home} and {away} finished {score}, with the final whistle settling a tight contest.",
				"{home} hosted {away} in {comp}, and the match ended with a {score} scoreline.",
			],
			[
				"The scoring was shared through the match, with the goals recorded as {scorers}.",
				"Both sides traded chances throughout, and the match record shows the goals coming from {scorers}.",
				"{home} and {away} pushed each other across the full contest, with the scoreboard reading {score} at the end.",
			],
			[
				"The result adds another chapter to the season's story and will be reflected in the next table update.",
				"Both clubs will take lessons from the {score} result into their next fixture.",
				"The outcome keeps the competition picture moving as clubs chase their season goals.",
			],
		],
		"shorts": [
			["The match produced a result that will be recorded in the competition file."],
			["The scoreline was entered into the competition record after the final whistle."],
			["Both clubs now turn their attention to the next fixture."],
		],
	},
	"special": {
		"heads": [
			"{home} AND {away} SERVE UP {score} THRILLER",
			"{home} TAKE {score} RESULT IN {comp}",
			"{comp} DELIVERS HEADLINE MOMENT",
			"{comp} {stage} ENDS IN {score} RESULT",
			"{home} AND {away} MEET IN {comp} {stage}",
			"{comp} RACE MOVES AFTER LATEST RESULT",
		],
		"decks": [
			"{comp} produced a decisive moment as {home} and {away} met in the latest round.",
			"The latest result in {comp} between {home} and {away} ended {score} and changed the picture.",
			"A {score} result in {comp} has reshaped the competition's latest chapter.",
			"The competition picture in {comp} moved again after the latest confirmed result.",
			"{home} and {away} met in {comp}, with the match ending {score}.",
		],
		"paras": [
			[
				"{comp} delivered a headline moment as {home} and {away} met with the result finishing {score}.",
				"{home} and {away} played out a {score} contest in {comp}, and the outcome will echo through the competition.",
				"The competition record has been updated after the latest result in {comp} between {home} and {away}.",
			],
			[
				"The match was settled by the goals recorded as {scorers}.",
				"The competition record shows the score at {score}, with the goals credited to {scorers}.",
				"The official record now holds the latest confirmed result for {comp}.",
			],
			[
				"The result moves the competition's story forward and sets up the next round of fixtures.",
				"Clubs across {comp} will now turn their attention to what the latest result means for the race.",
				"The next round will show whether this moment becomes a turning point in {comp}.",
			],
		],
		"shorts": [
			["A fresh competition result has been added to the official record."],
			["The latest confirmed score is now part of the competition file."],
			["Clubs will now prepare for the next round of competition fixtures."],
		],
	},
	"draw": {
		"heads": [
			"{comp} DRAW SETS UP NEXT ROUND",
			"{comp} DRAW CONFIRMED FOR {stage}",
			"{comp} DRAW REVEALS FRESH TIES",
			"{comp} DRAW OPENS NEXT ROUND OF TIES",
			"{comp} {stage} DRAW SETS UP CLASHES",
		],
		"decks": [
			"The draw for {comp} has been confirmed, setting up the next set of ties.",
			"The latest draw in {comp} has been made with {stage} now set for the next round.",
			"The {comp} draw has been made, with the next round of ties now confirmed.",
			"The competition picture in {comp} moved again after the latest confirmed draw.",
			"{comp} have confirmed the draw for the next round of the competition.",
		],
		"paras": [
			[
				"The latest draw in {comp} has been made, with {stage} now set for the next round of ties.",
				"The draw for {comp} has been confirmed, setting up the next set of ties.",
				"The competition record has been updated after the latest draw in {comp}.",
			],
			[
				"The draw was conducted for {stage}, and the fixtures are now set for the next round.",
				"The official record now holds the latest confirmed draw for {comp}.",
				"The draw details for {comp} are now held in the competition file.",
			],
			[
				"Clubs across {comp} will now turn their attention to what the draw means for the race.",
				"The next round will show which ties become the turning points in {comp}.",
				"Supporters can now look ahead to the ties set by the draw.",
			],
		],
		"shorts": [
			["A fresh cup draw has been added to the official record."],
			["The latest confirmed draw detail is now part of the competition file."],
			["Clubs will now prepare for the next round of competition fixtures."],
		],
	},
}


static func family_of(kind: String) -> String:
	if DRAW_KINDS.has(kind):
		return "draw"
	if SPECIAL_KINDS.has(kind):
		return "special"
	return "result"


static func slots(facts: Dictionary) -> Dictionary:
	var has_fixture := NewsCopyText.clean(facts.get("fixture_id", "")) != ""
	var ph := int(facts.get("pens_home", -1))
	var pa := int(facts.get("pens_away", -1))
	var comp := NewsCopyText.clean(facts.get("competition_name", ""))
	if comp == "":
		comp = NewsCopyText.clean(facts.get("competition_short", ""))
	return {
		"home": NewsCopyText.clean(facts.get("home_club_name", "")),
		"away": NewsCopyText.clean(facts.get("away_club_name", "")),
		"score": NewsCopyText.score_text(facts) if has_fixture else "",
		"scorers": NewsCopyText.scorers_text(facts) if has_fixture else "",
		"pens": ("%d–%d" % [ph, pa]) if has_fixture and ph >= 0 and pa >= 0 else "",
		"comp": comp,
		"stage": NewsCopyText.clean(facts.get("stage_name", "")),
	}


static func _role1_variants(facts: Dictionary, base: Array) -> Array:
	var ph := int(facts.get("pens_home", -1))
	var pa := int(facts.get("pens_away", -1))
	var shootout := ph >= 0 and pa >= 0
	if bool(facts.get("summary_only", false)):
		var fast: Array = [
			"The match was settled by fast simulation, with only the final score recorded as {score}.",
			"Fast simulation settled the fixture, and the competition record holds the final score of {score}.",
		]
		if shootout:
			fast.append("The tie was settled on penalties in fast simulation, with the shootout finishing {pens}.")
		return fast
	if shootout:
		return [
			"The tie went beyond normal time, with penalties finishing {pens} after the match ended {score}.",
			"The match ended {score} before {pens} in the shootout decided the tie.",
		]
	if int(facts.get("extra_time", 0)) != 0:
		return [
			"The contest needed extra time before ending {score}.",
			"After an added period of extra time, the fixture finished {score}.",
		]
	return base


static func compose(rng: RandomNumberGenerator, article: Dictionary, facts: Dictionary) -> Dictionary:
	var kind := NewsCopyText.clean(article.get("kind", "")).to_lower()
	var family := family_of(kind)
	var table: Dictionary = FAMILIES[family]
	var data := slots(facts)
	var headline := NewsCopyText.choose_headline(rng, table["heads"], data)
	var deck := NewsCopyText.choose_deck(rng, table["decks"], data)
	var paras: Array = table["paras"]
	var shorts: Array = table["shorts"]
	var role1: Array = paras[1]
	if family != "draw":
		role1 = _role1_variants(facts, paras[1])
	var body: Array = []
	body.append(NewsCopyText.paragraph(rng, paras[0], shorts[0], GENERIC[0], data))
	body.append(NewsCopyText.paragraph(rng, role1, shorts[1], GENERIC[1], data))
	body.append(NewsCopyText.paragraph(rng, paras[2], shorts[2], GENERIC[2], data))
	return {"headline": headline, "deck": deck, "body": body}
