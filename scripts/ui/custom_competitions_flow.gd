class_name CustomCompetitionsFlow
extends CustomClubsFlow

const ACTION_AUTHORITY_OVERRIDE := {
	"back": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"bad:": {"category": "god", "scope": "world", "sim_entry": ["CustomCompetitionStore.delete_file"], "god_coupled": false},
	"banner:dismiss": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"cancel": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"confirm:club": {"category": "god", "scope": "world", "sim_entry": ["CustomCompetitionStore.delete"], "god_coupled": false},
	"confirm:file": {"category": "god", "scope": "world", "sim_entry": ["CustomCompetitionStore.delete_file"], "god_coupled": false},
	"del:": {"category": "god", "scope": "world", "sim_entry": ["CustomCompetitionStore.delete"], "god_coupled": false},
	"dup:": {"category": "god", "scope": "world", "sim_entry": ["CustomCompetitionStore.duplicate_competition"], "god_coupled": false},
	"edit:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"new": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
}


const COMPETITION_ACTION := "custom_competition"
const EDIT_ACTIONS := ["edit", "dup", "del"]
const BARE_ACTIONS := ["dup", "del"]

var editor: Object = null


func _init(host: Control) -> void:
	super(host)
	view = host.get("comps")
	screen_id = AppShell.SCREEN_COMPETITIONS
	confirm_tag = COMPETITION_ACTION
	surface = "shell:competitions"
	noun = "competition"


static func cards(listing: Dictionary) -> Array:
	var ctx := CustomCompetitionSchema.context({"custom_clubs": {}})
	var library := {}
	for entry in listing.get("competitions", []):
		var row: Dictionary = entry
		library[str(row.get("id", ""))] = row.get("competition", {})
	ctx["library"] = library
	var out: Array = []
	for entry in listing.get("competitions", []):
		var comp: Dictionary = (entry as Dictionary).get("competition", {})
		var identity: Dictionary = comp.get("identity", {})
		out.append({"id": str(comp.get("id", "")), "name": str(identity.get("name", "")),
			"code": str(identity.get("code", "")), "accent": str(identity.get("accent", "")),
			"detail": summary(comp, ctx)})
	return out


static func summary(comp: Dictionary, ctx: Dictionary) -> String:
	var kind := str(comp.get("kind", ""))
	var rules: Dictionary = comp.get("rules", {})
	var parts: Array = [kind.to_upper(), _place(comp, ctx)]
	if kind == "league":
		parts.append("%d clubs" % int(rules.get("clubs", 0)))
		parts.append("%d MD" % int(rules.get("matchdays", 0)))
	else:
		var entrants := 0
		for key in (rules.get("entrants", {}) as Dictionary):
			entrants += int(rules["entrants"][key])
		parts.append("%d clubs" % entrants)
		var rounds := (rules.get("rounds", []) as Array).size()
		parts.append("%d round%s" % [rounds, "" if rounds == 1 else "s"])
	return " · ".join(parts)


static func _place(comp: Dictionary, ctx: Dictionary) -> String:
	var country := str((comp.get("identity", {}) as Dictionary).get("country", ""))
	var nation := MarketNationalities.code_of(country)
	if nation == "":
		nation = country
	var link: Dictionary = comp.get("link", {})
	var mode := str(link.get("mode", "standalone"))
	if mode == "standalone":
		return nation
	var cat: Dictionary = ctx.get("catalogue", {})
	var base := CustomCompetitionCatalogue.tier_index(cat, CustomCompetitionLinks.anchor(comp, ctx))
	if base < 0:
		return nation
	if mode == "replace_tier":
		return "%s Tier %d ⇄ %s" % [nation, base + 1, str(link.get("replaces", ""))]
	var parent := str(link.get("parent", ""))
	return "%s Tier %d → %s" % [nation, base + 2 + _depth(comp, ctx), _label(parent, ctx)]


static func _depth(comp: Dictionary, ctx: Dictionary) -> int:
	var library: Dictionary = ctx.get("library", {})
	var steps := 0
	var link: Dictionary = comp.get("link", {})
	var next := CustomCompetitionSchema.custom_id(str(link.get("parent", "")))
	while next != "" and library.get(next) is Dictionary and steps <= library.size():
		steps += 1
		var up: Variant = (library[next] as Dictionary).get("link", {})
		next = CustomCompetitionSchema.custom_id(str((up as Dictionary).get("parent", ""))) \
			if up is Dictionary else ""
	return steps


static func _label(ref: String, ctx: Dictionary) -> String:
	var own := CustomCompetitionSchema.custom_id(ref)
	if own == "":
		return ref
	var doc: Variant = (ctx.get("library", {}) as Dictionary).get(own)
	return str(((doc as Dictionary).get("identity", {}) as Dictionary).get("code", ref)) \
		if doc is Dictionary else ref


func refresh() -> void:
	var listing := CustomCompetitionStore.list()
	view.actions = EDIT_ACTIONS if editor != null else BARE_ACTIONS
	view.open(cards(listing), bad_rows(listing), shell.touch, shell.design_vp(), banner)


func create() -> void:
	if editor != null:
		editor.call("open_new")


func editor_flow() -> CustomClubWizardFlow:
	return editor as CustomClubWizardFlow


func _card_door(id: String) -> bool:
	if id.begins_with("edit:") and editor != null:
		editor.call("open_edit", id.substr(5))
		return true
	return super(id)


func _duplicate(id: String) -> void:
	CustomCompetitionStore.duplicate_competition(id)


func _remove(kind: String, target: String) -> void:
	if kind == "club":
		CustomCompetitionStore.delete(target)
	elif kind == "file":
		CustomCompetitionStore.delete_file(target)


func next_name() -> String:
	return unique_name(CustomCompetitionDefaults.NAME, cards(CustomCompetitionStore.list()))


func ask_delete(kind: String, target: String) -> void:
	if kind == "file":
		_raise({"kind": kind, "target": target}, "DELETE THIS FILE?",
			"%s cannot be read and will be removed." % target, "DELETE")
		return
	_raise({"kind": "club", "target": target}, "DELETE COMPETITION?",
		delete_body(LeagueSaveCatalog.referencing_competition(target), "competition"), "DELETE")
