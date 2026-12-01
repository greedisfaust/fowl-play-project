# Session memory: feature/wheel-of-fortune-table

Branch: feature/wheel-of-fortune-table
Goal: Finish the freestanding Wheel of Fortune attraction, its approved 32-segment odds and presentation, terminal readability, and the casino capsule-vault ceiling.
Status: IN PROGRESS — implementation committed; editor rebuild and Godot verification pending.
Last updated: 2026-12-01
Base docs: PROJECT_OVERVIEW.md, PROJECT_STATE.md

## Current state
- The wheel remains freestanding; the previous table body and user-authored wheel/device transforms are preserved.
- The live pointer tracker emits the multiplier as the wheel passes each segment and forwards it to the betting terminal.
- Player wager totals and total reserved amounts use compact money formatting to avoid wrapping at million-scale values.
- The pre-confirm wager readout now uses normal terminal type size for ordinary values and scales down only for unusually long compact amounts.
- Approved odds are 20x×1, 5x×2, 3x×2, 2x×4, 1.5x×5, 1x×2, 0.8x×2, 0.5x×4, 0x×10.
- All 32 scene labels and wedge colors now correspond to the rules distribution.
- Casino ceiling builder defines a raised 8.7m elliptical barrel vault, 5.3m spring line, eight bronze ribs, warm perimeter cove, and fixtures positioned against the vault profile.
- Five curved closure panels now bridge the vault underside to the three solid wall tops and the two panoramic facade header edges; the angled facade corner is overlapped deliberately.
- Existing generated ceiling children are serialized; the user must trigger the one-shot rebuild toggle in the editor once to replace the old flat ceiling.
- Godot runtime and rendered verification have not been run by the assistant.

## Done
- [DONE] Live wheel multiplier tracker and terminal forwarding — files: wheel_of_fortune_visual_builder.gd, wheel_of_fortune_table.gd.
- [DONE] Compact player and reserved wager totals — file: betting_terminal_display.gd.
- [DONE] Reduce pre-confirm wager amount typography and scale down long values — file: betting_terminal_display.gd; test: betting_terminal_display_test.gd.
- [DONE] Approved 32-segment payout distribution and matching scene labels/wedge colors — files: wheel_of_fortune_rules.gd, wheel_of_fortune_table.tscn.
- [DONE] Raised museum-style capsule/barrel vault with bronze ribs, warm cove lighting, clearance-aware fixtures, and five perimeter closure panels — file: casino_ceiling_builder.gd; test: casino_ceiling_builder_test.gd.
- [DONE] Automated assertions for odds, visible labels, and vault profile — files: wheel_of_fortune_rules_test.gd, wheel_of_fortune_table_test.gd, casino_ceiling_builder_test.gd; runner: run_casino_checks.bat.

## In progress
- [UNTESTED] Rebuild serialized casino ceiling geometry in the Godot editor and inspect the vault-to-wall joins, facade corner, and table clearance.
- [UNTESTED] Run the casino checks and rendered solo/host-client wheel playtests.

## Exact next step
User: Fetch origin and Pull origin on feature/wheel-of-fortune-table. Open fowl-play/world/casino/casino.tscn, select Architecture/Ceiling, toggle rebuild_geometry once, save the scene, then run fowl-play/tests/run_casino_checks.bat.

## Waiting on the user
- Run the casino check batch file after pulling.
- Inspect the rebuilt vault and confirm ceiling/table clearance, fixture placement, and visual appearance.
- Playtest the live multiplier tracker, million-scale wager text, spin/payout outcomes, and multiplayer result synchronization.

## Decisions made
| # | Decision | Why | Alternatives rejected |
|---|---|---|---|
| 1 | Preserve the existing wheel scale, freestanding supports, result screen, and terminal/device transforms. | These were already approved by the user. | Reworking the wheel scene layout. |
| 2 | Use the approved 32-segment distribution exactly as listed above. | Latest user-approved multiplier counts. | Keeping obsolete 0.25x/0.75x wedges or changing segment count. |
| 3 | Raise the casino ceiling around existing tall tables rather than scaling the tables down. | User explicitly requested the ceiling be redesigned around the current table scale. | Shrinking tables or retaining the flat 4.2m slab. |
| 4 | Use an elliptical barrel/capsule vault with bronze ribs and warm indirect perimeter light. | Museum-like architectural treatment requested by the user. | Flat ceiling with decorative strips only. |

## Known bugs and gotchas
- The existing generated ceiling root is preserved on scene reopen. Changing the builder script alone does not replace serialized generated children; use the one-shot rebuild_geometry inspector toggle once.
- No Godot executable was available in the assistant environment. Do not describe static inspection as runtime verification.
- The editor rebuild intentionally replaces the old generated ceiling subtree; it does not touch wheel geometry or user-authored terminal/device transforms.

## Files touched
- fowl-play/casino/tables/wheel_of_fortune/wheel_of_fortune_rules.gd — approved odds and payout math.
- fowl-play/casino/tables/wheel_of_fortune/wheel_of_fortune_table.tscn — labels and wedge materials.
- fowl-play/casino/tables/wheel_of_fortune/wheel_of_fortune_visual_builder.gd — live pointer tracker.
- fowl-play/casino/tables/wheel_of_fortune/wheel_of_fortune_table.gd — tracker signal forwarding.
- fowl-play/casino/terminals/display/betting_terminal_display.gd — compact large money values.
- fowl-play/world/casino/casino_ceiling_builder.gd — raised vault, curved wall/facade closure panels, and lighting placement.
- fowl-play/tests/*wheel_of_fortune* — odds and scene checks.
- fowl-play/tests/casino_ceiling_builder_test.gd — vault profile and perimeter closure checks.
- fowl-play/tests/betting_terminal_display_test.gd — pre-confirm amount font sizing checks.
- fowl-play/tests/run_casino_checks.bat — includes terminal display and vault closure tests.

## How to verify
- Run: fowl-play/tests/run_casino_checks.bat. Expect: ALL CASINO CHECKS PASSED.
- Playtest: observe the live multiplier as the pointer passes wedges; confirm all 32 labels match the landed multiplier; test zero, fractional, break-even, and jackpot payouts.
- Playtest: pre-confirm wager amounts no longer dominate the terminal; long compact values remain legible and contained.
- Playtest: host and client see the same selected result and wheel animation.
- Editor: rebuilt vault covers the casino, closure panels meet every solid wall and both panoramic facade edges without visible gaps, ribs and lights remain beneath the shell, and the warm perimeter lighting is visible.

## Resume prompt
> Read CLAUDE.md, docs/PROJECT_OVERVIEW.md, docs/PROJECT_STATE.md, docs/sessions/_ACTIVE.md and this session. Verify the branch and code. Continue with the editor rebuild and runtime verification; do not change approved odds, wheel scale, result screen, or device transforms.


## Six-table spawner and daily facing update
- [IMPLEMENTED — pending Godot verification] CasinoManager now treats six registered games as a complete playable catalog and selects all six for the current six-game roster.
- [IMPLEMENTED — expandable] Catalog capacity is nine, leaving room for the three planned additions — Roulette, Blackjack, and Poker — without changing the six-table daily selection count.
- [IMPLEMENTED — pending Godot verification] Table spawner applies a deterministic 0/90/180/270-degree local-Y facing offset based on casino day and stable slot ID. Each peer computes the same orientation locally.
- The spawn marker remains the source for table position, base orientation, and scale. The spawner does not edit the authored casino scene or marker transforms.
- Tests updated for the six-game manager catalog, future catalog expansion, six-table spawning, and deterministic rotation.
- Assistant static-reviewed the source only; Godot headless checks and in-editor/host-client verification remain for the user.
