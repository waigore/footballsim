class_name CustomCompetitionEdits
extends RefCounted

const LINK_DEFAULTS := {"standalone": {"mode": "standalone"},
	"attach_below": {"mode": "attach_below", "parent": ""},
	"replace_tier": {"mode": "replace_tier", "replaces": ""}}
const RESHAPE := ["rules/clubs", "rules/zones", "rules/groups", "ui/meetings"]


static func settle(draft: CustomCompetitionDraft, path: String) -> void:
	var rules := draft.rules()
	if path == "identity/country":
		_home(draft, str(draft.read(path)))
	elif path == "link/parent" or path == "link/replaces":
		_follow(draft, str(draft.read(path)))
	elif RESHAPE.has(path) and draft.league():
		CustomCompetitionFormats.reshape(rules, int(draft.ui["meetings"]))
	elif path == "ui/preset":
		draft.ui["meetings"] = CustomCompetitionFormats.apply_preset(rules, str(draft.ui["preset"]))
	elif path.begins_with("rules/group_stage"):
		CustomCompetitionCupEdits.balance(rules)
	elif path.begins_with("rules/rounds") or path.begins_with("rules/entrants"):
		CustomCompetitionCupEdits.retie(rules)
	elif path == "ui/league":
		draft.ui["club"] = ""


static func _home(draft: CustomCompetitionDraft, country: String) -> void:
	(draft.club["identity"] as Dictionary)["country"] = country
	(draft.club["identity"] as Dictionary)["region"] = LeagueRegions.region_id(country)


static func _follow(draft: CustomCompetitionDraft, ref: String) -> void:
	var country := CustomCompetitionCatalogue.country_of_tier(draft.ctx["catalogue"], ref)
	var own := CustomCompetitionSchema.custom_id(ref)
	if own != "":
		var doc: Variant = (draft.ctx["library"] as Dictionary).get(own)
		if doc is Dictionary:
			country = str(((doc as Dictionary).get("identity", {}) as Dictionary).get("country",
				""))
	if country != "":
		_home(draft, country)


static func set_kind(draft: CustomCompetitionDraft, kind: String) -> void:
	if kind == draft.kind():
		return
	var identity: Dictionary = (draft.club["identity"] as Dictionary).duplicate()
	var fresh := CustomCompetitionDefaults.blank(kind, int(draft.ui["seed"]),
		str(identity.get("country", CustomCompetitionDefaults.COUNTRY)), str(draft.club["id"]))
	fresh["identity"] = identity
	draft.club = fresh
	draft.ui["template"] = ""
	draft.ui["meetings"] = CustomCompetitionFormats.meetings(draft.rules())
	draft.slot = -1


static func templates(draft: CustomCompetitionDraft) -> Array:
	var home: Array = []
	var rest: Array = []
	var country := str(draft.read("identity/country"))
	for row in CustomCompetitionTemplates.templates(draft.ctx):
		if str((row as Dictionary).get("kind", "")) == draft.kind():
			(home if str(row.get("country", "")) == country else rest).append(str(row["id"]))
	return [""] + home + rest


static func countries(draft: CustomCompetitionDraft) -> Array:
	var out: Array = (draft.ctx["catalogue"]["chains"] as Dictionary).keys()
	var own := str(draft.read("identity/country"))
	if own != "" and not out.has(own):
		out.append(own)
	out.sort()
	return out


static func leagues(draft: CustomCompetitionDraft) -> Array:
	var chains: Dictionary = draft.ctx["catalogue"]["chains"]
	var country := str(draft.read("identity/country"))
	var out: Array = (chains.get(country, []) as Array).duplicate()
	for other in chains:
		if str(other) != country:
			out.append_array(chains[other])
	var own := str(draft.club.get("id", ""))
	for id in draft.ctx["library"]:
		var doc: Variant = draft.ctx["library"][id]
		if str(id) != own and doc is Dictionary and str((doc as Dictionary).get("kind", "")) \
				== "league":
			out.append(CustomCompetitionSchema.ref_for(str(id)))
	return out


static func cups(draft: CustomCompetitionDraft) -> Array:
	var out: Array = []
	var competitions: Dictionary = draft.ctx["catalogue"]["competitions"]
	for cid in competitions:
		if str((competitions[cid] as Dictionary).get("kind", "")) == "cup":
			out.append(str(cid))
	return out


static func labels(draft: CustomCompetitionDraft, refs: Array) -> Dictionary:
	var out := {}
	for ref in refs:
		out[str(ref)] = label_of(draft, str(ref))
	return out


static func template_name(draft: CustomCompetitionDraft, id: String) -> String:
	var row: Variant = (draft.ctx["catalogue"]["competitions"] as Dictionary).get(id)
	if not row is Dictionary:
		return "Choose a competition"
	return "%s (%s)" % [str((row as Dictionary).get("name", id)),
		str((row as Dictionary).get("country", ""))]


static func apply_template(draft: CustomCompetitionDraft) -> bool:
	var id := str(draft.ui["template"])
	var link: Dictionary = draft.club.get("link", {}) if draft.league() else {}
	var made := CustomCompetitionTemplates.from_competition(id, link if not link.is_empty()
		else CustomCompetitionTemplates.STANDALONE, int(draft.ui["seed"]), draft.ctx)
	if made.is_empty():
		return false
	made["id"] = draft.club["id"]
	var mine: Dictionary = draft.club["identity"]
	for key in ["name", "short", "code", "accent"]:
		(made["identity"] as Dictionary)[key] = mine.get(key, "")
	draft.club = made
	draft.ui["meetings"] = CustomCompetitionFormats.meetings(draft.rules())
	draft.slot = -1
	return true


static func set_link(draft: CustomCompetitionDraft, mode: String) -> void:
	var link: Dictionary = (LINK_DEFAULTS.get(mode, LINK_DEFAULTS["standalone"]) as Dictionary) \
		.duplicate()
	draft.club["link"] = link
	var choices := link_choices(draft, mode)
	if mode == "attach_below" and not choices.is_empty():
		draft.write("link/parent", _nearest(draft, choices))
	elif mode == "replace_tier" and not choices.is_empty():
		draft.write("link/replaces", _nearest(draft, choices))


static func _nearest(draft: CustomCompetitionDraft, choices: Array) -> String:
	var country := str(draft.read("identity/country"))
	for ref in choices:
		if CustomCompetitionCatalogue.country_of_tier(draft.ctx["catalogue"], str(ref)) == country:
			return str(ref)
	return str(choices[0])


static func link_choices(draft: CustomCompetitionDraft, mode: String) -> Array:
	var chains: Dictionary = draft.ctx["catalogue"]["chains"]
	var out: Array = []
	for country in chains:
		var chain: Array = chains[country]
		if mode == "replace_tier":
			out.append_array(chain)
		elif not chain.is_empty():
			out.append(str(chain.back()))
	if mode != "attach_below":
		return out
	var own := str(draft.club.get("id", ""))
	for id in draft.ctx["library"]:
		var doc: Variant = draft.ctx["library"][id]
		if str(id) != own and doc is Dictionary and str((doc as Dictionary).get("kind", "")) \
				== "league":
			out.append(CustomCompetitionSchema.ref_for(str(id)))
	return out


static func label_of(draft: CustomCompetitionDraft, ref: String) -> String:
	var own := CustomCompetitionSchema.custom_id(ref)
	if own != "":
		var doc: Variant = (draft.ctx["library"] as Dictionary).get(own)
		var identity: Dictionary = (doc as Dictionary).get("identity", {}) if doc is Dictionary \
			else {}
		return "%s (custom)" % str(identity.get("name", ref))
	var row: Variant = (draft.ctx["catalogue"]["competitions"] as Dictionary).get(ref)
	if not row is Dictionary:
		return ref
	return "%s · %s" % [ref, str((row as Dictionary).get("name", ref))]
