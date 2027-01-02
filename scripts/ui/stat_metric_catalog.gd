class_name StatMetricCatalog
extends RefCounted


const FAMILY_LABELS := {
	"coefficients": "COEFFICIENTS", "finances": "FINANCES", "profile": "PROFILE",
	"season": "SEASON", "overall": "OVERALL", "attributes": "ATTRIBUTES",
	"value": "VALUE", "form": "FORM", "career": "CAREER",
}

const SCOPE_LABELS := {
	"league": "LEAGUE", "country": "COUNTRY", "continent": "CONTINENT",
	"world": "WORLD", "position_league": "POSITION IN LEAGUE",
}

const POSITION_GROUPS := ["", "GK", "CB", "FB", "PIVOT", "WING", "CAM", "ST"]

const COPY := {
	"club.cash": ["Money the club has in the bank right now.",
		"It pays wages, transfer fees and running costs; below zero the club is in arrears.",
		"money", "money"],
	"club.wage_bill": ["The total weekly wages of every active player contract, shown for a whole season.",
		"It affects how much of the wage budget is already committed.",
		"money", "money"],
	"club.wage_budget": ["The money the club has set aside for wages over a season.",
		"It sets the ceiling for new contracts and renewals.", "money", "money"],
	"club.ffp_headroom": ["How much room the club has before it breaks the financial fair-play loss limit over the measured seasons.",
		"It decides whether the club is compliant, embargoed or facing a points deduction.",
		"money", "money"],
	"club.reputation": ["How well the club is regarded in the world.",
		"It drives youth intake quality and how many young players start at the club.",
		"count", "int"],
	"club.capacity": ["How many spectators the club's stadium can hold.",
		"It drives matchday gate income and the club's revenue base.",
		"count", "int"],
	"club.uefa_five_year": ["The club's UEFA coefficient total over the last five completed European seasons.",
		"It sets UEFA seeding, pot placement and competition access.",
		"coefficient", "decimal2"],
	"club.uefa_seeding": ["The coefficient UEFA actually seeds the club with: the higher of its five-season total and 20% of its association's five-season total.",
		"It orders the pots and the draw seeding.", "coefficient", "decimal2"],
	"club.uefa_association": ["The five-season UEFA coefficient of the club's national association.",
		"It raises every club in that country through the association floor and helps set that country's UEFA places.",
		"coefficient", "decimal2"],
	"club.conmebol_rank": ["The club's place in the frozen 2026 CONMEBOL club ranking.",
		"It sets Libertadores and Sudamericana group-draw pots and qualifying seeding.",
		"rank", "rank"],
	"club.afc_rank": ["The club's place in the AFC club order used for Asian competition seeding.",
		"It sets AFC preliminary and group-stage seeding.", "rank", "rank"],
	"club.academy_facilities": ["Training ground quality.",
		"Together with coaching it lifts youth starting ratings and potential, speeds up player growth, and slows decline.",
		"grade", "grade"],
	"club.academy_coaching": ["Coaching staff quality. Counts equally with Facilities; the two grades are added together.",
		"Together with facilities it lifts youth starting ratings and potential, speeds up player growth, and slows decline.", "grade", "grade"],
	"club.academy_mentoring": ["How much a senior mentor speeds up a developing teammate. Only helps players who have a mentor.",
		"It speeds growth for developing players who have a mentor.", "grade", "grade"],
	"club.style_possession": ["How much the side tries to keep the ball.",
		"It shapes the team's tactical profile in simulated matches.", "axis", "axis"],
	"club.style_tempo": ["How quickly the side moves the ball up the pitch.",
		"It shapes the team's tactical profile in simulated matches.", "axis", "axis"],
	"club.style_press": ["How high and aggressively the side presses for the ball.",
		"It shapes the team's tactical profile in simulated matches.", "axis", "axis"],
	"club.style_line": ["How high the side holds its defensive line.",
		"It shapes the team's tactical profile in simulated matches.", "axis", "axis"],
	"club.style_width": ["How wide the side stretches its play.",
		"It shapes the team's tactical profile in simulated matches.", "axis", "axis"],
	"club.style_directness": ["How directly the side plays the ball forward.",
		"It shapes the team's tactical profile in simulated matches.", "axis", "axis"],
	"club.style_crossing": ["How often the side crosses the ball from wide areas.",
		"It shapes the team's tactical profile in simulated matches.", "axis", "axis"],
	"club.style_aggression": ["How combative the side is in tackles and duels.",
		"It shapes the team's tactical profile in simulated matches.", "axis", "axis"],
	"club.season_position": ["The club's place in the league table.",
		"It decides the title, promotion, relegation and European places.", "count", "int"],
	"club.season_points": ["Points the club has won in the league this season.",
		"They decide the club's place in the league table.", "count", "int"],
	"club.season_played": ["League matches the club has played this season.",
		"It shows how far the league season has progressed.", "count", "int"],
	"club.season_won": ["League matches the club has won this season.",
		"It shows the club's league form.", "count", "int"],
	"club.season_drawn": ["League matches the club has drawn this season.",
		"It shows the club's league form.", "count", "int"],
	"club.season_lost": ["League matches the club has lost this season.",
		"It shows the club's league form.", "count", "int"],
	"club.season_gf": ["Goals the club has scored in the league this season.",
		"It sets goal difference and feeds the scorer charts.", "count", "int"],
	"club.season_ga": ["Goals the club has conceded in the league this season.",
		"It sets goal difference and shows defensive form.", "count", "int"],
	"club.season_gd": ["The club's goal difference in the league this season.",
		"It separates clubs level on points in the league table.", "count", "int"],
	"club.transfer_spend": ["The total fees the club has paid for players this season.",
		"It shows how heavily the club has invested in the squad.", "money", "money"],
	"club.transfer_income": ["The total fees the club has received for players this season.",
		"It shows how much the club has raised from sales.", "money", "money"],
	"club.net_spend": ["Transfer spending minus transfer income this season.",
		"It shows whether the club is a net buyer or a net seller.", "money", "money"],
	"club.wage_vs_position": ["The gap between the club's wage bill rank and its league table place.",
		"Positive means the club is above where its wage bill suggests it should be.", "count", "int"],
	"club.clean_sheets": ["League matches this season in which the club conceded no goals.",
		"It shows how solid the defence has been.", "count", "int"],
	"club.win_streak": ["The club's current run of consecutive league wins.",
		"It shows how hot the club's form is right now.", "count", "int"],
	"club.unbeaten_streak": ["The club's current run of league matches without a defeat.",
		"It shows how hard the club has been to beat.", "count", "int"],
	"player.overall": ["The player's current overall rating.",
		"It drives team strength, market value and selection.", "attribute", "int"],
	"player.pac": ["How quickly the player accelerates and runs.",
		"It drives his movement and duels in matches and adds to his market value.",
		"attribute", "int"],
	"player.sho": ["How accurately and powerfully the player shoots.",
		"It drives his scoring chances and adds to his market value.", "attribute", "int"],
	"player.pas": ["How accurately the player plays passes.",
		"It drives chance creation and adds to his market value.", "attribute", "int"],
	"player.dri": ["How well the player beats opponents with the ball.",
		"It drives his movement with the ball and adds to his market value.",
		"attribute", "int"],
	"player.def": ["How well the player tackles, marks and reads danger.",
		"It drives his defensive duels and adds to his market value.",
		"attribute", "int"],
	"player.phy": ["How strong, fast and durable the player is physically.",
		"It drives physical duels and stamina in matches and adds to his market value.",
		"attribute", "int"],
	"player.gk_div": ["How well the goalkeeper dives to make saves.",
		"It drives his shot-stopping and adds to his market value.", "attribute", "int"],
	"player.gk_han": ["How securely the goalkeeper holds and catches the ball.",
		"It drives his shot-stopping and adds to his market value.", "attribute", "int"],
	"player.gk_kic": ["How accurately and far the goalkeeper distributes the ball.",
		"It drives his distribution and adds to his market value.", "attribute", "int"],
	"player.gk_ref": ["How quickly the goalkeeper reacts to shots.",
		"It drives his shot-stopping and adds to his market value.", "attribute", "int"],
	"player.gk_spd": ["How quickly the goalkeeper moves off his line.",
		"It drives his movement and adds to his market value.", "attribute", "int"],
	"player.market_value": ["What the market would pay for the player now.",
		"It drives wages, transfer fees and interest from other clubs.", "money", "money"],
	"player.wage": ["What the club pays him each week.",
		"It counts against the wage budget and the club's annual wage bill.", "money", "money"],
	"player.wage_ask": ["The weekly wage he would ask for on a new deal.",
		"It is the starting point for contract and transfer negotiations.", "money", "money"],
	"player.form": ["His recent match rating average over the last matches.",
		"It shows how he is playing now and feeds into his market value.", "rating", "decimal1"],
	"player.season_apps": ["Matches the player has appeared in this season.",
		"It shows his playing time and feeds his market value.", "count", "int"],
	"player.season_starts": ["Matches the player has started this season.",
		"It shows his playing time and feeds his market value.", "count", "int"],
	"player.season_minutes": ["Minutes the player has played this season.",
		"It shows his playing time and feeds his market value.", "count", "int"],
	"player.season_goals": ["Goals scored in the open season.",
		"It feeds the league scorer charts and his market value.", "count", "int"],
	"player.season_assists": ["Assists the player has made in the open season.",
		"It feeds the league assist charts and his market value.", "count", "int"],
	"player.season_cards": ["Yellow and red cards the player has received this season.",
		"It shows his discipline record and affects suspensions.", "count", "int"],
	"player.career_apps": ["Matches the player has appeared in across his recorded career.",
		"It shows his experience and feeds his reputation.", "count", "int"],
	"player.career_goals": ["Goals the player has scored across his recorded career.",
		"It shows his scoring record and feeds his reputation.", "count", "int"],
	"player.career_assists": ["Assists the player has made across his recorded career.",
		"It shows his playmaking record and feeds his reputation.", "count", "int"],
	"player.career_cards": ["Yellow and red cards the player has received across his recorded career.",
		"It shows his discipline record.", "count", "int"],
	"player.season_goal_contributions": ["Goals and assists the player has produced this season.",
		"It shows how many goals his play has directly contributed to.", "count", "int"],
	"player.season_clean_sheets": ["Matches this season in which the goalkeeper conceded nothing.",
		"It shows how often he kept a shutout.", "count", "int"],
	"player.career_goal_contributions": ["Goals and assists the player has produced across his recorded career.",
		"It shows how many goals his play has directly contributed to.", "count", "int"],
	"player.career_clean_sheets": ["Matches across his recorded career in which the goalkeeper conceded nothing.",
		"It shows how often he kept a shutout.", "count", "int"],
	"player.ovr_change": ["How much the player's overall rating has changed this season.",
		"Positive means he has improved since the season began.", "count", "int"],
}

const HUB_LABELS := {
	"club.uefa_five_year": "UEFA CLUB",
	"club.uefa_seeding": "UEFA SEEDING VALUE",
	"club.uefa_association": "UEFA ASSOCIATION",
}

const DETAIL_DRIVES := "It feeds his match performance and market value."


static func entry(metric_id: String) -> Dictionary:
	var meta := StatMetrics.meta(metric_id)
	if meta.is_empty():
		return {}
	var copy: Array = COPY.get(metric_id, [])
	var short := str(meta.get("label", ""))
	if copy.is_empty() and StatMetrics.is_detailed(metric_id):
		var key := metric_id.substr(7)
		var title := AttrView.title(key)
		copy = ["How strong the player is at %s." % title.to_lower(), DETAIL_DRIVES,
			"attribute", "int"]
		short = AttrDefs.short(key)
	if copy.is_empty():
		return {}
	var kind := str(meta.get("kind", ""))
	var family := str(meta.get("family", ""))
	var label := str(meta.get("label", ""))
	var out := meta.duplicate()
	out["meaning"] = str(copy[0])
	out["drives"] = str(copy[1])
	out["unit"] = str(copy[2])
	out["format"] = str(copy[3])
	out["short"] = short
	out["family_label"] = str(FAMILY_LABELS.get(family, family.to_upper()))
	out["hub_tab"] = "clubs" if kind == StatMetrics.CLUB else "players"
	out["hub_family"] = family
	out["hub_label"] = str(HUB_LABELS.get(metric_id, label))
	return out


static func all_for(kind: String) -> Array:
	var ids: Array = []
	if kind == StatMetrics.CLUB:
		ids = StatMetrics.CLUB_METRICS.keys()
	elif kind == StatMetrics.PLAYER:
		ids = StatMetrics.PLAYER_METRICS.keys().duplicate()
		for key in StatMetrics.DETAIL_KEYS:
			ids.append("player.%s" % str(key))
	var out: Array = []
	for metric_id in ids:
		var found := entry(str(metric_id))
		if not found.is_empty():
			out.append(found)
	return out


static func format(metric_id: String, value: Variant) -> String:
	var found := entry(metric_id)
	if found.is_empty():
		return str(value)
	var number := float(value)
	match str(found.get("format", "int")):
		"money":
			return MarketCurrency.format(int(round(number)))
		"decimal2":
			return "%.2f" % number
		"decimal1":
			return "%.1f" % number
		"grade":
			var g := clampi(int(round(number)), AcademyGradeEffects.MIN_GRADE,
				AcademyGradeEffects.MAX_GRADE)
			return "%d / 5 · %s" % [g, AcademyGradeEffects.word(g).to_upper()]
		"percent":
			return "%d%%" % int(round(number))
		"axis":
			return str(roundi(clampf(number, 0.0, 1.0) * 100.0))
		"rank":
			return "#%d" % int(round(number))
	return str(int(round(number)))


static func cue(_metric_id: String, percentile: int) -> String:
	if percentile < 0:
		return "—"
	return "P%d" % percentile


static func for_family(kind: String, family: String) -> Array:
	var out: Array = []
	for raw in all_for(kind):
		var item: Dictionary = raw
		if str(item.get("hub_family", "")) == family:
			out.append(item)
	return out


static func find_entry(entries: Array, metric_id: String) -> Dictionary:
	if metric_id == "":
		return {}
	for raw in entries:
		var item: Dictionary = raw
		if str(item.get("id", "")) == metric_id:
			return item
	return {}


static func default_scope_for(metric_id: String, kind: String) -> String:
	if kind == StatMetrics.PLAYER:
		return StatMetrics.LEAGUE
	var fallback := StatMetrics.default_scope(metric_id)
	if fallback == StatMetrics.CONTINENT or fallback == StatMetrics.LEAGUE:
		return fallback
	return StatMetrics.LEAGUE


static func resolve_scope(scope: String, metric_id: String, kind: String) -> String:
	if scope == StatMetrics.POSITION_LEAGUE:
		return StatMetrics.LEAGUE
	if StatCohortIndex.SCOPES.has(scope):
		return scope
	return default_scope_for(metric_id, kind)


static func resolve_selection(kind: String, family: String, metric: String) -> Dictionary:
	var families: Array = StatMetrics.CLUB_FAMILIES if kind == StatMetrics.CLUB \
		else StatMetrics.PLAYER_FAMILIES
	var chosen := family
	if not families.has(chosen):
		chosen = str(families[0]) if not families.is_empty() else ""
	var entries: Array = for_family(kind, chosen)
	var chosen_metric := metric
	if find_entry(entries, chosen_metric).is_empty():
		chosen_metric = str((entries[0] as Dictionary).get("id", "")) \
			if not entries.is_empty() else ""
	return {"family": chosen, "metric": chosen_metric}


static func first_scope_id(scope: String) -> String:
	if scope == StatMetrics.WORLD:
		return ""
	var index := StatCohortIndex.shared()
	if not index.available():
		return ""
	var ids: Array = index.scope_ids(scope)
	return str(ids[0]) if not ids.is_empty() else ""


static func scope_label(metric_id: String, scope: String, scope_id: String,
		position: String = "") -> String:
	var label := StatCohortIndex.shared().scope_label(metric_id, scope, scope_id, position)
	if label != "":
		return label
	return str(SCOPE_LABELS.get(scope, scope.to_upper()))
