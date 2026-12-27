class_name CustomCompetitionClubRows
extends RefCounted



static func rows(draft: CustomCompetitionDraft) -> Array:
	var slots: Array = draft.club.get("participants", [])
	var out: Array = [CustomWizardRows.info("Clubs", CustomCompetitionPreview.clubs_line(draft))]
	if not draft.league():
		for line in CustomCompetitionPreview.bracket(draft.rules()):
			out.append(CustomWizardRows.note(str(line)))
	for i in range(slots.size()):
		out.append({"kind": "player", "id": "act:slot=%d" % i, "label": label(draft, i),
			"chosen": draft.slot == i})
		if draft.slot == i:
			out.append_array(_quick(draft, i))
	out.append(CustomWizardRows.head("ADD CLUBS"))
	if not draft.saved_names.is_empty():
		out.append(CustomWizardRows.cycle(draft, "ui/saved", "Saved custom club",
			draft.saved_names.keys(),
			str(draft.saved_names.get(str(draft.ui["saved"]), "Choose a club"))))
		out.append(CustomWizardRows.action("act:add_saved", "ADD SAVED CLUB"))
	var leagues := CustomCompetitionEdits.leagues(draft).filter(
		func(ref): return CustomCompetitionSchema.custom_id(str(ref)) == "")
	out.append(CustomWizardRows.cycle(draft, "ui/league", "From league", leagues,
		CustomCompetitionEdits.label_of(draft, str(draft.ui["league"]))))
	var names: Dictionary = draft.ctx["catalogue"].get("names", {})
	if str(draft.ui["league"]) != "":
		out.append(CustomWizardRows.cycle(draft, "ui/club", "Existing club", open_clubs(draft),
			str(names.get(str(draft.ui["club"]), "Choose a club"))))
		out.append(CustomWizardRows.action("act:add_existing", "ADD EXISTING CLUB"))
	out.append(CustomWizardRows.head("GENERATE"))
	var statures := {}
	for id in CustomClubStature.ids():
		statures[id] = CustomClubStature.label(str(id))
	out.append(CustomWizardRows.picks(draft, "ui/stature", "Stature", CustomClubStature.ids(), statures))
	out.append(CustomWizardRows.text(draft, "ui/seed", "Seed"))
	if draft.league():
		out.append(CustomWizardRows.action("act:generate", "GENERATE REMAINING SLOTS (%d)"
			% maxi(CustomCompetitionLeagueRules.total(draft.rules()) - slots.size(), 0)))
	else:
		out.append(CustomWizardRows.action("act:autofill", "AUTO-FILL ENTRANTS"))
	return out


static func open_clubs(draft: CustomCompetitionDraft) -> Array:
	var taken := {}
	for slot in draft.club.get("participants", []):
		taken[CustomCompetitionParticipants.ref_of(slot)] = true
	var row: Variant = (draft.ctx["catalogue"]["competitions"] as Dictionary).get(
		str(draft.ui["league"]))
	var clubs: Array = (row as Dictionary).get("clubs", []) if row is Dictionary else []
	return clubs.filter(func(id): return not taken.has(str(id)))


static func label(draft: CustomCompetitionDraft, i: int) -> String:
	var slot: Dictionary = draft.club["participants"][i]
	var ref := CustomCompetitionParticipants.ref_of(slot)
	match str(slot.get("kind", "")):
		"inline_club":
			var club: Dictionary = slot.get("club", {})
			var tail: String = " · custom finances" \
				if CustomClubPlacement.has_finance_overrides(slot.get("finance_overrides")) else ""
			return "%d · %s · generated, %s%s" % [i + 1, str((club.get("identity", {})
				as Dictionary).get("name", "")), CustomClubStature.label(str(club.get("stature",
				""))), tail]
		"existing_club":
			var home := str((draft.ctx["catalogue"]["clubs"] as Dictionary).get(ref, ""))
			return "%d · %s · %s%s" % [i + 1, str((draft.ctx["catalogue"].get("names", {})
				as Dictionary).get(ref, ref)), home, " · claimed" if bool(slot.get("claim",
				false)) else ""]
	var tail: String = " · custom finances" \
		if CustomClubPlacement.has_finance_overrides(slot.get("finance_overrides")) else ""
	return "%d · %s · custom club%s" % [i + 1, str(draft.saved_names.get(ref, ref)), tail]


static func _quick(draft: CustomCompetitionDraft, i: int) -> Array:
	var slot: Dictionary = draft.club["participants"][i]
	var out: Array = []
	match str(slot.get("kind", "")):
		"inline_club":
			out.append(CustomWizardRows.text(draft, "participants/%d/club/identity/name" % i, "Name"))
			out.append(CustomWizardRows.action("act:export", "SAVE TO CUSTOM CLUBS"))
			out.append_array(_finance(draft, i))
		"custom_club":
			out.append_array(_finance(draft, i))
		"existing_club":
			var mode := str((draft.club.get("link", {}) as Dictionary).get("mode", ""))
			if draft.league() and mode != "standalone":
				out.append(CustomWizardRows.toggle("act:claim", "Claim (leaves its shipped league)",
					bool(slot.get("claim", false))))
	out.append(CustomWizardRows.action("act:drop", "REMOVE FROM COMPETITION", true))
	return out


static func _finance(draft: CustomCompetitionDraft, i: int) -> Array:
	var slot: Dictionary = draft.club["participants"][i]
	var club: Dictionary = {}
	if str(slot.get("kind", "")) == "inline_club":
		club = slot.get("club", {}) if slot.get("club") is Dictionary else {}
	else:
		var read := CustomClubStore.read(str(slot.get("custom_club_id", "")))
		if bool(read.get("ok", false)):
			club = read.get("club", {})
	var stature := str(club.get("stature", CustomClubStature.DEFAULT_STATURE))
	var stadium: Dictionary = club.get("stadium", {}) if club.get("stadium") is Dictionary else {}
	var seats := int(stadium.get("capacity", CustomClubStature.capacity(stature)))
	var cid := CustomCompetitionSchema.ref_for(str(draft.club.get("id", "")))
	var clubs := CustomCompetitionLeagueRules.total(draft.rules()) if draft.league() \
		else CustomCompetitionPreview.field(draft)
	clubs = maxi(clubs, 1)
	var defaults := CustomClubStature.computed(stature, seats, cid, clubs)
	var over: Dictionary = slot.get("finance_overrides", {}) \
		if slot.get("finance_overrides") is Dictionary else {}
	var out: Array = [CustomWizardRows.head("FINANCES IN THIS COMPETITION · BLANK = DEFAULT"),
		CustomWizardRows.note("Defaults (%d clubs): Rev %s · Wage %s · Cash %s · Rep %d" % [
			clubs, _money(int(defaults["revenue_base"])), _money(int(defaults["wage_budget"])),
			_money(int(defaults["cash"])), int(defaults["reputation"])])]
	var labels := {"cash": "Opening cash (£)", "revenue_base": "Revenue base (£)",
		"wage_budget": "Wage budget (£)", "reputation": "Reputation (1-99)"}
	var base := "participants/%d/finance_overrides/" % i
	for key in CustomClubSchema.FINANCE_KEYS:
		var fallback: String = str(int(defaults[key])) if key == "reputation" \
			else _money(int(defaults[key]))
		out.append(CustomWizardRows.text(draft, base + str(key), str(labels[key]),
			"Default (%s)" % fallback))
	out.append(CustomWizardRows.action("act:reset_fin", "RESET FINANCES TO DEFAULTS"))
	return out


static func _money(amount: int) -> String:
	var shown := MarketCurrency.format(amount)
	if MarketCurrency.code_of() != "GBP":
		shown += " (£%s)" % MarketCurrency.format_units(amount, "GBP")
	return shown
