class_name MarketSandbox
extends RefCounted

## The registry every market verb hangs on: one verb, one module allowlist.
## The CLI and the test fixture both call `run`, so neither owns a rule.
## `loaded_modules` reads the module class names a verb's source names; a verb
## that quietly reaches for the deal engine fails its own allowlist gate.

const MODULES := [
	"LeagueClock", "LeaguePrizeSettle", "LeagueRules", "LeagueSave", "LeagueSeason",
	"LeagueSeasonSim",
	"FixtureCalendar", "PLDatabase", "LineupSelection", "PLRepository", "TeamData",
	"MarketAi", "MarketAmortisation", "MarketAttribution", "MarketCompleteness",
	"MarketContractReview",
	"MarketClauses", "MarketContracts", "MarketCurrency", "MarketConstraints", "MarketDealCommit",
	"MarketDealCopy",
	"MarketDealRecords", "MarketDealRules", "MarketDeals", "MarketEligibility",
	"MarketFFP", "MarketFFPCommit", "MarketFFPMeasure", "MarketFFPSanctions",
	"MarketFinance", "MarketFinanceFlows", "MarketLists",
	"MarketLoanObligations", "MarketLoanRecords", "MarketLoanRegister", "MarketLoanRules",
	"MarketLoans", "MarketNeeds", "MarketNews", "MarketPlants", "MarketPrize", "MarketPurse",
	"MarketRegistration", "MarketRepair", "MarketRepairFloors", "MarketRepairMarks",
	"MarketRepairRelease",
	"MarketRegistrationBoot", "MarketRegistrationGate", "MarketRules", "MarketSeed",
	"MarketShortlist", "MarketTick", "MarketValuation", "MarketWages", "MarketWarMatrix",
	"MarketWarRecords", "MarketWars", "MarketWindows", "PreMatchCopy",
	"SquadList", "SquadListBootstrap", "SquadListEligibility",
	"SeasonAgeing", "SeasonArchive", "SeasonRollover", "SeasonSettle", "YouthIntake",
]

const VERBS := {
	"ai": "res://tools/market_sim/ai.gd",
	"amort": "res://tools/market_sim/amort.gd",
	"clauses": "res://tools/market_sim/clauses.gd",
	"clearance": "res://tools/market_sim/clearance.gd",
	"constraints": "res://tools/market_sim/constraints.gd",
	"contracts": "res://tools/market_sim/contracts.gd",
	"deal": "res://tools/market_sim/deal.gd",
	"ffp": "res://tools/market_sim/ffp.gd",
	"fuzz": "res://tools/market_sim/fuzz.gd",
	"ledger": "res://tools/market_sim/ledger.gd",
	"loan": "res://tools/market_sim/loan.gd",
	"move": "res://tools/market_sim/move.gd",
	"news": "res://tools/market_sim/news.gd",
	"prize": "res://tools/market_sim/prize.gd",
	"register": "res://tools/market_sim/register.gd",
	"season": "res://tools/market_sim/season.gd",
	"ui-fixture": "res://tools/market_sim/ui_fixture.gd",
	"war": "res://tools/market_sim/war.gd",
	"windows": "res://tools/market_sim/windows.gd",
	"youth": "res://tools/market_sim/youth.gd",
}

const ALLOWLISTS := {
	"ai": ["FixtureCalendar", "LeagueSave", "LeagueSeason", "MarketCurrency",
		"MarketDealRecords", "MarketValuation", "PLDatabase", "PLRepository"],
	"amort": ["LeagueSave", "LeagueSeason", "MarketAmortisation", "MarketCurrency",
		"MarketFinance", "PLDatabase"],
	"clauses": ["FixtureCalendar", "LeagueSave", "LeagueSeason", "MarketAttribution",
		"MarketDealRecords", "PLDatabase"],
	"clearance": ["LeagueSave", "LeagueSeason", "MarketDealRecords", "MarketDeals", "PLDatabase"],
	"constraints": ["LeagueSave", "LeagueSeason", "MarketConstraints", "MarketCurrency",
		"MarketDealRecords", "MarketDeals", "MarketFinanceFlows", "MarketPlants", "PLDatabase"],
	"contracts": ["FixtureCalendar", "LeagueClock", "LeagueSave", "LeagueSeason",
		"MarketContracts", "PLDatabase"],
	"deal": ["LeagueSave", "LeagueSeason", "MarketCurrency", "MarketDealRecords",
		"MarketDealRules", "MarketDeals", "PLDatabase"],
	"ffp": ["FixtureCalendar", "LeagueSave", "LeagueSeason", "MarketCurrency",
		"MarketFFPCommit", "MarketFFPMeasure", "MarketFFPSanctions", "MarketFinance",
		"MarketRegistrationGate", "PLDatabase"],
	"fuzz": ["FixtureCalendar", "LeaguePrizeSettle", "LeagueSave", "LeagueSeason",
		"MarketAi", "MarketClauses", "MarketConstraints", "MarketDealRecords", "MarketDeals",
		"MarketDealRules", "MarketEligibility", "MarketFinance", "MarketFinanceFlows",
		"MarketLoanObligations", "MarketLoanRecords", "MarketLoans", "MarketNeeds",
		"MarketPlants", "MarketRegistrationGate", "MarketRules", "MarketTick", "MarketWars",
		"MarketWindows", "PLDatabase"],
	"ledger": ["FixtureCalendar", "LeagueSave", "LeagueSeason",
		"MarketAmortisation", "MarketCurrency", "MarketFinance", "MarketFinanceFlows",
		"PLDatabase"],
	"loan": ["LeagueSave", "LeagueSeason", "MarketDealRecords", "MarketLoanRecords",
		"MarketLoans", "PLDatabase"],
	"move": ["LeagueSave", "LeagueSeason", "MarketDealRecords", "MarketDeals",
		"LineupSelection", "PLDatabase", "TeamData"],
	"news": ["LeagueSave", "LeagueSeason", "MarketDealRecords", "MarketDeals", "MarketNews",
		"PLDatabase"],
	"prize": ["LeaguePrizeSettle", "LeagueSave", "LeagueSeason", "MarketCurrency",
		"MarketFinanceFlows", "MarketPrize", "PLDatabase", "PLRepository"],
	"register": ["LeagueSave", "LeagueSeason", "MarketDealRules", "MarketEligibility",
		"MarketRegistration", "MarketRegistrationGate", "PLDatabase"],
	"season": ["LeagueSeason", "PLDatabase", "SeasonArchive", "SeasonRollover", "SeasonSettle"],
	"ui-fixture": ["LeagueSave", "LeagueSeason", "MarketDealRecords", "MarketDeals",
		"MarketNews", "PLDatabase"],
	"war": ["LeagueSave", "LeagueSeason", "MarketAttribution", "MarketDealRecords",
		"MarketDeals", "MarketNeeds", "MarketValuation", "MarketWarMatrix", "MarketWars",
		"PLDatabase", "PLRepository", "PreMatchCopy"],
	"windows": ["FixtureCalendar", "MarketWindows"],
	"youth": ["FixtureCalendar", "LeagueSave", "LeagueSeason", "PLDatabase", "SeasonAgeing",
		"YouthIntake"],
}

const SCRATCH := "user://market_sim_cli"

const FAILURE_INJECTS := [
	"window_closed", "list", "list_full", "homegrown_min", "permit", "ffp", "clearance",
	"registration", "fault", "pre_signed", "window", "deduction", "embargo", "non_eu_cap",
]

static var quiet := false
static var _prepared := false
static var _world_bytes: Dictionary = {}
static var _world_n := 0


static func set_quiet(value: bool) -> void:
	quiet = value


static func open_cached(label: String, seed_value: int, competitions: Array = ["PL"],
		cups: bool = false, associations: Array = [], uefa: bool = false,
		fund_wages: bool = false) -> LeagueSeason:
	var comps := PackedStringArray()
	for cid in competitions:
		comps.append(str(cid))
	var assocs := PackedStringArray()
	for code in associations:
		assocs.append(str(code))
	var key := "%d|%s|%s|%s|%s|%s" % [
		seed_value, ",".join(comps), "1" if cups else "0", ",".join(assocs),
		"1" if uefa else "0", "1" if fund_wages else "0"]
	var stem := "market_open_%d_%s_%s_%s_%s_%s" % [
		seed_value, "-".join(comps), "cups" if cups else "nocups",
		"-".join(assocs) if not assocs.is_empty() else "none",
		"uefa" if uefa else "nouefa", "funded" if fund_wages else "unfunded"]
	if not _world_bytes.has(key):
		var cached := TestSharedCache.cached(stem)
		if cached.is_empty():
			var built := LeagueSeason.create("_cache_%s" % label.replace(" ", "_"), "generated",
				"", seed_value, competitions, cups, associations, uefa)
			if built == null:
				return null
			if fund_wages:
				fund_wage_room()
			built.save.ensure_open()
			PLDatabase.close()
			cached = FileAccess.get_file_as_bytes(built.save.path)
			TestSharedCache.keep(stem, cached)
			built.close()
			LeagueSeason.active = null
			PLDatabase.close()
		_world_bytes[key] = cached
	var bytes: PackedByteArray = _world_bytes[key]
	if bytes.is_empty():
		return null
	_world_n += 1
	var slug := "%s_%d" % [label.replace(" ", "_").to_lower(), _world_n]
	DirAccess.make_dir_recursive_absolute(LeagueSave.dir)
	var dest := LeagueSave.dir.path_join(slug + LeagueSave.EXT)
	var out := FileAccess.open(dest, FileAccess.WRITE)
	if out == null:
		return null
	out.store_buffer(bytes)
	out.close()
	LeagueSeason.active = null
	PLDatabase.close()
	return LeagueSeason.open(slug)


static func begin(options: Dictionary) -> void:
	LeagueSave.dir = SCRATCH + "/saves"
	PLDatabase.cache_dir = SCRATCH + "/cache"
	_prepared = true
	PLRepository.shared().invalidate()
	if not _keep(options):
		_wipe(SCRATCH)


static func clean(options: Dictionary) -> void:
	if _keep(options) or not _prepared:
		return
	_wipe(SCRATCH)
	_prepared = false
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


static func _keep(options: Dictionary) -> bool:
	return str(options.get("keep", "")).to_lower() in ["1", "true", "yes"]


static func _wipe(dir: String) -> void:
	for folder in [dir + "/saves", dir + "/cache"]:
		var absolute := ProjectSettings.globalize_path(folder)
		DirAccess.make_dir_recursive_absolute(absolute)
		for name in DirAccess.get_files_at(absolute):
			DirAccess.remove_absolute(absolute.path_join(name))


static func say(message: String) -> void:
	if not quiet:
		print(message)


static func fund_wage_room(multiplier: int = 2) -> int:
	return PLDatabase.execute(
		"UPDATE club_finance SET wage_budget = MAX(wage_budget, ? * (SELECT COALESCE("
		+ "SUM(wage), 0) * 52 FROM player_contract c WHERE c.club_id = club_finance.club_id "
		+ "AND c.status = 'active'));", [multiplier])


static func verbs() -> Array:
	return VERBS.keys()


static func is_failure_inject(inject: String) -> bool:
	return FAILURE_INJECTS.has(inject.to_lower())


static func has_verb(verb: String) -> bool:
	return VERBS.has(verb)


static func path_of(verb: String) -> String:
	return str(VERBS.get(verb, ""))


static func allowlist(verb: String) -> Array:
	return (ALLOWLISTS.get(verb, []) as Array).duplicate()


static func loaded_modules(verb: String) -> Array:
	var path := path_of(verb)
	if path == "":
		return []
	return modules_in(FileAccess.get_file_as_string(path))


static func modules_in(source: String) -> Array:
	var code := _code_only(source)
	var out: Array = []
	for name in MODULES:
		if _names(code, str(name)):
			out.append(str(name))
	return out


static func isolated(verb: String) -> bool:
	var loaded := loaded_modules(verb)
	var allowed := allowlist(verb)
	loaded.sort()
	allowed.sort()
	return loaded == allowed


static func run(verb: String, options: Dictionary = {}) -> Dictionary:
	var path := path_of(verb)
	if path == "":
		return {"ok": false, "reason": "unknown_verb", "verb": verb}
	var script: Script = load(path)
	if script == null:
		return {"ok": false, "reason": "verb_not_loaded", "verb": verb}
	return script.run(options)


static func transcript(verb: String, options: Dictionary = {}) -> String:
	return JSON.stringify(run(verb, options))


static func _code_only(source: String) -> String:
	var out := ""
	var i := 0
	var n := source.length()
	while i < n:
		var ch := source[i]
		if ch == "#":
			while i < n and source[i] != "\n":
				i += 1
			continue
		if ch == '"' or ch == "'":
			var quote := ch
			i += 1
			while i < n:
				if source[i] == "\\":
					i += 2
					continue
				if source[i] == quote:
					i += 1
					break
				i += 1
			out += " "
			continue
		out += ch
		i += 1
	return out


static func _names(code: String, name: String) -> bool:
	var at := 0
	while true:
		var found := code.find(name, at)
		if found < 0:
			return false
		var before := "" if found == 0 else code[found - 1]
		var after_at := found + name.length()
		var after := "" if after_at >= code.length() else code[after_at]
		if not _is_word(before) and not _is_word(after):
			return true
		at = found + 1
	return false


static func _is_word(ch: String) -> bool:
	if ch == "":
		return false
	if ch == "_":
		return true
	if ch >= "a" and ch <= "z":
		return true
	if ch >= "A" and ch <= "Z":
		return true
	return ch >= "0" and ch <= "9"
