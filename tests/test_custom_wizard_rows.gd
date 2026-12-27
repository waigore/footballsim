extends GdToolsTest


func test_row_constructors_shape_each_control_kind() -> void:
	assert_eq(CustomWizardRows.head("SECTION"), {"kind": "head", "label": "SECTION"},
		"head built the wrong row")
	assert_eq(CustomWizardRows.note("text"), {"kind": "note", "label": "text", "tone": &"dim"},
		"note defaulted to the wrong tone")
	assert_eq(CustomWizardRows.note("text", &"ok"),
		{"kind": "note", "label": "text", "tone": &"ok"}, "note built the wrong row")
	var draft := CustomClubDraft.new({}, true)
	draft.focus = "identity/name"
	assert_eq(CustomWizardRows.text(draft, "identity/name", "Name", "placeholder"),
		{"kind": "text", "path": "identity/name", "label": "Name", "value": "",
			"placeholder": "placeholder", "focused": true}, "text built the wrong row")
	assert_false(bool(CustomWizardRows.text(draft, "identity/short", "Short").get("focused")),
		"an unfocused text field claimed focus")
	var choice := CustomWizardRows.cycle(draft, "identity/name", "Name", ["a", "b"], "", false)
	assert_eq(str(choice.get("value")), "", "a cycle used a stale shown value")
	assert_false(bool(choice.get("editable")), "a locked cycle claimed to be editable")
	assert_true(bool(CustomWizardRows.cycle(draft, "identity/name", "Name", ["a"],
		"Shown").get("editable")), "a cycle defaulted to locked")
	var colour := CustomWizardRows.colour(draft, "colours/primary", "Primary")
	assert_eq(str(colour.get("kind", "")), "colour", "colour built the wrong row kind")
	assert_true(colour.has("expanded"), "colour missed its picker state")
	assert_true(colour.has("hex_text"), "colour missed its hex field")
	assert_eq(CustomWizardRows.segments("Mode", [{"id": "a"}]),
		{"kind": "segments", "label": "Mode", "options": [{"id": "a"}]},
		"segments built the wrong row")
	assert_eq(CustomWizardRows.option("id", "Label", true),
		{"id": "id", "label": "Label", "chosen": true}, "option built the wrong row")
	var picks := CustomWizardRows.picks(draft, "stature", "Stature", ["a", "b"], {"a": "Alpha"})
	var options: Array = picks.get("options", [])
	assert_eq(options.size(), 2, "picks dropped an option")
	assert_eq(str((options[0] as Dictionary).get("id", "")), "pick:stature=a",
		"picks built the wrong option id")
	assert_eq(str((options[0] as Dictionary).get("label", "")), "Alpha",
		"picks ignored a supplied name")
	assert_eq(str((options[1] as Dictionary).get("label", "")), "B",
		"picks did not capitalise an unnamed option")
	assert_eq(CustomWizardRows.stepper(draft, "stadium/capacity", "Capacity", 1, 9, 2, true),
		{"kind": "stepper", "path": "stadium/capacity", "label": "Capacity", "value": "",
			"low": 1, "high": 9, "step": 2, "editable": true, "focused": false},
		"stepper built the wrong row")
	assert_eq(str(CustomWizardRows.stepper(draft, "stadium/capacity", "Capacity", 1, 9, 2, true,
		"Shown").get("value", "")), "Shown", "stepper ignored a supplied shown value")
	var slider := CustomWizardRows.slider("tactics/press", "Press", 0.5, 0.0, 1.0)
	assert_eq(str(slider.get("value", "")), "0.50", "a fractional slider showed the wrong value")
	assert_eq(float(slider.get("unit", -1.0)), 0.5, "a slider computed the wrong unit")
	var big := CustomWizardRows.slider("stadium/seed", "Seed", 5.0, 0.0, 10.0, "low", "high")
	assert_eq(str(big.get("value", "")), "5", "a whole-number slider showed decimals")
	assert_eq(str(big.get("low_text", "")), "low", "a slider dropped its low caption")
	var tagged := CustomWizardRows.slider("tactics/style_press", "Press", 0.55, 0.0, 1.0,
		"Stand off", "High press", "Balanced")
	assert_eq(str(tagged.get("value", "")), "Balanced",
		"a slider ignored its descriptive value text")
	assert_eq(str(tagged.get("low_text", "")), "Stand off", "a tagged slider lost its low caption")
	assert_eq(str(tagged.get("high_text", "")), "High press", "a tagged slider lost its high caption")
	assert_eq(CustomWizardRows.toggle("act:auto", "Auto", true),
		{"kind": "toggle", "id": "act:auto", "label": "Auto", "on": true},
		"toggle built the wrong row")
	assert_eq(CustomWizardRows.info("Label", "Value"),
		{"kind": "info", "label": "Label", "value": "Value"}, "info built the wrong row")
	assert_eq(CustomWizardRows.action("save", "SAVE", true),
		{"kind": "action", "id": "save", "label": "SAVE", "danger": true},
		"action built the wrong row")


func test_frame_pins_rows_only_on_the_squad_step() -> void:
	var draft := CustomClubDraft.new({}, true)
	draft.step = 0
	var first := CustomWizardRows.frame(draft)
	assert_eq(str((first[0] as Dictionary).get("label", "")), "1 · IDENTITY",
		"the frame named the wrong step")
	assert_false(first.any(func(row): return bool((row as Dictionary).get("pin", false))),
		"step one pinned a row")
	var broken := CustomClubDraft.new({"format": CustomClubSchema.FORMAT,
		"version": CustomClubSchema.VERSION,
		"id": "5d0c7a2e-3b1f-4c8a-9e6d-2f4b8a1c0e93", "identity": {}}, true)
	var noted := CustomWizardRows.frame(broken)
	var danger := false
	for row in noted:
		var entry: Dictionary = row
		if str(entry.get("kind", "")) == "note" and str(entry.get("tone", "")) == "danger":
			danger = true
	assert_true(danger, "the frame hid validation errors")
	broken.step = CustomClubDraft.STEPS.size() - 1
	var last := CustomWizardRows.frame(broken)
	assert_false(last.any(func(row): return str((row as Dictionary).get("kind", "")) == "note"),
		"the review step listed errors")
	draft.step = 4
	var squad := CustomWizardRows.frame(draft)
	assert_true(squad.all(func(row): return bool((row as Dictionary).get("pin", false))),
		"the squad frame left a row unpinned")
