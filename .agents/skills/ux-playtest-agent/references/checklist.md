# UX playtest surface checklist

SoT for what a run must visit. IDs match `tools/ux_vlm/screens.yaml`.
Every run’s wiki Evidence page must include a **Coverage** table with one row
per id below (see [`evidence.md`](evidence.md)).

## Always (Tier A)

Visit live; capture ≥1 still per id (legibility ids need **two** sizes).

| id | Surface | How |
|----|---------|-----|
| `main-menu` | Main menu | Cold start |
| `settings` | Settings | Menu → Settings; leave without saving if needed |
| `quit-confirm` | Quit confirm | Esc / Quit; **dismiss** (do not quit mid-run) |
| `new-league` | New League wizard | Open wizard; glance Create Season chrome; leave |
| `load-league` | Load League | Open load list; glance; leave |
| `league-hub` | League hub / today’s fixtures | Season open → fixtures pose |
| `league-table` | League table | Panel → Tables |
| `league-calendar` | League calendar | Panel → Calendar |
| `league-stats` | Stats sheet | Panel → Stats |
| `league-system` | System sheet | Panel → System |
| `league-interest` | Teams of interest | Panel → Teams of interest |
| `league-europe` | Europe | Panel → Europe (skip only if door hidden) |
| `league-transfers` | Transfers | Panel → Transfers |
| `league-news` | News | From transfers → News / Open feed |
| `league-jobs` | Jobs hub | Panel → Jobs |
| `encyclopedia` | Encyclopedia | Open wiki; ≥1 team page + ≥1 player page |
| `fixture-picker` | Fixture picker | Pick / change fixture (T or in-flow) |
| `pre-match` | Pre-match briefing | Enter match flow before kick-off |
| `match-hud` | Match HUD | In-play; exercise pause/speed/highlights/camera/pin |
| `match-hud-hidden` | Match HUD hidden | Toggle chrome off once; capture |
| `match-report` | Match report | After **full time** |

## If door present (Tier B)

| id | Surface | Rule |
|----|---------|------|
| `league-cups` | Domestic cups | Visit when Cups nav door is shown |
| `league-conmebol` | CONMEBOL | Visit when CONMEBOL nav door is shown |

Coverage row: `visited` or `n/a — door hidden` (never silent omit).

## Optional depth (Tier C)

Do **not** force a full-season grind. If already reachable, open once and note.

| id / surface | Rule |
|--------------|------|
| `league-podium` | Only if season already complete / podium offered |
| Transfer deal / war sheet | One open row if market lists any |
| Job detail / pick sheet | One open row if jobs lists any |
| Europe / cup stage or draw | Only if that pose is already openable |

Coverage: `visited`, `n/a — not reachable`, or omit Tier C rows when unused.

## Legibility (non-match)

For every **Tier A/B non-match** id actually visited, capture at default and large
window size ([`playbook.md`](playbook.md)). Judge `RUB-P1-07`. Never file match
HUD sizing as a defect.

## Out of scope

- Mobile / Android / iOS
- Headless `tools/sim/sim_round.gd` as the playtest
- Pure sim “wrong score” unless it shows as UX
- Code fixes, PRs, Simulation-rules wiki edits
