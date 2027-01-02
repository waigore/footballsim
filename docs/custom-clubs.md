# Custom clubs

Headless custom club CLI: `tools/custom_club/club_tool.sh` builds, previews, validates, saves, and verifies custom clubs using the game's canonical modules and constraint checks.

## Recreatable club recipes

Checked-in shell scripts under `tools/custom_club/recipes/` recreate and verify saved clubs deterministically without running an interactive skill or wizard.

```bash
# Recreate, validate against CH, save to user://custom_clubs/, and verify against PL
tools/custom_club/recipes/waigore_athletic_fc.sh

# Validate and check the fingerprint without writing to the store
tools/custom_club/recipes/waigore_athletic_fc.sh --dry-run

# Export canonical JSON to a file instead of the store
tools/custom_club/recipes/waigore_athletic_fc.sh --out /tmp/waigore.json

# Validate or verify against a different competition
tools/custom_club/recipes/waigore_athletic_fc.sh --competition CH --verify-competition PL
```

## Checked-in recipes

| Script | Club | Abbr | Nation | Target | Formation / Stature |
|--------|------|------|--------|--------|---------------------|
| [waigore_athletic_fc.sh](../tools/custom_club/recipes/waigore_athletic_fc.sh) | Waigore Athletic FC | `WAI` | `AUS` | `CH` | `3-4-1-2` / `contender` |

## Authoring a new recipe

- Pin `--id` (UUID v4) and `--seed` so repeated runs produce the same fingerprint.
- Run `--style-preset <id>` in a separate `update` call before `--set tactics.formation=…` so the preset does not overwrite the formation.
- Run `squad --regenerate --seed <n>` after stature and formation are finalized.
- End with `validate`, `save`, and `verify --id <uuid> --competition <id>` (cleaning up any leftover draft on exit).
